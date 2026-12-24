#!/usr/bin/env python3
"""Corner-by-corner report on the CSV files of tools/solo_lab.gd.

usage: solo_lab.py DIR [--corners] [--plot OUT.png DRIVER_dh FROM_M TO_M]
Per corner: how much road is used (out / in / out), speed at the slowest point, lateral g there, share of the
tires' grip used, slip angle, and how often the tail or the wheel changes its mind.
"""
import csv, glob, os, sys


def load(path):
    with open(path) as f:
        rows = [{k: (v if k == "phase" else float(v)) for k, v in r.items()} for r in csv.DictReader(f)]
    return rows


def corners(rows, limit=0.012):
    """Stretches of road that keep bending one way, at least 12 m long."""
    found, start = [], None
    for i, r in enumerate(rows):
        bend = abs(r["curv"]) > limit
        if start is not None and (not bend or r["curv"] * rows[start]["curv"] < 0):
            if rows[i - 1]["m"] - rows[start]["m"] > 12:
                found.append((start, i - 1))
            start = None
        if bend and start is None:
            start = i
    return found


def turns(values, dead):
    """Direction changes larger than the dead band: 1 = up and down once, as a clean corner should be."""
    count, way, extreme = 0, 0, values[0]
    for v in values:
        if way >= 0 and v < extreme - dead:
            count += way != 0
            way, extreme = -1, v
        elif way <= 0 and v > extreme + dead:
            count += way != 0
            way, extreme = 1, v
        elif (way >= 0 and v > extreme) or (way <= 0 and v < extreme):
            extreme = v
    return count


def path_curvature(rows, i, reach=5):
    """Curvature of the path really driven: the road's bend at that offset plus the car's own movement across it."""
    p, q, r = rows[max(i - reach, 0)], rows[i], rows[min(i + reach, len(rows) - 1)]
    across = (r["lat"] - 2 * q["lat"] + p["lat"]) / max(((r["m"] - p["m"]) / 2) ** 2, 1)
    return q["curv"] / max(1 - q["curv"] * q["lat"], 0.4) + across


def corner_stats(rows, a, b):
    side = 1.0 if rows[a]["curv"] > 0 else -1.0
    part = rows[a:b + 1]
    before = rows[max(a - 18, 0):a + 3]
    after = rows[b - 2:b + 19]
    wide = rows[max(a - 15, 0):b + 25]
    peak = max(abs(r["curv"]) for r in part)
    slow = min(part, key=lambda r: r["v"])
    share = lambda r: r["lat"] * side / (r["width"] / 2 - 0.95)    # 1 = inside wall, -1 = outside
    slips = [r["slip"] * side for r in wide]
    return dict(m=part[0]["m"], length=part[-1]["m"] - part[0]["m"], radius=1 / peak, vmin=slow["v"] * 3.6,
                line_r=1 / max(max(abs(r["line_curv"]) for r in part), 1e-4),
                g=max(r["v"] ** 2 * abs(path_curvature(rows, i)) for i, r in enumerate(rows[a:b + 1], a)) / 9.81,
                out_in=min(map(share, before)), apex=max(map(share, part)), out_out=min(map(share, after)),
                off=sum(abs(r["lat"] - r["line"]) for r in part) / len(part),
                use=sum(r["use"] for r in part) / len(part),
                slip=max(-min(slips), max(slips)), counter=max(0.0, min(-min(slips), max(slips))), assist=sum(abs(r["assist"]) for r in part) / len(part),
                slip_turns=turns(slips, 3.0), steer_turns=turns([r["steer"] for r in wide], 0.12),
                time=part[-1]["t"] - part[0]["t"],
                coast=sum(r["throttle"] < 0.1 and r["brake"] < 0.05 for r in wide) / len(wide))


def main():
    folder = sys.argv[1]
    if "--plot" in sys.argv:
        return plot(folder, *sys.argv[sys.argv.index("--plot") + 1:])
    print("%-14s %-8s %3s %5s %5s | out  in  out | off  use  slip  ctr  tail wheel coast help" % ("run", "corner", "n", "km/h", "lat g"))
    for path in sorted(glob.glob(os.path.join(folder, "*.csv"))):
        rows = load(path)
        stats = [corner_stats(rows, a, b) for a, b in corners(rows)]
        groups = [("hairpin", [c for c in stats if c["radius"] < 25]), ("medium", [c for c in stats if 25 <= c["radius"] < 50]),
                  ("fast", [c for c in stats if c["radius"] >= 50])]
        if "--corners" in sys.argv:
            groups = [("%dm R%d" % (c["m"], c["radius"]), [c]) for c in stats]
        for name, cs in groups:
            if not cs:
                continue
            avg = lambda k: sum(c[k] for c in cs) / len(cs)
            print("%-14s %-8s %3d %5.0f %5.2f | %4.1f %4.1f %4.1f | %.2f %.2f %5.1f %4.1f %5.1f %4.1f %4.0f%% %4.1f" % (
                os.path.basename(path)[:-4], name, len(cs), avg("vmin"), avg("g"), avg("out_in"), avg("apex"), avg("out_out"), avg("off"),
                avg("use"), avg("slip"), avg("counter"), avg("slip_turns"), avg("steer_turns"), avg("coast") * 100, avg("assist")))


def plot(folder, out, run, lo, hi):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    rows = [r for r in load(os.path.join(folder, run + ".csv")) if float(lo) <= r["m"] <= float(hi)]
    x = [r["m"] for r in rows]
    fig, ax = plt.subplots(4, 1, figsize=(15, 13), sharex=True)
    ax[0].plot(x, [r["width"] / 2 for r in rows], "k", x, [-r["width"] / 2 for r in rows], "k")
    ax[0].plot(x, [r["lat"] for r in rows], label="driven"); ax[0].plot(x, [r["line"] for r in rows], "--", label="planned")
    ax[0].plot(x, [r["curv"] * 60 for r in rows], ":", label="curvature x60"); ax[0].set_ylabel("lateral m (+right)")
    ax[1].plot(x, [r["v"] * 3.6 for r in rows], label="km/h"); ax[1].plot(x, [min(r["target"] * 3.6, 160) for r in rows], "--", label="target")
    ax[2].plot(x, [r["slip"] for r in rows], label="slip"); ax[2].plot(x, [r["want_slip"] for r in rows], "--", label="wanted slip")
    ax[3].plot(x, [r["steer"] for r in rows], label="steer"); ax[3].plot(x, [r["throttle"] for r in rows], label="throttle")
    ax[3].plot(x, [-r["brake"] for r in rows], label="-brake"); ax[3].plot(x, [r["use"] for r in rows], ":", label="grip use")
    for a in ax:
        a.legend(loc="upper right"); a.grid(alpha=.3)
    fig.suptitle(run); fig.tight_layout(); fig.savefig(out, dpi=70)


if __name__ == "__main__":
    main()
