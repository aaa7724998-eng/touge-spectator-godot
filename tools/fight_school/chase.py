from think import *
DP=.05
@nb.njit(cache=True)
def sep(x,y,p,X,Y,Q):
    """Metres between two cars (boxes 4.1 x 1.6), less than 0: they touch."""
    if abs(x-X)+abs(y-Y)>14: return 9.
    best=-9.; c,s,C,S_=np.cos(p),np.sin(p),np.cos(Q),np.sin(Q); dx,dy=X-.05*C-x+.05*c,Y-.05*S_-y+.05*s
    for ax,ay in((c,s),(-s,c),(C,S_),(-S_,C)):
        r=2.05*abs(c*ax+s*ay)+.8*abs(-s*ax+c*ay)+2.05*abs(C*ax+S_*ay)+.8*abs(-S_*ax+C*ay); best=max(best,abs(dx*ax+dy*ay)-r)
    return best
@nb.njit(cache=True)
def guess(s,v,la,cx,cy,h,k,F,secs):
    """Where the driver behind thinks the car ahead will be: on the usual line, as much slower as it is now."""
    M=int(secs/DP)+3; P=np.zeros((M,5)); i=min(int(s),len(k)-3); t=s-i; ratio=min(max(v/(F[0,i]+t*(F[0,i+1]-F[0,i])),.5),1.1); d=la-(F[3,i]+t*(F[3,i+1]-F[3,i]))
    for m in range(M):
        i=min(int(s),len(k)-3); t=min(s-i,1.); l=F[3,i]+t*(F[3,i+1]-F[3,i])+d*np.exp(-m*DP/1.5); hd=h[i]+t*(h[i+1]-h[i]); x=cx[i]+t*(cx[i+1]-cx[i]); y=cy[i]+t*(cy[i+1]-cy[i]); w=(F[0,i]+t*(F[0,i+1]-F[0,i]))*ratio
        P[m]=np.array([x-l*np.sin(hd),y+l*np.cos(hd),hd+F[4,i]+t*(F[4,i+1]-F[4,i]),s,w]); s=min(s+w*DP/2/(1-l*k[i]),len(k)-2.)
    return P
@nb.njit(cache=True)
def go2(z,j,secs,p,gears,curve,ga,cx,cy,h,k,up,W,F,K,off,lead,row,out,no,every,wt,P,follow,near):
    """go(), with a car on the road. follow: keep behind it. Returns also the least distance, how far over the edge, who is ahead."""
    N=int(secs/DT); per=60/(2*np.pi*.31)*gears*4.55; bad=0.; least=9.; worst=-9.; adv=0.
    for n in range(N):
        if n%8==0:
            j,s,f=look_(z,cx,cy,h,k,j)
            if s>=777: break
            q=n*DT/DP; m=min(int(q),len(P)-2); q=min(q-m,1.); L=P[m]+q*(P[m+1]-P[m]); adv=2*(s-L[3]); d=sep(z[0],z[1],z[2],L[0],L[1],L[2]); least=min(least,d)
            i=min(int(s),len(k)-2); t=s-i; u0=u1=0.; slow=0.
            if follow and adv<0:
                vr=F[0,i]+t*(F[0,i+1]-F[0,i]); room=-adv-4.1-near; slow=max(vr-max(L[4]+1.6*room,3.),0.)
            for a in range(8):
                e=f[a]-(F[a,i]+t*(F[a,i+1]-F[a,i]))
                if a==0: e+=slow; ev=e
                elif a==5: e+=slow
                elif a==1: eb=e
                elif a==3: el=e
                u0-=K[i,0,a]*e; u1-=K[i,1,a]*e
            x=n*DT/.2; ki=min(int(x),4); kt=min(x-ki,1.); o0=off[0,ki]+kt*(off[0,ki+1]-off[0,ki]); o1=off[1,ki]+kt*(off[1,ki+1]-off[1,ki])
            sl=min(s+lead*f[0]/2,len(k)-2.); i2=int(sl); t2=sl-i2; ps=min(s+.06*f[0]/2,len(k)-2.); i3=int(ps); t3=ps-i3
            st=min(max(F[6,i2]+t2*(F[6,i2+1]-F[6,i2])+u0+o0,-.63),.63); pe=F[7,i3]+t3*(F[7,i3+1]-F[7,i3])+u1+o1
            over=abs(f[3])+.82*abs(np.cos(f[4]))+2*abs(np.sin(f[4]))-W[i]/2-.1; worst=max(worst,over)
            bad+=8*DT*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el+wt[3]*(max(over,0.)*20)**2+(1000. if abs(f[1])>1.7 else 0.)+(12*max(.6-d,0.))**2)
            g=int(z[28])
            if g>1 and z[29]<=0 and (z[8]+z[9])/2*per[g-1]<7000 and f[0]*per[g-1]<7000: z[28]=g-1
        tc.step(z,np.array([st-(z[35]-tc.STEER_DAMP*z[34])/2500,min(max(pe,0.),1.),min(max(-pe,0.),1.),0.,0.,1.]),p,gears,curve,ga,up[i],row,h[i])
        if every and n%every==0 and no<len(out): out[no,:31]=row; out[no,31]=s; out[no,32]=f[3]; no+=1
    if s<777: bad+=.3*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el)
    return j,s,no,bad,least,worst,adv
def gains(n):
    fn=KS+'K_%s_%d_%.2f_%g_%g_%g.npy'%(n,*CFG)
    try: return np.load(fn)
    except OSError: trial((n,3,.1,.5,2,2,(0.,1.,0.))); return np.load(fn)
class Lead:      # a recorded drive on the clock
    def __init__(s,o,a,R=None):
        s.t0=np.interp(a,o[:,31],o[:,0]); q=o[-1]; E=[]
        for n in range(1,31):      # past the end of the recording it rolls on along the road
            e=q.copy(); t=n*.1; e[0]+=t; e[31]=min(q[31]+q[4]/3.6*t/2,779); u=np.arange(780); h=np.interp(e[31],u,R['h']); e[1]=np.interp(e[31],u,R['cx'])-e[32]*np.sin(h); e[2]=np.interp(e[31],u,R['cy'])+e[32]*np.cos(h); e[3]=h; E.append(e)
        s.o=np.vstack([o]+E)
    def at(s,t): return [float(np.interp(t+s.t0,s.o[:,0],s.o[:,c])) for c in(1,2,3,31,4,32)]     # x y heading node km/h lat
def chase(leader,mine='four@.95',gap=1.,a=173,b=726,N=40,rounds=2,secs=.9,seed=0,near=1.2,look=3.5,verbose=False):
    LN=[prep(n) for n in(mine,'left@.95','right@.95')]; KK=[gains(n) for n in(mine,'left@.95','right@.95')]; ld=Lead(leader,a,LN[0]); rng=np.random.default_rng(seed); R=LN[0]; c=place(R,a); z=c.z; out=np.zeros((14000,33)); no=0; j=a-1
    A=lambda m:(np.ones(4),R['cx'],R['cy'],R['h'],R['k'],R['up'],R['W'],LN[m]['F'],KK[m]); row=c.row; junk=np.zeros((1,33)); jr=np.zeros_like(row); off=np.zeros((2,6)); sig0=np.array([[.05],[.25]]); s=a; mode=0; say=[]; tick=0; touch=9.; ahead=False; D=[]
    while s<b and abs(np.arctan2(z[4],z[3]))<2 and z[30]<100:
        x,y,h,sl,kmh,la=ld.at(z[30]+gap); P=guess(sl,kmh/3.6,la,R['cx'],R['cy'],R['h'],R['k'],LN[0]['F'],max(look,secs)); behind=2*(sl-s)
        if behind<-5 and mode: mode=0; say.append('%.1f s metre %.0f: past, back on the usual line'%(z[30],700+2*s))
        if tick%3==0 and -5<behind<22 and not (mode and behind<1):
            best=None
            for m in(1,2):
                r=go2(z.copy(),j,look,*c.p,*A(m),np.zeros((2,6)),.1,jr,junk,0,0,WT,P,False,near)
                D.append((700+2*s,m,r[4],r[5],r[6]))
                if r[4]>.25 and r[5]<.25 and r[6]>1. and (best is None or r[6]>best[1]): best=(m,r[6])
            new=best[0] if best else (0 if behind>4.5 else mode)
            if new!=mode: say.append('%.1f s metre %.0f: %s, %.1f m behind'%(z[30],700+2*s,('gives up','goes left','goes right')[new],behind-4.1)); mode=new
        m=off.copy(); sg=np.repeat(sig0,6,1); bst=(1e18,off); Am=A(mode)
        for q in range(rounds):
            C=m+sg*rng.standard_normal((N,2,6)); C[0]=m; C[1]=0; C[2:8]=m; C[2:8,1]=np.array([1.5,.8,.4,-.4,-.8,0])[:,None]; C[7]=0; C[7,1,:3]=1.2; B=np.array([go2(z.copy(),j,secs,*c.p,*Am,x_,.1,jr,junk,0,0,WT,P,mode==0,near)[3]+.02*((x_/sig0)**2).sum() for x_ in C]); o=np.argsort(B)
            if B[o[0]]<bst[0]: bst=(B[o[0]],C[o[0]])
            m=C[o[:5]].mean(0); sg=C[o[:5]].std(0)+.1*sig0
        off=bst[1]; real=np.array([[*ld.at(z[30]+gap+i*DP)[:4],ld.at(z[30]+gap+i*DP)[4]/3.6] for i in range(4)])
        r=go2(z,j,.1,*c.p,*Am,off,.1,row,out,no,20,WT,P,mode==0,near); j,s,no=r[:3]
        x,y,h,sl,kmh,la=ld.at(z[30]+gap); d=sep(z[0],z[1],z[2],x,y,h); touch=min(touch,d); t6=np.arange(6)*.2+.1; off=np.array([np.interp(t6,np.arange(6)*.2,o) for o in off]); tick+=1
    return out[:no],say,touch,D
def one2(j):
    who,mine,gap,sd=j; L=np.load(S+'th_%s_0.npy'%who); o,say,touch,D=chase(L,mine,gap,seed=sd); np.save(S+'ch_%s_%s_%.1f_%d.npy'%(who,mine,gap,sd),o); return j,o,say,touch,D
def result(j,o,L,say,touch,D):
    s=o[:,31]; tl=lambda q:np.interp(q,L[:,31],L[:,0])-np.interp(173,L[:,31],L[:,0]); S1=np.arange(180,min(s[-1],725.5),30); G=[np.interp(q,s,o[:,0])+j[2]-tl(q) for q in S1]; print(j,'to %.0f, gaps'%s[-1],' '.join('%.2f'%g for g in G),'| closest %.2f m |'%touch,'; '.join(say)); D=np.array(D)
    if len(D): 
        ok=D[(D[:,2]>.25)&(D[:,3]<.25)]; print('    looked for a way past %d times; clear roads %d, best ends %.1f m ahead'%(len(D),len(ok),ok[:,4].max() if len(ok) else np.nan),flush=True)
if __name__=='__main__':
    for n in('left@.95','right@.95'): gains(n)
    import time; t0=time.time(); L=np.load(S+'th_grip@.95_0.npy'); chase(L,b=173.5); print('compiled %.0f s'%(time.time()-t0),flush=True)
    J=[('grip@.95','four@.95',float(g),0) for g in sys.argv[1:]]
    with Pool(4) as p:
        for r in p.imap_unordered(one2,J): result(r[0],r[1],np.load(S+'th_%s_0.npy'%r[0][0]),*r[2:])
    print('ALL')
