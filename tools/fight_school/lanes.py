"""Two cars side by side: each has half of the road, all the way down. The outside of one bend is then the inside of the next, nobody has to change
sides. For every car the fastest lap that stays on the right half, and the one on the left: what the narrower room costs comes out of the car.
A driver mixes them with the free lap (../fight.py): from the line they like to the half they have to keep to.
lanes.py CAR right|left [FROM TO ...]     -> data/notes/..._right.pkl, searched in the pieces of notes.py, from the free lap pushed over"""
import os, pickle, sys, time
from multiprocessing import Pool
import numpy as np
CAR, SIDE = sys.argv[1], sys.argv[2]
LESS = float(os.environ.get('LESS', 0))         # so much less of the tires: fast bends that are lost when somebody drives them
ARGS, sys.argv = sys.argv[3:], [sys.argv[0], 'irohazaka_dh', '.8' if CAR == 'r32' else '.85', '1.0' if CAR == 'r32' else '1.1', '.2', CAR]
import notes as no
import best_lap as bl, drive as dr, person

ROAD, FULL, CLEAR = 'irohazaka_dh', (float(sys.argv[2]), float(sys.argv[3])), .2
NAME = person.WAYS[CAR]['grip']
FREE = pickle.load(open(person.NOTES + NAME + '.pkl', 'rb'))
LANE = dict(right=1, left=-1)[SIDE]
LONG, ON = 500., 280.           # m: short pieces are found in half a minute, long ones often not at all
KEPT = person.HERE + '/fight_school/data/lanes/%s_%s_%d.pkl'


def piece(job):
    a, b = job; kept = KEPT % (CAR, SIDE, a)
    if os.path.exists(kept) and not ARGS:
        return pickle.load(open(kept, 'rb'))
    global FULL, CLEAR
    FULL, CLEAR = (FULL[0] - LESS, FULL[1] - LESS), CLEAR + LESS * 2
    s, t0 = np.arange(a, b + .1, no.STEP), time.time(); q = no.ask(ROAD, s)
    i = int(round((a - FREE['at'][0]) / 2)); j = i + len(s)
    X, U, gear, clutch = FREE['X'][:, i:j].copy(), FREE['U'][:, i:j].copy(), FREE['gear'][i:j], FREE['clutch'][i:j]
    w = np.array(q['width']) / 2 - CLEAR
    X[3] = LANE * np.clip(LANE * X[3], 1.1, w - 1.1)
    first = X[0, 0] if a == no.GRID else X[0, 0] * .85
    X[0] *= .85; X[0, 0] = first; U[8:] *= .72; best = found = None
    for n in range(7):
        new = bl.solve(q, (X, U), gear, clutch, step=no.STEP, clear=CLEAR, start=first, tries=350 if CAR == 'ae86' else 600, calm=float(os.environ.get('CALM', 1e-3)), hand_brake=False, full=FULL, lane=LANE, seconds=150)
        wrong = no.misfits(q, new, gear, a == no.GRID)
        print('%s %s %4.0f to %4.0f m, round %d: %s, %.2f s (free %.2f), %d m in the wrong gear | %d tries, %.0f s' % (CAR, SIDE, a, b, n, 'ok' if new['ok'] else new['why'], new['t'][-1],
              FREE['t'][j - 1] - FREE['t'][i], wrong * 2, new['tries'], time.time() - t0), flush=True)
        if new['ok'] and (best is None or wrong < best['wrong']):
            best = dict(new, wrong=wrong)
        if new['ok'] and wrong <= 3:
            break
        if new['ok']:
            X, U = new['X'], new['U']; gear, clutch = no.pick(q, X[0], a == no.GRID); found = new
        elif found:                          # it was driven, only the gears were wrong: slower along the same line, in the new ones
            slow = (.93, .85, .75, .65)[min(n // 2, 3)]
            X, U = found['X'].copy(), found['U'].copy(); X[0] *= slow; X[0, 0] = first; U[8:] *= slow ** 2
        elif n % 2 == 0 and new['t'][-1] < 1.4 * (FREE['t'][j - 1] - FREE['t'][i]):       # nearly: on from there
            X, U = new['X'], new['U']
        else:
            X, U = FREE['X'][:, i:j].copy(), FREE['U'][:, i:j].copy(); X[0] *= .6; X[0, 0] = first; U[8:] *= .36; X[3] = LANE * w / 2; X[1] = 0
            gear, clutch = no.pick(q, FREE['X'][0, i:j] * (.93, .88, .97, .84)[n // 2], a == no.GRID)      # narrower is slower: other gears
    out = dict(best or dict(new, wrong=wrong), at=s)
    out['ok'] = out['ok'] and out['wrong'] <= 5          # in another gear than the notes the car arrives at another speed
    if out['ok']:
        os.makedirs(os.path.dirname(kept), exist_ok=True)
        if not ARGS:
            pickle.dump(out, open(kept, 'wb'))
    return out


if __name__ == '__main__':
    out, road = person.NOTES + NAME + '_%s.pkl' % SIDE, dr.Road(ROAD, 0., 1e6)
    jobs = [float(x) for x in ARGS]; jobs = list(zip(jobs[::2], jobs[1::2])) or [(a, min(a + LONG, FREE['at'][-1])) for a in np.arange(no.GRID, road.length - LONG + ON, ON)]
    with Pool(int(os.environ.get('JOBS', '4'))) as pool:
        parts = pool.map(piece, jobs, 1)
    if ARGS or not all(p['ok'] for p in parts):
        for p, (a, b) in zip(parts, jobs):          # a shorter one of a piece that is never found (START END): kept in its place
            k = ON * round((a - no.GRID) / ON) + no.GRID
            if ARGS and p['ok'] and (LESS or not os.path.exists(KEPT % (CAR, SIDE, k))):
                pickle.dump(p, open(KEPT % (CAR, SIDE, k), 'wb'))
        print(CAR, SIDE, 'not found:', [int(p['at'][0]) for p in parts if not p['ok']]); sys.exit()
    lap = dict(no.join(parts, lambda s: road.get('curv', s)), road=ROAD, full=FULL, clear=CLEAR, lane=LANE)
    pickle.dump(lap, open(out, 'wb'))
    print('%s %s: %.2f s, free %.2f, all ok %s' % (CAR, SIDE, lap['t'][-1], FREE['t'][-1], all(p['ok'] for p in parts)))
