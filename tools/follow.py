"""Driving by the notes, cheap enough for a phone. No thinking ahead: hands and feet do what the notes say for this metre, and when the
car is a little off (speed, angle, turning, place, direction) they do a little more or less. How much was worked out beforehand, metre by
metre, from the car itself (learn). The game does exactly this (src/ai/note_driver.gd); here it is tried and checked.

It looks at the car TICK_HZ times a second, SUBSTEPS steps of the car in between, like the game."""
import numba as nb
import numpy as np

import body
import knocks
import test_car as tc

TICK_HZ, SUBSTEPS = 120, 8
DT = 1.0 / TICK_HZ / SUBSTEPS
OFF = np.array([.6, .03, .25, .15, .03])      # what counts as far off: speed m/s, angle, turning, place m, direction
HOLDS, LETS_GO = .10, .08                     # a wheel this much slower (faster) than the car, or as much as in the notes: from there the foot comes up, and
#                                               so much later it is up. A driver feels a wheel lock or spin
HAND = np.array([.02, .04])                   # and how much wheel (rad at the front wheels) and pedal is worth it
MOST = np.array([.12, .5])                    # more than this they never add
# 'hands' of a car, last but one (test_car.numbers; .10 for an AE86): rad between the front wheels and the way they go: there they hold best, and turning the wheel further
#                                               only makes them push
SHIFT_S = .2     # the gears go by the car's own revs (test_car.numbers, 'hands': 7000 7800 7000 for an AE86): up when the notes say so and the engine turns this fast; up whatever
#                                               they say, it gives nothing more; down only when the lower gear does not turn faster than this
LAUNCH_RPM, LAUNCH_SLIP = 4500.0, 1.0         # off the line: revs, clutch, then the foot holds the rear wheels this much too fast (m/s)
STOPS_WITH, RUN_OFF = .45, 45.0               # of the brake, after the finish line, so many metres before the road ends
NOTES_FROM = 6.0                              # m/s: from here on the notes hold; slower than that it is a launch


@nb.njit(cache=True)
def place(z, x, y, h, s):
    """metres along, metres right of the middle, direction against the road (drive.Road.place, on a grid of 2 m)"""
    for _ in range(4):
        i = min(max(int(s / 2), 0), len(h) - 2)
        t = s / 2 - i
        a = h[i] + t * (h[i + 1] - h[i])
        dx, dy = z[0] - x[i] - t * (x[i + 1] - x[i]), z[1] - y[i] - t * (y[i + 1] - y[i])
        s += dx * np.cos(a) + dy * np.sin(a)
    i = min(max(int(s / 2), 0), len(h) - 2)
    t = s / 2 - i
    a = h[i] + t * (h[i + 1] - h[i])
    dx, dy = z[0] - x[i] - t * (x[i + 1] - x[i]), z[1] - y[i] - t * (y[i + 1] - y[i])
    return s, -dx * np.sin(a) + dy * np.cos(a), z[2] - a, a, i, t


@nb.njit(cache=True)
def hands(z, s, lat, xi, N, K, first, du, p):
    """What hands and feet do now. N: rows of the notes (speed angle turning place direction steer gas brake hand gear,
    the slowest front wheel, the slowest and the fastest rear wheel against the car), K: the corrections."""
    f = min(max((s - first) / 2, 0.0), len(N) - 1.001)
    i = int(f)
    t = f - i
    n, k = N[i] + t * (N[i + 1] - N[i]), K[i] + t * (K[i + 1] - K[i])
    v = np.sqrt(z[3] ** 2 + z[4] ** 2)
    e = np.array([v - n[0], np.arctan2(z[4], z[3]) - n[1], z[5] - n[2], lat - n[3], xi - n[4]])
    more = np.zeros(2)
    for a in range(2):
        for b in range(5):
            more[a] -= k[a, b] * e[b]
        more[a] = min(max(more[a], -MOST[a]), MOST[a])
    # The wheel first. Further than where the front wheels hold best it only makes them push
    goes = np.arctan2(z[4] + p[41] * z[5], max(z[3], 3.0))
    want = n[5] + more[0]
    steer = min(max(want, min(goes - p[45], n[5])), max(goes + p[45], n[5]))
    # the feet: what the notes say for the next 2 m. More speed is first less brake, then more gas; less the other way round
    j = min(i + 1, len(N) - 1)
    gas, brake, d = N[j, 6], N[j, 7], more[1] + du[1]
    if (want - steer) * z[5] > 0:          # the nose does not take what the hands want: lift, the weight goes forward
        d -= p[46] * abs(want - steer)
    if d > 0:
        brake, d = max(brake - d, 0.0), max(d - brake, 0.0)
        gas = min(gas + d, 1.0)
    else:
        gas, d = max(gas + d, 0.0), max(-d - gas, 0.0)
        brake = min(brake + d, 1.0)
    w = z[6:10] / max(v, 1.0) - 1
    locks = max(min(n[10], -HOLDS) - min(w[0], w[1]), min(n[11], -HOLDS) - min(w[2], w[3]))
    spins = max(w[2], w[3]) - max(n[12], HOLDS)
    brake *= 1 - min(max(locks / LETS_GO, 0.0), 1.0)
    gas *= 1 - min(max(spins / LETS_GO, 0.0), 1.0)
    out = np.array([steer + du[0], gas, brake, N[j, 8], 0.0, 2.0])
    return out, int(N[j, 9]), n


@nb.njit(cache=True)
def tick(z, car, road, slope, N, K, first, s, du, row, ones, launched=True, finish=1e9):
    p, g, c = car
    x, y, h = road
    s, lat, xi, a, i, t = place(z, x, y, h, s)
    do, gear, n = hands(z, s, lat, xi, N, K, first, du, p)
    if not launched:       # the clutch comes up, the right foot holds the rear wheels just loose
        v = np.sqrt(z[3] ** 2 + z[4] ** 2)
        do[0] = min(max((n[3] - lat) * .1 - xi, -.2), .2)
        do[1] = min(max(1 - (max(z[8], z[9]) - v - LAUNCH_SLIP) * .4, .25), 1.0)
        do[2], do[3] = 0.0, 0.0
    elif s > finish:
        do[1], do[2], do[3] = 0.0, STOPS_WITH, 0.0
    # Hands on the lever. The notes say which gear, the engine says whether it can already be done; once it is done it stays.
    if z[33] == 0 and z[29] <= 0:
        rpm = (z[8] + z[9]) / 2 * 60 / (2 * np.pi * p[29]) * p[26]
        now = int(z[28])
        if now < len(g) - 1 and do[1] > .3 and (gear > now and rpm * g[now] > p[42] or rpm * g[now] > p[43]):
            z[28], z[29] = now + 1, SHIFT_S
        elif gear < now and rpm * g[gear] < p[44] and launched:
            z[28] = gear
    up = slope[i] + t * (slope[i + 1] - slope[i])
    for _ in range(SUBSTEPS):
        tc.step(z, do, p, g, c, ones, up, row, a, DT)
    return s, lat, xi, do, n


def rows(lap):
    X, U = lap['X'], lap['U']
    return np.vstack([X[:5], U[:4], lap['gear'], U[4:6].min(0), U[6:8].min(0), U[6:8].max(0)]).T.copy()


class Drive:
    def __init__(self, lap, road, m, e):
        self.lap, self.r, self.m, self.e = lap, road, m, e
        self.N, self.first = rows(lap), float(lap['at'][0])
        self.car, self.road = tc.numbers(m, dict(e, shift=1e5)), (road.x, road.y, road.h)
        self.ones, self.K = np.ones(4), np.zeros((len(self.N), 2, 5))

    def begin(self, i, off=None):
        """The car as the notes have it at row i, or a little beside."""
        X, U = self.lap['X'][:, i].copy(), self.lap['U'][:, i]
        v0 = X[0]
        if off is not None:
            X[:5] += off
        s, m = self.first + 2 * i, self.m
        h = self.r.get('h', s)
        z = np.zeros(tc.NZ)
        z[0], z[1], z[2] = self.r.get('x', s) - np.sin(h) * X[3], self.r.get('y', s) + np.cos(h) * X[3], h + X[4]
        z[3:6] = X[0] * np.cos(X[1]), X[0] * np.sin(X[1]), X[2]
        z[6:10] = v0 * (1 + U[4:8]) + X[0] - v0
        z[18:22], z[22:24], z[24:28], z[28] = X[5:9], U[8:10], U[:4], self.lap['gear'][i]
        z[40:48] = X[9:17] * 40
        if len(X) > 17:
            z[tc.BOOST], z[tc.FRONT_AXLE] = X[17], X[18] * m['front_nm']
        a, b = m['wheelbase'] * (1 - m['front_weight']), m['wheelbase'] * m['front_weight']
        for j in range(4):              # rubber already stretched as it is on the way
            wide = (m['track_f'] if j < 2 else m['track_r']) / 2 * (1 if j % 2 else -1)
            c, d = (np.cos(U[0]), np.sin(U[0])) if j < 2 else (1, 0)
            hx, hy = z[3] - z[5] * wide, z[4] + (a if j < 2 else -b) * z[5]
            al, ac = hx * c + hy * d, hy * c - hx * d
            z[10 + j], z[14 + j] = (z[6 + j] - al) / np.hypot(al, ac), -ac / np.hypot(al, ac)
        return z

    def _state(self, z, i, du):
        """2 m on: what has become of it"""
        s0 = s = self.first + 2 * i
        row, last = np.zeros(31), None
        for _ in range(200):
            now = place(z, *self.road, s)
            state = np.array([np.hypot(z[3], z[4]), np.arctan2(z[4], z[3]), z[5], now[1], now[2]])
            if now[0] >= s0 + 2:
                t = (s0 + 2 - last[0]) / (now[0] - last[0])
                return last[1] + t * (state - last[1])
            last = now[0], state
            s = tick(z, self.car, self.road, self.r.slope, self.N, self.K * 0, self.first, s, du, row, self.ones)[0]
        raise RuntimeError('does not move')

    def learn(self):
        self.feel()
        return self.answer()

    def feel(self):
        """What a little of everything does to the car 2 m on."""
        n = len(self.N)
        A, B = np.zeros((n, 5, 5)), np.zeros((n, 5, 2))
        eps, eu, none = np.array([.05, .004, .02, .02, .004]), np.array([.004, .03]), np.zeros(2)
        for i in range(n - 2):
            for j in range(5):
                d = np.zeros(5); d[j] = eps[j]
                A[i, :, j] = (self._state(self.begin(i, d), i, none) - self._state(self.begin(i, -d), i, none)) / 2 / eps[j]
            for j in range(2):
                u = np.zeros(2); u[j] = eu[j]
                B[i, :, j] = (self._state(self.begin(i), i, u) - self._state(self.begin(i), i, -u)) / 2 / eu[j]
        self.A, self.B = A, B

    def answer(self):
        A, B, n = self.A, self.B, len(self.N)
        own = self.m.get('foot', (OFF[0], HAND[1]))            # a heavy car with turbos needs a foot that does more
        Q, R = np.diag(1 / np.r_[own[0], OFF[1:]] ** 2), np.diag(1 / np.r_[HAND[0], own[1]] ** 2)
        P, K = Q * 5, self.K * 0
        for i in range(n - 3, -1, -1):
            K[i] = np.linalg.solve(R + B[i].T @ P @ B[i], B[i].T @ P @ A[i])
            M = A[i] - B[i] @ K[i]
            P = Q + K[i].T @ R @ K[i] + M.T @ P @ M
            P = (P + P.T) / 2
        K[n - 2:] = K[n - 3]
        self.K = K
        return K

    def grid(self):
        """Standing on the grid, clutch down, revs up."""
        z = np.zeros(tc.NZ)
        s, lat, xi = self.first, self.N[0, 3], self.N[0, 4]
        h = self.r.get('h', s)
        z[0], z[1], z[2] = self.r.get('x', s) - np.sin(h) * lat, self.r.get('y', s) + np.cos(h) * lat, h + xi
        z[31], z[32], z[33], z[40:48] = LAUNCH_RPM, 1.0, 1.0, 40.0
        return z

    def run(self, i=0, end=None, off=None, standing=False, state=None):
        """-> a row per tick: time, metres, speed, angle, turning, place, direction, hands, notes' first five, rubs, wall"""
        z, s = self.grid() if standing else self.begin(i, off), self.first + 2. * i
        launched, finish = not standing, self.r.length - RUN_OFF
        if state:                            # goes on where a drive before was left (self.left)
            z, s, launched = state[0].copy(), state[1], state[2]
        end = end or self.first + 2 * (len(self.N) - 3)
        row, out, none = np.zeros(31), [], np.zeros(2)
        while s < end:
            s, lat, xi, do, n = tick(z, self.car, self.road, self.r.slope, self.N, self.K, self.first, s, none, row, self.ones, launched, finish)
            hit = knocks.wall(z, self.m, self.r, s)
            v = np.hypot(z[3], z[4])
            out.append(np.r_[z[30], s, v, np.arctan2(z[4], z[3]), z[5], lat, xi, do[:4], n[:5], row[16:20], hit, z[40:44], row[28], z[28]])
            launched = launched or v >= NOTES_FROM
            if (v < 1.5 and launched) or abs(np.arctan2(z[4], z[3])) > 1.6 or z[30] > 900:
                break
        self.left = z.copy(), s, launched
        return np.array(out)
