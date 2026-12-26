from drill1 import *
def traffic(d,lane,ratio,n0,secs=16.):
    """A slow car: keeps to its lane and drives at a share of what the road allows. P for every .05 s."""
    F=d.LN[lane]['F'].copy(); cx,cy,h,k=d.G; M=int(secs/DP)+30; P=np.zeros((M,5)); s=float(n0)
    for m in range(M):
        i=min(int(s),777); t=min(s-i,1.); g=lambda c:F[c,i]+t*(F[c,i+1]-F[c,i]); l=g(3); hd=h[i]+t*(h[i+1]-h[i]); v=g(0)*ratio; P[m]=(cx[i]+t*(cx[i+1]-cx[i])-l*np.sin(hd),cy[i]+t*(cy[i+1]-cy[i])+l*np.cos(hd),hd+g(4)*.5,s,v); s=min(s+v*DP/2/(1-l*k[i]),778.)
    return P
def overtake(d,F,K,c,P,a,b,secs=9.,seed=1,rounds=1,horizon=1.2):
    z=c.z.copy(); j=a-1; s=float(a); row=np.zeros_like(d.row); out=np.zeros((2500,33)); no=0; off=np.zeros((2,6)); A=(np.ones(4),*d.G,d.R['up'],d.R['W'],F,K); t0=z[30]; rng=np.random.default_rng(seed); least=9.; tick=0; won=-1.
    while s<b and tick<secs*10 and np.hypot(z[3],z[4])>2:
        Q=P[tick*2:]; m=off.copy(); sg=np.repeat(SIG,6,1); bst=(1e18,off)
        for q in range(rounds):
            C=m+sg*rng.standard_normal((36,2,6)); C[0]=m; C[1:8]=m; C[1]=0; C[2:7,1]=np.array([1.5,.8,.4,-.4,-.8])[:,None]; C[7]=0; C[7,1,:3]=1.2
            B=np.array([go3(z.copy(),j,0.,horizon,*d.c.p,*A,x,row.copy(),d.junk,0,0,WT,Q,Q,0,False,1.)[3]+.02*((x/SIG)**2).sum() for x in C]); o=np.argsort(B)
            if B[o[0]]<bst[0]: bst=(B[o[0]],C[o[0]])
            m=C[o[:5]].mean(0); sg=C[o[:5]].std(0)+.1*SIG
        off=bst[1]; j,s,no,_,le,_,adv=go3(z,j,0.,.1,*d.c.p,*A,off,row,out,no,20,WT,Q,Q,0,False,1.); least=min(least,le); tick+=1; t6=np.arange(6)*.2+.1; off=np.array([np.interp(t6,np.arange(6)*.2,o_) for o_ in off])
        if least<0: break
        if adv>4.6: won=tick*.1; break
    q=out[:no]; i=np.clip(q[:,31].astype(int),0,778); xi=q[:,3]-d.R['h'][i]; room=(d.R['W'][i]/2-abs(q[:,32])-.82*abs(np.cos(xi))-2*abs(np.sin(xi))).min() if no else -9
    return won,least,room,s,q
def job2(q):      # name, lane of the slow car, its pace, where the driver behind starts (12 m behind)
    name,lane,ratio,n=q; d=drv(name); P=traffic(d,lane,ratio,n+6); res=[]
    for y in(1,2):
        for D in(12,22):
            F,K=blend(d,0,y,n+1,n+1+D); c=stand(d,0,n); v0=min(d.LN[0]['F'][0][n],P[0,4]*1.25+1); c.z[3:5]*=v0/np.hypot(*c.z[3:5]); c.z[6:10]*=v0/c.z[6:10].mean(); won,least,room,s,_=overtake(d,F,K,c,P,n,min(n+110,740)); res.append((NAME[y],D*2,won,round(least,2),round(room,2),round(700+2*s),won>0 and least>0 and room>0))
    g=[r for r in res if r[-1]]; return q,(min(g,key=lambda r:r[2]) if g else None),res
if __name__=='__main__':
    name=sys.argv[1]; t0=time.time(); drv(name); job2((name,1,.75,300)); print('ready',flush=True); R_=[(l,r) for l in(1,0) for r in(.6,.8)]; N_=range(185,650,36); J=[(name,l,r,n) for l,r in R_ for n in N_]; T={}
    with Pool(4) as p:
        for q,best,res in p.imap_unordered(job2,J,chunksize=2): T[q[1:]]=(best,res); (len(T)%30==0) and print(len(T),'of',len(J),'%.0f s'%(time.time()-t0),flush=True)
    import pickle; pickle.dump(T,open(S+'drill2_%s.pkl'%name,'wb'))
    for l,r in R_:
        g=[(700+2*n,T[l,r,n][0]) for n in N_ if T[l,r,n][0]]; bad=[x for n in N_ for x in T[l,r,n][1] if not x[-1]]; print('slow car on the %s line at %.0f %%: passed from %d of %d places, middle %.1f s | left %d right %d | the failures: touched %d, wall %d, not enough speed %d | from metre'%(NAME[l],100*r,len(g),len(N_),np.median([x[2] for _,x in g]) if g else -1,sum(x[0]=='left' for _,x in g),sum(x[0]=='right' for _,x in g),sum(x[3]<=0 for x in bad),sum(x[4]<=0 for x in bad),sum(x[3]>0 and x[4]>0 for x in bad)),[m for m,_ in g])
    print('ALL')
