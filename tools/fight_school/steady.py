"""Slides that also hold when the car does not arrive quite as it was practised: tires worn otherwise after other ways, half a metre beside, a little
in hand on the way there, the feet a little late. worn.py practises every slide from one arrival; the nose may then pass the barrier by a hand's breadth,
and the next time it hits. Here a slide is driven from many arrivals, and the notes are changed a little at a time until it holds from nearly all of them,
without giving the slide away (HELD) and without losing time where it is not needed.
steady.py arrive COUNT PART                      drives of the person with everyday mistakes -> data/arrive_PART.pkl
steady.py table [WAY]                            of how many arrivals every bend is lost
steady.py better WAY BEND [ROUNDS] [SEED]        -> data/steady/WAY_BEND.npz
steady.py take                                   the results into data/notes/*_worn.npz"""
import glob, os, pickle, sys, time
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import follow as fo, person, pressure

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = os.environ.get('WHO', 'fujiwara')
KNOTS = 14.                                             # m between two places where the notes are changed
STEPS = np.array([.35, .02, .15, .015, .06])            # how much at first: speed, tail, place, wheel, foot
HELD = .9                                               # of the angle it was practised with stays
TENSE = 1.5                                             # errors as they are with somebody right behind (person.PEOPLE, shaky)


def ends(F):
    return list(F['cuts'][1:]) + [F['bends'][-1] + 150]


def plan(F, rng, tense):
    todo, last = [], 'grip'
    for k in range(len(F['cuts'])):
        todo.append(person.decide(NAME, F, rng, k, last, tense)); last = todo[-1][0]
    return todo


def arrive(P, F, count, part):
    got = []
    for n in range(count):
        rng = np.random.default_rng([part, n]); tense = (0., .5, 1.)[rng.integers(3)]; effort = (1., .96, .98)[n % 3]
        todo = plan(F, rng, tense); D = P.drive(F['cuts'], [x[0] for x in todo])
        D.J, D.mind, D.effort = person.lay_out(D, F, todo), np.array([1., 0, 0, 1., 1., 1., 1.]), effort
        state = None
        for k in range(1, len(F['cuts'])):
            # what comes next is not known yet
            D.run(end=F['cuts'][k] - person.ALL_IN, standing=state is None, state=state); state = D.left
            if not D.mind[1]:
                got.append((k, todo[:k], state, effort, rng.normal(0, person.EVERYDAY) * TENSE))
        if n < 8:
            got.append((0, [], None, effort, rng.normal(0, person.EVERYDAY) * TENSE))
    pickle.dump(got, open('%s/data/arrive_%s_%d.pkl' % (HERE, NAME, part), 'wb'))


def arrivals():
    return [x for f in sorted(glob.glob('%s/data/arrive_%s_*.pkl' % (HERE, NAME))) for x in pickle.load(open(f, 'rb'))]


class Bend:
    """one slide in one bend, from many arrivals"""
    def __init__(self, P, F, way, k, got, most=16):
        self.P, self.F, self.way, self.k = P, F, way, k
        self.a, self.z = F['cuts'][k], ends(F)[k]
        self.i, self.j = P.row(self.a), P.row(self.z)
        got = [x for x in got if x[0] == k][:most]
        self.drives = []
        for _, before, state, effort, off in got:
            ways = [x[0] for x in before] + [way, 'grip']; cuts = F['cuts'][:len(ways)]
            todo = list(before) + [(way, *off), ('grip', 0., 0., 0.)]
            D = P.drive(cuts, ways[:len(cuts)]); D.J = person.lay_out(D, F, todo[:len(cuts)]); D.effort = effort
            D.mind = np.array([1., 0, 0, 1., 1., 1., 1.])
            D.run(end=self.a - 16, standing=state is None, state=state)
            if not D.mind[1]:
                self.drives.append((D, D.left, D.mind.copy()))
        # it also has to leave the car so that the next bend can be driven
        self.end = min(self.z + 100, P.first + 2 * len(P.drives[way].N) - 60)
        own = P.drives[way]; q = slice(self.i, self.j)
        self.N0, self.tail0 = own.N[q].copy(), np.abs(own.N[q, 1]).mean()
        self.most0 = np.abs(own.N[q, 1]).max()
        s = 2. * np.arange(self.j - self.i); at = np.arange(0, s[-1] + KNOTS, KNOTS)
        self.W = np.array([np.interp(s, at, e) for e in np.eye(len(at))]).T * np.clip(np.minimum(s / 6 + .2, (s[-1] - s) / 10), 0, 1)[:, None]
        self.dim = 5 * len(at)

    def notes(self, x):
        N, add = self.N0.copy(), self.W @ (x.reshape(-1, 5) * STEPS)
        N[:, 0] = np.maximum(N[:, 0] + add[:, 0], 3.); N[:, 1] += add[:, 1]; N[:, 3] += add[:, 2]; N[:, 5] += add[:, 3]
        foot = np.clip(N[:, 6] - N[:, 7] + add[:, 4], -1, 1); N[:, 6], N[:, 7] = np.maximum(foot, 0), np.maximum(-foot, 0)
        return N

    def drive(self, N):
        """-> for every arrival: seconds, lost, knock, tail on average, at most"""
        out = []
        for D, state, mind in self.drives:
            D.N[self.i:self.j] = N; D.mind = mind.copy()
            o = D.run(end=self.end, state=state)
            q = (o[:, 1] > self.a) & (o[:, 1] < self.z)
            out.append((o[-1, 0] - o[0, 0], (np.diff(np.r_[0, o[:, 27]]) > 0).any() or o[-1, 1] < self.end - 2, o[:, 20].max(), np.abs(o[q, 3]).mean(), np.abs(o[q, 3]).max()))
        return np.array(out, float)

    def worth(self, r):
        """s; the less the better"""
        soft = np.maximum(HELD * self.tail0 - r[:, 3], 0) / self.tail0 + np.maximum(HELD * self.most0 - r[:, 4], 0) / self.most0
        return (np.where(r[:, 1] > 0, r[:, 0].min() + 3., r[:, 0]) + 1. * (r[:, 2] > .2) + np.minimum(r[:, 2], 2) + 2. * soft).mean()


def better(B, rounds, seed, say=print):
    rng = np.random.default_rng(seed); r0 = B.drive(B.N0)
    mid, wide, best, t = np.zeros(B.dim), np.ones(B.dim), (B.worth(r0), np.zeros(B.dim)), time.time()
    first = best[0]
    for n in range(rounds):
        X = mid + wide * rng.normal(size=(18, B.dim)); X[0] = best[1]
        W = np.array([B.worth(B.drive(B.notes(x))) for x in X]); o = np.argsort(W)
        if W[o[0]] < best[0]:
            best = W[o[0]], X[o[0]].copy()
        good = X[o[:5]]; mid = .3 * mid + .7 * good.mean(0); wide = np.maximum(.4 * wide + .6 * good.std(0) * 1.2, .06)
        if (n + 1) % 4 == 0:
            say('  %s %d round %d: %.3f from %.3f, %.0f s' % (B.way, B.k, n + 1, best[0], first, time.time() - t), flush=True)
    m = B.worth(B.drive(B.notes(mid)))
    return (B.notes(mid) if m < best[0] else B.notes(best[1])), r0


def line(r):
    return 'lost %d, knocks %d of %d, %.2f s, tail %.0f mean %.0f most' % (r[:, 1].sum(), (r[:, 2] > .2).sum(), len(r), np.median(r[:, 0]), *np.degrees(r[:, 3:].mean(0)))


if __name__ == '__main__':
    P, F = pressure.practised(NAME); do = sys.argv[1]
    if do == 'arrive':
        arrive(P, F, int(sys.argv[2]), int(sys.argv[3]))
    elif do == 'table':
        got = arrivals()
        for way in sys.argv[2:3] or [w for w in P.drives if w != 'grip']:
            for k in range(len(F['cuts'])):
                B = Bend(P, F, way, k, got, 24)
                print('TABLE %s %d at %d: %s' % (way, k, F['bends'][k], line(B.drive(B.N0))), flush=True)
    elif do == 'better':
        way, k = sys.argv[2], int(sys.argv[3]); got = arrivals()
        B = Bend(P, F, way, k, got, 14)
        N, r0 = better(B, int(sys.argv[4]) if len(sys.argv) > 4 else 12, int(sys.argv[5]) if len(sys.argv) > 5 else 0)
        # judged from arrivals it has not practised with
        C = Bend(P, F, way, k, [x for x in got if x[0] == k][14:], 30)
        a, b = C.drive(C.N0), C.drive(N)
        print('BETTER %s %d at %d: %s -> %s' % (way, k, F['bends'][k], line(a), line(b)), flush=True)
        os.makedirs(HERE + '/data/steady', exist_ok=True)
        if C.worth(b) < C.worth(a):
            np.savez('%s/data/steady/%s_%d.npz' % (HERE, way, k), N=N, i=B.i, j=B.j)
    elif do == 'take':
        for f in sorted(glob.glob(HERE + '/data/steady/*.npz')):
            way = os.path.basename(f).split('_')[0]; q = np.load(f); out = person.NOTES + person.WAYS[P.who][way] + '_worn.npz'; was = dict(np.load(out))
            was['N'][q['i']:q['j']] = q['N']; np.savez(out, **was); os.remove(f)
