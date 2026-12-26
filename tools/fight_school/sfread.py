from surf import *
import os
WB=None
def use(o,w,q):    # share of the best slip, every wheel: FL FR RL RR
    m=q['model']; P=m['peak']; a,b=m['wheelbase']*(1-m['front_weight']),m['wheelbase']*m['front_weight']; v,be,r,st=o[0],o[1],o[2],o[5]; U=[]
    for i in range(4):
        sd=(m['track_f'] if i<2 else m['track_r'])/2*(1 if i%2 else -1); al=v*np.cos(be)-r*sd; ac=v*np.sin(be)+(a if i<2 else -b)*r
        t=((st if i<2 else 0)-np.arctan2(ac,al))/P; s=w[i]; s=s*(1+.4/(1+(s/.8)**4)); U.append(np.hypot(s,t))
    return np.array(U)
def load(r,x):
    q=surface(road('down'),r) if r!='dry' else road('down'); n='sf_%s_%s'%(r,x); return np.load(S+n+'.npy'),np.load(S+n+'_w.npy'),np.load(S+n+'_b.npy'),q
def axles(o,w,b,q):     # each axle by its outside wheel, that one carries the car
    U=use(o,w,q); left=o[2]>0; return np.where(left,U[1],U[0]),np.where(left,U[3],U[2]),U
def bends(q):
    k=np.array(q['curv']); k=np.convolve(k,np.ones(7)/7,'same'); on=abs(k)>1/70; out=[]; i=200
    while i<725:
        if on[i]:
            j=i
            while j<725 and on[j] and k[j]*k[i]>0: j+=1
            if (j-i)*2>16: out.append((i,j,1/abs(k[i:j]).max(),np.degrees(abs(k[i:j].sum()*2))))
            i=j
        i+=1
    return out
def kind(f,r): return np.where(r>1.05,np.where(f>1.0,3,2),np.where(f>1.05,1,0))
if __name__=='__main__':
    B=bends(road('down')); print([(2*(350+i)-1400,'R%.0f'%R,'%.0f deg'%d) for i,j,R,d in B])
    for r in ROAD:
        for x in 'ab':
            if not os.path.exists(S+'sf_%s_%s_b.npy'%(r,x)): continue
            o,w,b,q=load(r,x); f,re,U=axles(o,w,b,q); K=kind(f,re); dt=2/o[0]*(1-o[3]*np.array(q['curv'])); z=np.zeros(780,bool)
            for i,j,_,_ in B: z[i:j]=1
            print('%-7s %s %.2f s | in bends: grip %2.0f%% under %2.0f%% tail out %2.0f%% four-wheel %2.0f%%'%(r,x,dt[200:725].sum(),*[100*dt[z&(K==c)].sum()/dt[z].sum() for c in range(4)]),'| use in bends front %.2f rear %.2f, body mean %.1f'%((f*dt)[z].sum()/dt[z].sum(),(re*dt)[z].sum()/dt[z].sum(),np.degrees((abs(o[1])*dt)[z].sum()/dt[z].sum())))
            for i,j,R,d in B:
                c=i+int(np.argmin(o[0][i:j])); sg=np.sign(np.array(q['curv'])[c]); T=dt[i:j].sum(); print('     R%2.0f %3.0f deg: %2.0f km/h body %5.1f (most %4.1f) wheel %+5.1f gas %.2f | mean front %.2f rear %.2f | %s'%(R,d,3.6*o[0][c],np.degrees(-o[1][c]*sg),np.degrees((-o[1]*sg)[i:j]).max(),np.degrees(o[5][c]*sg),o[6][c],(f*dt)[i:j].sum()/T,(re*dt)[i:j].sum()/T,' '.join('%s %.0f%%'%(n,100*dt[i:j][K[i:j]==h].sum()/T) for h,n in enumerate(('grip','under','tail','FOUR')) if (K[i:j]==h).any())))
