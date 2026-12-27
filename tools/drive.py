"""Somebody really drives, third link. Like a rally crew they know the road and have notes for every metre: where to be, which way to go,
how fast (a lap of best_lap.py). Usually they drive the notes and only correct what the car does differently, from where it really is.
Only when that does not work (a slippery patch) they find a way out by themselves, and take up the notes again at the next bend. The car is test_car.py: it stretches its rubber, shifts and slides by itself, and does not ask the plan."""
import hashlib
import json
import os
import subprocess
import tempfile

import casadi as ca
import numpy as np

import best_lap as bl
import car
import four_wheel as fw
import test_car as tc

STEP = 2.0
DOWN = 0.93             # share of the top speed of the lower gear below which they shift down
SETTLE = 10             # steps of the look ahead in which nothing is averaged away: there a jerk at the wheel does what it does in the car
CALM = 3e-3             # seconds a jerk of a radian at the front wheels costs, squared: no limit, only which of two ways that are just as quick
NOTES = 0.01            # the usual drive is the one in the notes: seconds it costs to be a metre beside them for a metre of road, squared
FAR = 0.1               # and further off than a third of a metre it costs no more: small errors are corrected, after a big one they go on from there
JOIN, JOIN_SPEED = 0.1, 0.02  # seconds it is worth to be a metre (m/s) nearer to the known line at the end of the look ahead, squared
TOUCH = 0.10            # metres into the barrier that are still steered away calmly; more is an accident
WORSE = 0.05            # seconds
KEEP_M = 8.0            # metres they go on with an older plan at most
NX = 9                  # of the state of best_lap only what changes within a look ahead: the tires stay as warm as they are now
HERE = os.path.dirname(os.path.abspath(__file__))


class Road:
    """A piece of a road, a value every 2 m: how it bends (+ right), climbs, how wide it is, and where it lies."""
    def __init__(self, name="irohazaka", start=700.0, end=2260.0):
        d = json.load(open("%s/fight_school/data/practice_%s.json" % (HERE, name)))["cars"]
        d = d["grip_dh"] if "grip_dh" in d else next(iter(d.values()))
        a, b = int(start / STEP), int(end / STEP)
        self.slope, self.width = (np.array(d[k][a:b], float) for k in ("slope", "width"))
        self.curv = np.convolve(np.pad(np.array(d["curv"][a:b], float), 2, "edge"), np.ones(5) / 5, "valid")
        n = len(self.curv)
        h = np.r_[0, np.cumsum((self.curv[1:] + self.curv[:-1]) / 2 * STEP)]
        m = (h[1:] + h[:-1]) / 2
        self.x, self.y, self.h = np.r_[0, np.cumsum(STEP * np.cos(m))], np.r_[0, np.cumsum(STEP * np.sin(m))], h
        self.at = np.arange(n) * STEP
        self.length = self.at[-1]

    def get(self, what, s):
        return np.interp(s, self.at, getattr(self, what))

    def place(self, x, y, psi, s):
        """metres along (looked for near s), metres right of the middle, direction against the road"""
        for _ in range(4):
            h = self.get("h", s)
            s += (x - self.get("x", s)) * np.cos(h) + (y - self.get("y", s)) * np.sin(h)
        h = self.get("h", s)
        return s, -(x - self.get("x", s)) * np.sin(h) + (y - self.get("y", s)) * np.cos(h), psi - h


def compiled(problem, opts):
    """The sums as machine code, two and a half times as quick. Kept, so that the same car and look ahead are compiled once."""
    code = ca.nlpsol("s", "ipopt", problem, opts).generate_dependencies("nlp_%d.c" % os.getpid())
    text = open(code, "rb").read()
    os.remove(code)
    lib = "%s/touge_%s.so" % (tempfile.gettempdir(), hashlib.md5(text).hexdigest()[:12])
    if not os.path.exists(lib):
        own = lib[:-3] + "_%d" % os.getpid()
        open(own + ".c", "wb").write(text)
        subprocess.run(["gcc", "-O1", "-fPIC", "-shared", own + ".c", "-o", own + ".so", "-lm"], check=True)
        os.replace(own + ".so", lib)
        os.remove(own + ".c")
    return lib


class Driver:
    def __init__(self, m, e, look_m=110.0, knows=1.0, clear=0.0, tries=60, memory=None):
        """knows: the grip they reckon with, as a share of the grip there is. memory: the road by heart, a lap of best_lap.py from metre 0. It says
        how a bend is usually taken and in which gear; where to go from here is still worked out from where the car really is"""
        self.m, self.e, self.n = m, e, int(look_m / STEP)
        self.tries, self.clear, self.memory = tries, clear, memory
        n = self.n
        f = bl.model(dict(m, mu=m["mu"] * knows), e, feels=True).map(n)
        X, U, slack = ca.MX.sym("X", NX, n), ca.MX.sym("U", bl.NU, n), ca.MX.sym("s", n)
        road, now, wheels, hot = ca.MX.sym("road", 5, n), ca.MX.sym("now", NX), ca.MX.sym("wheels", 4), ca.MX.sym("hot", 8)
        grip, aim, notes = ca.MX.sym("grip", n), ca.MX.sym("aim", 7), ca.MX.sym("notes", 3, n)        # aim: what the clock counts | what it counts to end where the road is known: metres right, direction | the speed there, what it counts | what the notes count
        dx, ds, faster, g_is, _, _ = f(ca.vertcat(X, ca.repmat(hot, 1, n)), U, road[0, :], road[1, :], road[3, :], road[4, :], grip.T)
        dx, slow = dx[:NX, :], 1 / ds
        each = dx * ca.repmat(slow, NX, 1)
        wheel = ca.repmat(X[0, :], 4, 1) * (1 + U[4:8, :])
        # The first steps by their end alone, the others by the mean of both ends: the mean throws a small difference between the car and what they
        # thought from side to side and asks for full lock to stop it. In a car it dies away.
        late = ca.repmat(ca.DM([1.0] * SETTLE + [0.5] * (n - 1 - SETTLE)).T, NX, 1)
        g = [ca.vec(X[:, 1:] - X[:, :-1] - STEP * (late * each[:, 1:] + (1 - late) * each[:, :-1])),
             ca.vec(wheel[:, 1:] - wheel[:, :-1] - STEP * faster[:, 1:] * ca.repmat(slow[1:], 4, 1)) / 5, ca.vec(U[8:, :] - g_is), X[:, 0] - now, U[4:8, 0] - wheels,
             U[:4, 0] - U[:4, 1]]          # one thing at a time: no plan of full lock now and back in 2 m, they would never get to the second half
        same = sum(x.numel() for x in g)
        for s in (1, -1):
            g.append(s * ca.vec(X[3, :] + fw.HALF_LENGTH * ca.sin(X[4, :])) - ca.vec(road[2, :]) - slack)
            g.append(s * ca.vec(X[3, :] - fw.HALF_LENGTH * ca.sin(X[4, :])) - ca.vec(road[2, :]) - slack)
        g = ca.vertcat(*g)
        turn = U[:4, 1:] - U[:4, :-1]
        way = X[4, :] + X[1, :]             # where the car goes, not where the nose points
        beside = (X[3, :] - notes[0, :]) ** 2 + 100 * (way - notes[1, :]) ** 2 + .2 * (X[0, :] - notes[2, :]) ** 2
        cost = aim[0] * STEP * (ca.sum2(slow) - (slow[0] + slow[n - 1]) / 2) + aim[1] * ((X[3, n - 1] - aim[2]) ** 2 + 100 * (way[n - 1] - aim[3]) ** 2) + aim[5] * (X[0, n - 1] - aim[4]) ** 2 + aim[6] * STEP * ca.sum2(beside / (1 + beside / FAR)) + CALM * ca.sumsqr(turn[0, :]) + 5e-6 * ca.sumsqr(turn[1:, :]) + (1 + aim[1]) * (3 * ca.sum1(slack) + 10 * ca.sumsqr(slack))
        problem = dict(x=ca.vertcat(ca.vec(X), ca.vec(U), slack), f=cost, g=g, p=ca.vertcat(ca.vec(road), now, wheels, hot, grip, aim, ca.vec(notes)))
        plain = {"print_level": 0, "sb": "yes", "tol": 1e-4, "acceptable_tol": 3e-3, "acceptable_iter": 3}
        opts = lambda **k: {"print_time": 0, "error_on_fail": False, "show_eval_warnings": False, "ipopt": dict(plain, **k)}
        problem = compiled(problem, opts())
        self.afresh = ca.nlpsol("a", "ipopt", problem, opts(max_iter=300))
        self.onward = ca.nlpsol("o", "ipopt", problem, opts(max_iter=tries, warm_start_init_point="yes", mu_init=1e-3, warm_start_bound_push=1e-4,
                                                            warm_start_mult_bound_push=1e-4, warm_start_slack_bound_push=1e-4))
        self.shape = [(NX, n), (bl.NU, n), (1, n)], [(NX, n - 1), (4, n - 1), (2, n), (NX, 1), (4, 1), (4, 1)] + [(1, n)] * 4
        big = np.inf
        lo, hi = np.full((NX, n), -big), np.full((NX, n), big)
        lo[0], hi[0], lo[1], hi[1] = 2, 60, -2.5, 2.5
        lu, hu = np.full((bl.NU, n), -big), np.full((bl.NU, n), big)
        lu[0], hu[0], lu[1:4], hu[1:4], lu[4:8], hu[4:8] = -fw.FULL_LOCK, fw.FULL_LOCK, 0, 1, -1.05, 4
        self.box = dict(lbx=np.r_[lo.ravel("F"), lu.ravel("F"), np.zeros(n)], ubx=np.r_[hi.ravel("F"), hu.ravel("F"), np.full(n, big)],
                        lbg=np.r_[np.zeros(same), np.full(4 * n, -big)], ubg=np.zeros(same + 4 * n))
        self.X = None
        self.lam, self.same, self.failed, self.again, self.saved, self.saving, self.thoughts, self.into = None, same, 0, 0, 0, False, 0, 0.0
        self.cost, self.since, self.felt, self.kept = 1e9, -1e9, 1.0, 0

    def think(self, road, s, now, wheels, gear, hot, grip=1.0):
        """grip: what they feel under the car now, against a normal road; they take the next metres to be the same"""
        n, at = self.n, s + STEP * np.arange(self.n)
        moved = 0 if self.X is None else (s - self.s) / STEP
        known = self.by_heart(at)
        if self.X is None and known:
            self.X, self.U = known
        elif self.X is None:        # nothing thought yet: along the middle, slowly
            v = np.minimum(np.sqrt(.5 * bl.G / np.maximum(np.abs(road.get("curv", at)), 1e-3)), max(now[0], 8))
            self.X = np.zeros((NX, n))
            self.X[0], self.X[2] = v, v * road.get("curv", at)
            self.U = np.zeros((bl.NU, n))
            self.U[0], self.U[1], self.U[9] = self.m["wheelbase"] * road.get("curv", at), .2, v * v * road.get("curv", at) / bl.G
        else:
            old = self.s + STEP * np.arange(n)
            self.X, self.U = (np.array([np.interp(at, old, row) for row in a]) for a in (self.X, self.U))
        self.s = s
        self.X[:, 0], self.U[4:8, 0] = now, wheels
        top = [self.e["shift"] * np.pi / 30 / (g * self.e["final"] / self.m["tire"]["radius"]) for g in self.e["gears"]]
        self.top = top
        own, self.gear = max(gear, 1), np.zeros(n, int)
        for i, v in enumerate(self.X[0]):       # up at the top of the revs, down again only well below: not back and forth between two gears
            while own < len(top) - 1 and v > top[own]:
                own += 1
            while own > 1 and v < DOWN * top[own - 1]:
                own -= 1
            self.gear[i] = own
        if known:                   # first gear where they remember it was worth it
            first = np.interp(at, STEP * np.arange(len(self.memory["gear"])), self.memory["gear"]) < .5
            self.gear[first & (self.X[0] < top[0])] = 0
        clutch = np.ones(n)
        for i in np.flatnonzero(np.diff(np.r_[gear, self.gear]) > 0):
            clutch[i:i + max(1, int(round(bl.SHIFT_S * self.X[0, i] / STEP)))] = 0
        half = road.get("width", at) / 2 - self.clear - fw.HALF_WIDTH
        ahead = np.vstack([road.get("curv", at), road.get("slope", at), half, [self.e["gears"][g] for g in self.gear], clutch])
        under = np.where(at - s < 12, grip, 1.0)
        self.thoughts += 1
        usual = STEP * float((1 / known[0][0]).sum()) if known else 0.0
        self.tries_now, self.off = 0, 9.0

        def way(solver, start, aim):
            gx, gu = start[0].copy(), start[1].copy()
            gx[:, 0], gu[4:8, 0] = now, wheels
            more = dict(lam_x0=self.shift(self.lam[0], self.shape[0], moved), lam_g0=self.shift(self.lam[1], self.shape[1], moved)) if solver is self.onward else {}
            r = solver(x0=np.r_[gx.ravel("F"), gu.ravel("F"), np.zeros(n)], p=np.r_[ahead.ravel("F"), now, wheels, hot, under, aim, notes.ravel("F")], **self.box, **more)
            x, gone = np.array(r["x"]).ravel(), np.array(r["g"]).ravel()
            self.tries_now += solver.stats()["iter_count"]
            self.off = float(np.abs(gone[:self.same]).max())
            if not np.isfinite(x).all() or self.off > 1e-3:
                return None
            return dict(x=x, lam=(np.array(r["lam_x"]).ravel(), np.array(r["lam_g"]).ravel()), cost=float(r["f"]) - usual,          # against the notes, or a bend ahead would look like a bad idea
                        into=x[-n:].max(), done=solver.stats()["success"])

        clock, notes = np.r_[1.0, np.zeros(6)], np.zeros((3, n))
        if known:                       # they know what comes behind what they see: where to be then, how fast, which way
            there = np.r_[known[0][3, -1], known[0][4, -1] + known[0][1, -1], known[0][0, -1]]
            clock = np.r_[1.0, JOIN, there, JOIN_SPEED, NOTES]
            notes = np.vstack([known[0][3], known[0][4] + known[0][1], known[0][0]])
        # Half a thought is no thought, and one that is clearly worse than what they were about to do gets a second look.
        good = lambda a: [w for w in a if w and w["done"] and w["into"] < TOUCH]
        fine = lambda a: [w for w in good(a) if w["cost"] < self.cost + WORSE]
        found = [way(self.onward, (self.X, self.U), clock)] if self.lam else []
        if not fine(found):
            self.again += len(found)
            found.append(way(self.afresh, (self.X, self.U), clock))
        if known and not fine(found):
            found.append(way(self.afresh, known, clock))
        best = min(good(found), key=lambda w: w["cost"], default=None)
        if (best is None or best["cost"] > self.cost + 3 * WORSE) and s - self.since < KEEP_M and grip == self.felt:
            self.kept += 1              # nothing better came to mind: go on with what they were about to do
            self.lam = None
            return self.tries_now, self.off
        self.saving = best is None
        if best is None and known:      # no quick way on that stays on the road. First a way the car can still go, that ends where they know
            #                             the road by heart again; the clock still runs, so nobody stops to begin anew
            out = np.r_[1.0, 10.0, there, 0.0, 0.0]
            found += [way(self.afresh, w, out) for w in (known, (self.X, self.U))]
            self.saved += 1
        if best is None:
            best = min((w for w in found if w), key=lambda w: w["into"], default=None)
        if best is None:
            self.failed += 1            # keep to what was thought before
            self.lam = None
            return self.tries_now, self.off
        x = best["x"]
        self.X, self.U = x[:NX * n].reshape((NX, n), order="F"), x[NX * n:(NX + bl.NU) * n].reshape((bl.NU, n), order="F")
        self.lam = best["lam"]
        self.since, self.felt = s, grip
        self.cost = 1e9 if self.saving else best["cost"]
        self.into = best["into"]
        return self.tries_now, self.off

    def by_heart(self, at):
        if self.memory is None:
            return None
        have = STEP * np.arange(self.memory["X"].shape[1])
        return tuple(np.array([np.interp(at, have, row) for row in a]) for a in (self.memory["X"][:NX], self.memory["U"]))

    def shift(self, lam, shapes, by):
        out, i = [], 0
        for a, b in shapes:
            m = lam[i:i + a * b].reshape((a, b), order="F")
            i += a * b
            out.append((np.array([np.interp(np.arange(b) + by, np.arange(b), row) for row in m]) if b > 1 else m).ravel("F"))
        return np.concatenate(out)

    def hands(self, s):
        """wheel, gas, brake, hand brake at metre s; gear"""
        at = self.s + STEP * np.arange(self.n)
        i = min(int((s - self.s) / STEP) + 1, self.n - 1)       # what the feet do in row i is meant for the way from row i - 1 to it
        return [float(np.interp(s, at, self.U[0])), *(float(self.U[j, i]) for j in (1, 2, 3))], int(self.gear[i])


def drive(road, m, e, end, kmh=43.0, look=.1, rows=None, tell=None, slippery=(), **who):
    """From a rolling start in the middle of the road to metre end. slippery: (from metre, to metre, grip) that nobody told
    the driver about; they feel it once the car is on it. -> rows: time, metres, state, hands, skins, x y direction, gear"""
    d = Driver(m, e, **who)
    c = tc.Car(m, e, kmh, 2)
    z = c.z
    if d.memory:                        # starts where the notes start
        z[1], z[2] = d.memory["X"][3, 0], d.memory["X"][4, 0]
    s, rows, every = 0.0, [], int(round(look / tc.DT))
    k = 0
    while s < end:
        s, lat, xi = road.place(z[0], z[1], z[2], s)
        v = np.hypot(z[3], z[4])
        if k % every == 0:
            now = np.r_[v, np.arctan2(z[4], z[3]), z[5], lat, xi, z[18:22]]
            felt = min([1.0] + [g for a, b, g in slippery if a <= s <= b])
            c.grip_at[:] = felt
            tries, off = d.think(road, s, now, z[6:10] / v - 1, int(z[28]), z[40:48] / 40, felt)
            if tell and k % (every * 20) == 0:
                tell("%5.1f s %5.0f m %4.0f km/h, %4.1f m right, tail %3.0f deg, thought %d, off %.4f, thought again %d, kept on %d, saved it %d, no idea %d times" % (z[30], s, v * 3.6, lat, np.degrees(now[1]), tries, off, d.again, d.kept, d.saved, d.failed))
        h, gear = d.hands(s)
        if gear < z[28] and v < DOWN * d.top[gear]:
            z[28] = gear                # down costs nothing: the foot is on the brake
        rows.append(np.r_[z[30], s, v, np.arctan2(z[4], z[3]), z[5], lat, xi, h, z[40:44], z[0:3], z[28]])
        if abs(lat) > 9 or v < 1:
            break
        hands, up, uphill = np.array([*h, 0., 2.]), road.get("slope", s), road.get("h", s)
        for _ in range(10):
            tc.step(z, hands, *c.p, c.grip_at, up, c.row, uphill)
        k += 10
    return np.array(rows), d


def ae86():
    m = {"springs": {}, "load_sens": 0.0, "front_rated": 1.0, "rear_rated": 1.0}      # the last three: the old tire, not used
    car.put_on(m)
    return m, car.engine()
