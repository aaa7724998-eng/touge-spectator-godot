#!/usr/bin/env python3
"""Every driver looks for the fastest line for their own car by trying: move a piece of the line a little,
drive an imaginary lap, keep it if it was quicker. Needs numpy and numba; run through tools/run_practice.sh.

usage: practice.py build/practice_akina.json resources/tracks/akina_practiced.tres [driver_id: only this one]
"""
import json, sys
from multiprocessing import Pool
import numpy as np
from numba import njit

KNOT = 4            # one movable point every 4 samples = 8 m
MAX_SPEED = 56.0
HALF_WIDTH, HALF_LENGTH = 0.82, 2.01
FLOW = 10.0         # seconds per (1/m²·m): between two equally quick lines take the wider, faster one


@njit(cache=True)
def line_of(c, lo, hi):
    """Cubic B-spline: the steering never jumps."""
    n = len(lo)
    out = np.empty(n)
    for i in range(n):
        k, t = i // KNOT, (i % KNOT) / KNOT
        u = 1 - t
        v = (u**3 * c[k] + (3 * t**3 - 6 * t * t + 4) * c[k + 1] + (3 * u**3 - 6 * u * u + 4) * c[k + 2] + t**3 * c[k + 3]) / 6
        out[i] = v
    return out


@njit(cache=True)
def lap(lat, x, z, rx, rz, lo, hi, mu, slope, slip, drain, rail, accel, brake, traction, rear_share, drag, start, v, limit):
    """Lap time plus a price for leaving the road and for jerking the wheel."""
    n = len(lat)
    k = np.zeros(n)
    ds = np.zeros(n)
    price = 0.0
    for i in range(n):
        # A body standing across the road, from sliding or from cutting in, needs more of it.
        a, b = max(i - 1, 0), min(i + 1, n - 1)
        across = abs(np.arctan((lat[b] - lat[a]) / (2.0 * (b - a))) - slip[i])
        reach = HALF_WIDTH * np.cos(across) + HALF_LENGTH * np.sin(min(across, 1.2))
        over = max(lat[i] + reach - hi[i], lo[i] - lat[i] + reach, 0.0)
        price += over * over * 3.0
    hooked = np.zeros(n)
    for i in range(n):
        if rail[i] > 0.0:
            miss = abs(lat[i] - drain[i])          # the drain only helps a car that has its wheels in it
            hooked[i] = rail[i] * max(0.0, 1.0 - (miss / 0.5) ** 2)
            if i > 3 and i < n - 4 and rail[i - 4] > 0.0 and rail[i + 4] > 0.0:
                price += 0.02 * miss * miss
    px, pz = x + rx * lat, z + rz * lat
    for i in range(1, n):
        ds[i] = np.hypot(px[i] - px[i - 1], pz[i] - pz[i - 1])
    for i in range(2, n - 2):
        # curvature over 8 m: about what a car can still follow
        ax, az, bx, bz = px[i] - px[i - 2], pz[i] - pz[i - 2], px[i + 2] - px[i], pz[i + 2] - pz[i]
        k[i] = 2 * np.arctan2(ax * bz - az * bx, ax * bx + az * bz) / (np.hypot(ax, az) + np.hypot(bx, bz))
    for i in range(n):
        limit[i] = min(MAX_SPEED, np.sqrt((mu[i] + hooked[i]) * 9.81 / max(abs(k[i]), 1e-4)))
    v[0] = min(limit[0], start)
    for i in range(1, n):
        s = v[i - 1]
        side = min(s / limit[i - 1], 1.0)
        left = np.sqrt(max(1.0 - side**4, 0.0))
        # front wheels turned into the bend push backwards too, the tighter the more; so does a rear
        # that hangs out, and the engine has to make up for it
        scrub = 9.81 * mu[i - 1] * side * side * ((1 - rear_share) * np.sin(0.12 + 2.5 * abs(k[i - 1])) + rear_share * np.sin(max(0.10, abs(slip[i - 1]))))
        push = min(accel[int(min(s, 59.0))], traction * left) - scrub - drag * s * s - 9.81 * slope[i]
        v[i] = min(limit[i], np.sqrt(max(s * s + 2 * push * ds[i], 1.0)))
    total = 0.0
    for i in range(n - 2, -1, -1):
        s = v[i + 1]
        side = min(s / limit[i + 1], 1.0)
        slow = max(0.4, brake * np.sqrt(max(1 - side**4, 0.0)) + 9.81 * slope[i])
        v[i] = min(v[i], np.sqrt(s * s + 2 * slow * ds[i + 1]))
        total += 2 * ds[i + 1] / (v[i] + s)
        turn = (k[i + 1] - k[i]) * v[i] * v[i]
        price += FLOW * k[i] * k[i] * ds[i]
        jerk = max(abs(turn) - 2.5, 0.0)                  # a body cannot start turning in no time
        price += jerk * jerk * 0.0025 + turn * turn * 0.00012
    return total + price, total


@njit(cache=True)
def practise(c, hold, sweeps, x, z, rx, rz, lo, hi, mu, slope, slip, drain, rail, accel, brake, traction, rear_share, drag, start):
    n = len(lo)
    v, limit = np.zeros(n), np.zeros(n)
    best, _ = lap(line_of(c, lo, hi), x, z, rx, rz, lo, hi, mu, slope, slip, drain, rail, accel, brake, traction, rear_share, drag, start, v, limit)
    step, laps = 0.8, 0
    while step > 0.015 and laps < sweeps:
        before = best
        for width in (6, 4, 3, 2, 1):      # whole corners first, then details
            for j in range(hold, len(c) - hold):
                for sign in (1.0, -1.0):
                    old = c.copy()
                    for w in range(-width + 1, width):
                        if 0 <= j + w < len(c):
                            c[j + w] += sign * step * (1 - abs(w) / width)
                    now, _ = lap(line_of(c, lo, hi), x, z, rx, rz, lo, hi, mu, slope, slip, drain, rail, accel, brake, traction, rear_share, drag, start, v, limit)
                    laps += 1
                    if now < best - 1e-6:
                        best = now
                        break
                    c[:] = old
        if before - best < 0.01:
            step *= 0.5
    return laps


def find_line(job):
    name, car = job
    a = {k: np.array(q, float) if isinstance(q, list) else float(q) for k, q in car.items() if k != "model"}
    n = len(a["x"])
    mid = (a["lo"] + a["hi"]) / 2
    knots = n // KNOT + 4
    c = np.interp((np.arange(knots) - 1) * KNOT, np.arange(n), mid)
    order = [a[k] for k in ("x", "z", "rx", "rz", "lo", "hi", "mu", "slope", "slip", "drain", "rail", "accel", "brake", "traction", "rear_share", "drag")] + [1.0]
    v, limit = np.zeros(n), np.zeros(n)
    first = lap(line_of(c, a["lo"], a["hi"]), *order, v, limit)[1]
    # A pass is kilometres long and a bend only cares about its neighbours: practise a few bends at a time,
    # starting a little before and stopping a little after the ones being learned.
    laps, size, step = 0, 240 // KNOT, 140 // KNOT
    for _ in range(2):
        for k in range(0, max(knots - 60 // KNOT, 1), step):
            end = min(k + size, knots)
            part = c[k:end].copy()
            i0, i1 = k * KNOT, min((end - 4) * KNOT, n)
            if i1 - i0 < 20:
                break
            here = [q[i0:i1].copy() if isinstance(q, np.ndarray) and len(q) == n else q for q in order]
            here[-1] = 1.0 if k == 0 else 30.0            # already rolling
            laps += practise(part, 1 if end == knots or k == 0 else 4, 400000, *here)
            c[k:end] = part
    line = line_of(c, a["lo"], a["hi"])
    return name, first, lap(line, *order, v, limit)[1], laps, line


def main():
    data = json.load(open(sys.argv[1]))
    who = sys.argv[3] if len(sys.argv) > 3 else ""
    text = open(sys.argv[2]).read()
    keep = [line.rstrip(",") for line in text.splitlines() if line.startswith('"') and 'PackedFloat32Array' in line and who and not line.startswith('"' + who)]
    with Pool() as pool:
        found = pool.map(find_line, sorted(job for job in data["cars"].items() if job[0].startswith(who)), chunksize=1)
    entries = keep
    for name, first, last, laps, line in found:
        print("%-14s middle of the road %.2f s -> own line %.2f s after %d laps" % (name, first, last, laps))
        entries.append('"%s": PackedFloat32Array(%s)' % (name, ", ".join("%.3f" % q for q in line[::2])))
    entries.sort()
    rest = min([text.index(q) for q in ("drifts = ", "gripped = ") if q in text] or [len(text)])   # other people's work
    gripped = text[rest:]
    head = text[:text.index("road_length_m")]
    open(sys.argv[2], "w").write(head + "road_length_m = %r\nlines = {\n%s\n}\n" % (data["road_length"], ",\n".join(entries)) + gripped)


if __name__ == "__main__":
    main()
