"""The GT-R alone (../gtr.py). From the factory against the road tests; Nakazato's; and what CAR wrote in 1990:
on tight bends a basic understeerer; foot down: the tail starts to go, then the front wheels get some and pull it straight, foot still down."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from concurrent.futures import ProcessPoolExecutor as Pool
import numpy as np, car, gtr, test_car as tc
WHO = {'ae86': (car, False), 'stock': (gtr, True), 'nakazato': (gtr, False), 'rear only': (gtr, False)}


def new(who, kmh, gear, people=60.):
    k, factory = WHO[who]; m = k.put_on({}, people)
    if who == 'rear only': m['front_nm'] = 0.
    return tc.Car(m, k.engine(factory), kmh, gear)


def launch(j):
    who, people, revs, slip = j; c = new(who, .4, 1, people); c.z[32:34] = 1; c.z[31] = 1000; c.z[49] = 0; free = True; o = []
    while c.t < 40:
        if free and c.z[31] >= revs: free = False; c.z[30] = 0.; c.z[0] = 0.
        w, v = c.z[8:10].mean(), c.v; gas = 1. if free or v > 25 else min(max(1 - (w - v - max(slip * v, 1.2)) * .6, 0), 1)
        c.step(0, gas, 0, 0, 1. if free else 0., 2.)
        if not free and c.n % 20 == 0: o.append((c.t, c.z[0], c.v, c.z[48]))
    o = np.array(o); at = lambda s: float(np.interp(s / 3.6, o[:, 2], o[:, 0])); q = float(np.interp(402.3, o[:, 1], o[:, 0]))
    return at(60), at(100), at(160), q, float(np.interp(q, o[:, 0], o[:, 2])) * 3.6, o[-1, 2] * 3.6, revs, slip


def stop(j):
    who, p = j; c = new(who, 100, 4); lock = [9.] * 4
    while c.v > .2 and c.t < 9:
        c.step(0, 0, p, 0, 1., 2.)
        if c.v > 4: lock = np.minimum(lock, c.z[6:10] / c.v)
    return p, c.z[0], np.array(lock)


def circle(who, R=30.):
    c = new(who, 40, 2); st = .08; o = []
    while c.t < 60:
        v = c.v; want = 40 / 3.6 + c.t * .12; k = c.z[5] / max(v, 1); st = min(max(st + tc.DT * (1 / R - k) * 6, 0), .55)
        c.step(st, min(max((want - v) * 1.5 + .12, 0), 1), 0, 0, 0, 2.); g = k * v * v / 9.81
        if c.n % 100 == 0: o.append((g, np.degrees(st), *c.row[16:20]))
        if (k < .8 / R and c.t > 4) or abs(np.arctan2(c.z[4], c.z[3])) > .5: break
    return who, np.array(o)


def foot_down(who, R=30., share=.84):
    """a steady bend near what it holds, then the foot all the way down; the hands do the
    same in every car: they keep the front wheels at the same angle to where these are going"""
    c = new(who, 50, 2); st, o, v0 = .09, [], np.sqrt(share * 9.0 * R)
    while c.t < 12:
        v, k = c.v, c.z[5] / max(c.v, 1); down = c.t > 7
        if not down: st = min(max(st + tc.DT * (1 / R - k) * 6, 0), .4)
        goes = np.arctan2(c.z[4] + 1.08 * c.z[5], c.z[3])
        if c.t <= 7: held = st - goes
        else: st = min(max(goes + held, st - 2.5 * tc.DT), st + 2.5 * tc.DT)      # quick hands
        c.step(st, 1. if down else min(max((v0 - v) * 1.5 + .12, 0), 1), 0, 0, 0, 2.)
        if c.n % 100 == 0 and c.t > 6.5: o.append((c.t - 7, v * 3.6, np.degrees(np.arctan2(c.z[4], c.z[3])), 1 / max(k, 1e-3), np.degrees(st), c.z[48], c.z[49], *c.row[16:20]))
        if abs(np.arctan2(c.z[4], c.z[3])) > .9: break
    return who, np.array(o)


if __name__ == '__main__':
    J = [(w, p, r, s) for w, p in (('stock', 60.), ('stock', 150.), ('nakazato', 60.)) for r in (6000, 7500) for s in (.12, .25)]
    with Pool(4) as p:
        T, B, C, F = p.map(launch, J), p.map(stop, [('nakazato', x) for x in (.6, .7, .8, .9)]), p.map(circle, WHO), p.map(foot_down, ('ae86', 'nakazato', 'rear only'))
        T = list(T)
        print('road tests, factory car: 0-60 2.2 s, 0-100 km/h 4.8 to 5.6 s, 0-160 13.8 s, 400 m 13.1 to 13.7 s at 160 km/h, 250 km/h')
        for w, q in (('stock', 60.), ('stock', 150.), ('nakazato', 60.)):
            b = min((t for t, j in zip(T, J) if j[:2] == (w, q)), key=lambda t: t[3])
            print('%-9s %3.0f kg people: 0-60 %.1f s, 0-100 %.1f s, 0-160 %.1f s, 402 m %.1f s at %.0f km/h, after 40 s %.0f km/h (clutch at %d, slip %.1f)' % (w, q, *b))
        print('stops from 100:', ' | '.join('%.0f%% %.1f m, slowest wheels %s' % (a * 100, s, l.round(2)) for a, s, l in B))
        for w, c in C:
            i = c[:, 0].argmax(); print('30 m circle %-9s most %.2f g, wheel at .3/.6 g and most %s deg, how full front %s rear %s' % (w, c[i, 0], [round(float(np.interp(g, c[:i, 0], c[:i, 1])), 1) for g in (.3, .6)] + [round(c[i, 1], 1)], c[i, 2:4].round(2), c[i, 4:6].round(2)))
        for w, o in F:
            print('foot down in a 30 m bend,', w)
            for x in o[::8]: print('   %+.1f s %3.0f km/h tail %5.1f, circle %4.0f m, wheel %5.1f, front clutch %3.0f Nm, boost %.2f, full %s' % (*x[:7], x[7:11].round(2)))
