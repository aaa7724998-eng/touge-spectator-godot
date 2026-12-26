from drill1 import *
import sys
n=sys.argv[1]; R=prep(n); F=R['F']
class D: pass
for nm,K in(('',gains(n)),):
    # can a line be driven alone, by the sampling driver, from four places?
    d=Driver('four@.95',200,0); r=[]
    for a in(200,330,470,600):
        t,room,miss,q,ok=alone(d,F,K,a,a+125,2,place(R,a)); e=abs(q[:,32]-np.interp(q[:,31],np.arange(780),F[3])); ref=(2/F[0][a:a+125]*(1-F[3][a:a+125]*R['k'][a:a+125])).sum(); print('   from m%d: went to m%.0f, most off at m%.0f'%(700+2*a,700+2*q[-1,31],700+2*q[e.argmax(),31])); r.append((t-ref,np.median(e),e.max(),room,ok))
    r=np.array(r,float); print('%-9s %s: slower than the lap by %.2f s | off the line usually %.2f most %.2f m | least room %.2f | through %d of 4'%(n,nm,r[:,0].sum(),np.median(r[:,1]),r[:,2].max(),r[:,3].min(),r[:,4].sum()),flush=True)
