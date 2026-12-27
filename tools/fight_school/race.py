# The whole pass, and tires that wear: what a tire has lost (force times sliding speed, wear.py) costs it grip, the same for every tire and everybody.
# race.py now|ahead WHO LOSS     LOSS: share of the grip gone per 1000 kJ
#   now:   as fast as it goes with the tires he has at that moment, never a thought for later
#   ahead: he knows that they wear and decides himself where to spend them
from wear import *
OUT=S+'race/'; os.makedirs(OUT,exist_ok=True)
MASTER=False      # True: no limit on how fast he moves the wheel and the pedals
def whole(who):
    q=ready(who); [q.__setitem__(x,np.array(C[x],float)) for x in('curv','slope','width')]; n=len(q['curv']); q.update(low=np.zeros(n),clutch=np.ones(n),worn=True); return q
def first_guess(q):
    cv=np.array(q['curv']); n=len(cv); v=np.minimum(np.sqrt(.7*9.81/np.maximum(abs(np.convolve(cv,np.ones(9)/9,'same')),1e-3)),26); 
    for i in range(1,n): v[i]=min(v[i],np.sqrt(v[i-1]**2+2*2*3.))
    for i in range(n-2,-1,-1): v[i]=min(v[i],np.sqrt(v[i+1]**2+2*2*5.))
    X=np.zeros((9,n)); U=np.zeros((9,n)); X[0]=np.maximum(v,6); X[2]=X[0]*cv; U[0]=cv*q['model']['wheelbase']; U[1]=.3; X[0,0]=14.; return X,U
def solve_race(q,g,loss,E0,know,lo=0,hi=None,start=None,tries=600,keep=1.,calm=.03):
    """know: the wear is part of the plan. Else E0 (4 x nodes, MJ) is simply how worn the tires are when he comes there."""
    m=q['model']; n=len(q['curv']); hi=hi or n; N=hi-lo; X0,U0=g; cv=np.convolve(np.pad(q['curv'],2,'edge'),np.ones(5)/5,'valid')[lo:hi]; up=q['slope'][lo:hi]; half=q['width'][lo:hi]/2-fw.CLEAR; D=fw.DS
    F=fw.build(q).map(N); o=ca.Opti(); X,U=o.variable(9,N),o.variable(9,N); one=ca.DM(np.ones(N)).T; E=o.variable(4,N) if know else ca.DM(E0[:,lo:hi]); left=keep*(1-loss*E)      # keep: his hands cannot hold the last bit (solo.py), so he plans with a little less than there is
    dx,dt,turns,spun,pushed,nose,tail,rub=F(X,U,ca.DM(cv).T,ca.DM(up).T,0*one,one,left)
    o.subject_to(ca.vec(X[:,1:]-X[:,:-1]-D*(dx[:,1:]+dx[:,:-1])/2)==0); o.subject_to(ca.vec(turns[:,1:]-turns[:,:-1]-D*spun[:,1:])/5==0); o.subject_to(ca.vec(pushed)==0)
    lost=rub*ca.repmat(dt,4,1)*D/1e6
    if MASTER and lo==0: o.subject_to(o.bounded(-.9,ca.vec(U[5:7,:12]),.9)); o.subject_to(ca.vec(X[1:5,0])==ca.vec(ca.DM([0,0,0,0])))      # everybody rolls off alike: straight, in the middle, no wheel spinning
    if know: o.subject_to(E[:,0]==E0[:,lo]); o.subject_to(ca.vec(E[:,1:]-E[:,:-1]-(lost[:,1:]+lost[:,:-1])/2)*20==0); o.set_initial(E,E0[:,lo:hi])
    o.subject_to(o.bounded(-1/m['peak'],ca.vec(U[3:7,:]),15)); lb=m['wheelbase']*m['front_weight']
    if 'rear_most' in q:
        for i in(2,3): w=m['track_r']/2*(1 if i%2 else -1); al=X[0,:]*ca.cos(X[1,:])-X[2,:]*w; ac=X[0,:]*ca.sin(X[1,:])-lb*X[2,:]; o.subject_to(ca.vec((ca.atan2(ac,al)/m['peak'])**2+fw.stretch(U[3+i,:])**2)<=q['rear_most']**2)
    for s in(1,-1): z=ca.vec(X[3,:]+s*fw.HALF_LENGTH*ca.sin(X[4,:])); o.subject_to(z<=half-fw.HALF_WIDTH); o.subject_to(z>=fw.HALF_WIDTH-half)
    o.subject_to(o.bounded(4,ca.vec(X[0,:]),55)); o.subject_to(o.bounded(-1.2,ca.vec(X[1,:]),1.2)); o.subject_to(o.bounded(-fw.FULL_LOCK,ca.vec(U[0,:]),fw.FULL_LOCK)); o.subject_to(o.bounded(0,ca.vec(U[1:3,:]),1)); T=U[:,1:]-U[:,:-1]
    fast=8. if MASTER else 1.; o.subject_to(o.bounded(-fast*fw.WHEEL_RATE*D,ca.vec(T[0,:]*X[0,1:]),fast*fw.WHEEL_RATE*D))
    for f,on,off in((1,fw.GAS_ON,fw.GAS_OFF),(2,fw.BRAKE_ON,fw.BRAKE_OFF)): o.subject_to(o.bounded(-fast*D/off,ca.vec(T[f,:]*X[0,1:]),fast*D/on))
    if start is None: o.subject_to(X[0,0]==X0[0,lo]); o.subject_to(X[5:,0]==0)
    else: o.subject_to(X[:,0]==start[0]); o.subject_to(U[:3,0]==start[1][:3])
    o.minimize(D*ca.sum2(dt)+calm*(.4*ca.sumsqr(T[0,:])+.002*ca.sumsqr(T[1:3,:])+.02*ca.sum2(U[1,:]*U[2,:]))); o.set_initial(X,X0[:,lo:hi]); o.set_initial(U,U0[:,lo:hi]); o.solver('ipopt',{'print_time':0},{'max_iter':tries,'print_level':0,'sb':'yes','tol':1e-5,'acceptable_tol':1e-3,'acceptable_iter':8,'max_cpu_time':1500.})
    try: o.solve(); ok=True
    except RuntimeError: ok=False
    v=o.debug.value; X1,U1=X0.copy(),U0.copy(); X1[:,lo:hi]=v(X); U1[:,lo:hi]=v(U); d=np.array(v(dt)).ravel()*D; w=np.array(v(lost)); return dict(g=(X1,U1),ok=ok,why=o.stats()['return_status'],n=o.stats()['iter_count'],dt=d,lost=w,E=np.c_[E0[:,lo],E0[:,lo:lo+1]+np.cumsum((w[:,1:]+w[:,:-1])/2,1)])
def fresh(who):      # no wear: piece by piece first, then all of it at once
    q=whole(who); n=len(q['curv']); g=first_guess(q); Z=np.zeros((4,n)); lo=0; st=None
    while lo<n-1:
        hi=min(lo+420,n); r=solve_race(q,g,0.,Z,False,lo,hi,st); g=r['g']; print(who,'piece',lo,r['ok'],r['n'],flush=True)
        if hi==n: break
        lo=hi-70; st=(g[0][:,lo],g[1][:,lo])
    return solve_race(q,g,0.,Z,False)
def note(w,r,loss): T=np.cumsum(r['dt']); print(w,'ok' if r['ok'] else 'NOT '+r['why'],r['n'],'%.2f s'%T[-1],'halves %.2f %.2f'%(T[len(T)//2],T[-1]-T[len(T)//2]),'lost kJ',(1000*r['E'][:,-1]).round(0),'grip left %',(100*(1-loss*r['E'][:,-1])).round(1),flush=True)
if __name__=='__main__':
    how,who=sys.argv[1:3]
    if how=='fresh': r=fresh(who); note(who+' fresh',r,0.); pickle.dump(r,open(OUT+'fresh_%s.pkl'%who,'wb')); sys.exit()
    loss=float(sys.argv[3])
    if len(sys.argv)>5:      # race.py HOW WHO LOSS KEEP master
        MASTER=True; keep=float(sys.argv[4]); q=whole(who); r=pickle.load(open(OUT+'%s_%s_%.2f_0.970.pkl'%(how,who,loss),'rb')); X,U=[x.copy() for x in r['g']]; U[5:7,:12]=np.clip(U[5:7,:12],-.5,.5); r['g']=(X,U)
        for k in range(3 if how=='now' else 1): r=solve_race(q,r['g'],loss,r['E'],how=='ahead',keep=keep); note('%s %s %.2f keeps %.3f master'%(who,how,loss,keep),r,loss)
        pickle.dump(r,open(OUT+'m_%s_%s_%.2f_%.3f.pkl'%(how,who,loss,keep),'wb')); sys.exit()
    if len(sys.argv)>4:      # the same two laps, planned for hands
        keep=float(sys.argv[4]); q=whole(who); r=pickle.load(open(OUT+'%s_%s_%.2f.pkl'%(how,who,loss),'rb'))
        for k in range(3 if how=='now' else 1): r=solve_race(q,r['g'],loss,r['E'],how=='ahead',keep=keep); note('%s %s %.2f keeps %.3f'%(who,how,loss,keep),r,loss)
        pickle.dump(r,open(OUT+'%s_%s_%.2f_%.3f.pkl'%(how,who,loss,keep),'wb')); sys.exit()
    q=whole(who); b=pickle.load(open(OUT+'fresh_%s.pkl'%who,'rb')); r=b
    for k in range(4 if how=='now' else 2):      # ahead: begins from the one who does not look ahead
        r=solve_race(q,r['g'],loss,r['E'],False); note('%s now %.2f round %d'%(who,loss,k),r,loss)
    pickle.dump(r,open(OUT+'now_%s_%.2f.pkl'%(who,loss),'wb')) if how=='now' else None
    if how=='ahead': r=solve_race(q,r['g'],loss,r['E'],True,tries=900); note('%s ahead %.2f'%(who,loss),r,loss); pickle.dump(r,open(OUT+'ahead_%s_%.2f.pkl'%(who,loss),'wb'))
