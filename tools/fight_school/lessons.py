from drill2 import *
def lesson(q):
    kind,name,sd=q; d=Driver(name,173,sd); G=d.LN; a=173; cars=[]      # (P for every .05 s, which half it is on)
    if kind=='parked':
        side=1
        for n in (212,245,290,325,362,405,440,480,520,552,600,640,680): cars.append([None,n,side]); side=3-side
        for c in cars: c[0]=traffic(d,c[2],0.,c[1],100.)
    if kind=='slow':
        for D in (45,100,160,225,290,350): cars.append([traffic(d,1,.65,a+D/2,100.),0,1])
    z=d.z; t=0.; least=9.; H=[]; say=[]; copy=[]; passed=0; m0=1 if kind=='copyR' else 2
    if kind[:4]=='copy': d.mode=m0; d.F,d.K=G[m0]['F'],d.KK[m0]; d.c=place(G[m0],a); d.z=z=d.c.z; d.row=d.c.row; d.lat=float(d.F[3][a])
    while d.s<726 and t<98 and np.hypot(z[3],z[4])>1:
        k=int(round(t/DP)); follow=False
        if kind[:4]=='copy':
            o=3-m0; P=guess(d.s,float(np.hypot(z[3],z[4])),float(np.interp(d.s,np.arange(780),G[o]['F'][3])),*d.G,G[o]['F'],4.); d.adv=0.
        else:
            near=sorted([c for c in cars if 2*(d.s-c[0][k,3])<5.2],key=lambda c:c[0][k,3]); nxt=near[0] if near else None; P=nxt[0][k:] if nxt else FAR; d.adv=2*(d.s-P[0,3]); v=np.hypot(z[3],z[4]); close=max(v-P[0,4],1.); want=0
            if nxt and (-d.adv<75 and -d.adv/close<4.5): want=3-nxt[2]
            elif d.mode and nxt and -d.adv/close<6.5: want=d.mode
            if want!=d.mode:
                w=d.plan(want,0)
                if w: d.F,d.K=w; d.mode=want; say.append((round(t,1),round(700+2*d.s),'to '+NAME[want]))
            follow=bool(nxt and d.mode==0 and want)
        d.P=P; d.P2={-1:P,1:P}; d.why='line' if follow else 'x'; d.side=0; d.think(); 
        if not follow: d.args=(P,0,False)
        for i in range(10):
            d.drive(i*.01,.01); q_=wall(d)
            if q_>.3: H.append(('wall',round(t,1),round(700+2*d.s),round(q_*3.6,1)))
        d.shift(); t+=.1; k=int(round(t/DP))
        if kind[:4]=='copy':
            o=3-m0; F=G[o]['F']; g=lambda n:float(np.interp(d.s,np.arange(780),F[n])); h=float(np.interp(d.s,np.arange(780),d.G[2])); X=np.interp(d.s,np.arange(780),d.G[0])-g(3)*np.sin(h); Y=np.interp(d.s,np.arange(780),d.G[1])+g(3)*np.cos(h); s_=sep(*z[:3],X,Y,h+g(4)); copy.append((t,d.s,g(3),g(4),float(np.hypot(z[3],z[4])),g(1),g(6))); least=min(least,s_)
        else:
            for c in cars:
                x=sep(*z[:3],*c[0][k,:3]); least=min(least,x)
                if x<0: H.append(('touch',round(t,1),round(700+2*d.s),round(x,2)))
    o=d.out[:d.no]; passed=sum(2*(d.s-c[0][int(round(t/DP)),3])>4 for c in cars); np.save(S+'le_%s_%s.npy'%(kind,name),o); T=[]
    for c in cars: P=c[0]; T.append(np.array([[i*DP,P[i,3],P[i,4],P[i,2]] for i in range(int(t/DP)+1)]))
    if copy: T=[np.array(copy)]
    import pickle; pickle.dump((T,[c[2] for c in cars],o[0,0]),open(S+'le_%s_%s.pkl'%(kind,name),'wb')); return q,t,700+2*d.s,passed,len(cars),least,H,say
if __name__=='__main__':
    drv('four@.95')
    with Pool(4) as p:
        for q,t,e,pa,n,least,H,say in p.imap_unordered(lesson,[(k,'four@.95',0) for k in('parked','slow','copyR','copyL')]): print(q[0],'to %.0f in %.1f s | past %d of %d | closest %.2f m |'%(e,t,pa,n,least),H[:6],len(H),'|',say,flush=True)
    print('ALL')
