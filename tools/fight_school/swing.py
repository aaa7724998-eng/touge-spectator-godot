"""Two hairpins with nothing between them (4008 and 4052 m): one swing. The tail stays out until the first is over and sweeps across for the
second in one go, thrown by the weight of the car, without the hand brake; and the brakes before the first come later.
swing.py swing STYLE NEW TAIL TAIL FROM TO HARD HARD BRAKING SEED SECONDS    from data/whole/STYLE_4008.pkl to data/whole/NEW.pkl
  tail out in the first and the second, the sweep from and to (metres), the hand brake before the first and the second (x what it was), front tires at most while braking
swing.py later OLD NEW BRAKING LEAST FRONT SEED SECONDS    goes on from it: brakes later
swing.py fresh STYLE NEW METRE TAIL TAIL FROM TO PULL_AT LET_GO_AT HARD SEED SECONDS    from the grip drive
swing.py one STYLE NEW METRE TAIL HARD SEED SECONDS    the same for a hairpin by itself
swing.py early OLD NEW LIKE TAIL SEED SECONDS    out further on the way in and back soon"""
import pickle, sys, time
import numpy as np
import drift as d, whole as w



def show(b, way):
    L = b.run(way)[3]; g = lambda s, c: np.interp(s, L[:, 1], L[:, c])
    SHOW = range(int(b.bends[0][0]) - 50, int(b.to) - 6, 6)
    print('      tail ' + ' '.join('%.0f' % np.degrees(g(s, 3)) for s in SHOW))
    print('      km/h ' + ' '.join('%.0f' % (g(s, 2) * 3.6) for s in SHOW))
    print('      dt   ' + ' '.join('%.2f' % (g(s, 0) - g(b.start + 1, 0) - np.interp(s, w.LAP['at'], w.LAP['t']) + np.interp(b.start + 1, w.LAP['at'], w.LAP['t'])) for s in SHOW), flush=True)


def keep(new, b, way, J, least):
    pickle.dump(dict(J=J, U=way[0], least=least, begins=b.bends[0][0], way_in=b.way_in, lever2=b.lever2, start=b.start, seconds=len(way[0]) / 120, bends=b.bends, to=b.to, braking=b.braking,
                     four=(b.front, b.front_least, b.still, b.end_mps), copied=1.), open(w.HERE + new + '.pkl', 'wb'))


def swing(style, new, tail1, tail2, a, z, hard1, hard2, braking, seed, seconds):
    end, rng = time.time() + seconds, np.random.default_rng(int(seed))
    least = w.STYLES[style][1]
    K = next(k for k, x in enumerate(w.BENDS) if x[0][0] == 4008)
    b, way = w.load(style, K); way = way[0], b.run(way)[1], way[2]
    print(style, 'start', b.start, 'to', b.to, 'levers', b.way_in[1:4].round(2), b.lever2.round(2))
    w.tell('was', b, way); show(b, way)
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    want = np.interp(at, [3996, 4014, a, z, 4078, 4098], np.radians([own[1][at == 3996.][0] * 57.3, -tail1, -tail1 * .8, tail2, tail2 * .7, 3.]))
    e = ((at > 3996) & (at < 4098)) * 1.
    m = [own[0], want, own[2]]
    v, l2, was = b.way_in.copy(), b.lever2.copy(), b.braking

    def use(n):
        v_, l_ = v.copy(), l2.copy(); v_[3] *= 1 + n * (hard1 - 1); l_[2] *= 1 + n * (hard2 - 1)
        w.lever(b, v_, l_); b.braking = was + n * (braking - was); b.set(least)
    way, n = w.carry(b, way, at, own, m, e, use, end - seconds * .5)
    b.set(least); J, way = w.settle(b, way, 12)
    w.tell('%s swung %.2f' % (new, n), b, way); show(b, way); keep(new, b, way, J, least)
    shake(new, b, way, J, least, end, rng)


def shake(new, b, way, J, least, end, rng):
    while time.time() < end:
        L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
        V, B, Y = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
        s, bump = rng.uniform(b.bends[0][0] - 50, b.bends[-1][1]), lambda wide: np.exp(-((at - s) / wide) ** 2)
        what = rng.integers(4)
        if what in (0, 2): Y = np.clip(Y + rng.normal() * 1.2 * bump(rng.uniform(10, 28)), -3.5, 3.5)
        if what in (1, 2): V = V * (1 + rng.normal() * .06 * bump(rng.uniform(8, 25)))
        if what in (2, 3): B = B + rng.normal() * .08 * bump(rng.uniform(6, 16))
        hold = d.firm(b, way); b.follow(at, np.array([V, B, B, Y]), rng.choice([.7, 1.5, 3.])); b.set(least)
        q = b.better(hold, 4); r = b.run(q); b.pull = 0.; b.set(least)
        if not r[5]:
            J_, q = w.settle(b, (r[2], r[1], q[2]), 8)
            if J_ < J - 1e-3:
                J, way = J_, q; keep(new, b, way, J, least)
    w.tell('%s trained' % new, b, way); show(b, way)



def later(old, new, braking, least, front, seed, seconds):
    """brakes later: the speed of the grip drive up to the first bend, a little at a time, with the front tires allowed to do more while braking"""
    import drive as dr, follow as fo
    end, rng = time.time() + seconds, np.random.default_rng(int(seed))
    b, way = open_(old); had = b.want[0], b.front, b.braking
    # driven long enough to arrive
    more = int(max(b.to + 2 - b.run(way)[3][-1, 1], 0) / 18 * 120) + 12
    way = np.vstack([way[0], np.repeat(way[0][-1:], more, 0)]), None, None
    way = way[0], b.run((way[0], *w.none(way[0])))[1], w.none(way[0])[1]
    G = fo.Drive(w.LAP, b.r, *dr.ae86()); G.learn(); g = G.run(standing=True)
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    V = np.interp(at, g[:, 1], g[:, 2]); e = 1 / (1 + np.exp((at - 4004) / 3.))

    def use(n):
        b.front, b.braking = had[1] + n * (front - had[1]), had[2] + n * (braking - had[2]); b.set(had[0] + n * (least - had[0]))
    way, n = w.carry(b, way, at, own, [V, own[1], own[2]], e, use, end - seconds * .6)
    b.set(least) if n == 1 else None
    J, way = w.settle(b, way, 12); way = w.cut(b, way); J, way = w.settle(b, way, 6)
    w.tell('%s later %.2f' % (new, n), b, way); show(b, way); keep(new, b, way, J, least if n == 1 else b.want[0])
    shake(new, b, way, J, b.want[0], end, rng)


def fresh(style, new, metre, tail1, tail2, a, z, pull_at, let_at, hard, seed, seconds):
    """from the grip drive, its line and its late brakes; only the tail is let out, a little at a time"""
    end, rng = time.time() + seconds, np.random.default_rng(int(seed))
    K = next(k for k, x in enumerate(w.BENDS) if x[0][0] == metre); (x1, y1), (x2, y2) = w.BENDS[K][0], w.BENDS[K][-1]
    two = len(w.BENDS[K]) > 1
    b, least = w.make(style, K); least = min(least, 1.3) if style == 'fast' else least
    front = b.front; b.front, b.braking = 1.15, 1.15; b.set(0.)
    way = b.U, b.run((b.U, *w.none(b.U)))[1], w.none(b.U)[1]
    w.tell('grip', b, way); show(b, way)
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    if two:
        want = -b.want[3] * np.interp(at, [x1 - 10, x1 + 4, a, z, y2 - 20, y2], np.radians([0, tail1, tail1 * .8, -tail2, -tail2 * .7, -2.]))
    else:                                    # one bend: out until A, back at Z
        want = -b.want[3] * np.interp(at, [x1 - 10, x1 + 4, a, z], np.radians([0, tail1, tail1 * .6, 1.]))
    e = ((at > x1 - 10) & (at < (y2 if two else z))) * 1.

    def use(n):
        w.lever(b, np.array([0., pull_at, let_at, hard * n, 0., 0., 0.]), np.zeros(3)); b.front = 1.15 + n * (front - 1.15); b.set(least * min(1., .3 + .7 * n))
    way, n = w.carry(b, way, at, own, [own[0], want, own[2]], e, use, end - seconds * .45)
    if n > .95:
        use(1.)
    J, way = w.settle(b, way, 10); way = w.cut(b, way); J, way = w.settle(b, way, 6)
    w.tell('%s fresh %.2f' % (new, n), b, way); show(b, way); keep(new, b, way, J, b.want[0])
    shake(new, b, way, J, b.want[0], end, rng)


def open_(name):
    o = pickle.load(open(w.HERE + name + '.pkl', 'rb'))
    b = d.Bend(o['start'], o['seconds'], o['bends'], o['to'])
    b.front, b.front_least, b.still, b.end_mps = o['four']; b.braking, b.end = o['braking'], (w.lap(b.to, 3), w.lap(b.to, 4))
    w.lever(b, np.array(o['way_in'], float), np.array(o['lever2'], float)); b.set(o['least'])
    return b, (o['U'], b.run((o['U'], *w.none(o['U'])))[1], w.none(o['U'])[1])


def one(style, new, metre, tail, hard, seed, seconds):
    """fresh, for a hairpin by itself"""
    x, y = next(k for k in w.BENDS if k[0][0] == metre)[0]
    fresh(style, new, metre, tail, 0., y - 8, y + 12, x - 14, x, hard, seed, seconds)


def early(old, new, like, tail, seed, seconds):
    """from a drive that is out all through the bend (data/whole/OLD.pkl) to one that goes out further on the way in and is back soon, as at LIKE metres in
    fast_LIKE.pkl. The tail at least so many degrees out for 9 m, or the search gives the angle away for a few hundredths"""
    end, rng = time.time() + seconds, np.random.default_rng(int(seed))
    b, way = open_(old); x, y = b.bends[0]; x, y = x - 2, y + 2
    o, u = w.load('fast', next(k for k, z in enumerate(w.BENDS) if z[0][0] == like)); M = o.run(u)[3]; by = x - like
    L = b.run(way)[3]; at = np.arange(b.start, L[-1, 1] - 3, 1.)
    own = [np.interp(at, L[:, 1], L[:, c]) for c in (2, 3, 4)]
    out = -o.want[3] * np.interp(at - by, M[:, 1], M[:, 3]); out *= max(1., np.radians(tail + 1) / out.max())
    peak = at[np.argmax(out * (abs(at - x) < 20))]
    e = ((at > x - 24) & (at < y + 8)) * 1.
    was, then = b.way_in.copy(), np.r_[0., o.way_in[1:3] + by, o.way_in[3], peak - 3, peak + 6, -np.radians(tail)]
    was[4:6], had = then[4:6], (b.want[0], b.front, b.braking)
    lie = lambda n: was + n * (then - was)

    def use(n):
        w.lever(b, lie(n), np.zeros(3)); b.front = had[1] + n * (.95 - had[1]); b.set(had[0] + n * (1.5 - had[0]))
    way, n = w.carry(b, way, at, own, [own[0], -b.want[3] * out, own[2]], e, use, end - seconds * .4)
    use(1. if n > .9 else n); way = w.on_rows(b, way, b.want[0])
    J, way = w.settle(b, way, 10); way = w.cut(b, way); J, way = w.settle(b, way, 5)
    w.tell('%s early %.2f' % (new, n), b, way); show(b, way); keep(new, b, way, J, b.want[0])
    shake(new, b, way, J, b.want[0], end, rng)


if __name__ == '__main__':
    globals()[sys.argv[1]](sys.argv[2], sys.argv[3], *map(float, sys.argv[4:]))
