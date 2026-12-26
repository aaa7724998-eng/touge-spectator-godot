from drill4 import *
def ram(q):
    adv0,lean,D,a,free=q; f=Driver('grip@.95',200,0); g=Driver('four@.95',200,100); n1=a-adv0/2; N=np.arange(780.)
    def ref(x,lat): F=x.LN[0]['F'].copy(); i=np.arange(780); F[3]=lat; F[4]=0; F[1]=0; F[6]=x.G[3]*2.4; F[2]=F[0]*x.G[3]; return F
    for x,lat,n in((f,-2.2,n1),(g,.6,a)):
        k=int(n); x.F=ref(x,lat); x.K=x.KK[0]; R=dict(x.R); R['F']=x.LN[0]['F']; x.c=place(x.LN[0],k); x.z=x.c.z; x.row=x.c.row; x.j=k-1; x.s=float(k); h=x.G[2][k]; x.z[0]=x.G[0][k]-lat*np.sin(h)+2*(n-k)*np.cos(h); x.z[1]=x.G[1][k]+lat*np.cos(h)+2*(n-k)*np.sin(h); x.z[2]=h; x.z[4]=0; x.z[5]=0; x.adv=99.; x.P=NOBODY; x.P2={-1:NOBODY,1:NOBODY}; x.why='x'
    v=26.
    for x in(f,g): x.z[3]=v; x.z[6:10]=v/fw.WHEEL_M if x.z[6]>60 else x.z[6]*v/max(x.z[6:10].mean(),1e-6); x.F[0][:]=np.minimum(v+.3*np.maximum(N-a,0),32)
    hit=None; t=0.; H=[]; rows=[]
    while t<4 and max(f.s,g.s)<600:
        if abs(t-.4)<.01: w=np.clip((N-f.s-1)/D,0,1); w=w*w*(3-2*w); f.F=f.F.copy(); f.F[3]=-2.2+w*4.; f.F[4]=np.gradient(f.F[3])/2
        for x in(f,g): x.adv=99.; x.think()
        for i in range(10):
            if hit is not None and lean and t+i*.01-hit<.7: g.off=g.off.copy(); g.off[0,:]=-np.radians(lean)      # the wheel towards him
            f.drive(i*.01,.01); g.drive(i*.01,.01); J=bump(f,g)
            if J>0:
                if hit is None: hit=t+i*.01; pre=max(f.row[18:20])*100; ad=2*(g.s-f.s)
                H.append((t+i*.01,J*3.6))
            rows.append((t+i*.01,*(100*f.row[16:20]),np.degrees(np.arctan2(f.z[4],f.z[3])),np.degrees(f.z[5]),np.degrees(np.arctan2(g.z[4],g.z[3]))))
        f.shift(); g.shift(); t+=.1
    r=np.array(rows)
    if hit is None: return q,'no touch'
    k=(r[:,0]>=hit)&(r[:,0]<hit+.35); m=r[:,0]>=hit
    return q,'nose %.1f | first knock %.1f km/h, all together %.1f | his rear tires before %.0f%%, within .35 s %.0f%% | his tail most %.0f deg, mine %.0f'%(ad,H[0][1],sum(h[1] for h in H),pre,r[k][:,3:5].max(),abs(r[m][:,5]).max(),abs(r[m][:,7]).max())
if __name__=='__main__':
    ram((-3.6,0,6,380,1))
    with Pool(2) as p:
        for q,s in p.imap(ram,[(a,l,D,380,1) for D in(6,3) for a in(-3.0,-3.5,-3.9) for l in(0,5,10)]): print('shuts over %d m, starts %.1f, leans %2d deg | '%(2*q[2],q[0],q[1]),s,flush=True)
    print('ALL')
