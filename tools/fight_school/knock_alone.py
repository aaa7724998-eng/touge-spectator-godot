from drill4 import *
# the same knock on the straight with nobody at the wheel to save it (hands hold the wheel where it was), how full the rear tires get
import numpy as np
for J in(2,3,4,5,6):
    o=[]
    for late in(0.,.3,9.):
        f=Driver('grip@.95',200,0); n=562; a=n-12; f.c=place(f.LN[0],a); f.z=f.c.z; f.row=f.c.row; f.j=a-1; f.s=float(a); f.adv=99.; f.why='x'; f.P=NOBODY; f.P2={-1:NOBODY,1:NOBODY}; t=0.; hit=None; K=f.K; use=[]; tail=[]; W=0.
        while t<3.2:
            if hit is None and f.s>=n: v=J/3.6; f.z[4]-=v; f.z[5]+=2.*v/1.46; hit=t; pre=100*f.row[18:20].max()
            slow=hit is not None and t-hit<late-1e-6; f.K=K*0 if slow else K
            if not slow: f.think()
            for i in range(10):
                f.drive(i*.01,.01)
                if W==0: W=wall(f)
                if hit is not None and W==0: use.append(100*f.row[18:20].max()); tail.append(abs(np.degrees(np.arctan2(f.z[4],f.z[3]))))
            f.shift(); t+=.1
            if hit is not None and t-hit>1.8 or W>0: break
        o.append('%s: rear %.0f->%.0f%%, tail %.0f%s'%(late,pre,max(use[:35]),max(tail),' then the barrier' if W>0 else ''))
    print('%d km/h | '%J+' | '.join(o),flush=True)
