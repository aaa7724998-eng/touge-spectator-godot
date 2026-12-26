from phys import *; import roads
REAL=dict(mass=1010.,track_f=1.355,track_r=1.345,lsd=.72,downforce=0.,front_weight=.53,cg=.5)
def go4(j):
    r,over=j; q=car(r); m=q['model']; old=m['mass']; m.update(track_f=1.46,track_r=1.46,lsd=.72); m.update(dict(over)); q['push']=[x*old/m['mass'] for x in q['push']]
    q.update(way='best',widest=1.3,tries=700,guess=np.load(S+'new_%s.npy'%r)); _,t,bad,o,_=fw.drive((r,q,[])); np.save(S+'four_%s%s.npy'%(r,'' if dict(over)==REAL else '_x%d'%len(over)),o); return (r,'REAL' if dict(over)==REAL else over),bad,o,q
if __name__=='__main__':
    R4=tuple(REAL.items())
    with Pool(4) as p:
        for x in p.imap_unordered(go4,[('clean',()),('clean',R4),('leaves',R4),('gravel',R4)]): tell2(*x)
