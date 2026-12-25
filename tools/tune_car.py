#!/usr/bin/env python3
"""Picks the parts that were quicker on each road. usage: tune_car.py build/tuning/times.txt resources/vehicles/CAR.tres"""
import re, sys

WORTH_S = 0.10   # less than this is noise


def main():
    setups = {}
    runs = {}
    for line in open(sys.argv[1]):
        part, way, _, _, road = line.split()[:5]
        took, hits = re.search(r"([\d.]+) s, wall hits (\d+)", line).groups()
        runs.setdefault("%s_%s" % (road, way), {}).setdefault(part, []).append(float(took) + 5 * int(hits))
    roads = {road: {part: sum(t) / len(t) for part, t in parts.items()} for road, parts in runs.items()}
    for road, times in sorted(roads.items()):
        base, best = times.pop("AS_BUILT"), {}
        for part, took in times.items():
            group = part.split("_")[0]
            if took < base - WORTH_S and took < best.get(group, (1e9,))[0]:
                best[group] = (took, part)
        setups[road] = [p for _, p in best.values()]
        print("%-14s %s -> %s" % (road, " ".join("%s %+.2f" % (p, t - base) for p, t in sorted(times.items())), setups[road]))
    text = re.sub(r"setups = \{.*?\n\}\n", "", open(sys.argv[2]).read(), flags=re.S)
    rows = ",\n".join('"%s": [%s]' % (k, ", ".join('"%s"' % p for p in v)) for k, v in sorted(setups.items()))
    text = text.replace("front_weight = ", "setups = {\n%s\n}\nfront_weight = " % rows, 1)
    open(sys.argv[2], "w").write(text)


if __name__ == "__main__":
    main()
