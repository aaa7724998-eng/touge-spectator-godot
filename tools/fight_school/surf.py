from free import *
import time
# grip compared with dry, how much is left when sliding, slip angle (deg) at which the grip is used up. ESTIMATES
ROAD={'dry':(1,.78,8),'wet':(.75,.78,7),'leaves':(.65,.96,14),'gravel':(.55,1.,20),'snow':(.35,.95,15)}
def surface(q,r):
    g,kin,pk=ROAD[r]; m=q['model']
    m['mu']*=g; m['kinetic']=kin; m['peak']=np.radians(pk); m['full']=max(24/pk,1.7) if r!='dry' else m['full']; return q
def lapof(j):
    r,src=j; q=surface(road('down'),r); n=len(q['curv']); q.update(low=np.zeros(n),clutch=np.ones(n),calm=0.,widest=3.,nose=1e3,tries=900)
    g=np.load(S+src).copy(); s=min(1,np.sqrt(ROAD[r][0]*(1. if 'fr_s' in src or 'clean' in src else 1.8))); g[0]=np.maximum(g[0]*s,4.5); g[2]*=s; q['guess']=g; t0=time.time()
    _,t,bad,o,_=fw.drive((r,q,[])); nm='sf_%s_%s'%(r,'a' if 'fr_s' in src else 'b'); np.save(S+nm+'.npy',o); np.save(S+nm+'_w.npy',q['spins']); np.save(S+nm+'_b.npy',q['body']); return j,o,q,bad,time.time()-t0
if __name__=='__main__':
    J=[(r,s) for r in ROAD for s in('fr_s_down.npy','turn_gravel_final.npy')]
    with Pool(4) as p:
        for j,o,q,bad,s in p.imap_unordered(lapof,J,chunksize=1): look('%s %s (%.0f s)'%(j[0],'grip start' if 'fr_s' in j[1] else 'slide start',s),'down',o,q,bad)
    print('ALL')
