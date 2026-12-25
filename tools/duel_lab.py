"""Sums up tools/duel_lab.gd: how the car behind drives, per chaser, per road and overall."""
import json
import sys

runs = []
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("DUEL "):
            runs.append(json.loads(line[5:]))


def report(name, some):
    def total(key):
        return sum(r.get(key, 0.0) for r in some)

    def mean(kind, key):
        return total(f"{kind}_brake_{key}") / max(total(f"{kind}_pairs"), 1)

    n = len(some)
    print(
        f"{name:<10} follow {mean('follow', 'dt'):+.2f}s |{mean('follow', 'abs_dt'):.2f}| {mean('follow', 'dm'):+5.1f}m"
        f" | pass {mean('pass', 'dt'):+.2f}s {mean('pass', 'dm'):+5.1f}m later {100 * total('pass_later') / max(total('pass_pairs'), 1):.0f}% of {total('pass_pairs'):.0f}"
        f" | bumps {total('bumps') / n:.1f} ({total('bump_s') / n:.1f}s, worst {max(r.get('bump_mps', 0) for r in some):.1f} m/s)"
        f" | beside {total('beside_s') / n:.1f}s corners {total('beside_corners') / n:.1f}"
        f" | attacks {total('attacks') / n:.1f} passes {total('passes') / n:.1f}"
        f" | near {total('near_s') / n:.0f}s washing {100 * total('front_slide_s') / max(total('near_s'), 1):.1f}%"
        f" wags {60 * total('wags') / max(total('near_s'), 1):.1f}/min walls {total('walls') / n:.1f}"
        f" understeer {total('understeer') / n:.1f} cracked {total('cracked') / n:.1f}"
        f" | {total('time_s') / n:.1f}s"
    )


print("(follow/pass = when and where the chaser brakes compared with the leader)")
for who in ("fujiwara", "nakazato", "shingo", "kogashiwa"):
    report(who, [r for r in runs if r["chase"] == who])
for track in sorted({r["track"] for r in runs}):
    wins = {}
    for r in runs:
        if r["track"] == track:
            wins[r["winner"]] = wins.get(r["winner"], 0) + 1
    report(track, [r for r in runs if r["track"] == track])
    print(" " * 11 + "wins " + "  ".join(f"{k} {v}" for k, v in sorted(wins.items())))
report("ALL", runs)
