# Can the car that is really driven do what the best lap says? It gets the hands and feet of the plan and small corrections back to it (worked out from
# the car itself, no driver, no limits of hands), from the first metre to the last, with stretching rubber and everything the plan leaves out. replay.py NAME ...
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from lap3 import *; import numba as nb,test_car as tc
OFF=np.array([.6,.05,.25,.25,.05]); HAND=np.array([.015,.06]); MOST=np.array([.06,.15])      # what counts as far off: speed, angle, turning, place, direction; how far wheel and pedal may move for it
@nb.njit(cache=True)
def geo(k,step):
    n=len(k); x=np.zeros((n,3))
    for i in range(1,n): h=x[i-1,2]+(k[i-1]+k[i])/2*step; m=(h+x[i-1,2])/2; x[i,0]=x[i-1,0]+step*np.cos(m); x[i,1]=x[i-1,1]+step*np.sin(m); x[i,2]=h
    return x
def place(z,road,i,step):      # -> metres along, metres left of the middle, direction against the road
    n=len(road)
    while i<n-2 and (z[0]-road[i+1,0])*np.cos(road[i+1,2])+(z[1]-road[i+1,1])*np.sin(road[i+1,2])>0: i+=1
    a,b=road[i],road[i+1]; g=lambda p:(z[0]-p[0])*np.cos(p[2])+(z[1]-p[1])*np.sin(p[2]); u=g(a)/(g(a)-g(b)); h=a[2]+u*(b[2]-a[2]); c=a[:2]+u*(b[:2]-a[:2]); return i,u,-(z[0]-c[0])*np.sin(h)+(z[1]-c[1])*np.cos(h),z[2]-h
def begin(q,r,road,i,d=None):
    X=r['X'][:,i].copy(); U=r['U'][:,i]
    if d is not None: X[:5]+=d
    c=tc.Car(q['model'],q['engine'],50,int(r['gear'][i])+1); z=c.z; h=road[i,2]; z[0]=road[i,0]-np.sin(h)*X[3]; z[1]=road[i,1]+np.cos(h)*X[3]; z[2]=h+X[4]; v,b=X[0],X[1]; z[3:6]=v*np.cos(b),v*np.sin(b),X[2]; z[6:10]=r['X'][0,i]*(1+U[4:8])+X[0]-r['X'][0,i]; z[18:22]=X[5:9]; z[22:24]=U[8:10]; z[24:28]=U[:4]; z[40:48]=X[9:17]*40
    m=q['model']; la,lb=m['wheelbase']*(1-m['front_weight']),m['wheelbase']*m['front_weight']
    for j in range(4):
        w=(m['track_f'] if j<2 else m['track_r'])/2*(1 if j%2 else -1); C,D=(np.cos(U[0]),np.sin(U[0])) if j<2 else (1,0); hx,hy=z[3]-z[5]*w,z[4]+(la if j<2 else -lb)*z[5]; al,ac=hx*C+hy*D,hy*C-hx*D; go=np.hypot(al,ac); z[10+j]=(z[6+j]-al)/go; z[14+j]=-ac/go
    return c
def go(q,r,road,c,i,end,K=None,du=(0,0),keep=None):
    n=i; step=r['step']; slope=np.array(q['slope']); X,U=r['X'],r['U']; p=(n,0.,X[3,i],X[4,i]); cnt=0
    while True:
        if cnt%10==0:
            p=place(c.z,road,p[0],step); at=p[0]+min(p[1],1.)
            if at>=end or cnt>200000: return c,p
            j,u=p[0],p[1]; F=(1-u)*U[:4,j]+u*U[:4,min(j+1,U.shape[1]-1)]; z=c.z; v=np.hypot(z[3],z[4]); now=np.array([v,np.arctan2(z[4],z[3]),z[5],p[2],p[3]]); want=(1-u)*X[:5,j]+u*X[:5,j+1]; e=now-want; d=np.array(du,float)
            if K is not None: d=np.clip(d-((1-u)*K[j]+u*K[min(j+1,len(K)-1)])@e,-MOST,MOST)
            pedal=F[1]-F[2]+d[1]; both=min(F[1],F[2]); gas,brk=max(pedal,0)+both,max(-pedal,0)+both
            h=np.array([F[0]+d[0],min(gas,1),min(brk,1),F[3] if pedal<.05 or F[3]>.2 else 0.,0.,2.]); want_g=int(r['gear'][j]); 
            if want_g<c.z[28]: c.z[28]=want_g
            if keep is not None: keep.append((c.z[30],at,*now,*want,*h[:4],*z[10:18],*z[40:44],z[28],z[0],z[1],z[2]))
            if abs(p[2])>7 or v<1.5: return None,p
            up=(1-u)*slope[j]+u*slope[j+1]; hd=road[j,2]*(1-u)+road[j+1,2]*u
        tc.step(c.z,h,*c.p,c.grip_at,up,c.row,hd); cnt+=1
def learn(q,r,road):
    n=r['X'].shape[1]; A,B=np.zeros((n,5,5)),np.zeros((n,5,2)); eps=np.array([.05,.004,.02,.02,.004]); eu=np.array([.004,.03]); state=lambda c,p:np.array([np.hypot(c.z[3],c.z[4]),np.arctan2(c.z[4],c.z[3]),c.z[5],p[2],p[3]])
    for i in range(n-2):
        f=lambda d,u:state(*go(q,r,road,begin(q,r,road,i,d),i,i+1,du=u))
        for j in range(5): d=np.zeros(5); d[j]=eps[j]; A[i,:,j]=(f(d,(0,0))-f(-d,(0,0)))/2/eps[j]
        for j in range(2): u=np.zeros(2); u[j]=eu[j]; B[i,:,j]=(f(np.zeros(5),u)-f(np.zeros(5),-u))/2/eu[j]
    Q=np.diag(1/OFF**2); R=np.diag(1/HAND**2); P=Q*5; K=np.zeros((n,2,5))
    for i in range(n-3,-1,-1): K[i]=np.linalg.solve(R+B[i].T@P@B[i],B[i].T@P@A[i]); M=A[i]-B[i]@K[i]; P=Q+K[i].T@R@K[i]+M.T@P@M; P=(P+P.T)/2
    K[n-2:]=K[n-3]; return K
def run(name):
    r=pickle.load(open(D+name+'.pkl','rb')) if isinstance(name,str) else name; q=ready(); q=q if r['X'].shape[1]==len(q['curv']) else cut(q); off=0 if r['X'].shape[1]==780 else LO; k=np.convolve(np.pad(np.array(q['curv']),2,'edge'),np.ones(5)/5,'valid'); road=geo(k,r['step']); K=learn(q,r,road); keep=[]; c,p=go(q,r,road,begin(q,r,road,0),0,len(k)-3,K,keep=keep); k_=np.array(keep); a,b=A-off,B-off; hf=np.array(q['width'])/2-.82
    if c is None or k_[-1,1]<b: return name,'%s: did not get round, off at %.0f m of %d'%(name,2*(k_[-1,1]-a),2*(b-a)),k_,r
    T=np.interp(b,k_[:,1],k_[:,0])-np.interp(a,k_[:,1],k_[:,0]); w=(k_[:,1]>a)&(k_[:,1]<b); e=k_[w,2:7]-k_[w,7:12]; room=np.interp(k_[w,1],np.arange(len(hf)),hf)-np.abs(k_[w,5])-np.abs(2.01*np.sin(k_[w,6])); np.save(D+name+'_real.npy',k_)
    return name,'%s: plan %.2f s, really driven %.2f s | off the plan at most (usually): speed %.1f (%.1f) km/h, angle %.1f (%.1f) deg, place %.2f (%.2f) m | least room to a barrier %.2f m | angle most %.0f deg | skins at the end %s'%(name,r['t'][b]-r['t'][a],T,abs(e[:,0]).max()*3.6,np.median(abs(e[:,0]))*3.6,np.degrees(abs(e[:,1]).max()),np.degrees(np.median(abs(e[:,1]))),abs(e[:,3]).max(),np.median(abs(e[:,3])),room.min(),np.degrees(abs(k_[w,3])).max(),k_[w,24:28][-1].round()),k_,r
if __name__=='__main__':
    for n in sys.argv[1:]: print(run(n)[1],flush=True)
