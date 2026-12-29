"""What a driver knows about their ways down a road, for the game: resources/notes/ROAD_CAR_ways.tres (tools/person.py works it out).
python3 tools/export_person.py ae86|r32    also writes tests/real_person_CAR.txt: one plan and how it goes, for tests/real_car_test.tscn"""
import os, sys
import numpy as np
import export_notes, fight, person

HERE = os.path.dirname(os.path.abspath(__file__))
SEED = dict(ae86=17, r32=2)               # a drive with mistakes in it
ORDER = dict(ae86=('grip', 'fast', 'hold', 'four'), r32=('grip', 'power'))

if __name__ == '__main__':
    who = sys.argv[1]
    name = next(n for n, p in person.PEOPLE.items() if p['who'] == who)
    P, F = fight.practised(name); names = ORDER[who]
    base = 'res://resources/notes/irohazaka_dh_%s' % who
    files = [base + ('' if n == 'grip' else '_way_' + n) + '_worn.tres' for n in names]
    for n, f in zip(names, files):
        export_notes.write(f.replace('res:/', HERE + '/..'), 'irohazaka_dh', who, P.drives[n], P.drives[n].run(standing=True)[-1, 0])
    lanes = [base + '_%s_worn.tres' % n for n in person.LANES]
    for n, f in zip(person.LANES, lanes):          # and the two halves of the road, for a fight
        export_notes.write(f.replace('res:/', HERE + '/..'), 'irohazaka_dh', who, P.lanes[n], P.lanes[n].run(standing=True)[-1, 0])
    bend = P.road.get('curv', P.first + 2 * np.arange(len(P.drives['grip'].N)))
    full = lambda a: ', '.join('%.6g' % x for x in np.asarray(a, float).ravel())
    unfit = [x for k, a, b in F['unfit'] for x in (k, names.index(a), names.index(b))]
    text = '[gd_resource type="Resource" script_class="PractisedWays" load_steps=%d format=3]\n\n' % (len(names) + 5)
    text += '[ext_resource type="Script" path="res://src/ai/practised_ways.gd" id="1"]\n[ext_resource type="Script" path="res://resources/schemas/road_notes.gd" id="2"]\n'
    text += ''.join('[ext_resource type="Resource" path="%s" id="n%d"]\n' % (f, i) for i, f in enumerate(files + lanes))
    text += '\n[resource]\nscript = ExtResource("1")\nnames = PackedStringArray(%s)\nnotes = Array[ExtResource("2")]([%s])\n' % (
        ', '.join('"%s"' % n for n in names), ', '.join('ExtResource("n%d")' % i for i in range(len(names))))
    text += 'cuts = PackedFloat64Array(%s)\nbends = PackedFloat64Array(%s)\ncosts = PackedFloat64Array(%s)\nrisk = PackedFloat64Array(%s)\nunfit = PackedInt32Array(%s)\n' % (
        full(F['cuts']), full(F['bends']), full([F['costs'][n] for n in names]), full([F['risk'][n] for n in names]), ', '.join(map(str, unfit)))
    text += 'right = ExtResource("n%d")\nleft = ExtResource("n%d")\n' % (len(names), len(names) + 1)
    text += 'bend_sides = PackedInt32Array(%s)\ncrossings = PackedInt32Array(%s)\n' % (', '.join(map(str, np.where(abs(bend) > fight.BEND, np.sign(bend), 0).astype(int))), ', '.join(map(str, P.crossings.ravel())))
    out = '%s/../resources/notes/irohazaka_dh_%s_ways.tres' % (HERE, who)
    open(out, 'w').write(text)
    todo = person.plan(name, F, np.random.default_rng(SEED[who]))
    D, o = person.drive(P, F, todo)
    with open('%s/../tests/real_person_%s.txt' % (HERE, who), 'w') as f:
        for way, *wrong in todo:
            f.write('%d,%s\n' % (names.index(way), ','.join(repr(float(x)) for x in wrong)))
        for q in o[59::60]:
            f.write(','.join('%.8g' % x for x in (q[0], q[1], q[2], q[5], q[27])) + '\n')
    print(out, 'finish %.2f s, ticks at the barrier %d, by themselves %.1f s' % (np.interp(5093, o[:, 1], o[:, 0]), (o[:, 20] > 0).sum(), (o[:, 27] > 0).sum() / 120))
