"""The notes of one driver for a whole road, for the game: the fastest lap, and what hands and feet do when the car is a little off it.
notes.py ROAD FRONT REAR [CLEAR [CAR [FROM TO ...]]]    -> data/notes/ROAD_FRONT_REAR.pkl (CAR: ae86, r32; FROM TO: only these pieces, joined into the lap that is there). No hand brake: the quickest way holds it half on with the
foot on the gas all through a bend, which no driver does. FRONT, REAR: how hard the tires may work at most, 1 is where they hold best.
A lap that uses all of it cannot be followed: past 1 a wheel locks at once, and nothing is left to put a small mistake right. At .85
a front tire still holds 98 %. CLEAR: metres kept to the barrier.

A road of five kilometres at once takes hours, so it is searched in pieces of 800 m that overlap by 300 m, each from nothing (along the
middle of the road, slowly, like lap_new.py). What happens far from the ends of a piece does not depend on them: they are joined there."""
import sys, os, time, pickle
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from multiprocessing import Pool
import numpy as np, drive as dr, best_lap as bl
ROAD_GRIP = float(os.environ.get('ROAD_GRIP', 1.))
D = os.path.dirname(os.path.abspath(__file__)) + '/data/notes/' + ('' if ROAD_GRIP == 1. else 'grip_%g/' % ROAD_GRIP)      # ROAD_GRIP=.8 in front: another road
GRID, STEP, START = 28.0, 2.0, 3.0      # metres where the car stands, metres, m/s: the slowest the search can start with
LONG, LAP = 800.0, 300.0
CAR = sys.argv[5] if len(sys.argv) > 5 else 'ae86'
TRIES = 500 if CAR == 'ae86' else 1000        # turbos and a second driven axle take longer to find


def ask(name, s):
    r = dr.Road(name, 0.0, 1e6)
    m, e = dr.who(CAR)
    return dict(model=m, engine=e, soften=False, **{k: r.get(k, s) for k in ('curv', 'slope', 'width')})


def pick(q, v, grid, short=1.5):
    """Gear and clutch for every place from the speed. Nobody shifts up for a second or so before braking: the engine has to turn a little
    longer then, up to where it gives nothing more."""
    gear, _ = bl.gears(q, dict(X=[v], step=STEP), [(0, len(v))] if grid else ())
    gear[:next((i for i in range(len(v)) if gear[i] > 0), 0)] = 0
    if grid:                        # first is for the start only
        up = int(np.argmax(gear > 0))
        gear[up:] = np.maximum(gear[up:], 1)
    e = q['engine']
    turns = v * e['final'] / q['model']['tire']['radius'] * 30 / np.pi
    for i in range(1, len(v)):      # and down only when the lower gear does not turn too fast, as in ../follow.py
        while gear[i] < gear[i - 1] and turns[i] * e['gears'][gear[i]] > q['model'].get("hands", (0, 0, 0, 7000.))[3] - 100:
            gear[i] += 1
    end = [(e['red'] + 100) * np.pi / 30 / (g * e['final'] / q['model']['tire']['radius']) for g in e['gears']]
    i = 1
    while i < len(v):
        if gear[i] > gear[i - 1]:
            j = i
            while j < len(v) and gear[j] > gear[i - 1]:
                j += 1
            if j < len(v) and (STEP / v[i:j]).sum() < short and v[i:j].max() < end[gear[i - 1]]:
                gear[i:j] = gear[i - 1]
        i += 1
    clutch = np.ones(len(v))
    for i in np.flatnonzero(np.diff(gear) > 0):
        clutch[i + 1:i + 1 + max(1, int(round(bl.SHIFT_S * v[i] / STEP)))] = 0
    return gear, clutch


def misfits(q, lap, gear, grid):
    """Places where the gear does harm: the engine is at its end though the next gear would pay (a lap in too low a
    gear creeps up to just there and never past it), the gear below would still have done, or the hand
    is back at the lever within a second"""
    e, v, gas = q['engine'], lap['X'][0], lap['U'][1] > .5
    ratio = np.append(e['gears'], 1e9)
    turns = v * e['final'] / q['model']['tire']['radius'] * 30 / np.pi
    after, at = np.append(np.flatnonzero(np.diff(gear)) + 1, len(gear)), np.append(0, np.cumsum(STEP / v))
    hasty = sum(j - i for i, j in zip(after, after[1:]) if gear[i] > gear[i - 1] and j < len(gear) and gear[j] < gear[i] and at[j] - at[i] < 1.0)
    return int(hasty + (gas & ((turns * ratio[gear] > e['shift'] + 50) & (pick(q, v, grid)[0] > gear) | (gear > 1) & (turns * ratio[gear - 1] < q['model'].get('hands', (0, 0, 0, 7000.))[3] - 200))).sum())


def piece(job):
    name, full, clear, a, b = job
    s = np.arange(a, b + .1, STEP)
    q, t0 = ask(name, s), time.time()
    k, n = q['curv'], len(s)
    v = np.minimum(np.sqrt(.3 * 9.81 / np.maximum(abs(k), 1e-3)), 60 / 3.6)
    first = START if a == GRID else 8.0
    v = np.minimum(v, np.sqrt(first ** 2 + 2 * 2.0 * STEP * np.arange(n)))
    X, U = np.zeros((bl.NX + bl.more(q['model'], q['engine']), n)), np.zeros((bl.NU, n))
    X[0], X[2], X[9:17] = v, v * k, 1.
    U[0], U[1], U[9] = q['model']['wheelbase'] * k, .3, v * v * k / 9.81
    slow = dict(X=X, U=U, step=STEP)
    # The gears of the first round belong to a fair guess of the real speed, not to the slow start of the search: a lap searched in
    # second gear all along can never get fast enough to ask for third
    fast = np.minimum(np.sqrt(.8 * ROAD_GRIP * 9.81 / np.maximum(abs(k), 1e-3)), 60.)
    fast[0] = first
    for j in range(1, n):
        fast[j] = min(fast[j], np.sqrt(fast[j - 1] ** 2 + 2 * STEP * min(5., (95. if CAR == 'ae86' else 170.) / fast[j - 1])))
    for j in range(n - 2, -1, -1):
        fast[j] = min(fast[j], np.sqrt(fast[j + 1] ** 2 + 2 * STEP * 6.5 * ROAD_GRIP))
    gear, clutch = pick(q, fast, a == GRID)
    out, best = slow, None
    for i in range(6):
        new = bl.solve(q, (out['X'], out['U']), gear, clutch, step=STEP, clear=clear, start=first, tries=TRIES, calm=1e-3, hand_brake=False, full=full)
        wrong = misfits(q, new, gear, a == GRID)
        print('%s %s, %4.0f to %4.0f m, round %d: %s, %.2f s, %d m in the wrong gear | %d tries, %.0f s' % (name, full, a, b, i, 'ok' if new['ok'] else new['why'], new['t'][-1], wrong * STEP, new['tries'], time.time() - t0), flush=True)
        if new['ok'] and (best is None or wrong < best['wrong']):
            best = dict(new, wrong=wrong)
        if new['ok'] and wrong <= 3:
            break
        if new['ok']:
            out, (gear, clutch) = new, pick(q, new['X'][0], a == GRID)
        elif out is not slow:       # stuck on the way from the last lap to this one: the same gears again, from the slow start
            out = slow
        else:
            fast = fast * .97
            gear, clutch = pick(q, fast, a == GRID)
    out = best or dict(new, wrong=wrong)
    out['ok'] = out['ok'] and out['wrong'] <= 5
    if os.environ.get('PIECES'):
        pickle.dump(dict(out, at=s), open('%s/%s_%d_%d.pkl' % (os.environ['PIECES'], CAR, a, b), 'wb'))
    return dict(out, at=s)


def join(parts, curv, after=100, before=60):
    """from piece to piece where they agree best, 100 m after one begins and 60 before the other ends at least"""
    out = {k: parts[0][k] for k in ('X', 'U', 'gear', 'clutch', 'at')}
    for p in parts[1:]:
        both = np.arange(p['at'][0] + (0 if 'old' in p else after), min(out['at'][-1] - before, p['at'][-1]) + 1, STEP)
        i, j = np.searchsorted(out['at'], both), np.searchsorted(p['at'], both)
        unit = np.array([.5, .02, .05, .2, .02])[:, None]
        far = (((out['X'][:5, i] - p['X'][:5, j]) / unit) ** 2).sum(0) + (np.abs(out['U'][:1, i] - p['U'][:1, j]) / .02).sum(0) + 100 * (out['gear'][i] != p['gear'][j])
        c = int(np.argmin(far))
        print('joined at %.0f m, apart there: %s' % (both[c], np.round(out['X'][:5, i[c]] - p['X'][:5, j[c]], 3)))
        out = {k: np.concatenate([out[k][..., :i[c]], p[k][..., j[c]:]], axis=-1) for k in out}
    ds = out['X'][0] * np.cos(out['X'][4] + out['X'][1]) / (1 - out['X'][3] * curv(out['at']))
    out['t'] = np.r_[0, np.cumsum(STEP * (1 / ds[1:] + 1 / ds[:-1]) / 2)]
    return dict(out, step=STEP)


if __name__ == '__main__':
    name, full, clear = sys.argv[1], (float(sys.argv[2]), float(sys.argv[3])), float(sys.argv[4]) if len(sys.argv) > 4 else .2
    end = dr.Road(name, 0.0, 1e6).length
    starts = np.arange(GRID, end - LAP - 60, LONG - LAP)
    again, name_of = [float(x) for x in sys.argv[6:]], D + ('' if CAR == 'ae86' else CAR + '_') + '%s_%g_%g.pkl' % (name, *full)
    pairs = list(zip(again[::2], again[1::2])) or [(a, min(a + LONG, end // 2 * 2)) for a in starts]
    with Pool(int(os.environ.get('JOBS', '4'))) as pool:
        parts = pool.map(piece, [(name, full, clear, a, b) for a, b in pairs], 1)
    os.makedirs(D, exist_ok=True)
    if again:                       # what lies between them comes from the lap that is there
        old, mixed = pickle.load(open(name_of, 'rb')), []
        cut = lambda a, b: dict({k: old[k][..., (old['at'] >= a) & (old['at'] <= b)] for k in ('X', 'U', 'gear', 'clutch', 'at')}, old=1)
        for i, p in enumerate(parts):
            if mixed and p['at'][0] > mixed[-1]['at'][-1] - LAP / 3:
                mixed.append(cut(mixed[-1]['at'][-1] - LAP / 2, p['at'][0] + LAP / 3 + 60))
            elif not mixed and p['at'][0] > GRID:
                mixed.append(cut(GRID, p['at'][0] + LAP / 3 + 60))
            mixed.append(p)
        mixed.append(cut(mixed[-1]['at'][-1] - LAP / 2, 1e9))
        parts, good = mixed, parts
    out = dict(join(parts, lambda s: dr.Road(name, 0.0, 1e6).get('curv', s)), road=name, full=full, clear=clear)
    pickle.dump(out, open(name_of, 'wb'))
    print('%.1f s, %.0f..%.0f km/h, angle most %.1f, all pieces ok: %s' % (out['t'][-1], out['X'][0, 30:].min() * 3.6, out['X'][0].max() * 3.6, np.degrees(abs(out['X'][1])).max(), all(p['ok'] for p in (good if again else parts))))
