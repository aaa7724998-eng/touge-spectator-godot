#!/usr/bin/env python3
"""Judges what tools/match_lab.gd printed (tools/run_match_gate.sh): is everybody clean alone, are the races close, and does the right one win on each road?"""
import collections, sys

solo, duels, errors = [], [], []
for f in sys.argv[1:]:
    for l in open(f):
        w = l.split()
        if l.startswith('SOLO'):
            solo.append(dict(road=w[1], who=w[2], s=float(w[3]), hits=int(l.split('barrier ')[1].split()[0]), spins=int(l.split('spins ')[1].split(',')[0]), note=l.strip()))
        elif l.startswith('MATCH'):
            duels.append(dict(road=w[1], a=w[2], b=w[3], won=w[5], gap=float(w[6]), passes=int(w[7]), close=float(w[8]), beside=float(w[9]), knocks=int(w[10]), hardest=float(w[11]), walls=int(w[12]) + int(w[13]), spins=int(w[14]) + int(w[15]), t=float(w[17])))
        elif 'ERROR' in l:
            errors.append(f + ': ' + l.strip())
failed = 0


def say(ok, words):
    global failed
    failed += not ok
    print('PASS' if ok else 'FAIL', words)


if solo:
    by = collections.defaultdict(list)
    for x in solo: by[x['road']].append(x)
    for road, X in sorted(by.items()):
        X.sort(key=lambda x: x['s'])
        print('%-13s' % road, '  '.join('%s %.1f' % (x['who'], x['s']) for x in X))
    bad = [x['note'] for x in solo if x['hits'] or x['spins']]
    say(not bad, 'alone nobody touches a barrier or spins (%d drives)' % len(solo))
    for b in bad: print('    ', b)
if duels:
    n = len(duels)
    for key in ('road', 'driver'):
        won, ran = collections.Counter(), collections.Counter()
        for x in duels:
            for who in (x['a'], x['b']):
                k = who if key == 'driver' else (x['road'], who)
                ran[k] += 1; won[k] += x['won'] == who
        if key == 'driver':
            print('won:', '  '.join('%s %d/%d' % (k, won[k], ran[k]) for k in sorted(ran, key=lambda k: -won[k] / ran[k])))
        else:
            for road in sorted({k[0] for k in ran}):
                R = [x for x in duels if x['road'] == road]
                print('%-13s %2d races, gap %4.0f m, %3.0f s close, %3.0f s side by side, %.1f passes | ' % (road, len(R), sorted(x['gap'] for x in R)[len(R) // 2], sum(x['close'] for x in R) / len(R), sum(x['beside'] for x in R) / len(R), sum(x['passes'] for x in R) / len(R)),
                      ' '.join('%s %d/%d' % (k[1], won[k], ran[k]) for k in sorted((k for k in ran if k[0] == road), key=lambda k: (-won[k] / ran[k], -ran[k]))))
    mean = lambda k: sum(x[k] for x in duels) / n
    print('%d races: %.0f s close, %.0f s side by side, %.1f passes, %.1f knocks, %.2f spins, %.1f ticks hard at a barrier; the one behind at the start won %d%%' % (n, mean('close'), mean('beside'), mean('passes'), mean('knocks'), mean('spins'), mean('walls'), 100 * sum(x['won'] == x['b'] for x in duels) / n))
    say(all(x['t'] < 600 for x in duels), 'every race ends')
    say(mean('spins') < .5, 'spins are rare')
    say(mean('close') > 40, 'they fight')
    say(sum(x['gap'] < 40 for x in duels) > .4 * n, 'the finish is open: %d%% within 40 m' % (100 * sum(x['gap'] < 40 for x in duels) / n))
for e in errors[:5]: print(e)
say(not errors, 'no errors')
sys.exit(1 if failed else 0)
