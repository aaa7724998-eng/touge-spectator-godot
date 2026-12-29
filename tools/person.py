"""Somebody drives, not a machine: for every bend they choose one of the ways they have practised, judge it a little differently each time,
and now and then get it wrong. Their notes are put together from those of the ways (follow.py drives them)."""
import multiprocessing, os, pickle
import numpy as np
import drive as dr, follow as fo, wear

HERE = os.path.dirname(os.path.abspath(__file__))
NOTES = HERE + '/fight_school/data/notes/'
WAYS = {'ae86': dict(grip='irohazaka_dh_0.85_1.1', fast='irohazaka_dh_way_fast', hold='irohazaka_dh_way_hold', four='irohazaka_dh_way_four'),
        'r32': dict(grip='r32_irohazaka_dh_0.8_1', power='r32_irohazaka_dh_way_power')}
LANES = 'right', 'left'          # the whole road on one half of it (fight_school/lanes.py), beside somebody


def notes_of(who, way):
    return NOTES + (WAYS[who]['grip'] + '_' + way if way in LANES else WAYS[who][way])


class Practised:
    """All that was practised with one car on one road: a drive for every way, and where one can go over to another.
    worn: the car wears, and it was practised like that (fight_school/worn.py)"""
    def __init__(self, who, road='irohazaka_dh', worn=False, lanes=False):
        self.who, self.worn, self.road, self.drives = who, worn, dr.Road(road, 0., 1e6), {}
        for way in [*WAYS[who], *(LANES if lanes else ())]:
            name = notes_of(who, way)[len(NOTES):]
            lap = pickle.load(open(NOTES + name + '.pkl', 'rb'))
            D = fo.Drive(lap, self.road, *self.car())
            if worn:
                q = np.load(NOTES + name + '_worn.npz'); D.N, D.K, D.used = q['N'], q['K'], q['used']
            elif 'K' in lap:
                D.K = lap['K'].copy()
            else:                                    # the answers of the grip lap take a minute: kept
                f = '%s%s_answers.npy' % (NOTES, name)
                if os.path.exists(f):
                    D.K = np.load(f)
                else:
                    D.learn(); np.save(f, D.K)
            self.drives[way] = D
        self.first = self.drives['grip'].first
        self.lanes = {n: self.drives.pop(n) for n in LANES if n in self.drives}

    def car(self):
        m, e = dr.who(self.who)
        return (wear.tires_out(m, self.who) if self.worn else m), e

    def drive(self, cuts, ways):
        """from metre cuts[i] on, ways[i]; grip before"""
        g = self.drives['grip']
        D = fo.Drive(g.lap, self.road, *self.car()); D.N, D.K = g.N.copy(), g.K.copy()
        if self.worn:
            D.used = g.used.copy()
        for c, z, w in zip(cuts, list(cuts[1:]) + [1e9], ways):
            i, j = self.row(c), int(min(self.row(z), len(D.N)))
            D.N[i:j], D.K[i:j] = self.drives[w].N[i:j], self.drives[w].K[i:j]
            if self.worn:
                D.used[i:j] = self.drives[w].used[i:j]
        return D

    def row(self, s):
        return int(max(np.ceil((s - self.first) / 2), 0)) if s < 1e8 else 10 ** 9


# How the ways are left: grip drives save themselves by their notes when the car runs wide, a slide does not
PATIENCE = dict(grip=2.0, power=1.0, fast=1.5, hold=1.0, four=1.4)
EVERYDAY, TRIES = (.35, .12, .10), 24          # errors to try a way with: metres late, m/s, metres beside; and how many drives (times 4)
IN_HAND = dict(grip=1., power=1., fast=0., hold=0., four=0.)      # a slide slower than it was practised is no slide any more: there they cannot hold anything back
ALL_IN = 100.          # m before a slide where they begin to use all of it
UNFIT = .5             # m: two ways do not go together in a bend when the second begins further off than this; on a car that wears s: when it takes so much longer
# Habits: how much they like a way, and how much a tenth of a second matters to them. The rest is judging: how far off a normal bend is (metres with
# the feet, m/s, metres beside), how often a bend goes wrong and by how many metres then. With another car on the road (pressure.py): share of the grip they use when nothing
# worries them, seconds with somebody right behind until it is too much, and how much more they misjudge then
PEOPLE = {
    # Takumi knows this kind of road from every night: seldom wrong. Slides, by feeling, never the same twice; the four-wheel drift is his
    'fujiwara': dict(who='ae86', likes=dict(four=1.0, fast=.55, hold=.2, grip=.3), tenth=.25, care=8., feet=.35, speed=.12, place=.10, wrong=.018, by=(2.5, 5.),
                     cruise=.96, nerves=160., shaky=.5),
    # Nakazato counts: grip, and the foot down early only where a straight pays for it. Hot-headed: brakes too late, and more often
    'nakazato': dict(who='r32', likes=dict(grip=1.0, power=1.6), tenth=.8, care=2., feet=.6, speed=.2, place=.08, wrong=.05, by=(3., 7.),
                     cruise=.94, nerves=60., shaky=1.),
}


def plan(person, facts, rng):
    """what they will do in every bend: way, metres late with the feet, m/s and metres they are wrong about themselves"""
    out, last = [], 'grip'
    for k in range(len(facts['cuts'])):
        out.append(decide(person, facts, rng, k, last)); last = out[-1][0]
    return out


def decide(person, facts, rng, k, last, tense=0., breaks=False):
    """one bend of it. tense: 0..1, how much the other car weighs on them; breaks: it has become too much, this bend goes wrong (pressure.py)"""
    p = PEOPLE[person]
    ways = [w for w in p['likes'] if (k, last, w) not in facts['unfit']]
    worth = [p['likes'][w] * np.exp(-p['tenth'] * 10 * facts['costs'][w][k] - p['care'] * facts['risk'][w][k]) for w in ways]
    way = ways[int(np.searchsorted(np.cumsum(worth) / sum(worth), rng.random()))]
    shaky = 1 + p['shaky'] * tense
    late, fast, right = rng.normal(0, p['feet'] * shaky), rng.normal(0, p['speed'] * shaky), rng.normal(0, p['place'] * shaky)
    if rng.random() < p['wrong'] * shaky ** 2 or breaks:
        late = rng.uniform(*p['by'])
    return way, late, fast, right


def lay_out(D, facts, todo, mistakes=True):
    """the plan as rows beside the notes"""
    s = D.first + 2 * np.arange(len(D.N))
    J = np.zeros((len(s), 5)); J[:, 3], J[:, 4] = PATIENCE['grip'], 1.
    for (way, late, fast, right), a, bend, z in zip(todo, facts['cuts'], facts['bends'], list(facts['cuts'][1:]) + [1e9]):
        here, to = (s >= a) & (s < z), min(z, bend + 120)
        J[here, 3], J[here, 4] = PATIENCE[way], IN_HAND[way]
        J[here, 0] = (late * np.clip((s - a) / 10, 0, 1) * np.clip((bend + 4 - s) / 10, 0, 1))[here]      # in the bend they see it
        for c, x in ((1, fast), (2, right)):
            J[here, c] = (x * np.clip((s - a) / 20, 0, 1) * np.clip((to - s) / 20, 0, 1))[here]
    for (way, *_), a in zip(todo, facts['cuts']):            # a slide begins as fast as it was practised: by then nothing is held back any more
        if not IN_HAND[way]:
            J[:, 4] = np.where(s < a, np.minimum(J[:, 4], np.clip((a - s) / ALL_IN, 0, 1)), J[:, 4])
    return J


def drive(P, facts, todo, **k):
    D = P.drive(facts['cuts'], [x[0] for x in todo])
    D.J, D.mind = lay_out(D, facts, todo), np.array([1., 0, 0, 1., 1., 1., 1.])
    return D, D.run(standing=True, **k)


took = lambda o, a, b: np.interp(b, o[:, 1], o[:, 0]) - np.interp(a, o[:, 1], o[:, 0])


def find_unfit(P, cuts, bends, own):
    """(bend, way before, way that cannot follow)"""
    ends, unfit = cuts[1:] + [bends[-1] + 150], []
    for a, D in P.drives.items():
        state = None
        for k in range(1, len(cuts)):
            D.run(end=cuts[k] - 20, standing=state is None, state=state); state = D.left
            for b in P.drives:
                if a == b:
                    continue
                z = ends[k] + 30
                o = P.drive([28, cuts[k]], [a, b]).run(end=z, state=state)
                at = np.arange(cuts[k], z - 2); y = lambda q: np.interp(at, q[:, 1], q[:, 5])
                if o[-1, 1] < z - 2:
                    bad = True
                elif P.worn:         # tires worn otherwise never bring it to quite the same line: what counts is what becomes of it
                    bad = o[:, 20].max() > 1. or took(o, cuts[k], z - 3) - took(own[b], cuts[k], z - 3) > UNFIT
                else:
                    bad = o[:, 20].any() or abs(y(o) - y(own[b])).max() > UNFIT
                if bad:
                    unfit.append((k, a, b))
    return unfit


def find_facts(P):
    """where the ways change, what each costs against the fastest there, and which do not go together. Takes a minute"""
    import sys
    os.environ['CAR'] = P.who; sys.path.insert(0, HERE + '/fight_school')
    import whole as w
    cuts, bends = [float(w.stretch(k)[0]) for k in range(len(w.BENDS))], [float(x[0][0]) for x in w.BENDS]
    ends = cuts[1:] + [bends[-1] + 150]
    own = {n: D.run(standing=True) for n, D in P.drives.items()}
    costs = {n: [took(o, a, b) for a, b in zip(cuts, ends)] for n, o in own.items()}
    best = np.min(list(costs.values()), 0)
    costs = {n: [float(x) for x in np.array(c) - best] for n, c in costs.items()}
    unfit = find_unfit(P, cuts, bends, own)
    facts = dict(cuts=cuts, bends=bends, costs=costs, unfit=unfit)
    with multiprocessing.get_context('fork').Pool(4) as pool:
        r = sum(pool.starmap(mixed, [(P, facts, seed) for seed in range(4)]))
    names, share = list(P.drives), lambda q: q[..., 1] / np.maximum(q[..., 0], 1)
    # two that do not go together although each is fine by itself. After itself too: the bends before were not
    facts['unfit'] += [(k, names[a], names[b]) for k in range(1, len(cuts)) for a in range(len(names)) for b in range(1, len(names))
                       if r[k, a, b, 1] > 1 and share(r[k, a, b]) > .4 and (k, names[a], names[b]) not in facts['unfit']]
    facts['risk'] = {n: [float(x) for x in share(r[:, :, b].sum(1))] for b, n in enumerate(names)}
    # never a way after which nothing goes: grip always does
    facts['unfit'] = [u for u in facts['unfit'] if u[2] != names[0]]
    return facts


def mixed(P, facts, seed):
    """How often each way goes wrong in each bend by small everyday errors alone: a driver knows such places. The ways mixed at random, as they come
    in a race: tires and arrival are then never quite as practised. -> bend, way before, way: how often tried, how often lost or at the barrier"""
    rng, names, cuts = np.random.default_rng([7, seed]), list(P.drives), facts['cuts']
    r = np.zeros((len(cuts), len(names), len(names), 2), int)
    for n in range(TRIES):
        ways, last = [], 'grip'
        for k in range(len(cuts)):
            can = [w for w in names if (k, last, w) not in facts['unfit']]
            last = can[rng.integers(len(can))]; ways.append(last)
        D = P.drive(cuts, ways); D.J = lay_out(D, facts, [(w, *rng.normal(0, EVERYDAY)) for w in ways])
        D.mind, D.effort = np.array([1., 0, 0, 1., 1., 1., 1.]), 1. if n % 2 else .96
        o = D.run(standing=True)
        for k, (a, z) in enumerate(zip(cuts, list(cuts[1:]) + [1e9])):
            q = o[(o[:, 1] >= a) & (o[:, 1] < z)]
            if len(q) < 2 or not q[0, 27]:              # still busy with the bend before: says nothing about this one
                x = r[k, names.index(ways[k - 1]) if k else 0, names.index(ways[k])]
                x += 1, len(q) < 2 or (np.diff(q[:, 27]) > 0).any() or (q[:, 20] > .5).any()
    return r


def facts_of(P):
    f = '%s/fight_school/data/person_%s%s.pkl' % (HERE, P.who, '_worn' if P.worn else '')
    if not os.path.exists(f):
        pickle.dump(find_facts(P), open(f, 'wb'))
    return pickle.load(open(f, 'rb'))
