import duel,json,sys
from drill4 import *
import pickle
def go(q):
    deg,mu,wheel=q[:3]; wall.__globals__['RUB']=mu; f=Driver('grip@.95',200,0); n=392; f.c=place(f.LN[0],n); f.z=f.c.z; f.row=f.c.row; f.j=n-1; f.s=float(n); f.adv=99.; f.why='x'; f.args=(NOBODY,0,False); f.P=NOBODY; f.P2={-1:NOBODY,1:NOBODY}; h=f.G[2][n]; v=q[3]
    room=f.R['W'][n]/2-.82-2*np.sin(np.radians(deg))-q[3]*np.sin(np.radians(deg))*.35; f.z[0]=f.G[0][n]-room*np.sin(h); f.z[1]=f.G[1][n]+room*np.cos(h); f.z[2]=h+np.radians(deg); f.z[3]=v; f.z[4]=f.z[5]=0; f.z[6:10]*=v/f.z[6:10].mean(); t=0.; k0=f.K; S_=[]; Y=[]; T=[]; tot=0.; first=None
    while t<2.6 and f.s<600:
        if wheel and True: f.K=k0*0; f.off[:]=0; f.F=f.F.copy(); f.F[6][:]=0; f.F[7][:]=0.      # hands still and off the gas until he understands
        else: f.K=k0; f.F=f.LN[0]['F']; f.think()
        for i in range(10):
            f.drive(i*.01,.01); y0=f.z[5]; q_=wall(f)*3.6; tot+=q_
            if q_>.05 and first is None: first=t+i*.01
            S_.append(3.6*np.hypot(*f.z[3:5])); Y.append(np.degrees(f.z[5])); T.append(t+i*.01)
        f.shift(); t+=.1
    S_,Y,T=map(np.array,(S_,Y,T)); k=(T>=first)&(T<first+.5); return q,S_[T<first][-1],S_[k][-1],Y[k].min(),Y[k].max(),tot,f.out[:f.no]
if __name__=='__main__':
    import pickle; go((5,.9,1,27.)); D={}
    with Pool(3) as p:
        for q,a,b,y0,y1,tot,o in p.imap(go,[(25.,.9,1,27.),(25.9,.9,1,26.95),(3,.9,1,27.8),(6,.9,1,27.8),(10,.9,1,27.8),(15,.9,1,27.8),(10,.35,1,27.8),(25.,.35,1,27.)]): D[q]=o; print('%.1f deg rub %.2f | %.0f -> %.0f km/h | turning %+.0f to %+.0f'%(q[0],q[1],a,b,y0,y1),flush=True)
    pickle.dump(D,open(S+'wallt.pkl','wb'))
    # two cars that brush each other: nothing is won or lost but speed between them
    class O: pass
    a,b=O(),O(); f=Driver('grip@.95',200,0)
    for x,z in((a,[0,0,0,28.,0,0]),(b,[-1.5,1.55,0.,24.,-2.,0])): x.z=np.zeros(44); x.z[40:44]=40.; x.z[:6]=z; x.c=f.c
    M=lambda:np.array([sum(np.cos(x.z[2])*x.z[3]-np.sin(x.z[2])*x.z[4] for x in(a,b)),sum(np.sin(x.z[2])*x.z[3]+np.cos(x.z[2])*x.z[4] for x in(a,b)),sum(1.46*x.z[5]+x.z[0]*x.z[4]-x.z[1]*x.z[3] for x in(a,b))]); E=lambda:sum(x.z[3]**2+x.z[4]**2+1.46*x.z[5]**2 for x in(a,b))/2; p0=M(),E(); P0=[x.z[:2].copy() for x in(a,b)]; J=bump(a,b)
    for x,q in zip((a,b),P0): x.z[:2]=q
    print('brush: knock %.1f km/h | push before %s after %s | energy %.1f -> %.1f | speeds %.1f %.1f turning %.0f %.0f'%(J*3.6,p0[0].round(3),M().round(3),p0[1],E(),a.z[3]*3.6,b.z[3]*3.6,np.degrees(a.z[5]),np.degrees(b.z[5])))
