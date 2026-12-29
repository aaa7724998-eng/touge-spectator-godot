"""All fourteen cars alone (../cars.py): off the line, brakes, a 30 m circle, foot down in it. What magazines measured is beside it, for the car as it left the factory: ours are tuned, so a little quicker."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from multiprocessing import Pool
import numpy as np, cars, drive as dr, test_car as tc
STOCK = dict(ae86='8.3 / 16.1', levin='8.3 / 16.1', na6='8.7 / 16.3', sil80='6.9 / 15.0', s15='5.9 / 14.3', fc3s='6.8 / 14.9', fd3s='5.3 / 13.9', sw20='6.0 / 14.4', eg6='7.0 / 15.1', dc2='6.2 / 14.6', evo3='5.3 / 13.9', evo4='5.0 / 13.5', gc8='4.9 / 13.4', r32='5.0 / 13.3')


def new(who, kmh, gear):
    m, e = dr.who(who); return tc.Car(m, e, kmh, gear)


def test(who):
    best = None
    for revs in (5000, 6500):
        for slip in (.10, .2):
            c = new(who, .4, 1); f = c.p[0][52]; c.z[32:34] = 1; c.z[31] = 1000; free = True; o = []
            while c.t < 30 and (free or c.z[0] < 410):
                if free and c.z[31] >= revs: free = False; c.z[30] = 0.; c.z[0] = 0.
                w, v = tc.driven(c.z, f), c.v; gas = 1. if free or v > 25 else min(max(1 - (w - v - max(slip * v, 1.2)) * .6, 0), 1)
                c.step(0, gas, 0, 0, 1. if free else 0., 2.)
                if not free and c.n % 20 == 0: o.append((c.t, c.z[0], c.v))
            o = np.array(o); r = float(np.interp(100 / 3.6, o[:, 2], o[:, 0])), float(np.interp(402, o[:, 1], o[:, 0])), o[-1, 2] * 3.6
            if best is None or r[1] < best[1]: best = r
    stop = 999.
    for p in (.6, .7, .8, .9, 1.):
        c = new(who, 100, 4)
        while c.v > .2 and c.t < 9: c.step(0, 0, p, 0, 1., 2.)
        stop = min(stop, c.z[0])
    c = new(who, 40, 2); st, o, R = .08, [], 30.
    while c.t < 50:
        v = c.v; want = 40 / 3.6 + c.t * .12; k = c.z[5] / max(v, 1); st = min(max(st + tc.DT * (1 / R - k) * 6, 0), .55)
        c.step(st, min(max((want - v) * 1.5 + .12, 0), 1), 0, 0, 0, 2.)
        if c.n % 100 == 0: o.append((k * v * v / 9.81, *c.row[16:20]))
        if (k < .8 / R and c.t > 4) or abs(np.arctan2(c.z[4], c.z[3])) > .5: break
    o = np.array(o); i = o[:, 0].argmax(); f, r = o[i, 1:3].mean(), o[i, 3:5].mean()
    return '%-6s 0-100 %.1f s, 402 m %.1f s at %.0f km/h (factory: %s) | stops in %.1f m | circle %.2f g, front %.2f rear %.2f: %s' % (who, *best, STOCK[who], stop, o[i, 0], f, r, 'pushes' if f > 1.15 * r else 'loose' if r > 1.05 * f else 'even')


if __name__ == '__main__':
    with Pool(4) as p:
        print('\n'.join(p.map(test, STOCK, 1)))
