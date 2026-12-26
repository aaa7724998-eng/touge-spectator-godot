from duel import *
import time
FAR=np.zeros((90,5)); FAR[:,3]=-900
NAME=('usual','left','right')
def blend(d,x,y,n,m):
    """The line x that turns into y between the nodes n and m: place, speed and hands go over smoothly, the car points along the way across."""
    w=np.clip((np.arange(780)-n)/max(m-n,1),0,1); w=w*w*(3-2*w); X,Y=d.LN[x]['F'],d.LN[y]['F']; F=X*(1-w)+Y*w
    F[4]+=np.gradient(w)/2*(Y[3]-X[3]); F[0]=np.where((w>0)&(w<1),np.minimum(X[0],Y[0]),F[0]); F[5]=np.where((w>0)&(w<1),np.minimum(X[5],Y[5]),F[5]); K=d.KK[x]*(1-w[:,None,None])+d.KK[y]*w[:,None,None]; return F,K
def clear(R,lat,xi,i): return R['W'][i]/2-abs(lat)-.82*np.cos(xi)-2*abs(np.sin(xi))      # room to the barrier
def alone(d,F,K,a,b,rounds=2,start=None):
    """Drives F alone from node a to b, thinking ahead. Returns (time, least room to the barrier, how far off at the end, rows)."""
    if start is None: start=place(d.R,a)
    z=start.z.copy(); j=a-1; s=float(a); row=np.zeros_like(d.row); out=np.zeros((2500,33)); no=0; off=np.zeros((2,6)); A=(np.ones(4),*d.G,d.R['up'],d.R['W'],F,K); t0=z[30]; rng=np.random.default_rng(1)
    while s<b and z[30]-t0<14 and np.hypot(z[3],z[4])>2:
        m=off.copy(); sg=np.repeat(SIG,6,1); bst=(1e18,off)
        for q in range(rounds):
            C=m+sg*rng.standard_normal((30,2,6)); C[0]=m; C[1:8]=m; C[1]=0; C[2:7,1]=np.array([1.5,.8,.4,-.4,-.8])[:,None]; C[7]=0; C[7,1,:3]=1.2
            B=np.array([go3(z.copy(),j,0.,1.,*d.c.p,*A,x,row.copy(),d.junk,0,0,WT,FAR,FAR,0,False,1.)[3]+.02*((x/SIG)**2).sum() for x in C]); o=np.argsort(B)
            if B[o[0]]<bst[0]: bst=(B[o[0]],C[o[0]])
            m=C[o[:5]].mean(0); sg=C[o[:5]].std(0)+.1*SIG
        off=bst[1]; j,s,no=go3(z,j,0.,.1,*d.c.p,*A,off,row,out,no,20,WT,FAR,FAR,0,False,1.)[:3]; t6=np.arange(6)*.2+.1; off=np.array([np.interp(t6,np.arange(6)*.2,o_) for o_ in off])
    q=out[:no]; i=np.clip(q[:,31].astype(int),0,778); xi=q[:,3]-d.R['h'][i]; room=(d.R['W'][i]/2-abs(q[:,32])-.82*abs(np.cos(xi))-2*abs(np.sin(xi))).min() if no else -9
    e=min(int(s),778); f=look_(z,*d.G,j)[2]; return z[30]-t0,room,abs(f[3]-F[3,e]),q,s>=b
D_={}
def drv(name):
    if name not in D_: D_[name]=Driver(name,173,0)
    return D_[name]
def stand(d,x,a): return place(d.LN[x],a)
def job(q):
    name,x,y,n=q; d=drv(name); b=min(n+50,735); a=n-6; best=None; tries=[]
    for D in (12,22,34):
        F,K=blend(d,x,y,n,n+D); t,room,miss,_,done=alone(d,F,K,a,b,1,stand(d,x,a)); v=np.interp(np.arange(a,b),np.arange(780),d.LN[y]['F'][0]); ref=(2/v).sum(); ok=done and room>.0 and miss<.7
        tries.append((D*2,round(t-ref,2),round(room,2),round(miss,2),ok))
    g=[w for w in tries if w[4]]; return q,(min(g,key=lambda w:w[1]) if g else None),tries
if __name__=='__main__':
    name=sys.argv[1]; t0=time.time(); drv(name); job((name,0,1,300)); print('ready %.0f s'%(time.time()-t0),flush=True); J=[(name,x,y,n) for n in range(182,690,15) for x,y in((0,1),(0,2),(1,0),(2,0),(1,2),(2,1))]; T={}
    with Pool(4) as p:
        for q,best,tries in p.imap_unordered(job,J,chunksize=2): T[q[1:]]=(best,tries); (len(T)%40==0) and print(len(T),'of',len(J),'%.0f s'%(time.time()-t0),flush=True)
    import pickle; pickle.dump(T,open(S+'drill1_%s.pkl'%name,'wb'))
    for (x,y) in((0,1),(0,2),(1,0),(2,0),(1,2),(2,1)):
        w=[T[x,y,n][0] for n in range(182,690,15)]; g=[a for a in w if a]; print('%s -> %s: works at %d of %d places, extra time middle %.2f s, lengths %s | not at metre'%(NAME[x],NAME[y],len(g),len(w),np.median([a[1] for a in g]) if g else 9,[sum(a[0]==L for a in g) for L in(24,44,68)]),[700+2*n for n,a in zip(range(182,690,15),w) if not a])
    print('ALL')
