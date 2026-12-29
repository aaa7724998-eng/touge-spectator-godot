"""Knocks between an AE86 and a GT-R (knocks.bump) for tests/real_car_test.tscn: tests/real_bump_case.json. Both cars before and after."""
import json, os
import numpy as np
import drive as dr, knocks, test_car as tc

if __name__ == '__main__':
    cars, r, cases = [dr.who(w) for w in ('ae86', 'r32')], np.random.default_rng(1), []
    while len(cases) < 60:
        z = np.zeros((2, tc.NZ))
        z[:, 2], z[:, 3], z[:, 4], z[:, 5] = r.normal(1., .4, 2), 15 + r.normal(0, 2, 2), r.normal(0, 2, 2), r.normal(0, .5, 2)
        z[1, 0], z[1, 1] = r.uniform(-4.5, 4.5), r.uniform(-4.5, 4.5)
        before = z[:, :6].copy()
        hit = knocks.bump(z[0], cars[0][0], z[1], cars[1][0])
        if hit > 0:
            cases.append(dict(before=before.tolist(), after=z[:, :6].tolist(), hit=float(hit)))
    p = [tc.numbers(m, dict(e, shift=1e5)) for m, e in cars]
    out = os.path.dirname(os.path.abspath(__file__)) + '/../tests/real_bump_case.json'
    json.dump(dict(cars=[dict(p=a.tolist(), gears=g.tolist(), curve=c.tolist()) for a, g, c in p], cases=cases), open(out, 'w'))
    print(out, len(cases))
