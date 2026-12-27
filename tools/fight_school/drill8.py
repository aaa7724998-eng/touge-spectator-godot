from drill4 import *
from drill4 import _mix
from duel import DP
import pickle
WAYS=('old','resist','duck','choose')
class Wary(Driver):      # sees the door coming: leans on the wheel towards him and slows down, or lets the tail go by and takes the other side
    how='old'; seen=None; last=None; pick=None
    def look(s,o,t):
        vl=0. if s.last is None else (o.lat-s.last)/.1; s.last=o.lat; s.adv=2*(s.s-o.s)
        if s.how=='old' or s.seen is not None and t-s.seen>1.6: 
            if s.how!='old': s.sees(o,t); s.why='line'; s.pick='after'
            return
        to=np.sign(s.lat-o.lat) if abs(s.lat-o.lat)>.3 else np.sign(vl); gap=abs(s.lat-o.lat)-1.65
        if s.seen is None and -6<s.adv<1 and vl*to>.8 and gap/max(vl*to,.1)<1.2: s.seen=t; s.to=to; s.pick=None; s.tell(t,'the door!')
        if s.seen is None: return
        v=float(np.hypot(o.z[3],o.z[4])); G=s.G; P=np.zeros((90,5)); q=min(o.s,776.); l=o.lat; vl=max(vl*s.to,0.)*s.to      # he goes on across the road as he does now
        for m in range(90):
            i=min(int(q),777); u=min(q-i,1.); hd=G[2][i]+u*(G[2][i+1]-G[2][i]); x=G[0][i]+u*(G[0][i+1]-G[0][i]); y=G[1][i]+u*(G[1][i+1]-G[1][i]); P[m]=(x-l*np.sin(hd),y+l*np.cos(hd),hd+vl/max(v,5)*(abs(l)<3.2),q,v); q=min(q+v*DP/2/(1-l*G[3][i]),778.); l=np.clip(l+vl*DP,-3.3,3.3)
        s.P=P; s.P2={-1:P,1:P}
        if s.pick is None: s.pick='go'; s.hold=(s.F,s.K); s.away=_mix(s,s.F,s.K,1 if s.to>0 else 2,s.s+1,8)
    def think(s):
        if s.seen is None or s.pick!='go': Driver.think(s); return
        opts=[('resist',s.hold)] if s.how=='resist' else [('duck',s.away)] if s.how=='duck' else [('resist',s.hold),('duck',s.away)]; out=[]
        for name,ref in opts:
            m=s.off.copy(); sg=np.repeat(SIG,6,1); A=s.A(ref); s.args=(s.P,0,False); b=(1e18,m); lean=-s.to      # towards him
            for q in range(2):
                C=m+sg*s.rng.standard_normal((40,2,6)); C[0]=m; k=1
                for st in((.02,.05,.09) if name=='resist' else (.03,.08,.14)):
                    for br in(-.3,-.7,-1.2): C[k]=0; C[k,0,:3]=lean*st; C[k,1,:4 if name=='duck' else 3]=br; k+=1
                B=np.array([go3(s.z.copy(),s.j,0.,1.3,*s.c.p,*A,x,s.jr,s.junk,0,0,np.array([.15*WT[0],WT[1],WT[2],WT[3],0.,1.,0.,10.]),s.P,s.P,0,False,s.near)[3]+.02*((x/SIG)**2).sum() for x in C]); o=np.argsort(B)
                if B[o[0]]<b[0]: b=(B[o[0]],C[o[0]])
                m=C[o[:5]].mean(0); sg=C[o[:5]].std(0)+.1*SIG
            out.append((*b,name,ref))
        x=min(out,key=lambda r:r[0]); s.off=x[1]; s.F,s.K=x[3]
        if getattr(s,'did',None)!=x[2]: s.did=x[2]; s.say.append(x[2])
def shut(q):
    behind,D,a,how,sd=q; f=Driver('grip@.95',200,sd); g=Wary('four@.95',200,sd+100); g.how=how; n1=a+behind/2
    for x,m,n in((f,1,n1),(g,2,a)):
        k=int(n); x.mode=m; x.F,x.K=x.LN[m]['F'],x.KK[m]; x.c=place(x.LN[m],k); x.z=x.c.z; x.row=x.c.row; x.j=k-1; x.s=float(k); x.lat=float(x.F[3][k]); x.adv=99.
        h=x.z[2]; x.z[0]+=2*(n-k)*np.cos(h); x.z[1]+=2*(n-k)*np.sin(h); x.P=NOBODY; x.P2={-1:NOBODY,1:NOBODY}; x.why='x'
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    t=0.; H=[]; W=[]; C=[]
    while t<6:
        if abs(t-.5)<.01: f.F,f.K=_mix(f,f.F,f.K,2,f.s+1,D)
        f.adv=99.; f.think(); g.look(f,t)
        if how=='old': g.adv=99.
        g.think()
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01); J=bump(f,g)
            if J>0: H.append((round(t+i*.01,2),round(J*3.6,1),round(2*(g.s-f.s),1)))
            for w,n_ in((f,'lead'),(g,'me')):
                r=wall(w)
                if r>.3: W.append((n_,round(t,1),round(r*3.6,1)))
        f.shift(); g.shift(); t+=.1; C.append([t]+[y for x in(f,g) for y in(3.6*np.hypot(*x.z[3:5]),np.degrees(np.arctan2(x.z[4],x.z[3])),x.lat,2*x.s)])
        if max(f.s,g.s)>770 or min(C[-1][1],C[-1][5])<4: break
    return q,H,W,np.array(C),g.say,(f.out[:f.no],g.out[:g.no])
if __name__=='__main__':
    T={}; shut((4.6,3,380,'choose',0)); print('ready',flush=True)
    J=[(b,D,a,h,sd) for sd in(0,1) for b,D,a in((4.6,3,380),(4.4,3,392),(4.0,3,392)) for h in WAYS]
    with Pool(2) as p:
        for r in p.imap(shut,J):
            q,H,W,C,say,_=r; T[q]=r[1:]; print('start %.1f m%d sd%d %-7s| touch %s | most tail: him %3.0f me %3.0f | walls %s | speed at the end him %.0f me %.0f, I am %+.0f m, side me %+.1f him %+.1f |'%(q[0],700+2*q[2],q[4],q[3],'%.1f at %+.1f'%(max(h[1] for h in H),H[0][2]) if H else '-',abs(C[:,2]).max(),abs(C[:,6]).max(),W[:1],C[-1,1],C[-1,5],C[-1,8]-C[-1,4],C[-1,7],C[-1,3]),say,flush=True)
    pickle.dump(T,open(S+'drill8.pkl','wb')); print('ALL')
