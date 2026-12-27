# A car thrown at a steel rail on a straight, next to two crash tests: 97 km/h, 25 degrees, out again at 47 and 50 (TTI 9-1002-4, 405160-20). wall_check.py
import sys,os; sys.path.insert(0,os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import numpy as np, drive as dr, test_car as tc, knocks
class Straight(dr.Road):
    def __init__(s): n=200; s.at=np.arange(n)*2.; s.x=s.at.copy(); s.y=s.h=s.curv=s.slope=np.zeros(n); s.width=np.full(n,9.); s.length=s.at[-1]
def crash(deg,kmh=97.):
    m,e=dr.ae86(); r=Straight(); c=tc.Car(m,e,kmh,4); z=c.z; z[2]=np.radians(deg); z[0]=50.; z[1]=4.5-.8-2.*np.sin(z[2])-.6; hands=np.array([0.,0.,0.,0.,1.,2.]); out=None; first=None; k=0; s=50.
    while c.t<2. and s<390:
        for _ in range(20): tc.step(z,hands,*c.p,c.grip_at,0.,c.row)
        s=r.place(z[0],z[1],z[2],s)[0]
        if knocks.wall(z,m,r,s)>.01 and first is None: first=c.t
        if first is not None and c.t>first+.5: break
    return c.v*3.6,np.degrees(z[5])
if __name__=='__main__':
    print('crash tests: 97 km/h at 25 degrees -> 47 and 50 km/h')
    for d in(3,6,10,15,25): print('%2d degrees: 97 -> %.0f km/h half a second later, turning %+.0f deg/s'%(d,*crash(d)))
