# The car alone, no line, no driver worth the name. First the factory engine against the road test of Autocar, 21 April 1984; then the tuned one. car_check.py
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from concurrent.futures import ProcessPoolExecutor as Pool
from pick import *; import car, test_car as tc
def new(factory,people,kmh,gear=2): return tc.Car(car.put_on(road('down')['model'],people),car.engine(factory),kmh,gear)
def launch(j):      # clutch let go at some revs, the foot keeps the rear wheels just past their best
    factory,people,revs,slip=j; c=new(factory,people,.4,1); c.z[32:34]=1; c.z[31]=1000; free=True; o=[]
    while c.t<70:
        if free and c.z[31]>=revs: free=False; c.z[30]=0.; c.z[0]=0.
        w,v=c.z[8:10].mean(),c.v; gas=1. if free or v>25 else min(max(1-(w-v-max(slip*v,1.2))*.6,0),1)
        c.step(0,gas,0,0,1. if free else 0.,2.)
        if not free and c.n%20==0: o.append((c.t,c.z[0],c.v,c.z[28]+1,c.z[22]))
    o=np.array(o); at=lambda s:float(np.interp(s/3.6,o[:,2],o[:,0])); q=float(np.interp(402.3,o[:,1],o[:,0])); return at(96.56),at(100),q,float(np.interp(q,o[:,0],o[:,2]))*3.6,o[-1,2]*3.6,revs,slip
def stop(p):
    c=new(0,60,100,4); lock=[9.]*4; L=[]
    while c.v>.2 and c.t<9:
        c.step(0,0,p,0,1.,2.); L.append(c.z[22])
        if c.v>4: lock=np.minimum(lock,c.z[6:10]/c.v)
    return p,c.z[0],np.array(lock)
def circle(factory):      # 30 m, faster and faster; what lets go first
    c=new(0,60,40,2); R=30.; st=.08; o=[]
    while c.t<60:
        v=c.v; want=40/3.6+c.t*.12; k=c.z[5]/max(v,1); st=min(max(st+tc.DT*(1/R-k)*6,0),.55); c.step(st,min(max((want-v)*1.5+.12,0),1),0,0,0,2.); g=k*v*v/9.81
        if c.n%100==0: o.append((g,np.degrees(c.z[20]),np.degrees(st),np.degrees(c.slip) if hasattr(c,'slip') else 0,*c.row[16:20]))
        if (k<.8/R and c.t>4) or abs(np.arctan2(c.z[4],c.z[3]))>.5: break
    return np.array(o)
if __name__=='__main__':
    e=car.engine(); f=lambda e,r:np.interp((r-car.IDLE)/(car.RED-car.IDLE),*e['curve'])*e['torque']
    for n,e in(('factory',car.engine(True)),('tuned',car.engine())): print(n,'engine:',' '.join('%d:%.0f Nm/%.0f PS'%(r,f(e,r),f(e,r)*r/9549*1.3596) for r in(2500,4000,5000,5200,6000,6600,7000,7500)))
    J=[(a,b,r,s) for a,b in((1,60),(1,150),(0,60)) for r in(3000,4500,6000) for s in(.1,.2)]
    with Pool(4) as p:
        T=list(p.map(launch,J)); S=list(p.map(stop,(.5,.6,.7,.75,.8,.85,.9,1.))); C=list(p.map(circle,(0,)))[0]
    print('road test, factory car: 0-97 km/h 8.6 s, 402 m 16.4 s at 134 km/h, 190 km/h')
    for n,a,b in(('factory, driver',1,60),('factory, two people',1,150),('tuned, driver',0,60)):
        B=min((t for t,j in zip(T,J) if j[:2]==(a,b)),key=lambda t:t[2]); print('%-20s 0-97 %.1f s, 0-100 %.1f s, 402 m %.1f s at %.0f km/h, fastest %.0f km/h (clutch at %d, slip %.1f)'%(n,*B))
    print('stops from 100 km/h:',' | '.join('%.0f%% %.1f m, slowest wheels %s'%(p*100,s,l.round(2)) for p,s,l in S))
    i=C[:,0].argmax(); print('30 m circle: most %.2f g, leaning %.1f deg there, %.1f deg per g at .4 g; wheel at .2/.4/.6 g and most: %s deg; how full front %s rear %s'%(C[i,0],abs(C[i,1]),np.interp(.4,C[:i,0],abs(C[:i,1]))/.4,[round(float(np.interp(g,C[:i,0],C[:i,2])),1) for g in(.2,.4,.6)]+[round(C[i,2],1)],C[i,4:6].round(2),C[i,6:8].round(2)))
