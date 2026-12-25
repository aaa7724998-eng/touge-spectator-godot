#!/usr/bin/env python3
"""Slide or grip? Compares two runs of the same driver, one sliding wherever the car can and one never
(tools/solo_lab.gd --both-ways), and keeps a slide only in the bends where it was quicker.

usage: learn_slides.py build/slides resources/tracks
"""
import bisect, csv, glob, os, re, sys

BEFORE_M, AFTER_M = 25, 70   # the throw before the bend, and what the exit speed is worth after it


def clock(path):
    rows = list(csv.DictReader(open(path)))
    at, t = [float(r["m"]) for r in rows], [float(r["t"]) for r in rows]

    def when(m):
        i = min(max(bisect.bisect(at, m), 1), len(at) - 1)
        return t[i - 1] + (t[i] - t[i - 1]) * (m - at[i - 1]) / max(at[i] - at[i - 1], 1e-6)
    return when, at[-1]


def main():
    found = {}
    for path in sorted(glob.glob(sys.argv[1] + "/*.bends")):
        driver, road, way = re.match(r"([a-z]+)_(\w+)_(dh|uh)\.bends", os.path.basename(path)).groups()
        slide, end = clock("%s/%s_slide_%s_%s.csv" % (sys.argv[1], driver, road, way))
        grip, _ = clock("%s/%s_grip_%s_%s.csv" % (sys.argv[1], driver, road, way))
        bends = [tuple(map(int, line.split(","))) for line in open(path).read().split()]
        gains = []
        for a, b in bends:
            a0, b1 = max(a - BEFORE_M, 1), min(b + AFTER_M, end)
            gains.append((grip(b1) - grip(a0)) - (slide(b1) - slide(a0)))
        found.setdefault(road, {})["%s_%s" % (driver, way)] = [a for (a, _), g in zip(bends, gains) if g <= 0]
        print("%-10s %-10s %s: slides %d of %d | won by sliding, s: %s" % (
            driver, road, way, sum(g > 0 for g in gains), len(bends), " ".join("%+.2f" % g for g in gains)))
    for road, drivers in found.items():
        path = "%s/%s_practiced.tres" % (sys.argv[2], road)
        text = re.sub(r"gripped = \{.*?\n\}\n", "", open(path).read(), flags=re.S)
        rows = ",\n".join('"%s": PackedInt32Array(%s)' % (k, ", ".join(map(str, v))) for k, v in sorted(drivers.items()))
        open(path, "w").write(text + "gripped = {\n%s\n}\n" % rows)


if __name__ == "__main__":
    main()
