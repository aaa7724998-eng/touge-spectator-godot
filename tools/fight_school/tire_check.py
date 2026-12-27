# The tire on the car: does the car feel what was measured? Old and new, same car. No driver: braking straight on, and a steady circle that gets faster.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pick import *; import numba, tire, test_car as tc
def cars(): a=road('down'); b=road('down'); tire.put_on(b['model']); return dict(old=a,new=b)
if __name__=='__main__':
    x=np.linspace(0,8,400); import casadi as ca; r=ca.SX.sym('r'); f=ca.Function('f',[r],[tire.share_ca(r)]); print('both programs, same tire: differ by at most %.1e'%max(abs(float(f(v))-tire.share(v)) for v in x))
    for n,q in cars().items():
        m=q['model']; out=[]
        for press in(.7,.8,.9,1.):      # from 80 km/h, foot at once on the brake, held there
            c=tc.Car(m,q['engine'],80); c.up=0.
            while c.v>.3 and c.t<9: c.step(0,0,press)
            out.append('%.0f%%: %.1f m'%(press*100,c.z[0]))
        best=0.; worst=0
        c=tc.Car(m,q['engine'],50,2); R=30.; st=.08; L=[]      # a circle of 30 m radius, a little faster all the time
        while c.t<40:
            v=c.v; want=50/3.6+c.t*.12; k=c.z[5]/max(v,1); st+=tc.DT*(1/R-k)*6; st=min(st,.5); c.step(st,min(max((want-v)*1.5+.15,0),1),0)
            L.append((v,k*v*v/9.81,k)) if c.n%200==0 else 0
            if k<.7/R and c.t>2 or abs(c.slip)>.6: break
        L=np.array(L); print(n,'stops from 80 km/h',out,'| most sideways %.2f g'%L[:,1].max(),flush=True)
