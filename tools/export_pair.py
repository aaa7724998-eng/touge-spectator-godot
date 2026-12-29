"""One chase of tools/pressure.py for tests/real_car_test.tscn: tests/real_pair.txt. The choices of both, then every half second where they are, how
tense and how much of the grip they use."""
import os, sys
import numpy as np
import pressure
from export_person import ORDER, HERE
import person

FRONT, REAR, SEED = 'fujiwara', 'nakazato', 4      # Takumi in front, nobody slips

if __name__ == '__main__':
    pair = pressure.chase(FRONT, REAR, {n: pressure.practised(n) for n in (FRONT, REAR)}, SEED)
    with open(HERE + '/../tests/real_pair.txt', 'w') as f:
        for a in pair:
            names = ORDER[person.PEOPLE[a.name]['who']]
            for way, *wrong in a.todo:
                f.write('%d,%s\n' % (names.index(way), ','.join(repr(float(x)) for x in wrong)))
        f.write(','.join('%.8g' % np.interp(5093, a.out[:, 1], a.out[:, 0]) for a in pair) + '\n')
        n = pair[0].out.shape[1]
        for p, q in zip(pair[0].out[59::60], pair[1].out[59::60]):
            f.write(','.join('%.8g' % x for o in (p, q) for x in (o[1], o[5], o[n - 4], o[n - 3])) + '\n')
    for a in pair:
        print(a.name, 'line after %.2f s' % np.interp(5093, a.out[:, 1], a.out[:, 0]), 'saves', int((np.diff(a.out[:, 27]) > 0).sum()), 'broke at', a.broke)
