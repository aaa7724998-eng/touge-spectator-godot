"""A measured modern street tire (P225/60R16) beside ours. Points read out of the vector figure 4 of SAE 2009-01-0102
(Brach), which prints Salaani's measurements, SAE 2007-01-0816.  tire_data.py F4.json FONT OUT.png"""
import json, sys
import numpy as np
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm

def ours(deg, peak=8., full=3., kinetic=.78):
    rub = np.asarray(deg) / peak
    u = np.clip((rub - 1) / (full - 1), 0, 1)
    return 1 - (1 - np.minimum(rub, 1)) ** 2 - (1 - kinetic) * u * u * (3 - 2 * u)

def measured(path):
    a = np.array([p for w, _, q in json.load(open(path)) if w < .1 for p in q])
    ang, f = np.abs((a[:, 0] - 84.96) / 181.44 * 180 - 90), np.abs(-(a[:, 1] - 607.83) / 122.22 * 20000)
    out, grid = {}, np.arange(1, 28.1, 1.)
    for load, start in ((2050, 2400), (4096, 4250)):          # follow one load at a time, from its top outwards and inwards
        y = np.full(len(grid), np.nan); k = 9
        for order in (range(k, len(grid)), range(k - 1, -1, -1)):
            last = start
            for i in order:
                near = f[(np.abs(ang - grid[i]) < .35) & (np.abs(f - last) < (260 if grid[i] > 7 else 420))]
                if len(near) < 3: break
                last = y[i] = near.mean()
        out[load] = y
    return grid, out

if __name__ == "__main__":
    grid, m = measured(sys.argv[1]); font = lambda s: fm.FontProperties(fname=sys.argv[2], size=s)
    share = {k: v / np.nanmax(v) * 100 for k, v in m.items()}
    print("deg ", *grid.astype(int)); print("ours", *np.round(ours(grid) * 100).astype(int))
    for k in m: print(k, "peak at", grid[np.nanargmax(m[k])], "mu %.2f" % (np.nanmax(m[k]) / k), *np.round(share[k]))
    lo, hi = np.fmin(*share.values()), np.fmax(*share.values()); ok = grid >= 7      # below that the printed curves lie on top of each other
    fig, (a, b) = plt.subplots(2, 1, figsize=(6.4, 9.6), dpi=200, gridspec_kw=dict(height_ratios=[1.25, 1], hspace=.42))
    x = np.linspace(0, 28, 300)
    a.fill_between(grid[ok], lo[ok], hi[ok], color="#257de0", alpha=.18, lw=0); a.plot(grid[ok], ((lo + hi) / 2)[ok], color="#257de0", lw=2)
    a.plot(x, ours(x) * 100, color="#f47230", lw=2)
    a.text(28, 98.2, "現代街胎（實測）", fontproperties=font(12), color="#191919", ha="right"); a.text(27.8, 73.2, "我原本填的", fontproperties=font(12), color="#191919", ha="right")
    a.plot([18.6, 19.8], [99.4, 99.4], color="#257de0", lw=3); a.plot([21.4, 22.6], [74.6, 74.6], color="#f47230", lw=3)
    a.set_ylim(40, 106); a.set_xlim(0, 28.5); a.set_xticks(range(0, 29, 4)); a.set_yticks(range(40, 101, 10))
    a.set_title("輪胎側滑越多，還剩多少抓地力（最大＝100）", fontproperties=font(14), loc="left", color="#191919", pad=12)
    a.set_xlabel("輪胎側滑角度（度）　淺藍＝輕壓到重壓的範圍", fontproperties=font(11), color="#666666")
    t = np.array([30, 80]); b.plot(t, 1.070 - .003967 * t, color="#257de0", lw=2)
    for q in t: b.plot(q, 1.070 - .003967 * q, "o", color="#257de0", ms=8); b.text(q, 1.070 - .003967 * q + .045, "%.2f" % (1.070 - .003967 * q), ha="center", fontsize=12, color="#191919")
    b.set_ylim(.5, 1.1); b.set_xlim(25, 85)
    b.set_title("甩尾時後胎越熱，抓地力越低（實車）", fontproperties=font(14), loc="left", color="#191919", pad=12)
    b.set_xlabel("後胎表面溫度（°C）", fontproperties=font(11), color="#666666")
    for c in (a, b):
        c.grid(axis="y", color="#e6e6e6", lw=.8); c.set_axisbelow(True); c.tick_params(colors="#666666", length=0)
        for s in c.spines.values(): s.set_visible(False)
    fig.savefig(sys.argv[3], bbox_inches="tight", facecolor="white", pad_inches=.25)
