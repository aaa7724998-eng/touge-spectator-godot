# How long do front wheels stand in a chase, and how well does he brake: with the foot that stays on and with the foot that lifts
import duel; from drill10 import *
WT0=Driver.WT.copy()
def one(q):
    lift,b,mv,how,sd=q; Driver.LIFT=lift>0; Driver.WT=np.array([*WT0[:7],float(lift)]); r=one10(('four@.95','grip@.95',b,mv,how,.8,sd)); w=[]
    for o in r[5]: w.append((o[:,16:18].max(1)>2.).sum()*(o[1,0]-o[0,0]))
    return q,w,r[1:]
if __name__=='__main__':
    HOW=[float(x) for x in sys.argv[1].split(',')]      # 0: as before; else how much he hates a standing front wheel
    J=[(l,b,'pinch10',h,sd) for l in HOW for b in(1,2,3,4) for h in('early','line') for sd in(0,1)]; D={}
    with Pool(4) as p:
        for q,w,r in p.imap(one,J): D[q]=(w,r)
    for l in HOW:
        k=[q for q in D if q[0]==l]; print('hates it %g'%l,'| front wheel locked, seconds a match: leader %.1f, chaser %.1f | passes %d of %d'%(np.mean([D[q][0][0] for q in k]),np.mean([D[q][0][1] for q in k]),sum(D[q][1][0]>4.1 for q in k),len(k)))
        for q in k: print('  ',q[1:],'locked %.1f / %.1f s'%tuple(D[q][0]),cell10(D[q][1]))
    pickle.dump(D,open(S+'lock_duel.pkl','wb'))
