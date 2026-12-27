# One driver, all six hairpins, nobody else on the road: drives any number of seconds slower than the fastest (laps of wear.py), with or without the
import time
# same small human errors in every bend, and is told afterwards what it cost: seconds, tires, wheels that stood, metres off his line.
from duel import *
import wear,pickle
A,B=wear.A,wear.B; W=S+'wear/'
LATE_M,FOOT=4.,.08      # one standard deviation, never more than two: braking point 4 m off, foot 8 % off. A guess, the same for every pace, made before the first run
def keep(name,g):      # a lap as the hands want to have it
    X,U=g; m=wear.ready('four')['model']; a=m['wheelbase']*(1-m['front_weight']); o=np.vstack([X[:5],U[:3],U[0]-np.arctan2(X[0]*np.sin(X[1])+a*X[2],X[0]*np.cos(X[1]))]); [np.save(S+'sf_dry_%s%s.npy'%(name,x),v) for x,v in(('',o),('_w',U[3:7]),('_b',X[5:9]))]; LANES[name]=(name,name)
def shifted(F,i,j,lo,dx):
    """He brakes dx nodes later (less than 0: earlier) than the line says; by the middle of the bend it is the line again."""
    n=np.arange(780.); p=lo+int(np.argmax(F[0,lo:i+1])); mid=(i+j)/2; m=np.where(n>=p,np.maximum(n-dx*np.clip((mid-n)/(mid-i+6),0,1),p),n); G=F.copy()
    for c in(0,5,7): G[c]=np.interp(m,n,F[c])
    return G
class Style:      # any pace in between: what he practised, mixed from the two next to it
    def __init__(s,names,at): s.at=np.array(at,float); s.F=[prep(n)['F'] for n in names]; s.K=[gains(n) for n in names]
    def __call__(s,x):
        x=min(max(x,s.at[0]),s.at[-1]); i=min(int(np.searchsorted(s.at,x,'right'))-1,len(s.at)-2) if len(s.at)>1 else 0
        if len(s.at)<2: return s.F[0],s.K[0]
        w=(x-s.at[i])/(s.at[i+1]-s.at[i]); return s.F[i]*(1-w)+s.F[i+1]*w,s.K[i]*(1-w)+s.K[i+1]*w
def joined(style,xs,bends):
    """Another pace in every bend, chosen before it: from the end of the last bend he goes over to it smoothly, in the bend nothing changes."""
    F,K=style(xs[0]); n=np.arange(780.)
    for b in range(1,len(xs)):
        a=bends[b-1][1]+2; w=np.clip((n-a)/20,0,1); w=w*w*(3-2*w); Y,KY=style(xs[b]); G=F*(1-w)+Y*w; G[4]+=np.gradient(w)/2*(Y[3]-F[3]); F,K=G,K*(1-w[:,None,None])+KY*w[:,None,None]
    return F,K
def lap(q):
    """q: names of the practised laps, their paces, pace (or one for each bend), errors on, seed, grip under the four wheels."""
    names,at,x,err,sd,grip=q
    for n in names: LANES.setdefault(n,(n,n))
    st=Style(names,at); d=Driver(names[0],A,sd); bn=d.bends; F,K=joined(st,x if np.ndim(x) else [x]*6,bn); r=np.random.default_rng([sd,9]); late,foot=np.clip(r.standard_normal((2,6)),-2,2)*np.array([[LATE_M],[FOOT]])*err
    for b,(i,j,_) in enumerate(bn):
        if late[b]: F=shifted(F,i,j,max(i-60,bn[b-1][1] if b else A),late[b]/2)
    d.F,d.K=F,K; d.adv=99.; d.args=(NOBODY,0,False); d.P=NOBODY; d.P2={-1:NOBODY,1:NOBODY}; usual=d.WT; A0=d.A; d.A=lambda m:(np.array(grip,float),*A0(m)[1:]); f=np.interp(np.arange(780),*zip(*[(b[1]+2,k) for k,b in enumerate(bn)])) ; t=0.; walls=[]; rub=[]
    while d.s<B+1 and t<100:
        d.think(); b=next((k for k,z in enumerate(bn) if d.s<=z[1]+2),5); d.WT=np.array([*usual,1+foot[b]])
        for i in range(10):
            d.drive(i*.01,.01); h=wall(d); rub.append((d.s,*d.z[36:40]))
            if h>.3: walls.append((float(d.s),round(h*3.6,1)))
        d.WT=usual; d.shift(); t+=.1
        if np.hypot(*d.z[3:5])<1.5: break
    o=d.out[:d.no]; s=o[:,31]; u=np.arange(780); T=np.interp(B,s,o[:,0])-np.interp(A+.5,s,o[:,0]) if s[-1]>=B else np.nan; off=abs(o[:,32]-np.interp(s,u,F[3])); E=[A]+[bn[k][1]+5 for k in range(5)]+[B]; rub=np.array(rub); per=[]
    for k in range(6):
        c=(s>=E[k])&(s<E[k+1])
        if c.sum()<5 or s[-1]<E[k+1]: per.append(None); continue
        per.append(dict(t=np.interp(E[k+1],s,o[:,0])-np.interp(E[k]+.5*(k==0),s,o[:,0]),lock=(o[c][:,16:18].max(1)>2).sum()*.01,off=off[c].max(),wall=max([h for p,h in walls if E[k]<=p<E[k+1]],default=0.),tail=np.degrees(abs(o[c,5])).max(),slide=(o[c][:,18:20].min(1)>1).sum()*.01,four=(o[c][:,16:20].min(1)>.95).sum()*.01,late=late[k],foot=foot[k]))
    c=(s>=A)&(s<B); return q,dict(T=T,loss=rub[-1,1:]/1000,load=o[c][:,12:16].mean(0),per=per,end=float(s[-1]),worn=rub[::5],spin=float(np.degrees(abs(o[c,5])).max())),o[::4].copy()
def bad(p): return p is None or p['lock']>=.3 or p['off']>=1. or p['wall']>=4
PLAN=dict(wear=(.5,2.,3.,5.75),even=(0.,1.75,2.75,5.25))      # the practised laps, as planned; x = 0, about 1, 2 and 4 seconds slower as driven (measured: practised.json)
def names(who,how): return ['w%s%.2f'%(who,PLAN['wear'][0])]+['%s%s%.2f'%(how[0],who,p) for p in PLAN[how][1:]]
def hands(n): LANES[n]=(n,n); gains(n)
def save_all():
    for who in('four','grip'):
        for how,fn in(('wear','ladder'),('even','even')):
            O=pickle.load(open(W+'%s_%s_down.pkl'%(fn,who),'rb'))
            for n,p in zip(names(who,how),PLAN[how]): keep(n,O[p]['g'])
def practise(p):
    """How much slower than his fastest he really goes with each practised lap, without mistakes put in: seeds 11 to 14, never used again."""
    save_all(); p.map(hands,sorted({n for w in('four','grip') for h in PLAN for n in names(w,h)}),chunksize=1); J=sorted({(w,n) for w in('four','grip') for h in PLAN for n in names(w,h)}); r=p.map(lap,[((n,),(0.,),0.,0,s,(1,)*4) for w,n in J for s in(11,12,13,14)],chunksize=1); T={}
    for k,(w,n) in enumerate(J): T[n]=[x[1]['T'] for x in r[4*k:4*k+4]]; print(n,'%.2f s'%np.mean(T[n]),np.round(T[n],2),'wide',[sum(map(lambda z:z is None or z['off']>=1,x[1]['per'])) for x in r[4*k:4*k+4]],flush=True)
    out={}
    for w in('four','grip'):
        t0=float(np.median(T[names(w,'wear')[0]])); out[w]=dict(fastest=t0,**{h:[float(np.median(T[n]))-t0 for n in names(w,h)] for h in PLAN}); print(w,out[w])
    json.dump(out,open(W+'practised.json','w'),indent=1)
if __name__=='__main__' and sys.argv[1]=='practise':
    with Pool(4) as p: practise(p)
XS=(0.,.5,1.,1.5,2.,3.,4.)
def job(who,how,x,err,sd,grip=(1,)*4):
    P=json.load(open(W+'practised.json')); return (names(who,how),P[who][how],x,err,sd,grip)
def had(tag): return pickle.load(open(W+tag+'.pkl','rb')) if os.path.exists(W+tag+'.pkl') else {}      # goes on where it was stopped
def save(tag,D): pickle.dump(D,open(W+tag+'.pkl','wb'))
def exam(p,N=12):      # half of the paces (0.5, 1.5, 3) were never practised, nor were the seeds
    K=[(who,how,x,e,s) for s in range(101,101+N) for who in('four','grip') for how in PLAN for x in XS for e in(1,0) if not(how=='even' and x==0) and (e or s<103)]; D=had('exam'); K=[k for k in K if k not in D]
    for k,r in zip(K,p.imap(lap,[job(*k) for k in K],chunksize=1)):
        D[k]=r[1:]
        if len(D)%26==0: print(len(D),'done of these',len(K),flush=True); save('exam',D)
    save('exam',D)
def more(p,N=8):      # another pace in every bend; and less grip in front or behind, with the hands learned on fresh tires
    K=[(who,'wear','mix',1,s) for s in range(201,201+N) for who in('four','grip')]+[(who,'wear',x,1,s,g) for s in range(101,101+N) for who in('four','grip') for x in(0.,2.) for g in((1,1,.97,.97),(1,1,.94,.94),(1,1,.9,.9),(.94,.94,1,1))]; D=had('more'); K=[k for k in K if k not in D]
    J=[job(*k[:2],list(np.random.default_rng(k[4]).random(6)*4),*k[3:]) if k[2]=='mix' else job(*k) for k in K]
    for k,r in zip(K,p.imap(lap,J,chunksize=1)):
        D[k]=r[1:]
        if len(D)%16==0: print(len(D),'done of these',len(K),flush=True); save('more',D)
    save('more',D)
if __name__=='__main__' and sys.argv[1] in('exam','more'):
    save_all()
    with Pool(4) as p: globals()[sys.argv[1]](p)
