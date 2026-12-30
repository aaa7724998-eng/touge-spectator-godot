"""Four-wheel drift by eye for whole roads and many cars, on top of what school.py found. The owner's conditions stand above the clock (four_eye.right: begun by the weight and the
brake, no hand brake, front and rear tires used up, the foot steers, the angle brakes, on the line, no water spilled). Bend after bend from how the car really arrives there: habits
that worked in other hairpins are tried first, small changes to the best, and then again with feet that are early or late and a little too fast. A bend where no right one is found
stays grip. On tires as worn as they are by then in a race (WORN): a slide learned on new ones loses the car on worn ones. slides.py ROAD CAR | all | drop ROAD CAR METRE     -> data/school/ROAD_CAR_slides.npz: slides (18 numbers each), grip row by row when sliding"""
import glob, json, os, pickle, sys, time
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
argv, sys.argv = sys.argv, sys.argv[:1]
from multiprocessing import Pool
import numpy as np
import cars, four_eye as f4, school

OUT = os.environ.get('OUT', school.HERE)
DRIFTERS = {'ae86': 'dh', 'sw20': 'dh uh', 'fc3s': 'dh uh', 'evo3': 'dh'}        # climbing the Evo found no right one; Takumi downhill only, Kogashiwa, Ryosuke, Kyoichi: DriverProfile.four_wheel_drift
TRIES = int(os.environ.get('TRIES', 110))
WORN = school.HERE + 'worn.json'  # of the grip that is left at the end of a road, front and rear, as the game has it (match_lab --solo)
REAR = np.array([[0.], [-.03]])
COSTS = .45                       # s against grip: a slide that costs more is not worth it to anybody who races
KNOWN = np.array([b[3:] for b in pickle.load(open(f4.HERE + 'irohazaka_dh_ae86_four.pkl', 'rb'))['B'][:-1]])      # what 20 bends of Irohazaka taught


class Slider:
    def __init__(self, name, car):
        q = np.load(school.HERE + '%s_%s.npz' % (name, car))
        self.P = P = school.Pupil(name, car, q['y'].astype(float), 0)
        P.y = q['y'].astype(float); P.xi = np.gradient(P.y, 2.)
        P.grip = q['grip'].astype(float) * P.slick; P.foot = q['foot'].astype(float) / P.pulls[1]
        v = np.zeros(len(P.y)); school.eye.profile(P.y, P.r.curv, P.r.slope, P.grip, np.array([1e5, 99., 0.]), 0, len(v), 75., v, P.k)
        turning = abs(P.k) > .008; edges = np.flatnonzero(np.diff(np.r_[0, turning.astype(int), 0]))
        self.bends = []
        for a, b in zip(edges[::2], edges[1::2]):
            if len(np.unique(np.sign(P.k[a:b]))) > 1 and b - a > 60: continue
            q = np.flatnonzero(abs(P.r.curv[max(a - 4, 0):b + 4]) > .035) + max(a - 4, 0)
            if len(q) > 6:
                self.bends.append(dict(a=a, b=b, x=q[0] * 2., y=q[-1] * 2., side=np.sign(P.k[a:b][np.argmax(abs(P.k[a:b]))])))
        self.base = P.grip.copy()
        self.fade = np.linspace((1., 1.), json.load(open(WORN)).get('%s_%s' % (name, car), (.92, .90)), len(P.y)).T; P.left = self.fade.copy()
        self.before = np.zeros((0, 3 + f4.LEAST.size))        # what was learned last time is tried first
        for f in {x + '%s_%s_slides.npz' % (name, car) for x in [school.HERE, OUT, *os.environ.get('LAST', '').split()]}:
            if os.path.exists(f): self.before = np.r_[self.before, np.load(f)['slides']]

    def run(self, state, end, B, late=0., quick=1.):
        P = self.P; z = state[0].copy(); z[3] *= quick; z[6:10] *= quick
        B = np.array([*B, np.r_[1e9, 1e9, 1., f4.MEAN]])
        o, s, was = f4.go(z, state[1], state[2], state[3], end, P.car, P.road, P.r.slope, P.width, self.L, B, late, P.box)
        return o, (z, s, was, True)

    def lay(self, b=None, h=None, more=0.):
        self.P.left = self.fade + more
        if b is not None:
            self.P.grip[max(b['a'] - 2, 0):b['b'] + 2] = h[0]
        self.L = self.P.rows()

    def cost(self, b, h, state, end, B, plain, late=0., quick=1.):
        o, _ = self.run(state, end, [*B, np.r_[b['x'], b['y'], b['side'], h]], late, quick)
        q = o[:, 1] > b['x'] - 110; o = o[q]
        if len(o) < 30:
            return 999., ['lost'], 9., None
        j = f4.judge(o, np.r_[b['x'], b['y'], b['side'], h], 12.); no = f4.right(j, o, 0)
        lost = o[-1, 1] < end - 1
        took = o[-1, 0] - o[0, 0] - o[-1, 2] * .08 - plain
        J = 10 * took + (200 + (end - o[-1, 1]) * .5 if lost else 0) + 40 * max(o[:, 10].max() + .15, 0.)
        J += 15 * max(j['line'] - .6, 0) + 10 * max(j['into'] - 1.2, 0) + 12 * max(.85 - j['front'], 0) + 12 * max(1. - j['rear'], 0) + 8 * max(j['rear'] - 1.3, 0) + max(j['front_top'] - 1.5, 0)
        J += 3 * (1 - j['weight']) + 100 * max(1.3 - j['rear_by_weight'], 0) + 60 * max(j['short'] - .02, 0) + 20 * max(j['water'] - 1.12, 0) + 5 * max(j['wag'] - .06, 0)
        settled = o[o[:, 1] > min(b['y'] + 28, end - 12)]
        if len(settled): J += 5 * max(abs(settled[:, 4]).max() - .7, 0.) + 20 * max(abs(settled[:, 3]).max() - .08, 0.)
        return J, (['lost'] if lost else []) + no, took, o

    def learn(self, seed=1):
        P, rng, done, says = self.P, np.random.default_rng(seed), [], []
        d = school.fo.Drive.__new__(school.fo.Drive); d.r, d.first, d.N = P.r, 28., np.array([[0, 0, 0, P.y[14], P.xi[14]]])
        self.lay(); state = (d.grid(), 28., 0., False); pool = list(KNOWN)
        n, stays, was = -1, set(), {}                              # bends that stay grip; how they came to every other one
        while n + 1 < len(self.bends):
            n += 1; b = self.bends[n]
            if n in stays: continue
            begin = max(b['x'] - 118., self.bends[n - 1]['y'] + 14. if n else 0., state[1])
            end = min(b['y'] + 70., self.bends[n + 1]['x'] - 10. if n + 1 < len(self.bends) else 1e9, P.r.length - 42)
            if end < b['y'] + 6 or begin > b['x'] - 34:            # the one before is too near: this one stays grip
                begin = max(state[1], b['x'] - 34.); says.append('%.0f near' % b['x']); continue
            if begin > state[1] + 1:
                o, state = self.run(state, begin, done)
                if o[-1, 1] < begin - 1 and done:               # the last slide was good alone, but what comes after it goes wrong: grip there
                    x = done.pop()[0]; m = next(i for i, q in enumerate(self.bends) if q['x'] == x); q = self.bends[m]
                    P.grip[max(q['a'] - 2, 0):q['b'] + 2] = self.base[max(q['a'] - 2, 0):q['b'] + 2]
                    self.lay(); state = was[m]; stays |= set(range(m, n)); n = m - 1; says.append('%.0f given up' % x); continue
                if o[-1, 1] < begin - 1:
                    return None, says + ['lost at %.0f' % o[-1, 1]]
            keep = P.grip.copy(); was[n] = state
            o, _ = self.run(state, end, done); o = o[o[:, 1] > b['x'] - 110]
            plain = o[-1, 0] - o[0, 0] - o[-1, 2] * .08

            def score(h, sure=False):
                P.grip[:] = keep; self.lay(b, h)
                r = self.cost(b, h, state, end, done, plain)
                if not sure or r[0] > 100: return r
                more = [self.cost(b, h, state, end, done, plain, *x) for x in ((.7, 1.), (-.7, 1.), (0., 1.012))]
                for left in (.035, -.045, REAR):              # rubber that has lasted better, or worse, or only the rear worse
                    self.lay(more=left); more.append(self.cost(b, h, state, end, done, plain))
                self.lay()
                Js = [r[0]] + [x[0] for x in more]
                return .6 * np.mean(Js) + .4 * max(Js), r[1] + [w for x in more for w in x[1] if w in ('lost', 'barrier')], r[2], r[3]
            own = [q[3:] for q in self.before if abs(q[0] - b['x']) < 6]
            tried = sorted(((score(h), tuple(h)) for h in pool[-34:] + own), key=lambda t: t[0][0])
            best = [(*score(np.array(h), True)[:3], np.array(h)) for _, h in tried[:3]]; best.sort(key=lambda t: t[0]); step = .5
            for turn in range(2 * TRIES):          # a bend that goes well is left alone sooner, one that does not is practised longer
                fine = not best[0][1] and best[0][2] < COSTS
                if fine and (turn > TRIES or turn > TRIES // 2 and best[0][2] < .06):
                    break
                m = best[0 if rng.random() < .7 else rng.integers(len(best))][3]
                h = m + rng.normal(size=len(m)) * f4.WIDE * step * (rng.random(len(m)) < .5)
                if rng.random() < .25: h = .5 * (h + pool[rng.integers(len(pool))])
                h = np.clip(h, f4.LEAST, f4.MOST)
                J = score(h)[0]
                if J < best[0][0]:
                    r = score(h, True)
                    if r[0] < best[0][0]:
                        best = [(*r[:3], h)] + best[:2]; step = min(step * 1.3, 1.)
                        continue
                step = max(step * .975, .12)
            P.grip[:] = keep
            J, no, took, h = best[0]
            if no or took > COSTS:
                says.append('%.0f %s' % (b['x'], no[0] if no else '%+.2f s' % took)); self.lay()
            else:
                self.lay(b, h); done.append(np.r_[b['x'], b['y'], b['side'], h]); pool.append(h); says.append('%.0f DRIFT %+.2f s' % (b['x'], took))
        return done, says

    def whole(self, done, late=0., more=0.):
        P = self.P
        d = school.fo.Drive.__new__(school.fo.Drive); d.r, d.first, d.N = P.r, 28., np.array([[0, 0, 0, P.y[14], P.xi[14]]])
        self.lay(more=more); o, _ = self.run((d.grid(), 28., 0., False), P.r.length - 40, done, late)
        T = np.interp(P.r.length - 45, o[:, 1], o[:, 0]) if o[-1, 1] > P.r.length - 45 else 999.
        good = 0
        for b in done:
            q = (o[:, 1] > b[0] - 110) & (o[:, 1] < b[1] + 40)
            good += q.sum() > 40 and not f4.right(f4.judge(o[q], b, 12.), o[q], 0)
        return o, T, good


def learn(job):
    name, car = job; t0 = time.time()
    try:
        global TRIES
        if car == 'ae86': TRIES = max(TRIES, 200)                 # who is known for it practises longer
        X = Slider(name, car); T0 = X.whole([])[1]
        done, says = X.learn(int(os.environ.get('SEED', 1)))
        if done is None:
            return 'FAILED %s %s: %s' % (name, car, says)
        for _ in range(12):               # in one go, with feet that are early or late: a slide that loses the car there is given up
            bad = None
            for late, more in ((0., 0.), (.6, 0.), (-.6, 0.), (0., .035), (0., -.045), (.6, -.045), (-.6, -.045), (0., REAR)):
                o, T, good = X.whole(done, late, more)
                hit = np.flatnonzero(o[:, 10] > .05)
                if T > 900 or len(hit):
                    bad = o[hit[0], 1] if len(hit) else o[-1, 1]; break
            if bad is None: break
            near = [i for i, b in enumerate(done) if b[0] - 40 < bad]
            if not near: break
            b = done.pop(near[-1]); says.append('%.0f given up' % b[0])
            q = next(x for x in X.bends if x['x'] == b[0]); X.P.grip[max(q['a'] - 2, 0):q['b'] + 2] = X.base[max(q['a'] - 2, 0):q['b'] + 2]
        o, T, good = X.whole(done)
        if done and T < 900:
            np.savez_compressed(OUT + '%s_%s_slides.npz' % (name, car), slides=np.array(done), grip=(X.P.grip / X.P.slick).astype(np.float32))
        return '%-13s %-5s %d of %d hairpins sideways, %d right in one go, %.1f s, grip %.1f s | %.0f s | %s' % (name, car, len(done), len(X.bends), good, T, T0, time.time() - t0, ', '.join(says))
    except Exception as e:
        import traceback; return 'FAILED %s: %s' % (job, traceback.format_exc()[-300:])


def drop(name, car, at):
    """the game loses the car there: that bend is taken with grip"""
    f = school.HERE + '%s_%s_slides.npz' % (name, car); q = np.load(f); B, grip = list(q['slides']), q['grip'].copy()
    near = [i for i, b in enumerate(B) if b[0] - 40 < at]
    if not near: return '%s %s: no slide before %.0f m' % (name, car, at)
    b = B.pop(near[-1]); own = np.load(school.HERE + '%s_%s.npz' % (name, car))['grip']
    a, e = int(b[0] / 2) - 25, int(b[1] / 2) + 25
    for o in B: a, e = (max(a, int(o[1] / 2) + 4), e) if o[0] < b[0] else (a, min(e, int(o[0] / 2) - 20))
    grip[a:e] = own[a:e]
    if B: np.savez_compressed(f, slides=np.array(B), grip=grip)
    else: os.remove(f)
    return '%s %s: %.0f m is grip now, %d slides left' % (name, car, b[0], len(B))


if __name__ == '__main__':
    if argv[1] == 'drop':
        print(drop(argv[2], argv[3], float(argv[4]))); sys.exit()
    jobs = [(r, c) for c, ways in DRIFTERS.items() for r in school.ROADS if r[-2:] in ways and r[:-3] not in school.SLICK] if argv[1] == 'all' else [(argv[1], c) for c in argv[2].split(',')]
    if argv[1] == 'all':
        jobs = [j for j in jobs if not os.path.exists(OUT + '%s_%s_slides.npz' % j) and os.path.exists(school.HERE + '%s_%s.npz' % j)]
    with Pool(int(os.environ.get('JOBS', 4))) as pool:
        for x in pool.imap_unordered(learn, jobs, 1):
            print(x, flush=True)
