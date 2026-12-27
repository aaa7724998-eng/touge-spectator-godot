# Third link: the fastest way down six hairpins of Irohazaka (and up a piece of Akagi). lap3.py first
import sys,os,time,pickle; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pick import *; import car as ae, best_lap as bl
from wear import lap as old
D=S+'lap3/'; os.makedirs(D,exist_ok=True); A,B=229,734
def ready(way='down'): q=road(way); ae.put_on(q['model']); q['engine']=ae.engine(); return q
def from_old(q):
    X,U=old('four'); n=X.shape[1]; Y=np.vstack([X,np.ones((8,n))]); m=q['model']; W=np.zeros((10,n)); W[:3]=U[:3]; W[4:8]=np.clip(U[3:7]*.12,-.9,.9); v=X[0]; W[9]=v*X[2]/9.81; return Y,W
def tell(n,q,r,a=A,b=B):
    X,U=r['X'],r['U']; be=np.degrees(abs(X[1])); z=slice(a,b); print('%-10s %s %4d tries  T %.2f s | slowest %.0f fastest %.0f km/h, angle most %.0f, shares of road over 10 deg %.0f%%, wheel most %.0f deg, spin most %.0f%%, hand brake %.2f, skins at the end %s, first %.0f%%'%(n,'ok ' if r['ok'] else 'NOT',r['tries'],r['t'][b]-r['t'][a],X[0,z].min()*3.6,X[0,z].max()*3.6,be[z].max(),100*(be[z]>10).mean(),np.degrees(abs(U[0,z])).max(),100*U[6:8,z].max(),U[3,z].max(),(X[9:13,b]*40).round(),100*(r['gear'][z]==0).mean()),flush=True)
LO,HI=170,780
def cut(q,a=LO,b=HI):
    q=dict(q); [q.__setitem__(k,np.array(q[k])[a:b]) for k in('curv','slope','width')]; return q
def bends(q,tight=1/22):      # pieces of road where it is this tight, a little before and after
    k=np.convolve(np.array(q['curv']),np.ones(5)/5,'same'); i=np.flatnonzero(abs(k)>tight); P=np.split(i,np.flatnonzero(np.diff(i)>12)+1); return [(max(p[0]-3,0),min(p[-1]+6,len(k)),np.sign(k[p[len(p)//2]])) for p in P if len(p)>3]
def chain(j):
    """One search: name, (angle to begin with, gears). First pushed there, then let go: only the clock counts."""
    name,deg,low=j; q=cut(ready()); g=pickle.load(open(D+'down_2nd.pkl','rb')); g=dict(g,X=g['X'][:,LO:HI],U=g['U'][:,LO:HI]); v0=float(g['X'][0,0]); P=bends(q); log=open(D+name+'.log','w'); r=g
    for turn in range(3 if deg or low else 2):
        hang=None
        if deg and turn==0:
            hang=np.zeros(HI-LO)
            for a,b,s in P: hang[a+2:b-4]=-s*np.radians(deg)
            G0=g['X'].copy(); G0[1]=np.where(hang!=0,hang*1.05,G0[1]); G0[4]-=np.where(hang!=0,hang,0); r=dict(r,X=G0)
        t0=time.time(); ge=bl.gears(q,r,[(a-14,b+(12 if low==1 else 2),0) [:2] for a,b,s in P] if low else ()); r=bl.solve(q,(r['X'],r['U']),*ge,start=v0,hang=hang,tries=500,seconds=400)
        sys.stdout=log; tell('%s %d'%(name,turn),q,r,A-LO,B-LO); print(r['why'],'%.0f s'%(time.time()-t0),flush=True); sys.stdout=sys.__stdout__
        pickle.dump(r,open(D+name+('_pushed' if hang is not None else '')+'.pkl','wb'))
    return name
if __name__=='__main__' and sys.argv[1]=='search':
    J=dict(grip=('grip',0,0),drift25=('drift25',25,0),drift40=('drift40',40,0),first=('first',0,1),drift30first=('drift30first',30,1)); 
    with Pool(4) as p:
        for n in p.imap_unordered(chain,[J[k] for k in(sys.argv[2:] or J)],chunksize=1): print(open(D+n+'.log').read(),flush=True)
def spare(s):
    """The plan with a little grip kept back, s of it used."""
    q=cut(ready()); q['model']['mu']*=s; g=pickle.load(open(D+'grip.pkl','rb')); r=g; X=g['X'].copy(); X[[0,2]]*=s**.5; r=dict(g,X=X); r=bl.solve(q,(X,r['U']),*bl.gears(q,g),start=float(g['X'][0,0])*s**.5,tries=400,seconds=300); r=bl.solve(q,(r['X'],r['U']),*bl.gears(q,r),start=float(g['X'][0,0])*s**.5,tries=400,seconds=300); n='grip_%.2f'%s; pickle.dump(r,open(D+n+'.pkl','wb')); return n,q,r
if __name__=='__main__' and sys.argv[1]=='spare':
    for x in sys.argv[2:]: tell(*spare(float(x)),A-LO,B-LO)
