# The big table: every attack against every defence, from his bumper (0.8 m), through this hairpin and the next one.
# drill11.py four@.95 grip@.95 SEED
import drill10; from drill10 import *
from drill9 import Careful
ATT11=('none','in0','in2','in2/duck','in3','cross','pinch10')
class Back:      # the bend is over and nothing came of it: back behind him, and no metre wasted
    over=False
    def decide(s,o,t):
        if not s.over and s.s>s.bend[1]+3 and s.adv<-4.1: s.over=True; s.F,s.K=drill4._mix(s,s.F,s.K,0,s.s+1,10); s.mode=0; s.side=0; s.tell(t,'back behind him')
        if s.over: s.why='line'; return
        super().decide(o,t)
class Inside(Back,Charge): pass
class Answer(Back,Careful): how='duck'
def one11(q):
    ch,le,b,m,how,lead,sd=q; mv=m.split('/')[0]
    if mv!='pinch10': drill10.Attack=Answer if '/' in m else Inside
    try: r=one10((ch,le,b,mv,how,lead,sd))
    finally: drill10.Attack=Attack
    return (q,*r[1:])
def won(r): return r[0]>4.1
def clean(r): return not any(h[2]>1.5 for h in r[2])
def table(T):
    print('metres I am ahead: middle of the bend / its end / start of the next / end of the next. b: seconds side by side, T: hardest touch, Wa Wd: walls, !: somebody stopped')
    for b in range(5):
        print('hairpin %d'%(b+1),'%4s'%'',''.join('%30s'%h for h in DEF))
        for m in ATT11: print('   %10s'%m,''.join('%30s'%cell10(T[b,m,h]) if (b,m,h) in T else '%30s'%'?' for h in DEF))
    for nm,ax,keys in(('attack',1,ATT11),('defence',2,DEF)):
        for k in keys:
            q=[r for a,r in T.items() if a[ax]==k and (ax==1 or a[1]!='none')]
            if q: print('%-8s %-9s of %2d: past %2d, clean %2d | stopped or walled: chaser %d leader %d'%(nm,k,len(q),sum(won(r) for r in q),sum(won(r) and clean(r) for r in q),sum(any(h[0]=='wall me' and h[2]>4 for h in r[2]) for r in q),sum(any(h[0]=='wall lead' and h[2]>4 for h in r[2]) for r in q)))
if __name__=='__main__':
    ch,le,sd=sys.argv[1],sys.argv[2],int(sys.argv[3]); t0=time.time(); fn=S+'all_%s_%s_%d.pkl'%(ch,le,sd)
    for n in(ch,le):
        for v in(*X[n],CUT[n]): gains(v)
    gains(ENTRY['pinch10']); J=[(ch,le,b,m,h,.8,sd) for m in ATT11 for h in DEF for b in range(5)]; T={}; print('ready %.0f s, %d'%(time.time()-t0,len(J)),flush=True)
    with Pool(4) as p:
        for r in p.imap_unordered(one11,J):
            T[r[0][2:5]]=r[1:]
            if len(T)%15==0: print(len(T),'%.0f s'%(time.time()-t0),flush=True); pickle.dump(T,open(fn,'wb'))
    pickle.dump(T,open(fn,'wb')); table(T); print('ALL')
