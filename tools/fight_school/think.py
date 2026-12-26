from drivelap import *
CFG=(3,.1,.5,2,2)
@nb.njit(cache=True)
def go(z,j,secs,p,gears,curve,ga,cx,cy,h,k,up,W,F,K,off,lead,row,out,no,every,wt):
    """secs on from here with the lap's hands, corrections K and what the driver decided (off: 6 moments 0.2 s apart). Returns how bad."""
    N=int(secs/DT); per=60/(2*np.pi*.31)*gears*4.55; bad=0.
    for n in range(N):
        if n%8==0:
            j,s,f=look_(z,cx,cy,h,k,j)
            if s>=777: break
            i=min(int(s),len(k)-2); t=s-i; u0=u1=0.
            for a in range(8):
                e=f[a]-(F[a,i]+t*(F[a,i+1]-F[a,i])); u0-=K[i,0,a]*e; u1-=K[i,1,a]*e
                if a==0: ev=e
                elif a==1: eb=e
                elif a==3: el=e
                elif a==4: ex=e
            x=n*DT/.2; ki=min(int(x),4); kt=min(x-ki,1.); o0=off[0,ki]+kt*(off[0,ki+1]-off[0,ki]); o1=off[1,ki]+kt*(off[1,ki+1]-off[1,ki])
            sl=min(s+lead*f[0]/2,len(k)-2.); i2=int(sl); t2=sl-i2; ps=min(s+.06*f[0]/2,len(k)-2.); i3=int(ps); t3=ps-i3
            st=min(max(F[6,i2]+t2*(F[6,i2+1]-F[6,i2])+u0+o0,-.63),.63); pe=F[7,i3]+t3*(F[7,i3+1]-F[7,i3])+u1+o1
            over=abs(f[3])+.82*abs(np.cos(f[4]))+2*abs(np.sin(f[4]))-W[i]/2-.1
            bad+=8*DT*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el+wt[3]*(max(over,0.)*20)**2+(1000. if abs(f[1])>1.7 else 0.)+(0.*ex))
            g=int(z[28])
            if g>1 and z[29]<=0 and (z[8]+z[9])/2*per[g-1]<7000 and f[0]*per[g-1]<7000: z[28]=g-1
        tc.step(z,np.array([st-(z[35]-tc.STEER_DAMP*z[34])/2500,min(max(pe,0.),1.),min(max(-pe,0.),1.),0.,0.,1.]),p,gears,curve,ga,up[i],row,h[i])
        if every and n%every==0 and no<len(out): out[no,:31]=row; out[no,31]=s; out[no,32]=f[3]; no+=1
    if s<777: bad+=.3*(wt[0]*ev*ev+wt[1]*eb*eb+wt[2]*el*el)
    return j,s,no,bad
WT=np.array([1/.8**2,1/.07**2,1/.3**2,1.])
def think(R,K,a=172,b=726,N=40,rounds=2,secs=.9,every=20,seed=0,wt=WT,lead=.1,keep=5):
    rng=np.random.default_rng(seed); c=place(R,a); z=c.z; out=np.zeros((14000,33)); no=0; j=a-1; A=(np.ones(4),R['cx'],R['cy'],R['h'],R['k'],R['up'],R['W'],R['F'],K); row=c.row; junk=np.zeros((1,33)); off=np.zeros((2,6)); sig0=np.array([[.05],[.25]]); jr=np.zeros_like(row); s=a; Off=[]
    while s<b and abs(np.arctan2(z[4],z[3]))<2 and z[30]<120:
        m=off.copy(); sg=np.repeat(sig0,6,1); best=(1e18,off)
        for q in range(rounds):
            C=m+sg*rng.standard_normal((N,2,6)); C[0]=m; C[1]=0; B=np.array([go(z.copy(),j,secs,*c.p,*A,x,lead,jr,junk,0,0,wt)[3]+.02*((x/sig0)**2).sum() for x in C]); o=np.argsort(B)
            if B[o[0]]<best[0]: best=(B[o[0]],C[o[0]])
            m=C[o[:keep]].mean(0); sg=C[o[:keep]].std(0)+.1*sig0
        off=best[1]; j,s,no,_=go(z,j,.1,*c.p,*A,off,lead,row,out,no,every,wt); Off.append(off[:,0]); x=np.arange(6)*.2+.1; off=np.array([np.interp(x,np.arange(6)*.2,o) for o in off])
    return out[:no],np.array(Off)
def tell(n,R,out):
    s=out[:,31]; i=np.clip(s.astype(int),0,778); xi=out[:,3]-R['h'][i]; ov=abs(out[:,32])+.82*abs(np.cos(xi))+2*abs(np.sin(xi))-R['W'][i]/2; la=np.interp(s,np.arange(780),R['F'][3]); be=np.interp(s,np.arange(780),R['F'][1]); lap=np.interp(724,np.arange(780),np.r_[0,np.cumsum(R['q'].get('dt',2/R['o'][0])[:779])])-np.interp(200,np.arange(780),np.r_[0,np.cumsum((2/R['o'][0])[:779])])
    t=np.interp(724,s,out[:,0])-np.interp(200,s,out[:,0]) if s[-1]>724 else np.nan; print('%-14s to %.0f time %.2f | off middle %.2f most %.2f m | tail off middle %.1f most %.0f | edge %+.2f | tail most %.0f'%(n,s[-1],t,np.median(abs(out[:,32]-la)),abs(out[:,32]-la).max(),57.3*np.median(abs(out[:,5]-be)),57.3*abs(out[:,5]-be).max(),ov.max(),57.3*abs(out[:,5]).max()),flush=True)
def one(j):
    n,sd=j; R=prep(n); fn=KS+'K_%s_%d_%.2f_%g_%g_%g.npy'%(n,*CFG)
    try: K=np.load(fn)
    except OSError: trial((n,3,.1,.5,2,2,(0.,1.,0.))); K=np.load(fn)
    out,Off=think(R,K,seed=sd); np.save(S+'th_%s_%d.npy'%(n,sd),out); return n+' #%d'%sd,R,out
if __name__=='__main__':
    import time
    R=prep('grip@.95'); K=np.zeros((780,2,8)); think(R,K,b=172.5)
    with Pool(4) as p:
        for n,R,out in p.imap_unordered(one,[(m,sd) for m in sys.argv[1:] for sd in(0,1)]): tell(n,R,out)
    print('ALL')
