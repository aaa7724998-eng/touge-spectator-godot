# The night school: the same marks, the same habits as league.py, but nothing a fight taught is thrown away. All fights so far go into one estimate
# (a Gaussian process over my habits, his habits, the bend), which says what is worth trying next. New habits only when they beat the old self on
# fresh fights by more than one standard error. league2.py train HH:MM (UTC, no new turn after that) | exam N
from league import *
import datetime
FILE=D+'habits2.json'; FIGHTS=D+'fights2.json'
def fill(G,R=()):      # habits that did not exist yet: 0 is what everybody did
    for h in[*G['chase'],*[r['h']['chase'] for r in R]]:
        for k in('spare_pct','cross','stay_m'): h.setdefault(k,0.)
def unit(h,side): return [(h[k]-a)/(b-a) for k,(a,b,_) in side.items()]
def two(a,b,l): return np.exp(-.5*((a[:,None]-b[None])**2).sum(2)/l**2)
class Known:
    """What all the fights so far say about one side's habits."""
    def __init__(s,who,R):
        s.who=who; s.me,s.ot=(CHASE,FLEE) if who=='chase' else (FLEE,CHASE); o='flee' if who=='chase' else 'chase'
        s.X=np.array([unit(r['h'][who],s.me) for r in R]); s.O=np.array([unit(r['h'][o],s.ot) for r in R]); s.b=np.array([r['b'] for r in R]); s.sc=np.array([r['b']*100000+r['sd'] for r in R]); y=np.array([r[who] for r in R]); s.m=y.mean(); s.y=y-s.m; best=None
        for l in(.25,.4,.7):
            for own in(1.,4.,10.):
                for vs in(1.,6.):
                    K=s.k((s.X,s.O,s.b),(s.X,s.O,s.b),l,own,vs)+4*(s.sc[:,None]==s.sc[None]); v=max(s.y.var()-own-vs-6,4.); C=np.linalg.cholesky(K+v*np.eye(len(y))); a=np.linalg.solve(C.T,np.linalg.solve(C,s.y)); ll=-.5*s.y@a-np.log(np.diag(C)).sum()
                    if best is None or ll>best[0]: best=(ll,(l,own,vs),C,a)
        _,s.par,s.C,s.a=best
    def k(s,p,q,l,own,vs): a=two(p[0],q[0],l); return own*a+vs*a*two(p[1],q[1],.6)+2*(p[2][:,None]==q[2][None])
    def of(s,H,opp,w):
        """Marks expected of each of the habits H against the opponents (weights w), averaged over the training bends, and how they vary together."""
        X=np.array([unit(h,s.me) for h in H]); O=np.array([unit(o,s.ot) for o in opp]); M=np.zeros(len(H)); V=np.zeros((len(H),len(s.y))); S=np.zeros((len(H),len(H)))
        for o,wo in zip(O,w): V+=wo*s.k((X,np.repeat(o[None],len(X),0),np.full(len(X),-1)),(s.X,s.O,s.b),*s.par)
        for o,wo in zip(O,w):
            for o2,w2 in zip(O,w): a=two(X,X,s.par[0]); S+=wo*w2*(s.par[1]*a+s.par[2]*a*float(np.exp(-.5*((o-o2)**2).sum()/.36)))
        B=np.linalg.solve(s.C,V.T); return s.m+V@s.a,S-B.T@B
def turn2(room,who,G,R,rng,log):
    side=CHASE if who=='chase' else FLEE; other='flee' if who=='chase' else 'chase'; me=G[who][-1]; opp=G[other]; n=len(opp); w=np.array([.5/(n-1)]*(n-1)+[.5]) if n>1 else np.ones(1)
    def sc(m): return [(opp[-1] if k%2==0 or n==1 else opp[int(rng.integers(n-1))],TRAIN[k%3],int(rng.integers(10000,80000))) for k in range(m)]
    def go(cs,S):
        J=[((c,o,b,sd) if who=='chase' else (o,c,b,sd)) for c in cs for o,b,sd in S]; r=room.run(J); R.extend(dict(h=dict(chase=j[0],flee=j[1]),b=j[2],sd=j[3],**{k:(float(v)) for k,v in x.items()}) for j,x in zip(J,r)); return np.array([x[who] for x in r]).reshape(len(cs),-1)
    def pool(m): return [me]+[{k:float(rng.uniform(a,b)) for k,(a,b,_) in side.items()} for _ in range(m//2)]+[wish(me,side,rng,.12) for _ in range(m//2)]
    for q in range(3):
        if len(R)<24: cs=[me]+pool(6)[1:4]+pool(14)[-4:]
        else:
            H=pool(300); m,S=Known(who,R).of(H,opp,w); L=np.linalg.cholesky(S+1e-3*np.eye(len(H))); cs=[]
            while len(cs)<8:      # each guess that fits what is known picks its own favourite
                c=H[int(np.argmax(m+L@rng.standard_normal(len(H))))]
                if c not in cs: cs.append(c)
        go(cs,sc(4))
    H=pool(500); m,S=Known(who,R).of(H,opp,w); a=int(np.argmax(m)); far=np.array([np.linalg.norm(np.subtract(unit(h,side),unit(H[a],side))) for h in H]); b=int(np.argmax(np.where(far>.25,m,-99))); fin=[me,H[a],H[b]]
    B=go(fin,sc(16)); d=B-B[0]; mean=d.mean(1); se=d.std(1,ddof=1)/4+1e-9; k=int(np.argmax(mean)); ok=k>0 and mean[k]>se[k]; G[who].append(dict(fin[k] if ok else me))
    print('  %s: expected %.1f (old self %.1f) | 16 fresh fights: old self %.1f, new %.1f and %.1f -> %s'%(who,m[a],m[0],*B.mean(1),'NEW habits, %+.1f a fight (give or take %.1f)'%(mean[k],1.96*se[k]) if ok else 'keeps the old ones'),flush=True); log.append(dict(who=who,gen=len(G[who])-1,marks=B.tolist(),tried=fin,took=k if ok else 0))
def exam2(n): r=np.random.default_rng(2026); return [(NEW if k%2 else TRAIN[(k//2)%3],int(r.integers(200000,900000))) for k in range(n)]
if __name__=='__main__':
    t0=time.time()
    with Room() as room:
        if sys.argv[1]=='train':
            if os.path.exists(FILE): Q=json.load(open(FILE)); G,log=Q['habits'],Q['log']; R=json.load(open(FIGHTS)); fill(G,R)
            else: G={'chase':[first(CHASE)],'flee':[first(FLEE)]}; log=[]; R=[]
            rng=np.random.default_rng(len(G['chase'])*17+1); hh,mm=map(int,sys.argv[2].split(':'))
            while True:
                now=datetime.datetime.utcnow()
                if (now.hour,now.minute)>=(hh,mm): break
                print('generation %d, %s'%(len(G['chase']),now.strftime('%H:%M')),flush=True)
                for who in('chase','flee'): turn2(room,who,G,R,rng,log); 
                print('  chaser:',say(G['chase'][-1]),'\n  leader:',say(G['flee'][-1]),'| %d fights'%len(R),flush=True); json.dump(dict(habits=G,log=log),open(FILE,'w'),indent=1); json.dump(R,open(FIGHTS,'w'))
        else:
            import league; E=exam2(int(sys.argv[2])); league.exam_list=lambda:E; G=json.load(open(FILE))['habits']; fill(G); n=len(G['chase'])-1; pairs=[(0,0),(n,0),(0,n),(n,n)]+[(k,k) for k in range(1,n)]; o=league.exam(room,pairs,G); pickle.dump(o,open(D+'exam2.pkl','wb')); tell(o); json.dump({'%d-%d'%k:[{a:float(b) for a,b in r[0].items()} for r in v] for k,v in o.items()},open(D+'exam2.json','w'))
        print('%d fights, %.0f min. DONE'%(room.n,(time.time()-t0)/60))
