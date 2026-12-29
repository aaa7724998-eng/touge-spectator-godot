"""The whole road by eye with a real four-wheel drift wherever it is one (four_eye.py right()), grip in the other bends.
four_road.py ROAD CAR [TRIES] [ROUNDS] [LUCK]: goes on from what is known, LUCK: other starts than last time; every round all bends at once, each as the car really arrives there now, some small mistakes included; then from the grid in one go. -> data/skill/ROAD_CAR_four.pkl"""
import glob, multiprocessing, os, pickle, sys, time
import numpy as np
import four_eye as f4

GRID = 28.


def rows(F, slides):
    """notes on the bends in the order of the road, never empty"""
    B = np.array([np.r_[b['x'], b['y'], b['side'], h] for b, h in slides]) if slides else np.zeros((0, 3 + len(f4.MEAN)))
    return np.vstack([B, np.r_[1e9, 1e9, 1., f4.MEAN]])


def drive(F, state, end, slides, launched=True, late=0.):
    E = F.E
    z = state[0].copy()
    o, s, was = f4.go(z, state[1], state[2], launched, end, E.car, E.road, E.r.slope, F.K.width, F.K.rows(), rows(F, slides), late, F.K.box)
    return o, (z, s, was)


def cut(F, bends, n, known):
    """where one bend begins and ends when it is practised by itself. If the one before is too near, both are driven, from before that one on
    -> begin, end, the rows of those before"""
    b, k, before = bends[n], n, []
    begin = b['x'] - 110.
    while k > 0 and bends[k - 1]['y'] + 26 > begin:
        k -= 1; p = bends[k]
        if p['y'] + 26 < b['x'] - 55:
            begin = p['y'] + 26; break
        if p['x'] in known:
            h = known[p['x']]; before.insert(0, np.r_[p['x'], p['y'], p['side'], h]); begin = min(begin, p['x'] - h[1] - h[5] - 12)
        # one that is driven by grip needs nothing
    end = min(b['y'] + 80., bends[n + 1]['x'] - 12. if n + 1 < len(bends) else 1e9, F.E.r.length - 40.)
    return max(begin, 60.), max(end, b['y'] + 6.), before


def one(job):
    n, seed, known, state, tries = job
    F, bends, all_known = JOB
    _, end, before = cut(F, bends, n, all_known)
    b = bends[n]; (best, _), o, j, plain = F.learn(b, tries, seed=seed, state=(*state, True), known=known, end=end, before=before)
    return n, best, _, f4.right(j, o, 0), j, o[-1, 0] - o[0, 0] - plain[-1, 0] + plain[0, 0]


def whole(F, slides, late=0., tell=True):
    z, s, was, _ = F.K.start(); E = F.E
    o, _ = drive(F, (z, s, was), E.r.length - 40, slides, False, late)
    T = np.interp(E.r.length - 45, o[:, 1], o[:, 0]) if o[-1, 1] > E.r.length - 45 else 999
    bad = {}
    for b, h in slides:
        q = (o[:, 1] > b['x'] - 110) & (o[:, 1] < b['y'] + 40)
        no = f4.right(f4.judge(o[q], np.r_[b['x'], b['y'], b['side'], h], 12.), o[q], 0) if q.any() and o[-1, 1] > b['y'] + 30 else ['never got through']
        if no:
            bad[b['x']] = no
    if tell:
        print('from the grid, feet %+.1f m: %.2f s, to %.0f m, %d of %d slides are right, deepest in the barrier %.2f%s' % (late, T, o[-1, 1], len(slides) - len(bad), len(slides), o[:, 10].max(), ''.join('\n    %.0f m: %s' % (x, ', '.join(n)) for x, n in bad.items())), flush=True)
    return o, T, bad


def score(F, slides):
    all_ = [whole(F, slides, late) for late in (0., -.7, .7)]
    return sum(w * (len(slides) - len(bad) - (30 if T > 900 else 0) - 5 * max(o[:, 10].max(), 0) - max(T - 262, 0) * (T < 900)) for w, (o, T, bad) in zip((2, 1, 1), all_)), all_[0]


def main(name, car, tries, rounds, luck=0):
    global JOB
    t0 = time.time(); F = f4.Four(name, car); E = F.E
    E.grip[:] = pickle.load(open(f4.HERE + '%s_%s_grip.pkl' % (name, car), 'rb'))['grip']; grip = E.grip.copy()
    bends = [b for b in F.K.bends if b['hair'] or b['y'] - b['x'] > 24]
    out = f4.HERE + '%s_%s_four.pkl' % (name, car)
    known = {b['x']: h for b, h in pickle.load(open(out, 'rb'))['slides'] if len(h) == len(f4.MEAN)} if os.path.exists(out) else {}        # habits of an older way are of no use

    def lay(known):
        E.grip[:] = grip
        for b in bends:
            if b['x'] in known:
                f4.set_bend(E, b, known[b['x']])
        return [(b, known[b['x']]) for b in bends if b['x'] in known]
    # how good a road is: slides that are right on time, with early and with late feet; getting lost costs a lot. Only a better one is kept
    best = -1e9
    if known:
        slides = lay(known); best = score(F, slides)[0]
    for turn in range(rounds):
        # how the car really arrives at every bend, the bends before driven as they are driven now
        while True:
            slides, states = lay(known), []
            z, s, was, _ = F.K.start(); lost = False
            for n in range(len(bends)):          # begins can go backwards where bends are close: always from the grid, it takes a moment
                begin = cut(F, bends, n, known)[0]
                o, new = drive(F, (z, s, was), begin, slides, False)
                if o[-1, 1] < begin - 1:
                    ok = [x for x in slides if x[0]['x'] - 40 < o[-1, 1]]
                    if not ok:
                        raise SystemExit('lost at %.0f m without a slide' % o[-1, 1])
                    known.pop(ok[-1][0]['x']); lost = True
                    break
                states.append(new)
            if not lost:
                break
        lay(known); JOB = F, bends, dict(known)
        jobs = [(n, 10 * (turn + luck) + k, known.get(b['x']) if k < 2 else None, states[n], tries) for n, b in enumerate(bends) for k in ((0, 1) if b['x'] in known else (2, 3))]
        with multiprocessing.get_context('fork').Pool(4) as pool:
            found = pool.map(one, jobs, chunksize=1)
        new, slow = {}, 0.
        for n, b in enumerate(bends):
            tried = [f for f in found if f[0] == n]
            good = [f for f in tried if not f[3]]
            f = min(good or tried, key=lambda f: f[1])
            if good:
                new[b['x']] = f[2]; slow += f[5]
            print('%4.0f m %s: %s %+.2f s against grip | %.0f km/h, tail %.0f, by weight %.0f, front %.2f, water %.2f' % (b['x'], 'right' if b['side'] > 0 else 'left ', 'drift' if good else 'GRIP (%s)' % ', '.join(f[3]), f[5], f[4]['kmh'], f[4]['tail'], f[4]['by_weight'], f[4]['front'], f[4]['water']), flush=True)
        known = new
        print('round %d: %d of %d bends, %+.2f s against grip | %.0f s' % (turn + 1, len(known), len(bends), slow, time.time() - t0), flush=True)
        slides = lay(known); o, T, bad = whole(F, slides)
        while T > 900:                                   # the last one before it was lost
            x = [b['x'] for b, h in slides if b['x'] - 40 < o[-1, 1]][-1]; known.pop(x)
            print('    %.0f m by grip' % x); slides = lay(known); o, T, bad = whole(F, slides)
        now, (o, T, bad) = score(F, slides)
        print('round %d scores %.1f, the best so far %.1f' % (turn + 1, now, best), flush=True)
        if now > best:
            best = now
            pickle.dump(dict(road=name, car=car, o=o, L=F.K.rows(), B=rows(F, slides), y=E.y, slides=slides, bad=bad, T=T), open(out, 'wb'))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 300, int(sys.argv[4]) if len(sys.argv) > 4 else 2, int(sys.argv[5]) if len(sys.argv) > 5 else 0)
