#!/usr/bin/env python3
"""Judges what tools/match_lab.gd printed (tools/run_match_gate.sh): do they touch, are the races close and different, and does the right one win on each road?"""
import collections, sys

solo, duels, errors = [], [], []
for f in sys.argv[1:]:
    for l in open(f):
        w = l.split()
        if l.startswith('SOLO'): solo.append(l.strip()[5:])
        elif l.startswith('MATCH'):
            duels.append(dict(road=w[1], a=w[2], b=w[3], won=w[5], gap=float(w[6]), passes=int(w[7]), close=float(w[8]), beside=float(w[9]), room=float(w[10]), turns=float(w[11]), over=float(w[12]), t=float(w[13]), us=int(w[14]), follow=(float(w[15]), float(w[16])), moves=w[17] if len(w) > 17 else '', note=' '.join(w[1:5])))
        elif 'ERROR' in l: errors.append(f + ': ' + l.strip())
failed = 0


def say(ok, words):
    global failed
    failed += not ok
    print('PASS' if ok else 'FAIL', words)


for s in sorted(solo): print(s)
if duels:
    n = len(duels)
    won, ran = collections.Counter(), collections.Counter()
    for x in duels:
        for who in (x['a'], x['b']):
            for k in (who, (x['road'], who)): ran[k] += 1; won[k] += x['won'] == who
    mid = lambda X, k: sorted(x[k] for x in X)[len(X) // 2]
    avg = lambda X, k: sum(x[k] for x in X) / len(X)
    for road in sorted({x['road'] for x in duels}):
        R = [x for x in duels if x['road'] == road]
        print('%-13s %2d races of %3.0f s, gap %3.0f m, %3.0f s close, %3.0f s side by side, %.1f passes | ' % (road, len(R), avg(R, 't'), mid(R, 'gap'), avg(R, 'close'), avg(R, 'beside'), avg(R, 'passes')),
              ' '.join('%s %d/%d' % (k[1], won[k], ran[k]) for k in sorted((k for k in ran if k[0] == road), key=lambda k: (-won[k] / ran[k], -ran[k]))))
    people = [k for k in ran if isinstance(k, str)]
    print('won:', '  '.join('%s %d/%d' % (k, won[k], ran[k]) for k in sorted(people, key=lambda k: -won[k] / ran[k])))
    follow = collections.defaultdict(list)
    for x in duels:
        for who, m in zip((x['a'], x['b']), x['follow']):
            if m: follow[who].append(m)
    follow = {k: sum(v) / len(v) for k, v in follow.items()}
    print('follows at, m:', '  '.join('%s %.1f' % (k, follow[k]) for k in sorted(follow, key=follow.get)))
    moves = collections.defaultdict(lambda: [0, 0])
    for x in duels:
        for m in filter(None, x['moves'].split(',')):
            k, v = m.split(':'); a, b = v.split('/'); moves[k][0] += int(a); moves[k][1] += int(b)
    print('moves a race:', '  '.join('%s %.1f (%d%% work)' % (k, v[0] / n, 100 * v[1] / v[0]) for k, v in moves.items()))
    print('%d races: %.0f s close, %.0f s side by side, %.1f passes; the one behind at the start won %d%%; %d us a tick' % (n, avg(duels, 'close'), avg(duels, 'beside'), avg(duels, 'passes'), 100 * sum(x['won'] == x['b'] for x in duels) / n, mid(duels, 'us')))
    say(all(x['t'] < 600 for x in duels), 'every race ends')
    worst = min(duels, key=lambda x: x['room']); say(worst['room'] > .15, 'nobody touches anybody: %.2f m left (%s)' % (worst['room'], worst['note']))
    worst = max(duels, key=lambda x: x['over']); say(worst['over'] < 5, 'nobody is in the barrier: %.0f cm (%s)' % (worst['over'], worst['note']))
    worst = max(duels, key=lambda x: x['turns']); say(worst['turns'] < 9, 'nobody wags: %.1f rad/s2 (%s)' % (worst['turns'], worst['note']))
    say(avg(duels, 'close') > 60, 'they fight')
    say(sum(x['gap'] < 40 for x in duels) > .4 * n, 'the finish is open: %d%% within 40 m' % (100 * sum(x['gap'] < 40 for x in duels) / n))
    if n >= 150: say(all(.2 < won[k] / ran[k] < .8 for k in people), 'nobody wins or loses everywhere')
for e in errors[:5]: print(e)
say(not errors, 'no errors')
sys.exit(1 if failed else 0)
