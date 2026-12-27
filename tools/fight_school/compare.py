# The best lap against the real drive, bend by bend. compare.py LAP REAL...
import sys,os,pickle; sys.path.insert(0,os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import numpy as np,drive as dr
D=os.path.dirname(os.path.abspath(__file__))+'/data/lap3/'
CUTS=[458,560,650,770,860,970,1080,1200,1330,1468]
lap=pickle.load(open(D+sys.argv[1]+'.pkl','rb')); s=np.arange(lap['X'].shape[1])*lap['step']; r=dr.Road()
top=[int(700+a) for a in CUTS[:-1]]
print('metres      demo  | '+' | '.join('%-34s'%n for n in sys.argv[2:])); print('               s  | '+' | '.join('lost s  slowest km/h (demo)  place m' for n in sys.argv[2:]))
for a,b in zip(CUTS[:-1],CUTS[1:]):
    z=(s>=a)&(s<=b); T=np.interp(b,s,lap['t'])-np.interp(a,s,lap['t']); o='%4d-%4d  %5.2f  | '%(a,b,T)
    for n in sys.argv[2:]:
        k=np.load(D+'real_%s.npy'%n); w=(k[:,1]>=a)&(k[:,1]<=b)
        if k[-1,1]<b: continue
        t=np.interp(b,k[:,1],k[:,0])-np.interp(a,k[:,1],k[:,0]); o+='%+5.2f   %4.1f (%4.1f)          %.2f      | '%(t-T,k[w,2].min()*3.6,lap['X'][0,z].min()*3.6,np.abs(k[w,5]-np.interp(k[w,1],s,lap['X'][3])).max())
    print(o)
