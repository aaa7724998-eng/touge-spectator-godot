"""The ways of a road again on a car that wears (../wear.py): from the grid on, tires a little worse and discs hotter at every bend, as they are when one gets there.
Grip driving only needs to be slower then (follow.fit); a slide has to be learned anew: the rear tires hold less, and the front brakes fade
first, so with the old feet the tail goes too far. Every hairpin goes from how it was trained to the worn car a little at a time, then it is
practised from how the car really arrives, like whole.py join.
worn.py WAY [METRE...]  -> data/notes/ROAD_WAY_worn.npz: rows N, answers K, and row by row what is left of tires and brakes there: used
WAY: grip fast hold four, or with CAR=r32 grip power; right left (lanes.py). grip first: the others stand on it"""
import os, sys, time
import numpy as np
import whole as w, drift as d, drive as dr, follow as fo, test_car as tc, wear
import person


def out(way):
    return person.notes_of(d.CAR, way) + '_worn.npz'


def car():
    m, e = dr.who(d.CAR)
    return wear.tires_out(m, d.CAR), e


def along(G):
    """what is left of tires and brakes, row by row, when G is driven from the grid"""
    state, used = None, np.ones((len(G.N), 2))
    for i in range(0, len(G.N) - 20, 20):
        G.run(end=G.first + 2 * i + 40, standing=state is None, state=state); state = G.left
        used[i + 20:] = G.judge(state[0])
    return used


def slower(way):
    """the old notes, driven by somebody who feels what is left, written down as they were driven"""
    P = person.Practised(d.CAR, lanes=(way,) if way in person.LANES else ()); D = {**P.drives, **P.lanes}[way]
    G = fo.Drive(D.lap, P.road, *car()); G.N, G.K = D.N.copy(), D.K.copy()
    G.run(standing=True); N = G.M.copy()
    G.adapts, G.N = False, N                # nobody corrects anything while it is written down
    used = None
    for _ in range(3):              # the foot presses harder as the brakes fade: then it stands in the notes
        G.N = N.copy()
        if used is not None:
            G.N[:, 7] = np.minimum(N[:, 7] / used[:, 1], 1.)
        used = along(G)
    return G, used


def report(what, G):
    o = G.run(standing=True)
    print('%s: whole road %.2f s, ticks at the barrier %d, ends at %d, left of the tires %.3f, of the brakes %.3f' % (what, np.interp(5093, o[:, 1], o[:, 0]), (o[:, 20] > 0).sum(), o[-1, 1], *G.judge(G.left[0])), flush=True)
    return o


def over(b, way, to, worn_car):
    """from the car and the arrival it was trained with to the worn one"""
    was, new = [x.copy() for x in b.F.car], [x.copy() for x in worn_car]
    was[0][48:52] = new[0][48:52]            # the discs are there from the beginning, only cold
    from_ = b.z0.copy(), b.s0, b.was.copy()
    from_[0][36:40], from_[0][tc.DISC:tc.DISC + 4] = 0., wear.AIR
    n, step, hold = 0., .25, d.firm(b, way)

    def use(q):
        b.F.car = tuple(x + q * (y - x) for x, y in zip(was, new))
        b.z0, b.s0, b.was = [x + q * (y - x) for x, y in zip(from_, to)]
        b.z0[28:30] = to[0][28:30] if q else from_[0][28:30]
        b.set(b.want[0])
    while n < 1 and step > .01:
        q = min(1., n + step); use(q)
        r = b.run(hold)
        if r[5]:
            step /= 2; use(n); continue
        way = b.better((r[2], r[1], hold[2]), 3); r = b.run(way); way = r[2], r[1], way[2]
        n, hold, step = q, d.firm(b, way), step * 1.4
    return way, n


def slides(style, only=()):
    """only: those hairpins again, in the road that is there"""
    q = np.load(out(style if only else 'grip')); r = dr.Road('irohazaka_dh', 0., 1e6); m, e = car()
    G = fo.Drive(w.LAP, r, m, e); G.N, G.K, G.used = q['N'].copy(), q['K'].copy(), q['used'].copy()
    base = report('grip', G)
    t = lambda X, a, z: np.interp(z, X[:, 1], X[:, 0]) - np.interp(a, X[:, 1], X[:, 0])
    last = None
    for k in range(len(w.BENDS)):
        name, t0 = w.BENDS[k][0][0], time.time()
        if -name in only:                    # -METRE: back to grip there
            b, q = w.make(style, k)[0], np.load(out('grip')); i, j = int(np.ceil((b.start - G.first) / 2)), int((b.to - G.first) / 2) + 1
            G.N[i:j], G.K[i:j], G.used[i:j] = q['N'][i:j], q['K'][i:j], q['used'][i:j]
        if only and name not in only:
            continue
        got = w.load(style, k)
        if got is None:
            print('%d: nothing there' % name); continue
        b, way = got
        G.run(end=b.start - 30, standing=last is None, state=last); last = G.left
        g, brakes = G.judge(last[0])
        o = G.run(end=b.start, state=last)
        then = G.left[0], G.left[1], np.array([o[-1, 7], o[-1, 8] - o[-1, 9]])
        U = np.vstack([way[0], np.repeat(way[0][-1:], int(len(way[0]) * .05) + 10, 0)])      # it takes longer
        way = U, b.run((U, *w.none(U)))[1], w.none(U)[1]
        b.end_mps *= np.sqrt(g); b.set(b.want[0])
        way, n = over(b, way, then, G.car)
        best = None
        if n == 1:
            J, way = w.settle(b, way, 30 if only else 10); way = w.cut(b, way)
            H = fo.Drive(d.into_notes(w.LAP, b, way), r, m, e); H.used = G.used.copy()
            i, j = int(np.ceil((b.start - H.first) / 2)), int((b.to - H.first) / 2) + 1
            there = H.N[i:j].copy(); H.N, H.K = G.N.copy(), G.K.copy(); H.N[i:j] = there; H.used[i:j] = g, brakes
            d.answers(b, way, H); first = H.N.copy()
            for much in (.5, .25, .1):
                H.N = first.copy(); off = d.practise(H, 30, a=b.start, b=b.to, state=last, much=much) + w.tender(H, b.to, last)
                if best is None or off < best[0]:
                    best = off, H.N.copy(), H.K.copy()
                if off < 3:
                    break
            H.N, H.K = best[1:]
            far = b.to + 40
            o = H.run(end=far, state=last); q = (o[:, 1] > b.start) & (o[:, 1] < b.to)
        ok = best is not None and o[-1, 1] > far - 1 and not o[:, 20].any() and best[0] < 12
        print('%d: %s over %.2f off %.1f, %s, tail %.0f, tires %.3f, %.0f s of work' % (name, 'good' if ok else 'STAYS GRIP', n, best[0] if best else 99, '%+.2f s to grip' % (t(o, b.start + 1, b.to) - t(base, b.start + 1, b.to)) if ok else '',
              np.degrees(abs(o[q, 3])).max() if ok else 0, g, time.time() - t0), flush=True)
        if ok and only:                      # the bends after it were practised for another arrival: is the road still driven as far as before?
            before, after = [X.run(standing=True) for X in (G, H)]
            if after[-1, 1] < before[-1, 1] - 5 or (after[:, 20] > 0).sum() > (before[:, 20] > 0).sum() + 20:
                print('   not taken: then it ends at %d, not %d' % (after[-1, 1], before[-1, 1])); ok = False
        if ok:
            G.N, G.K, G.used = *best[1:], H.used
    return G, G.used


if __name__ == '__main__':
    way = sys.argv[1]
    G, used = slower(way) if way in ('grip', 'power', *person.LANES) else slides(way, [int(x) for x in sys.argv[2:]])
    report(way, G)
    np.savez(out(way), N=G.N, K=G.K, used=used)
