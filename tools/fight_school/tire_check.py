# Does the tire do what was measured? Every measurement next to it, one line each. Then the tire under the car. tire_check.py [FONT OUT.png]
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pick import *; import tire, test_car as tc
H185=(np.arange(500,6001,500.),np.array([.112,.21,.32,.42,.51,.59,.655,.70,.735,.755,.76,.762])*1e5)
H235=(np.arange(500,8501,500.),np.array([.15,.25,.355,.46,.565,.665,.755,.835,.905,.96,1.01,1.045,1.075,1.095,1.108,1.112,1.115])*1e5)
TUV=(np.array([36,59,73,84,93,109,116.]),np.array([5570,5340,5170,5080,5000,4880,4890.]),np.array([1,.80,.735,.70,.67,.61,.59]))      # degrees, most side force, stiffness; read off the bars
def heats(q,dt,T0,air,tread,into=.5):      # W rubbed at every step -> its skin
    a=b=T0; o=[]
    for x in q:
        for _ in range(5): a,b=tire.warm(a,b,x*into/tire.INTO,0.,air,tread,dt/5)
        o.append(a)
    return np.array(o)
if __name__=='__main__':
    K=lambda n,i,L:np.array([tire.stiff(l,tire.size(n,i)['cap'],tire.size(n,i)['low'],tire.WARM) for l in L])
    for n,i,(L,y) in(('185/60R15',84,H185),('235/40R18',95,H235)): print('stiffness',n,'off by',np.round(100*(K(n,i,L)/y-1)).astype(int),'%')
    g=np.array([tire.grip(3000.,7357.,1.,t) for t in TUV[0]]); k=np.array([tire.stiff(3000.,7357.,1.,t) for t in TUV[0]]); print('heat, grip: measured',np.round(100*TUV[1]/TUV[1][0]).astype(int),'ours',np.round(100*g/g[0]).astype(int)); print('heat, stiffness: measured',np.round(100*TUV[2]).astype(int),'ours',np.round(100*k/k[0]).astype(int))
    D=np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)),'tire_heat.npz')); d=tire.size('275/35R18',95)['tread']; t=tire.size('205/60R16',96)['tread']
    for n,o,y in(('rear, drifting',heats(D['QR']*500,.1,37,25,d),D['TR']),('front, same car',heats(D['QF']*500,.1,43,25,d),D['TF']),('8 degrees on the belt',heats(D['cq']*1000,.05,33.5,33.5,t,1.),D['cy'])):
        k=np.linspace(0,len(y)-4,10).astype(int); print('warming,',n,'| measured',y[k].round().astype(int),'ours',o[k].round().astype(int),'| off by %.1f'%np.sqrt(np.nanmean((o-y)**2)))
    print('\nsize          N at 2500 N load, best slide, rolling radius, tread (275/35R18 = 1)')
    B=tire.put_on(dict(mass=1010.))['mu']
    for n,i in(('155/80R13',79),('185/70R13',86),('185/60R14',82),('195/60R14',86),('195/50R15',82),('205/50R15',86),('225/45R17',91),('235/40R18',95)):
        t=tire.size(n,i); G=tire.grip(2500.,t['cap'],B,40.); print('%-10s %6.0f  %4.1f deg  %.3f m  %.2f'%(n,G,np.degrees(np.arcsin(tire.STEEP*G/tire.stiff(2500.,t['cap'],t['low'],40.))),t['radius'],t['tread']))
    print()
    for n in('old','new'):
        q=road('down'); m=q['model']
        if n=='new': tire.put_on(m)
        out=[]
        for press in(.7,.75,.8,.9,1.):
            c=tc.Car(m,q['engine'],80)
            lock=0
            while c.v>.3 and c.t<9:
                c.step(0,0,press)
                if c.v>5: lock=max(lock,int((c.z[6:10]<.3*c.v).sum()))
            out.append('%.0f%%: %.1f m, %d locked, %.0f deg'%(press*100,c.z[0],lock,c.z[40:44].max()) if n=='new' else '%.0f%%: %.1f m, %d locked'%(press*100,c.z[0],lock))
        c=tc.Car(m,q['engine'],50,2); R=30.; st=.08; L=[]
        while c.t<40:
            v=c.v; want=50/3.6+c.t*.12; k=c.z[5]/max(v,1); st=min(st+tc.DT*(1/R-k)*6,.5); c.step(st,min(max((want-v)*1.5+.15,0),1),0)
            if c.n%200==0: L.append(k*v*v/9.81)
            if k<.7/R and c.t>2 or abs(c.slip)>.6: break
        print(n,'tire: stops from 80 km/h',out,'| most sideways %.2f g'%max(L),'| skins after that %s degrees'%np.round(c.z[40:44]) if n=='new' else '',flush=True)
