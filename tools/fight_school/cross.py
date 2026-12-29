"""One car alone, nobody makes a mistake, and it changes sides now and then: is it lost? Whoever cannot do that alone cannot fight.
cross.py PERSON table          practise it: from every 10 m, from each of the three lines to each other one -> data/notes/..._crossings.npy, where it can be done
cross.py PERSON FROM COUNT     -> every place where the notes were lost: which change had begun how far before"""
import multiprocessing, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import fight, follow as fo, person


class Alone(fight.Fighter):
    """goes to one side or the other at random, as in a fight: any time but in a bend"""
    def look(self, you, t):
        self.near = True
        if t > self.then and not self.bend[self.here()]:
            self.go(int(self.rng.choice([s for s in (-1, 0, 1) if s != self.side])), 'dice', t); self.then = t + self.rng.uniform(2.5, 9)
        return 0.


class Nobody:
    class D:
        s, lat, z = -1e3, 0., np.zeros(60)
    side = 0


class Tries(fight.Fighter):
    """stays on one line all the way; every 10 m a copy of them (a child process) tries to change from there"""
    def look(self, you, t):
        return 0.

    def decide(self):
        k = self.k; super().decide(); self.grip_from(self.F['cuts'][k])


def drives(x, t, to):
    """on from here to that metre -> t, and whether nothing went wrong"""
    while x.on and x.D.s < to:
        t += 1 / fo.TICK_HZ
        x.step(Nobody, t)
        if x.D.mind[1] > 0 or x.out[-1][20] > .15:
            return t, False
    return t, True


def practise(job):
    name, P, F, side = job
    x = Tries(name, P, F, np.random.default_rng(0)); x.known, x.woven, x.D.lat, x.nerves.level = None, -1e9, 0., .5
    x.W[60:], x.side = fight.SIDE[side], side
    fight.over(x.W, 20, 39, fight.SIDE[side]); Nobody.D.s = 0.; t = 0.
    n = int(5140 / fight.EVERY_M) + 1; can, own = np.zeros((3, n), np.int8), []
    for k in range(12, n - 8):
        while x.on and x.D.s < k * fight.EVERY_M:
            t += 1 / fo.TICK_HZ; was = x.D.mind[1]; x.step(Nobody, t)
            if x.D.mind[1] > was or x.out[-1][20] > .15:
                own.append(int(x.D.s))
        for to in (0, 1, -1):
            if to == side:
                can[to, k] = 10; continue
            for x.only in (1., 1.4, 1.8):
              good = True
              for level, more in ((0., 0.), (1., 0.), (.5, .3), (.5, -.3)):      # calm, tense, arriving 1 km/h faster or slower: it must always work
                if not good:
                    break
                r, w = os.pipe(); pid = os.fork()
                if not pid:
                    x.nerves.level = level; x.nerves.feel = lambda *a: None; x.D.z[3] += more
                    ok = x.D.mind[1] == 0 and x.go(to, 'tries', t)
                    if ok:
                        z = np.flatnonzero(abs(x.W[1:] - x.W[:-1]).sum(1) > 1e-6)[-1] * 2 + 28
                        ok = drives(x, t, min(z + 70, 5088))[1]
                    os.write(w, b'1' if ok else b'0'); os._exit(0)
                os.close(w); good = good and os.read(r, 1) == b'1'; os.close(r); os.waitpid(pid, 0)
              if good:
                  can[to, k] = round(10 * x.only); break
    return can, own


if __name__ == '__main__' and sys.argv[2] == 'table':
    P, F = fight.practised(sys.argv[1]); choose = person.decide; person.decide = lambda *a: (choose(*a[:-1], False)[0], 0., 0., 0.)
    with multiprocessing.get_context('fork').Pool(3) as pool:
        r = pool.map(practise, [(sys.argv[1], P, F, s) for s in (0, 1, -1)])
    can = np.array([x[0] for x in r])
    np.save(fight.crossings_of(P.who), can)
    for s, (c, own) in zip((0, 1, -1), r):
        print('%s on %+d all the way: something wrong at %s | can change from there to %s' % (sys.argv[1], s, sorted({x // 10 * 10 for x in own}), {to: '%.0f %%' % (100 * (c[to][12:-8] > 0).mean()) for to in (0, 1, -1) if to != s}))
elif __name__ == '__main__':
    name, a0, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    P, F = fight.practised(name); bad, km, times = [], 0, []
    choose = person.decide; person.decide = lambda *a: (choose(*a[:-1], False)[0], 0., 0., 0.)
    for seed in range(a0, a0 + n):
        x = Alone(name, P, F, np.random.default_rng(seed)); x.woven, x.D.lat, x.then, t = -1e9, 0., 6., 0.
        while x.on and x.D.s < 5085 and t < 400:
            t += 1 / fo.TICK_HZ
            if x.D.z[30] > t + .004:
                continue
            x.passed[0] = np.inf; Nobody.D.s = 0.; x.step(Nobody, t)
        o = np.array(x.out); times.append(t)
        if len(sys.argv) > 5:                # FROM TO: metre by metre there
            for i in range(0, len(o), 12):
                if float(sys.argv[4]) < o[i, 1] < float(sys.argv[5]):
                    q, w = o[i], x.W[int((o[i, 1] - x.D.first) / 2)]
                    print('%4d v %5.1f/%5.1f ang %5.1f/%5.1f place %5.2f/%5.2f dir %5.1f/%5.1f steer %5.2f gas %.2f/%.2f brake %.2f/%.2f full %.2f %.2f %.2f %.2f gear %d side %.2f %.2f own %d' % (
                        q[1], q[2] * 3.6, q[11] * 3.6, *np.degrees([q[3], q[12]]), q[5], q[14], *np.degrees([q[6], q[15]]), q[7], q[8], x.D.M[int((q[1] - 28) / 2), 6], q[9], x.D.M[int((q[1] - 28) / 2), 7], *q[16:20], q[26], *w, q[27]))
        for i in np.flatnonzero((np.diff(o[:, 27]) > 0) | (np.diff((o[:, 20] > .3).astype(int)) > 0)):
            c = [c for c in x.took if c[0] <= o[i, 0]]
            e = o[i, 2] - o[i, 11], np.degrees(o[i, 3] - o[i, 12]), o[i, 5] - o[i, 14], np.degrees(o[i, 6] - o[i, 15])
            print('LOST %s %d at %d m%s | change begun %s | off %.1f km/h %.1f deg %.2f m %.1f deg | %s' % (name, seed, o[i, 1], ' BARRIER' if o[i + 1, 20] > .3 else '', '%.0f m before, from %+d to %+d' % (o[i, 1] - c[-1][1], c[-2][2] if len(c) > 1 else 0, c[-1][2]) if c else '-',
                  e[0] * 3.6, e[1], e[2], e[3], x.todo[max(min(int(np.searchsorted(F['cuts'], o[i, 1])) - 1, len(x.todo) - 1), 0)][0]), flush=True)
        print('ALONE %s %d: %d changes, %.1f s' % (name, seed, len(x.took), t), flush=True)
