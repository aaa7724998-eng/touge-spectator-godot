from drill4 import *
from drill5 import blend,X
import pickle
CUT={'four@.95':'cuta@.95','grip@.95':'gcuta@.95'}
DEF=('line','early','soon','deep','late','cross')      # his usual line | holds the inside in good time | the same, brakes sooner | brakes deeper | shuts at the last moment, whoever is there | lets him in and crosses back
ATT=('none','in0','in2','in3','cross')
def brakes(F,s,i,j,dx):
    n=np.arange(780.); mid=(i+j)/2; back=dx*np.clip((mid-n)/(mid-i+6),0,1)*(n>=s); G=F.copy()
    for c in(0,5,7): G[c]=np.interp(n-back,n,F[c])
    return G
class Defend(Driver):
    bend=None; how='line'; on=False; til=-1
    def decide(s,o,t):
        i,j,turn=s.bend; inside=2 if turn>0 else 1; h=s.how
        if h=='line': s.blocked=i; Driver.decide(s,o,t); return
        if not s.on and s.s>=i-(28 if h=='late' else 34 if h=='cross' else 46) and (h=='late' or abs(s.adv)>4.1):
            s.on=True; s.why='block'; D=7 if h=='late' else 14; s.F,s.K=blend(s.F,s.K,CUT[s.name] if h=='cross' else X[s.name][1],s.s+1,D); s.til=s.s+D+1 if h=='late' else -1
            if h in('soon','deep'): s.F=brakes(s.F,s.s,i,j,3 if h=='deep' else -3)
        if not s.on: s.blocked=i; s.why='line'; Driver.decide(s,o,t); return
        if h=='cross': s.why='go'; s.mode=3-inside if s.s<i+.55*(j-i) else inside; s.side=0; return
        if s.s<s.til: s.P=NOBODY; s.P2={-1:NOBODY,1:NOBODY}; return      # he does not look
        if s.why=='block' and abs(s.adv)>=3.3: return
        s.blocked=i; Driver.decide(s,o,t)
class Charge(Attack):
    def decide(s,o,t):
        if s.move!='cross': Attack.decide(s,o,t); return
        i,j,turn=s.bend; inside=2 if turn>0 else 1
        if not s.on and s.s>=i-34: s.F,s.K=blend(s.F,s.K,CUT[s.name],s.s+1,14); s.on=True; s.why='go'
        if not s.on: s.why='line'
        else: s.mode=3-inside if s.s<i+.55*(j-i) else inside; s.side=0
def one7(q):
    ch,le,bi,mv,how,lead,sd=q; f=Defend(le,200,sd); g=Charge(ch,200,sd+100); b=f.bends[bi]; pe=f.bends[bi-1][1] if bi else 176; a=max(b[0]-52,pe-4); f.bend=g.bend=b; f.how=how; g.move=mv
    for x,n in((f,a+lead),(g,a)): x.c=place(x.LN[0],n); x.z=x.c.z; x.row=x.c.row; x.j=n-1; x.s=float(n); x.lat=float(x.F[3][n])
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    t=0.; H=[]; C=[]; end=min(b[1]+30,752)
    while max(f.s,g.s)<end and t<14:
        for x,y in((f,g),(g,f)): x.sees(y,t)
        for x,y in((f,g),(g,f)): x.decide(y,t)
        for x in(f,g): x.think()
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01)
            for w in(f,g):
                r=wall(w)
                if r>.3: H.append(('wall '+('lead' if w is f else 'me'),round(700+2*w.s),round(r*3.6,1)))
            J=bump(f,g)
            if J>0: H.append(('touch',round(700+2*g.s),round(J*3.6,1)))
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat,np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]),*[np.degrees(np.arctan2(x.z[4],x.z[3])) for x in(f,g)]))
        if min(C[-1][5:7])<1.5: break
    C=np.array(C); adv=2*(C[:,2]-C[:,1]); return q,adv[-1],(abs(adv)<4.1).sum()*.1,H,C,(f.out[:f.no],g.out[:g.no])
def cell(r):
    adv,bes,H,C,_=r; m=lambda n:max([h[2] for h in H if h[0]==n],default=0); return '%+4.0f'%adv+('b%.0f'%bes if bes>=.5 else '')+''.join('%s%.0f'%(y,m(n)) for y,n in(('T','touch'),('Wa','wall me'),('Wd','wall lead')) if m(n)>=1.5)+''.join(y for y,c in(('Sd',7),('Sa',8)) if abs(C[:,c]).max()>60)
if __name__=='__main__':
    ch,le,lead,sd=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]); t0=time.time()
    for n in(ch,le):
        for v in(*X[n],CUT[n]): gains(v)
    J=[(ch,le,b,m,h,lead,sd) for b in range(6) for m in ATT for h in DEF]; T={}; one7(J[0]); print('ready %.0f s, %d'%(time.time()-t0,len(J)),flush=True); fn=S+'defend_%s_%s_%d_%d.pkl'%(ch,le,lead,sd)
    with Pool(4) as p:
        for r in p.imap_unordered(one7,J):
            T[r[0][2:5]]=r[1:]
            if len(T)%20==0: print(len(T),'%.0f s'%(time.time()-t0),flush=True); pickle.dump(T,open(fn,'wb'))
    pickle.dump(T,open(fn,'wb')); B=Driver(ch,200,0).bends
    for b in range(6):
        print('m%d'%(700+2*B[b][0]),'%8s'%'',''.join('%18s'%h for h in DEF))
        for m in ATT: print('   %8s'%m,''.join('%18s'%cell(T[b,m,h]) for h in DEF))
    print('ALL')
