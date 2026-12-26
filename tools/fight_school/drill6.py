from drill4 import *
from drill4 import _mix
import pickle
X={'four@.95':('late@.95','cover@.95'),'grip@.95':('glate@.95','gcover@.95')}
def blend(X_,KX,n2,a,D):
    w=np.clip((np.arange(780)-a)/D,0,1); w=w*w*(3-2*w); Y=prep(n2)['F']; F=X_*(1-w)+Y*w; F[4]+=np.gradient(w)/2*(Y[3]-X_[3]); q=(w>0)&(w<1); F[0]=np.where(q,np.minimum(X_[0],Y[0]),F[0]); F[5]=np.where(q,np.minimum(X_[5],Y[5]),F[5]); return F,KX*(1-w[:,None,None])+gains(n2)*w[:,None,None]
class Lead(Driver):      # shuts the door before the bend, whatever happens, and gives room once somebody is beside him
    bend=None; cover=True; on=False
    def decide(s,o,t):
        i,j,turn=s.bend
        if s.cover and not s.on and abs(s.adv)>4.1 and s.s>=i-46: s.F,s.K=blend(s.F,s.K,X[s.name][1],s.s+1,14); s.on=True; s.why='block'
        elif s.on and s.why=='block' and abs(s.adv)>=3.3: return
        else: Driver.decide(s,o,t) if s.on else s._plain(o,t)
    def _plain(s,o,t):
        s.blocked=s.bend[0]; Driver.decide(s,o,t)      # the usual line, he does not cover
WAY={'four@.95':('cuta@.95','cutb@.95'),'grip@.95':('gcuta@.95','gcutb@.95')}; TURN=(.55,.68)
class Cross(Driver):
    way=0
    bend=None; on=False
    def decide(s,o,t):
        i,j,turn=s.bend; inside=2 if turn>0 else 1
        if not s.on and s.s>=i-34: s.F,s.K=blend(s.F,s.K,WAY[s.name][s.way],s.s+1,14); s.on=True; s.why='go'; s.tell(t,'wide, for the cross')
        if not s.on: s.why='line'
        else: s.mode=3-inside if s.s<i+TURN[s.way]*(j-i) else inside; s.side=0
def one5(q):
    ch,le,bi,cov,way,sd=q; lead=3; f=Lead(le,200,sd); g=Cross(ch,200,sd+100); b=f.bends[bi]; pe=f.bends[bi-1][1] if bi else 176; a=max(b[0]-52,pe-4); f.bend=g.bend=b; f.cover=bool(cov); g.way=way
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
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat,np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5])))
        if min(C[-1][5:])<1.5: break
    C=np.array(C); adv=2*(C[:,2]-C[:,1]); return q,adv[-1],(abs(adv)<4.1).sum()*.1,H,C,(f.out[:f.no],g.out[:g.no])
if __name__=='__main__':
    sd=int(sys.argv[1]) if len(sys.argv)>1 else 0; t0=time.time(); c=('four@.95','grip@.95')
    for v in (*X.values(),*WAY.values()): [gains(n) for n in v]
    J=[(a,b,k,cov,L,sd) for a,b in(c,c[::-1]) for cov in(1,0) for L in(0,1) for k in range(6)]; T={}; one5(J[0]); print('ready %.0f s, %d'%(time.time()-t0,len(J)),flush=True)
    with Pool(4) as p:
        for r in p.imap_unordered(one5,J): T[r[0]]=r[1:]; (len(T)%12==0) and print(len(T),'%.0f s'%(time.time()-t0),flush=True)
    pickle.dump(T,open(S+'drill6_%d.pkl'%sd,'wb'))
    for a,b in(c,c[::-1]):
        for cov in(1,0):
            for L in(0,1):
                w=[]
                for k in range(6):
                    adv,bes,H,C,_=T[a,b,k,cov,L,sd]; m=lambda n:max([h[2] for h in H if h[0]==n],default=0); w.append('%+.0f b%.1f%s'%(adv,bes,''.join(' %s%.0f'%(y,m(n)) for y,n in(('T','touch'),('Wme','wall me'),('Wl','wall lead')) if m(n))))
                print(a[:4],'behind',b[:4],'COVERS' if cov else 'usual line','cut %s |'%'ab'[L],' | '.join(w))
    print('ALL')
