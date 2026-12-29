"""Notes for the game: works out the answers to small errors (follow.py), drives them once and writes resources/notes/ROAD_CAR.tres.
python3 tools/export_notes.py fight_school/data/notes/irohazaka_dh_0.85_1.1.pkl [NAME [CAR]]   NAME: beside the others, as ROAD_CAR_NAME.tres ('-': none); CAR: ae86, r32"""
import os, pickle, sys
import numpy as np
import drive as dr, follow as fo

HERE = os.path.dirname(os.path.abspath(__file__))


def tell(D, o):
    q = o[o[:, 1] > D.first + 60]
    d = np.abs(q[:, 2:7] - q[:, 11:16])
    room = np.interp(q[:, 1], D.r.at, D.r.width) / 2 - D.m.get('half', (.82, 2.01))[0] - abs(q[:, 5]) - D.m.get('half', (.82, 2.01))[1] * abs(np.sin(q[:, 6]))
    fin = o[:, 1] >= D.r.length - fo.RUN_OFF
    print('to %.0f m, finish line after %s s (notes %.2f) | off at most (usually): %.1f (%.1f) km/h, angle %.1f (%.1f), place %.2f (%.2f) m | least room %.2f m, ticks at the barrier %d | tail most %.0f degrees' % (
        o[-1, 1], '%.2f' % o[fin][0, 0] if fin.any() else '-', D.lap['t'][-1], d[:, 0].max() * 3.6, np.median(d[:, 0]) * 3.6, np.degrees(d[:, 1].max()), np.degrees(np.median(d[:, 1])),
        d[:, 3].max(), np.median(d[:, 3]), room.min(), (q[:, 20] > 0).sum(), np.degrees(abs(q[:, 3]).max())), flush=True)


def write(out, road, who, D, planned):
    """the notes of D as a resource of the game"""
    p, g, c = D.car
    track, way = road.rsplit('_', 1)
    full = lambda a: ', '.join(repr(float(x)) for x in np.asarray(a).ravel())
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, 'w').write('''[gd_resource type="Resource" script_class="RoadNotes" load_steps=2 format=3]

[ext_resource type="Script" path="res://resources/schemas/road_notes.gd" id="1_schema"]

[resource]
script = ExtResource("1_schema")
track_id = &"%s"
direction = %d
vehicle_id = &"%s"
first_m = %r
planned_s = %.3f
car = PackedFloat64Array(%s)
gears = PackedFloat64Array(%s)
curve_x = PackedFloat64Array(%s)
curve_y = PackedFloat64Array(%s)
rows = PackedFloat32Array(%s)
answers = PackedFloat32Array(%s)
%s''' % (track, 0 if way == 'dh' else 1, dict(ae86='ae86_fr', r32='r32_awd')[who], D.first, planned, full(p), full(g), full(c[0]), full(c[1]), pack(D.N), pack(D.K),
         'used = PackedFloat32Array(%s)\n' % pack(D.used) if D.used is not None else ''))
    print(out, os.path.getsize(out) // 1024, 'kB')


def pack(a):
    return ', '.join('%.6g' % x for x in np.asarray(a).ravel())


if __name__ == '__main__':
    lap = pickle.load(open(sys.argv[1], 'rb'))
    named = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] != '-' else ''
    who = sys.argv[3] if len(sys.argv) > 3 else 'ae86'
    m, e = dr.who(who)
    D = fo.Drive(lap, dr.Road(lap['road'], 0., 1e6), m, e)
    if 'K' in lap:               # drift.py brings its own answers
        D.K = lap['K']
    else:
        D.learn()
    o = D.run(standing=True)
    tell(D, o)
    track = lap['road'].rsplit('_', 1)[0]
    write(os.path.join(HERE, '../resources/notes/%s_%s%s.tres' % (lap['road'], who, named and '_' + named)), lap['road'], who, D, lap['t'][-1])
    # the same drive for tests/real_car_test.tscn: a row every half second
    if track == 'irohazaka' and (not named or named.startswith('way_')):
        np.savetxt(os.path.join(HERE, '../tests/real_drive%s%s.txt' % ('' if who == 'ae86' else '_' + who, named and '_' + named)), o[59::60, :7], fmt='%.8g', delimiter=',', header='time,metres,speed,angle,turning,right,direction', comments='')
