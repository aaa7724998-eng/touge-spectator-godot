#!/usr/bin/env python3
"""From a big slide to the point where the nose starts to push: for every body angle, the most speed the car carries
through a bend of one radius, and how hard the front tires work there. The same tires and weight as in the game.
Needs numpy. usage: drift_experiment.py build/practice_irohazaka.json [slope [radius ...]]
"""
import json, sys
import numpy as np

G = 9.81


def share(x, c):
    ax = np.abs(x)
    u = np.clip((ax - c["edge_to"]) / (c["full"] - c["edge_to"]), 0, 1)
    return np.sign(x) * (1 - (1 - np.minimum(ax / c["edge_from"], 1)) ** c["rise"] - (1 - c["kinetic"]) * u * u * (3 - 2 * u))


def states(c, push, radius, v, angle, slope):
    """Every way to hold this angle at this speed: arrays over what the rear wheels do along the car (- drags, + drives)."""
    m, L = c["mass"], c["wheelbase"]
    a, b = L * (1 - c["front_weight"]), L * c["front_weight"]
    be, r, W = -np.radians(angle), v / radius, m * G + c["downforce"] * v * v
    vx, vy = v * np.cos(be), v * np.sin(be)
    side = v * v / radius / G

    def grip(load, stiff, rated):
        roll = np.minimum(side * m * G * c["cg"] / c["track"] * stiff, load * .48)
        return sum(q * c["mu"] * (1 - c["load_sens"] * (q / rated - 1)) for q in (load / 2 + roll, load / 2 - roll))

    drive = np.linspace(-6.0, push(v), 400) * m
    rear = share(-np.arctan2(vy - b * r, vx) / c["peak"], c)
    front_travel = np.arctan2(vy + a * r, vx)
    steer, x_total = np.zeros_like(drive), drive.copy()
    for _ in range(12):
        wf = np.clip(W * c["front_weight"] - x_total * c["cg"] / L, .1 * W, .9 * W)
        gf, gr = grip(wf, c["roll"], c["front_rated"]), grip(W - wf, 1 - c["roll"], c["rear_rated"])
        fd = np.where(drive > 0, c["front_drive"], 0.0)
        lf, lr = drive * fd, drive * (1 - fd)
        yr = np.sqrt(np.maximum(gr * gr * .98 - lr * lr, 0)) * rear
        yf = (b * yr / a - lf * np.sin(steer)) / np.cos(steer)            # nothing turns faster or slower
        part = np.abs(yf) / np.sqrt(np.maximum(gf * gf * .98 - lf * lf, 1))
        slip = np.sign(yf) * c["edge_from"] * (1 - (1 - np.minimum(part, .999)) ** (1 / c["rise"]))
        steer = front_travel + slip * c["peak"]
        x_total = lf * np.cos(steer) - yf * np.sin(steer) + lr - .42 * v * v
    y = yf * np.cos(steer) + lf * np.sin(steer) + yr
    turn = (y * np.cos(be) - x_total * np.sin(be)) / m / (v * r)           # 1 = stays on the bend
    gain = (x_total * np.cos(be) + y * np.sin(be)) / m - G * slope
    ok = (part < 1) & (np.abs(lr) < gr * .97)
    return drive / m, turn, gain, np.hypot(lf, yf) / gf, np.degrees(steer), yf / 1000, ok


def main():
    data = json.load(open(sys.argv[1]))
    slope = float(sys.argv[2]) if len(sys.argv) > 2 else -.06
    for radius in [float(q) for q in sys.argv[3:]] or [14., 35.]:
        for name in ("fujiwara_dh", "kogashiwa_dh", "ryosuke_dh", "kyoichi_dh"):
            car = data["cars"][name]
            push = lambda v: float(np.interp(v, np.arange(len(car["push"])), car["push"]))
            print("%s, R %.0f m, slope %.0f %%\n angle    speed    wheel  front works   force   gains or loses" % (name, radius, slope * 100))
            for angle in (45, 40, 35, 30, 25, 20, 16, 13, 11, 9, 7, 5, 3, 1):
                top = None
                for v in np.arange(.5, 1.2, .005) * np.sqrt(1.05 * G * radius):
                    d, turn, gain, front, steer, force, ok = states(car["model"], push, radius, v, angle, slope)
                    cross = np.nonzero((np.diff(np.sign(turn - 1)) != 0) & ok[1:] & ok[:-1])[0]
                    if len(cross):
                        i = cross[np.argmax(gain[cross])]
                        top = (v, steer[i], front[i], force[i], gain[i], d[i])
                if top:
                    v, st, front, force, gain, d = top
                    print("%5d   %5.1f km/h %+6.1f     %3.0f %%     %.2f kN   %+.1f m/s2 (%s)" % (angle, v * 3.6, st, front * 100, force, gain, "on the gas" if d > .3 else "dragging the rear" if d < -.3 else "rolling"))
                else:
                    print("%5d    not possible" % angle)


if __name__ == "__main__":
    main()
