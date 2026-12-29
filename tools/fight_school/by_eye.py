"""Driving by eye: no notes for hands and feet, only a line and how fast every bend can be taken. The line is worked out from the shape of the road in a second,
the speeds are practised as people do it: a lap, a little faster where there was something left, a little slower where the car ran wide or slid.
An experiment: how much slower than the notes (weeks of computing for all cars and roads) is a driver who learns a road in minutes?
by_eye.py ROAD CAR LAPS"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGS = sys.argv[1:]
if __name__ == "__main__":
    sys.argv = sys.argv[:1]
import numba as nb, numpy as np
import body, drive as dr, follow as fo, knocks, notes, test_car as tc

STEP, G = 2., 9.81
ROAD_GRIP = float(os.environ.get('ROAD_GRIP', 1.))
SEES_S = .12                # the hands steer for what the line does so much later
CALM_S = .50                # and put a mistake right over about so long
BRAKES = .80                # share of the grip they dare to brake with


@nb.njit(cache=True)
def profile(y, curv, slope, grip, car, a, b, v0, v, k):
    """rows a to b of a line: how it bends (k) and how fast it can be driven (v), begun at v0. -> seconds. car: m/s2 of the engine at speed 1 (power per kg),
    most m/s2 the driven wheels pull, air"""
    n = len(y)
    for i in range(a, b):
        l, r = max(i - 1, 0), min(i + 1, n - 1)
        k[i] = (curv[i] + (y[r] - 2 * y[i] + y[l]) / STEP ** 2) / max(1 - curv[i] * y[i], .3)
        v[i] = min(np.sqrt(grip[i] * G / max(abs(k[i]), 1e-4)), 75.)
    v[a] = min(v[a], v0)
    for i in range(a, b - 1):
        left = np.sqrt(max(1 - (v[i] ** 2 * k[i] / grip[i] / G) ** 2, .0))
        pull = min(car[0] / v[i], car[1] * grip[i] * left) - car[2] * v[i] ** 2 - G * slope[i]
        v[i + 1] = min(v[i + 1], np.sqrt(max(v[i] ** 2 + 2 * STEP * pull, 9.)))
    for i in range(b - 2, a - 1, -1):
        left = np.sqrt(max(1 - (v[i + 1] ** 2 * k[i] / grip[i] / G) ** 2, .0))
        v[i] = min(v[i], np.sqrt(v[i + 1] ** 2 + 2 * STEP * G * max(BRAKES * grip[i] * left - slope[i], .3)))
    T = 0.
    for i in range(a, b - 1):
        T += 2 * STEP * (1 - curv[i] * (y[i] + y[i + 1]) / 2) / (v[i] + v[i + 1])
        T += 40. * max(abs(k[i]) - TIGHT, 0.) ** 1 * STEP
        T += EASY * ((k[i + 1] - k[i]) / STEP * v[i]) ** 2 * STEP
    return T - (v[b - 1] - v[a]) * .05


TIGHT = .088                # no tighter than that: radius 11 m, the nose does not go round more quickly
EASY = float(os.environ.get('EASY', .06))                 # seconds it costs to turn the wheel fast


@nb.njit(cache=True)
def best_line(y, curv, slope, grip, w, car, sweeps):
    """the fastest way through, bump by bump: move a piece of the line a little to one side, keep it when the clock says so"""
    n = len(y)
    v, k, tv, tk = np.zeros(n), np.zeros(n), np.zeros(n), np.zeros(n)
    by = np.full((4, n), .8)
    for sweep in range(sweeps):
        profile(y, curv, slope, grip, car, 0, n, 9., v, k)
        for size in range(4):
            h = (3, 6, 12, 24)[size]                       # rows between the knots of a bump
            for c in range((sweep * 7) % max(h // 2, 1), n, max(h // 2, 1)):
                if by[size, c] < .004:
                    by[size, c] = .02 if sweep % 10 == 0 else by[size, c]
                    if by[size, c] < .004:
                        continue
                a, b = max(c - 2 * h - 12, 0), min(c + 2 * h + 60, n)
                was = profile(y, curv, slope, grip, car, a, b, v[a], tv, tk)
                done = False
                for sign in (1., -1.):
                    new = y.copy() if n < 0 else y
                    old = y[a:b].copy()
                    for i in range(max(c - 2 * h, 0), min(c + 2 * h + 1, n)):
                        q = abs(i - c) / h
                        f = 1 - 1.5 * q * q * (1 - q / 2) if q < 1 else .25 * (2 - q) ** 3
                        y[i] = min(max(y[i] + sign * by[size, c] * f, -w[i]), w[i])
                    if profile(y, curv, slope, grip, car, a, b, v[a], tv, tk) < was - 1e-6:
                        done = True
                        for i in range(a, b):
                            v[i] = tv[i]
                        break
                    y[a:b] = old
                by[size, c] *= 1.3 if done else .6
    return profile(y, curv, slope, grip, car, 0, n, 9., v, k)


def line(road, room, grip, m, e, sweeps=150, y=None):
    n = len(road.curv)
    w = np.maximum(road.width / 2 - room, .1)
    w = np.array([w[max(i - 2, 0):i + 3].min() for i in range(n)])
    # power for the whole range, less what is lost on the way to the wheels; what the driven axle can put down
    watts = max(e['torque'] * np.interp(x, *e['curve']) * (e['idle'] + x * (e['red'] - e['idle'])) * np.pi / 30 for x in np.linspace(.3, 1, 30))
    car = np.array([.82 * watts / m['mass'], G * (.95 if m.get('front_nm', 0) else .95 * (1.12 - m['front_weight'])), .6 * m.get('drag', .42) / m['mass']])
    y = np.zeros(n) if y is None else y.copy()
    T = best_line(y, road.curv, road.slope, grip, w, car, sweeps)
    xi = np.gradient(y, STEP)
    v, k = np.zeros(n), np.zeros(n); profile(y, road.curv, road.slope, grip, car, 0, n, 9., v, k)
    return y, xi, k, car, T


@nb.njit(cache=True)
def go(z, car, road, slope, L, s, row, ones, launched, finish, was):
    """one tick. L: rows of place, direction, bend, speed, gear, share of grip"""
    p, g, c = car
    s, lat, xi, a, i, t = fo.place(z, road[0], road[1], road[2], s)
    v = max(np.sqrt(z[3] ** 2 + z[4] ** 2), 1.)
    beta = np.arctan2(z[4], z[3])

    def at(m, q):
        f = min(max(m / 2, 0.), len(L) - 1.001); j = int(f)
        return L[j, q] + (f - j) * (L[j + 1, q] - L[j, q])
    far = max(CALM_S * v, 5.)
    off, way = lat - at(s, 0), xi + beta - at(s, 1)
    bend = at(s + SEES_S * v, 2) - off / far ** 2 * 1.0 - way / far * 1.6
    asks = bend * v * v / (G * .95 * ROAD_GRIP)
    nose = np.arctan2(z[4] + p[41] * z[5], max(z[3], 1.))
    steer = nose + min(max(.62 * asks * p[45] + .22 * (bend * v - z[5]), -p[45]), p[45])
    steer = min(max(steer, was - body.WHEEL_RATE / 120, -body.FULL_LOCK), was + body.WHEEL_RATE / 120, body.FULL_LOCK)
    # the foot: hold the speed of the line, a moment ahead
    want, soon = at(s, 3), at(s + max(.10 * v, 2.), 3)
    press = 9.5 * ROAD_GRIP
    acc = (soon ** 2 - want ** 2) / 2 / max(.10 * v, 2.) + 2.5 * (want - v)
    left = np.sqrt(max(1 - min(abs(asks), 1.) ** 2, .06))
    slides = min(max((abs(beta) - .10) / .12, 0.), 1.)
    gas = brake = 0.
    if acc > -.4:
        gas = min(max(.25 + acc / 4., 0.), 1.) * (1 - .8 * slides)
        if p[36] == 0:                      # rear wheels only: as much as they hold beside the bend
            gas = min(gas, max(1.15 * left, .15))
    else:
        brake = min(-acc / press, 1.) * (1 - .7 * slides)
    w = z[6:10] / v - 1
    brake *= 1 - min(max((-w.min() - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
    gas *= 1 - min(max((w.max() - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
    do = np.array([steer, gas, brake, 0., 0., 2.])
    if not launched:
        do[0], do[1], do[2] = min(max((at(s, 0) - lat) * .1 - xi, -.2), .2), min(max(1 - (max(z[8], z[9]) - v - fo.LAUNCH_SLIP) * .4, .25), 1.), 0.
    if z[33] == 0 and z[29] <= 0:
        rpm, now = (z[8] + z[9]) / 2 * 60 / (2 * np.pi * p[29]) * p[26], int(z[28])
        gear = int(L[min(int(s / 2) + 1, len(L) - 1), 4])
        if now < len(g) - 1 and gas > .3 and (gear > now and rpm * g[now] > p[42] or rpm * g[now] > p[43]):
            z[28], z[29] = now + 1, fo.SHIFT_S
        elif gear < now and rpm * g[gear] < p[44] and launched:
            z[28] = gear
    up = slope[i] + t * (slope[i + 1] - slope[i])
    for _ in range(fo.SUBSTEPS):
        tc.step(z, do, p, g, c, ones, up, row, a, fo.DT)
    return s, lat, xi, beta, off, do


class Eye:
    def __init__(self, name, car, room=1.15):
        self.r, (self.m, self.e) = dr.Road(name, 0., 1e6), dr.who(car)
        self.grip = np.full(len(self.r.curv), .85 * ROAD_GRIP)
        self.y, self.xi, self.k, self.pulls, self.T = line(self.r, room, self.grip, self.m, self.e)
        self.car, self.road = tc.numbers(self.m, dict(self.e, shift=1e5)), (self.r.x, self.r.y, self.r.h)
        self.grip[:] = .78 * ROAD_GRIP

    def rows(self):
        v, k = np.zeros(len(self.y)), np.zeros(len(self.y))
        profile(self.y, self.r.curv, self.r.slope, self.grip, np.array([1e5, 99., 0.]), 0, len(v), 75., v, k)      # the engine does what it can
        real = v.copy(); real[:14] = 3.                          # for the gears: what the engine makes of it
        for i in range(14, len(v)):
            real[i] = min(v[i], np.sqrt(real[i - 1] ** 2 + 2 * STEP * min(4.5, self.e['torque'] * .35 / self.m['mass'] * 60 / real[i - 1])))
        gear, _ = notes.pick(dict(engine=self.e, model=self.m), real[14:], True)
        return np.vstack([self.y, self.xi, self.k, v, np.r_[np.zeros(14), gear], self.grip]).T.copy()

    def lap(self):
        L, r = self.rows(), self.r
        d = fo.Drive.__new__(fo.Drive); d.r, d.first, d.N = r, 28., np.array([[0, 0, 0, self.y[14], self.xi[14]]])
        z, s, launched, row, ones, out, was = d.grid(), 28., False, np.zeros(31), np.ones(4), [], 0.
        nose, tail, side = self.m.get('box', (2., 2.1, .8))
        while s < r.length - 45 and z[30] < 600:
            s, lat, xi, beta, off, do = go(z, self.car, self.road, r.slope, L, s, row, ones, launched, 1e9, was)
            was = do[0]; v = np.hypot(z[3], z[4])
            hit = knocks.wall(z, self.m, r, s) if abs(lat) + max(nose, tail) * abs(np.sin(xi)) + side + .5 > r.width[min(int(s / 2), len(r.width) - 1)] / 2 else 0.
            out.append((z[30], s, v, beta, lat, off, *do[:3], max(row[16], row[17]), max(row[18], row[19]), hit, L[min(int(s / 2), len(L) - 1), 3], z[28]))
            launched = launched or v > 6
            if launched and v < 1.5 or abs(beta) > 1.5:
                break
        return np.array(out)

    def practise(self, o):
        """bend by bend: where nothing went wrong a little faster, where it did back to what went well and a little less. What follows from a slip is not the next bend's fault"""
        turning = abs(self.k) > .008
        edges, free = np.flatnonzero(np.diff(np.r_[0, turning.astype(int), 0])), 0.
        for a, b in zip(edges[::2], edges[1::2]):
            x = o[(o[:, 1] > a * 2 - 6) & (o[:, 1] < b * 2 + 14)]
            if len(x) < 5 or x[0, 1] < free:
                continue
            fine, step = self.known.get(a, (None, .04))
            row, here = slice(max(a - 2, 0), b + 2), self.grip[(a + b) // 2]
            wrong = (abs(x[:, 5]) > .7) | (abs(x[:, 3]) > .22) | (x[:, 11] > 0)
            if wrong.any():
                self.grip[row] = max((fine or here * .97) * (.995 if fine else 1.), .5 * ROAD_GRIP); self.known[a] = fine and fine * .995, step / 3
                bad = np.flatnonzero((o[:, 1] > x[0, 1]) & (abs(o[:, 5]) < .4) & (abs(o[:, 3]) < .12) & (o[:, 0] > x[np.argmax(wrong), 0] + .5))
                free = o[bad[0], 1] if len(bad) else 1e9
            else:
                self.known[a] = max(here, fine or 0.), step
                if step > .004 and (x[:, 2] / x[:, 12] > .97).any():
                    self.grip[row] = min(here * (1 + step), 1.3)


if __name__ == '__main__':
    t0 = time.time(); E = Eye(ARGS[0], ARGS[1]); E.known = {}; best = None
    print('line %.1f s, thinks %.1f s, most bend %.3f (road %.3f)' % (time.time() - t0, E.T, abs(E.k).max(), abs(E.r.curv).max()), flush=True)
    for lap in range(int(ARGS[2])):
        o = E.lap(); end = o[-1, 1]; done = end > E.r.length - 50
        hits = int(((o[1:, 11] > 0) & (o[:-1, 11] <= 0)).sum())
        T = np.interp(E.r.length - 50, o[:, 1], o[:, 0]) if done else 999
        if done and not hits and (best is None or T < best[0]):
            best = T, E.grip.copy(), o
        if lap % 5 == 0 or lap == int(ARGS[2]) - 1:
            print('lap %2d: %.2f s, to %.0f m, barrier %d, off the line %.2f, tail %.0f, grip asked %.2f, %.0f s of practice | best %s' % (lap, T, end, hits, abs(o[:, 5]).max(), np.degrees(abs(o[:, 3])).max(), np.median(E.grip[abs(E.k) > .01]), time.time() - t0, '%.2f' % best[0] if best else '-'), flush=True)
        E.practise(o)
    if best:
        import pickle; pickle.dump(best, open(os.environ.get('OUT', '/tmp/by_eye.pkl'), 'wb'))
