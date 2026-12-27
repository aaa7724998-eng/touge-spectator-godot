# A driver really drives the whole pass with tires that lose grip while he drives: hands, feet, human errors, wear, all at once (laps of race.py).
from solo import *
from race import OUT,whole
from laps import bends_all
def lane(r,keep):      # his lap as the hands want it, and what the tires still hold at every place, as planned
    n,loss=r; r=pickle.load(open(OUT+n+'.pkl','rb')); X,U=r['g']; q=whole('four'); m=q['model']; a=m['wheelbase']*(1-m['front_weight']); o=np.vstack([X[:5],U[:3],U[0]-np.arctan2(X[0]*np.sin(X[1])+a*X[2],X[0]*np.cos(X[1]))]); R=made(q,o,U[3:7],X[5:9]); R['left']=1-loss*r['E']; return R
def master(name): return name[:2]=='m_'      # hands and feet without limits
def teach_whole(name,loss,p):
    fn=OUT+'K_%s.npy'%name; R=lane((name,loss),1.)
    if not os.path.exists(fn): wx=WX.copy(); wx[3:5]*=.5; np.save(fn,teach(R,4,len(R['k'])-8,p,1 if master(name) else 3,.01 if master(name) else .1,2. if master(name) else 1.,wx,np.array([2,2])*WU))
def shift_(F,i,j,lo,dx):      # solo.shifted, for a road of any length
    n=np.arange(float(F.shape[1])); p=lo+int(np.argmax(F[0,lo:i+1])); mid=(i+j)/2; m=np.where(n>=p,np.maximum(n-dx*np.clip((mid-n)/(mid-i+6),0,1),p),n); G=F.copy()
    for c in(0,5,7): G[c]=np.interp(m,n,F[c])
    return G
class Racer(Driver):
    def __init__(s,name,loss,a,seed):
        s.name=name; s.loss=loss; s.R=R=lane((name,loss),1.); s.F=R['F']; s.K=np.load(OUT+'K_%s.npy'%name); s.c=place(R,a); s.z=s.c.z; s.row=s.c.row; s.j=a-1; s.s=float(a); s.lat=float(R['F'][3][a]); s.out=np.zeros((40000,33)); s.no=0; s.off=np.zeros((2,6)); s.mode=0; s.side=0; s.rng=np.random.default_rng(seed); s.near=.5; s.why='line'; s.adv=99.; s.G=(R['cx'],R['cy'],R['h'],R['k']); s.junk=np.zeros((1,33)); s.jr=np.zeros_like(s.row); s.P=NOBODY; s.P2={-1:NOBODY,1:NOBODY}; s.bends=[(i,j,1 if R['k'][(i+j)//2]>0 else -1) for i,j,_,d in bends_all(np.array(R['q']['curv'])) if d>100]
    def A(s,m): R=s.R; return (np.clip(1-s.loss*s.z[36:40]/1e6,.3,1),*s.G,R['up'],R['W'],*m)      # the tires as they are now: under the car, and in his head
def go(q):
    name,loss,err,sd,to=q; A0=6; d=Racer(name,loss,A0,sd); n=len(d.R['k']); B=min(to or n,n)-12; bn=[b for b in d.bends if b[0]>A0+20 and b[1]<B]; N=len(bn); r=np.random.default_rng([sd,9]); late,foot=np.clip(r.standard_normal((2,N)),-2,2)*np.array([[LATE_M],[FOOT]])*err; F=d.F
    for b,(i,j,_) in enumerate(bn):
        if late[b]: F=shift_(F,i,j,max(i-60,bn[b-1][1] if b else A0),late[b]/2)
    d.F=F; usual=d.WT; t=0.; walls=[]; worn=[]
    while d.s<B+1 and t<400:
        worn.append((d.z[30],*(100*(1-loss*d.z[36:40]/1e6)))); d.think(); b=next((k for k,z in enumerate(bn) if d.s<=z[1]+2),N-1); d.WT=np.array([*usual,1+foot[b],2. if master(name) else 1.])
        for i in range(10):
            d.drive(i*.01,.01); h=wall(d)
            if h>.3: walls.append((float(d.s),round(h*3.6,1)))
        d.WT=usual; d.shift(); t+=.1
        if np.hypot(*d.z[3:5])<1.5: break
    o=d.out[:d.no]; s=o[:,31]; off=abs(o[:,32]-np.interp(s,np.arange(n),F[3])); per=[]
    for b,(i,j,_) in enumerate(bn):
        c=(s>=i-25)&(s<j+8); per.append(None if s[-1]<j+8 else dict(lock=(o[c][:,16:18].max(1)>2).sum()*.01,off=off[c].max(),wall=max([h for p,h in walls if i-25<=p<j+8],default=0.),tail=np.degrees(abs(o[c,5])).max(),late=late[b],foot=foot[b]))
    at=np.arange(A0+2,B,5); return q,dict(T=np.interp(B,s,o[:,0])-np.interp(A0+2,s,o[:,0]) if s[-1]>=B else np.nan,end=float(s[-1]),at=at,clock=np.where(at<=s[-1],np.interp(at,s,o[:,0]),np.nan),lost=d.z[36:40]/1000,per=per,walls=walls,seconds=t,worn=worn),o[::4].copy()
def say(r):
    q,x,_=r; e=[p for p in x['per'] if p]; print(q,'T %.2f to node %d of bends %d/%d | wide %d stood %d wall %d, most off %.1f | lost kJ'%(x['T'],x['end'],len(e),len(x['per']),sum(p['off']>=1 for p in e),sum(p['lock']>=.3 for p in e),sum(p['wall']>=4 for p in e),max([p['off'] for p in e],default=0)),x['lost'].round(0),'grip left',(100*(1-q[1]*x['lost']/1000)).round(0),flush=True)
LAPS=sys.argv[4].split(',') if len(sys.argv)>4 else ['%s_%s_0.20_0.970'%(h,w) for w in('four','grip') for h in('now','ahead')]
if __name__=='__main__':      # race_drive.py TAG ERROR,.. SEED,..   goes on where it was stopped
    tag=sys.argv[1]; errs=[float(x) for x in sys.argv[2].split(',')]; seeds=[int(x) for x in sys.argv[3].split(',')]; fn=OUT+tag+'.pkl'; D=pickle.load(open(fn,'rb')) if os.path.exists(fn) else {}
    with Pool(4) as p:
        for n in LAPS: teach_whole(n,.2,p)
        for r in p.imap_unordered(go,[q for s in seeds for e in errs for n in LAPS for q in [(n,.2,e,s,int(sys.argv[5]) if len(sys.argv)>5 else 0)] if q not in D],chunksize=1): D[r[0]]=r[1:]; say(r); pickle.dump(D,open(fn,'wb'))
