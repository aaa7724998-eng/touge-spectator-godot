"""Everybody learns every road by eye (by_eye.py: the line, four_eye.go: hands and feet, grip only). A line in seconds, then lap after lap: a bend where nothing went wrong a little
faster, one where it did back to what went well. No notes. -> data/school/ROAD_CAR.npz: place on the road, share of the grip, row by row (2 m).
school.py all | ROAD CAR [LAPS]     surer ROAD CAR METRE     half ROAD: the two lines that keep to one half of the road, the same for everybody (data/school/ROAD_half.npz)"""
import glob, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
argv, sys.argv = sys.argv, sys.argv[:1]
from multiprocessing import Pool
import numpy as np
import by_eye as eye, cars, drive as dr, follow as fo, four_eye as f4, notes, test_car as tc
from by_eye import G, STEP

HERE = os.path.dirname(os.path.abspath(__file__)) + '/data/school/'
ROADS = sorted(os.path.basename(f)[:-5] for f in glob.glob(os.path.dirname(os.path.abspath(__file__)) + '/../roads/*.json'))
SLICK = {'shimonaki': .62}          # snow that has been driven on and salted, against dry asphalt: an estimate, real packed snow has less
NONE = np.r_[1e9, 1e9, 1., f4.MEAN][None]
SURE = .985                         # they race with so much of what they once managed
CLEAR = 1.25                        # m from the middle of the car to the barrier


class Pupil:
    def __init__(self, name, car, y=None, sweeps=110):
        self.r, (self.m, self.e) = dr.Road(name, 0., 1e6), dr.who(car)
        self.slick = SLICK.get(name.split('_')[0], 1.)
        self.car, self.road = tc.numbers(self.m, dict(self.e, shift=1e5)), (self.r.x, self.r.y, self.r.h)
        self.box, self.width = np.array(self.m.get('box', (2., 2.1, .8))), np.array(self.r.width, float)
        self.grip = np.full(len(self.r.curv), .85 * self.slick)
        self.y, self.xi, self.k, self.pulls, self.T = eye.line(self.r, CLEAR + self.box[2] - .8, self.grip, self.m, self.e, sweeps, y)
        if 0 < self.m.get('driven_front', 0) < 1:
            self.pulls[1] = G * .95
        elif self.m.get('driven_front', 0) == 1:
            self.pulls[1] = G * .95 * (self.m['front_weight'] - .08)
        self.grip[:] = .74 * self.slick
        self.left = np.ones((2, len(self.y)))                    # of the grip, front and rear: a race takes some of it (slides.py)
        self.known, self.foot = {}, np.ones(len(self.y))         # foot: how light the right foot has to be here

    def rows(self, share=1.):
        weaker = self.left.min(0)
        v, k = np.zeros(len(self.y)), np.zeros(len(self.y))
        eye.profile(self.y, self.r.curv, self.r.slope, self.grip * weaker * share, np.array([1e5, 99., 0.]), 0, len(v), 75., v, k)
        real = v.copy(); real[:14] = 3.
        for i in range(14, len(v)):
            real[i] = min(v[i], np.sqrt(real[i - 1] ** 2 + 2 * STEP * min(4.5, self.pulls[0] / real[i - 1])))
        gear, _ = notes.pick(dict(engine=self.e, model=self.m), real[14:], True)
        return np.vstack([self.y, self.xi, self.k, v, np.r_[np.zeros(14), gear], self.slick * weaker, np.full(len(v), self.pulls[1]) * self.foot, *(self.slick * self.left)]).T.copy()

    def lap(self, share=1., late=0.):
        d = fo.Drive.__new__(fo.Drive); d.r, d.first, d.N = self.r, 28., np.array([[0, 0, 0, self.y[14], self.xi[14]]])
        L = self.rows(share)
        o = f4.go(d.grid(), 28., 0., False, self.r.length - 40, self.car, self.road, self.r.slope, self.width, L, NONE, late, self.box)[0]
        done = o[-1, 1] > self.r.length - 42
        return o, L, (np.interp(self.r.length - 45, o[:, 1], o[:, 0]) if done else 999.)

    def lighter(self, o):
        spins = (o[:, 6] > .1) & ((o[:, 9] > 1.4) | (abs(o[:, 3]) > .2)) & (o[:, 1] > 60) & (o[:, 9] > 1.2 * o[:, 8])
        here = np.zeros(len(self.foot), bool)
        for s in o[spins, 1]:
            here[max(int(s / 2) - 14, 0):int(s / 2) + 2] = True
        self.foot[here] = np.maximum(self.foot[here] * .94, .35)
        self.foot[~here] = np.minimum(self.foot[~here] * 1.008, 1.)           # too careful is slow as well

    def practise(self, o, L):
        self.lighter(o)
        turning = abs(self.k) > .008
        edges, free = np.flatnonzero(np.diff(np.r_[0, turning.astype(int), 0])), 0.
        for a, b in zip(edges[::2], edges[1::2]):
            x = o[(o[:, 1] > a * 2 - 6) & (o[:, 1] < b * 2 + 14)]
            if len(x) < 5 or x[0, 1] < free:
                continue
            fine, step = self.known.get(a, (None, .04))
            row, here = slice(max(a - 2, 0), b + 2), self.grip[(a + b) // 2]
            wrong = (abs(x[:, 4]) > .6) | (abs(x[:, 3]) > .24) | (x[:, 10] > -.04)
            if wrong.any():
                now = min(fine * .99 if fine else here * .95, here * .985)
                self.grip[row] = max(now, .45 * self.slick); self.known[a] = (min(fine * .99, now) if fine else None), step / 3
                bad = np.flatnonzero((o[:, 1] > x[0, 1]) & (abs(o[:, 4]) < .4) & (abs(o[:, 3]) < .12) & (o[:, 0] > x[np.argmax(wrong), 0] + .5))
                free = o[bad[0], 1] if len(bad) else 1e9
            else:
                self.known[a] = max(here, fine or 0.) if fine is None or here >= fine else fine, step
                v = np.interp(x[:, 1], np.arange(len(L)) * 2., L[:, 3])
                if step > .004 and (x[:, 2] / v > .97).any():
                    self.grip[row] = min(here * (1 + step), 1.25 * self.slick)


def learn(job):
    name, car, laps = job
    t0 = time.time(); P = Pupil(name, car); best = None; first = None
    for lap in range(laps):
        o, L, T = P.lap(); first = first or T
        close = np.flatnonzero(o[:, 10] > -.03)
        worth = T + 1.5 * (len(close) and 1 + (np.diff(o[close, 1]) > 30).sum())      # the barrier costs: what is left of it goes in the rounds below
        if T < 900 and (best is None or worth < best[3]):
            best = T, P.grip.copy(), P.foot.copy(), worth
        P.practise(o, L)
    if best is None:
        best = 999., P.grip * .95, P.foot
    P.grip, P.foot = best[1] * SURE, best[2]
    # it has to go well with small mistakes too: where it does not they take less
    for turn in range(12):
        bad = np.zeros(len(P.grip), bool); T = []
        for share, late in ((1., 0.), (.97, 0.), (1., .8), (1., -.8), (.93, .4)):
            o, L, t = P.lap(share, late); T.append(t)
            P.lighter(o)
            wrong = np.flatnonzero((o[:, 10] > 0) | (abs(o[:, 3]) > .35) | (abs(o[:, 4]) > 1.5))
            at = o[wrong[0], 1] if len(wrong) else o[-1, 1] if t > 900 else None
            if at is not None:
                bad[max(int(at / 2) - 45, 0):int(at / 2) + 3] = True
        if not bad.any():
            break
        P.grip[bad] *= .965
    np.savez_compressed(HERE + '%s_%s.npz' % (name, car), y=P.y.astype(np.float32), grip=(P.grip / P.slick).astype(np.float32), foot=(P.foot * P.pulls[1]).astype(np.float32), T=T, slick=P.slick)
    return '%-14s %-6s first %.1f s, best %s, sure %s after %d turns, bends %.2f | %.0f s' % (name, car, first, '%.1f' % best[0], np.round(T, 1), turn, np.median(P.grip[abs(P.k) > .01]) / P.slick, time.time() - t0)


def surer(job):
    """touches something on worn tires in the game: the same lap with more taken off where it does"""
    name, car, at = job
    for f in (HERE + '%s_%s.npz' % (name, car), HERE + '%s_%s_slides.npz' % (name, car)):
        if os.path.exists(f):
            q = dict(np.load(f)); row = np.arange(len(q['grip'])) * 2.
            q['grip'] = (q['grip'] * (1 - .035 * np.clip(1.4 - abs(row - at + 25) / 70, 0, 1))).astype(np.float32)
            np.savez_compressed(f, **q)
    return '%s %s: a little less around %.0f m' % job


def half(name):
    """the fastest line that stays on one half, side 1 right, -1 left"""
    r = dr.Road(name, 0., 1e6); m, e = dr.who('ae86'); out = {}
    for side, word in ((1, 'right'), (-1, 'left')):
        w = np.asarray(r.width, float) / 2
        # a road of its own: its middle is the middle of the half, from .95 m beside the middle of the road to 1.1 m off the barrier
        mid, room = side * (w - 1.1 + .95) / 2, np.maximum((w - 1.1 - .95) / 2, .05)
        k = r.curv / (1 - r.curv * mid)
        n = len(k); grip = np.full(n, .8)
        watts = np.array([.82 * 105e3 / m['mass'], G * .56, .6 * .42 / m['mass']])
        y = np.zeros(n); eye.best_line(y, k, r.slope, grip, room, watts, 110)
        out[word] = (mid + y).astype(np.float32)
    np.savez_compressed(HERE + name + '_half.npz', **out)
    return '%s halves: right %.1f to %.1f' % (name, out['right'].min(), out['right'].max())


def job(j):
    try:
        return half(j[1]) if j[0] == 'half' else surer(j) if isinstance(j[2], float) else learn(j)
    except Exception as e:
        return 'FAILED %s: %r' % (j, e)


if __name__ == '__main__':
    os.makedirs(HERE, exist_ok=True)
    if argv[1] == 'all':
        jobs = [('half', r) for r in ROADS] + [(r, c, 26) for r in ROADS for c in cars.FILES]
        jobs = [j for j in jobs if not os.path.exists(HERE + ('%s_half.npz' % j[1] if j[0] == 'half' else '%s_%s.npz' % j[:2]))]
    elif argv[1] == 'half':
        jobs = [('half', argv[2])]
    elif argv[1] == 'surer':
        jobs = [(argv[2], argv[3], float(argv[4]))]
    else:
        jobs = [(argv[1], c, int(argv[3]) if len(argv) > 3 else 26) for c in argv[2].split(',')]
    with Pool(int(os.environ.get('JOBS', 4))) as pool:
        for x in pool.imap_unordered(job, jobs):
            print(x, flush=True)
