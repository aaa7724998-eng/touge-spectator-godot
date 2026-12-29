"""Driving by eye, with slides (by_eye.py found the line; here are hands and feet). One skill for every bend: brake, a pull at the hand brake, then the hands hold the nose
on the line and the foot holds the tail as far out as wanted. Each bend is practised by itself, from how the car really arrives, some dozen times, and a try only
counts when it also goes well with small mistakes.
skill.py ROAD CAR WAY TAIL [FROM TO]     WAY: grip, slide (hairpins sideways, TAIL degrees)   -> data/skill/ROAD_CAR_WAY.pkl"""
import os, pickle, sys, time
import numba as nb, numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import by_eye as eye, body, follow as fo, notes, test_car as tc
from by_eye import G, ROAD_GRIP, STEP

HERE = os.path.dirname(os.path.abspath(__file__)) + '/data/skill/'
HAIRPIN = .045                      # 1/m: bends as tight as that are driven sideways
# a slide: grip share of the line's speed; hand brake begins so many m before the bend, for so many m, so hard; tail (rad); gas it is held with; m before the end of the bend from where the tail comes back;
#          how firmly the hands turn the nose for the tail; how much the foot does for it; place on the line so many m further in
NAMES = 'grip from m hard tail gas back nose foot place'.split()
MEAN = np.array([.80, 12., 9., .5, .28, .45, 4., 3., 2.5, 0.])
WIDE = np.array([.06, 5., 3., .15, .04, .15, 5., .8, 1., .25])
LEAST = np.array([.55, 0., 3., .2, .1, .0, -12., .5, .3, -1.])
MOST = np.array([1.1, 30., 20., 1., .7, 1., 20., 7., 8., 1.])


@nb.njit(cache=True)
def at(L, m, q):
    f = min(max(m / 2, 0.), len(L) - 1.001); j = int(f)
    return L[j, q] + (f - j) * (L[j + 1, q] - L[j, q])


@nb.njit(cache=True)
def tick(z, car, road, slope, width, L, B, s, row, ones, launched, was, late, box):
    """one tick. L: rows of place, direction, bend, speed, gear; B: the slides, a row each: from, to, side, habits; late: m the feet are late.
    -> metre, place, direction, tail, off the line, hands and feet, how deep a corner is in the barrier"""
    p, g, c = car
    s, lat, xi, a, i, t = fo.place(z, road[0], road[1], road[2], s)
    v = max(np.sqrt(z[3] ** 2 + z[4] ** 2), 1.)
    beta = np.arctan2(z[4], z[3])
    far = max(eye.CALM_S * v, 5.)
    lever, tail, sliding, gas0, nose_k, foot_k, away = 0., 0., False, 0., 0., 0., 0.
    for b in B:
        if b[0] - b[4] - 1 < s < b[1] + 25:
            f = s - late
            sliding = True
            gas0, nose_k, foot_k = b[8], b[10], b[11]
            if b[0] - b[4] <= f < b[0] - b[4] + b[5]:
                lever = b[6]
            back = b[1] - b[9]
            tail = -b[2] * b[7] * (1. if s < back else max(1 - (s - back) / 18., 0.))
            away = b[2] * b[12] * min(max((s - b[0] + 15) / 15, 0.), 1.) * min(max((b[1] + 10 - s) / 15, 0.), 1.)
            if tail == 0. and abs(beta) < .06:
                sliding = False
    off, way = lat - at(L, s, 0) - away, xi + beta - at(L, s, 1)
    bend = at(L, s + eye.SEES_S * v, 2) - off / far ** 2 - way / far * 1.6
    asks = bend * v * v / (G * .95 * ROAD_GRIP)
    nose = np.arctan2(z[4] + p[41] * z[5], max(z[3], 1.))
    turn = bend * v + (nose_k * (beta - tail) if sliding else 0.)
    steer = nose + min(max(.62 * asks * p[45] + .22 * (turn - z[5]), -p[45]), p[45])
    steer = min(max(steer, was - body.WHEEL_RATE / 120, -body.FULL_LOCK), was + body.WHEEL_RATE / 120, body.FULL_LOCK)
    m = s - late
    want, soon = at(L, m, 3), at(L, m + max(.10 * v, 2.), 3)
    press = 9.5 * ROAD_GRIP
    acc = (soon ** 2 - want ** 2) / 2 / max(.10 * v, 2.) + 2.5 * (want - v)
    left = np.sqrt(max(1 - min(abs(asks), 1.) ** 2, .06))
    gas = brake = 0.
    w = z[6:10] / v - 1
    out = abs(beta) > .05 and lever == 0.
    if sliding and out and tail != 0.:
        more = (abs(tail) - abs(beta)) * foot_k                    # the foot holds the tail, and a little the speed
        gas = min(max(gas0 + more + .12 * (want - v), 0.), 1.)
        if v > want + 2.:
            brake = min((v - want - 2.) * .08, .35); gas = 0.
    elif acc > -.4:
        gas = min(max(.25 + acc / 4., 0.), 1.) * (1 - .8 * min(max((abs(beta) - .10) / .12, 0.), 1.) * (0. if sliding else 1.))
        if p[36] == 0:
            gas = min(gas, max(1.15 * left, .15))
        gas *= 1 - min(max((w.max() - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
    else:
        brake = min(-acc / press, 1.) * (1 - .7 * min(max((abs(beta) - .10) / .12, 0.), 1.))
    if lever > 0:
        gas = 0.
    slow = w[:2].min() if lever > 0 else w.min()
    brake *= 1 - min(max((-slow - fo.HOLDS) / fo.LETS_GO, 0.), 1.)
    if not launched:
        steer, gas, brake = min(max((at(L, s, 0) - lat) * .1 - xi, -.2), .2), min(max(1 - (max(z[8], z[9]) - v - fo.LAUNCH_SLIP) * .4, .25), 1.), 0.
    do = np.array([steer, gas, brake, lever, 0., 2.])
    if z[33] == 0 and z[29] <= 0:
        rpm, now = (z[8] + z[9]) / 2 * 60 / (2 * np.pi * p[29]) * p[26], int(z[28])
        gear = int(L[min(int(s / 2) + 1, len(L) - 1), 4])
        if now < len(g) - 1 and gas > .3 and (gear > now and rpm * g[now] > p[42] or rpm * g[now] > p[43]):
            z[28], z[29] = now + 1, fo.SHIFT_S
        elif gear < now and rpm * g[gear] < p[44] and launched:
            z[28] = gear
    up = slope[i] + t * (slope[i + 1] - slope[i])
    for _ in range(fo.SUBSTEPS):
        tc.step(z, do, p, g, c, ones, up, row, a, fo.DT)
    f, r, side = lat + box[0] * np.sin(xi), lat - box[1] * np.sin(xi), box[2] * abs(np.cos(xi))
    deep = max(abs(f), abs(r)) + side - (width[i] + t * (width[i + 1] - width[i])) / 2
    return s, lat, xi, beta, off, do, deep


@nb.njit(cache=True)
def go(z, s, was, launched, end, car, road, slope, width, L, B, late, box):
    """until END metres. -> rows of time, metre, speed, tail, place, off, steer, gas, brake, lever, front, rear, barrier, gear"""
    out, n, row, ones = np.zeros((90000, 14)), 0, np.zeros(31), np.ones(4)
    while s < end and n < len(out):
        s, lat, xi, beta, off, do, deep = tick(z, car, road, slope, width, L, B, s, row, ones, launched, was, late, box)
        was, v = do[0], np.sqrt(z[3] ** 2 + z[4] ** 2)
        o = out[n]; n += 1
        o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9] = z[30], s, v, beta, lat, off, do[0], do[1], do[2], do[3]
        o[10], o[11], o[12], o[13] = max(row[16], row[17]), max(row[18], row[19]), deep, z[28]
        launched = launched or v > 6
        if launched and v < 2.5 or abs(beta) > 1.3 or deep > .6 or not v < 200:
            break
    return out[:n], s, was, launched


class Skill:
    def __init__(self, name, car, tail=0.):
        self.E = E = eye.Eye(name, car, 1.15 if not tail else 1.2)
        self.box, self.tail = np.array(E.m.get('box', (2., 2.1, .8))), np.radians(tail)
        self.width, k = np.array(E.r.width, float), E.k
        turning = abs(k) > .008
        edges = np.flatnonzero(np.diff(np.r_[0, turning.astype(int), 0]))
        self.bends = []
        for a, b in zip(edges[::2], edges[1::2]):
            tight = abs(k[a:b]).max()
            # the hairpin itself: where the ROAD bends hard
            q = np.flatnonzero(abs(E.r.curv[max(a - 4, 0):b + 4]) > .035) + max(a - 4, 0)
            self.bends.append(dict(a=a, b=b, hair=len(q) > 6, x=q[0] * 2. if len(q) else a * 2., y=q[-1] * 2. if len(q) else b * 2., side=np.sign(k[a:b][np.argmax(abs(k[a:b]))]), tight=tight))
        E.grip[:] = .78 * ROAD_GRIP
        hairs = [b for b in self.bends if b['hair']]
        self.B = np.zeros((len(hairs) + 2, 13)); self.B[:, :2] = 1e9         # nothing known yet: a slide that never comes
        for i, b in enumerate(hairs):
            b['i'] = i + 1

    laps = 0

    def rows(self):
        return self.E.rows()[:, :5]

    def start(self):
        E = self.E
        d = fo.Drive.__new__(fo.Drive); d.r, d.first, d.N = E.r, 28., np.array([[0, 0, 0, E.y[14], E.xi[14]]])
        return d.grid(), 28., 0., False

    def drive(self, state, end, L=None, B=None, late=0.):
        E = self.E
        z = state[0].copy()
        o, s, was, on = go(z, *state[1:], end, E.car, E.road, E.r.slope, self.width, self.rows() if L is None else L, self.B if B is None else B, late, self.box)
        return o, (z, s, was, on)

    def practise(self, tries=40, robust=((0., 1.), (1.5, 1.), (-1.5, 1.), (0., 1.012)), show=False):
        """down the road once, bend after bend"""
        E, state, rng = self.E, self.start(), np.random.default_rng(3 + self.laps)
        self.laps += 1
        n = len(self.bends)
        for j, b in enumerate(self.bends):
            begin = max(b['a'] * 2 - 75., self.bends[j - 1]['b'] * 2 - 6. if j else 28.)
            if begin > state[1]:
                o, state = self.drive(state, begin)
                if o[-1, 1] < begin - 1:
                    print('%4.0f m: lost before it' % b['x'], flush=True); return o
            end = min(b['b'] * 2 + 45., E.r.length - 40)
            slide = self.tail > 0 and b['hair']
            row = slice(max(b['a'] - 2, 0), b['b'] + 2)
            v0 = np.hypot(state[0][3], state[0][4])

            def attempt(x, late=0., quick=1.):
                E.grip[row] = x[0] * ROAD_GRIP
                near = B = self.B[self.B[:, 0] < end + 60]
                if slide:
                    self.B[b['i']] = np.r_[b['x'], b['y'], b['side'], x]
                    B = self.B
                near = B[abs(B[:, 0] - b['x']) < 400]; B = near if len(near) else self.B[-1:]
                z = state[0].copy(); z[3] *= quick; z[6:10] *= quick
                o, left = self.drive((z, *state[1:]), end, None, B, late)
                J = (o[-1, 0] - o[0, 0]) - o[-1, 2] * .06
                if o[-1, 1] < end - 1:
                    J += 20 + (end - o[-1, 1]) * .1
                J += 12 * max(o[:, 12].max() + .12, 0.) + 1.5 * max(abs(o[-60:, 5]).max() - .6, 0.) + 6 * max(abs(o[-1, 3]) - .08, 0.)
                if slide:
                    q = (o[:, 1] > b['x'] - 4) & (o[:, 1] < b['y'] - 4)
                    out = -b['side'] * o[q, 3] if q.any() else np.zeros(1)
                    J += 12 * np.maximum(self.tail - out, 0).mean() + 4 * np.maximum(out - self.tail * 1.6, 0).mean() + 2 * np.abs(np.diff(out[::12])).sum()
                return J, o, left
            sure = lambda x: np.mean([attempt(x, *r)[0] for r in robust])
            if slide:
                lo, hi = LEAST, MOST
                mean, wide = MEAN.copy(), WIDE.copy(); mean[4] = self.tail * 1.1
                if 'habits' in b:
                    mean, wide = b['habits'].copy(), WIDE * .3
                best = 1e9, mean
                for _ in range(max(tries // 16, 1)):
                    X = np.clip(mean + rng.normal(size=(16, len(mean))) * wide, lo, hi); X[0] = np.clip(best[1], lo, hi)
                    Js = np.array([sure(x) for x in X]); o_ = Js.argsort()[:5]
                    if Js[o_[0]] < best[0]:
                        best = Js[o_[0]], X[o_[0]]
                    mean, wide = .3 * mean + .7 * X[o_].mean(0), np.maximum(.35 * wide + .65 * X[o_].std(0) * 1.2, WIDE * .06)
            else:
                x = b['habits'].copy() if 'habits' in b else np.array([.80]); best, step = (sure(x), x), .02 if 'habits' in b else .08
                for _ in range(tries // 5):
                    for new in (best[1][0] + step, best[1][0] - step):
                        J = sure(np.array([new]))
                        if J < best[0]:
                            best = J, np.array([new]); break
                    else:
                        step /= 2
                    if step < .008:
                        break
            J, o, left = attempt(best[1])
            b['habits'], b['J'], b['sure'] = best[1], J, best[0]
            if show and slide:
                q = (o[:, 1] > b['x'] - 6) & (o[:, 1] < b['y'] + 6)
                g = lambda c: np.interp(np.linspace(b['x'] - 10, b['y'] + 14, 9), o[:, 1], o[:, c])
                print('%4.0f m: J %.2f sure %.2f | tail %s | km/h %s | gas %s | off %.1f barrier %.2f | %s' % (b['x'], J, best[0], (np.degrees(-b['side'] * g(3))).round().astype(int), (g(2) * 3.6).astype(int), g(7).round(1), abs(o[:, 5]).max(), o[:, 12].max(), ' '.join('%s %.2f' % a for a in zip(NAMES, best[1]))), flush=True)
            if o[-1, 1] < end - 1:
                print('%4.0f m: cannot be done' % b['x'], flush=True)
        o, _ = self.drive(self.start(), E.r.length - 45)
        return o


if __name__ == '__main__':
    name, car, way, tail = *sys.argv[1:4], float(sys.argv[4])
    t0 = time.time(); K = Skill(name, car, tail if way == 'slide' else 0.)
    if len(sys.argv) > 5:
        K.bends = [b for b in K.bends if float(sys.argv[5]) < b['x'] < float(sys.argv[6])]
    print('line %.0f s, %d bends, %d hairpins' % (time.time() - t0, len(K.bends), sum(b['hair'] for b in K.bends)), flush=True)
    tries, laps = int(os.environ.get('TRIES', 40)), int(os.environ.get('LAPS', 3))
    for lap in range(laps):
        o = K.practise(tries if lap == 0 else max(tries // 3, 16), show=lap == laps - 1)
        print('practised %d: to %.0f m, %.2f s, deepest %.2f, %.0f s' % (lap + 1, o[-1, 1], o[-1, 0], o[:, 12].max(), time.time() - t0), flush=True)
    T = np.interp(K.E.r.length - 50, o[:, 1], o[:, 0]) if o[-1, 1] > K.E.r.length - 50 else 999
    print('%s %s %s: %.2f s, to %.0f m, deepest in the barrier %.2f, tail at most %.0f, off the line %.2f | %.0f s in all' % (name, car, way, T, o[-1, 1], o[:, 12].max(), np.degrees(abs(o[:, 3])).max(), abs(o[:, 5]).max(), time.time() - t0))
    os.makedirs(HERE, exist_ok=True)
    pickle.dump(dict(o=o, L=K.rows(), B=K.B, grip=K.E.grip, y=K.E.y), open(HERE + '%s_%s_%s.pkl' % (name, car, way), 'wb'))
