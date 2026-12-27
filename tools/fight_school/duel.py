from chase import *
@nb.njit(cache=True)
def go3(z,j,t0,secs,p,gears,curve,ga,cx,cy,h,k,up,W,F,K,off,row,out,no,every,wt,P,P2,side,follow,near):
    """One driver for secs on, with another car on the road. P: where the other is thought to go; P2: where he goes once he has to
    leave room (side: I am going for the left -1 or the right +1; from the moment my nose is beside his rear wheel)."""
    lead,foresee=(.1,.06) if len(wt)<10 or wt[9]<2 else (.01,.01); N=int(round(secs/DT)); n0=int(round(t0/DT)); per=60/(2*np.pi*.31)*gears*4.55; bad=0.; least=9.; worst=-9.; adv=0.; since=-1.; st=pe=0.; ev=eb=el=0.; s=0.; i=0; close=wt[4] if len(wt)>4 else 0.; brk=wt[5] if len(wt)>5 else 1.; spare=wt[6] if len(wt)>6 else 0.; way=0.; feel=wt[7] if len(wt)>7 else 0.; foot=wt[8] if len(wt)>8 else 1.; hold=wt[9] if len(wt)>9 else 1.      # foot: the brake gets so many times what he meant to give (nerves.py). feel: how much he hates a front wheel that stands. close: what a wasted metre behind him costs; brk: how much of the old careful distance; spare: share of the speed kept in reserve that he may use to catch up
    for n in range(N):
        tn=t0+n*DT
        if n%8==0:
            j,s,f=look_(z,cx,cy,h,k,j)
            if s>=len(k)-3: break
            q=tn/DP; m=min(int(q),len(P)-2); q=min(q-m,1.); L=P[m]+q*(P[m+1]-P[m]); adv=2*(s-L[3])
            if side!=0 and since<0 and adv>-3.3: since=tn
            if since>=0:
                g=min((tn-since)/.7,1.); L=L+g*(P2[m]+q*(P2[m+1]-P2[m])-L); adv=2*(s-L[3])
            d=sep(z[0],z[1],z[2],L[0],L[1],L[2]); least=min(least,d)
            i=min(int(s),len(k)-2); t=s-i; u0=u1=0.; slow=0.
            if follow and adv<0:
                vr=F[0,i]+t*(F[0,i+1]-F[0,i]); room=-adv-4.1-near; slow=brk*max(vr-max(L[4]+1.6*room,3.),0.); way=max(-adv-4.1-near,0.); bad+=8*DT*close*way
            for a in range(8):
                e=f[a]-(F[a,i]+t*(F[a,i+1]-F[a,i]))
                if a==0:
                    e+=slow; ev=e
                    if close>0 and follow and adv<0: e=e-spare*f[0]*min(way/2.,1.); ev=e
                elif a==5: e+=slow
                elif a==1: eb=e
                elif a==3: el=e
                u0-=K[i,0,a]*e; u1-=K[i,1,a]*e
            x=tn/.2; ki=min(int(x),4); kt=min(x-ki,1.); o0=off[0,ki]+kt*(off[0,ki+1]-off[0,ki]); o1=off[1,ki]+kt*(off[1,ki+1]-off[1,ki])
            sl=min(s+lead*f[0]/2,len(k)-2.); i2=int(sl); t2=sl-i2; ps=min(s+foresee*f[0]/2,len(k)-2.); i3=int(ps); t3=ps-i3
            st=min(max(F[6,i2]+t2*(F[6,i2+1]-F[6,i2])+u0+o0,-.63),.63); pe=F[7,i3]+t3*(F[7,i3+1]-F[7,i3])+u1+o1
            if pe<0: pe*=foot
            over=abs(f[3])+.82*abs(np.cos(f[4]))+2*abs(np.sin(f[4]))-W[i]/2-.1; worst=max(worst,over)
            bad+=8*DT*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el+wt[3]*(max(over,0.)*20)**2+(1000. if abs(f[1])>1.7 else 0.)+(12*max(.5-d,0.))**2)
            if feel>0 and n>8: bad+=8*DT*feel*min(max(max(row[16],row[17])-1.3,0.),1.)
            g=int(z[28])
            if g>1 and z[29]<=0 and (z[8]+z[9])/2*per[g-1]<7000 and f[0]*per[g-1]<7000: z[28]=g-1
        tc.step(z,np.array([st-((z[35]-tc.STEER_DAMP*z[34])/2500 if hold<2 else 0.),min(max(pe,0.),1.),min(max(-pe,0.),1.),0.,0.,hold]),p,gears,curve,ga,up[i],row,h[i])
        if every and (n0+n)%every==0 and no<len(out): out[no,:31]=row; out[no,31]=s; out[no,32]=f[3]; no+=1
    if follow and adv<0: bad+=.5*close*way
    if s<len(k)-3: bad+=.3*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el)
    return j,s,no,bad,least,worst,adv
import pickle,os
RUB=.9      # a car against a steel rail. Two crash tests of a small car, 97 km/h at 25 degrees: out again at 47 and 50 (TTI 9-1002-4, 405160-20)
SCRAPE=.6      # car against car (side swipe studies: .3 to 1.1, .6 is what they reckon with)
NOBODY=np.zeros((90,5)); NOBODY[:,3]=-900
LANES={'four@.95':('left@.95','right@.95'),'grip@.95':('gleft@.95','gright@.95')}
SIG=np.array([[.05],[.25]]); BEND=[(i,jj,np.sign(d0)) for i,jj,d0 in []]
class Driver:
    LIFT=True       # a front wheel stands: the foot comes off for a moment and goes back (lock_duel.py)
    WT=np.array([*WT,3.,.3,.02,10.])      # stays on his bumper: a wasted metre costs, brakes when he does, uses the reserve to catch up (follow.py); hates a front wheel that stands
    def __init__(s,name,a,seed,near=.5):
        s.name=name; s.LN=[prep(n) for n in(name,*LANES[name])]; s.KK=[gains(n) for n in(name,*LANES[name])]; s.R=s.LN[0]; s.c=place(s.R,a); s.z=s.c.z; s.row=s.c.row; s.j=a-1; s.s=float(a); s.lat=float(s.R['F'][3][a]); s.out=np.zeros((14000,33)); s.no=0; s.off=np.zeros((2,6)); s.mode=0; s.side=0; s.rng=np.random.default_rng(seed); s.near=near; s.say=[]; s.blocked=-1; s.tick=0; s.why='line'; s.told=False
        R=s.R; s.G=(R['cx'],R['cy'],R['h'],R['k']); s.junk=np.zeros((1,33)); s.jr=np.zeros_like(s.row); s.old=[]
        s.bends=[(i,jj,1 if R['k'][(i+jj)//2]>0 else -1) for i,jj,Rr,d in bends(R['q']) if d>100]      # + turns right
        fn=S+'drill1_%s.pkl'%name; s.T=pickle.load(open(fn,'rb')) if os.path.exists(fn) else None; s.F=s.LN[0]['F']; s.K=s.KK[0]
    def plan(s,m,far=8):
        """The way from the line he is on to line m, as practised (drill1): where it can be done, over how many metres. None: not here."""
        x=s.mode; n=s.s
        if x==m: return s.F,s.K
        for d in range(0,far+1,2):
            k=182+15*int(round((min(max(n+d,182),677)-182)/15)); t=s.T[x,m,k][0]
            if t:
                a=n+d+1; D=t[0]/2; w=np.clip((np.arange(780)-a)/D,0,1); w=w*w*(3-2*w); X,Y=s.F,s.LN[m]['F']; F=X*(1-w)+Y*w; F[4]+=np.gradient(w)/2*(Y[3]-X[3]); q=(w>0)&(w<1); F[0]=np.where(q,np.minimum(X[0],Y[0]),F[0]); F[5]=np.where(q,np.minimum(X[5],Y[5]),F[5])
                return F,s.K*(1-w[:,None,None])+s.KK[m]*w[:,None,None]
        return None
    def A(s,m): R=s.R; return (np.ones(4),*s.G,R['up'],R['W'],*m)
    def sees(s,o,t):      # what is known of the other one: where he is, how fast, how far across
        v=float(np.hypot(o.z[3],o.z[4])); s.adv=2*(s.s-o.s); g=lambda F,la: guess(min(o.s,776.),v,la,*s.G,F,4.)
        s.P=g(s.LN[0]['F'],o.lat); s.P2={-1:g(s.LN[2]['F'],o.lat),1:g(s.LN[1]['F'],o.lat)}      # I am left: he goes right
    def tell(s,t,x): s.say.append((round(t,1),700+2*s.s,s.name[:4],x,round(s.adv,1)))
    def decide(s,o,t):
        new=s.mode; a=s.adv; s.tick+=1
        beside=abs(a)<3.3 or (s.side!=0 and abs(a)<4.6)
        if beside:
            if s.side==0:
                s.side=-1 if s.lat<o.lat else 1; s.tell(t,'side by side, keeps %s'%('left' if s.side<0 else 'right'))
            new=1 if s.side<0 else 2; s.why='beside'
        else:
            if s.side!=0: s.tell(t,'clear: '+('ahead' if a>0 else 'behind')); s.side=0; new=0; s.why='line'
            if a<0:
                if s.why=='block': new=0; s.why='line'
                if -26<a and s.tick%3==0:
                    best=None
                    for m in(1,2):
                        way=s.plan(m)
                        if way is None: continue
                        r=go3(s.z.copy(),s.j,0.,3.2,*s.c.p,*s.A(way),np.zeros((2,6)),s.jr,s.junk,0,0,WT,s.P,s.P2[-1 if m==1 else 1],-1 if m==1 else 1,False,s.near)
                        if r[4]>.2 and r[5]<.25 and r[6]>-2.5 and (best is None or r[6]>best[1]): best=(m,r[6])
                    if best and s.why!='go': new=best[0]; s.why='go'; s.miss=0; s.tell(t,'goes for the '+('left' if new==1 else 'right')+', hopes for %.1f'%best[1])
                    elif s.why=='go' and not best:
                        s.miss+=1
                        if s.miss>=3: new=0; s.why='line'; s.tell(t,'gives up')
                    elif best: s.miss=0
            else:
                nx=[b for b in s.bends if b[1]>s.s]; b=nx[0] if nx else None
                if s.why=='go': new=0; s.why='line'
                if s.why=='block' and (b is None or b[0]!=s.blocked or s.s>(b[0]+b[1])/2): new=0; s.why='line'
                if b and s.why=='line' and b[0]!=s.blocked and 0<b[0]-s.s<45 and a<13 and (o.lat-s.lat)*b[2]>.9:      # he looks at the inside: one move, once a bend
                    s.blocked=b[0]; new=2 if b[2]>0 else 1; s.why='block'; s.tell(t,'shuts the inside')
        if new!=s.mode:      # he changes only where he has practised it
            way=s.plan(new)
            if way is None:
                if s.why in('block','go'): s.why='line' if s.mode==0 else s.why
                if s.side==0 or not s.told: s.tell(t,'cannot change here'); s.told=True
            else: s.F,s.K=way; s.mode=new; s.told=False
    def think(s):
        if s.adv>3.3 and s.side==0: s.P=NOBODY; s.P2={-1:NOBODY,1:NOBODY}      # whoever is still behind his rear wheel is no business of his
        follow=s.adv<0 and s.why=='line'; side={'go':-1 if s.mode==1 else 1,'beside':s.side}.get(s.why,0); P2=s.P2[side or 1]; m=s.off.copy(); sg=np.repeat(SIG,6,1); bst=(1e18,s.off); Am=s.A((s.F,s.K)); s.args=(P2,side,follow)
        for q in range(2):
            C=m+sg*s.rng.standard_normal((40,2,6)); C[0]=m; C[1:8]=m; C[1]=0; C[2:7,1]=np.array([1.5,.8,.4,-.4,-.8])[:,None]; C[7]=0; C[7,1,:3]=1.2
            if s.LIFT:      # a wheel stands: the foot comes off for a moment and goes back. Only one more thing to try, he decides
                for w,(base,up) in enumerate(((m,(.9,.2)),(0,(.9,.2)),(0,(.5,.1)),(0,(.9,.6)),(m,(.5,.1)))): C[8+w]=base; C[8+w,1]+=.12*(w>1); C[8+w,1,0]+=up[0]; C[8+w,1,1]+=up[1]
            B=np.array([go3(s.z.copy(),s.j,0.,1.3,*s.c.p,*Am,x,s.jr,s.junk,0,0,s.WT,s.P,P2,side,follow,s.near)[3]+.02*((x/SIG)**2).sum() for x in C]); o=np.argsort(B)
            if B[o[0]]<bst[0]: bst=(B[o[0]],C[o[0]])
            m=C[o[:5]].mean(0); sg=C[o[:5]].std(0)+.1*SIG
        s.off=bst[1]
    def drive(s,t0,secs):
        P2,side,follow=s.args; s.j,s.s,s.no=go3(s.z,s.j,t0,secs,*s.c.p,*s.A((s.F,s.K)),s.off,s.row,s.out,s.no,20,s.WT,s.P,P2,side,follow,s.near)[:3]; _,_,f=look_(s.z,*s.G,s.j); s.lat=float(f[3])
    def shift(s): t6=np.arange(6)*.2+.1; s.off=np.array([np.interp(t6,np.arange(6)*.2,o) for o in s.off])
def bump(a,b):
    """Two cars that touch push each other apart: equal and opposite, at the corner that is inside the other car."""
    A,B=a.z,b.z; box=lambda z:(np.array([z[0]-.05*np.cos(z[2]),z[1]-.05*np.sin(z[2])]),np.array([[np.cos(z[2]),np.sin(z[2])],[-np.sin(z[2]),np.cos(z[2])]])); (ca,Ra),(cb,Rb)=box(A),box(B); H=np.array([2.05,.8]); best=(-9,None)
    for n in (*Ra,*Rb):
        d=(cb-ca)@n; r=(H*abs(Ra@n)).sum()+(H*abs(Rb@n)).sum(); g=abs(d)-r
        if g>best[0]: best=(g,n*np.sign(d))
    g,n=best
    if g>=0: return 0.
    corners=lambda c,R:[c+R.T@(H*np.array(q)) for q in((1,1),(1,-1),(-1,1),(-1,-1))]; inside=[p for p in corners(ca,Ra) if (abs(Rb@(p-cb))<=H+.02).all()]+[p for p in corners(cb,Rb) if (abs(Ra@(p-ca))<=H+.02).all()]; p=np.mean(inside,0) if inside else (ca+cb)/2
    va=Ra.T@A[3:5]; vb=Rb.T@B[3:5]; ra,rb=p-A[:2],p-B[:2]; cr=lambda w,r:np.array([-w*r[1],w*r[0]]); rel=((vb+cr(B[5],rb))-(va+cr(A[5],ra)))@n; ma=mb=a.c.m['mass'] if isinstance(a.c.m,dict) and 'mass' in a.c.m else 940.; I=1.46*ma; xa,xb=ra[0]*n[1]-ra[1]*n[0],rb[0]*n[1]-rb[1]*n[0]; J=0.
    if rel<0: J=-1.2*rel/(1/ma+1/mb+xa*xa/I+xb*xb/I); va-=J*n/ma; vb+=J*n/mb; A[5]-=J*xa/I; B[5]+=J*xb/I; k=np.array([-n[1],n[0]]); go=((vb+cr(B[5],rb))-(va+cr(A[5],ra)))@k; ya,yb=ra[0]*k[1]-ra[1]*k[0],rb[0]*k[1]-rb[1]*k[0]; T=-np.sign(go)*min(SCRAPE*J,abs(go)/(1/ma+1/mb+ya*ya/I+yb*yb/I)); va-=T*k/ma; vb+=T*k/mb; A[5]-=T*ya/I; B[5]+=T*yb/I; A[3:5]=Ra@va; B[3:5]=Rb@vb
    A[:2]+=g*n/2; B[:2]-=g*n/2; return J/ma
def wall(a):
    """The barrier at the edge of the road: it gives way to nobody, and it rubs."""
    z=a.z; R=a.R; hit=0.; i=int(min(a.s,len(R['k'])-2)); c,s_=np.cos(z[2]),np.sin(z[2])
    for x,y in((2.0,.8),(2.0,-.8),(-2.1,.8),(-2.1,-.8)):
        p=np.array([x*c-y*s_,x*s_+y*c]); w=z[:2]+p; best=None
        for q in range(max(i-3,0),min(i+4,len(R['k'])-1)):
            d=w-np.array([R['cx'][q],R['cy'][q]]); al=d[0]*np.cos(R['h'][q])+d[1]*np.sin(R['h'][q])
            if best is None or abs(al)<abs(best[0]): best=(al,-d[0]*np.sin(R['h'][q])+d[1]*np.cos(R['h'][q]),q)
        al,la,q=best; hd=R['h'][q]+al/2*(R['h'][q+1]-R['h'][q]); la-=al*al*R['k'][q]/2; deep=abs(la)-R['W'][q]/2
        if deep<=0: continue
        n=-np.sign(la)*np.array([-np.sin(hd),np.cos(hd)]); t=np.array([np.cos(hd),np.sin(hd)]); M=np.array([[np.cos(z[2]),-np.sin(z[2])],[np.sin(z[2]),np.cos(z[2])]]); v=M@z[3:5]; u=v+z[5]*np.array([-p[1],p[0]]); xn=p[0]*n[1]-p[1]*n[0]; xt=p[0]*t[1]-p[1]*t[0]; I=1.46
        z[:2]+=n*deep
        if u@n<0:
            J=-1.15*(u@n)/(1+xn*xn/I); Jt=-np.sign(u@t)*min(RUB*J,abs(u@t)/(1+xt*xt/I)); v+=J*n+Jt*t; z[5]+=(J*xn+Jt*xt)/I; z[3:5]=M.T@v; hit=max(hit,J)
    return hit
def duel(front,back,gap=.6,seed=0,a=173,b=726):
    f=Driver(front,a,seed); g=Driver(back,a,seed+100); t=0.; f.adv=99.; hits=[]; f.P=np.zeros((90,5)); f.P[:,3]=-900; f.P2={-1:f.P,1:f.P}
    while t<gap-1e-6: f.think(); [f.drive(i*.01,.01) for i in range(10)]; f.shift(); t+=.1
    clock=[]
    while max(f.s,g.s)<b+20 and min(f.s,g.s)<b and t<110:
        for x,y in((f,g),(g,f)): x.sees(y,t)
        for x,y in((f,g),(g,f)): x.decide(y,t); x.think()
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01); J=bump(f,g)
            for w in(f,g):
                q=wall(w)
                if q>.3: hits.append((round(t+i*.01,2),'WALL '+w.name[:4]+' m%.0f'%(700+2*w.s),round(q*3.6,1)))
            if J>0: hits.append((round(t+i*.01,2),700+2*max(f.s,g.s),round(J*3.6,1)))
        f.shift(); g.shift(); t+=.1; clock.append((t,f.s,g.s,f.lat,g.lat,sep(*f.z[:3],*g.z[:3]),f.mode,g.mode))
        if min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))<1.5 or max(f.s,g.s)>775: break
    return f,g,hits,np.array(clock)
def one3(j):
    fr,ba,gap,sd=j; f,g,H,C=duel(fr,ba,gap,sd); n=S+'du_%s_%s_%.1f_%d'%(fr,ba,gap,sd); np.save(n+'_f.npy',f.out[:f.no]); np.save(n+'_b.npy',g.out[:g.no]); np.save(n+'_c.npy',C); return j,sorted(f.say+g.say),H,C
def show(j,say,H,C,every=True):
    sw=int((np.diff(np.sign(C[:,1]-C[:,2]+1e-9))!=0).sum()); al=abs(C[:,1]-C[:,2])*2<4.1; wl=[h for h in H if type(h[1])==str]; H=[h for h in H if type(h[1])!=str]; print('=== %s ends at %.0f / %.0f, lead changes %d, beside %.1f s, hits %d (hardest %.1f km/h), at the end the front starter is %+.1f m'%(j,700+2*C[-1,1],700+2*C[-1,2],sw,al.sum()*.1,len(H),max([h[2] for h in H],default=0),2*(C[-1,1]-C[-1,2])))
    if every:
        for x in say: print('   %.1f s m%.0f %s %s (%.1f)'%x)
    print('   hits:',H[:8],'walls: %d'%len(wl),sorted(wl,key=lambda h:-h[2])[:4],flush=True)
if __name__=='__main__':
    for v in LANES.values(): [gains(n) for n in v]
    import time; t0=time.time(); duel('grip@.95','four@.95',.1,b=174); print('compiled %.0f'%(time.time()-t0),flush=True)
    J=[('grip@.95','four@.95',float(q.split(':')[0]),int(q.split(':')[1])) if q[0]!='r' else ('four@.95','grip@.95',float(q[1:].split(':')[0]),int(q.split(':')[1])) for q in sys.argv[1:]]
    with Pool(4) as p:
        for r in p.imap_unordered(one3,J): show(*r)
    print('ALL')
