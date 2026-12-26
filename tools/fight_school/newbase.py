import sys
from four import *
AE=dict(torque=168.,curve=((0,.45,.78,1),(.6,.88,1,.86)),gears=(3.58,2.02,1.38,1.,.86),final=4.55,idle=1000.,red=8500.,shift=8150.)
def setup(r):
    q=car(r); m=q['model']; m.update(REAL); m.update(kinetic=.78,full=3); q['engine']=AE; return q
def g(j):
    r,mu,src=j; q=setup(r); q['model']['mu']*=mu
    q.update(way='best',widest=1.3,tries=600,guess=np.load(S+src).copy()); _,t,bad,o,_=fw.drive((r,q,[])); np.save(S+'nb_%s_%s.npy'%(r,mu),o); np.save(S+'nb_%s_%s_w.npy'%(r,mu),q['spins']); return j,bad,o,q
def more(o,q):
    z=slice(200,725); P=q['model']['peak']; B=np.degrees(abs(o[1])); w=q['spins'][2:]*P*100; i=200+B[z].argmax()
    print('   biggest %.0f deg at gas %.0f%% brake %.0f%% rear %+.0f/%+.0f%%; most spin %+.0f%%, drag %+.0f%%'%(B[i],100*o[6,i],100*o[7,i],*w[:,i],w[:,z].max(),w[:,z].min()),flush=True)
if __name__=='__main__':
    with Pool(4) as p:
        for j,bad,o,q in p.imap_unordered(g,[('clean',1.,'turn_clean_spin_.npy'),('leaves',1.,'old_leaves_0.78_3_14.npy'),('gravel',1.,'old_gravel_0.78_3_20.npy')]): tell2(j,bad,o,q); more(o,q)
    print('ALL')
