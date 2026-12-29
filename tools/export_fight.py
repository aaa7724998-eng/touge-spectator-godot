"""One fight of tools/fight.py for tests/real_car_test.tscn: tests/real_fight.txt. The choices of both, what each did about the other one, then every half
second where they are, and m/s they held back. They shut the door before every bend here: no dice.
export_fight.py SEED"""
import sys
import numpy as np
import fight, person
from export_person import ORDER, HERE

FRONT, REAR = 'fujiwara', 'nakazato'

if __name__ == '__main__':
    fight.GUARDS = {n: 2. for n in fight.GUARDS}
    A, B = pair = fight.chase(FRONT, REAR, {n: fight.practised(n) for n in (FRONT, REAR)}, int(sys.argv[1]))
    with open(HERE + '/../tests/real_fight.txt', 'w') as f:
        for a in pair:
            names = ORDER[person.PEOPLE[a.name]['who']]
            for way, *wrong in a.chose:
                f.write('%d,%s\n' % (names.index(way), ','.join(repr(float(x)) for x in wrong)))
        for a in pair:
            f.write(';'.join('%d:%d:%s' % (m, s, w) for _, m, s, w in a.took) + '\n')
        f.write('%.3f\n' % (A.knocked[0][0] if A.knocked else 999))
        for p, q in zip(A.out[59::60], B.out[59::60]):
            f.write(','.join('%.8g' % x for o in (p, q) for x in (o[1], o[5], o[2], o[-2])) + '\n')
    print(fight.story(A, B), A.took[:6], B.took[:6])
