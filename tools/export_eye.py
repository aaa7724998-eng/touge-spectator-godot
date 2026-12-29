"""A road driven by eye (fight_school/four_road.py) for the game (EyeDriver): export_eye.py ROAD CAR   -> resources/notes/ROAD_CAR_eye_four.tres, tests/real_drive_eye_four.txt"""
import os, pickle, sys, types
import numpy as np
import drive as dr, export_notes as ex

HERE = os.path.dirname(os.path.abspath(__file__))
name, car = sys.argv[1:3]
d = pickle.load(open(HERE + '/fight_school/data/skill/%s_%s_four.pkl' % (name, car), 'rb'))
L, o = d['L'], d['o']
N = np.zeros((len(L) - 14, 13))                       # notes begin at 28 m, a row every 2 m
N[:, 0], N[:, 2], N[:, 3], N[:, 4], N[:, 9] = L[14:, 3], L[14:, 2], L[14:, 0], L[14:, 1], L[14:, 4]
m, e = dr.who(car)
import test_car as tc
p, g, c = tc.numbers(m, dict(e, shift=1e5))       # the hands shift, as in by_eye.py
D = types.SimpleNamespace(car=(p, g, c), first=28., N=N, K=np.zeros((0, 10)), used=None)
length = dr.Road(name, 0., 1e6).length
out = HERE + '/../resources/notes/%s_%s_eye_four.tres' % (name, car)
ex.write(out, name, car, D, float(np.interp(length - 45, o[:, 1], o[:, 0])))
open(out, 'a').write('slides = PackedFloat32Array(%s)\n' % ex.pack(d['B']))
q = o[59::60]; q = q[q[:, 1] < length - 47]
np.savetxt(HERE + '/../tests/real_drive_eye_four.txt', np.c_[q[:, :3], q[:, 3], 0 * q[:, 0], q[:, 14], 0 * q[:, 0]], fmt='%.8g', delimiter=',', header='time,metres,speed,angle,turning,right,direction', comments='')
