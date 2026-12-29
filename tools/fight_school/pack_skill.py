"""What school.py (and slides.py) found, for tools/pack_skill.tscn, which makes the resources of the game out of it: build/skill/*.json"""
import base64, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
argv, sys.argv = sys.argv, sys.argv[:1]
import numpy as np
import by_eye as eye, cars, drive as dr, notes, school, test_car as tc, wear
ROOT = os.path.dirname(os.path.abspath(__file__)) + '/../../build/skill/'


def main():
    os.makedirs(ROOT, exist_ok=True)
    b64 = lambda a: base64.b64encode(np.asarray(np.round(a), dtype='<i2').tobytes()).decode()
    who = {c: dr.who(c) for c in cars.FILES}
    out, pulls = {}, {}
    for c, (m, e) in who.items():
        watts = max(e['torque'] * np.interp(x, *e['curve']) * (e['idle'] + x * (e['red'] - e['idle'])) * np.pi / 30 for x in np.linspace(.3, 1, 30))
        f = m.get('driven_front', 0)
        share = .95 if 0 < f < 1 or m.get('front_nm', 0) else .95 * (m['front_weight'] - .08) if f == 1 else .95 * (1.12 - m['front_weight'])
        pulls[c] = [.82 * watts / m['mass'], eye.G * share, .6 * m.get('drag', .42) / m['mass']]
        p, g, curve = tc.numbers(wear.tires_out(dict(m), c), dict(e, shift=1e5))
        out[cars.FILES[c]] = dict(car=p.tolist(), gears=g.tolist(), curve_x=curve[0].tolist(), curve_y=curve[1].tolist(), pulls=pulls[c])
    json.dump(out, open(ROOT + 'cars.json', 'w'))
    for road in school.ROADS:
        r = dr.Road(road, 0., 1e6); H = np.load(school.HERE + road + '_half.npz'); n = len(r.curv)
        J = dict(track=road[:-3], direction=int(road.endswith('_uh')), count=n, holds=school.SLICK.get(road[:-3], 1.), halves=b64(np.r_[H['right'], H['left']] * 5000.), cars={}, slides={}, laps={})
        for c, (m, e) in who.items():
            f = school.HERE + '%s_%s.npz' % (road, c)
            if not os.path.exists(f):
                continue
            q = np.load(f); y, grip = q['y'].astype(float), q['grip'].astype(float)
            v, k = np.zeros(n), np.zeros(n)
            eye.profile(y, r.curv, r.slope, grip * J['holds'], np.array(pulls[c]), 0, n, 3., v, k)
            gear, _ = notes.pick(dict(engine=e, model=m), v[14:], True)
            slide = grip.copy()
            s = os.environ.get('SLIDES', school.HERE) + '%s_%s_slides.npz' % (road, c)
            if os.path.exists(s):
                S = np.load(s); slide = S['grip'].astype(float); J['slides'][cars.FILES[c]] = np.round(S['slides'].ravel(), 4).tolist()
            J['cars'][cars.FILES[c]] = b64(np.round(np.c_[y * 5000, grip * 1000, np.minimum(q['foot'] * 100, 32000), np.r_[np.zeros(14), gear], slide * 1000]))
            J['laps'][cars.FILES[c]] = float(q['T'][0])
        json.dump(J, open(ROOT + road + '.json', 'w'))
        print(road, len(J['cars']), 'cars', len(J['slides']), 'with slides')


main()
