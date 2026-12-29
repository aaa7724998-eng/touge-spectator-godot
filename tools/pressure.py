"""Two of them on one road, and what that does to their heads. No fight yet: they do not touch, and nobody tries to pass (the next step).

Alone and calm they keep something in hand (person.PEOPLE, cruise). A leader with lights in the mirror, and a chaser who sees the other one get
away, begin to use it up: they get faster, never faster than they have practised, and they misjudge more. When it is too much a bend goes wrong:
the feet some metres late, nothing else; what becomes of that is up to the car. Then the pressure is out.
python3 tools/pressure.py nakazato fujiwara 5     who is in front, who behind, how many drives"""
import sys
import numpy as np
import follow as fo, person

FELT_S, CLOSE_S = 1.6, .6       # somebody behind: s of distance from which on they feel it, and where it is worst
LOSING_S, LOST_S = 1.5, 3.5      # somebody getting away: the chaser starts to worry, and is nearly beaten. Later it is over in their head: they calm down
GONE_S = 6.
CALMS_S = 45.                    # s until all of it is gone when nothing worries them
AFTER = .15                      # left of it after a bend that went wrong
SAVED = .4                       # and what a small slip takes away
KEEPS_S, LIFTS = .5, 8.          # the chaser stays this far behind; for every s closer they hold back so many m/s, and what they are faster than the leader was here
HOLDS_BACK = .85                 # the least grip a chaser uses who could go faster than the car in front
DECIDES_M = person.ALL_IN                  # before a bend begins they make up their mind
AHEAD_M = 8.                     # metres between the two on the grid


class Nerves:
    """0: calm, 1: too much"""
    def __init__(self, who):
        self.p, self.level = person.PEOPLE[who], 0.

    def feel(self, dt, behind, ahead):
        """behind: s to the car behind, ahead: s to the car in front (inf: nobody there)"""
        worry = np.clip((FELT_S - behind) / (FELT_S - CLOSE_S), 0, 1)
        if ahead < GONE_S:
            worry = max(worry, np.clip((ahead - LOSING_S) / (LOST_S - LOSING_S), 0, 1))
        self.level = min(self.level + worry * dt / self.p['nerves'], 1.) if worry > 0 else max(self.level - dt / CALMS_S, 0.)

    def effort(self):
        return self.p['cruise'] + (1 - self.p['cruise']) * min(2 * self.level, 1.)       # half way to too much they already give all


class Racer:
    def __init__(self, name, P, facts, rng, ahead=0.):
        self.name, self.P, self.F, self.rng, self.nerves = name, P, facts, rng, Nerves(name)
        self.D = P.drive([], []); self.k, self.todo, self.last = 0, [], 'grip'
        self.D.J, self.D.mind = person.lay_out(self.D, facts, []), np.array([1., 0, 0, 1., 1., 1., 1.])
        self.D.start(standing=True)
        if ahead:
            z, r = self.D.z, self.D.r
            s = self.D.first + ahead
            h, lat = r.get('h', s), self.D.N[0, 3]
            z[0], z[1], z[2], self.D.s = r.get('x', s) - np.sin(h) * lat, r.get('y', s) + np.cos(h) * lat, h, s
        self.out, self.on, self.broke, self.was_own = [], True, [], 0.
        self.passed = np.full(int(self.D.first + 2 * len(self.D.N)) + 2, np.inf)     # when they were at every metre
        self.passed[:int(self.D.s) + 1] = 0.
        self.fast = np.zeros(len(self.passed))                                       # and how fast

    def decide(self):
        D, F, k = self.D, self.F, self.k
        breaks = self.nerves.level >= 1
        todo = person.decide(self.name, F, self.rng, k, self.last, self.nerves.level, breaks)
        self.todo.append(todo); self.last = todo[0]
        if breaks:
            self.nerves.level = AFTER; self.broke.append(F['bends'][k])
        i, j = self.P.row(F['cuts'][k]), self.P.row(F['cuts'][k + 1]) if k + 1 < len(F['cuts']) else len(D.N)
        way = self.P.drives[todo[0]]
        D.N[i:j], D.K[i:j], D.used[i:j] = way.N[i:j], way.K[i:j], way.used[i:j]
        now = max(int((D.s - D.first) / 2), 0)
        D.J[now:j] = person.lay_out(D, F, self.todo)[now:j]
        D.judged = -1e9
        self.k += 1

    def step(self, other, t):
        D, dt = self.D, 1 / fo.TICK_HZ
        while self.k < len(self.F['cuts']) and D.s > self.F['cuts'][self.k] - DECIDES_M:
            self.decide()
        behind = ahead = np.inf
        m = int(D.s)
        if other.D.s > D.s:
            ahead = t - other.passed[m]
        else:
            behind = t - self.passed[int(other.D.s)]
        if t > 3:
            self.nerves.feel(dt, behind, ahead)
        D.effort = self.nerves.effort()
        trouble = other.D.mind[1] > 0 or np.hypot(*other.D.z[3:5]) < .75 * other.D.N[int(np.clip((other.D.s - other.D.first) / 2, 0, len(other.D.N) - 1)), 0]
        D.holds = 0.
        if ahead < 2 * KEEPS_S and t > 3 and not trouble:
            D.effort = min(D.effort, HOLDS_BACK + (1 - HOLDS_BACK) * np.clip((ahead - KEEPS_S) / (KEEPS_S / 3), 0, 1))
            D.holds = min(max((KEEPS_S - ahead) * LIFTS + np.hypot(*D.z[3:5]) - other.fast[m], 0.), 4.)
        row, self.on = D.step()
        if D.mind[1] > self.was_own:
            self.nerves.level *= 1 - SAVED
        self.was_own = D.mind[1]
        self.passed[m + 1:int(D.s) + 1], self.fast[m + 1:int(D.s) + 1] = t, row[2]
        self.out.append(np.r_[row, self.nerves.level, D.effort, behind, ahead])


def chase(front, rear, Ps, seed):
    """-> both racers after the drive"""
    rng = np.random.default_rng(seed).spawn(2)
    A, B = (Racer(n, *Ps[n], r, d) for n, r, d in ((front, rng[0], AHEAD_M), (rear, rng[1], 0.)))
    t = 0.
    while t < 400 and (A.on or B.on):
        t += 1 / fo.TICK_HZ
        for a, b in ((A, B), (B, A)):
            if a.D.z[30] > t + .5 / fo.TICK_HZ:            # has spun: still being turned round (follow.set_off_again)
                continue
            if a.on and a.D.s < a.D.first + 2 * (len(a.D.N) - 3):
                a.step(b, t)
            else:
                a.on = False
    for a in (A, B):
        a.out = np.array(a.out)
    return A, B


def practised(name):
    P = person.Practised(person.PEOPLE[name]['who'], worn=True)
    return P, person.facts_of(P)


if __name__ == '__main__':
    Ps = {n: practised(n) for n in sys.argv[1:3]}
    for seed in range(int(sys.argv[4]) if len(sys.argv) > 4 else 0, (int(sys.argv[4]) if len(sys.argv) > 4 else 0) + int(sys.argv[3])):
        pair = chase(*sys.argv[1:3], Ps, seed)
        line = [np.interp(5093, a.out[:, 1], a.out[:, 0]) if a.out[-1, 1] > 5093 else np.nan for a in pair]
        print(seed, 'gap at the line %+.2f' % (line[1] - line[0]), end=' ')
        for a, l in zip(pair, line):
            o = a.out; n = o.shape[1]
            print('| %s %.1f s, saves %d, broke at %s, barrier %d, tense %.2f most %.2f, effort %.3f, ' % (a.name[:4], l, (np.diff(o[:, 27]) > 0).sum(), [int(x) for x in a.broke], ((np.diff((o[:, 20] > 0).astype(int))) > 0).sum(), o[:, n - 4].mean(), o[:, n - 4].max(), o[:, n - 3].mean()), end='')
        A, B = pair
        at = np.arange(500, 5090, 450)
        g = [np.interp(m, B.out[:, 1], B.out[:, 0]) - np.interp(m, A.out[:, 1], A.out[:, 0]) for m in at]
        print('gaps', ' '.join('%.1f' % x for x in g), flush=True)
