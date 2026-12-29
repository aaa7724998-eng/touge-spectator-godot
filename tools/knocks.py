"""What a car does to a barrier and to another car. z: the state of test_car.py; m: the car's model.

A blow is worked out in one moment, by the push that ends it. fight_school/wall_check.py: small cars hit a steel
rail at 97 km/h and 25 degrees and leave with 47 and 50 (two TTI crash tests); ours with 43. Sources: fight_school/SOURCES.md"""
import numpy as np

RUB = 0.9               # a car against a steel rail
SCRAPE = 0.6            # car against car (side swipe studies: 0.3 to 1.1)
WALL_BACK, CAR_BACK = 0.15, 0.2        # how much of the speed into it comes back
SIZE = 2.0, 2.1, .8                     # from the centre of gravity: nose, tail, side


def _turned(h):
    return np.array([[np.cos(h), -np.sin(h)], [np.sin(h), np.cos(h)]])


def _across(p, n):
    return p[0] * n[1] - p[1] * n[0]


def bump(za, ma, zb, mb):
    """Two cars that touch push each other apart: equal and opposite, at the corner that is inside the other car.
    -> how much speed car a gets from it, m/s"""
    A, B = _turned(za[2]), _turned(zb[2])
    (na, ta, wa), (nb, tb, wb) = ma.get("box", SIZE), mb.get("box", SIZE)
    Sa, Sb = np.array([(na + ta) / 2, wa]), np.array([(nb + tb) / 2, wb])
    ca, cb = za[:2] - (ta - na) / 2 * A[:, 0], zb[:2] - (tb - nb) / 2 * B[:, 0]
    gap, n = -9.0, None
    for axis in (*A.T, *B.T):
        d = (cb - ca) @ axis
        g = abs(d) - (Sa * abs(A.T @ axis)).sum() - (Sb * abs(B.T @ axis)).sum()
        if g > gap:
            gap, n = g, axis * np.sign(d)
    if gap >= 0:
        return 0.0
    corners = lambda c, R, S: [c + R @ (S * np.array(q)) for q in ((1, 1), (1, -1), (-1, 1), (-1, -1))]
    inside = [p for p in corners(ca, A, Sa) if (abs(B.T @ (p - cb)) <= Sb + .02).all()] + [p for p in corners(cb, B, Sb) if (abs(A.T @ (p - ca)) <= Sa + .02).all()]
    p = np.mean(inside, 0) if inside else (ca + cb) / 2
    va, vb, ra, rb = A @ za[3:5], B @ zb[3:5], p - za[:2], p - zb[:2]
    Ma, Mb = ma["mass"], mb["mass"]
    Ia, Ib = ma["inertia"] * Ma, mb["inertia"] * Mb
    meet = lambda: vb + zb[5] * np.array([-rb[1], rb[0]]) - va - za[5] * np.array([-ra[1], ra[0]])

    def push(n, how):           # how: from the speed at which they meet and what resists it, N s
        xa, xb = _across(ra, n), _across(rb, n)
        J = how(meet() @ n, 1 / Ma + 1 / Mb + xa * xa / Ia + xb * xb / Ib)
        va[:], vb[:] = va - J * n / Ma, vb + J * n / Mb
        za[5] -= J * xa / Ia
        zb[5] += J * xb / Ib
        return J
    J = 0.0
    if meet() @ n < 0:
        J = push(n, lambda u, r: -(1 + CAR_BACK) * u / r)
        push(np.array([-n[1], n[0]]), lambda u, r: -np.sign(u) * min(SCRAPE * J, abs(u) / r))
        za[3:5], zb[3:5] = A.T @ va, B.T @ vb
    za[:2] += gap * n / 2
    zb[:2] -= gap * n / 2
    return J / Ma


def wall(z, m, road, s):
    """The barrier at the edge of the road (drive.Road), the car near metre s: it gives way to nobody, and it rubs.
    -> how much speed the hardest corner got from it, m/s"""
    hit, inertia = 0.0, m["inertia"]
    nose, tail, side = m.get("box", SIZE)
    for x, y in ((nose, side), (nose, -side), (-tail, side), (-tail, -side)):
        M = _turned(z[2])
        p = M @ np.array([x, y])
        at, lat, _ = road.place(*(z[:2] + p), 0.0, s)
        deep = abs(lat) - road.get("width", at) / 2
        if deep <= 0:
            continue
        h = road.get("h", at)
        n, t = -np.sign(lat) * np.array([-np.sin(h), np.cos(h)]), np.array([np.cos(h), np.sin(h)])
        v = M @ z[3:5]
        u = v + z[5] * np.array([-p[1], p[0]])
        xn, xt = _across(p, n), _across(p, t)
        z[:2] += n * deep
        if u @ n < 0:
            J = -(1 + WALL_BACK) * (u @ n) / (1 + xn * xn / inertia)
            along = -np.sign(u @ t) * min(RUB * J, abs(u @ t) / (1 + xt * xt / inertia))
            z[3:5] = M.T @ (v + J * n + along * t)
            z[5] += (J * xn + along * xt) / inertia
            hit = max(hit, J)
    return hit
