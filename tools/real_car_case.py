"""What the approved car does with some wild hands and feet, for the game to do again (tests/real_car_test.tscn).
Run after changing tire.py, car.py, body.py or test_car.py: python3 tools/real_car_case.py"""
import json, os
import numpy as np
import drive as dr, test_car as tc, tire, follow

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../tests/real_car_case.json")
HZ, KEEP = 120, 12


def case(name, kmh, plan):
    """plan: rows of time, steer, pedal (+ gas, - brake), hand brake, clutch; straight lines in between"""
    c = tc.Car(*dr.who(name), kmh, 1 if kmh < 5 else 3)
    c.z[40:48] = tire.WARM
    plan, out = np.array(plan, float), []
    for i in range(int(plan[-1, 0] * HZ)):
        st, pedal, hand, clutch = (np.interp(i / HZ, plan[:, 0], plan[:, j]) for j in range(1, 5))
        for _ in range(follow.SUBSTEPS):
            tc.step(c.z, np.array([st, max(pedal, 0), max(-pedal, 0), hand, clutch, 2.]), *c.p, c.grip_at, -.06, c.row, .1, follow.DT)
        if (i + 1) % KEEP == 0:
            out.append([float("%.10g" % x) for x in np.r_[c.z[:48], c.row[12:20], c.row[28], c.z[48:50]]])
    return dict(kmh=kmh, plan=plan.tolist(), states=out)


if __name__ == "__main__":
  for p, out in (('ae86', OUT), ('r32', OUT.replace('case.json', 'case_r32.json'))):
    m, e = dr.who(p)
    n, g, c = tc.numbers(m, e)
    cases = [case(p, 0, [[0, 0, .6, 0, 1], [.8, 0, 1, 0, 1], [.81, 0, 1, 0, 0], [5, 0, 1, 0, 0], [6, .05, 1, 0, 0]]),                       # off the line
             case(p, 80, [[0, 0, .3, 0, 0], [1, .08, .3, 0, 0], [2, .1, 0, 0, 0], [3, .02, 1, 0, 0], [4, -.1, 1, 0, 0], [6, 0, .5, 0, 0]]),   # bends, foot down
             case(p, 70, [[0, 0, -.6, 0, 0], [1, .15, -.3, 0, 0], [1.3, .2, 0, 1, 0], [1.6, .1, .8, 0, 0], [2.4, -.3, .9, 0, 0], [4, -.1, .6, 0, 0]]),   # hand brake, slide
             case(p, 90, [[0, 0, -1, 0, 0], [6, 0, -1, 0, 0]])]                                                                               # locked, to a stand
    json.dump(dict(p=n.tolist(), gears=g.tolist(), curve=c.tolist(), keep=KEEP, cases=cases), open(out, "w"), separators=(",", ":"))
