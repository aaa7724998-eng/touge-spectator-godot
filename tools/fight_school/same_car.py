# Are the car of the best lap and the car that is driven one car? The same moment given to both: what do the tires push, how does it turn. same_car.py
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pick import *; import car as ae,best_lap as bl,test_car as tc,tire,casadi as ca
q=road('down'); ae.put_on(q['model']); m=q['model']; e=ae.engine(); f=bl.model(m,e); R=np.random.default_rng(1); bad=[]
for n in range(300):
    v=R.uniform(7,28); be=R.uniform(-.7,.7)*(n%3>0); r=R.uniform(-1,1)*8/v; st=R.uniform(-.5,.5); gas,brake,hand=[(1,0,0),(.5,0,0),(0,.6,0),(0,.3,.5)][n%4]; k=R.uniform(-.1,.25,4)*(gas>0)-R.uniform(0,.2,4)*(gas==0); g=1 if v<24 else 2; up=R.uniform(-.1,.1); xi=R.uniform(-.7,.7)
    body=[R.uniform(-.01,.01),0,R.uniform(-.04,.04),0]; hot=R.uniform(37,90,8); gx,gy=R.uniform(-.5,.5),R.uniform(-.6,.6)
    X=np.r_[v,be,r,0,xi,body,hot/40]; dx,ds,fa,gi,fi,lost=[np.array(x).ravel() for x in f(X,np.r_[st,gas,brake,hand,k,gx,gy],0,up,e['gears'][g],1)]
    c=tc.Car(m,e,50,g+1,up); z=c.z; vx,vy=v*np.cos(be),v*np.sin(be); z[2]=xi; z[3:6]=vx,vy,r; z[6:10]=v*(1+k); z[18:22]=body; z[22:24]=gx,gy; z[24:28]=st,gas,brake,hand; z[40:48]=hot; z[34]=0
    a,b=m['wheelbase']*(1-m['front_weight']),m['wheelbase']*m['front_weight']
    for i in range(4):
        w=(m['track_f'] if i<2 else m['track_r'])/2*(1 if i%2 else -1); C,D=(np.cos(st),np.sin(st)) if i<2 else (1,0); hx,hy=vx-r*w,vy+(a if i<2 else -b)*r; al,ac=hx*C+hy*D,hy*C-hx*D; go=np.hypot(al,ac); z[10+i]=(z[6+i]-al)/go; z[14+i]=-ac/go
    z0=z.copy(); c.step(st,gas,brake,hand,0,2.); d=(z-z0)/tc.DT
    ax,ay=d[3]-z0[4]*z0[5],d[4]+z0[3]*z0[5]; A=(ax*np.cos(be)+ay*np.sin(be),(ay*np.cos(be)-ax*np.sin(be))/v-r,d[5],d[19],d[21],*(d[40:44]/40)); Bm=(dx[0],dx[1],dx[2],dx[6],dx[8],*dx[9:13]); bad.append(np.r_[np.abs(np.array(A)-np.array(Bm)),abs(d[6:10]-fa).max(),n])
bad=np.array(bad); print('most / usual difference: speeding up m/s2, sliding out rad/s, turning rad/s2, nose, lean, skins, wheels m/s2'); print(np.round(bad[:,:-1].max(0),3)); print(np.round(np.median(bad[:,:-1],0),4)); print('worst cases',bad[np.argsort(-bad[:,0])[:4],-1],bad[np.argsort(-bad[:,2])[:4],-1])
