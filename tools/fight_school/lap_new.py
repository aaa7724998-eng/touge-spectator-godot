# The best lap from nothing: along the middle of the road, slowly, straight wheels and a little gas; no old lap anywhere. Then the same on a grid twice as fine.
# lap_new.py middle|left|right|slow [fine]
import sys,os,time,pickle; sys.path.insert(0,os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import numpy as np,drive as dr,best_lap as bl
D=os.path.dirname(os.path.abspath(__file__))+'/data/lap3/'; FROM,TO=458.,1468.      # metres that count
def piece(step=2.,m=None):
    r=dr.Road(); s=np.arange(0,r.length+.1,step); M,e=dr.ae86(); return dict(model=M,engine=e,soften=False,**{k:r.get(k,s) for k in('curv','slope','width')}),s
def nothing(q,g=.35,side=0.,kmh=60.):
    k=q['curv']; n=len(k); v=np.minimum(np.sqrt(g*9.81/np.maximum(abs(k),1e-3)),kmh/3.6); X=np.zeros((bl.NX,n)); U=np.zeros((bl.NU,n)); X[0],X[2],X[3],X[9:]=v,v*k,side,1.; U[0],U[1],U[9]=q['model']['wheelbase']*k,.3,v*v*k/9.81; return X,U
def T(r,s): return float(np.interp(TO,s,r['t'])-np.interp(FROM,s,r['t']))
def line(n,r,s,t0): z=(s>=FROM)&(s<=TO); X,U=r['X'],r['U']; print('%-14s %s T %.3f s | %d tries %.0f s | slowest %.1f, fastest %.0f km/h, angle most %.1f, wheel most %.0f'%(n,'ok ' if r['ok'] else 'NOT '+r['why'],T(r,s),r['tries'],time.time()-t0,X[0,z].min()*3.6,X[0,z].max()*3.6,np.degrees(abs(X[1,z])).max(),np.degrees(abs(U[0,z])).max()),flush=True)
def again(n,step=2.,calm=1e-3,clear=bl.CLEAR,rounds=1):
    """One more search from the lap n, finer, or without the points for calm hands."""
    g=pickle.load(open(D+'new_%s.pkl'%n,'rb')); q0,s0=piece(); q,s=piece(step); f=lambda a:np.array([np.interp(s,s0,x) for x in a]); r=dict(X=f(g['X']),U=f(g['U']),step=step); out=n
    for i in range(rounds): t0=time.time(); r=bl.solve(q,(r['X'],r['U']),*bl.gears(q,r),step=step,start=12.,tries=500,seconds=900,calm=calm,clear=clear); line('%s %gm calm %g clear %g'%(n,step,calm,clear),r,s,t0)
    pickle.dump(r,open(D+'new_%s_%g_%g_%g.pkl'%(n,step,calm,clear),'wb')); return r,s
if __name__=='__main__' and sys.argv[1]=='again': again(sys.argv[2],*[float(x) for x in sys.argv[3:]])
elif __name__=='__main__':
    n=sys.argv[1]; q,s=piece(); g=dict(middle=dict(),left=dict(side=2.),right=dict(side=-2.),slow=dict(g=.15,kmh=30.))[n]; X,U=nothing(q,**g); r=dict(X=X,U=U,step=2.)
    for i in range(4):
        t0=time.time(); ge=bl.gears(q,r) if i else (np.ones(len(s),int),np.ones(len(s))); r=bl.solve(q,(r['X'],r['U']),*ge,start=12.,tries=800,seconds=500); line('%s %d'%(n,i),r,s,t0); pickle.dump(r,open(D+'new_%s.pkl'%n,'wb'))
