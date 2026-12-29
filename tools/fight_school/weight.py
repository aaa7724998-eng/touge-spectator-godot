"""How far can the weight alone bring the tail out, no hand brake, no gas? weight.py METRE (Irohazaka, AE86): tries at random for 40 s, prints the best three"""
import sys,pickle,time; sys.path[:0]=['tools','tools/fight_school']
import numpy as np, four_eye as f4
from four_eye import *
x0=float(sys.argv[1]); F=Four('irohazaka_dh','ae86'); E=F.E
E.grip[:]=pickle.load(open(HERE+'irohazaka_dh_ae86_grip.pkl','rb'))['grip']
b=[b for b in F.K.bends if abs(b['x']-x0)<6][0]; st=F.arrive(b,110); g0=E.grip.copy(); rng=np.random.default_rng(0); R=[]
print(b, 'speed there', np.hypot(st[0][3],st[0][4])*3.6)
lo=np.array([.7,0,0.,3,0,6,.25,.05,.5,0,0,.6,0,0]); hi=np.array([1.8,30,1.,35,1.3,30,.3,.06,.6,1,.1,1.8,.01,.01])
t0=time.time()
while time.time()-t0<40:
    h=lo+(hi-lo)*rng.random(14)
    if len(R)>800 and rng.random()<.7:
        R.sort(key=lambda r:-r[0]); h=np.clip(R[rng.integers(30)][1]+rng.normal(size=14)*(hi-lo)*.08,lo,hi)
    E.grip[:]=g0; E.grip[max(b['a']-14,0):b['b']+2]=h[0]
    B=np.r_[b['x'],b['y'],b['side'],h]
    o=go(st[0].copy(),st[1],st[2],True,b['y']+5,E.car,E.road,E.r.slope,F.K.width,F.K.rows(),B,0.,F.K.box)[0]
    q=(o[:,1]>b['x']-h[1])&(o[:,1]<b['x']+22)&(o[:,6]<.05)&(np.cumsum(o[:,10]>-.1)==0)
    k=q.nonzero()[0]
    if len(k)<3: continue
    R.append((np.degrees(o[k,3].max()),h,o,k[np.argmax(o[k,3])]))
R.sort(key=lambda r:-r[0]); print(len(R),'tries')
for r in R[:3]:
    o=r[2]; print('by weight %.1f deg at %.0f m |'%(r[0],o[r[3],1]-b['x']),' '.join('%s %.2f'%a for a in zip(NAMES,r[1])))
    s=np.arange(b['x']-36,b['x']+24,5.); g=lambda c,k=1.,d=1:np.round(np.interp(s,o[:,1],o[:,c])*k,d)
    for n,a in (('tail',g(3,57.3,0)),('kmh',g(2,3.6,0)),('hand',g(5,57.3*b['side'],0)),('brk',g(7)),('front',g(8)),('rear',g(9)),('gx',g(11)),('gy',g(12,b['side'])),('place',g(14,b['side']))): print('  ',n,a)
