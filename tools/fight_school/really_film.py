# A drive of really.py for tools/road_show.gd: the recorded hands go through the car once more, so the picture is the same drive.
# really_film.py OUT.json REAL title note [lap=LAP] [slippery=a,b,grip/...] [from=458] [to=1500]     lap: the best lap drives along as the second car
import sys,os,json,pickle; sys.path.insert(0,os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import numpy as np,drive as dr,test_car as tc
D=os.path.dirname(os.path.abspath(__file__))+'/data/lap3/'
out,real,title,note=sys.argv[1:5]; o=dict(a.split('=') for a in sys.argv[5:]); A,B=float(o.get('from',458)),float(o.get('to',1500))
wet=[tuple(float(x) for x in w.split(',')) for w in o['slippery'].split('/')] if 'slippery' in o else ()
m,e=dr.ae86(); r=dr.Road(); k=np.load(D+'real_%s.npy'%real); c=tc.Car(m,e,43.,2); z=c.z; z[:3]=k[0][15:18]; rows=[]; worst=0.
for i,q in enumerate(k):
    worst=max(worst,np.hypot(z[0]-q[15],z[1]-q[16])); s=q[1]; z[28]=min(z[28],q[18])
    if i%20==0: c.grip_at[:]=0; c.grip_at[:]=1
    if wet and abs(q[0]/float(o.get('look',.05))-round(q[0]/float(o.get('look',.05))))<1e-3: feel=min([1.]+[g for a,b,g in wet if a<=s<=b])
    if wet: c.grip_at[:]=feel
    for _ in range(10): tc.step(z,np.array([*q[7:11],0.,2.]),*c.p,c.grip_at,r.get('slope',s),c.row,r.get('h',s))
    if i%4==3 and i+1<len(k): n=k[i+1]; rows.append(np.r_[c.row,700+n[1],n[5],n[6]])
rows=np.array(rows); print('replay off by at most %.4f m'%worst)
s=rows[:,31]-700; t0=np.interp(A,s,rows[:,0]); rows=rows[(s>=A)&(s<=B)]; rows[:,0]-=t0
tests=[dict(title=title,note=note,marks=[],log=np.round(rows,4).tolist(),traffic=1) if 'lap' in o else dict(title=title,note=note,marks=[],log=np.round(rows,4).tolist())]
if 'lap' in o:
    p=pickle.load(open(D+o['lap']+'.pkl','rb')); X,U=p['X'],p['U']; at=np.arange(X.shape[1])*p['step']; t=p['t']-np.interp(A,at,p['t']); T=np.arange(0,np.interp(B,at,t),.02); f=lambda x:np.interp(T,t,x)
    g=np.zeros((len(T),34)); g[:,0]=T; g[:,4]=f(X[0])*3.6; g[:,5]=f(X[1]); g[:,7]=f(U[0]); g[:,8]=f(U[1]); g[:,9]=np.maximum(f(U[2]),f(U[3])); g[:,24]=f(p['gear'])+1; g[:,25]=f(X[5]); g[:,26]=f(X[7])
    for i in range(4): g[:,20+i]=f(X[0]*(1+U[4+i]))
    g[:,31]=700+f(at); g[:,32]=f(X[3]); g[:,33]=f(X[4]); tests.append(dict(title='demo',note='',marks=[],log=np.round(g,4).tolist()))
json.dump(tests,open(out,'w')); print('%d cars, %.1f s'%(len(tests),rows[-1,0]))
