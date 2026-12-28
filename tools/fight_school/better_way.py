"""A drift that drift.py cannot make any quicker is only the best nearby. This changes line, speed, tail and timing of it a little, at random, lets it
settle again and keeps what is quicker. Run a few at once with other seeds: only when they end at the same time is there reason to believe it.
better_way.py FROM NAME SEED SECONDS [START]   data/drift/FROM.pkl -> data/drift/NAME.pkl; START: where the car leaves the notes (620: free to choose
its side of the road before the brakes; from 660 on it was too late for that, and it cost half a second)
better_way.py way_in_brake try 1 60"""
import pickle, sys, time
import numpy as np, drift as d

ROOM = 3.4, 3.9                      # metres to either side of the middle that a new line may use


def earlier(b, old):
    """the drift that begins further down the road, with the notes in front of it"""
    c, T = d.Bend(old.get('start', d.FROM), old.get('seconds', d.SECONDS)), len(b.U)
    c.way_in = np.array(old.get('way_in', np.zeros(7)), float); c.set(old['least'], old.get('begins', d.A))
    n = len(c.U); none = lambda k: (np.zeros((k + 1, d.N)), np.zeros((k, d.M, d.N)))
    far = d.firm(c, (old['U'], c.run((old['U'], *none(n)))[1], none(n)[1]))
    r = b.run((b.U, *none(T)))
    near = d.firm(b, (b.U, r[1], none(T)[1]))
    k = int(np.argmin(np.hypot(*(r[1][:, :2] - far[1][0, :2]).T))); m = T - k; pad = max(m - n, 0)
    return (np.vstack([b.U[:k], far[0][:m], np.repeat(far[0][-1:], pad, 0)]),
            np.vstack([r[1][:k], far[1][:m + 1], np.repeat(far[1][-1:], T + 1, 0)])[:T + 1],
            np.vstack([near[2][:k], far[2][:m], np.zeros((pad, d.M, d.N))]))


def settle(b, way, seconds):
    way = b.better(way, seconds)
    J, Z, U, L, _, lost = b.run(way)
    return 1e9 if lost else J, (U, Z, way[2]), L


if __name__ == '__main__':
    old, name, rng, total = pickle.load(open(d.D + sys.argv[1] + '.pkl', 'rb')), sys.argv[2], np.random.default_rng(int(sys.argv[3])), float(sys.argv[4])
    start = float(sys.argv[5]) if len(sys.argv) > 5 else old.get('start', d.FROM)
    b = d.Bend(start, old.get('seconds', d.SECONDS) if start == old.get('start', d.FROM) else 9.95)
    begins, t0 = old.get('begins', d.A), time.time()

    def use(v, pull=0.):
        b.pull = pull; b.way_in = np.array(v, float); b.set(old['least'], begins)

    v = np.array(old.get('way_in', np.zeros(7)), float)
    use(v)
    J, way, L = settle(b, d.firm(b, earlier(b, old)), 14)
    d.tell('first %.3f' % J, L)
    while time.time() - t0 < total:
        at = np.arange(start, L[-1, 1] - 4, 1.)
        V, B, Y = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
        what, s, bump = rng.integers(3), rng.uniform(d.FROM, 765), lambda wide: np.exp(-((at - s) / wide) ** 2)
        if what != 1:
            Y = Y + rng.normal() * 1.4 * bump(rng.uniform(10, 28))
        if what != 0:
            V = V * (1 + rng.normal() * .06 * bump(rng.uniform(8, 25)))
        if what == 2:
            B = B + rng.normal() * .05 * bump(rng.uniform(6, 16))
        new = v.copy()
        if v[6] and rng.random() < .5:          # the swing to the other side somewhere else
            new[4:6] += rng.normal() * 5
        if v[3] and rng.random() < .5:          # the hand brake somewhere else, or harder
            new[1:3] += 2 * rng.integers(-2, 3); new[3] = np.clip(new[3] + rng.normal() * .1, .2, .8)
        hold = d.firm(b, way)
        b.follow(at, np.array([V, B, B, np.clip(Y, -ROOM[0], ROOM[1])]), rng.choice([.7, 1.5, 3.]))
        use(new, b.pull)
        r = b.run(hold)
        if not r[5]:
            w = b.better((r[2], r[1], hold[2]), 6); r = b.run(w)
        if r[5]:
            use(v); continue
        use(new)
        J2, way2, L2 = settle(b, d.firm(b, (r[2], r[1], w[2])), 9)
        if J2 < J - 1e-3:
            J, way, L, v = J2, way2, L2, new
            d.tell('%4.0f s %.3f' % (time.time() - t0, J), L)
            pickle.dump(dict(U=way[0], least=old['least'], begins=begins, way_in=v, start=start, seconds=len(b.U) / 120), open(d.D + name + '.pkl', 'wb'))
        use(v)
