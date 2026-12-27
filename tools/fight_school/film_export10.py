# film_export10.py OUTDIR key=bend,move,defence,seed,title ...   from the last quick look of drill10
from drill10 import *

T=pickle.load(open(S+'look_four@.95_grip@.95_0.8_0.pkl','rb')); u=np.arange(780); h=prep('four@.95')['h']; B=Driver('four@.95',200,0).bends
def rows(o): o=o[o[:,31]<778][::4]; s=o[:,31]; xi=(o[:,3]-np.interp(s,u,h)+np.pi)%(2*np.pi)-np.pi; return np.round(np.c_[o[:,:31],700+2*s,o[:,32],xi],4).tolist()
for a in sys.argv[2:]:
    f,x=a.split('='); b,m,d,sd,t=x.split(',',4); r=T[int(b),m,d,int(sd)]; C=r[3]; i,j,_=B[int(b)]; q=(C[:,2]>i-6)&(C[:,2]<(i+j)/2); print(t,cell10(r),'%.0f s, most tail on the way in %.0f deg, nearest nose %.1f m, touches %s'%(C[-1,0],abs(C[q,8]).max(),(2*(C[:,2]-C[:,1]))[C[:,2]<(i+j)/2].max(),[h_ for h_ in r[2] if h_[2]>1]))
    json.dump([dict(title=n,note=t,marks=[],log=rows(o),rev=[],fight=1) for n,o in zip(('抓地','最快'),r[4])],open(sys.argv[1]+'/tests_%s.json'%f,'w'))
