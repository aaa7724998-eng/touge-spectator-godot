# What the drives of race_drive.py show: python tell_race.py
from race_drive import *
if __name__=='__main__':
    D=pickle.load(open(OUT+'drive.pkl','rb')); np.set_printoptions(precision=1,suppress=True,linewidth=200)
    for e in(0.,.5,1.):
        for w in('four','grip'):
            G={}
            for h in('now','ahead'):
                n='%s_%s_0.20_0.970'%(h,w); X={k[3]:D[k][0] for k in D if k[0]==n and k[2]==e}; G[h]=X; seen=[p for x in X.values() for p in x['per'][:next((i for i,p in enumerate(x['per']) if p is None),99)+1]]; T=[x['T'] for x in X.values()]
                print('errors x%.1f %s %-5s finished %d of %d, time %.1f, bad bends %d of %d, lost kJ'%(e,w,h,np.isfinite(T).sum(),len(T),np.nanmean(T),sum(map(bad,seen)),len(seen)),np.mean([x['lost'] for x in X.values() if np.isfinite(x['T'])] or [[np.nan]*4],0),'stopped at bend',[1+x['per'].index(None) for x in X.values() if not np.isfinite(x['T']) and None in x['per']])
            both=[s for s in G['now'] if np.isfinite(G['now'][s]['T']) and np.isfinite(G['ahead'][s]['T'])]
            if both:
                g=np.array([G['now'][s]['clock']-G['ahead'][s]['clock'] for s in both]); c=[int(q*(g.shape[1]-1)) for q in(.125,.25,.375,.5,.625,.75,.875,1)]; g=g-g[:,:1]; print('   ahead is in front by (s) after each eighth',g[:,c].mean(0),'at the finish, each',np.sort(g[:,-1]))
