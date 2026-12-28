"""Who steers, the hands or the foot? In the middle of the bend one of them does a little more for a moment, nobody corrects: how far does the
path of the car turn from what it would have been, and where is it a second later? who_steers.py NAME..."""
import pickle, sys
import numpy as np
import drift as d, four as f

HOLD, LOOK = .4, (.5, 1.)                    # s: how long it is held, when it is looked at
WHAT = (('wheel 2 deg further in', 0, np.radians(2)), ('wheel 2 deg back', 0, -np.radians(2)), ('foot: .2 more gas', 1, .2), ('foot: .2 less gas', 1, -.2))

for name in sys.argv[1:]:
    old = pickle.load(open(d.D + name + '.pkl', 'rb'))
    A, B = old['bends'][0]
    b = f.bend(next(k for k, w in f.WHERE.items() if w[1] == old['to']), old['four'], old['start'], old['seconds'], old.get('braking', 9.)); b.way_in = np.array(old['way_in'], float); b.set(old['least'])
    U, (_, K) = old['U'], f.none(b)
    _, Z, _, L, _, _ = b.run((U, *f.none(b)))
    side = np.sign(np.interp(B, 2. * np.arange(len(b.r.h)), b.r.h) - np.interp(A, 2. * np.arange(len(b.r.h)), b.r.h))
    go = lambda z: np.degrees(z[:, 2] + np.arctan2(z[:, 4], z[:, 3])) * side      # where it is going; + is further into the bend
    print(name)
    for what, i, much in WHAT:
        out = []
        for at in A + (B - A) * np.array([.12, .3, .5]):
            k = int((L[:, 1] < at).sum()); V = U.copy(); V[k:k + int(HOLD * 120), i] += much * (side if i == 0 else 1)
            Q = b.run((V, *f.none(b)))[1]
            out.append([go(Q)[k + int(s * 120)] - go(Z)[k + int(s * 120)] for s in LOOK] + [np.degrees(Q[k + int(LOOK[0] * 120), 5] - Z[k + int(LOOK[0] * 120), 5]) * side])
        out = np.array(out)
        print('  %-24s path after %.1f s %s deg, after %.0f s %s deg | nose %s deg/s' % (what, LOOK[0], ' '.join('%5.1f' % x for x in out[:, 0]), LOOK[1], ' '.join('%5.1f' % x for x in out[:, 1]), ' '.join('%5.0f' % x for x in out[:, 2])))
