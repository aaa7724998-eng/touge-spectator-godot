#!/usr/bin/env python3
"""Practice with the whole car, for everybody. The same car as in the game (one budget per
tire, load transfer, the tires' third state) is driven down the road as fast as it goes, with line, angle, wheel
and pedals free: nobody tells it to drift. Where an angle is quicker, it finds it. Grip drivers
do the same with one rule more: the rear tires never go past the most static friction gives.

Then they drive it in the game (solo_lab), and where that went wrong they leave more room the next time:
give the folder with the solo_lab files and every mistake is remembered in out_dir/care.json.

Needs casadi; run through tools/run_four_wheel.sh.
usage: four_wheel.py build/practice_akina.json out_dir [solo_dir]
"""
import csv, json, os, sys
from multiprocessing import Pool
import casadi as ca
import numpy as np

G = 9.81
DS = 2.0
HALF_WIDTH, HALF_LENGTH = 0.82, 2.01
CLEAR = 0.55            # daylight to the barrier
WHEEL_RATE = 2.2        # rad/s at the front wheels
TURN_IN = 0.2          # share of the budget (squared) braking and power leave alone
NOSE = 0.92             # share of the front grip used at most: the tail is out, so the nose has an easy life and
                        # something left to correct with. The rear keeps no reserve, it slides anyway
CARE_NOSE, CARE_CLEAR = 0.06, 0.25      # what a mistake adds: less nose, more daylight (m)
MISTAKE_M, BEFORE_M = 1.3, 110.0        # this far off the line is one; what led to it began this far back
CHUNK, LAP = 420, 70    # samples solved at a time, and shared with the next


def drive(job):
    name, car = job[:2]
    m = car["model"]
    n = len(car["curv"])
    curv, slope, width = (np.array(car[k]) for k in ("curv", "slope", "width"))
    curv = np.convolve(np.pad(curv, 2, "edge"), np.ones(5) / 5, "valid")
    speeds = np.arange(len(car["push"]), dtype=float)
    a, b = m["wheelbase"] * (1 - m["front_weight"]), m["wheelbase"] * m["front_weight"]
    mass = m["mass"]
    care = np.zeros(n)
    for at in job[2]:
        care[max(int((at - BEFORE_M) / DS), 0):int((at + 20) / DS)] += 1
    care = np.minimum(np.convolve(np.pad(care, 10, "edge"), np.ones(21) / 21, "valid"), 4)
    used = (NOSE - CARE_NOSE * care) * car["feel"] ** 4
    most = m["edge_from"] * (1 - (1 - used) ** (1 / m["rise"]))   # peaks of front slip

    def share(x):
        ax = ca.sqrt(x * x + 1e-4)
        up = 1 - (1 - ca.fmin(ax / m["edge_from"], 1 - 1e-4)) ** m["rise"]
        u = ca.fmin(ca.fmax((ax - m["edge_to"]) / (m["full"] - m["edge_to"]), 0), 1)
        return x / ax * (up - (1 - m["kinetic"]) * u * u * (3 - 2 * u))

    def axle(load, side_g, stiff, rated):
        rolled = side_g * mass * G * m["cg"] / m["track"] * stiff
        mu = lambda q: m["mu"] * (1 - m["load_sens"] * (q / rated - 1))
        return (load / 2 + rolled) * mu(load / 2 + rolled) + (load / 2 - rolled) * mu(load / 2 - rolled)

    def move(x, u, k, up):
        v, be, r, lat, xi = (x[i] for i in range(5))
        steer, gas, brake = u[0], u[1], u[2]
        vx, vy = v * ca.cos(be), v * ca.sin(be)
        drive = gas * push(v) * mass
        stop = brake * m["brake"]
        weight = mass * G + m["downforce"] * v * v
        side_g = ca.fmin(ca.sqrt((v * r / G) ** 2 + 1e-3), 1.2)
        front = weight * m["front_weight"] - (drive - stop) * m["cg"] / m["wheelbase"]
        gf, gr = axle(front, side_g, m["roll"], m["front_rated"]), axle(weight - front, side_g, 1 - m["roll"], m["rear_rated"])
        lf = drive * m["front_drive"] - stop * m["bias"]
        lr = drive * (1 - m["front_drive"]) - stop * (1 - m["bias"])
        left_f, left_r = gf * gf * 0.97 - lf * lf, gr * gr * 0.97 - lr * lr
        front_slip = (steer - ca.atan2(vy + a * r, vx)) / m["peak"]
        yf = ca.sqrt(ca.fmax(left_f, 1.0)) * share(front_slip)
        yr = ca.sqrt(ca.fmax(left_r, 1.0)) * share(-ca.atan2(vy - b * r, vx) / m["peak"])
        fx = lf * ca.cos(steer) - yf * ca.sin(steer) + lr - 0.42 * v * v - mass * G * up * ca.cos(be)
        fy = yf * ca.cos(steer) + lf * ca.sin(steer) + yr + mass * G * up * ca.sin(be)
        ds = v * ca.cos(xi + be) / (1 - lat * k)
        dx = ca.vertcat((fx * ca.cos(be) + fy * ca.sin(be)) / mass, (fy * ca.cos(be) - fx * ca.sin(be)) / (mass * v) - r,
                        (a * (yf * ca.cos(steer) + lf * ca.sin(steer)) - b * yr) / (m["inertia"] * mass), v * ca.sin(xi + be), r - k * ds)
        return dx / ds, 1 / ds, left_f / (gf * gf), left_r / (gr * gr), front_slip, -ca.atan2(vy - b * r, vx) / m["peak"]

    X_, U_, k_, up_ = ca.SX.sym("x", 5), ca.SX.sym("u", 3), ca.SX.sym("k"), ca.SX.sym("up")
    fit = np.polyfit(speeds[4:56], np.array(car["push"])[4:56], 8)
    push = lambda v: sum(c * v ** (len(fit) - 1 - i) for i, c in enumerate(fit))
    f = ca.Function("f", [X_, U_, k_, up_], list(move(X_, U_, k_, up_)))

    out = np.zeros((9, n))
    start = np.array([12.0, 0, 0, 0, 0])
    first, bad = 0, 0
    while first < n - 1:
        last = min(first + CHUNK, n)
        N = last - first
        o = ca.Opti()
        X, U = o.variable(5, N), o.variable(3, N)
        k, up, half = curv[first:last], slope[first:last], width[first:last] / 2 - CLEAR - np.minimum(CARE_CLEAR * care[first:last], 0.6)
        F = f.map(N)
        dx, dt, lf, lr, nose, tail = F(X, U, ca.DM(k).T, ca.DM(up).T)
        o.subject_to(ca.vec(X[:, 1:] - X[:, :-1] - DS * (dx[:, 1:] + dx[:, :-1]) / 2) == 0)
        o.subject_to(ca.vec(lf) >= TURN_IN)   # braking never takes all of the front: it still has to steer
        o.subject_to(ca.vec(lr) >= TURN_IN)
        o.subject_to(o.bounded(-most[first:last], ca.vec(nose), most[first:last]))   # further in is understeer
        if not car["slides"]:
            # Static friction up to its very end is grip. Beyond it is kinetic, and that they never do; how close they
            # dare to go is a matter of feel.
            grips = m["edge_from"] * (1 - (1 - min(car["feel"] ** 4, 0.995)) ** (1 / m["rise"]))
            o.subject_to(o.bounded(-grips, ca.vec(tail), grips))
        lean = HALF_LENGTH * ca.sin(X[4, :])
        reach = HALF_WIDTH
        for s in (1, -1):
            o.subject_to(ca.vec(X[3, :] + s * lean) <= half - reach)
            o.subject_to(ca.vec(X[3, :] + s * lean) >= reach - half)
        o.subject_to(o.bounded(4, ca.vec(X[0, :]), 55))
        o.subject_to(o.bounded(-0.7, ca.vec(X[1, :]), 0.7))
        o.subject_to(o.bounded(-0.55, ca.vec(U[0, :]), 0.55))
        o.subject_to(o.bounded(0, ca.vec(U[1:, :]), 1))
        turn = U[:, 1:] - U[:, :-1]
        o.subject_to(o.bounded(-WHEEL_RATE * DS, ca.vec(turn[0, :] * X[0, 1:]), WHEEL_RATE * DS))
        o.subject_to(X[:, 0] == start) if first else o.subject_to(X[0, 0] == start[0])
        o.minimize(DS * ca.sum2(dt) + 0.4 * ca.sumsqr(turn[0, :]) + 0.02 * ca.sumsqr(turn[1:, :]) + 0.004 * ca.sum2(U[1, :] * U[2, :]))
        guess = np.minimum(np.sqrt(0.75 * G / np.maximum(np.abs(k), 1e-3)), 20)
        o.set_initial(X[0, :], guess)
        o.set_initial(X[2, :], guess * k)
        o.set_initial(U[0, :], k * m["wheelbase"])
        o.set_initial(U[1, :], 0.3)
        o.solver("ipopt", {"print_time": 0}, {"max_iter": 500, "print_level": 0, "sb": "yes", "tol": 1e-4, "acceptable_tol": 1e-3, "acceptable_iter": 5, "max_cpu_time": 150.0})
        try:
            o.solve()
        except RuntimeError:
            bad += 1
        value = o.debug.value
        got = np.vstack([value(X), value(U)])
        out[:8, first:last] = got
        if last == n:
            break
        first = last - LAP
        start = got[:5, N - LAP]
    # Hands think in what the front tires do, not in degrees of steering: opposite lock then comes by itself.
    front_travel = np.arctan2(out[0] * np.sin(out[1]) + a * out[2], out[0] * np.cos(out[1]))
    out[8] = out[5] - front_travel
    took = float(np.sum(2 * DS / (out[0, 1:] + out[0, :-1]) * (1 - (out[3, 1:] * curv[1:]))))
    return name, took, bad, out


def find_mistakes(path):
    """Metres where the car hit something or was far from where it wanted to be; one per bend."""
    rows = list(csv.DictReader(open(path)))
    found = []
    for a, b in zip(rows, rows[1:]):
        at = float(a["m"])
        if at < 60 or (found and at - found[-1] < 60):
            continue
        if float(a["v"]) - float(b["v"]) > 0.9 or abs(float(a["lat"]) - float(a["line"])) > MISTAKE_M:
            found.append(at)
    return found


def main():
    data = json.load(open(sys.argv[1]))
    road = os.path.basename(sys.argv[1])[len("practice_"):-len(".json")]
    os.makedirs(sys.argv[2], exist_ok=True)
    memory = os.path.join(sys.argv[2], "care_%s.json" % road)
    care = json.load(open(memory)) if os.path.exists(memory) else {}
    jobs = []
    for name, car in sorted(data["cars"].items()):
        if not car["whole_car"]:
            continue
        if len(sys.argv) > 3:
            driver, way = name.rsplit("_", 1)
            path = "%s/%s_%s_%s.csv" % (sys.argv[3], driver, road, way)
            fresh = find_mistakes(path) if os.path.exists(path) else []
            if not fresh:
                continue        # nothing to improve
            care[name] = care.get(name, []) + fresh
        jobs.append((name, car, care.get(name, [])))
    json.dump(care, open(memory, "w"))
    with Pool(min(len(jobs), os.cpu_count() or 4) or 1) as pool:
        for name, took, bad, out in pool.imap_unordered(drive, jobs):
            np.save(os.path.join(sys.argv[2], "%s__%s.npy" % (road, name)), out)
            print("%-10s %-14s %.2f s, biggest angle %.1f deg, %d mistakes in mind%s" % (road, name, took, np.degrees(np.abs(out[1]).max()), len(care.get(name, [])), " (%d parts NOT solved)" % bad if bad else ""), flush=True)


if __name__ == "__main__":
    main()
