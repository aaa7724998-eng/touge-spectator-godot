"""The limit: the fastest way down a road this car has at all, by mathematics (best_lap.py, optimal control with the approved tire and car), nothing held in reserve.
No hand brake. A search from the grip lap ends in the best grip lap: it has to be shown the four-wheel drift once (`drifts`); when that rule is taken away again it stays there.
The whole of Irohazaka, the same rules for both: grip 252.76 s, a four-wheel drift in every bend 252.35 s (to the end of the notes; the finish line is 1 s earlier). As good as equal, the drift a little ahead.
Both are the best found from where the search began: nobody can prove that there is nothing faster.
limit.py ROAD WAY [FROM TO ...]     -> data/notes/ROAD_limit_WAY.pkl. WAY: grip (never shown a drift), four (four-wheel drift in every bend), wild (four, with nothing asked for a
human's sake: rear wheels nearly locked on the way to the bend, the tail thrown the other way first),
real (from `four`: the front tires are used up but never more than that, so that the hands can still correct something. TAKES="front rear metres")"""
import os, pickle, sys, time
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from multiprocessing import Pool
import numpy as np
argv, sys.argv = sys.argv, sys.argv[:1]
import best_lap as bl, notes as nt, skill
STEP, CLEAR = nt.STEP, .10
FRONT, REAR = 1.25, 1.10            # on the way to a bend, wheel by wheel: past that they lock
TAKES = [float(x) for x in os.environ.get('TAKES', '1.0 2.2 .15').split()]      # 'real': front and rear in a bend, m to the barrier
OTHER = np.radians(8)               # so far the tail may swing the other way first


def rules(bends, s, way):
    """drifts, most, out for best_lap.solve"""
    n, row = len(s), lambda m: int(round((m - s[0]) / STEP))
    most, out = np.full((2, n), 9.), np.array([np.full(n, -2.4), np.full(n, 2.4)])
    drifts = [(max(row(b['x']), 2), min(row(b['y'] - 6), n - 2), 1.05, 0.) for b in bends if way != 'grip' and row(b['x']) > 5 and row(b['y']) < n - 5]
    if way == 'wild':
        return drifts, None, None
    most[0], most[1] = 1.6 if way != 'real' else TAKES[0], 1.10
    for b in bends:
        a, z = max(row(b['x'] - 14), 0), min(row(b['y'] + 45), n)
        if z > a:
            most[1, a:z] = 3. if way != 'real' else TAKES[1] if b['hair'] else min(TAKES[1], 1.25)
    for i, b in enumerate(bends):
        a, z = max(row(max(b['x'] - 60, bends[i - 1]['y'] + 15 if i else 0)), 0), min(row(b['y'] - 6), n)
        if z > a:                   # tail out is minus the angle for a right-hander
            out[1 if b['side'] > 0 else 0, a:z] = b['side'] * OTHER
    return drifts, most, out


def piece(job):
    name, way, a, b, bends = job
    s, t0 = np.arange(a, b + .1, STEP), time.time()
    q = nt.ask(name, s); old = pickle.load(open(nt.D + name + '_0.85_1.1.pkl', 'rb'))
    i = np.searchsorted(old['at'], s)
    lap = dict(X=old['X'][:, i], U=old['U'][:, i], step=STEP); gear, clutch = old['gear'][i], old['clutch'][i]
    first, best = float(lap['X'][0, 0]) if a > nt.GRID else nt.START, None
    drifts, most, out = rules(bends, s, way)
    if way == 'real':               # goes on from the four-wheel drift
        lap['X'], lap['U'] = LIMIT['X'][:, i], LIMIT['U'][:, i]; gear, clutch = LIMIT['gear'][i], LIMIT['clutch'][i]; first = float(lap['X'][0, 0]) if a > nt.GRID else nt.START
    for what, dr in ((('grip', ()),) if way == 'grip' else (('real', drifts),) if way == 'real' else (('shown', drifts), ('free', ()))):
        for turn in range(4):
            new = bl.solve(q, (lap['X'], lap['U']), gear, clutch, step=STEP, clear=CLEAR if way != 'real' else TAKES[2], start=first, tries=1200, calm=2e-4, hand_brake=False, drifts=dr, most=most, out=out, seconds=700.)
            wrong = nt.misfits(q, new, gear, a == nt.GRID)
            F = bl.fills(q, new); in_ = [(F[2:, i:j].mean(), F[:2, i:j].mean()) for i, j, _, _ in drifts]
            print('%s %4.0f to %4.0f m, %s: %s, %.2f s (with something in hand %.2f), %d rows in the wrong gear | rear and front in the bends %s | %d tries, %.0f s' % (way, a, b, what, 'ok' if new['ok'] else new['why'], new['t'][-1],
                old['t'][i[-1]] - old['t'][i[0]], wrong, ' '.join('%.1f/%.1f' % x for x in in_), new['tries'], time.time() - t0), flush=True)
            if not new['ok']:
                break
            lap = new
            if best is None or what != best['what'] or (wrong, new['t'][-1]) < (best['wrong'], best['t'][-1]):
                keep = best
                best = dict(new, wrong=wrong, what=what, at=s, before=keep if keep and keep['what'] != what else (keep or {}).get('before'))
            if wrong <= 3:
                break
            gear, clutch = nt.pick(q, new['X'][0], a == nt.GRID)
    return best


if __name__ == '__main__':
    name, way = argv[1:3]
    # `real` goes on from the four-wheel drift, a stretch of it from what is there already
    LIMIT = pickle.load(open(nt.D + name + ('_limit_real.pkl' if len(argv) > 3 else '_limit_four.pkl'), 'rb')) if way == 'real' else None
    end, again = nt.dr.Road(name, 0., 1e6).length, [float(x) for x in argv[3:]]
    bends = [b for b in skill.Skill(name, 'ae86', 1.).bends if b['hair'] or b['y'] - b['x'] > 24]
    pairs = list(zip(again[::2], again[1::2])) or [(a, min(a + nt.LONG, end // 2 * 2)) for a in np.arange(nt.GRID, end - nt.LAP - 60, nt.LONG - nt.LAP)]
    with Pool(int(os.environ.get('JOBS', '4'))) as pool:
        parts = pool.map(piece, [(name, way, a, b, bends) for a, b in pairs], 1)
    if again and way == 'real':     # laid into the lap that is there
        cut = lambda p, lo, hi: {k: p[k][..., (p['at'] >= lo) & (p['at'] <= hi)] for k in ('X', 'U', 'gear', 'clutch', 'at')}
        last, all_ = 0., []
        for (a, b), p in zip(pairs, parts):
            all_ += [dict(cut(LIMIT, last, a + 180), old=1), cut(p, a, b)]; last = b - 220
        parts, again = [*all_, dict(cut(LIMIT, last, 1e9), old=1)], None
    out = nt.D + name + '_limit_%s%s.pkl' % (way, '_part' if again else '')
    pickle.dump(parts if again else dict(nt.join(parts, lambda s: nt.dr.Road(name, 0., 1e6).get('curv', s)), road=name, full=None, clear=CLEAR), open(out, 'wb'))
    if not again:
        print('%s: %.2f s' % (way, pickle.load(open(out, 'rb'))['t'][-1]))
