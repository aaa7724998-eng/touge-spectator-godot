# Why does a front wheel lock under braking? One driver alone, no car anywhere: lap's pedal, driver's pedal, load and spin of every wheel
from drill7 import *
def run(q):
    n,sd,think=q; f=Driver(n,200,sd); f.args=(NOBODY,0,False); f.adv=99.; f.P=NOBODY; f.P2={-1:NOBODY,1:NOBODY}; t=0.
    while f.s<740 and t<62:
        if think: f.think()
        for i in range(10): f.drive(i*.01,.01)
        f.shift(); t+=.1
    return q,f.out[:f.no],f.LN[0]['F']
if __name__=='__main__':
    J=[(n,0,k) for n in('grip@.95','four@.95') for k in(1,0)]
    with Pool(4) as p:
        for q,o,F in p.imap(run,J):
            U=o[:,16:20]; dt=np.gradient(o[:,0]); br=np.interp(o[:,31],np.arange(780),F[7]); on=br<-.1
            print(q[0],'thinks ahead' if q[2] else 'only the lap and the corrections','| braking %.1f s | past 150%% of the best slip: FL %.1f FR %.1f RL %.1f RR %.1f s'%(dt[on].sum(),*[dt[on&(U[:,w]>1.5)].sum() for w in range(4)]))
            np.save('/tmp/lock_%s_%d.npy'%(q[0][:4],q[2]),np.c_[o,br])
