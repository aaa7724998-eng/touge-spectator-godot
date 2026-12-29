"""One bend in a drift, worked out in the car itself (../test_car.py, the one of the game), not in the car of best_lap.py: past the limit the
two do not agree. The car is driven through the bend, at each of the 120 ticks a second it is asked what a little more of everything would have
changed, and from the last tick back to the first follows what hands and foot should have done better (iLQR). It ends when nothing gets better.
Along with it comes what to do when the car is a little off: K. Such a drift can be held, one found by trying alone walks a tightrope.
The one rule: from A to B the loaded rear tire works past 100 % (least), and the front tires, which the hands need, just below it. No angle is asked for, and nothing holds better than it does.
Where it starts matters: from the grip lap it does not find a drift by itself, the first one came from ten thousands of blind tries.
drift.py hairpin_730                       the drift in data/drift: checked, nudged, and written into the notes of the whole road
drift.py hairpin_730 1.1 100 better        goes on from it for 100 s, the rule at 110 %, and keeps it as data/drift/better.pkl
CAR=r32 in front of it: the GT-R"""
import sys, os, time, pickle
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAR = os.environ.get('CAR', 'ae86')
if CAR != 'ae86':                          # what numba keeps on the disk has the numbers of the car in it
    os.environ['NUMBA_CACHE_DIR'] = os.path.expanduser('~/.cache/numba_' + CAR)
import numba as nb, numpy as np, drive as dr, follow as fo, test_car as tc, body
D = os.path.dirname(os.path.abspath(__file__)) + '/data/drift/'
ROAD_GRIP = float(os.environ.get('ROAD_GRIP', 1.))
NOTES = os.path.dirname(os.path.abspath(__file__)) + '/data/notes/' + ('' if ROAD_GRIP == 1. else 'grip_%g/' % ROAD_GRIP) + ('irohazaka_dh_0.85_1.1.pkl' if CAR == 'ae86' else 'r32_irohazaka_dh_0.8_1.pkl')
notes_of = lambda name: os.path.join(os.path.dirname(NOTES), ('' if CAR == 'ae86' else CAR + '_') + 'irohazaka_dh_%s.pkl' % name)
FROM, TO, SECONDS = 660.0, 810.0, 8.8      # metres: just before the brakes, on the straight after the hairpin
A, B, EASE = 712.0, 746.0, 6.0             # the hairpin itself; the rule comes and goes over EASE metres
KEEP, SOFT = .4, .15                       # metres to the barrier; the last ones hurt a little already
FRONT_M, REAR_M, SIDE_M = (2.0, 2.1, .82) if CAR == 'ae86' else (1.9, 2.6, .88)
DOWN_RPM, UP_RPM = (6500, 7600) if CAR == 'ae86' else (6900, 7900)
# what of the car can be a little off, and by how much it is tried
OFF = np.array(list(range(28)) + [31, 34, 35] + list(range(36, 48)))
TRY = np.r_[np.full(3, 1e-3), np.full(3, 2e-3), np.full(4, 5e-3), np.full(18, 1e-4), 1., 1e-3, 1e-2, np.full(12, 1e-3)]
TRY[10:18] = 1e-5
if CAR != 'ae86':                          # how hard the front clutch is pressed, and the boost
    OFF, TRY = np.r_[OFF, tc.FRONT_AXLE, tc.BOOST], np.r_[TRY, 1., 1e-3]
N, M, R = len(OFF) + 2, 2, 16               # with where hands and foot were a tick ago
SLOPE = np.array([.001, .003])
#                barrier, rule, hands, foot, place, direction, tail, turning; off a line to begin with: place, tail, speed;
#                front tires pushed past where they hold best: then turning the wheel does nothing any more and the hands cannot save anything;
#                the tail going to and fro in the middle of the bend: one bend, one slide; gas where the way in has to do without; the tail not yet out to the other side before the bend (flick)
WEIGHT = np.array([6., .55, 8., 1., 0., 0., 0., 0., 1., 1., 1., .8, .1, 1.5, 8., 0.])      # to and fro was .8: that kept every slide under 9 degrees
FRONT = .88
# what counts as far off (speed, tail, turning, place, direction) and how much wheel and pedal that is worth
OFF5, HAND2 = np.array([.6, .015, .25, .15, .03]), np.array([.02, .12])
LAST = np.array([6., 0., 0., 0., 1.5, 6., 6., 2., 0., 0., 0., 0., 0., 0., 0., 1.])


@nb.njit(cache=True)
def one(z, was, s, u, car, road, slope, width, want, row, r):
    """a tick with hands u[0] (where the wheel is held) and foot u[1] (gas +, brake -); what is not liked goes into r"""
    p, g, c = car
    x, y, h = road
    s, lat, xi, a, i, t = fo.place(z, x, y, h, s)
    v, had = np.sqrt(z[3] ** 2 + z[4] ** 2), np.arctan2(z[4], z[3])
    lever = want[10] if want[8] < s <= want[9] else want[19] if want[17] < s <= want[18] else 0.
    pulls = lever > 0                        # the hand brake: from here to there, this hard. The foot then only listens to the front wheels
    slow = 1 - (min(z[6], z[7]) if pulls else min(z[6], z[7], z[8], z[9])) / max(v, 1.)          # a foot feels a wheel stop and comes up. Not when the rear spins: that is wanted
    do = np.array([u[0], max(u[1], 0.), max(-u[1], 0.) * (1 - min(max((slow - fo.HOLDS) / fo.LETS_GO, 0.), 1.)), lever, 0., 2.])
    if z[29] <= 0:
        rpm, now = (z[8] + z[9]) / 2 * 60 / (2 * np.pi * p[29]) * p[26], int(z[28])
        if now > 1 and rpm * g[now - 1] < DOWN_RPM and u[1] < .3:
            z[28] = now - 1
        elif now < 3 and rpm * g[now] > UP_RPM and u[1] > .3:
            z[28], z[29] = now + 1, fo.SHIFT_S
    ones, up = np.ones(4), slope[i] + t * (slope[i + 1] - slope[i])
    for _ in range(fo.SUBSTEPS):
        tc.step(z, do, p, g, c, ones, up, row, a, fo.DT)
    turned = z[2] - a
    f, b = lat + FRONT_M * np.sin(turned), lat - REAR_M * np.sin(turned)
    room = (width[i] + t * (width[i + 1] - width[i])) / 2 - SIDE_M * abs(np.cos(turned)) - KEEP + SOFT
    r[0] = max(max(abs(f), abs(b)) - room, 0.)
    ruled = min(max((s - want[1] + EASE) / EASE, 0.), max((want[2] + EASE - s) / EASE, 0.), 1.)
    r[1] = ruled * max(want[0] - row[18 if want[3] > 0 else 19], 0.) / max(want[0], 1.)
    if want[16] != 0:                        # the next hairpin, the other way round
        ruled = min(max((s - want[14] + EASE) / EASE, 0.), max((want[15] + EASE - s) / EASE, 0.), 1.)
        r[1] += ruled * max(want[0] - row[18 if want[16] > 0 else 19], 0.) / max(want[0], 1.)
    if want[21] > 0:                         # a four-wheel drift: the front tires past it too
        r[1] += ruled * max(want[21] - row[16 if want[3] > 0 else 17], 0.) / want[21]
    r[2], r[3] = u[0] - was[0], u[1] - was[1]
    if want[22] != 1 and want[1] < s < want[2]:
        r[2] *= want[22]                     # hands still: the foot has to steer
    r[15] = max(v - want[23], 0.)            # what is too fast for the next bend is worth nothing at the end
    beta = np.arctan2(z[4], z[3])
    r[4], r[5], r[6], r[7] = lat - want[4], turned + beta - want[5], beta, z[5]
    pull = want[6]
    if pull > 0:                             # LINE: place, tail and speed along the road
        q = want[25:].reshape((3, -1))
        l = q[:, i] + t * (q[:, i + 1] - q[:, i])
        r[8], r[9], r[10] = pull * .3 * (lat - l[0]), pull * 1.0 * (beta - l[1]), pull * .06 * (v - l[2])
    else:
        r[8:11] = 0.
    r[12] = (beta - had) * 120 if want[1] + EASE < s < want[2] or want[14] + EASE < s < want[15] else 0.
    r[13] = max(u[1], 0.) if s < want[7] else 0.
    r[14] = max(want[13] - beta * want[3], 0.) if want[11] < s < want[12] else 0.
    if want[13] < 0 and want[11] < s < want[12]:
        r[14] = max(beta * want[3] - want[13], 0.)      # below 0: out at least this far, the way it goes in the bend
    r[11] = max(max(row[16], row[17]) - (want[24] if s < want[1] - EASE else want[20]), 0.)
    return s


@nb.njit(cache=True)
def score(r, w):
    return ((r * w) ** 2).sum()


@nb.njit(cache=True)
def well(s, z):
    """how far they got, in seconds: metres at the speed of the straight, and what the speed is worth on the rest of it"""
    v = np.sqrt(z[3] ** 2 + z[4] ** 2)
    return -s / 25. - .08 * v


@nb.njit(cache=True)
def go(z0, was0, s0, U, Z, K, dU, far, car, road, slope, width, want, off, last):
    """drive U + far * dU and what K says about being off Z. off: what to begin with"""
    T = len(U)
    z, was, s, row, r = z0.copy(), was0.copy(), s0, np.zeros(31), np.zeros(R)
    z[:6] += off
    at, did, log, J = np.zeros((T + 1, N)), np.zeros((T, M)), np.zeros((T, 12)), 0.0
    lost = False
    for k in range(T):
        at[k, :N - 2], at[k, N - 2:] = z[OFF], was
        u = U[k] + far * dU[k] + K[k] @ (at[k] - Z[k])
        u[0] = min(max(u[0], was[0] - body.WHEEL_RATE / 120, -body.FULL_LOCK), was[0] + body.WHEEL_RATE / 120, body.FULL_LOCK)
        u[1] = min(max(u[1], -1.), 1.)
        did[k] = u
        if not lost:
            s = one(z, was, s, u, car, road, slope, width, want, row, r)
            J += score(r, WEIGHT)
        beta = np.arctan2(z[4], z[3])
        if not lost and (abs(beta) > 1.4 or z[3] < 3 or r[0] > 1.0 or J != J):
            lost = True
            J += 1e5 + (T - k)               # never worth it, however hard something pulls (it once was: 100)
        was = u
        log[k] = np.array([z[30], s, np.sqrt(z[3] ** 2 + z[4] ** 2), beta, r[4] + want[4], z[24], u[1], z[28], max(row[16], row[17]), row[18], row[19], r[0] - SOFT if r[0] > 0 else -9.])
    at[T, :N - 2], at[T, N - 2:] = z[OFF], was
    if last:
        J += score(r, LAST) + well(s, z)
    return J, at, did, log, z, lost


@nb.njit(parallel=True, cache=True)
def tries(fars, z0, was0, s0, U, Z, K, dU, car, road, slope, width, want):
    J = np.zeros(len(fars))
    for j in nb.prange(len(fars)):
        J[j] = go(z0, was0, s0, U, Z, K, dU, fars[j], car, road, slope, width, want, np.zeros(6), True)[0]
    return J


@nb.njit(parallel=True, cache=True)
def ask(z0, was0, s0, U, car, road, slope, width, want):
    """what a little more of everything would have changed, tick by tick"""
    T = len(U)
    F, Q = np.zeros((T, N, N + M)), np.zeros((T, R, N + M))
    zs, ws, ss = np.zeros((T + 1, tc.NZ)), np.zeros((T + 1, M)), np.zeros(T + 1)
    zs[0], ws[0], ss[0] = z0, was0, s0
    row, r, base = np.zeros(31), np.zeros(R), np.zeros((T, R))
    for k in range(T):
        zs[k + 1], ws[k + 1] = zs[k], U[k]
        ss[k + 1] = one(zs[k + 1], ws[k], ss[k], U[k], car, road, slope, width, want, row, base[k])
    # rubber and heat hardly change in a tick: they stay as they are
    asked = np.array([j for j in range(N + M) if j >= N - 2 or OFF[j] < 36 or OFF[j] >= 48])
    for k in nb.prange(T):
        row, one_r, two_r = np.zeros(31), np.zeros(R), np.zeros(R)
        for j in range(N - 2):
            F[k, j, j] = 1.
        for j in asked:
            got = np.zeros((2, tc.NZ))
            for d in range(2):
                z, w, u = zs[k].copy(), ws[k].copy(), U[k].copy()
                by = TRY[j] if j < N - 2 else SLOPE[(j - N + 2) % 2]
                sign = by if d == 0 else -by
                if j < N - 2:
                    z[OFF[j]] += sign
                elif j < N:
                    w[j - N + 2] += sign
                else:
                    u[j - N] += sign
                one(z, w, ss[k], u, car, road, slope, width, want, row, one_r if d == 0 else two_r)
                got[d] = z
            F[k, :N - 2, j] = (got[0][OFF] - got[1][OFF]) / 2 / by
            Q[k, :, j] = (one_r - two_r) / 2 / by
        F[k, N - 2, N], F[k, N - 1, N + 1] = 1., 1.
    return F, Q, base, zs, ss


def back(F, Q, base, end, U, mu, car):
    """from the last tick to the first: what would have been better (dU), and what to do when something is off (K)"""
    T = len(U)
    K, dU, scale = np.zeros((T, M, N)), np.zeros((T, M)), np.array([400., 4.])
    V, v = end
    for k in range(T - 1, -1, -1):
        q, W = Q[k], WEIGHT ** 2
        G = F[k].T @ v + 2 * q.T @ (W * base[k])
        H = F[k].T @ V @ F[k] + 2 * (q.T * W) @ q
        Huu, Hux, gu = H[N:, N:] + mu * np.diag(scale), H[N:, :N], G[N:]
        d = -np.linalg.solve(Huu, gu); k_ = -np.linalg.solve(Huu, Hux)
        if U[k, 1] + d[1] > 1 and U[k, 1] > .999 or U[k, 1] + d[1] < -1 and U[k, 1] < -.999:       # a foot on the floor stays there
            d = np.array([-gu[0] / Huu[0, 0], 0.]); k_ = np.vstack([-Hux[0] / Huu[0, 0], np.zeros(N)])
        K[k], dU[k] = k_, d
        v = G[:N] + k_.T @ (H[N:, N:] @ d + gu) + Hux.T @ d
        V = H[:N, :N] + k_.T @ H[N:, N:] @ k_ + k_.T @ Hux + Hux.T @ k_
        V = (V + V.T) / 2
    return K, dU


class Bend:
    def __init__(self, start=FROM, seconds=SECONDS, bends=((A, B),), to=TO):
        self.start, self.bends, self.to = start, bends, to
        self.lever2 = np.zeros(3)            # the hand brake for the second bend: from, to, how hard
        lap = pickle.load(open(NOTES, 'rb'))
        self.r = dr.Road('irohazaka_dh', 0., 1e6)
        F = self.F = fo.Drive(lap, self.r, *dr.who(CAR)); F.learn()
        j = int((start - 28) / 2) - 40        # the notes are followed up to here, so that everything about the car is as it really is
        z, s, row = F.begin(j), F.first + 2. * j, np.zeros(31)
        while s < start:
            self.z0, self.s0 = z.copy(), s
            s, lat, xi, do, n = fo.tick(z, F.car, F.road, self.r.slope, F.N, F.K, F.first, s, np.zeros(2), row, F.ones)
            self.was = np.array([do[0], do[1] - do[2]])
        z, s, was, U, self.end, r = self.z0.copy(), self.s0, self.was, [], (0., 0.), np.zeros(R)
        self.set(0.)
        for _ in range(int(seconds * 120)):  # hands and feet of the notes, the lever and the rest as here
            s, lat, xi = fo.place(z, *F.road, s)[:3]
            do = fo.hands(z, s, lat, xi, F.N, F.K, F.first, np.zeros(2), F.car[0])[0]
            u = np.array([min(max(do[0], was[0] - body.WHEEL_RATE / 120), was[0] + body.WHEEL_RATE / 120), do[1] - do[2]])
            s = one(z, was, s, u, *self.on, row, r)
            U.append(u); was = u
        self.U = np.array(U)
        s, lat, xi = fo.place(z, *F.road, s)[:3]
        self.end = lat, xi + np.arctan2(z[4], z[3])
        self.set(0.)

    line, pull = np.zeros((3, 2)), 0.
    turns = None                         # which way each bend goes (1 right), if the stretch with the rule does not show it
    braking = 9.                         # the front tires at most on the way in: past 100 % there they stop turning, and .4 km/h too much become 4
    front, front_least, still, end_mps = FRONT, 0., 1., 99.     # the front tires at most and at least, how dear moving the hands is, how fast at the end
    way_in = np.zeros(7)                 # no gas before; hand brake from, to, how hard; tail to the other side from, to, how far

    def follow(self, at, X, pull):
        """begin near a lap of best_lap.solve"""
        s = 2. * np.arange(len(self.r.h))
        self.line, self.pull = np.array([np.interp(s, at, X[j]) for j in (3, 1, 0)]), pull

    def set(self, least, begins=None):
        begins, ends = begins or self.bends[0][0], self.bends[0][1]
        side = lambda a, b: np.sign(self.r.h[int((a + b) / 4) + 5] - self.r.h[int((a + b) / 4) - 5])
        two = (*self.bends[1], side(*self.bends[1])) if len(self.bends) > 1 else (0., 0., 0.)
        turns = self.turns or (side(begins, ends), 0)
        if self.turns and len(self.bends) > 1:
            two = (*self.bends[1], turns[1])
        self.want = np.array([least, begins, ends, turns[0], *self.end, self.pull, *self.way_in, *two, *self.lever2, self.front, self.front_least, self.still, self.end_mps, self.front if self.braking >= 9 else self.braking, *self.line.ravel()])
        self.on = self.F.car, self.F.road, self.r.slope, self.r.width, self.want

    def run(self, way, off=np.zeros(6)):
        U, Z, K = way
        return go(self.z0, self.was, self.s0, U, Z, K, np.zeros_like(U), 0., *self.on, off, True)

    def better(self, way, seconds=30, show=False):
        t0, mu = time.time(), 1.
        J, Z, U = self.run(way)[:3]
        K = way[2]
        while time.time() - t0 < seconds:
            F, Q, base, zs, ss = ask(self.z0, self.was, self.s0, U, *self.on)
            z, s = zs[-1], ss[-1]
            v = np.zeros(N); V = np.zeros((N, N))
            for j in range(6):                              # what the end is worth
                a, b = z.copy(), z.copy(); a[OFF[j]] += 1e-3; b[OFF[j]] -= 1e-3
                f = lambda q: well(fo.place(q, *self.F.road, s)[0], q)
                v[j] = (f(a) - f(b)) / 2e-3
            # the last tick's r is what the end is judged by: hang it on that tick
            W = WEIGHT.copy()
            q = Q[-1]; H = 2 * (q.T * LAST ** 2) @ q; g = 2 * q.T @ (LAST ** 2 * base[-1])
            while True:
                K, dU = back(F[:-1], Q[:-1], base[:-1], self.closing(F[-1], Q[-1], base[-1], v, H, g), U[:-1], mu, None)
                K, dU = np.concatenate([K, np.zeros((1, M, N))]), np.vstack([dU, np.zeros(M)])
                fars = np.array([1., .7, .5, .35, .2, .1, .05, .02])
                Js = tries(fars, self.z0, self.was, self.s0, U, Z, K, dU, *self.on)
                k = np.nanargmin(Js)
                if Js[k] < J - 1e-5:
                    break
                mu *= 5
                if mu > 1e5:
                    return U, Z, K
            if show:
                print('   %.4f far %.2f mu %.1e' % (Js[k], fars[k], mu), flush=True)
            gain = J - Js[k]
            J, Z, U = go(self.z0, self.was, self.s0, U, Z, K, dU, fars[k], *self.on, np.zeros(6), True)[:3]
            mu = max(mu * (.3 if fars[k] > .4 else 2.), 1e-4)
            if gain < 2e-4:
                break
        return U, Z, K

    def closing(self, F, q, base, v, H, g):
        H, g = H + 2 * (q.T * WEIGHT ** 2) @ q, g + 2 * q.T @ (WEIGHT ** 2 * base) + F.T @ v
        return H[:N, :N], g[:N]


def tell(name, L, b=None):
    bends, to = (b.bends, b.to) if b else (((A, B),), TO)
    L = L[L[:, 1] < to] if L[-1, 1] > to else L
    print('%-22s %.2f s to %.0f m, there %.1f km/h | slowest %.1f km/h | room %.2f m' % (name, L[-1, 0] - L[0, 0], L[-1, 1], L[-1, 2] * 3.6, L[:, 2].min() * 3.6, KEEP - max(L[:, 11].max(), 0)), end='')
    for a, e in bends:
        q = (L[:, 1] > a) & (L[:, 1] < e)
        if q.any():
            side = -1 if b is None or b.r.h[int((a + e) / 4) + 5] > b.r.h[int((a + e) / 4) - 5] else 1      # tail out is minus in a right-hander
            print(' | tail out %.0f deg at most, %.0f in the middle, outer rear past 100 %%: %.0f %% of the bend, countersteer %.0f' % (
                np.degrees((side * L[q, 3]).max()), np.degrees(np.median(side * L[q, 3])), 100 * (L[q, 9 if side < 0 else 10] > 1).mean(), np.degrees((side * L[q, 5]).max())), end='')
    print(flush=True)


def into_notes(lap, b, way):
    """The drift as rows of the notes, where it was driven; the rest of the road stays. The driver of the game reads it like any other bend."""
    J, Z, U, L, z, _ = b.run(way)
    X, W = lap['X'].copy(), lap['U'].copy()
    gear, clutch, t = lap['gear'].copy(), lap['clutch'].copy(), lap['t'].copy()
    at, S = L[:, 1], Z[:-1]
    # Z[k] is the car before tick k, L[k, 1] the place there
    place = np.array([fo.place(np.r_[Z[k, :6], np.zeros(42)], *b.F.road, at[k])[1:3] for k in range(len(at))])
    v = np.hypot(S[:, 3], S[:, 4])
    rows = np.c_[v, np.arctan2(S[:, 4], S[:, 3]), S[:, 5], place, S[:, 18:22], S[:, 28 + 7:28 + 15] / 40]
    if len(X) > 17:
        rows = np.c_[rows, S[:, 44], S[:, 43] / b.F.m['front_nm']]
    slips = np.c_[S[:, 6:10] / v[:, None] - 1, S[:, 22:24]]
    first, last = int(np.ceil((at[0] - lap['at'][0]) / 2)), int((min(at[-1], b.to) - lap['at'][0]) / 2)
    for i in range(first, last + 1):
        s = lap['at'][0] + 2 * i
        X[:, i] = [np.interp(s, at, rows[:, j]) for j in range(rows.shape[1])]
        W[4:10, i] = [np.interp(s, at, slips[:, j]) for j in range(6)]
        W[0, i] = np.interp(s, at, U[:, 0])
        q = (at > s - 2) & (at <= s)         # the feet: what they did on the way here, as the driver reads it
        foot = U[q, 1].mean() if q.any() else np.interp(s, at, U[:, 1])
        W[1:4, i] = max(foot, 0.), max(-foot, 0.), 0.
        W[3, i] = b.way_in[3] if b.way_in[1] < s <= b.way_in[2] else b.lever2[2] if b.lever2[0] < s <= b.lever2[1] else 0.
        gear[i] = L[np.argmin(abs(at - s)), 7]
    t[first:last + 1] = t[first] + np.interp(lap['at'][0] + 2. * np.arange(first, last + 1), at, L[:, 0]) - np.interp(lap['at'][0] + 2. * first, at, L[:, 0])
    t[last + 1:] += t[last] - lap['t'][last]
    return dict(lap, X=X, U=W, gear=gear, clutch=clutch, t=t)


def firm(b, way):
    """the same drive with hands that hold on to it: from here the way in can be changed a little without losing the car"""
    J, Z, U, L, _, _ = b.run(way)
    F, n = ask(b.z0, b.was, b.s0, U, *b.on)[0], N - 2
    K, P, C = np.zeros((len(U), M, N)), np.zeros((n, n)), np.diag(1 / HAND2 ** 2)
    for k in range(len(U) - 1, -1, -1):
        z, v = Z[k], np.hypot(Z[k][3], Z[k][4])
        E = np.zeros((6, n))
        E[0, 3], E[1, 3], E[1, 4], E[2, 5], E[3, 0], E[4, 1], E[5, 2] = 1, -z[4] / v ** 2, z[3] / v ** 2, 1, 1, 1, 1
        Q = np.diag(1 / OFF5[[0, 1, 2, 3, 3, 4]] ** 2) * .3
        A, G = F[k, :n, :n], F[k, :n, N:]
        k_ = np.linalg.solve(C + G.T @ P @ G, G.T @ P @ A)
        W = A - G @ k_
        P = E.T @ Q @ E + k_.T @ C @ k_ + W.T @ P @ W; P = (P + P.T) / 2
        K[k, :, :n] = -k_
    return U, Z, K


def answers(b, way, D):
    """What hands and foot do when the car is a little off, for the driver of the game (follow.py: speed, tail, turning, place, direction, every
    2 m). follow.py finds it from a car set down on the road, 2 m at a time; a car that slides remembers more, so here it comes from the drift
    itself. D: the drive whose answers are replaced where the drift is."""
    J, Z, U, L, _, _ = b.run(way)
    F = ask(b.z0, b.was, b.s0, U, *b.on)[0]
    T, at, n = len(U), L[:, 1], N - 2
    grid = D.first + 2. * np.arange(len(D.N))
    ref = np.array([np.interp(at, grid, D.N[:, j]) for j in range(5)]).T
    dref = np.array([np.interp(at, grid, np.gradient(np.convolve(np.pad(D.N[:, j], 1, 'edge'), np.ones(3) / 3, 'valid'), 2.)) for j in range(5)]).T
    foot = D.N[:, 6] - D.N[:, 7]
    du = np.c_[np.interp(at, grid, np.gradient(D.N[:, 5], 2.)), np.interp(at, grid, np.gradient(foot, 2.))]
    bend = np.interp(at, 2. * np.arange(len(b.r.h)), np.gradient(b.r.h, 2.))
    Q, C, P, out = np.diag(1 / OFF5 ** 2), np.diag(1 / HAND2 ** 2), np.zeros((n, n)), np.zeros((T, M, 5))
    for k in range(T - 1, -1, -1):
        z = Z[k]; h = np.interp(at[k], 2. * np.arange(len(b.r.h)), b.r.h); v = np.hypot(z[3], z[4])
        along = np.zeros(n); along[:2] = np.cos(h), np.sin(h)
        E = np.zeros((5, n))                       # what of the car the driver looks at
        E[0, 3], E[0, 4] = z[3] / v, z[4] / v
        E[1, 3], E[1, 4] = -z[4] / v ** 2, z[3] / v ** 2
        E[2, 5] = 1
        E[3, 0], E[3, 1] = -np.sin(h), np.cos(h)
        E[4, 2] = 1; E[4] -= bend[k] * along
        E -= np.outer(dref[k], along)              # further along the notes want something else
        A, G = F[k, :n, :n] + np.outer(F[k, :n, N:] @ du[k], along), F[k, :n, N:]
        K = np.linalg.solve(C + G.T @ P @ G, G.T @ P @ A)
        W = A - G @ K
        P = E.T @ Q @ E + K.T @ C @ K + W.T @ P @ W; P = (P + P.T) / 2
        S = np.zeros((n, 5))                       # and how the rest of the car goes with it
        S[3, 0], S[4, 0] = z[3] / v, z[4] / v; S[6:10, 0] = z[6:10] / v
        S[3, 1], S[4, 1] = -z[4], z[3]
        S[5, 2], S[0, 3], S[1, 3], S[2, 4] = 1, -np.sin(h), np.cos(h), 1
        out[k] = K @ S
    for i in np.flatnonzero((grid >= at[0] + 1) & (grid <= min(at[-1], b.to) - 4)):
        q = abs(at - grid[i]) <= 2
        D.K[i] = out[q].mean(0)
    return out


def practise(D, rounds=25, a=FROM, b=TO, much=.5, grid_start=False, state=None):
    """The notes say something every 2 m, the drift was found 120 times a second. What hands and foot have to add every time because of that
    is learned: drive it, and write a part of what was added into the notes. Keeps the drive that was closest to what was wanted."""
    best = 1e9, D.N.copy()
    rows = np.flatnonzero((D.first + 2. * np.arange(len(D.N)) > a) & (D.first + 2. * np.arange(len(D.N)) < b))
    for _ in range(rounds + 1):
        o = D.run(end=b + 20, state=state) if state else D.run(end=b + 20, standing=True) if grid_start else D.run(max(rows[0] - 30, 0), end=b + 20)      # from the grid: they never arrive quite as the notes say
        q = (o[:, 1] > a) & (o[:, 1] < b)
        off = ((o[q, 2:7] - o[q, 11:16]) / OFF5).std(0).sum() + np.abs((o[q, 3] - o[q, 12]) / OFF5[1]).max() + (100 if o[-1, 1] < b else 0)
        if off < best[0]:
            best = off, D.N.copy()
        grid, e = D.first + 2. * np.arange(len(D.N)), o[:, 2:7] - o[:, 11:16]
        add = np.zeros((len(D.N), 2))
        for i in rows:
            here, on = abs(o[:, 1] - grid[i]) <= 1.5, (o[:, 1] > grid[i] - 2) & (o[:, 1] <= grid[i])
            if here.any() and on.any():
                add[i] = -D.K[i, 0] @ e[here].mean(0), -D.K[i, 1] @ e[on].mean(0)
        add = np.c_[np.clip(add[:, 0], -.03, .03), np.clip(add[:, 1], -.15, .15)]
        D.N[:, 5] += much * add[:, 0]
        foot = np.clip(D.N[:, 6] - D.N[:, 7] + much * add[:, 1], -1, 1)
        D.N[rows, 6], D.N[rows, 7] = np.maximum(foot, 0)[rows], np.maximum(-foot, 0)[rows]
    D.N[:] = best[1]
    return best[0]


def piece(lap, a, b):
    i, j = int((a - lap['at'][0]) / 2), int((b - lap['at'][0]) / 2)
    return dict(lap, X=lap['X'][:, i:j], U=lap['U'][:, i:j], gear=lap['gear'][i:j], clutch=lap['clutch'][i:j], t=lap['t'][i:j] - lap['t'][i], at=lap['at'][i:j])


def nudged(b, lap, way, off=((1, 0, 0, 0, 0), (0, 0, 0, .3, 0), (0, .05, 0, 0, 0), (0, 0, .15, 0, 0))):
    """The driver of the game with the drift in his notes: undisturbed, then a little off (1 m/s, 0.3 m, 3 degrees, turning) every 10 m"""
    a, to = int(b.bends[0][0]), int(b.to)
    D = fo.Drive(piece(into_notes(lap, b, way), a - 152, to + 190), b.r, *dr.who(CAR)); D.learn(); answers(b, way, D); practise(D, a=b.start, b=b.to)
    o = D.run(0, end=to + 150.)
    f = lambda s: np.interp(s, o[:, 1], o[:, 0])
    print('   as driven by the notes: %.2f s from %d to %d m, barrier %d ticks' % (f(to) - f(a - 52), a - 52, to, (o[:, 20] > 0).sum()))
    for A_, B_ in b.bends:
        q = (o[:, 1] > A_) & (o[:, 1] < B_); right = b.r.h[int((A_ + B_) / 4) + 5] > b.r.h[int((A_ + B_) / 4) - 5]
        print('   the bend at %d m: outer rear past 100 %%: %.0f %% of it, tail out %.0f deg at most' % (A_, 100 * (o[q, 18 if right else 19] > 1).mean(), np.degrees(((-1 if right else 1) * o[q, 3]).max())))
    lost = wall = n = 0
    for s in range(a - 72, to - 10, 10):
        for p in off:
            for sign in (1, -1):
                k = D.run((s - a + 152) // 2, end=to + 140., off=np.array(p, float) * sign)
                n += 1; wall += (k[:, 20] > 0).any(); lost += k[-1, 1] < to + 138 or np.degrees(abs(k[:, 3]).max()) > 45
    print('   nudged %d times: lost %d, at the barrier %d' % (n, lost, wall), flush=True)


if __name__ == '__main__':
    args = sys.argv[1:]
    old = pickle.load(open(D + args[0] + '.pkl', 'rb')) if args else dict(least=0.)
    b, lap = Bend(old.get('start', FROM), old.get('seconds', SECONDS), old.get('bends', ((A, B),)), old.get('to', TO)), pickle.load(open(NOTES, 'rb'))
    T = len(b.U)
    old.setdefault('U', b.U)
    U = old['U']
    b.front, b.front_least, b.still, b.end_mps = old.get('four', (FRONT, 0., 1., 99.))
    b.braking = old.get('braking', 9.)
    b.way_in, b.lever2 = np.array(old.get('way_in', np.zeros(7)), float), np.array(old.get('lever2', np.zeros(3)), float); b.set(old['least'], old.get('begins'))
    way = U, np.zeros((T + 1, N)), np.zeros((T, M, N))
    if len(args) > 2:
        way = U, b.run(way)[1], way[2]
        way = firm(b, way); b.set(float(args[1]), old.get('begins')); way = b.better(way, float(args[2]), True)
        pickle.dump(dict(U=b.run(way)[2], least=float(args[1]), begins=b.want[1], way_in=b.way_in, start=b.start, seconds=len(b.U) / 120, bends=b.bends, to=b.to, lever2=b.lever2), open(D + args[3] + '.pkl', 'wb'))
    J, Z, U, L, _, _ = b.run(way); tell(args[0] if args else 'notes', L, b)
    nudged(b, lap, (U, Z, way[2]))
    if args and len(args) == 1:
        new = into_notes(lap, b, (U, Z, way[2]))
        G = fo.Drive(new, b.r, *dr.who(CAR)); G.learn(); answers(b, (U, Z, way[2]), G); practise(G, 60, a=b.start - 60, b=b.to, grid_start=True)
        new['U'][0], new['U'][1], new['U'][2] = G.N[:, 5], G.N[:, 6], G.N[:, 7]
        out = notes_of(args[0].replace('r32_', ''))
        pickle.dump(dict(new, K=G.K), open(out, 'wb')); print(out)
