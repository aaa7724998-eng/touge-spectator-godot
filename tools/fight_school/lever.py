"""The notes have a row every 2 m: a hand brake let go in between is let go somewhere else on the phone, and the slide is not the same one any
more. This moves it onto the rows, a little at a time so that the car is not lost, and lets go of the rest again.
lever.py METRE NAME LET_GO NEW   the hand brake is let go at LET_GO (even)"""
import pickle, sys, time
import numpy as np
import drift as d, four as f

if __name__ == '__main__':
    where, name, to, new = int(sys.argv[1]), sys.argv[2], float(sys.argv[3]), sys.argv[4]
    old = pickle.load(open(d.D + name + '.pkl', 'rb'))
    b = f.bend(where, old['four'], old['start'], old['seconds'], old.get('braking', 9.))
    was = np.array(old['way_in'], float); then = was.copy(); then[1:3] = 2 * round(was[1] / 2), to
    b.way_in = was; b.set(old['least'])
    Z, K = f.none(b); way = old['U'], b.run((old['U'], Z, K))[1], K
    f.tell(name, b, way)
    done, step = 0., .2
    while done < 1 and step > .01:
        q, hold = min(done + step, 1.), d.firm(b, way)
        b.way_in = was + (then - was) * q; b.set(old['least'])
        r = b.run(hold)
        if r[5]:
            b.way_in = was + (then - was) * done; b.set(old['least']); step /= 2; continue
        way = b.better((r[2], r[1], hold[2]), 4); done, step = q, step * 1.3
        f.tell('%.2f' % done, b, way)
    J, way = f.settle(b, way, 20)
    f.tell(new, b, way)
    pickle.dump(dict(old, J=J, U=b.run(way)[2], way_in=b.way_in), open(d.D + new + '.pkl', 'wb'))
