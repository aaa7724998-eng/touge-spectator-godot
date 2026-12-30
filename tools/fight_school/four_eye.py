"""The four-wheel drift as the owner wants it (2026-12-29), driven by eye: THE LINE OF GRIP, but with a slip angle, front and rear tires at their best
at the same time: the most the car can hold sideways. The angle is what comes of it (5 degrees where it is fast), never the aim.
1 begun by trail braking: what the front tires do not need for turning they brake with, the weight stays on the nose and the tail comes; never the hand brake
2 so fast into the bend that the front tires are used up
3 while they are, the right foot steers: it holds the angle   4 the angle is the brake   5 when the front tires hold again, the hands take over
6 the weight flows: water in a cup goes round along the rim and is not spilled
four_eye.py ROAD CAR FROM TO [TRIES]     one bend after another between those metres, each arrived at by grip. -> data/skill/four_ROAD_CAR_METRE.pkl"""
import os, pickle, sys, time
import numba as nb, numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import by_eye as eye, body, follow as fo, skill, test_car as tc
from by_eye import G, ROAD_GRIP
from skill import at

HERE = skill.HERE
NAMES = 'grip turn trail trail_m swing swing_m tail gas foot back nose front quick loose deep'.split()
#   speed (grip share); hands turn in so many m before the bend; brake then, and m until it is let go; swing the other way first (share of what the front holds), m; tail, rad;
#   gas it is held with; foot per rad; m before the end from where the tail comes back; hands per rad once they have the say; front tires worked so far past their best; so many m at the start of the turn with all the front tires can do, to throw the weight over; how far past its best the rear may slide before the foot comes up;
#   and so many m later on the brake than the bend asks for: that speed is braked off inside it
MEAN = np.array([.98, 4., .80, 18., .05, 9., .17, .35, 3., 6., 1., 1.1, 3., 1.4, 5.])
WIDE = np.array([.06, 4., .15, 6., .10, 2.5, .03, .15, 1.2, 6., .7, .12, 3., .15, 4.])
LEAST = np.array([.55, -4., .3, 6., 0., 5., .12, .0, 2., -12., 0., .8, 0., 1.05, 0.])
MOST = np.array([1.5, 28., 1.2, 40., 1.3, 16., .30, 1., 9., 25., 5., 1.5, 16., 2., 18.])
WIDE_M = .45             # beside the line on the outside of a bend: from here on they lift
SCARED = .15             # rad the rear tires slip: from there somebody who grips begins to catch the car
CUP = np.sqrt(9.81 * 1.84 / .035), .06          # how water swings in a paper cup 7 cm wide (first mode of a round cup), and how fast it calms down


@nb.njit(cache=True)
def water(ahead, side, dt=1 / 120):
    """g of the car -> how high the water stands at the rim and where, in g: (n, 2)"""
    w, calm = CUP
    x, v, out, h = np.zeros(2), np.zeros(2), np.zeros((len(ahead), 2)), dt / 8
    for i in range(len(ahead)):
        for _ in range(8):
            v[0] += h * (w * w * (ahead[i] - x[0]) - 2 * calm * w * v[0])
            v[1] += h * (w * w * (side[i] - x[1]) - 2 * calm * w * v[1])
            x += h * v
        out[i] = x
    return out


@nb.njit(cache=True)
def fastest_driven(z, to_fore):
    front, rear = max(z[6], z[7]), max(z[8], z[9])
    return rear if to_fore == 0 else front if to_fore == 1 else max(front, rear)


@nb.njit(cache=True)
def go(z, s, was, launched, end, car, road, slope, width, L, Bs, late, box):
    """until END. Bs: the slides, one row each: from, to, side of the bend and the habits. -> rows of time, metre, speed, tail out, off, steer, gas, brake, front, rear, barrier, g ahead, g sideways, who steers (1 foot, 0 hands), place"""
    p, g, c = car
    slick = L[0, 5] if L.shape[1] > 5 else 1.                      # how good the road is: snow
    out, n, row, ones = np.zeros((int(end * 6) + 9000, 15)), 0, np.zeros(31), np.ones(4) * slick
    which, slid, was_gas, was_brake = -1, 0., 0., 0.              # slid: how far the weight alone has brought the tail
    z[27] = 0.
    while s < end and n < len(out):
        s, lat, xi, a, i, t = fo.place(z, road[0], road[1], road[2], s)
        # the slide they are at: the last one they have begun to get ready for
        j = max(which, 0)
        while j + 1 < len(Bs) and s - late >= Bs[j + 1, 0] - Bs[j + 1, 4] - Bs[j + 1, 8]:
            j += 1
        if j != which:
            which, slid = j, 0.
            b = Bs[j]
            x, y, side = b[0], b[1], b[2]
            speed, turn_m, trail, trail_m, swing, swing_m, tail, gas0, foot, back, nose_k, front, quick_m, loose, deep_m = b[3:18]
            turn_at = x - turn_m
        v = max(np.sqrt(z[3] ** 2 + z[4] ** 2), 1.)
        beta = np.arctan2(z[4], z[3])
        # how far the rear tires themselves slip sideways: in a tight bend the middle of the car points elsewhere, by 6 degrees in a hairpin
        tail_out = -side * np.arctan2(z[4] - p[2] * p[3] * z[5], max(z[3], 1.))
        f, far = s - late, max(eye.CALM_S * v, 5.)
        off, way = lat - at(L, s, 0), xi + beta - at(L, s, 1)
        bend = at(L, s + eye.SEES_S * v, 2) - off / far ** 2 - way / far * 1.6
        if L.shape[1] > 5:
            slick = at(L, s, 5); ones[:] = slick                    # and how much of the rubber is left by then
        if L.shape[1] > 8:                                          # which is not the same in front and behind
            ones[:2] = at(L, s, 7); ones[2:] = at(L, s, 8)
        asks = bend * v * v / (G * .95 * ROAD_GRIP * slick)
        nose = np.arctan2(z[4] + p[41] * z[5], max(z[3], 1.))
        inside = turn_at <= f < y + 25
        # how far out the tail should be: comes in as the car turns, further if it runs wide, goes home at the end
        want_tail = 0.
        if inside:
            want_tail = tail * min((f - turn_at) / 14., 1.) * min(max((y - back + 16 - s) / 16., 0.), 1.)
        # what the front tires still have to give decides who steers
        used = min(max((side * asks - .70) / .25, 0.), 1.) if inside and want_tail > 0 else 0.
        phi = .62 * asks * p[45] + .22 * (bend * v - z[5])
        if inside:
            phi += .22 * nose_k * side * (want_tail - tail_out) * (1 - used if tail_out < want_tail else 1.)        # too far out is always for the hands
            if (row[18] + row[19]) / 2 >= 1.05 and tail_out > .1:       # the rear tires are past their best and the tail is out: the weight has done it
                slid = 1.
            fresh = min(max((turn_at + quick_m - f) / 3., 0.), 1.) * (1 - slid)
            phi = phi * (1 - fresh) + fresh * side * front * p[45]
        most = p[45] * (front if inside else 1.)
        phi = min(max(phi, -most), most)
        if turn_at - swing_m <= f < turn_at:
            q = (f - turn_at + swing_m) / swing_m
            phi = phi * (1 - swing) - side * swing * p[45] * np.sin(np.pi * q)
        # nobody meant the tail to come out: hands off the bend, foot off the brake
        scared = min(max((abs(tail_out) - SCARED) / .12, 0.), 1.) if want_tail == 0. and L.shape[1] > 5 else 0.
        phi *= 1 - scared
        steer = min(max(nose + phi, was - body.WHEEL_RATE / 120, -body.FULL_LOCK), was + body.WHEEL_RATE / 120, body.FULL_LOCK)
        m = f - deep_m * min(max((x + 5 - f) / 5., 0.), 1.) if f > x - 90 and f < y else f
        # the nose pushes out of the bend: lift, before the barrier does it
        wide = 0.
        if L.shape[1] > 5 and want_tail == 0. and abs(bend) > .004:
            turning = np.sign(at(L, s, 2))
            wide = min(max((-turning * off - WIDE_M) / 1., 0.), 1.) * min(max((-turning * way + .03) / .04, 0.), 1.)
        want, soon = at(L, m, 3) * (1 - .18 * wide), at(L, m + max(.10 * v, 2.), 3) * (1 - .18 * wide)
        acc = (soon ** 2 - want ** 2) / 2 / max(.10 * v, 2.) + 2.5 * (want - v)
        left = np.sqrt(max(1 - min(abs(asks), 1.) ** 2, .06))
        w = z[6:10] / v - 1
        # gas and brake of somebody who grips
        gas = min(max(.25 + acc / 4., 0.), 1.) if acc > -.4 else 0.
        brake = min(-acc / (9.5 * ROAD_GRIP), 1.) if acc <= -.4 else 0.
        if inside:
            # once the weight has brought the tail out the angle takes over from the brake: a foot still on it keeps the front tires busy and the tail comes home
            stays = min(max((tail_out / max(want_tail, .01) - .6) / .4, 0.), 1.) * (1 - min(max((tail_out - want_tail) / .10, 0.), 1.)) if slid >= 1 else 1.
            if f < turn_at + trail_m and stays > 0:
                # trail braking: what the front tires do not need for turning they brake with, so they stay at their best from the straight into the bend,
                # the weight stays on the nose and the tail comes light
                turns = min(abs(z[23]), .97 * ROAD_GRIP) / ROAD_GRIP
                brake, gas = trail * np.sqrt(1 - turns ** 2) * min((turn_at + trail_m - f) / 5., 1.) * min(max((v - at(L, f, 3) + .5) / 1.5, 0.), 1.) * stays, 0.
            else:
                brake = 0.                                      # from here on the angle is the brake
                rate = -side * (z[23] * G / v - z[5])          # how fast the tail goes out
                holds = gas0 + foot * (want_tail - tail_out) - .25 * rate
                away_ = 1 - .85 * min(max((tail_out - want_tail - .03) / .12, 0.), 1.)
                came = slid >= 1 or f > (x + y) / 2            # not before the weight has done it
                rub = (row[18] + row[19]) / 2
                away_ *= 1 - min(max((rub - loose) / .8, 0.), 1.)       # a rear tire past its best holds less: the foot feels it
                gas = 0. if not came else used * holds * (1 - min(max((rub - loose) / .8, 0.), 1.)) + (1 - used) * max(gas, .35 if want_tail > 0 else 0.) * away_
        elif L.shape[1] > 6:              # the foot knows how much of the engine the driven wheels can hold here, beside what the bend takes
            gas = min(gas, max(1.15 * slick * left * at(L, s, 6) * p[29] * p[0] / (.9 * p[23] * g[int(z[28])] * p[26]), .10))
        elif p[36] == 0:
            gas = min(gas, max(1.15 * left, .15))
        brake *= 1 - .8 * scared
        if want_tail == 0.:
            gas *= 1 - .7 * scared
            gas *= 1 - min(max((w.max() - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
        brake *= 1 - min(max((-w.min() - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
        if not launched:            # off the line: the foot holds the wheels just loose
            steer = min(max((at(L, s, 0) - lat) * .1 - xi, -.2), .2)
            gas = was_gas = min(max(1 - (fastest_driven(z, p[52]) - v - fo.LAUNCH_SLIP) * .4, .25), 1.); brake = 0.
        # a foot moves, it does not jump
        gas = min(max(gas, was_gas - .06, 0.), was_gas + .05, 1.)
        brake = min(max(brake, was_brake - .06, 0.), was_brake + .08, 1.)
        was, was_gas, was_brake = steer, gas, brake
        do = np.array([steer, gas, brake, 0., 0., 2.])
        if z[33] == 0 and z[29] <= 0:
            rpm, now = tc.driven(z, p[52]) * 60 / (2 * np.pi * p[29]) * p[26], int(z[28])
            gear = int(L[min(int(s / 2) + 1, len(L) - 1), 4])
            if now < len(g) - 1 and gas > .3 and (gear > now and rpm * g[now] > p[42] or rpm * g[now] > p[43]):
                z[28], z[29] = now + 1, fo.SHIFT_S
            elif gear < now and rpm * g[gear] < p[44] and launched:
                z[28] = gear
        up = slope[i] + t * (slope[i + 1] - slope[i])
        for _ in range(fo.SUBSTEPS):
            tc.step(z, do, p, g, c, ones, up, row, a, fo.DT)
        fr, re, wide = lat + box[0] * np.sin(xi), lat - box[1] * np.sin(xi), box[2] * abs(np.cos(xi))
        deep = max(abs(fr), abs(re)) + wide - (width[i] + t * (width[i + 1] - width[i])) / 2
        o = out[n]; n += 1
        o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7] = z[30], s, v, -side * beta, off, steer, gas, brake
        o[8], o[9], o[10], o[11], o[12], o[13], o[14] = (row[16] + row[17]) / 2, (row[18] + row[19]) / 2, deep, z[22], z[23], used, lat
        launched = launched or v > 6
        if launched and v < 2.5 or launched and abs(beta) > 1.3 or deep > .6 or not v < 200:
            break
    return out[:n], s, was


def judge(o, b, tail):
    """the owner's conditions, in numbers. -> dict"""
    x, y = b[0], b[1]
    q = (o[:, 1] > b[0] - b[4]) & (o[:, 1] < y + 5)
    slides = q & (o[:, 9] > 1) & (o[:, 3] > np.radians(3))
    foot = slides & (o[:, 13] > .5)
    entry = q & (o[:, 1] < (x + y) / 2)
    m = (o[:, 1] > b[0] - b[4] - b[8]) & (o[:, 1] < y + 30)
    cup = water(o[:, 11], o[:, 12])
    high = np.hypot(cup[:, 0], cup[:, 1])[m]
    calm = np.hypot(o[:, 11], o[:, 12])[m]
    top = lambda a: float(a.max()) if len(a) else 0.
    e = np.flatnonzero(slides)
    foot_on = np.flatnonzero(q & (o[:, 6] > .1) & (o[:, 1] > x - b[4] + 1) & (o[:, 1] < y))
    before = q & (np.arange(len(o)) < (foot_on[0] if len(foot_on) else len(o)))
    # from when it is out until the bend ends it stays out
    first = np.flatnonzero(q & (o[:, 3] > np.radians(.5 * tail)))
    stays = (np.arange(len(o)) >= (first[0] if len(first) else len(o))) & (o[:, 1] < y - 10)
    # what the slide does to the speed with no foot on the brake
    free = slides & (o[:, 7] < .02) & (o[:, 11] < 0)
    bend = (o[:, 1] > x) & (o[:, 1] < y)
    both = np.minimum(o[bend, 8], o[bend, 9]) if bend.any() else np.zeros(1)
    held = np.hypot(o[bend, 11], o[bend, 12]) if bend.any() else np.zeros(1)
    started = np.flatnonzero(q & (o[:, 9] > 1))
    late = bend & (o[:, 1] > (x + y) / 2)
    on = np.arange(len(o)) >= (started[0] if len(started) else len(o))
    on &= o[:, 1] < y - 10
    whole = (o[:, 1] > x) & (o[:, 1] < y - 8)
    return dict(short=float(np.maximum(1 - o[whole, 9], 0).mean()) if whole.any() else 1., rear_least=float(np.convolve(o[on, 9], np.ones(9) / 9, 'valid').min()) if on.sum() > 20 else 0., line=top(abs(o[late, 4])), into=top(abs(o[(o[:, 1] > x - 40) & (o[:, 1] < y), 4])), full=float(np.minimum(both, 1).mean()), held=float(held.mean()), rear=float(o[bend, 9].mean()) if bend.any() else 0., rear_top=top(o[bend, 9]),
        weight=float(o[started[0], 6] < .1) if len(started) else 0., rear_by_weight=top(o[before, 9]), stays=np.degrees(float(o[stays, 3].min())) if stays.sum() > 5 else -5., tail=np.degrees(top(o[q, 3])), by_weight=np.degrees(top(o[before, 3])), kmh=float(np.interp(x, o[:, 1], o[:, 2]) * 3.6), sideways=float(slides.sum() / max((q & (o[:, 1] > x) & (o[:, 1] < y)).sum(), 1)), front=float(o[entry, 8].mean()) if entry.any() else 0., front_top=top(o[q, 8]),
        foot=float(foot.sum() / 120), scrubs=float(-o[free, 11].sum() * G / 120 * 3.6), both=float((slides & (o[:, 8] > .95)).sum() / 120),
        water=top(high), over=float(top(high) - top(calm)), begun_gas=float(o[e[0], 6]) if len(e) else 1., wag=float(np.abs(np.diff(o[q, 3])).sum() - 2 * top(o[q, 3])) if q.sum() > 2 else 9.)


def right(j, o, length):
    """is it one? -> what is missing"""
    no = []
    if not j['weight']: no.append('not begun by weight')
    if j['front'] < .7: no.append('front not used up')
    if j['rear'] < .95: no.append('rear not used up')
    if j['short'] > .1: no.append('tail comes back on the way')
    if j['rear'] > 1.8: no.append('rear only spins')
    if j['line'] > 1. or j['into'] > 2.: no.append('off the line')
    if j['water'] > 1.2: no.append('water spilled')
    if o[:, 10].max() > 0: no.append('barrier')
    if o[-1, 3] > .1 or abs(o[-1, 4]) > 1.: no.append('not clean')
    return no


def set_bend(E, b, h):
    """how fast they go there; and on the straight before it they brake as hard as somebody does who means it"""
    E.grip[max(b['a'] - 2, 0):b['b'] + 2] = h[0] * ROAD_GRIP
    for i in range(max(b['a'] - 3, 0), max(b['a'] - 40, 0), -1):
        if abs(E.k[i]) > .008:
            break
        E.grip[i] = 1. * ROAD_GRIP


# what the first bends that came out right taught (710 m, 1760 m and 448 m of Irohazaka): with this the others begin
HAIRPIN = np.array([.65, 21.8, .86, 35., .76, 7.8, .15, .42, 4.7, 3., .9, 1.14, 4., 1.23, 0.])
FAST = np.array([.88, 3.5, 1., 20., .03, 10., .15, .5, 3., -5., 1.4, 1.1, 11., 1.1, 2.])


class Four:
    def __init__(self, name, car):
        self.K = K = skill.Skill(name, car, 1.)
        self.E = K.E
        self.name, self.car = name, car

    def arrive(self, b, back=110.):
        E = self.E
        o, state = self.K.drive(self.K.start(), max(b['x'] - back, 30.))
        return state

    def learn(self, b, tries, seed=1, tail=12., state=None, known=None, end=None, hurry=10., before=()):
        """hurry: what a second counts against the owner's conditions. Those come first: whatever breaks one costs more than any time it saves"""
        E, rng = self.E, np.random.default_rng(seed)
        state = state or self.arrive(b)
        end = end or min(b['b'] * 2 + 45., E.r.length - 40)
        grip = E.grip.copy()
        # metres late, speed, metres beside the line: a real car never arrives twice the same
        rob, kept = ((0., 1., 0.), (1., 1., 0.), (-1., 1., 0.), (0., 1.015, 0.), (0., .99, .25), (0., 1., -.25)), {}

        def attempt(h, late=0., quick=1., beside=0.):
            if h[0] not in kept:
                kept.clear(); set_bend(E, b, h); kept[h[0]] = self.K.rows()
            B = np.r_[b['x'], b['y'], b['side'], h]
            z = state[0].copy(); z[3] *= quick; z[6:10] *= quick
            z[0] -= np.sin(z[2]) * beside; z[1] += np.cos(z[2]) * beside
            o = go(z, state[1], state[2], True, end, E.car, E.road, E.r.slope, self.K.width, kept[h[0]], np.array([*before, B]), late, self.K.box)[0]
            o = o[o[:, 1] > b['x'] - 110]
            j = judge(o, B, tail)
            J = hurry * (o[-1, 0] - o[0, 0] - o[-1, 2] * .08)
            if o[-1, 1] < end - 1:
                J += 200 + (end - o[-1, 1]) * .5
            settled = o[o[:, 1] > min(b['y'] + 28, end - 12)]
            J += 40 * max(o[:, 10].max() + .15, 0.)
            if len(settled):
                J += 5 * max(abs(settled[:, 4]).max() - .7, 0.) + 20 * max(abs(settled[:, 3]).max() - .08, 0.)
            J += 15 * max(j['line'] - .6, 0) + 10 * max(j['into'] - (1.2 if b['hair'] else .7), 0) + 12 * max(.85 - j['front'], 0) + 12 * max(1. - j['rear'], 0) + 8 * max(j['rear'] - 1.3, 0) + 1. * max(j['front_top'] - 1.5, 0)
            J += 3 * (1 - j['weight']) + 100 * max((1.3 if b['hair'] else 1.12) - j['rear_by_weight'], 0) + 60 * max(j['short'] - .02, 0) + 20 * max(j['water'] - 1.12, 0) + 5 * max(j['wag'] - .06, 0)
            return J, o, j

        def sure(h):
            Js = [attempt(h, *r)[0] for r in rob]
            return .6 * np.mean(Js) + .4 * max(Js)
        n, lam, best = len(MEAN), 24, (1e9, MEAN)
        begin_with = HAIRPIN if b['hair'] else FAST
        starts = np.array([known]) if known is not None else np.clip(begin_with + rng.normal(size=(tries // 6, n)) * WIDE * (1. if seed % 2 else 1.8), LEAST, MOST)
        F = np.array([attempt(h)[0] for h in starts])
        for m in starts[F.argsort()[:2]]:                    # CMA-ES from the two best of many
            mean, C, sg, pc, ps, k = m / WIDE, np.eye(n), .4 if known is None else .15, np.zeros(n), np.zeros(n), n
            mu = lam // 2; w = np.log(mu + .5) - np.log(np.arange(1, mu + 1)); w /= w.sum(); me = 1 / (w ** 2).sum()
            cc, cs, c1 = 4 / (k + 4), (me + 2) / (k + me + 5), 2 / ((k + 1.3) ** 2 + me)
            cm, chi = min(1 - c1, 2 * (me - 2 + 1 / me) / ((k + 2) ** 2 + me)), np.sqrt(k)
            for _ in range(tries // lam // 2):
                e, B = np.linalg.eigh((C + C.T) / 2); e = np.sqrt(np.maximum(e, 1e-12))
                Y = (rng.normal(size=(lam, k)) * e) @ B.T
                X = [np.clip((mean + sg * a) * WIDE, LEAST, MOST) for a in Y]
                Js = np.array([sure(h) for h in X]) + [.05 * (((mean + sg * a) * WIDE - h) ** 2 / WIDE ** 2).sum() for a, h in zip(Y, X)]
                o = Js.argsort()
                if Js[o[0]] < best[0]:
                    best = Js[o[0]], X[o[0]]
                y = w @ Y[o[:mu]]; mean = mean + sg * y
                ps = (1 - cs) * ps + np.sqrt(cs * (2 - cs) * me) * (B @ ((B.T @ y) / e))
                pc = (1 - cc) * pc + np.sqrt(cc * (2 - cc) * me) * y
                C = (1 - c1 - cm) * C + c1 * np.outer(pc, pc) + cm * (Y[o[:mu]].T * w) @ Y[o[:mu]]
                sg = min(sg * np.exp(cs / (1 + cs) * (np.linalg.norm(ps) / chi - 1)), 1.)
        J, o, j = attempt(best[1])
        E.grip[:] = grip
        # the same stretch by grip, from the same moment
        plain, _ = self.K.drive((*state[:3], True), end)
        return best, o, j, plain


def tell(b, best, o, j, plain):
    g = lambda c, k=1.: (np.interp(np.arange(b['x'] - 30, b['y'] + 25, 6.), o[:, 1], o[:, c]) * k)
    side = b['side']
    print('%4.0f m %s, %.0f m long | J %.2f | %.2f s, by grip %.2f s | %s' % (b['x'], 'right' if side > 0 else 'left', b['y'] - b['x'], best[0], o[-1, 0] - o[0, 0], plain[-1, 0] - plain[0, 0], ' '.join('%s %.2f' % (k, j[k]) for k in 'tail line into rear_by_weight short full held front rear rear_top weight foot water kmh'.split())))
    print('  tail %s\n  km/h %s\n  hand %s\n  gas  %s\n  brk  %s\n  frnt %s\n  rear %s\n  foot %s\n  gx   %s\n  gy   %s\n  off  %s' % tuple(np.round(a, d) for a, d in ((g(3, 57.3), 0), (g(2, 3.6), 0), (g(5, 57.3 * side), 0), (g(6), 1), (g(7), 1), (g(8), 1), (g(9), 1), (g(13), 1), (g(11), 1), (g(12, side), 1), (g(4, side), 1))))
    print('  ' + ' '.join('%s %.2f' % a for a in zip(NAMES, best[1])), 'barrier %.2f' % o[:, 10].max(), flush=True)


if __name__ == '__main__':
    # ... FROM TO TRIES PART PARTS: only every so many bends, for several computers at once
    name, car, lo, hi = *sys.argv[1:3], float(sys.argv[3]), float(sys.argv[4])
    tries, part, parts = [int(sys.argv[i]) if len(sys.argv) > i else d for i, d in ((5, 600), (6, 0), (7, 1))]
    t0 = time.time(); F = Four(name, car)
    grips = HERE + '%s_%s_grip.pkl' % (name, car)
    if os.path.exists(grips):
        F.E.grip[:] = pickle.load(open(grips, 'rb'))['grip']
    for b in [b for b in F.K.bends if lo <= b['x'] < hi and (b['hair'] or b['y'] - b['x'] > 24)][part::parts]:
        best = None
        for seed in (1, 2, 3):
            r = F.learn(b, tries, seed); no = right(r[2], r[1], b['y'] - b['x'])
            if best is None or (len(no), r[0][0]) < (len(best[1]), best[0][0][0]):
                best = r, no
            if not no:
                break
        r, no = best
        tell(b, *r); print('  %s | %.0f s' % ('RIGHT' if not no else 'MISSING: ' + ', '.join(no), time.time() - t0), flush=True)
        pickle.dump(dict(bend=b, habits=r[0][1], J=r[0][0], o=r[1], says=r[2], plain=r[3], missing=no), open(HERE + 'four_%s_%s_%.0f.pkl' % (name, car, b['x']), 'wb'))
