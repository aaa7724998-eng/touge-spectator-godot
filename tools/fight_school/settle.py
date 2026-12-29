"""Notes are reckoned in steps of 2 m, the car is driven 960 times a second: at the limit that small difference alone puts it off the line, at the same places every time.
So the road is practised: drive it, see what the car does differently from what was reckoned (d, row by row), and work out what hands and feet have to do otherwise
from the start so that it comes out as meant (the answers of follow.py with a known disturbance). Nothing in the car or the road changes."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import numpy as np
import follow as fo


def by_row(D, o):
    """a drive -> what the car did at every row and what hands and feet did until the next one, against the notes; and where that says something"""
    n = len(D.N); at = D.first + 2. * np.arange(n)
    x = np.vstack([np.interp(at, o[:, 1], o[:, 2 + j]) for j in range(5)]).T - D.N[:, :5]
    i = np.clip(((o[:, 1] - D.first) / 2).astype(int), 0, n - 1); f = (o[:, 1] - at[i]) / 2; j = np.minimum(i + 1, n - 1)
    many = np.maximum(np.bincount(i, minlength=n), 1)
    steer = o[:, 7] - (D.N[i, 5] + f * (D.N[j, 5] - D.N[i, 5]))
    pedal = (o[:, 8] - o[:, 9]) - (D.N[j, 6] - D.N[j, 7])
    u = np.vstack([np.bincount(i, a, minlength=n) / many for a in (steer, pedal)]).T
    says = (at > 90) & (at < min(o[-1, 1], D.r.length - fo.RUN_OFF) - 6) & (np.abs(x) / np.array([3., .15, .5, 1.2, .15])).max(1).__lt__(1)
    hit = np.bincount(i, o[:, 20] > 0, minlength=n) > 0
    return x, u, says & ~hit, hit


def better(D, N0, o, share):
    """notes for the next time. N0: what is wanted"""
    A, B, n = D.A, D.B, len(D.N)
    x, u, says, _ = by_row(D, o)
    x = x + 0.; d = np.zeros((n, 5))
    ok = says[:-1] & says[1:]
    d[:-1][ok] = (x[1:] - np.einsum('nij,nj->ni', A[:-1], x[:-1]) - np.einsum('nij,nj->ni', B[:-1], u[:-1]))[ok]
    d = np.clip(d, -np.array([.6, .04, .2, .1, .03]), np.array([.6, .04, .2, .1, .03])) * share
    own = D.m.get('foot', (fo.OFF[0], fo.HAND[1]))
    Q, R = np.diag(1 / np.r_[own[0], fo.OFF[1:]] ** 2), np.diag(1 / np.r_[fo.HAND[0], own[1]] ** 2)
    r = D.N[:, :5] - N0[:, :5]
    P, p, K, k = Q * 5, Q @ r[-1] * 5, np.zeros((n, 2, 5)), np.zeros((n, 2))
    for i in range(n - 3, -1, -1):
        H = R + B[i].T @ P @ B[i]
        K[i], k[i] = np.linalg.solve(H, B[i].T @ P @ A[i]), np.linalg.solve(H, B[i].T @ (P @ d[i] + p))
        M = A[i] - B[i] @ K[i]
        p = Q @ r[i] + K[i].T @ R @ k[i] + M.T @ (P @ (d[i] - B[i] @ k[i]) + p)
        P = Q + K[i].T @ R @ K[i] + M.T @ P @ M; P = (P + P.T) / 2
    N, y = D.N.copy(), np.zeros(5)
    for i in range(n - 2):
        v = -K[i] @ y - k[i]
        N[i, :5] += y; N[i, 5] += np.clip(v[0], -.06, .06)
        f = np.clip(N[i + 1, 6] - N[i + 1, 7] + np.clip(v[1], -.3, .3), -1, 1)
        N[i + 1, 6], N[i + 1, 7] = max(f, 0.), max(-f, 0.)
        y = A[i] @ y + B[i] @ v + d[i]
    return N


def tell(D, o, N0):
    """-> time, ticks at the barrier, and row by row how far it was from what is wanted"""
    fin = o[:, 1] >= D.r.length - fo.RUN_OFF
    T = o[fin][0, 0] if fin.any() else 999.
    x, u, says, hit = by_row(D, o)
    far = (((x + D.N[:, :5] - N0[:, :5]) / fo.OFF) ** 2).sum(1) + 400. * hit
    far[D.first + 2. * np.arange(len(far)) > o[-1, 1] - 2] = 1e4
    far[:35] = far[-25:] = 0.                    # off the line and behind the finish
    return T, int((o[:, 20] > 0).sum()), far


def settle(D, rounds=25, say=True, block=60):
    """D: a Drive that has learned. Its notes are practised stretch by stretch (BLOCK rows): what is better stays, what is worse goes back -> the drive"""
    N0, n = D.N.copy(), len(D.N)
    cut = [slice(a, min(a + block, n)) for a in range(0, n, block)]
    share = np.full(len(cut), .6)
    good, o = D.N.copy(), D.run(standing=True)
    T, wall, far = tell(D, o, N0)
    for k in range(rounds):
        if say and k % 4 == 0:
            print('  practised %2d times: %.2f s, barrier %d ticks, off what is meant %.2f (worst stretch %.1f at %.0f m)%s' % (k, T, wall, far.mean() ** .5, *max((far[c].mean() ** .5, D.first + 2 * c.start) for c in cut), '' if T < 900 else ', lost at %.0f m' % o[-1, 1]), flush=True)
        D.N = better(D, N0, o, np.repeat(share, block)[:n, None])
        # a stretch whose turn it is not stays as it was: every other one, so that a change shows where it was made
        for i, c in enumerate(cut):
            if (i + k) % 2:
                D.N[c] = good[c]
        new = D.N.copy(); o2 = D.run(standing=True); T2, wall2, far2 = tell(D, o2, N0)
        for i, c in enumerate(cut):
            if (i + k) % 2 == 0:
                after = slice(c.start, min(c.stop + block, n))
                if far2[after].mean() < far[after].mean():
                    share[i] = min(share[i] * 1.2, .9)
                else:
                    new[c] = good[c]; share[i] *= .6
        D.N = new; o3 = D.run(standing=True); T3, wall3, far3 = tell(D, o3, N0)
        if far3.mean() < far.mean():
            good, o, T, wall, far = new, o3, T3, wall3, far3
        else:
            D.N = good; share *= .8
    D.N = good
    if say:
        print('  practised %2d times: %.2f s, barrier %d ticks, off what is meant %.2f' % (rounds, T, wall, far.mean() ** .5), flush=True)
    return o
