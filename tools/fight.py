"""Two of them on one road who fight: link 5. They touch (knocks.bump), and there is room for both only when each keeps to a half of the road.

What they can drive: the notes of the road for themselves, and the same road practised on the right half and on the left one (fight_school/lanes.py). `weave`
goes over from one to the other; the speed comes from the line that is really driven, so a change of sides costs what it costs. Nobody gets faster by a fight.
What they decide (Fighter.look):
- behind: stay a car length and a little behind, as close as that. Before every bend they reckon (comes_to): with my speed on that half and his, where is my nose when
  he turns in? At his rear wheel is enough for the inside, for the outside it has to be level. If neither, wait for the next bend. Once beside him, stay beside him:
  outside of this bend is the inside of the next
- in front: one block per bend, over once the other one's nose is at the rear wheel. From then on they leave him his half
Everybody sees with a delay (SEES_S): a door can be shut too late, and what a knock does then is up to the two cars.
python3 tools/fight.py fujiwara nakazato 5 [SEED]     who is in front, who behind, how many"""
import os, sys
import numba as nb
import numpy as np
import follow as fo, knocks, person, pressure
from pressure import Racer, HOLDS_BACK, SAVED, DECIDES_M, AHEAD_M

SEES_S = .25            # until they notice what the other one does
CROSS, CROSS_M = 3.5, 24.         # going over to another line: m/s2 sideways at most on a straight, and at least so many metres
EASY = 7.               # m/s2 sideways they allow themselves on the way over, or what the lines themselves ask
ALL = 8.                # m/s2 the tires have on the way over for everything together: whoever brakes hard cannot also cross
BRAKES = 9.             # m/s2 with the foot all the way down
TOO_FAST = .8           # m/s they may be too fast for it where they are
ROWS = 170              # of 2 m, woven ahead
NOSE_M, NOSE_S = 1.2, .10       # behind somebody on the same line: metres between nose and tail, and so many seconds more
LIFTS, MOST_HOLD = 8., 6.        # as in pressure.py
HARD = 5.               # m/s2: when it takes more than that not to run into him, everything else is forgotten
TRIES_S = .9            # closer than this to the car in front they think of passing
HUNTS_S, HUNTS = 2.5, .99       # somebody that close in front: they use nearly all of the grip
INSIDE_M, OUTSIDE_M = 3.2, .8   # so much of him (centre to centre) may still be in front when he turns in
SURE_M = 1.5            # on the way there they give it up when it will be so much more after all
RECKONS_S = .1          # between two looks
REAR_WHEEL_M = .8       # his nose this far past the tail: at the rear wheel, the door stays open
CLEAR_M = 1.5           # in front by so much more than a car: back to the own line
BEND = 1 / 60.          # curvature from where on it is a bend with an inside
SEES_BEND_M = 110.
PLANS_M = 200.          # so far ahead they reckon
LEAVES_M = 1.85         # sideways between the middles of two cars that pass each other


@nb.njit(cache=True)
def weave(F, R, L, KF, KR, KL, W, i0, wheelbase, pulls, now, N, K):
    """Rows i0.. of the notes for a line between three: F free, R and L on the right and the left half. W: how much of R and L, row by row (written: N, K).
    pulls: what the engine gives, m/s2 at 1 m/s; now: m/s the car goes at i0"""
    n = min(ROWS, min(len(F), len(R), len(L)) - i0)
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
    v2[0] = min(v2[0], max(now, 3.) ** 2)
    for k in range(1, n):
        if v2[k - 1] < less[k - 1] - .5:                                    # slower than the three lines are: up again, not at once
            v2[k] = min(v2[k], v2[k - 1] + max(less[k] - less[k - 1], 4 * .8 * min(pulls / np.sqrt(v2[k - 1]), 4.)))
        if abs(bent[k]) > 1e-4:
            v2[k] = min(v2[k], v2[k - 1] + 4 * np.sqrt(max(ALL ** 2 - (v2[k - 1] * N[i0 + k, 2]) ** 2, 1.)))
    for k in range(n - 2, -1, -1):
        most = max(less[k] - less[k + 1], 4 * 6.)
        if abs(bent[k]) > 1e-4:
            most = 4 * np.sqrt(max(ALL ** 2 - (v2[k + 1] * N[i0 + k, 2]) ** 2, 1.))
        v2[k] = min(v2[k], v2[k + 1] + most)
    for k in range(n):
        i = i0 + k
        v = np.sqrt(v2[k])
        N[i, 2] *= v
        if k < n - 1:                                                       # the feet for what is different
            d, engine = ((v2[k + 1] - v2[k]) - (less[k + 1] - less[k])) / 4, min(pulls / v, 5.)
            if d < 0:                                                       # first off the gas, then the brake
                off = min(-d, N[i, 6] * engine)
                N[i, 6] -= off / engine
                N[i, 7] = min(N[i, 7] + (-d - off) / BRAKES, 1.)
            elif d > 0:
                off = min(d, N[i, 7] * BRAKES)
                N[i, 7] -= off / BRAKES
                N[i, 6] = min(N[i, 6] + (d - off) / engine, 1.)
        N[i, 0] = v


@nb.njit(cache=True)
def _to(A, i):
    a, b = max(i - 1, 0), min(i + 1, len(A) - 1)
    return (A[b, 3] - A[a, 3]) / (2 * (b - a))


@nb.njit(cache=True)
def _bow(A, i):
    a, b = max(i - 1, 0), min(i + 1, len(A) - 1)
    return (A[b, 3] - 2 * A[i, 3] + A[a, 3]) / 4


def over(W, i, n, to, rest=0.):
    """from what W is at row i to `to` in n rows, without a kink. rest: this share of it they leave for the RESTS rows after that"""
    n = min(n, len(W) - i - 1); m = min(n + RESTS, len(W) - i - 1)
    t, u = np.minimum(np.arange(m + 1) / max(n, 1), 1.), np.clip((np.arange(m + 1) - n / 2) / max(m - n / 2, 1), 0, 1)
    for c in (0, 1):
        p, v = W[i, c], (W[i, c] - W[i - 1, c]) * n if i else 0.
        a = (W[i, c] - 2 * W[i - 1, c] + W[i - 2, c]) * n * n if i > 1 else 0.
        far = (to[c] - p) * rest
        W[i:i + m + 1, c] = np.clip(_five(p, v, a, to[c] - far, t) + far * _five(0., 0., 0., 1., u), 0, 1)
        W[i + m + 1:, c] = to[c]
    s = W[i:].sum(1)
    W[i:][s > 1] /= s[s > 1][:, None]


def _five(p, v, a, q, t):
    """the smoothest way from place p, speed v, acceleration a to rest at q, t from 0 to 1"""
    d = q - p
    return np.clip(p + v * t + a / 2 * t ** 2 + (10 * d - 6 * v - 1.5 * a) * t ** 3 + (-15 * d + 8 * v + 1.5 * a) * t ** 4 + (6 * d - 3 * v - .5 * a) * t ** 5, 0, 1)


PULLS = dict(ae86=95., r32=170.)
EVERY_M = 10.
RESTS, LEAVES = 25, .45      # rows (of 2 m) in which they creep up to the edge of the road, and how much of it (m): nobody arrives there to the centimetre
SIDE = {0: (0., 0.), 1: (1., 0.), -1: (0., 1.)}
GUARDS = dict(fujiwara=.55, nakazato=.85)       # how often they shut the door before a bend, when somebody is close
NOSE = lambda D: D.m.get('box', knocks.SIZE)


class Fighter(Racer):
    def __init__(self, name, P, facts, rng, ahead=0.):
        super().__init__(name, P, facts, rng, ahead)
        D = self.D
        self.free = D.N.copy(), D.K.copy(), D.used.copy()
        self.W, self.side, self.why = np.zeros((min(len(D.N), *(len(P.lanes[n].N) for n in person.LANES)), 2)), 0, ''
        self.blocked, self.looked, self.near, self.saw = -1, -1., False, []
        self.settled = 0                                 # row where the last change of sides is over
        self.only = 1.                                   # while it is practised: the length they try
        self.known = getattr(P, 'crossings', None)       # [from, to (0 own line, 1 right, -1 left), EVERY_M]: can it be done from there?
        self.N1, self.K1 = D.N.copy(), D.K.copy()
        self.rests = self.crossed = -1                    # rows: until there no new attack, no other change of sides
        self.chose = []                                  # what they would do alone
        self.took, self.knocked = [], []                  # sides they took: s, metre, side, why; knocks they got: s, metre, m/s
        k, w = self.P.road.get('curv', D.first + 2 * np.arange(len(D.N))), D.m['wheelbase']
        self.first_bend = facts['bends'][0]               # the one in front goes first into the first bend: that is how a chase begins
        self.wheelbase, self.bend = w, np.where(abs(k) > BEND, np.sign(k), 0).astype(int)

    def begin_on(self, side):
        """on the grid on this half of the road"""
        D, r = self.D, self.D.r
        self.W[:], self.side = SIDE[side], side
        D.lat = lat = self.line_at(self.W[0], 0)
        h = r.get('h', D.s)
        D.z[0], D.z[1], D.z[2] = r.get('x', D.s) - np.sin(h) * lat, r.get('y', D.s) + np.cos(h) * lat, h

    # what they want to drive
    def decide(self):
        D, F, k = self.D, self.F, self.k
        before = D.N, D.K, D.used
        D.N, D.K, D.used = self.free                      # a new bend goes into the free line
        super().decide()
        self.chose.append(self.todo[-1])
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

    def knit(self, W, now, N, K):
        r, l = self.P.lanes['right'], self.P.lanes['left']
        weave(self.free[0], r.N, l.N, self.free[1], r.K, l.K, W, now, self.wheelbase, PULLS[self.P.who], np.hypot(*self.D.z[3:5]), N, K)

    def can(self, w, side, i):
        """how long do they take for that change there (fight_school/cross.py table: tenths of the shortest way over)? 0: it cannot be done"""
        if self.known is None:
            return self.only
        a, k = int(np.argmax([1 - w[0] - w[1], w[0], w[1]])), int((2 * i + self.D.first) / EVERY_M)
        x = self.known[a, side, k:k + 2]
        return x[0] / 10 if x[0] == x[1] else 0.

    def line_at(self, w, i):
        i = min(i, len(self.W) - 1); r, l = self.P.lanes['right'].N[i, 3], self.P.lanes['left'].N[i, 3]
        return (1 - w[0] - w[1]) * self.free[0][i, 3] + w[0] * r + w[1] * l

    def go(self, side, why, t, must=False):
        """Over to that half (0: the own line), if it can be done from here: before the next bend, not in it, and not too fast for it. Those who must, or
        have time, go as soon as it can be done. -> do they go?"""
        if side == self.side:
            return True
        D, now = self.D, self.here()
        i, slides = max(now + 1, self.settled), []          # one change after the other
        for k, (way, *_) in enumerate(self.todo):          # a slide that has begun is finished first, one that has not is left out
            a, z = self.F['cuts'][k], self.F['cuts'][k + 1] if k + 1 < len(self.F['cuts']) else 1e9
            if way != 'grip' and D.s < z:
                if D.s < a - 10:
                    slides.append(a)
                else:
                    i = max(i, self.P.row(min(z, self.F['bends'][k] + 60)))
        while i < min(now + 160, len(self.W) - 40):
            v = max(np.sqrt(min(self.free[0][i, 0] ** 2, D.z[3] ** 2 + D.z[4] ** 2 + 8 * 2 * (i - now))), 5.)
            longer, n = self.can(self.W[i], side, i), 40
            if longer:
                for _ in range(3):                         # how far over, and so how long
                    to = self.line_at(SIDE[side], i + n)
                    n = int(max(np.sqrt(5.8 * abs(to - self.line_at(self.W[i], i)) / CROSS) * v, CROSS_M) / 2 * longer)
                free = not self.bend[i:i + n].any()
            if longer and free:
                W = self.W.copy(); over(W, i, n, SIDE[side], min(LEAVES / max(abs(to - self.line_at(self.W[i], i)), 1.), .4) if side else 0.)
                if self.known is None:                     # only while it is practised: later they know where it can be done
                    self.knit(W, now, self.N1, self.K1)
                    q = slice(now, i + 2)
                if self.known is not None or (self.N1[q, 0] > D.N[q, 0] - TOO_FAST).all():
                    if slides:
                        for a in slides:
                            self.grip_from(a)
                    self.W, self.side, self.woven, self.settled = W, side, -1e9, i + n + RESTS // 2
                    self.took.append((t, D.s, side, why))
                    return True
            if self.known is None or not (must or side == 0):      # practised is: from here
                return False
            b = np.flatnonzero(self.bend[i:i + n])
            i = i + int(b[-1]) + 2 if len(b) else i + 4
        return False

    def after_bend(self):
        i = self.here(); q = np.flatnonzero(self.bend[i:i + int(PLANS_M / 2)])
        if not len(q):
            return i + 20
        z = np.flatnonzero(self.bend[i + q[0]:] == 0)
        return i + q[0] + int(z[0] if len(z) else 0)

    def comes_to(self, you, side):
        """he turns into the next bend: how far is he then ahead of me (m), if I take that half now? inf: no bend near enough"""
        D, O, i = self.D, you.D, self.here()
        q = np.flatnonzero(self.bend[i:i + int(PLANS_M / 2)])
        if not len(q) or q[0] * 2 < O.s - D.s + 8:
            return np.inf
        end, lane = D.first + 2. * (i + q[0]), self.P.lanes['right' if side > 0 else 'left']
        left = np.sqrt(min(D.mind[3], 1.))
        j = you.here(); t = (D.first + 2 * j - O.s) / max(np.hypot(*O.z[3:5]), 3.)
        while D.first + 2 * j < end:                      # when is he there
            t += 2 / max(O.M[j, 0], 3.); j += 1
        v2, s, k = D.z[3] ** 2 + D.z[4] ** 2, D.s, i
        while t > 0 and k < len(D.M) - 2:                 # and how far do I get until then
            cap = lane.N[k + 1, 0] ** 2 * (left ** 2 if abs(lane.N[k + 1, 2]) * lane.N[k + 1, 0] > fo.BENDS_AT else 1.)
            v2 = min(cap, v2 + max(D.M[k + 1, 0] ** 2 - D.M[k, 0] ** 2, 0.) + (1. if v2 < D.M[k, 0] ** 2 else 0.))
            t -= 2 / max(np.sqrt(v2), 3.); s += 2; k += 1
        return end - s - t * np.sqrt(v2)

    def reckon(self, you, his_side):
        """which half gets them beside him before the bend, 0: neither"""
        m, inside, _ = self.next_bend(PLANS_M)
        if not inside:
            return 0
        for side, most in ((inside, INSIDE_M), (-inside, OUTSIDE_M)):
            if side != his_side and self.comes_to(you, side) < most + (SURE_M if side == self.side else 0.):
                return int(side)
        return 0

    def next_bend(self, far=SEES_BEND_M):
        """metres to the next bend, which side its inside is, its row"""
        i = self.here()
        q = np.flatnonzero(self.bend[i:i + int(far / 2)])
        return (2. * q[0], self.bend[i + q[0]], i + q[0]) if len(q) else (np.inf, 0, -1)

    def look(self, you, t):
        """What to do about the other one. -> m/s to hold back"""
        D, O = self.D, you.D
        self.saw.append((O.s, O.lat, you.side))
        if len(self.saw) > SEES_S * fo.TICK_HZ:
            self.saw.pop(0)
        if O.z[30] > t + .1:        # has spun, is being turned round
            return 0.
        his_side = self.saw[0][2] if abs(self.saw[0][1]) > .3 else 0       # which half the other one goes to
        v, u = np.hypot(*D.z[3:5]), np.hypot(*O.z[3:5])
        ds, right = O.s - D.s, O.lat - D.lat
        me, him = NOSE(D), NOSE(O)
        self.near = abs(ds) < TRIES_S * max(v, 8.) + 4
        if ds > 0:
            gap = ds - me[0] - him[1]                    # between my nose and his tail
            apart = abs(right) > LEAVES_M
            was = you.fast[int(D.s)] or u                 # how fast he was here; on the grid he has not been here
            looks = t >= self.looked + RECKONS_S and gap < TRIES_S * v and D.s > self.first_bend
            if looks:
                self.looked = t
            if gap < 0:                                    # beside him: my half is the one he is not on
                if self.side == 0 or not apart and self.side * right > 0:
                    self.go(int(-np.sign(right)) or 1, 'beside', t, True)
            elif self.side:
                if gap > TRIES_S * v:
                    self.go(0, 'out of touch', t)
                elif looks and not self.bend[self.here()]:
                    to = self.reckon(you, his_side if gap > .5 else 0)
                    if to and to != self.side and self.crossed < self.here():       # shut: over to the other side, once
                        self.crossed = self.after_bend(); self.go(to, 'the other side', t)
                    elif to != self.side:
                        self.rests = self.after_bend(); self.go(0, 'no use', t)
            elif looks and self.here() > self.rests and not self.bend[self.here()]:
                to = self.reckon(you, his_side)
                if to:
                    self.go(to, 'attacks', t)
            if apart and (self.side or his_side):
                return 0.
            keep = NOSE_M + NOSE_S * v
            back = max((keep - gap) / max(v, 5.) * LIFTS + v - was, 0.) if gap < 2.5 * keep else 0.
            if v > u and (v - u) ** 2 / 2 / max(gap - .3, .1) > HARD:
                back = max(back, MOST_HOLD)
            return min(back, MOST_HOLD)
        gap = -ds - me[1] - him[0]                       # between his nose and my tail
        if gap < -REAR_WHEEL_M:                             # he is there: he gets his half
            if self.side == 0 or self.side * right > 0:
                self.go(int(-np.sign(right)) or 1, 'leaves room', t, True)
        elif gap < CLEAR_M:
            pass
        elif gap < TRIES_S * v:
            m, inside, at = self.next_bend()
            if m < SEES_BEND_M and m > 20 and at > self.blocked and not (his_side == inside and gap < 4):
                self.blocked = at + 15
                if self.rng.random() < GUARDS[self.name] and self.side != inside:
                    self.go(int(inside), 'shuts the door', t)
            elif self.side and self.here() > self.blocked and not self.bend[self.here()]:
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
        elif ahead < HUNTS_S:
            D.effort = max(D.effort, HUNTS)
        if D.s > self.woven + fo.FIT_EVERY:
            now = max(self.here() - 1, 0)
            self.knit(self.W, now, D.N, D.K)
            end = min(now + ROWS, len(self.free[2]), *(len(self.P.lanes[n].used) for n in person.LANES)); w = self.W[now:end]
            D.used[now:end] = self.free[2][now:end] * (1 - w.sum(1))[:, None] + self.P.lanes['right'].used[now:end] * w[:, :1] + self.P.lanes['left'].used[now:end] * w[:, 1:]
            self.woven, D.judged = D.s, -1e9
        row, self.on = D.step()
        D.lat = row[5]
        if D.mind[1] > self.was_own:
            self.nerves.level *= 1 - SAVED
        self.was_own = D.mind[1]
        self.passed[m + 1:int(D.s) + 1], self.fast[m + 1:int(D.s) + 1] = t, row[2]
        self.out.append(np.r_[row, self.nerves.level, D.effort, behind, ahead, D.holds, self.side])


def chase(front, rear, Ps, seed, make=Fighter, ahead=AHEAD_M):
    """ahead: metres between the two on the grid; 0: a standing start side by side, front on the left half and rear on the right one"""
    rng = np.random.default_rng(seed).spawn(2)
    A, B = (make(n, *Ps[n], r, d) for n, r, d in ((front, rng[0], ahead), (rear, rng[1], 0.)))
    for a in (A, B):
        a.woven, a.D.lat = -1e9, a.D.N[0, 3]
    if not ahead:
        A.begin_on(-1); B.begin_on(1)
    t = 0.
    while t < 400 and (A.on or B.on):
        t += 1 / fo.TICK_HZ
        for a, b in ((A, B), (B, A)):
            if a.D.z[30] > t + .5 / fo.TICK_HZ:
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
    P = person.Practised(person.PEOPLE[name]['who'], worn=True, lanes=person.LANES)
    f = crossings_of(P.who)
    P.crossings = np.load(f) if os.path.exists(f) else None
    return P, person.facts_of(P)


def crossings_of(who):
    return person.NOTES + person.WAYS[who]['grip'] + '_crossings.npy'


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
    blows = [(int(k[i, 1]), round(float(k[(k[:, 0] >= k[i, 0]) & (k[:, 0] < k[i, 0] + .5), 2].max()), 1)) for i in range(len(k)) if i == 0 or k[i, 0] - k[i - 1, 0] > .5]
    return passes, beside.sum() / fo.TICK_HZ, blows


def why_lost(A, B):
    """every time somebody lost their notes: metre, and what was going on"""
    out = []
    for x in (A, B):
        o = x.out
        for i in np.flatnonzero(np.diff(o[:, 27]) > 0):
            t, s = o[i, 0], o[i, 1]
            if s > 5085:
                continue
            k = [h for h in x.knocked if t - 2.5 < h[0] <= t + .05]
            m = [c for c in x.took if t - 3. < c[0] <= t]
            n = min(max(int(np.searchsorted(x.F['cuts'], s)) - 1, 0), len(x.todo) - 1)
            out.append((x.name[:4], int(s), 'knock %.1f' % max(h[2] for h in k) if k else 'late %.1f' % x.todo[n][1] if abs(x.todo[n][1]) > 1.5 and s < x.F['bends'][n] + 60 else
                        'changing lines (%s)' % m[-1][3] if m else 'beside' if x.side or o[i, -1] else 'follow-up' if o[max(i - 480, 0):i, 27].any() else x.todo[n][0]))
    return out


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
        print('| lost', why_lost(*pair), flush=True)
        if len(sys.argv) > 5:
            for a in pair:
                print('   ', a.name, ' '.join('%.0f:%+d:%s' % (m, s, w) for _, m, s, w in a.took))
