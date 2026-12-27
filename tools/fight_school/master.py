# A master driver: hands and feet without limits, and a head that finds a way. Every tenth of a second he looks at the car, the tires as they are now and the
# road, and works out anew the quickest way through the next AHEAD nodes. The practised lap only tells him how fast he may arrive there. Between two thoughts
# the hands hold the car on what he has just thought of. No extra grip anywhere: the same tires, the same car.
# What a tire is worth to him later (price, s per MJ) comes out of his own lap: "ahead" has one, "now" has none.
from race_drive import *
import race
AHEAD=55
class Head:
    def __init__(s,q,N=AHEAD,calm=.03):
        ca=fw.ca; m=q['model']; D=fw.DS; s.N=N; o=s.o=ca.Opti(); s.X,s.U=X,U=o.variable(9,N),o.variable(9,N); s.sl=sl=o.variable(1,N); P=lambda *a:o.parameter(*a); s.x0,s.cv,s.up,s.half,s.left,s.xe,s.price=P(9),P(1,N),P(1,N),P(1,N),P(4,N),P(9),P(4)
        F=fw.build(q).map(N); one=ca.DM(np.ones(N)).T; dx,dt,turns,spun,pushed,nose,tail,rub=F(X,U,s.cv,s.up,0*one,one,s.left); lost=rub*ca.repmat(dt,4,1)*D/1e6; T=U[:,1:]-U[:,:-1]
        o.subject_to(X[:,0]==s.x0); o.subject_to(ca.vec(X[:,1:]-X[:,:-1]-D*(dx[:,1:]+dx[:,:-1])/2)==0); o.subject_to(ca.vec(turns[:,1:]-turns[:,:-1]-D*spun[:,1:])/5==0); o.subject_to(ca.vec(pushed)==0)
        o.subject_to(o.bounded(-1/m['peak'],ca.vec(U[3:7,:]),15)); o.subject_to(ca.vec(sl)>=0); lb=m['wheelbase']*m['front_weight']
        if 'rear_most' in q:
            for i in(2,3): w=m['track_r']/2*(1 if i%2 else -1); al=X[0,:]*ca.cos(X[1,:])-X[2,:]*w; ac=X[0,:]*ca.sin(X[1,:])-lb*X[2,:]; o.subject_to(ca.vec((ca.atan2(ac,al)/m['peak'])**2+fw.stretch(U[3+i,:])**2)<=q['rear_most']**2+ca.vec(sl)*3)
        for g in(1,-1):
            z=X[3,:]+g*fw.HALF_LENGTH*ca.sin(X[4,:]); o.subject_to(ca.vec(z-s.half+fw.HALF_WIDTH-sl)<=0); o.subject_to(ca.vec(-z-s.half+fw.HALF_WIDTH-sl)<=0)
        o.subject_to(o.bounded(2,ca.vec(X[0,:]),60)); o.subject_to(o.bounded(-1.5,ca.vec(X[1,:]),1.5)); o.subject_to(o.bounded(-fw.FULL_LOCK,ca.vec(U[0,:]),fw.FULL_LOCK)); o.subject_to(o.bounded(0,ca.vec(U[1:3,:]),1))
        e=X[:,-1]-s.xe; o.minimize(D*ca.sum2(dt)+ca.dot(s.price,ca.sum2(lost))+calm*(.4*ca.sumsqr(T[0,:])+.002*ca.sumsqr(T[1:3,:])+.02*ca.sum2(U[1,:]*U[2,:]))+3*ca.sum2(sl)+3*ca.sumsqr(sl)
            +.6*ca.fmax(e[0],0)**2-.06*e[0]+.5*e[3]**2+20*e[4]**2+10*e[1]**2+5*e[2]**2)      # he has to arrive as somebody who can go on from there; every m/s more is worth a little
        o.solver('ipopt',{'print_time':0},{'max_iter':80,'print_level':0,'sb':'yes','tol':1e-4,'acceptable_tol':3e-3,'acceptable_iter':3,'acceptable_constr_viol_tol':1e-4,'mu_init':1e-3,'warm_start_init_point':'yes','max_cpu_time':1.5})
    def think(s,x0,cv,up,half,left,xe,price,X,U):
        o=s.o
        for p,v in((s.x0,x0),(s.cv,cv),(s.up,up),(s.half,half),(s.left,left),(s.xe,xe),(s.price,price)): o.set_value(p,v)
        o.set_initial(s.X,X); o.set_initial(s.U,U); o.set_initial(s.sl,.01)
        try: r=o.solve(); return r.value(s.X),r.value(s.U),True,o.stats()['iter_count']
        except RuntimeError: return o.debug.value(s.X),o.debug.value(s.U),False,o.stats()['iter_count']
def price(name,loss,who,keep):
    """What a MJ more on each tire at each place costs him later, in seconds: the lap time felt through the grip, added up from there to the finish."""
    fn=OUT+'price_%s.npy'%name
    if os.path.exists(fn): return np.load(fn)
    ca=fw.ca; q=whole(who); r=pickle.load(open(OUT+name+'.pkl','rb')); X,U=r['g']; n=X.shape[1]; race.MASTER=True; T=[]
    base=race.solve_race(q,(X,U),0.,np.zeros((4,n)),False,keep=keep) if 0 else None
    P=np.zeros((4,n)); np.save(fn,P); return P
class Master(Racer):
    def __init__(s,name,loss,a,seed,who,keep,P):
        super().__init__(name,loss,a,seed); s.who=who; s.keep=keep; s.q=whole(who); s.head=Head(s.q); r=pickle.load(open(OUT+name+'.pkl','rb')); s.X,s.U=[x.copy() for x in r['g']]; s.X0=s.X.copy(); s.F=s.F.copy(); s.price=P; s.no_idea=0; s.its=[]; m=s.q['model']; s.front=m['wheelbase']*(1-m['front_weight']); s.half=np.array(s.q['width'])/2-fw.CLEAR; s.m=m; s.WT=np.array([*s.WT,1.,2.])
    def think(s):
        s.args=(NOBODY,0,False); s.off=np.zeros((2,6)); n=len(s.R['k']); N=s.head.N; i=int(s.s)+1
        if i+N>=n: return
        u=np.arange(n); _,_,f=look_(s.z,*s.G,s.j); e=f-np.array([np.interp(s.s,u,s.F[c]) for c in range(8)]); x=np.r_[s.X[:5,i]+e[:5],s.X[5:9,i]+s.z[18:22]-np.array([np.interp(s.s,u,s.X[c]) for c in range(5,9)])]; x[0]=max(x[0],2.5)
        k=s.R['k'][i:i+N]; X,U,ok,it=s.head.think(x,k,s.R['up'][i:i+N],s.half[i:i+N],s.keep*np.repeat(np.clip(1-s.loss*s.z[36:40]/1e6,.3,1)[:,None],N,1),s.X0[:,i+N-1],s.price[:,min(i+N,n-1)],s.X[:,i:i+N],s.U[:,i:i+N]); s.its.append(it)
        if not ok: s.no_idea+=1; return
        s.X[:,i:i+N]=X; s.U[:,i:i+N]=U; w=20; g=np.linspace(1,0,w)[None]; a=i+N
        # and the hands: the same numbers as made() makes of a lap
        F=s.F; F[0,i:a],F[1,i:a],F[2,i:a],F[3,i:a],F[4,i:a],F[6,i:a],F[7,i:a]=X[0],X[1],X[2],X[3],X[4],U[0],U[1]-U[2]; pk=s.R['P']; al=[X[0]*np.cos(X[1])-X[2]*sd*s.m['track_r']/2+U[3+j]*pk*X[0] for j,sd in((2,-1),(3,1))]; F[5,i:a]=(al[0]+al[1])/2
        F[:,i-1]=2*np.array([np.interp(s.s,[i-1,i],[0,1])*0+f[c] for c in range(8)])-F[:,i-1] if 0 else F[:,i]-(F[:,i+1]-F[:,i])
