"""Nobody makes a mistake: does every bend hold? A person mixes the ways, so tires, brakes and the way a car arrives are never quite those a way was practised
with. A slide that is lost although nobody did anything wrong is badly practised, not a slip.
sure.py PERSON FROM COUNT [effort...]     plays plans with all errors at zero -> every place where the notes were lost, and how often each way was tried there
sure.py PERSON FROM COUNT behind NAME      the same with NAME chasing them (behind) or being chased (ahead): neither makes a mistake"""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import person, pressure


def lost(o, facts):
    """(bend, metre) wherever the notes were lost"""
    at = o[1:, 1][np.diff(o[:, 27]) > 0]
    return [(max(int(np.searchsorted(facts['cuts'], s, 'right')) - 1, 0), int(s)) for s in at]


def once(P, F, name, seed, effort=1.):
    """one drive of theirs without any error -> choices, where it was lost, the drive"""
    todo = [(x[0], 0., 0., 0.) for x in person.plan(name, F, np.random.default_rng(seed))]
    D = P.drive(F['cuts'], [x[0] for x in todo])
    D.J, D.mind, D.effort = person.lay_out(D, F, todo), np.array([1., 0, 0, 1., 1., 1., 1.]), effort
    o = D.run(standing=True)
    return [x[0] for x in todo], lost(o, F), o


if __name__ == '__main__':
    name, a, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    P, F = pressure.practised(name)
    if len(sys.argv) > 5 and sys.argv[4] in ('behind', 'ahead'):
        chased, other = sys.argv[4] == 'behind', sys.argv[5]
        Ps, choose = {name: (P, F), other: pressure.practised(other)}, person.decide
        person.decide = lambda *a: (choose(*a[:-1], False)[0], 0., 0., 0.)          # nor does it get too much for them
        for seed in range(a, a + n):
            for x in pressure.chase(*((name, other) if chased else (other, name)), Ps, seed):
                ways = [y[0] for y in x.todo]
                print('DRIVE %d %s %s | %s' % (seed, x.name, ' '.join(ways), ' '.join('%d:%s:%d' % (k, ways[k], s) for k, s in lost(x.out, x.F))), flush=True)
        sys.exit()
    for effort in [float(x) for x in sys.argv[4:]] or [1.]:
        for seed in range(a, a + n):
            ways, where, o = once(P, F, name, seed, effort)
            print('DRIVE %d %.2f %s | %s' % (seed, effort, ' '.join(ways), ' '.join('%d:%s:%d' % (k, ways[k], s) for k, s in where)), flush=True)
