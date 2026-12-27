from sfread import *
import numba as nb, test_car as tc
from scipy.linalg import solve_discrete_are
DT=tc.DT
def prep(name,r='dry'): return made(road('down') if r=='dry' else surface(road('down'),r),*[np.load(S+'sf_%s_%s%s.npy'%(r,name,x)) for x in('','_w','_b')])
def made(q,o,w,b):      # any lap on any road
    k=np.array(q['curv']); k=np.convolve(np.pad(k,2,'edge'),np.ones(5)/5,'valid'); n=len(k)
    h=np.concatenate([[0],np.cumsum((k[1:]+k[:-1])/2*2)]); cx=np.concatenate([[0],np.cumsum(2*np.cos((h[1:]+h[:-1])/2))]); cy=np.concatenate([[0],np.cumsum(2*np.sin((h[1:]+h[:-1])/2))])
    P=q['model']['peak']; F=np.array([o[0],o[1],o[2],o[3],o[4],o[0]*(1+0*(w[2]+w[3])),o[5],o[6]-o[7]])
    al=[o[0]*np.cos(o[1])-o[2]*sd*q['model']['track_r']/2+w[j]*P*o[0] for j,sd in((2,-1),(3,1))]; F[5]=(al[0]+al[1])/2
    return dict(q=q,o=o,w=w,b=b,k=k,h=h,cx=cx,cy=cy,F=F,up=np.array(q['slope']),W=np.array(q['width']),P=P)
def place(R,i,df=None):      # the car standing in the lap at node i, each thing changed by df
    q,m=R['q'],R['q']['model']; f=R['F'][:,i].copy(); f0=f.copy(); f=f+(0 if df is None else df); c=tc.Car(m,q['engine'],f[0]*3.6,3 if R['o'][0,i]>28.8 else 2); z=c.z; h=R['h'][i]
    z[0],z[1]=R['cx'][i]-f[3]*np.sin(h),R['cy'][i]+f[3]*np.cos(h); z[2]=h+f[4]; z[3],z[4]=f[0]*np.cos(f[1]),f[0]*np.sin(f[1]); z[5]=f[2]; z[18:22]=R['b'][:,i]; z[24]=f[6]; z[25]=max(f[7],0); z[26]=max(-f[7],0)
    a,b=m['wheelbase']*(1-m['front_weight']),m['wheelbase']*m['front_weight']
    for j in range(4):
        sd=(m['track_f'] if j<2 else m['track_r'])/2*(1 if j%2 else -1); hx=z[3]-z[5]*sd; hy=z[4]+(a if j<2 else -b)*z[5]; cc,d=(np.cos(z[24]),np.sin(z[24])) if j<2 else (1,0); al,ac=hx*cc+hy*d,hy*cc-hx*d; z[6+j]=al+R['w'][j,i]*R['P']*f0[0]+(f[5]-f0[5] if j>1 else 0); n=np.hypot(al,ac); z[10+j]=(z[6+j]-al)/n; z[14+j]=-ac/n
    i0=max(i-1,0); dt=2/R['o'][0,i]; z[22]=(R['o'][0,min(i+1,R['o'].shape[1]-1)]-R['o'][0,i0])/2/dt/9.81+R['up'][i]; z[23]=R['o'][0,i]*R['o'][2,i]/9.81
    return c
@nb.njit(cache=True)
def look_(z,cx,cy,h,k,j):
    while j<len(k)-2:
        al=(z[0]-cx[j])*np.cos(h[j])+(z[1]-cy[j])*np.sin(h[j]); la=-(z[0]-cx[j])*np.sin(h[j])+(z[1]-cy[j])*np.cos(h[j]); al/=max(1-la*k[j],.2)
        if al<2: break
        j+=1
    al=min(max(al,-2.),2.); hd=h[j]+al/2*(h[j+1]-h[j]); s=j+al/2
    x0,y0=cx[j]+al*np.cos(h[j]),cy[j]+al*np.sin(h[j]); la=-(z[0]-cx[j])*np.sin(h[j])+(z[1]-cy[j])*np.cos(h[j])
    v=np.hypot(z[3],z[4]); xi=(z[2]-hd+np.pi)%(2*np.pi)-np.pi
    return j,s,np.array([v,np.arctan2(z[4],z[3]),z[5],la-0*k[j],xi,(z[8]+z[9])/2,z[24],z[25]-z[26]])
@nb.njit(cache=True)
def run(z,j,end,p,gears,curve,ga,cx,cy,h,k,up,F,K,du,wait,lead,row,out,every,hold,FEEL=np.array([0.,1.,0.])):
    """The lap's own hands and feet, plus what the driver puts right (K), wait seconds late."""
    n=0; ease=1.; m=int(wait/DT); buf=np.zeros((m+1,2)); per=60/(2*np.pi*.31)*gears*4.55; no=0
    while n<240000:
        j,s,f=look_(z,cx,cy,h,k,j)
        if s>=end or f[0]<3 or abs(f[1])>2.2: break
        i=min(int(s),len(k)-2); t=s-i; e=np.zeros(8)
        for a in range(8): e[a]=f[a]-(F[a,i]+t*(F[a,i+1]-F[a,i]))
        u=np.zeros(2)
        for a in range(8):
            u[0]-=K[i,0,a]*e[a]; u[1]-=K[i,1,a]*e[a]
        buf[n%(m+1)]=u; u=buf[(n+1)%(m+1)]
        sl=min(s+lead*f[0]/2,len(k)-2.); i2=int(sl); t2=sl-i2; ps=min(s+(.06 if hold<2 else lead)*f[0]/2,len(k)-2.); i3=int(ps); t3=ps-i3
        st=F[6,i2]+t2*(F[6,i2+1]-F[6,i2])+u[0]+du[0]; pe=F[7,i3]+t3*(F[7,i3+1]-F[7,i3])+u[1]+du[1]
        # the foot feels a front wheel stop turning and gives way until it turns again
        worst=min(z[6]/max(z[3],1.),z[7]/max(z[3],1.)); ease=max(ease-DT*FEEL[0],FEEL[1]) if worst<FEEL[2] and pe<0 else min(ease+DT*3,1.)
        if pe<0: pe*=ease
        g=int(z[28])
        if g>1 and z[29]<=0 and (z[8]+z[9])/2*per[g-1]<7000 and f[0]*per[g-1]<7000: z[28]=g-1
        st=min(max(st,-.63),.63)
        if 0<hold<2: st-=(z[35]-tc.STEER_DAMP*z[34])/2500      # the hands feel what the tires do to the wheel and lean against it
        tc.step(z,np.array([st,min(max(pe,0.),1.),min(max(-pe,0.),1.),0.,0.,hold]),p,gears,curve,ga,up[i],row,h[i])
        if every and n%every==0 and no<len(out): out[no,:31]=row; out[no,31]=s; out[no,32]=f[3]; no+=1
        n+=1
    return j,s,f,no
def drive(R,a,b,K,wait=.05,lead=.09,hold=1.,df=None,du=np.zeros(2),every=0,feel=(0.,1.,0.)):
    c=place(R,a,df); out=np.zeros((9000 if every else 1,33)); r=run(c.z,max(a-1,0),float(b),*c.p,R['left'][:,a] if 'left' in R else np.ones(4),R['cx'],R['cy'],R['h'],R['k'],R['up'],R['F'],K,du,wait,lead,c.row,out,every,hold,np.array(feel)); return r,out[:r[3]]
E0=np.array([.3,.01,.03,.1,.01,.3,.01,.05])
def lin(j):
    R,i,D,lead,hold=j; K0=np.zeros((len(R['k']),2,8)); A=np.zeros((8,8)); B=np.zeros((8,2))
    for c in range(8):
        d=np.zeros(8); d[c]=E0[c]; A[:,c]=(drive(R,i,i+D,K0,0.,lead,hold,d)[0][2]-drive(R,i,i+D,K0,0.,lead,hold,-d)[0][2])/2/E0[c]
    for c,e in((0,.01),(1,.05)):
        d=np.zeros(2); d[c]=e; B[:,c]=(drive(R,i,i+D,K0,0.,lead,hold,None,d)[0][2]-drive(R,i,i+D,K0,0.,lead,hold,None,-d)[0][2])/2/e
    return A,B
WX=1/np.array([.6,.05,.2,.2,.05,3.,.3,1.])**2; WU=1/np.array([.05,.35])**2
def teach(R,a,b,pool,D=1,lead=.09,hold=1.,wx=WX,wu=WU):
    N=list(range(a,b,D)); AB=pool.map(lin,[(R,i,D,lead,hold) for i in N],chunksize=8); P=np.diag(wx); K=np.zeros((len(R['k']),2,8))
    for i,(A,B) in reversed(list(zip(N,AB))):
        Ru=np.diag(wu); G=np.linalg.solve(Ru+B.T@P@B,B.T@P@A); P=np.diag(wx)+A.T@P@(A-B@G); P=(P+P.T)/2; K[i:i+D]=G
    return K
def report(n,R,out,r):
    if len(out)<5: print(n,'nothing'); return
    s=out[:,31]; i=np.clip(s.astype(int),0,778); hw=R['W'][i]/2; lat=out[:,32]; xi=out[:,3]-R['h'][i]; reach=abs(lat)+.82*abs(np.cos(xi))+2.0*abs(np.sin(xi)); la=np.interp(s,np.arange(780),R['F'][3]); be=np.interp(s,np.arange(780),R['F'][1]); z=(s>=200)&(s<=725)
    t=out[:,0]; T=np.interp(724,s,t)-np.interp(200,s,t) if s[-1]>724 else np.nan; print('%-9s got to %.0f of 725, time %.2f | off the line: middle %.2f most %.2f m | angle off: middle %.1f most %.1f deg | over the edge by at most %.2f m | tail most %.0f'%(n,s[-1],T,np.median(abs(lat-la)),abs(lat-la).max(),np.degrees(np.median(abs(out[:,5]-be))),np.degrees(abs(out[:,5]-be).max()),(reach-hw).max(),np.degrees(abs(out[:,5])).max()),flush=True)
def trial(j):
    n,D,lead,wv,ws,wp,feel=j; R=prep(n); wx=WX.copy(); wx[3]*=wv; wx[4]*=wv
    class P1:
        def map(self,f,x,chunksize=1): return [f(y) for y in x]
    K=teach(R,170,735,P1(),D,lead,1.,wx,np.array([ws,wp])*WU); np.save(KS+'K_%s_%d_%.2f_%g_%g_%g.npy'%(n,D,lead,wv,ws,wp),K); o=[]
    for w in(.0,.05):
        r,out=drive(R,172,726,K,w,lead,every=20,feel=feel); s=out[:,31]; i=np.clip(s.astype(int),0,778); xi=out[:,3]-R['h'][i]; ov=abs(out[:,32])+.82*abs(np.cos(xi))+2*abs(np.sin(xi))-R['W'][i]/2; la=np.interp(s,np.arange(780),R['F'][3])
        t=np.interp(724,s,out[:,0])-np.interp(200,s,out[:,0]) if s[-1]>724 else np.nan; o.append('late %.2f to %.0f t %.2f off %.2f/%.1f edge %+.2f tail %.0f'%(w,s[-1],t,np.median(abs(out[:,32]-la)),abs(out[:,32]-la).max(),ov.max(),57.3*abs(out[:,5]).max()))
    return j,o
if __name__=='__main__':
    n=sys.argv[1:]; J=[(m,3,.1,wv,ws,wp,f) for m in n for wv in(.05,.2,.5) for ws,wp in((2,2),(4,10),(10,10)) for f in((0.,1.,0.),(4.,.5,.7))]
    trial((n[0],3,.09,1,1,1,(0.,1.,0.)))
    with Pool(4) as p:
        for j,o in p.imap_unordered(trial,J): print(j,' | '.join(o),flush=True)
