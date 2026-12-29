"""The fastest four-wheel drift there is (fight_school/limit.py) for the game: export_limit.py ROAD [WAY]
-> resources/notes/ROAD_ae86_limit_shown.tres (as it was reckoned out, ReplayDriver) and ROAD_ae86_limit_WAY.tres (really driven by the notes, NoteDriver), tests/real_drive_limit_WAY.txt.
Shown is always `four`, the limit itself; driven is WAY (`real`: the same lap with the front tires never past their best, then practised, fight_school/settle.py)."""
import os, pickle, sys
import numpy as np
name, way = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else 'real'; sys.argv = sys.argv[:1]
import best_lap as bl, drive as dr, export_notes as ex, follow as fo
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + '/fight_school')
import notes as nt, settle

HERE = os.path.dirname(os.path.abspath(__file__)) + '/'


if __name__ == '__main__':
    m, e = dr.who('ae86'); r = dr.Road(name, 0., 1e6)
    lap, best = [pickle.load(open(nt.D + '%s_limit_%s.pkl' % (name, w), 'rb')) for w in (way, 'four')]
    X, U = best['X'], best['U']
    shown = np.vstack([best['t'], U[4:8], bl.fills(dict(nt.ask(name, best['at']), soften=False), best), X[5:9], U[8:10]]).T
    D = fo.Drive(best, r, m, e); D.K = np.zeros((0, 10))
    out = HERE + '../resources/notes/%s_ae86_limit_%s.tres'
    ex.write(out % (name, 'shown'), name, 'ae86', D, float(np.interp(r.length - 45, best['at'], best['t'])))
    open(out % (name, 'shown'), 'a').write('shown = PackedFloat32Array(%s)\n' % ex.pack(shown))
    D = fo.Drive(lap, r, m, e); D.learn()
    o = settle.settle(D); ex.tell(D, o)
    ex.write(out % (name, way), name, 'ae86', D, float(np.interp(r.length - 45, lap['at'], lap['t'])))
    np.savetxt(HERE + '../tests/real_drive_limit_%s.txt' % way, o[59::60, :7], fmt='%.8g', delimiter=',', header='time,metres,speed,angle,turning,right,direction', comments='')
