"""A rally driver with a few habits, tried a thousand times: brake late, turn, hand brake, then the hands hold the slip of the front tires and the foot
holds the tail. drift.py only finds what is near to where it begins; from the grip lap it never gets to a car that comes in faster and more
sideways. This does (search), hands over to drift.py, and `catch` takes the way in of one drift and the bend of another.
rally.py search NAME SEED KMH DEGREES SECONDS    at least so fast at 700 m, at least so far out. Scored like every other drift
rally.py catch NAME IN BEND METRE SECONDS        IN until METRE, then like BEND, then let go (both of data/drift, begun at 620 m)"""
import pickle, sys, time
import numpy as np, numba as nb
import drift as d, follow as fo, body

NAMES='brake_at foot turn_at turn hand_at hand_m hand_hard foot2 tail foot3 gas_at gas kb front y712 y724 y738 y752 k_place k_course'.split()
#          brake foot turn wheel hand  m   hard foot2 tail foot3 gas_at gas  kb  front y..               kp   kc
LO=np.array([630.,.5,680., .02,684.,  2., .2, 0.,  .10, 0.,  712., .1, .5, .03,-2.5, -1., 0.,-3.5, .01, .1])
HI=np.array([665.,.85,706.,.35,710., 16., 1., .7,  .75, .5,  740., 1., 6., .16, 3.0, 3.9,3.9, 2.0, .15, 1.2])
@nb.njit(cache=True)
def drive(q,z0,was0,s0,T,N,K,first,car,road,slope,width,want0):
    want=want0.copy(); want[8],want[9],want[10]=q[4],q[4]+q[5],q[6]
    z,was,s,row,r=z0.copy(),was0.copy(),s0,np.zeros(31),np.zeros(d.R)
    U=np.zeros((T,2)); J=0.; lost=False; v700=0.; most=0.; two=np.zeros(2)
    ks=np.array([712.,724.,738.,752.]); wasb=0.
    for k in range(T):
        s1,lat,xi=fo.place(z,road[0],road[1],road[2],s)[:3]
        do=fo.hands(z,s1,lat,xi,N,K,first,two,car[0])[0]
        beta=np.arctan2(z[4],z[3]); rate=(beta-wasb)*120; wasb=beta; tail=-beta
        if s1<q[2]:
            u0=do[0]; u1=(do[1] if s1<q[0] else -q[1])
            if s1<q[0] and u1<.05: u1=1.
        else:
            aim=np.arctan2(z[4]+1.2*z[5],max(z[3],2.))
            curv=(road[2][min(int(s1/2)+4,len(road[2])-1)]-road[2][int(s1/2)+1])/6.
            y=np.interp(s1,ks,q[14:18])
            if s1>752: 
                w=min((s1-752)/14,1.); y=(1-w)*q[17]+w*N[int((s1-first)/2),3]
            phi=q[13]*min(max(curv*14.,-1.),1.)+q[18]*(y-lat)-q[19]*(xi+beta)
            phi=min(max(phi,-.12),.12)
            hold=aim+phi
            sliding=min(max(tail/.10,0.),1.)
            if s1<718 and sliding<1: hold=(1-sliding)*q[3]+sliding*hold
            u0=hold
            if s1<q[4]+q[5]: u1=-q[7]
            else:
                t=q[8]*min(max((770-s1)/28,0.),1.)
                base=-q[9] if s1<q[10] else q[11]+(1-q[11])*min(max((s1-740)/20,0.),1.)
                u1=base+(q[12]*(t-tail)+.25*rate if s1>q[10] or tail<t else 0.)
                if s1<q[10]: u1=min(u1,0.)
        u0=min(max(u0,was[0]-body.WHEEL_RATE/120,-body.FULL_LOCK),was[0]+body.WHEEL_RATE/120,body.FULL_LOCK)
        u1=min(max(u1,-1.),1.); u1=min(max(u1,was[1]-.12),was[1]+.12)
        u=np.array([u0,u1]); U[k]=u
        s=d.one(z,was,s,u,car,road,slope,width,want,row,r); J+=min(d.score(r,d.WEIGHT),20.)
        if v700==0 and s>=700: v700=np.sqrt(z[3]**2+z[4]**2)
        if 700<s<745: most=max(most,-np.arctan2(z[4],z[3]))
        was=u
        if abs(np.arctan2(z[4],z[3]))>1.4 or z[3]<3 or r[0]>1.5 or J!=J:
            return 100+(T-k)+(0 if J==J else 1e3),U,v700,most,True
    return J+d.well(s,z),U,v700,most,False


def bend(least=1.5):
    b = d.Bend(620., 9.95)
    b.set(least, d.A)
    return b


def none(b):
    T = len(b.U)
    return np.zeros((T + 1, d.N)), np.zeros((T, d.M, d.N))


def tell(what, b, way):
    J, _, _, L, _, lost = b.run(way)
    g = lambda s, c: np.interp(s, L[:, 1], L[:, c])
    print('%s %.2f%s | in %.2f, bend %.2f, out %.2f s | %.0f km/h at 700 m | tail %s' % (what, J, ' LOST' if lost else '', g(716, 0) - g(620.5, 0),
        g(745, 0) - g(716, 0), g(790, 0) - g(745, 0), g(700, 2) * 3.6, ' '.join('%.0f' % -np.degrees(g(s, 3)) for s in range(692, 760, 6))), flush=True)
    return J


def let_go(b, way, name, until):
    """nothing pulls any more: it goes where it is quicker"""
    b.pull, last = 0., 1e9
    b.set(1.5, d.A)
    while time.time() < until:
        hold = d.firm(b, way)
        new = b.better(hold, 10)
        J, Z, U, _, _, lost = b.run(new)
        if lost:
            break
        way = U, Z, new[2]
        tell(name, b, way)
        pickle.dump(dict(U=U, least=1.5, begins=d.A, way_in=b.way_in, start=620., seconds=9.95), open(d.D + name + '.pkl', 'wb'))
        if last - J < 1e-3:
            break
        last = J


def search(name, seed, kmh, degrees, seconds):
    b, rng, end = bend(), np.random.default_rng(seed), time.time() + seconds
    D, T, k, lam, mu, best = b.F, len(b.U), len(LO), 24, 12, (1e9, None)

    def f(x):
        J, _, v, most, _ = drive(LO + (HI - LO) * np.clip(x, 0, 1), b.z0, b.was, b.s0, T, D.N, D.K, D.first, *b.on)
        return J + 30 * max(kmh / 3.6 - v, 0) + 200 * max(np.radians(degrees) - most, 0) + 50 * (np.maximum(np.abs(x - .5) - .5, 0) ** 2).sum()

    w = np.log(mu + .5) - np.log(np.arange(1, mu + 1)); w /= w.sum(); me = 1 / (w ** 2).sum()
    cc, cs, c1 = 4 / (k + 4), (me + 2) / (k + me + 5), 2 / ((k + 1.3) ** 2 + me)
    cm, chi = min(1 - c1, 2 * (me - 2 + 1 / me) / ((k + 2) ** 2 + me)), np.sqrt(k) * (1 - 1 / (4 * k))
    while time.time() < end:                 # CMA-ES, begun again whenever it is stuck
        X = rng.random((400, k))
        m, C, sg, pc, ps, stall, last = X[np.argmin([f(x) for x in X])].copy(), np.eye(k), .15, np.zeros(k), np.zeros(k), 0, 1e9
        while time.time() < end and sg > .002 and stall < 60:
            e, B = np.linalg.eigh((C + C.T) / 2); e = np.sqrt(np.maximum(e, 1e-12))
            Y = (rng.normal(size=(lam, k)) * e) @ B.T
            F = np.array([f(m + sg * y) for y in Y]); o = F.argsort()
            if F[o[0]] < best[0]:
                best = F[o[0]], m + sg * Y[o[0]]
            stall, last = 0 if F[o[0]] < last - .02 else stall + 1, min(last, F[o[0]])
            y = w @ Y[o[:mu]]; m = m + sg * y
            ps = (1 - cs) * ps + np.sqrt(cs * (2 - cs) * me) * (B @ ((B.T @ y) / e))
            pc = (1 - cc) * pc + (np.linalg.norm(ps) / chi < 1.5) * np.sqrt(cc * (2 - cc) * me) * y
            C = (1 - c1 - cm) * C + c1 * np.outer(pc, pc) + cm * (Y[o[:mu]].T * w) @ Y[o[:mu]]
            sg = min(sg * np.exp(cs / (1 + cs) * (np.linalg.norm(ps) / chi - 1)), .4)
        print('this start %.1f, best %.1f' % (last, best[0]), flush=True)
    q = LO + (HI - LO) * np.clip(best[1], 0, 1)
    print(' '.join('%s %.2f' % a for a in zip(NAMES, q)))
    U = drive(q, b.z0, b.was, b.s0, T, D.N, D.K, D.first, *b.on)[1]
    b.way_in = np.array([0., q[4], q[4] + q[5], q[6], 0., 0., 0.]); b.set(1.5, d.A)
    Z, K = none(b)
    tell('the driver', b, (U, Z, K))
    let_go(b, (U, b.run((U, Z, K))[1], K), name, time.time() + 40)


def catch(name, first, then, metre, seconds):
    b, end, n, step = bend(), time.time() + seconds, 0., .12
    a, c = [pickle.load(open(d.D + x + '.pkl', 'rb')) for x in (first, then)]
    runs = []
    for o in (c, a):
        assert o.get('start') == 620., 'begin it at 620 m first: better_way.py'
        b.way_in = np.array(o['way_in'], float); b.set(1.5, d.A)
        runs.append(b.run((o['U'], *none(b))))
    way, at = (a['U'], runs[1][1], none(b)[1]), np.arange(620, 795, 1.)
    tell(first, b, way)
    m, own = [[np.interp(at, r[3][:, 1], r[3][:, i]) for i in (2, 3, 4)] for r in runs]
    e = 1 / (1 + np.exp(-(at - metre) / 2.5))
    while n < 1 and step > .01 and time.time() < end - seconds / 2:
        q, hold = min(1, n + step), d.firm(b, way)
        V, B, Y = [x + (y - x) * e * q for x, y in zip(own, m)]
        b.follow(at, np.array([V, B, B, Y]), 2.); b.set(1.5, d.A)
        r = b.run(hold)
        if not r[5]:
            new = b.better((r[2], r[1], hold[2]), 7); r = b.run(new)
        if r[5]:
            step /= 2; continue
        n, step, way = q, step * 1.4, (r[2], r[1], new[2])
        tell('%.2f of the way' % n, b, way)
    let_go(b, way, name, end)


if __name__ == '__main__':
    x = sys.argv[2:]
    if sys.argv[1] == 'search':
        search(x[0], int(x[1]), *map(float, x[2:5]))
    else:
        catch(x[0], x[1], x[2], float(x[3]), float(x[4]))
