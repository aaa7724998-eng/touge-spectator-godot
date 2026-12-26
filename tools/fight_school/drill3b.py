from drill2 import *
def beside(q):      # the copy is always exactly beside him, on the other half of the road
    name,m,sd=q; d=drv(name); F,K=d.LN[m]['F'],d.KK[m]; o=3-m; a=173; c=place(d.LN[m],a); z=c.z; j=a-1; s=float(a); row=c.row; out=np.zeros((14000,33)); no=0; off=np.zeros((2,6)); A=(np.ones(4),*d.G,d.R['up'],d.R['W'],F,K); rng=np.random.default_rng(sd); L=[]; G=d.LN[o]['F']
    while s<726 and z[30]<100 and np.hypot(z[3],z[4])>2:
        P=guess(s,float(np.hypot(z[3],z[4])),float(np.interp(s,np.arange(780),G[3])),*d.G,G,2.); bst=(1e18,off); mm=off.copy(); sg=np.repeat(SIG,6,1)
        for r in range(2):
            C=mm+sg*rng.standard_normal((40,2,6)); C[0]=mm; C[1:8]=mm; C[1]=0; C[2:7,1]=np.array([1.5,.8,.4,-.4,-.8])[:,None]; C[7]=0; C[7,1,:3]=1.2
            B=np.array([go3(z.copy(),j,0.,1.2,*c.p,*A,x,row.copy(),d.junk,0,0,WT,P,P,0,False,1.)[3]+.02*((x/SIG)**2).sum() for x in C]); w=np.argsort(B)
            if B[w[0]]<bst[0]: bst=(B[w[0]],C[w[0]])
            mm=C[w[:5]].mean(0); sg=C[w[:5]].std(0)+.1*SIG
        off=bst[1]; j,s,no=go3(z,j,0.,.1,*c.p,*A,off,row,out,no,20,WT,P,P,0,False,1.)[:3]; t6=np.arange(6)*.2+.1; off=np.array([np.interp(t6,np.arange(6)*.2,v) for v in off])
        i=min(int(s),777); g=lambda n:np.interp(s,np.arange(780),G[n]); h=d.G[2][i]; X=np.interp(s,np.arange(780),d.G[0])-g(3)*np.sin(h); Y=np.interp(s,np.arange(780),d.G[1])+g(3)*np.cos(h); L.append(sep(z[0],z[1],z[2],X,Y,h+g(4)))
    out=out[:no]; i=np.clip(out[:,31].astype(int),0,778); xi=out[:,3]-d.R['h'][i]; room=d.R['W'][i]/2-abs(out[:,32])-.82*abs(np.cos(xi))-2*abs(np.sin(xi)); L=np.array(L); return q,out[-1,0],L.min(),np.median(L),(L<0).sum()*.1,room.min(),(room<0).mean(),700+2*s
if __name__=='__main__':
    n=('four@.95','grip@.95'); beside(('grip@.95',1,0)) if 0 else drv(n[0])
    with Pool(4) as p:
        for q,t,l,me,tc_,rm,rs,e in p.imap_unordered(beside,[(x,m,0) for x in n for m in(1,2)]): print('%s keeps %s: to %.0f in %.1f s | room to the copy least %.2f middle %.2f m, touching %.1f s | room to the barrier least %.2f m (%.1f %% of the way over)'%(q[0][:4],NAME[q[1]],e,t,l,me,tc_,rm,100*rs),flush=True)
    print('ALL')
