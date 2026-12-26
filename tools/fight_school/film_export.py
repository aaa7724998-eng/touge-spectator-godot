from drill7 import *
n='defend_four@.95_grip@.95_3_0.pkl'; N=pickle.load(open(S+n,'rb'))
for nm,T in(('round',N),):
    for m in ATT:
        q=[r[3] for a,r in T.items() if a[1]==m]; print(nm,m,'nearly stopped (<15 km/h): me %d him %d either %d | turned >60 deg while faster than 15: %d'%(sum(3.6*C[:,6].min()<15 for C in q),sum(3.6*C[:,5].min()<15 for C in q),sum(3.6*C[:,5:7].min()<15 for C in q),sum(((abs(C[:,7])>60)&(C[:,5]*3.6>15)).any() or ((abs(C[:,8])>60)&(C[:,6]*3.6>15)).any() for C in q)))
u=np.arange(780); h=prep('four@.95')['h']
def rows(o): o=o[o[:,31]<778][::4]; s=o[:,31]; xi=(o[:,3]-np.interp(s,u,h)+np.pi)%(2*np.pi)-np.pi; return np.round(np.c_[o[:,:31],700+2*s,o[:,32],xi],4).tolist()
for f,k,t in(('a',(5,'in0','line'),'前車不守，後車早早插進內線'),('b',(2,'in2','early'),'前車早早守住內線'),('c',(2,'in3','late'),'後車晚煞車硬插，前車最後一刻關門')):
    r=N[k]; C=r[3]; print(k,cell(r),'%.1f s'%C[-1,0],r[2][:8]); json.dump([dict(title=x,note=t,marks=[],log=rows(o),rev=[],fight=1) for x,o in zip(('抓地','最快'),r[4])],open(S+'tests_x%s.json'%f,'w'))
