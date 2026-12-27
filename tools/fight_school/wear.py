# Going slower on purpose: how to spend the seconds so that the tires lose the least of what they are worth.
# What a tire loses: the force it pushes with times how fast its tread slides over the road, added up, for each wheel (J). No numbers by hand.
# What an axle is worth: the seconds the fastest lap gets slower when that axle has a little less grip. Works out by itself from car and road.
# Nobody is told to slide or not to slide. wear.py worth | ladder | ...
from free import *
import casadi as ca,pickle
A,B=229,734      # the piece that counts: from the straight before the first of the six hairpins to 24 m after the last
SETUP=dict(four={},grip=dict(rear_most=1.0))      # the grip driver never takes the rear tires past static friction
def ready(who,way='down',flip=False,**m):
    q=road(way); n=len(q['curv']); q['model']=dict(q['model'],**m); q.update(low=np.zeros(n),clutch=np.ones(n),wear=True,**SETUP[who])
    if flip: q['slope']=[-x for x in q['slope']]
    return q
def solve(q,g,lo,hi,a,b,spend=None,worth=(1.,1.),pin=False,flat=None,calm=.03,tries=900):
    """g: a lap to start from, (9 states, 9 hands) x nodes. spend None: as fast as it goes. Else: at most so many seconds from a to b (and as much longer
    in proportion on the rest), and there the least loss, each axle by its worth. pin: comes to node lo exactly as g does. flat: (speeds, places) to keep to."""
    m=q['model']; X0,U0=g; N=hi-lo; cv=np.convolve(np.pad(np.array(q['curv']),2,'edge'),np.ones(5)/5,'valid')[lo:hi]; up=np.array(q['slope'])[lo:hi]; half=np.array(q['width'])[lo:hi]/2-fw.CLEAR
    F=fw.build(q).map(N); o=ca.Opti(); X,U=o.variable(9,N),o.variable(9,N); one=ca.DM(np.ones(N)).T; dx,dt,turns,spun,pushed,nose,tail,rub=F(X,U,ca.DM(cv).T,ca.DM(up).T,0*one,one); D=fw.DS
    o.subject_to(ca.vec(X[:,1:]-X[:,:-1]-D*(dx[:,1:]+dx[:,:-1])/2)==0); o.subject_to(ca.vec(turns[:,1:]-turns[:,:-1]-D*spun[:,1:])/5==0); o.subject_to(ca.vec(pushed)==0)
    o.subject_to(o.bounded(-1/m['peak'],ca.vec(U[3:7,:]),15)); la=m['wheelbase']*(1-m['front_weight']); lb=m['wheelbase']*m['front_weight']
    if 'rear_most' in q:
        for i in(2,3):
            w=m['track_r']/2*(1 if i%2 else -1); al=X[0,:]*ca.cos(X[1,:])-X[2,:]*w; ac=X[0,:]*ca.sin(X[1,:])-lb*X[2,:]; o.subject_to((ca.atan2(ac,al)/m['peak'])**2+fw.stretch(U[3+i,:],m)**2<=q['rear_most']**2)
    for s in(1,-1): z=ca.vec(X[3,:]+s*fw.HALF_LENGTH*ca.sin(X[4,:])); o.subject_to(z<=half-fw.HALF_WIDTH); o.subject_to(z>=fw.HALF_WIDTH-half)
    o.subject_to(o.bounded(4,ca.vec(X[0,:]),55)); o.subject_to(o.bounded(-3,ca.vec(X[1,:]),3)); o.subject_to(o.bounded(-fw.FULL_LOCK,ca.vec(U[0,:]),fw.FULL_LOCK)); o.subject_to(o.bounded(0,ca.vec(U[1:3,:]),1)); T=U[:,1:]-U[:,:-1]
    o.subject_to(o.bounded(-fw.WHEEL_RATE*D,ca.vec(T[0,:]*X[0,1:]),fw.WHEEL_RATE*D))
    for f,on,off in((1,fw.GAS_ON,fw.GAS_OFF),(2,fw.BRAKE_ON,fw.BRAKE_OFF)): o.subject_to(o.bounded(-D/off,ca.vec(T[f,:]*X[0,1:]),D/on))
    if pin: o.subject_to(X[:,0]==X0[:,lo]); o.subject_to(U[:3,0]==U0[:3,lo])
    else: o.subject_to(X[0,0]==X0[0,lo]); o.subject_to(X[5:,0]==0)
    smooth=calm*(.4*ca.sumsqr(T[0,:])+.002*ca.sumsqr(T[1:3,:])+.02*ca.sum2(U[1,:]*U[2,:])); loss=rub*ca.repmat(dt,4,1)*D/1000; loss=ca.sum2(loss)
    clock=lambda i,j:D*(ca.sum2(dt[i-lo:j-lo])-(dt[i-lo]+dt[j-1-lo])/2)
    if flat is not None: J=ca.sumsqr((X[0,:]-ca.DM(flat[0][lo:hi]).T)/.05)*.01+ca.sumsqr((X[3,:]-ca.DM(flat[1][lo:hi]).T)/.03)*.01+smooth+(worth[0]*(loss[0]+loss[1])+worth[1]*(loss[2]+loss[3]))/spend[2]
    elif spend is None: J=clock(lo,hi)+smooth
    else:
        o.subject_to(clock(a,b+1)<=spend[0]); o.subject_to(clock(b,hi)<=spend[1]); J=10*(worth[0]*(loss[0]+loss[1])+worth[1]*(loss[2]+loss[3]))/spend[2]+smooth
    o.minimize(J); o.set_initial(X,X0[:,lo:hi]); o.set_initial(U,U0[:,lo:hi]); o.solver('ipopt',{'print_time':0},{'max_iter':tries,'print_level':0,'sb':'yes','tol':1e-5,'acceptable_tol':1e-3,'acceptable_iter':8,'max_cpu_time':900.})
    try: o.solve(); ok=True
    except RuntimeError: ok=False
    v=o.debug.value; X1,U1=X0.copy(),U0.copy(); X1[:,lo:hi]=v(X); U1[:,lo:hi]=v(U); d=np.array(v(dt)).ravel(); r=np.array(v(rub)); w=slice(a-lo,b+1-lo)
    return dict(g=(X1,U1),ok=ok,why=o.stats()['return_status'],n=o.stats()['iter_count'],T=float(v(clock(a,b+1))),tail=float(v(clock(b,hi))) if hi-b>2 else 0.,loss=(r*d*D/1000)[:,w].sum(1),dt=np.r_[np.zeros(lo),d*D],rub=np.c_[np.zeros((4,lo)),r],smooth=float(v(smooth)))
def lap(n):      # a lap that is there already, as a start
    o,w,b=[np.load(S+'sf_dry_%s%s.npy'%(n,x)) for x in('','_w','_b')]; X=np.vstack([o[:5],b]); U=np.vstack([o[5:8],w,np.zeros((2,o.shape[1]))]); v=o[0]; ax=np.gradient(v)*v/2/9.81; U[7]=-ax*0; return X,U
def one_worth(j):
    who,flip,gf,gr,g=j; r=solve(ready(who,flip=flip,grip_f=gf,grip_r=gr),g,170,780,A,B); return j[:4],r
def worth(pool,who,flip,show=True):
    """Seconds the lap loses for each per cent of grip an axle loses: front, rear. Middle of a little less and a little more, and from twice as much less."""
    base=one_worth((who,flip,1.,1.,lap(who)))[1]; J=[(who,flip,a,b,base['g']) for a,b in((.98,1.),(1.02,1.),(1.,.98),(1.,1.02),(.96,1.),(1.,.96))]; T={j[2:]:r for j,r in pool.imap_unordered(one_worth,J)}
    t=lambda a,b:T[a,b]['T']; f=(t(.98,1.)-t(1.02,1.))/4; r=(t(1.,.98)-t(1.,1.02))/4; f4,r4=(t(.96,1.)-base['T'])/4,(t(1.,.96)-base['T'])/4
    if show: print('%-4s %-8s fastest %.2f s | one per cent less grip costs: front %.3f s, rear %.3f s, rear/front %.2f (from 4%% less: %.3f, %.3f, %.2f) | loss kJ'%(who,'uphill' if flip else 'downhill',base['T'],f,r,r/f,f4,r4,r4/f4),base['loss'].round(0),'| all solved' if base['ok'] and all(x['ok'] for x in T.values()) else '| NOT ALL SOLVED',flush=True)
    return f,r,base
if __name__=='__main__' and sys.argv[1]=='worth':
    with Pool(4) as p:
        V={}
        for who in('four','grip'):
            for flip in(False,True): f,r,b=worth(p,who,flip); V['%s %s'%(who,'up' if flip else 'down')]=dict(front=f,rear=r,fastest=b['T'],loss=b['loss'].tolist()); np.save(S+'wear/fast_%s_%s.npy'%(who,'up' if flip else 'down'),np.vstack(b['g']))
    json.dump(V,open(S+'wear/worth.json','w'),indent=1)
STEPS=[.25*k for k in range(1,25)]      # each from the one before
def ladder(who,flip=False):
    up='up' if flip else 'down'; v=json.load(open(S+'wear/worth.json'))['%s %s'%(who,up)]; q=ready(who,flip=flip); g=np.load(S+'wear/fast_%s_%s.npy'%(who,up)); g=(g[:9],g[9:]); base=solve(q,g,A,780,A,B,pin=True); g=base['g']; w=(v['front'],v['rear']); scale=w[0]*base['loss'][:2].sum()+w[1]*base['loss'][2:].sum(); out={0.:base}
    for s in STEPS:
        t0=time.time(); r=solve(q,g,A,780,A,B,spend=(base['T']+s,base['tail']*(1+s/base['T']),scale),worth=w,pin=True); out[s]=r; g=r['g'] if r['ok'] else g; print(who,up,'+%.2f %s T %+.2f loss'%(s,'ok' if r['ok'] else 'NOT '+r['why'],r['T']-base['T']),r['loss'].round(1),'worth %.3f'%((w[0]*r['loss'][:2].sum()+w[1]*r['loss'][2:].sum())/scale),'tail most %.1f deg'%np.degrees(abs(r['g'][0][1,A:B])).max(),'%.0f s'%(time.time()-t0),flush=True); pickle.dump(out,open(S+'wear/ladder_%s_%s.pkl'%(who,up),'wb'))
if __name__=='__main__' and sys.argv[1]=='ladder': ladder(sys.argv[2],sys.argv[3]=='up')
FIRST=.5      # the fastest lap a driver really gets round is planned this much slower than the fastest there is (solo.py): closer to it he runs wide and is slower
def even(who,flip=False):
    """What it is compared with: his fastest lap on the same line, every speed on it lowered by the same share; apart from that as kind to the tires as can be."""
    up='up' if flip else 'down'; L=pickle.load(open(S+'wear/ladder_%s_%s.pkl'%(who,up),'rb')); v=json.load(open(S+'wear/worth.json'))['%s %s'%(who,up)]; w2=(v['front'],v['rear']); q=ready(who,flip=flip); base=L[FIRST]; scale=w2[0]*base['loss'][:2].sum()+w2[1]*base['loss'][2:].sum(); X0=base['g'][0]; d=base['dt'].copy(); n=np.arange(780.); w=np.clip((n-A)/20,0,1); w=w*w*(3-2*w); out={0.:base}; g=base['g']; T=lambda p:(d[A:B+1]/(1-p*w[A:B+1])).sum()-d[A:B+1].sum()
    for s in(1.,1.75,2.75,4.,5.25):
        lo,hi=0.,.3
        for _ in range(40): p=(lo+hi)/2; lo,hi=(p,hi) if T(p)<s else (lo,p)
        v=X0[0]*(1-p*w); g0=(g[0].copy(),g[1].copy()); g0[0][2]*=v/g0[0][0]; g0[0][0]=v
        r=solve(q,g0,A,780,A,B,flat=(v,X0[3]),pin=True,spend=(0,0,scale),worth=w2); r['p']=p; out[s]=r; g=r['g'] if r['ok'] else g; print(who,up,'even +%.2f, %.1f %% slower: %s T %+.2f loss'%(s,100*p,'ok' if r['ok'] else 'NOT '+r['why'],r['T']-base['T']),r['loss'].round(1),'worth %.3f'%((w2[0]*r['loss'][:2].sum()+w2[1]*r['loss'][2:].sum())/scale),'speed off by most %.2f, place %.2f'%(abs(r['g'][0][0]-v)[A:B].max(),abs(r['g'][0][3]-X0[3])[A:B].max()),flush=True); pickle.dump(out,open(S+'wear/even_%s_%s.pkl'%(who,up),'wb'))
if __name__=='__main__' and sys.argv[1]=='even': even(sys.argv[2],sys.argv[3]=='up')
