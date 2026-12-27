"""The notes of one driver for a whole road, for the game: the fastest lap, and what hands and feet do when the car is a little off it.
notes.py ROAD FRONT REAR [CLEAR]    -> data/notes/ROAD_FRONT_REAR.pkl. No hand brake: the quickest way holds it half on with the
foot on the gas all through a bend, which no driver does. FRONT, REAR: how hard the tires may work at most, 1 is where they hold best.
A lap that uses all of it cannot be followed: past 1 a wheel locks at once, and nothing is left to put a small mistake right. At .85
a front tire still holds 98 %. CLEAR: metres kept to the barrier.

A road of five kilometres at once takes hours, so it is searched in pieces of 800 m that overlap by 300 m, each from nothing (along the
middle of the road, slowly, like lap_new.py). What happens far from the ends of a piece does not depend on them: they are joined there."""
import sys, os, time, pickle
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from multiprocessing import Pool
import numpy as np, drive as dr, best_lap as bl
D = os.path.dirname(os.path.abspath(__file__)) + '/data/notes/'
GRID, STEP, START = 28.0, 2.0, 3.0      # metres where the car stands, metres, m/s: the slowest the search can start with
LONG, LAP = 800.0, 300.0


def ask(name, s):
    r = dr.Road(name, 0.0, 1e6)
    m, e = dr.ae86()
    return dict(model=m, engine=e, soften=False, **{k: r.get(k, s) for k in ('curv', 'slope', 'width')})


def piece(job):
    name, full, clear, a, b = job
    s = np.arange(a, b + .1, STEP)
    q, t0 = ask(name, s), time.time()
    k, n = q['curv'], len(s)
    v = np.minimum(np.sqrt(.3 * 9.81 / np.maximum(abs(k), 1e-3)), 60 / 3.6)
    first = START if a == GRID else 8.0
    v = np.minimum(v, np.sqrt(first ** 2 + 2 * 2.0 * STEP * np.arange(n)))
    X, U = np.zeros((bl.NX, n)), np.zeros((bl.NU, n))
    X[0], X[2], X[9:] = v, v * k, 1.
    U[0], U[1], U[9] = q['model']['wheelbase'] * k, .3, v * v * k / 9.81
    out = dict(X=X, U=U, step=STEP)
    for i in range(4):
        gear, clutch = bl.gears(q, out, [(0, 30)] if a == GRID else ())
        if i and (gear == out['gear']).all() and (clutch == out['clutch']).all():
            break
        new = bl.solve(q, (out['X'], out['U']), gear, clutch, step=STEP, clear=clear, start=first, tries=500, calm=1e-3, hand_brake=False, full=full)
        print('%s %s, %4.0f to %4.0f m, round %d: %s, %.2f s | %d tries, %.0f s' % (name, full, a, b, i, 'ok' if new['ok'] else new['why'], new['t'][-1], new['tries'], time.time() - t0), flush=True)
        if not new['ok'] and i and out.get('ok'):
            break
        out = new
    return dict(out, at=s)


def join(parts, curv):
    """from piece to piece where they agree best, 100 m after one begins and 60 before the other ends at least"""
    out = {k: parts[0][k] for k in ('X', 'U', 'gear', 'clutch', 'at')}
    for p in parts[1:]:
        both = np.arange(p['at'][0] + 100, min(out['at'][-1], p['at'][-1]) - 60, STEP)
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
    with Pool(int(os.environ.get('JOBS', '4'))) as pool:
        parts = pool.map(piece, [(name, full, clear, a, min(a + LONG, end // 2 * 2)) for a in starts], 1)
    os.makedirs(D, exist_ok=True)
    out = dict(join(parts, lambda s: dr.Road(name, 0.0, 1e6).get('curv', s)), road=name, full=full, clear=clear)
    pickle.dump(out, open(D + '%s_%g_%g.pkl' % (name, *full), 'wb'))
    print('%.1f s, %.0f..%.0f km/h, angle most %.1f, all pieces ok: %s' % (out['t'][-1], out['X'][0, 30:].min() * 3.6, out['X'][0].max() * 3.6, np.degrees(abs(out['X'][1])).max(), all(p['ok'] for p in parts)))
