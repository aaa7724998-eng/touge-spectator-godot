"""A four-wheel drift: front and rear both past 100 %, the nose pushing wide and the tail coming round cancel out, and the foot steers. For a bend that is
fast and wide: in a hairpin the rear slides much more than the front, they cannot cancel. Begun from the grip lap, which is nearly there.
four.py METRE NAME SEED SECONDS FRONT_MOST FRONT_LEAST REAR_LEAST STILL [FROM]   -> data/drift/NAME.pkl   STILL: how many times dearer the hands are"""
import pickle, sys, time
import numpy as np
import drift as d

# Irohazaka. From, to, the bend itself, whether another one follows at once (then too fast at the end is worth nothing)
WHERE = {4148: (4112., 4198., (4154., 4186.), True),       # left, radius 35 m, the hairpin at 4226 m follows
         4668: (4642., 4800., (4676., 4708.), False),      # left, radius 40 m, 430 m of straight behind it
         712: (660., 810., (712., 746.), False)}           # the hairpin of drift.py


BRAKING = d.FRONT                         # the front tires at most until the bend begins: they still have to stop the car


def bend(where, four, start=None, seconds=None, braking=9.):
    START, TO, BEND, _ = WHERE[where]
    START = start or START
    lap = pickle.load(open(d.NOTES, 'rb'))
    at = lambda s, q: float(np.interp(s, lap['at'], q))
    b = d.Bend(START, seconds or 8.8 if where == 712 else at(TO + 1, lap['t']) - at(START, lap['t']), (BEND,), TO)
    b.braking = braking
    if where == 4148:
        b.end = at(TO, lap['X'][3]), at(TO, lap['X'][4])
    b.front, b.front_least, b.still, b.end_mps = four
    return b


def none(b):
    return np.zeros((len(b.U) + 1, d.N)), np.zeros((len(b.U), d.M, d.N))


def tell(what, b, way):
    J, Z, U, L, _, lost = b.run(way)
    g = lambda s, c: np.interp(s, L[:, 1], L[:, c])
    BEND, OUT = b.bends[0], b.to - 6
    START = next(w[0] for w in WHERE.values() if w[1] == b.to)
    q, at = (L[:, 1] > BEND[0]) & (L[:, 1] < BEND[1]), np.arange(BEND[0] - 14, BEND[1] + 15, 6)
    print('%s %.3f%s | %.3f s to %.0f m | km/h %s | tail %s | wheel %s | front %s | rear %s | foot %s | wheel turned %.0f deg in all' % (what, J, ' LOST' if lost else '', g(OUT, 0) - g(START + .5, 0), OUT,
        ' '.join('%.0f' % (g(s, 2) * 3.6) for s in at), ' '.join('%.0f' % np.degrees(g(s, 3)) for s in at), ' '.join('%.0f' % -np.degrees(g(s, 5)) for s in at),
        ' '.join('%.1f' % g(s, 8) for s in at), ' '.join('%.1f' % g(s, 10) for s in at), ' '.join('%.1f' % g(s, 6) for s in at), np.degrees(np.abs(np.diff(L[q, 5])).sum())), flush=True)
    return J


def settle(b, way, seconds):
    last, end, J = 1e9, time.time() + seconds, 1e9
    while time.time() < end:
        new = b.better(d.firm(b, way), 8)
        J, Z, U, _, _, lost = b.run(new)
        way = U, Z, new[2]
        if last - J < 1e-3:
            break
        last = J
    return (1e9 if lost else J), way


if __name__ == '__main__':
    where = int(sys.argv.pop(1))
    name, seed, seconds, most, least, rear, still = sys.argv[1], int(sys.argv[2]), *map(float, sys.argv[3:8])
    START, TO, BEND, soon = WHERE[where]
    t0, rng = time.time(), np.random.default_rng(seed)
    lap = pickle.load(open(d.NOTES, 'rb'))
    old = pickle.load(open(d.D + sys.argv[8] + '.pkl', 'rb')) if len(sys.argv) > 8 else {}
    b = bend(where, (most, least, still, float(np.interp(TO, lap['at'], lap['X'][0])) if soon else 99.), old.get('start'), old.get('seconds'), BRAKING)
    Z, K = none(b)
    U = b.U
    if len(sys.argv) > 8:                    # from another drift, its hand brake too
        U, b.way_in = old['U'], np.array(old.get('way_in', np.zeros(7)), float)
    b.set(0.); way = U, b.run((U, Z, K))[1], K
    if len(sys.argv) > 8:
        way = d.firm(b, way)                 # a slide cannot be held without an answer to every small thing
    tell(name + ' notes', b, way)
    for part in (.6, .8, .9, 1.) if len(sys.argv) < 9 or most > 8 else (1.,):      # a little further each time
        b.front_least, b.front = least * part, max(most, d.FRONT); b.set(rear * part)
        J, way = settle(b, way, 12)
    b.front = most; b.set(rear); J, way = settle(b, way, 20)

    def keep():
        tell('%s %3.0f s' % (name, time.time() - t0), b, way)
        pickle.dump(dict(J=J, U=way[0], least=rear, begins=BEND[0], way_in=b.way_in, braking=b.braking, start=b.start, seconds=len(b.U) / 120, bends=b.bends, to=TO,
                         four=(b.front, b.front_least, b.still, b.end_mps)), open(d.D + name + '.pkl', 'wb'))
    keep()
    while time.time() - t0 < seconds:            # shaken, as in better_way.py
        L = b.run(way)[3]
        at = np.arange(b.start, L[-1, 1] - 3, 1.)
        V, B, Y = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
        what, s, bump = rng.integers(4), rng.uniform(BEND[0] - 32, BEND[1] + 6), lambda wide: np.exp(-((at - s) / wide) ** 2)
        if what in (0, 3):
            Y = np.clip(Y + rng.normal() * 1.2 * bump(rng.uniform(10, 30)), -3.3, 3.3)
        if what in (1, 3):
            V = V * (1 + rng.normal() * .05 * bump(rng.uniform(10, 30)))
        if what in (2, 3):
            B = B + rng.normal() * .08 * bump(rng.uniform(8, 25))
        hold = d.firm(b, way)
        b.follow(at, np.array([V, B, B, Y]), rng.choice([.7, 1.5, 3.])); b.set(rear)
        new = b.better(hold, 4); r = b.run(new)
        b.pull = 0.; b.set(rear)
        if not r[5]:
            J_, w = settle(b, (r[2], r[1], new[2]), 9)
            if J_ < J - 1e-3:
                J, way = J_, w; keep()
