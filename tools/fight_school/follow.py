# He only follows, nobody attacks and nobody covers: how much road lies between the bumpers, metre by metre, and where is it wasted?
from drill7 import *
def run(q):
    ch,le,gap,sd,wt=q; f=Driver(le,200,sd); g=Driver(ch,200,sd+100); n1=200+(gap+4.1)/2
    for x,n in((f,n1),(g,200)):
        k=int(n); x.c=place(x.LN[0],k); x.z=x.c.z; x.row=x.c.row; x.j=k-1; h=x.z[2]; x.z[0]+=2*(n-k)*np.cos(h); x.z[1]+=2*(n-k)*np.sin(h); x.s=float(n); x.lat=float(x.F[3][k])
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    t=0.; C=[]; H=[]; near,c=wt[0],np.array([*WT,*wt[1:],10.]); g.near=near; g.WT=c
    while f.s<740 and t<62:
        f.sees(g,t); g.sees(f,t); f.adv=99.; f.side=0; f.why='line'; g.side=0; g.why='line'; f.think(); g.think()
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01); wall(f); wall(g); J=bump(f,g)
            if J>.03: H.append((round(700+2*g.s),round(J*3.6,1)))
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat,np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5])))
    return q,np.array(C),H,(f.out[:f.no],g.out[:g.no])
def tell(r,full=False):
    q,C,H,_=r; gap=2*(C[:,1]-C[:,2])-4.1; print(q,'gap: usually %.1f most %.1f m | touches %d hardest %.1f km/h | leader %.1f s'%(np.median(gap),gap.max(),len(H),max([h[1] for h in H],default=0),C[-1,0]))
    if full:
     for i,j,t in Driver(q[0],200,0).bends: at=lambda n:gap[min(np.searchsorted(C[:,1],n),len(C)-1)]; print('   m%d: -80 m %.1f | -40 %.1f | way in %.1f | middle %.1f | end %.1f | +40 %.1f | +80 %.1f'%(700+2*i,at(i-40),at(i-20),at(i),at((i+j)/2),at(j),at(j+20),at(j+40)))
if __name__=='__main__':
    #      room he wants, cost of a wasted metre, old carefulness, reserve he may use; (1.2,0,1,0) was the old way
    w=(.5,3,.3,.02); J=[('four@.95','grip@.95',.8,0,(1.2,0,1,0)),('four@.95','grip@.95',.8,0,w),('four@.95','grip@.95',.8,2,w),('four@.95','grip@.95',.8,3,w),('grip@.95','grip@.95',.8,0,w),('grip@.95','four@.95',.8,0,w)]
    u=np.arange(780); h=prep('four@.95')['h']
    def rows(o): o=o[o[:,31]<778][::4]; s=o[:,31]; xi=(o[:,3]-np.interp(s,u,h)+np.pi)%(2*np.pi)-np.pi; return np.round(np.c_[o[:,:31],700+2*s,o[:,32],xi],4).tolist()
    with Pool(4) as p:
        for n,r in enumerate(p.imap(run,J)):
            tell(r,True); print('   touches',r[2][:6],flush=True)
            if len(sys.argv)>1 and n<2: json.dump([dict(title=x,note=('以前的跟車','現在的跟車')[n],marks=[],log=rows(o),rev=[],fight=1) for x,o in zip(('抓地','最快'),r[3])],open(sys.argv[1]+'/tests_z%s.json'%'ab'[n],'w'))
