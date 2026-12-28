"""Another way into the bend of drift.py, in steps the car survives: from the drift that is there to the one that is wanted, a little at a time.
way_in.py FROM NAME SECONDS "begins, no gas before, hand brake from, to, how hard, tail to the other side from, to, how far (rad)"
way_in.py way_in_hand try 60 "709, 720, 704, 708, .3, 0, 0, 0"    -> data/drift/try.pkl"""
import pickle, sys, time
import numpy as np, drift as d

if __name__ == '__main__':
    old, name, seconds = pickle.load(open(d.D + sys.argv[1] + '.pkl', 'rb')), sys.argv[2], float(sys.argv[3])
    a, c = np.r_[old.get('begins', d.A), old.get('way_in', np.zeros(7))], np.array([float(x) for x in sys.argv[4].split(',')])
    a[2:4] = c[2:4] if a[4] == 0 else a[2:4]            # where nothing is pulled the place does not matter: do not walk there
    a[5:7] = c[5:7] if a[7] == 0 else a[5:7]
    b, at, step, t0 = d.Bend(), 0., .1, time.time()

    def put(q):
        v = a + q * (c - a)
        b.way_in = v[1:]
        b.set(old['least'], v[0])

    put(0.)
    T = len(old['U'])
    way = old['U'], np.zeros((T + 1, d.N)), np.zeros((T, d.M, d.N))
    way = d.firm(b, (way[0], b.run(way)[1], way[2]))
    while at < 1 and step > .004 and time.time() - t0 < seconds:
        q, hold = min(at + step, 1.), d.firm(b, way)
        put(q)
        J, Z, U, _, _, lost = b.run(hold)
        if not lost and J < 200:
            new = b.better((U, Z, hold[2]), 7 if q < 1 else 25)
            lost = b.run(new)[5]
        if lost or J >= 200:
            put(at); step /= 2
            continue
        way, at, step = new, q, step * 1.4
        d.tell('%.2f of the way' % at, b.run(way)[3])
    pickle.dump(dict(U=b.run(way)[2], least=old['least'], begins=b.want[1], way_in=b.way_in), open(d.D + name + '.pkl', 'wb'))
    print('there' if at == 1 else 'stuck at %.2f: go on from %s, or somewhere else' % (at, name))
