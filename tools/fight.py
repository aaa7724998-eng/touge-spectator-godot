"""Two of them on one road who fight: link 5. They touch (knocks.bump), and there is room for both only when each keeps to a half of the road.

What they can drive: the notes of the road for themselves, and the same road practised on the right half and on the left one (fight_school/lanes.py). `weave`
goes over from one to the other; the speed comes from the line that is really driven, so a change of sides costs what it costs. Nobody gets faster by a fight.
What they decide (Fighter.look):
- behind: stay a car length and a little behind; when they could go faster here than the one in front, take the half he leaves free, the inside if both are free;
  once beside him, stay beside him. Outside of this bend is the inside of the next. Out of touch again: back in line
- in front: one block per bend, over once the other one's nose is at the rear wheel. From then on they leave him his half
Everybody sees with a delay (SEES_S): a door can be shut too late, and what a knock does then is up to the two cars.
python3 tools/fight.py fujiwara nakazato 5 [SEED]     who is in front, who behind, how many"""
import sys
import numba as nb
import numpy as np
import follow as fo, knocks, person, pressure
from pressure import Racer, HOLDS_BACK, SAVED, DECIDES_M, AHEAD_M

SEES_S = .25            # until they notice what the other one does
CROSS_S, CROSS_M = 1.8, 25.      # going over to another line takes so long, at least so many metres
EASY = 7.               # m/s2 sideways they allow themselves on the way over, or what the lines themselves ask
STOPS = 6.              # m/s2 to slow down for it
ROWS = 170              # of 2 m, woven ahead
NOSE_M, NOSE_S = 1.2, .10       # behind somebody on the same line: metres between nose and tail, and so many seconds more
LIFTS, MOST_HOLD = 8., 6.        # as in pressure.py
HARD = 5.               # m/s2: when it takes more than that not to run into him, everything else is forgotten
TRIES_S = .9            # closer than this to the car in front they think of passing
GONE_S = 1.3            # further behind again: it was nothing
FASTER = .6             # m/s they could be faster here than he was: worth a try
FORGETS_S = 1.5         # how long they look at that
REAR_WHEEL_M = .8       # his nose this far past the tail: at the rear wheel, the door stays open
CLEAR_M = 1.5           # in front by so much more than a car: back to the own line
BEND = 1 / 60.          # curvature from where on it is a bend with an inside
SEES_BEND_M = 110.
LEAVES_M = 1.85         # sideways between the middles of two cars that pass each other


@nb.njit(cache=True)
def weave(F, R, L, KF, KR, KL, W, i0, wheelbase, N, K):
    """Rows i0.. of the notes for a line between three: F free, R and L on the right and the left half. W: how much of R and L, row by row (written: N, K)"""
    n = min(ROWS, len(F) - i0)
    if n < 4:
        return
    y, bent = np.zeros(n), np.zeros(n)
    for k in range(n):
        i = i0 + k
        r, l = W[i, 0], W[i, 1]
        f = 1 - r - l
        N[i] = f * F[i] + r * R[i] + l * L[i]
        K[i] = f * KF[i] + r * KR[i] + l * KL[i]
        N[i, 9] = R[i, 9] if r > .5 else L[i, 9] if l > .5 else F[i, 9]
        y[k] = N[i, 3]
    v2, less = np.zeros(n), np.zeros(n)
    for k in range(n):
        i = i0 + k
        r, l, f = W[i, 0], W[i, 1], 1 - W[i, 0] - W[i, 1]
        a, b = max(k - 1, 0), min(k + 1, n - 1)
        lean = (y[b] - y[a]) / (2 * (b - a)) - (f * _to(F, i) + r * _to(R, i) + l * _to(L, i))       # how much further it points than the three lines do
        N[i, 4] += lean
        if 0 < k < n - 1:
            bent[k] = (y[k + 1] - 2 * y[k] + y[k - 1]) / 4 - (f * _bow(F, i) + r * _bow(R, i) + l * _bow(L, i))
        way = N[i, 2] / N[i, 0] + bent[k]
        asks = max(f * abs(F[i, 0] * F[i, 2]) + r * abs(R[i, 0] * R[i, 2]) + l * abs(L[i, 0] * L[i, 2]), EASY)
        less[k] = N[i, 0] ** 2
        v2[k] = min(less[k], asks / max(abs(way), 1e-4)) if r + l > 0 and abs(bent[k]) > 1e-5 else less[k]
        N[i, 5] += wheelbase * bent[k]
        N[i, 2] = way                                                       # for now: per metre
    for k in range(1, n):
        v2[k] = min(v2[k], v2[k - 1] + max(less[k] - less[k - 1], 0.) + (.0 if less[k] <= less[k - 1] else 1.)) if v2[k - 1] < less[k - 1] - .5 else v2[k]
        if v2[k - 1] < less[k - 1] - .5 and less[k] <= less[k - 1]:
            v2[k] = min(less[k], v2[k], v2[k - 1] + 4 * 1.5)
    for k in range(n - 2, -1, -1):
        v2[k] = min(v2[k], v2[k + 1] + max(4 * STOPS, less[k] - less[k + 1]))
    for k in range(n):
        i = i0 + k
        v = np.sqrt(v2[k])
        N[i, 2] *= v
        if k < n - 1:                                                       # the feet for what is different
            d = ((v2[k + 1] - v2[k]) - (less[k + 1] - less[k])) / 4 / 8.
            if d < 0:
                N[i, 7] = min(N[i, 7] + max(-d - N[i, 6], 0.), 1.)
                N[i, 6] = max(N[i, 6] + d, 0.)
            elif d > 0:
                N[i, 6] = min(N[i, 6] + max(d - N[i, 7], 0.), 1.)
                N[i, 7] = max(N[i, 7] - d, 0.)
        N[i, 0] = v


@nb.njit(cache=True)
def _to(A, i):
    a, b = max(i - 1, 0), min(i + 1, len(A) - 1)
    return (A[b, 3] - A[a, 3]) / (2 * (b - a))


@nb.njit(cache=True)
def _bow(A, i):
    a, b = max(i - 1, 0), min(i + 1, len(A) - 1)
    return (A[b, 3] - 2 * A[i, 3] + A[a, 3]) / 4


def over(W, i, n, to):
    """from what W is at row i to `to` in n rows, without a kink"""
    n = min(n, len(W) - i - 1)
    t = np.arange(n + 1) / max(n, 1)
    for c in (0, 1):
        p, v = W[i, c], (W[i, c] - W[i - 1, c]) * n if i else 0.
        a = (W[i, c] - 2 * W[i - 1, c] + W[i - 2, c]) * n * n if i > 1 else 0.
        W[i:i + n + 1, c] = _five(p, v, a, to[c], t)
        W[i + n + 1:, c] = to[c]
    s = W[i:].sum(1)
    W[i:][s > 1] /= s[s > 1][:, None]


def _five(p, v, a, q, t):
    """the smoothest way from place p, speed v, acceleration a to rest at q, t from 0 to 1"""
    d = q - p
    return np.clip(p + v * t + a / 2 * t ** 2 + (10 * d - 6 * v - 1.5 * a) * t ** 3 + (-15 * d + 8 * v + 1.5 * a) * t ** 4 + (6 * d - 3 * v - .5 * a) * t ** 5, 0, 1)


SIDE = {0: (0., 0.), 1: (1., 0.), -1: (0., 1.)}
GUARDS = dict(fujiwara=.55, nakazato=.85)       # how often they shut the door before a bend, when somebody is close
NOSE = lambda D: D.m.get('box', knocks.SIZE)


class Fighter(Racer):
    def __init__(self, name, P, facts, rng, ahead=0.):
        super().__init__(name, P, facts, rng, ahead)
        D = self.D
        self.free = D.N.copy(), D.K.copy(), D.used.copy()
        self.W, self.side, self.why = np.zeros((len(D.N), 2)), 0, ''
        self.blocked, self.faster, self.near, self.saw = -1, 0., False, []
        self.took, self.knocked = [], []                  # sides they took: s, metre, side, why; knocks they got: s, metre, m/s
        k, w = self.P.road.get('curv', D.first + 2 * np.arange(len(D.N))), D.m['wheelbase']
        self.first_bend = facts['bends'][0]               # the one in front goes first into the first bend: that is how a chase begins
        self.wheelbase, self.bend = w, np.where(abs(k) > BEND, np.sign(k), 0).astype(int)

    # what they want to drive
    def decide(self):
        D, F, k = self.D, self.F, self.k
        before = D.N, D.K, D.used
        D.N, D.K, D.used = self.free                      # a new bend goes into the free line
        super().decide()
        D.N, D.K, D.used = before
        if self.side or self.near and self.todo[-1][0] not in ('grip',):
            self.grip_from(F['cuts'][k])
        self.woven = -1e9

    def grip_from(self, cut):
        """No slide with somebody beside: there is room for one car only"""
        k = self.F['cuts'].index(cut)
        way, *wrong = self.todo[k]
        if way == 'grip':
            return
        self.todo[k] = ('grip', *wrong)
        if k == len(self.todo) - 1:
            self.last = 'grip'
        i, j = self.P.row(cut), self.P.row(self.F['cuts'][k + 1]) if k + 1 < len(self.F['cuts']) else len(self.D.N)
        g = self.P.drives['grip']
        for a, b in zip(self.free, (g.N, g.K, g.used)):
            a[i:j] = b[i:j]
        now = max(int((self.D.s - self.D.first) / 2), 0)
        self.D.J[now:j] = person.lay_out(self.D, self.F, self.todo)[now:j]
        self.woven = -1e9

    def here(self):
        return min(max(int((self.D.s - self.D.first) / 2), 0), len(self.W) - 5)

    def go(self, side, why, t):
        if side == self.side:
            return
        D, now = self.D, self.here()
        i = now + 1
        for k, (way, *_) in enumerate(self.todo):          # a slide that has begun is finished first, one that has not is left out
            a, z = self.F['cuts'][k], self.F['cuts'][k + 1] if k + 1 < len(self.F['cuts']) else 1e9
            if way != 'grip' and D.s < z:
                if D.s < a - 10:
                    self.grip_from(a)
                else:
                    i = max(i, min(self.P.row(min(z, self.F['bends'][k] + 60)), len(self.W) - 5))
        v = max(np.hypot(*D.z[3:5]), 5.)
        far = np.abs(np.array(SIDE[side]) - self.W[i]).max()
        over(self.W, i, int(max(CROSS_S * v, CROSS_M) / 2 * max(far, .5)), SIDE[side])
        self.side, self.woven = side, -1e9
        self.took.append((t, D.s, side, why))

    def next_bend(self):
        """metres to the next bend, which side its inside is, its row"""
        i = self.here()
        q = np.flatnonzero(self.bend[i:i + int(SEES_BEND_M / 2)])
        return (2. * q[0], self.bend[i + q[0]], i + q[0]) if len(q) else (np.inf, 0, -1)

    def look(self, you, t):
        """What to do about the other one. -> m/s to hold back"""
        D, O = self.D, you.D
        self.saw.append((O.s, O.lat, you.side))
        if len(self.saw) > SEES_S * fo.TICK_HZ:
            self.saw.pop(0)
        if t < 3 or O.z[30] > t:
            return 0.
        his_side = self.saw[0][2] if abs(self.saw[0][1]) > .3 else 0       # which half the other one goes to
        v, u = np.hypot(*D.z[3:5]), np.hypot(*O.z[3:5])
        ds, right = O.s - D.s, O.lat - D.lat
        me, him = NOSE(D), NOSE(O)
        self.near = abs(ds) < TRIES_S * max(v, 8.) + 4
        if ds > 0:
            gap = ds - me[0] - him[1]                    # between my nose and his tail
            apart = abs(right) > LEAVES_M
            could = D.M[self.here(), 0] - you.fast[int(D.s)]
            self.faster += (could - self.faster) / FORGETS_S / fo.TICK_HZ
            m, inside, _ = self.next_bend()
            lost = you.D.mind[1] > 0
            if gap < 0:                                    # beside him: my half is the one he is not on
                if self.side == 0 or not apart and self.side * right > 0:
                    self.go(int(-np.sign(right)) or 1, 'beside', t)
            elif self.side:
                if gap > GONE_S * v:
                    self.go(0, 'out of touch', t)
                elif his_side == self.side and gap > .5:       # he has shut it: the other side
                    self.go(-self.side, 'shut', t)
            elif gap < TRIES_S * v and D.s > self.first_bend and (self.faster > FASTER or lost):
                self.go(-his_side or (inside if m < SEES_BEND_M else int(-np.sign(right)) or 1), 'lost' if lost else 'faster', t)
            if apart and (self.side or his_side):
                return 0.
            keep = NOSE_M + NOSE_S * v
            back = max((keep - gap) / max(v, 5.) * LIFTS + v - you.fast[int(D.s)], 0.) if gap < 2.5 * keep else 0.
            if v > u and (v - u) ** 2 / 2 / max(gap - .3, .1) > HARD:
                back = max(back, MOST_HOLD)
            return min(back, MOST_HOLD)
        gap = -ds - me[1] - him[0]                       # between his nose and my tail
        self.faster = 0.
        if gap < -REAR_WHEEL_M:                             # he is there: he gets his half
            if self.side == 0 or self.side * right > 0:
                self.go(int(-np.sign(right)) or 1, 'leaves room', t)
        elif gap < CLEAR_M:
            pass
        elif gap < TRIES_S * v:
            m, inside, at = self.next_bend()
            if m < SEES_BEND_M and m > 20 and at > self.blocked and not (his_side == inside and gap < 4):
                self.blocked = at + 15
                if self.rng.random() < GUARDS[self.name] and self.side != inside:
                    self.go(int(inside), 'shuts the door', t)
            elif self.side and m > 20 and not self.bend[self.here()]:
                self.go(0, 'opens again', t)
        elif self.side:
            self.go(0, 'clear', t)
        return 0.

    def step(self, other, t):
        D, dt = self.D, 1 / fo.TICK_HZ
        while self.k < len(self.F['cuts']) and D.s > self.F['cuts'][self.k] - DECIDES_M:
            self.decide()
        behind = ahead = np.inf
        m = int(D.s)
        if other.D.s > D.s:
            ahead = t - other.passed[m]
        else:
            behind = t - self.passed[int(other.D.s)]
        if t > 3:
            self.nerves.feel(dt, behind, ahead)
        D.effort = self.nerves.effort()
        D.holds = self.look(other, t)
        if self.side and self.near:
            D.effort = 1.
        if D.s > self.woven + fo.FIT_EVERY:
            now = max(self.here() - 1, 0)
            weave(self.free[0], self.P.lanes['right'].N, self.P.lanes['left'].N, self.free[1], self.P.lanes['right'].K, self.P.lanes['left'].K, self.W, now, self.wheelbase, D.N, D.K)
            w = self.W[now:now + ROWS]
            D.used[now:now + ROWS] = self.free[2][now:now + ROWS] * (1 - w.sum(1))[:, None] + self.P.lanes['right'].used[now:now + ROWS] * w[:, :1] + self.P.lanes['left'].used[now:now + ROWS] * w[:, 1:]
            self.woven, D.judged = D.s, -1e9
        row, self.on = D.step()
        D.lat = row[5]
        if D.mind[1] > self.was_own:
            self.nerves.level *= 1 - SAVED
        self.was_own = D.mind[1]
        self.passed[m + 1:int(D.s) + 1], self.fast[m + 1:int(D.s) + 1] = t, row[2]
        self.out.append(np.r_[row, self.nerves.level, D.effort, behind, ahead, D.holds, self.side])


def chase(front, rear, Ps, seed, make=Fighter):
    rng = np.random.default_rng(seed).spawn(2)
    A, B = (make(n, *Ps[n], r, d) for n, r, d in ((front, rng[0], AHEAD_M), (rear, rng[1], 0.)))
    for a in (A, B):
        a.woven, a.D.lat = -1e9, a.D.N[0, 3]
    t = 0.
    while t < 400 and (A.on or B.on):
        t += 1 / fo.TICK_HZ
        for a, b in ((A, B), (B, A)):
            if a.D.z[30] > t:
                continue
            if a.on and a.D.s < a.D.first + 2 * (len(a.D.N) - 3):
                a.step(b, t)
            else:
                a.on = False
        if A.on and B.on and abs(A.D.s - B.D.s) < 6:
            hit = knocks.bump(A.D.z, A.D.m, B.D.z, B.D.m)
            if hit > 0:
                A.knocked.append((t, A.D.s, hit)); B.knocked.append((t, B.D.s, hit * A.D.m['mass'] / B.D.m['mass']))
    for a in (A, B):
        a.out = np.array(a.out)
    return A, B


def practised(name):
    P = person.Practised(person.PEOPLE[name]['who'], worn=True, lanes=True)
    return P, person.facts_of(P)


def story(A, B):
    """what happened: who passed where, how long they were beside each other, knocks"""
    n = min(len(A.out), len(B.out)); a, b = A.out[:n], B.out[:n]
    d = a[:, 1] - b[:, 1]
    racing = np.minimum(a[:, 1], b[:, 1]) < 5090
    who = np.where(d > 5, 1, np.where(d < -5, -1, 0)); seen, passes = 1, []
    for i in np.flatnonzero(who):
        if who[i] != seen and racing[i]:
            passes.append((int(max(a[i, 1], b[i, 1])), (A if who[i] > 0 else B).name)); seen = who[i]
    beside = (abs(d) < 4) & racing
    k = np.array(A.knocked).reshape(-1, 3)
    blows = [(int(k[i, 1]), round(float(k[max(i - 0, 0):i + 24, 2].max()), 1)) for i in range(len(k)) if i == 0 or k[i, 0] - k[i - 1, 0] > .5]
    return passes, beside.sum() / fo.TICK_HZ, blows


if __name__ == '__main__':
    Ps = {n: practised(n) for n in sys.argv[1:3]}
    a0 = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    for seed in range(a0, a0 + int(sys.argv[3])):
        pair = chase(*sys.argv[1:3], Ps, seed)
        line = [np.interp(5093, a.out[:, 1], a.out[:, 0]) if a.out[-1, 1] > 5093 else np.nan for a in pair]
        passes, beside, blows = story(*pair)
        print('FIGHT %d line %+.2f | passes %s | beside %.1f s | knocks %s' % (seed, line[1] - line[0], passes, beside, blows), end=' ')
        for a, l in zip(pair, line):
            print('| %s %.1f s saves %s broke %s barrier %.1f' % (a.name[:4], l, [int(x) for x in a.out[1:, 1][np.diff(a.out[:, 27]) > 0]], [int(x) for x in a.broke], a.out[:, 20].max()), end=' ')
        print(flush=True)
        if len(sys.argv) > 5:
            for a in pair:
                print('   ', a.name, ' '.join('%.0f:%+d:%s' % (m, s, w) for _, m, s, w in a.took))
