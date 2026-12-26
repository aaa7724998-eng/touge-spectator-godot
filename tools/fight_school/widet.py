# alone, from the practised laps: time from 60 m before the bend to its middle, its end, 40 m on; and speeds. Every line, every hairpin
from drill7 import *
B=Driver('four@.95',200,0).bends; n=np.arange(780)
def T(name):
    R=prep(name); F=R['F']; v=F[0]; lat=F[3]; k=R['k']; ds=np.hypot(2*(1-lat*k),np.gradient(lat)); return np.r_[0,np.cumsum(ds/np.maximum(v,2))[:-1]],v*3.6,lat
if __name__=='__main__':
    names={'grip line':'grip@.95','grip cover':'gcover@.95','free line':'four@.95','free left':'left@.95','free right':'right@.95','free late':'late@.95'}
    D={a:T(b) for a,b in names.items()}
    for i,j,turn in B:
        m=(i+j)//2; print('m%d turns %s'%(700+2*i,'right' if turn>0 else 'left')); out='free left' if turn>0 else 'free right'
        for a in('grip line','grip cover','free line',out,'free late'):
            t,v,l=D[a]; s=i-30; print('   %-11s to middle %.2f  end %.2f  +40m %.2f s | km/h -20m %.0f in %.0f mid %.0f end %.0f +40m %.0f | side in %.1f mid %.1f end %.1f'%(a,t[m]-t[s],t[j]-t[s],t[min(j+20,770)]-t[s],v[i-10],v[i],v[m],v[j],v[min(j+20,770)],-l[i]*turn,-l[m]*turn,-l[j]*turn))
