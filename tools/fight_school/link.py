"""Two hairpins that follow each other, the other way round: the tail that comes back from the one goes out for the next. The driver of rally.py, twice
over: first the first bend is searched, then the second with the car as it comes out of the first; then drift.py works on both as one drive.
link.py search NAME SEED SECONDS DEGREES   -> data/drift/NAME.pkl    link.py on NAME SEED SECONDS [NEW]   shakes it (as better_way.py does)
link.py catch NAME NEW SECONDS METRE METRE DEGREES   lets go of the angle so far into the two bends
link.py copy NAME NEW SECONDS LATE LATE   the way in and round of way_in_fast, twice, so many metres later
link.py join NAME THEN NEW SECONDS METRE   the one until METRE, from there on like the other"""
import pickle, sys, time
import numpy as np, numba as nb
import drift as d, follow as fo, body

START, TO, BENDS = 4150., 4366., ((4232., 4264.), (4312., 4340.))      # Irohazaka: a right-hander, 34 m, a left-hander
FIRST = np.array([4226., 4306.])                                       # where the bends begin
NAMES = 'brake_at foot turn_at turn hand_at hand_m hard foot2 tail foot3 gas_at gas kb front y6 y18 y32 y46 k_place k_course y_before'.split()
#              brake  foot turn wheel  hand  m  hard foot2 tail foot3 gas_at gas kb front y..                k_place k_course, place before the bend
LO = np.array([-50., .3, -26., .02, -24.,  2., .2, 0., .10, 0.,  4., .1,  .5, .03, -2.5, -1., 0., -3.5, .01, .1, -3.4])
HI = np.array([-12., .85,  0., .35,   4., 16., 1., .7, .50, .5, 34., 1.,  6., .16,  3.0, 3.9, 3.9, 2.0, .15, 1.2, 2.5])
LO2, HI2 = LO.copy(), HI.copy()
LO2[0], HI2[0] = -26., -1.


@nb.njit(cache=True)
def drive(q, z0, was0, s0, T, N, K, first, car, road, slope, width, want0):
    """q: a row for each bend, places as metres from where it begins and, across the road, towards its inside"""
    n, want = len(q), want0.copy()
    want[8], want[9], want[10] = FIRST[0] + q[0, 4], FIRST[0] + q[0, 4] + q[0, 5], q[0, 6]
    if n > 1:
        want[17], want[18], want[19] = FIRST[1] + q[1, 4], FIRST[1] + q[1, 4] + q[1, 5], q[1, 6]
    side = np.array([want[3], want[16]])
    at, ys = np.zeros(5 * n), np.zeros(5 * n)
    for i in range(n):
        at[5 * i:5 * i + 5] = FIRST[i] + np.array([-10., 6., 18., 32., 46. if i == n - 1 else 40.])
        ys[5 * i] = side[i] * q[i, 20]; ys[5 * i + 1:5 * i + 5] = side[i] * q[i, 14:18]
    if n > 1:
        for i in range(1, 5 * n):
            at[i] = max(at[i], at[i - 1] + 1.)
    z, was, s, row, r, two = z0.copy(), was0.copy(), s0, np.zeros(31), np.zeros(d.R), np.zeros(2)
    U, J, most, had = np.zeros((T, 2)), 0., np.zeros(2), 0.
    for k in range(T):
        s1, lat, xi = fo.place(z, road[0], road[1], road[2], s)[:3]
        beta = np.arctan2(z[4], z[3]); rate = (beta - had) * 120; had = beta
        h = 1 if n > 1 and s1 >= FIRST[1] + q[1, 2] else 0                    # the bend the hands are at
        f = 1 if n > 1 and s1 >= FIRST[1] + q[1, 0] else 0                    # and the foot
        do = fo.hands(z, s1, lat, xi, N, K, first, two, car[0])[0]
        if h == 0 and s1 < FIRST[0] + q[0, 2]:
            u0 = do[0]
        else:
            p, sg, on = q[h], side[h], s1 - FIRST[h]
            c = int(s1 / 2)
            curv = (road[2][min(c + 4, len(road[2]) - 1)] - road[2][c + 1]) / 6.
            y = np.interp(s1, at, ys)
            if s1 > at[-1]:
                w = min((s1 - at[-1]) / 14, 1.); y = (1 - w) * ys[-1] + w * N[int((s1 - first) / 2), 3]
            phi = min(max(p[13] * min(max(curv * 14., -1.), 1.) + p[18] * (y - lat) - p[19] * (xi + beta), -.12), .12)
            u0 = np.arctan2(z[4] + 1.2 * z[5], max(z[3], 2.)) + phi
            out = min(max(-sg * beta / .10, 0.), 1.)
            if on < 12 and out < 1:
                u0 = (1 - out) * sg * p[3] + out * u0
        p, on, tail, back = q[f], s1 - FIRST[f], -side[f] * beta, side[f] * rate
        if on < p[0]:
            u1 = max(do[1], 0.) - max(do[2], 0.)
        elif on < max(p[2], p[4] + p[5]):
            u1 = -p[1] if on < p[2] else -p[7]
        else:
            wanted = p[8] * min(max((64 - on) / 28, 0.), 1.)
            u1 = -p[9] if on < p[10] else p[11] + (1 - p[11]) * min(max((on - 34) / 14, 0.), 1.)
            if on > p[10] or tail < wanted:
                u1 += p[12] * (wanted - tail) + .25 * back
            if on < p[10]:
                u1 = min(u1, 0.)
        u0 = min(max(u0, was[0] - body.WHEEL_RATE / 120, -body.FULL_LOCK), was[0] + body.WHEEL_RATE / 120, body.FULL_LOCK)
        u1 = min(max(min(max(u1, -1.), 1.), was[1] - .12), was[1] + .12)
        u = np.array([u0, u1]); U[k] = u
        s = d.one(z, was, s, u, car, road, slope, width, want, row, r)
        J += min(d.score(r, d.WEIGHT), 20.)
        beta = np.arctan2(z[4], z[3])
        for i in range(n):
            if 0 < s - FIRST[i] < 40:
                most[i] = max(most[i], -side[i] * beta)
        was = u
        if abs(beta) > 1.4 or z[3] < 3 or r[0] > 1.5 or J != J:
            return 100 + (T - k) + (0. if J == J else 1e3), U, most, True
    return J + d.well(s, z), U, most, False


def both(seconds, bends=BENDS, to=TO):
    b = d.Bend(START, seconds, bends, to)
    if len(bends) > 1:                       # at TO the grip lap brakes for the next hairpin: be where it is, and heading there. Without this they arrive 15 km/h too fast
        lap = b.F.lap
        b.end = tuple(np.interp(TO, lap['at'], lap['X'][i]) for i in (3, 4))
    b.set(1.5)
    return b


def none(b):
    T = len(b.U)
    return np.zeros((T + 1, d.N)), np.zeros((T, d.M, d.N))


def tell(what, b, way):
    J, _, _, L, _, lost = b.run(way)
    g = lambda s, c: np.interp(s, L[:, 1], L[:, c])
    print('%s %.2f%s %.2f s to 4360 m = %.2f + %.2f + %.2f + %.2f | km/h %s | tail to the left %s' % (what, J, ' LOST' if lost else '', g(4360, 0) - g(START + .5, 0), g(4236, 0) - g(START + .5, 0),
        g(4264, 0) - g(4236, 0), g(4316, 0) - g(4264, 0), g(4360, 0) - g(4316, 0), ' '.join('%.0f' % (g(s, 2) * 3.6) for s in (4200, 4220, 4230, 4245, 4260, 4280, 4300, 4310, 4325, 4345)),
        ' '.join('%.0f' % -np.degrees(g(s, 3)) for s in range(4212, 4352, 7))), flush=True)
    return J


def keep(name, b, way, J):
    pickle.dump(dict(J=J, U=way[0], least=1.5, begins=b.bends[0][0], way_in=b.way_in, lever2=b.lever2, start=b.start, seconds=len(b.U) / 120, bends=b.bends, to=b.to), open(d.D + name + '.pkl', 'wb'))


def settle(b, way, seconds, name=None):
    last, end, J = 1e9, time.time() + seconds, 1e9
    while time.time() < end:
        hold = d.firm(b, way)
        new = b.better(hold, 10)
        J, Z, U, _, _, lost = b.run(new)
        if lost:
            return 1e9, way
        way = U, Z, new[2]
        if name:
            tell(name, b, way); keep(name, b, way, J)
        if last - J < 1e-3:
            break
        last = J
    return J, way


def climb(f, k, rng, end, x0=None, size=.15):
    """CMA-ES, begun again whenever it is stuck"""
    lam, mu, best = 24, 12, (1e9, None)
    w = np.log(mu + .5) - np.log(np.arange(1, mu + 1)); w /= w.sum(); me = 1 / (w ** 2).sum()
    cc, cs, c1 = 4 / (k + 4), (me + 2) / (k + me + 5), 2 / ((k + 1.3) ** 2 + me)
    cm, chi = min(1 - c1, 2 * (me - 2 + 1 / me) / ((k + 2) ** 2 + me)), np.sqrt(k) * (1 - 1 / (4 * k))
    while time.time() < end:
        X = rng.random((400, k)) if x0 is None else np.vstack([x0, x0 + size * rng.normal(size=(24, k))])
        m, C, sg, pc, ps, stall, last = X[np.argmin([f(x) for x in X])].copy(), np.eye(k), size, np.zeros(k), np.zeros(k), 0, 1e9
        while time.time() < end and sg > .002 and stall < 60:
            e, B = np.linalg.eigh((C + C.T) / 2); e = np.sqrt(np.maximum(e, 1e-12))
            Y = (rng.normal(size=(lam, k)) * e) @ B.T
            F = np.array([f(m + sg * y) for y in Y]); o = F.argsort()
            if F[o[0]] < best[0]:
                best = F[o[0]], m + sg * Y[o[0]]
            stall, last = 0 if F[o[0]] < last - .02 else stall + 1, min(last, F[o[0]])
            y = w @ Y[o[:mu]]; m = m + sg * y
            ps = (1 - cs) * ps + np.sqrt(cs * (2 - cs) * me) * (B @ ((B.T @ y) / e))
            pc = (1 - cc) * pc + (np.linalg.norm(ps) / chi < 1.5) * np.sqrt(cc * (2 - cc) * me) * y
            C = (1 - c1 - cm) * C + c1 * np.outer(pc, pc) + cm * (Y[o[:mu]].T * w) @ Y[o[:mu]]
            sg = min(sg * np.exp(cs / (1 + cs) * (np.linalg.norm(ps) / chi - 1)), .4)
        print('   this start %.2f, best %.2f' % (last, best[0]), flush=True)
    return best


def search(name, seed, seconds, degrees):
    rng, t0, k = np.random.default_rng(seed), time.time(), len(LO)
    over = lambda x: 50 * (np.maximum(np.abs(x - .5) - .5, 0) ** 2).sum()
    want = np.radians(degrees)
    b1, b2 = both(8.3, BENDS[:1], 4290.), both(14.6)
    one = lambda x: (LO + (HI - LO) * np.clip(x[:k], 0, 1))[None]
    two = lambda x: np.vstack([one(x), LO2 + (HI2 - LO2) * np.clip(x[k:], 0, 1)])

    def go(b, q):
        return drive(q, b.z0, b.was, b.s0, len(b.U), b.F.N, b.F.K, b.F.first, *b.on)

    def f1(x):
        J, _, most, _ = go(b1, one(x))
        return J + 200 * max(want - most[0], 0) + over(x)

    def f2(x):
        J, _, most, _ = go(b2, two(x))
        return J + 200 * np.maximum(want - most, 0).sum() + over(x)
    J, x1 = climb(f1, k, rng, t0 + seconds * .4)
    print('first bend %.2f, %.0f s' % (J, time.time() - t0), flush=True)
    J, x2 = climb(lambda x: f2(np.r_[x1, x]), k, rng, t0 + seconds * .8)
    print('second bend %.2f, %.0f s' % (J, time.time() - t0), flush=True)
    J, x = climb(f2, 2 * k, rng, t0 + seconds, np.r_[x1, x2], .02)
    q = two(x)
    for row in q:
        print('   ' + ' '.join('%s %.2f' % a for a in zip(NAMES, row)))
    U = go(b2, q)[1]
    b2.way_in = np.array([0., FIRST[0] + q[0, 4], FIRST[0] + q[0, 4] + q[0, 5], q[0, 6], 0., 0., 0.])
    b2.lever2 = np.array([FIRST[1] + q[1, 4], FIRST[1] + q[1, 4] + q[1, 5], q[1, 6]])
    b2.set(1.5)
    Z, K = none(b2)
    J = tell('the driver', b2, (U, Z, K)); keep(name, b2, (U, Z, K), J)
    settle(b2, (U, b2.run((U, Z, K))[1], K), 40, name)


def load(name):
    o = pickle.load(open(d.D + name + '.pkl', 'rb'))
    b = both(o['seconds'], o['bends'], o['to'])
    b.way_in, b.lever2 = np.array(o['way_in'], float), np.array(o['lever2'], float); b.set(1.5)
    Z, K = none(b)
    r = b.run((o['U'], Z, K))
    return b, (r[2], r[1], K)


def on(name, seed, seconds, new):
    b, way = load(name)
    rng, t0 = np.random.default_rng(seed), time.time()
    J, way = settle(b, way, 12)
    tell('from', b, way)

    def use(v, l2, pull=0.):
        b.pull, b.way_in, b.lever2 = pull, v, l2; b.set(1.5)
    v, l2, grip = b.way_in, b.lever2, b.run((b.U, *none(b)))[3]
    while time.time() - t0 < seconds:
        L = b.run(way)[3]
        at = np.arange(START, L[-1, 1] - 4, 1.)
        V, B, Y = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
        what, s, bump = rng.integers(4), rng.uniform(4185, 4345), lambda wide: np.exp(-((at - s) / wide) ** 2)
        if what == 3:                                # somewhere on the way: more like the grip lap, line and speed, and a smaller tail
            m = rng.uniform(.3, 1.) * bump(rng.uniform(10, 30)); V, Y = [x + m * (np.interp(at, grid, col) - x) for x, grid, col in ((V, grip[:, 1], grip[:, 2]), (Y, grip[:, 1], grip[:, 4]))]; B = B * (1 - m * rng.random())
        if what in (0, 2):
            Y = np.clip(Y + rng.normal() * 1.4 * bump(rng.uniform(10, 28)), -3.8, 3.8)
        if what in (1, 2):
            V = V * (1 + rng.normal() * .06 * bump(rng.uniform(8, 25)))
        if what == 2:
            B = B + rng.normal() * .12 * bump(rng.uniform(6, 16))
        v_, l_ = v.copy(), l2.copy()
        for a, i in ((v_, 1), (l_, 0)):              # the hand brake: elsewhere, longer, harder
            if rng.random() < .35:
                a[i] += rng.normal() * 2; a[i + 1] = max(a[i + 1] + rng.normal() * 2, a[i] + 2); a[i + 2] = np.clip(a[i + 2] + rng.normal() * .1, .15, 1.)
        hold = d.firm(b, way)
        b.follow(at, np.array([V, B, B, Y]), rng.choice([.7, 1.5, 3.])); use(v_, l_, b.pull)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 8); r = b.run(w)
        use(v_, l_)
        if not r[5]:
            J_, w = settle(b, (r[2], r[1], w[2]), 18)
            if J_ < J - 1e-3:
                J, way, v, l2 = J_, w, v_, l_
                tell('%3.0f s' % (time.time() - t0), b, way); keep(new, b, way, J)
        use(v, l2)


def catch(name, new, seconds, from1, from2, tail):
    """in as it is, then, from1 and from2 metres into the bends, tail back to so many degrees and round like the grip lap; then let go"""
    b, way = load(name)
    end, n, step = time.time() + seconds, 0., .12
    grip, L = b.run((b.U, *none(b)))[3], b.run(way)[3]
    tell('from', b, way)
    at = np.arange(START, min(L[-1, 1], grip[-1, 1]) - 4, 1.)
    own, m = [[np.interp(at, x[:, 1], x[:, c]) for c in (2, 3, 4)] for x in (L, grip)]
    up = lambda s, w=2.5: 1 / (1 + np.exp(-(at - s) / w))
    m[1] = -np.radians(tail) * (up(FIRST[0] + from1) - up(4270.)) + np.radians(tail) * (up(FIRST[1] + from2) - up(4350.))
    e = up(FIRST[0] + from1) - up(FIRST[1] - 18.) + up(FIRST[1] + from2)
    m[1] = np.where((at > 4274) & (at < FIRST[1] - 18), 0., m[1])
    while n < 1 and step > .01 and time.time() < end - seconds * .4:
        q, hold = min(1, n + step), d.firm(b, way)
        V, B, Y = [x + (y - x) * e * q for x, y in zip(own, m)]
        b.follow(at, np.array([V, B, B, Y]), 2.5); b.set(1.5)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 8); r = b.run(w)
        if r[5]:
            step /= 2; continue
        n, step, way = q, step * 1.4, (r[2], r[1], w[2])
        tell('%.2f of the way' % n, b, way)
    b.pull = 0.; b.set(1.5)
    settle(b, way, end - time.time(), new)


def copy(name, new, seconds, on1, on2, model='way_in_fast'):
    """both bends like the one that is known, 706 to 754 m (the second one in the mirror), on1 and on2 metres later or earlier; then let go"""
    b, way = load(name)
    end, n, step = time.time() + seconds, 0., .15
    o = pickle.load(open(d.D + model + '.pkl', 'rb'))
    one = d.Bend(o['start'], o['seconds']); one.way_in = np.array(o['way_in'], float); one.set(o['least'], o['begins'])
    M, L = one.run((o['U'], *none(one)))[3], b.run(way)[3]
    tell('from', b, way)
    at = np.arange(START, L[-1, 1] - 4, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    m, e, up = [x.copy() for x in own], np.zeros(len(at)), lambda s, w=2.: 1 / (1 + np.exp(-(at - s) / w))
    for first, late, side, a, z in ((FIRST[0], on1, 1, -24, 58), (FIRST[1], on2, -1, -12, 60)):
        w = up(first + a) - up(first + z)
        q = at - first - late + 706.
        m = [x + w * (np.interp(q, M[:, 1], M[:, c]) * (side if c > 2 else 1) - x) for x, c in zip(m, (2, 3, 4))]
        e = np.maximum(e, w)
    while n < 1 and step > .01 and time.time() < end - seconds * .5:
        q, hold = min(1, n + step), d.firm(b, way)
        V, B, Y = [x + (y - x) * e * q for x, y in zip(own, m)]
        b.follow(at, np.array([V, B, B, Y]), 2.); b.set(1.5)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 9); r = b.run(w)
        if r[5]:
            step /= 2; continue
        n, step, way = q, step * 1.5, (r[2], r[1], w[2])
        tell('%.2f of the way' % n, b, way)
    b.pull = 0.; b.set(1.5)
    settle(b, way, end - time.time(), new)


def join(name, then, new, seconds, metre):
    """the one up to that metre, from there on like the other; then let go"""
    b, way = load(name)
    b2, w2 = load(then)
    end, n, step = time.time() + seconds, 0., .2
    L, M = b.run(way)[3], b2.run(w2)[3]
    tell('from', b, way); tell('and', b2, w2)
    if metre < FIRST[1] - 25:
        b.lever2 = b2.lever2
        b.set(1.5)
        r = b.run(d.firm(b, way))
        if r[5]:
            b.lever2 = load(name)[0].lever2; b.set(1.5)
    at = np.arange(START, min(L[-1, 1], M[-1, 1]) - 4, 1.)
    e = 1 / (1 + np.exp(-(at - metre) / 2.5))
    own, m = [[np.interp(at, x[:, 1], x[:, c]) for c in (2, 3, 4)] for x in (L, M)]
    while n < 1 and step > .01 and time.time() < end - seconds * .5:
        q, hold = min(1, n + step), d.firm(b, way)
        V, B, Y = [x + (y - x) * e * q for x, y in zip(own, m)]
        b.follow(at, np.array([V, B, B, Y]), 2.); b.set(1.5)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 9); r = b.run(w)
        if r[5]:
            step /= 2; continue
        n, step, way = q, step * 1.5, (r[2], r[1], w[2])
        tell('%.2f of the way' % n, b, way)
    b.pull = 0.; b.set(1.5)
    settle(b, way, end - time.time(), new)


if __name__ == '__main__':
    x = sys.argv[2:]
    if sys.argv[1] == 'search':
        search(x[0], int(x[1]), float(x[2]), float(x[3]))
    elif sys.argv[1] == 'copy':
        copy(x[0], x[1], *map(float, x[2:5]))
    elif sys.argv[1] == 'join':
        join(x[0], x[1], x[2], float(x[3]), float(x[4]))
    elif sys.argv[1] == 'catch':
        catch(x[0], x[1], *map(float, x[2:6]))
    else:
        on(x[0], int(x[1]), float(x[2]), x[3] if len(x) > 3 else x[0])
