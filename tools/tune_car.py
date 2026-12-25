#!/usr/bin/env python3
"""Picks the parts that were quicker on each road. usage: tune_car.py build/tuning resources/vehicles/CAR.tres"""
import glob, os, re, sys

WORTH_S = 0.10   # less than this is noise


def main():
    setups = {}
    for path in sorted(glob.glob(sys.argv[1] + "/*.txt")):
        road, way = os.path.basename(path)[:-4].rsplit("_", 1)
        times, seen = {}, {}
        for line in open(path):
            parts, rest = line.split(" ", 1)
            pair = parts.split("/")
            car = seen.get(parts, 0)      # the lab prints the first car first
            seen[parts] = car + 1
            took, hits = re.search(r"([\d.]+) s, wall hits (\d+)", rest).groups()
            # The two cars start from different sides of the road: only compare like with like.
            times.setdefault(pair[car], []).append(float(took) + 5 * int(hits))
        mean = {part: sum(t) / len(t) for part, t in times.items()}
        base, best = mean.pop(""), {}
        for part, took in mean.items():
            group = part.split("_")[0]
            if took < base - WORTH_S and took < best.get(group, (1e9,))[0]:
                best[group] = (took, part)
        setups["%s_%s" % (road, "dh" if way == "0" else "uh")] = [p for _, p in best.values()]
        print("%-14s %s -> %s" % (road + way, " ".join("%s %+.2f" % (p, t - base) for p, t in sorted(mean.items())), setups["%s_%s" % (road, "dh" if way == "0" else "uh")]))
    text = re.sub(r"setups = \{.*?\n\}\n", "", open(sys.argv[2]).read(), flags=re.S)
    rows = ",\n".join('"%s": [%s]' % (k, ", ".join('"%s"' % p for p in v)) for k, v in sorted(setups.items()))
    text = text.replace("front_weight = ", "setups = {\n%s\n}\nfront_weight = " % rows, 1)
    open(sys.argv[2], "w").write(text)


if __name__ == "__main__":
    main()
