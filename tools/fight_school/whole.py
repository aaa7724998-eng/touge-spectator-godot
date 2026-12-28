"""One way to drive for the whole of Irohazaka: what was learned at the hairpin at 710 m is carried to the other 27, in the mirror for the
left-handers, a little at a time so that the car is not lost, and then every bend is trained by itself.
whole.py STYLE train SECONDS METRE...    -> data/whole/STYLE_METRE.pkl, METRE: where the hairpin begins, see BENDS; STYLE: fast, four, hold
                                         METRE:4 from the four-wheel drift of the same bend, METRE:OTHER[:SEED] from another bend that goes well
whole.py STYLE again SECONDS METRE...    goes on from what there is
CAR=r32 whole.py power train SECONDS METRE...    the GT-R: foot down early; from its own grip drive, the rule holds for the way out of the bend;
                                         METRE:LATER so many metres later, where the bend goes on for long
whole.py STYLE join                      -> data/notes/irohazaka_dh_way_STYLE.pkl, the notes of the whole road, driven from the grid
whole.py STYLE patch METRE...            some of them again in the joined road, -METRE back to grip"""
import os, pickle, sys, time
import numpy as np
import drift as d, follow as fo, drive as dr, knocks

HERE = d.D.replace('drift', 'whole')
# hairpins, from and to; two in one row are too close to be driven one by one
BENDS = [((710, 748),), ((912, 948),), ((1282, 1320),), ((1404, 1438),), ((1618, 1658),), ((1762, 1800),), ((1950, 1988),), ((2098, 2136),), ((2272, 2310),),
         ((2478, 2518),), ((2672, 2710),), ((2866, 2902),), ((3110, 3146),), ((3240, 3278),), ((3326, 3358),), ((3408, 3446), (3464, 3492)), ((3540, 3576),),
         ((3606, 3642),), ((3692, 3720), (3742, 3774)), ((4008, 4040), (4052, 4098)), ((4230, 4266),), ((4310, 4342),), ((4392, 4432),), ((4500, 4534),), ((4598, 4632),)]
# what was learned at 710 m; rear at least, front at most in the bend and before it
STYLES = {'fast': ('way_in_fast', 1.5, .88, .88), 'four': ('four_712', 1.0, 1.15, .88),
          'hold': ('way_in_fast', 1.3, .88, 1.15),
          'power': ('', 2.0, 1.0, .88)}       # out all through the bend; trained by swing.py one and fresh
LAP = pickle.load(open(d.NOTES, 'rb'))
learn_anew, LEARNED = fo.Drive.learn, {}


def learn(self):
    """the answers for the grip lap take a minute and are always the same"""
    key = self.N.tobytes()
    if key not in LEARNED:
        learn_anew(self); LEARNED[key] = self.K.copy()
    self.K = LEARNED[key].copy()
    return self.K


fo.Drive.learn = learn
lap = lambda s, i: np.interp(s, LAP['at'], LAP['X'][i])


# a faster bend comes before the next hairpin: over before the grip lap slows down for it
FROM = {710: 620, 3110: 3080}        # at 3048 m a bend is still going on where the brakes begin
ON = {3326: 10, 3408: 10, 3606: 10, 4310: 10}        # so many metres further, for the GT-R
SOON = {912: 960, 4008: 4134, 4598: 4660}


def brakes(k):
    """where the grip lap begins to brake for it, a car length before"""
    a = BENDS[k][0][0]
    before = BENDS[k - 1][-1][1] if k else 0
    q = [s for s in np.arange(max(a - 74, before + 6), a - 24, 2.) if np.interp(s, LAP['at'], LAP['U'][2]) > .1]
    return max(2 * int((min(q) if q else a - 30) / 2) - 8, before + 6)


def stretch(k):
    a, z = brakes(k), BENDS[k][-1][1]
    if BENDS[k][0][0] in FROM:
        a = FROM[BENDS[k][0][0]]
    if BENDS[k][0][0] in SOON:
        return a, SOON[BENDS[k][0][0]], True
    after = brakes(k + 1) if k + 1 < len(BENDS) else 1e9
    return a, min(after, z + 60), after <= z + 60


def make(style, k, seconds=None):
    a, to, soon = stretch(k)
    _, least, front, braking = STYLES[style]
    t = lambda s: np.interp(s, LAP['at'], LAP['t'])
    b = d.Bend(float(a), seconds or t(to) - t(a) + .5, tuple((x + 2., y - 2.) for x, y in BENDS[k]), float(to))
    b.front, b.braking, b.end = front, braking, (lap(to, 3), lap(to, 4))
    if soon:
        b.end_mps = lap(to, 0)
    return b, least


def none(U):
    return np.zeros((len(U) + 1, d.N)), np.zeros((len(U), d.M, d.N))


def lever(b, v, l2):
    b.way_in, b.lever2 = v, l2


def took(L, b):
    g = lambda s: np.interp(s, L[:, 1], L[:, 0])
    t = lambda s: np.interp(s, LAP['at'], LAP['t'])
    e = min(b.to, L[-1, 1])
    return g(e) - g(b.start + 1) - t(e) + t(b.start + 1)


def tell(what, b, way):
    J, _, _, L, _, lost = b.run(way)
    out = ''
    for (x, y), side in zip(b.bends, (b.want[3], b.want[16])):
        q = (L[:, 1] > x - 16) & (L[:, 1] < y); g = lambda s, c: np.interp(s, L[:, 1], L[:, c])
        out += ' | %d: tail %s, slowest %.0f, front %.2f' % (x - 2, ' '.join('%.0f' % np.degrees(-side * g(s, 3)) for s in np.linspace(x - 10, y, 7)), L[q, 2].min() * 3.6 if q.any() else 0, L[q, 8].max() if q.any() else 0)
    print('%s %.3f%s %+.2f s to grip%s | ends %.0f of %.0f, %.0f km/h (%.0f), place %.1f (%.1f)' % (what, J, ' LOST' if lost else '', took(L, b), out, L[-1, 1], b.to, L[-1, 2] * 3.6, lap(b.to, 0) * 3.6, L[-1, 4], b.end[0]), flush=True)
    return J, lost


def settle(b, way, seconds):
    last, end, J = 1e9, time.time() + seconds, 1e9
    while time.time() < end:
        new = b.better(d.firm(b, way), 8)
        J, Z, U, _, _, lost = b.run(new)
        if lost:
            return 1e9, way
        way = U, Z, new[2]
        if last - J < 1e-3:
            break
        last = J
    return J, way


def cut(b, way):
    """it is over where the next stretch begins"""
    L = b.run(way)[3]
    T = min(int((L[:, 1] < b.to + 1).sum()), len(way[0]))
    b.U = b.U[:T]
    return way[0][:T], way[1][:T + 1], way[2][:T]


def known_ones(name):
    o = pickle.load(open(d.D + name + '.pkl', 'rb'))
    one = d.Bend(o['start'], o['seconds'], o.get('bends', ((d.A, d.B),)), o.get('to', d.TO))
    one.front, one.front_least, one.still, one.end_mps = o.get('four', (d.FRONT, 0., 1., 99.)); one.braking = o.get('braking', 9.)
    one.way_in = np.array(o['way_in'], float); one.set(o['least'], o.get('begins'))
    return one.run((o['U'], *none(o['U'])))[3], one.way_in


def deepen(style, k, seconds, seed):
    """from the four-wheel drift of the same bend, which works everywhere: tail further out, hand brake earlier and harder. A small step"""
    end, rng = time.time() + seconds, np.random.default_rng(k + 100 * seed)
    _, least, front, braking = STYLES[style]
    b, way = load('four', k)
    way = way[0], b.run(way)[1], way[2]
    tell('%s %d from four' % (style, BENDS[k][0][0]), b, way)
    (F, v4), (M, vf) = known_ones('four_712'), known_ones(STYLES[style][0])
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    m = [x.copy() for x in own]
    up = lambda s: 1 / (1 + np.exp(-(at - s) / 2.))
    was, then = [b.way_in[1:4].copy(), b.lever2.copy()], [b.way_in[1:4].copy(), b.lever2.copy()]
    for j, (x, y) in enumerate(BENDS[k]):
        side = (b.want[3], b.want[16])[j]
        q = np.where(at < (x + y) / 2, at - x + 710., at - y + 748.)
        w = up(max(x - 22, b.start + 4)) - up(y + 14)
        f, g = lambda c: np.interp(q, M[:, 1], M[:, c]), lambda c: np.interp(q, F[:, 1], F[:, c])
        m = [i + w * (z - i) for i, z in zip(m, (own[0] * f(2) / g(2), side * f(3), own[2] + side * .5 * (f(4) - g(4))))]
        a = max(2 * round((x - 710 + vf[1]) / 2), 2 * int(b.start / 2) + 4, BENDS[k][j - 1][1] + 2 if j else 0)
        then[j] = np.array([a, max(2 * round((x - 710 + vf[2]) / 2), a + 6), vf[3]])
    m[2] = np.clip(m[2], -3.5, 3.5)

    def use(n):
        v = np.zeros(7); v[1:4] = was[0] + n * (then[0] - was[0])
        lever(b, v, was[1] + n * (then[1] - was[1])); b.front, b.braking = 1.15 + n * (front - 1.15), braking
        b.set(1. + n * (least - 1.))
    way, n = carry(b, way, at, own, m, np.ones(len(at)), use, end - seconds * .3)
    finish(style, k, b, way, n, least, end, rng)


def carry(b, way, at, own, m, e, use, end):
    """from the own drive to the wanted one, a little at a time"""
    n, step = 0., .15
    while n < 1 and step > .008 and time.time() < end:
        q, hold = min(1, n + step), d.firm(b, way)
        V, B, Y = [x + (y - x) * e * q for x, y in zip(own, m)]
        b.follow(at, np.array([V, B, B, Y]), 2.); use(q)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 6); r = b.run(w)
        if r[5]:
            step /= 2; use(n); continue
        n, step, way = q, step * 1.5, (r[2], r[1], w[2])
    b.pull = 0.; use(n)
    return way, n


def train(style, k, seconds, teacher=None, seed=0):
    end, rng = time.time() + seconds, np.random.default_rng(k + 100 * seed)
    b, least = make(style, k)
    x0, y0, side0 = 710, 748, 1
    if teacher:                              # another hairpin that already goes well
        j = next(j for j, w in enumerate(BENDS) if w[0][0] == teacher)
        one, w = load(style, j); known, (x0, y0), side0 = one.way_in, BENDS[j][0], one.want[3]
    else:
        o = pickle.load(open(d.D + STYLES[style][0] + '.pkl', 'rb'))
        one = d.Bend(o['start'], o['seconds'], o.get('bends', ((d.A, d.B),)), o.get('to', d.TO))
        one.front, one.front_least, one.still, one.end_mps = o.get('four', (d.FRONT, 0., 1., 99.)); one.braking = o.get('braking', 9.)
        known = np.array(o['way_in'], float); one.way_in = known; one.set(o['least'], o.get('begins'))
        w = o['U'], *none(o['U'])
    M = one.run(w)[3]
    b.set(0.)
    way = b.U, b.run((b.U, *none(b.U)))[1], none(b.U)[1]
    tell('%s %d grip' % (style, BENDS[k][0][0]), b, way)
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    m, e, levers = [x.copy() for x in own], np.zeros(len(at)), [np.zeros(3), np.zeros(3)]
    up = lambda s: 1 / (1 + np.exp(-(at - s) / 2.))
    for j, (x, y) in enumerate(BENDS[k]):
        side = np.sign(b.r.h[int((x + y) / 4) + 5] - b.r.h[int((x + y) / 4) - 5])
        # the way in at its distance from the beginning, the way out at its distance from the end
        q = np.where(at < (x + y) / 2, at - x + x0, at - y + y0)
        w = up(max(x - 26, b.start + 4)) - up(y + 14)
        f = lambda c: np.interp(q, M[:, 1], M[:, c])
        turn = side * side0
        theirs = [own[0] * f(2) / lap(q, 0), turn * f(3), own[2] + turn * (f(4) - lap(q, 3))]
        m = [i + w * (n - i) for i, n in zip(m, theirs)]; e = np.maximum(e, w)
        a = max(2 * round((x - x0 + known[1]) / 2), 2 * int(b.start / 2) + 4, BENDS[k][j - 1][1] + 2 if j else 0)
        levers[j] = np.array([a, max(2 * round((x - x0 + known[2]) / 2), a + 6), known[3]])
    m[2] = np.clip(m[2], -3.5, 3.5)
    hard = np.array([0., 0., 1.])

    def use(n):
        v = np.zeros(7); v[1:4] = levers[0] * (1 - hard) + levers[0] * hard * n
        lever(b, v, levers[1] * (1 - hard) + levers[1] * hard * n if len(BENDS[k]) > 1 else np.zeros(3))
        b.set(least * min(1., .4 + .6 * n))
    way, n = carry(b, way, at, own, m, e, use, end - seconds * .3)
    finish(style, k, b, way, n, least, end, rng)


def power(style, k, seconds, later=0):
    """slower in, foot down long before the bend is over, all four wheels past the limit: the front ones pull it straight"""
    end = time.time() + seconds
    b, least = make(style, k)
    b.turns = tuple(float(np.sign(b.r.h[int((x + y) / 4) + 5] - b.r.h[int((x + y) / 4) - 5])) for x, y in BENDS[k])
    limit = [BENDS[k][1][0] - 8 if len(BENDS[k]) > 1 else b.to - 10, b.to - 10]
    b.bends = tuple((x + 16. + later, float(min(y + 16 + later, z))) for (x, y), z in zip(BENDS[k], limit)); b.set(0.)
    way = b.U, b.run((b.U, *none(b.U)))[1], none(b.U)[1]
    tell('%s %d grip' % (style, BENDS[k][0][0]), b, way)
    n = 0.
    for part in (0., .5, .75, 1.):
        b.set(least * part); new = b.better(d.firm(b, way), seconds / 10); r = b.run(new)
        if r[5]:
            break
        way, n = (r[2], r[1], new[2]), part
    finish(style, k, b, way, n, least * n, end, np.random.default_rng(k))


def on_rows(b, way, least):
    """The notes have a row every 2 m: the hand brake has to be pulled and let go on one of them (lever.py)"""
    was = b.way_in.copy(), b.lever2.copy()
    then = was[0].copy(), was[1].copy()
    then[0][1:3], then[1][:2] = 2 * np.round(was[0][1:3] / 2), 2 * np.round(was[1][:2] / 2)

    def use(n):
        lever(b, *[x + n * (y - x) for x, y in zip(was, then)]); b.set(least)
    n, step = 0., .25
    while n < 1 and step > .02:
        q, hold = min(1, n + step), d.firm(b, way)
        use(q); r = b.run(hold)
        if r[5]:
            step /= 2; use(n); continue
        way = b.better((r[2], r[1], hold[2]), 3); n = q
    if n < 1:
        print('   the hand brake is not on a row')
    return way


def finish(style, k, b, way, n, least, end, rng):
    """let go, end where the next stretch begins, then shaken"""
    b.set(least)
    way = on_rows(b, way, least)
    way = cut(b, way); J, way = settle(b, way, 25); way = cut(b, way); J, way = settle(b, way, 10)
    tell('%s %d copied %.2f' % (style, BENDS[k][0][0], n), b, way)

    def keep():
        pickle.dump(dict(J=J, U=way[0], least=least, begins=b.bends[0][0], way_in=b.way_in, lever2=b.lever2, start=b.start, seconds=len(way[0]) / 120, bends=b.bends, turns=b.turns, to=b.to, braking=b.braking,
                         four=(b.front, b.front_least, b.still, b.end_mps), copied=n), open(HERE + '%s_%d.pkl' % (style, BENDS[k][0][0]), 'wb'))
    keep()
    while time.time() < end:
        L = b.run(way)[3]
        at = np.arange(b.start, L[-1, 1] - 3, 1.)
        V, B, Y = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
        what, s, bump = rng.integers(3), rng.uniform(BENDS[k][0][0] - 28, BENDS[k][-1][1] + 6), lambda wide: np.exp(-((at - s) / wide) ** 2)
        if what in (0, 2):
            Y = np.clip(Y + rng.normal() * 1.2 * bump(rng.uniform(10, 28)), -3.5, 3.5)
        if what in (1, 2):
            V = V * (1 + rng.normal() * .05 * bump(rng.uniform(8, 25)))
        if what == 2:
            B = B + rng.normal() * .08 * bump(rng.uniform(6, 16))
        hold = d.firm(b, way)
        b.follow(at, np.array([V, B, B, Y]), rng.choice([.7, 1.5, 3.])); b.set(least)
        w = b.better(hold, 4); r = b.run(w)
        b.pull = 0.; b.set(least)
        if not r[5]:
            J_, w = settle(b, (r[2], r[1], w[2]), 8)
            if J_ < J - 1e-3:
                J, way = J_, w; keep()
    tell('%s %d trained' % (style, BENDS[k][0][0]), b, way)


def load(style, k):
    f = HERE + '%s_%d.pkl' % (style, BENDS[k][0][0])
    if not os.path.exists(f):
        return None
    o = pickle.load(open(f, 'rb'))
    b = d.Bend(o['start'], o['seconds'], o['bends'], o['to'])
    b.front, b.front_least, b.still, b.end_mps = o['four']; b.braking, b.end = o['braking'], (lap(b.to, 3), lap(b.to, 4)); b.turns = o.get('turns')
    if d.CAR != 'ae86' and abs(b.end[0]) > 2:        # its grip lap goes past the barrier closely there: a hand more room where one drive hands over to the next
        b.end = b.end[0] - .2 * np.sign(b.end[0]), b.end[1]
    lever(b, np.array(o['way_in'], float), np.array(o['lever2'], float)); b.set(o['least'])
    if d.CAR != 'ae86' and BENDS[k][0][0] in ON:     # past the barrier too, not only up to where the next one takes over
        b.to += ON[BENDS[k][0][0]]; b.end = lap(b.to, 3) * .95, lap(b.to, 4); b.set(o['least'])
        o['U'] = np.vstack([o['U'], np.repeat(o['U'][-1:], int(ON[BENDS[k][0][0]] / lap(b.to, 0) * 120) + 6, 0)])
        J, way = settle(b, (o['U'], b.run((o['U'], *none(o['U'])))[1], none(o['U'])[1]), 20)
        o['U'] = cut(b, way)[0]
    _, Z, U, _, _, lost = b.run((o['U'], *none(o['U'])))
    return None if lost else (b, (U, Z, none(U)[1]))


def tender(H, to, last):
    """The game reckons a little differently from here (the fifth digit). If that alone makes another drive of it, the notes ask too much:
    how much the arrival varies, 1 = a hundredth of a second"""
    N, rng, when = H.N.copy(), np.random.default_rng(1), []
    for _ in range(8):
        H.N = N * (1 + rng.normal(0, 1e-4, N.shape)); H.N[:, 9] = N[:, 9]
        o = H.run(end=to + 2, state=last); when.append(np.interp(to, o[:, 1], o[:, 0]) if o[-1, 1] > to else 99)
    H.N = N
    return 100 * np.std(when)


def fit(G, new, g, k, b, way, last, agains=(False, True)):
    """one stretch into the notes, practised from how the car arrives (last): the notes, their driver, whether it can be driven"""
    r, name, a = b.r, BENDS[k][0][0], b.start - 30
    t = lambda X, a, z: np.interp(z, X[:, 1], X[:, 0]) - np.interp(a, X[:, 1], X[:, 0])
    best = None
    for again in agains:                 # if it does not fit how the car really arrives: trained for some seconds from there
        if again:
            hold = d.firm(b, way)
            o = G.run(end=b.start, state=last); then = G.left[0], G.left[1], np.array([o[-1, 7], o[-1, 8] - o[-1, 9]])
            if d.CAR == 'ae86':
                b.z0, b.s0, b.was = then
                r_ = b.run(hold)
                if r_[5]:
                    break
                J, way = settle(b, (r_[2], r_[1], hold[2]), 15)
            else:                        # a little at a time: from where it was trained to how the car arrives
                was, n, step = (b.z0, b.s0, b.was), 0., .34
                while n < 1 and step > .02:
                    q = min(1., n + step); b.z0, b.s0, b.was = [x + q * (y - x) for x, y in zip(was, then)]
                    b.z0[28:30] = then[0][28:30]
                    hold = d.firm(b, way) if n else hold
                    r_ = b.run(hold)
                    if r_[5]:
                        step /= 2; continue
                    n, way = q, b.better((r_[2], r_[1], hold[2]), 4)
                    way = b.run(way)[2], b.run(way)[1], way[2]
                if n < 1:
                    b.z0, b.s0, b.was = was; break
                J, way = settle(b, way, 12)
        H = fo.Drive(d.into_notes(new, b, way), r, *dr.who(d.CAR)); i, j = int(np.ceil((b.start - H.first) / 2)), int((b.to - H.first) / 2) + 1
        there = H.N[i:j].copy(); H.N, H.K = G.N.copy(), G.K.copy(); H.N[i:j] = there      # all else stays as practised
        d.answers(b, way, H); first = H.N.copy()
        for much in (.5, .25, .1):
            H.N = first.copy(); off = d.practise(H, 40, a=b.start, b=b.to, state=last, much=much) + tender(H, b.to, last)
            if best is None or off < best[0]:
                best = off, H.N.copy(), H.K.copy(), H, d.into_notes(new, b, way)
            if off < 3:
                break
        if best[0] < 4:
            break
    off, N_, K_, H, merged = best; H.N, H.K = N_, K_
    soon = k + 1 < len(BENDS) and stretch(k + 1)[0] <= b.to + 12 and d.CAR != 'ae86'      # the next one is made to fit how this one arrives
    far = b.to + (2 if name in ON else 8 if soon else 60)
    o = H.run(end=far, state=last)
    q = (o[:, 1] > b.start) & (o[:, 1] < b.to)
    ok = o[-1, 1] > far - 1 and not o[:, 20].any() and off < 12
    tails = [np.degrees(np.abs(o[(o[:, 1] > x - 14) & (o[:, 1] < y), 3])).max() if ((o[:, 1] > x - 14) & (o[:, 1] < y)).any() else 0 for x, y in BENDS[k]]
    print('%d: %s off the notes %.1f, %+.2f s to grip, tail at most %s' % (name, 'good' if ok else 'STAYS GRIP', off, t(o, a + 1, b.to) - t(g, a + 1, b.to) if o[-1, 1] > b.to else 99, ' '.join('%.0f' % x for x in tails)), flush=True)
    return merged, H, ok


def join(style):
    """All of them into the notes of one road, one after the other, each practised from how the car really arrives. A bend that cannot be
    driven by the notes stays as it is in the grip lap, and is named."""
    new, good, r = dict(LAP), [], dr.Road('irohazaka_dh', 0., 1e6)
    ways = [load(style, k) for k in range(len(BENDS))]
    grip = fo.Drive(LAP, r, *dr.who(d.CAR)); grip.learn(); g = grip.run(standing=True)
    G, last = grip, None
    t = lambda X, a, z: np.interp(z, X[:, 1], X[:, 0]) - np.interp(a, X[:, 1], X[:, 0])
    for k, w in enumerate(ways):
        name = BENDS[k][0][0]
        if w is None:
            print('%d: nothing there' % name); continue
        b, way = w
        a = b.start - 30
        if last is None:
            G.run(end=a, standing=True)
        else:
            G.run(end=a, state=last)
        last = G.left
        merged, H, ok = fit(G, new, g, k, b, way, last)
        if ok:
            new, G = merged, H; good.append(name)
    write(style, G, new, g)


def one_shift(G):
    """Up and down again within a second, just before a bend: nobody does that, they hold the gear. Then practised once more from there"""
    for _ in range(4):
        o = G.run(standing=True); g = o[:, 26]; at = np.nonzero(np.diff(g))[0]
        back = [(o[a, 1], o[b, 1]) for a, b in zip(at, at[1:]) if g[a + 1] > g[a] and g[b + 1] < g[b] and o[b, 0] - o[a, 0] < 1.]
        if not back:
            return
        (a, b), N = back[0], G.N.copy()
        row = lambda s: int((s - G.first) / 2)
        to = next(ways[-1][1] for ways in BENDS if ways[-1][1] > b) + 40
        G.run(end=a - 20, standing=True); state = G.left
        G.N[row(a - 10):row(b + 6), 9] = N[row(a - 14), 9]
        o = G.run(standing=True)
        if o[-1, 1] < to or o[:, 20].any():  # the engine needs the higher gear there: then a little sooner, so that it is worth it
            G.N = N.copy(); G.N[row(a - 11):row(b), 9] = N[row(b - 6), 9]
        held, best = G.N.copy(), None
        for much in (.5, .25, .1):
            G.N = held.copy(); off = d.practise(G, 40, a=a - 18, b=to, state=state, much=much) + tender(G, to, state)
            if best is None or off < best[0]:
                best = off, G.N.copy()
        G.N = best[1]; o = G.run(standing=True)
        print('   gear held at %.0f m, off the notes %.1f, ticks at the barrier %d' % (a, best[0], (o[:, 20] > 0).sum()))
        if best[0] > 12 or o[-1, 1] < to or o[:, 20].any():
            G.N = N; return


def write(style, G, new, g):
    one_shift(G)
    new['gear'] = G.N[:, 9].copy(); new['U'] = new['U'].copy(); new['U'][0], new['U'][1], new['U'][2] = G.N[:, 5], G.N[:, 6], G.N[:, 7]
    o = G.run(standing=True)
    print('%s: whole road %.2f s, grip %.2f s, ticks at the barrier %d' % (style, np.interp(5116., o[:, 1], o[:, 0]), np.interp(5116., g[:, 1], g[:, 0]), (o[:, 20] > 0).sum()))
    out = d.notes_of('way_' + style)
    pickle.dump(dict(new, K=G.K), open(out, 'wb')); print(out)


def patch(style, metres):
    """some stretches of a joined road again; -METRE: back to grip there"""
    r = dr.Road('irohazaka_dh', 0., 1e6)
    grip = fo.Drive(LAP, r, *dr.who(d.CAR)); grip.learn(); g = grip.run(standing=True)
    new = pickle.load(open(d.notes_of('way_' + style), 'rb'))
    G = fo.Drive(new, r, *dr.who(d.CAR)); G.K = new['K'].copy()
    for x in sorted(metres):
        k = next(k for k, w in enumerate(BENDS) if w[0][0] == abs(x)); b, way = load(style, k)
        if x < 0:
            i, j = int(np.ceil((b.start - G.first) / 2)), int((b.to - G.first) / 2) + 1
            G.N[i:j], G.K[i:j] = grip.N[i:j], grip.K[i:j]
            new = dict(new, X=new['X'].copy(), U=new['U'].copy(), gear=new['gear'].copy())
            for name in ('X', 'U', 'gear'):
                new[name][..., i:j] = LAP[name][..., i:j]
            continue
        G.run(end=b.start - 30, standing=True)
        merged, H, ok = fit(G, new, g, k, b, way, G.left, (False, True, True, True))
        if ok:
            new, G = merged, H
    write(style, G, new, g)


if __name__ == '__main__':
    style, what = sys.argv[1:3]
    os.makedirs(HERE, exist_ok=True)
    if what == 'train':
        for x in sys.argv[4:]:               # METRE or METRE:TEACHER:SEED
            x, teacher, seed = ([int(i) for i in x.split(':')] + [0, 0])[:3]
            k = next(k for k, w in enumerate(BENDS) if w[0][0] == x)
            if style == 'power':
                power(style, k, float(sys.argv[3]), teacher)
            elif teacher == 4:                 # METRE:4 from the four-wheel drift of the same bend
                deepen(style, k, float(sys.argv[3]), seed)
            else:
                train(style, k, float(sys.argv[3]), teacher, seed)
    if what == 'again':                      # whole.py STYLE again SECONDS METRE...: goes on from what there is
        for x in sys.argv[4:]:
            k = next(k for k, w in enumerate(BENDS) if w[0][0] == int(x))
            b, way = load(style, k); way = way[0], b.run(way)[1], way[2]
            finish(style, k, b, way, 1., b.want[0], time.time() + float(sys.argv[3]), np.random.default_rng(k + int(time.time())))
    if what == 'join':
        join(style)
    if what == 'patch':                      # whole.py STYLE patch METRE...
        patch(style, [int(x) for x in sys.argv[3:]])
