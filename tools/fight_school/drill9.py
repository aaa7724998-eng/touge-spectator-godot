from drill7 import *
import drill7
from drill8 import Wary
class Careful(Wary,Charge):      # the dive as before, and an answer when the door is shut on them
    def decide(s,o,t):
        if s.pick!='after': Wary.look(s,o,t)
        if s.pick=='go': s.why='go'; return
        Charge.decide(s,o,t)
def one9(q):
    ch,le,b,m,how,lead,sd=q; mv,say=m.split('/')
    class C(Careful): pass
    C.how=say; drill7.Charge=C
    r=one7((ch,le,b,mv,how,lead,sd)); return (q,*r[1:])
ATT9=('in2/resist','in2/duck','in3/resist','in3/duck')
if __name__=='__main__':
    ch,le,lead,sd=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]); few=len(sys.argv)>5; t0=time.time()
    for n in(ch,le):
        for v in(*X[n],CUT[n]): gains(v)
    J=[(ch,le,b,m,h,lead,sd) for b in range(6) for m in ATT9 for h in DEF]
    if few: J=[j for j in J if j[2]==3 and j[3] in('in2/resist','in2/duck') and j[4] in('early','late')]
    T={}; print('ready %d'%len(J),flush=True); fn=S+'answer_%s_%s_%d_%d.pkl'%(ch,le,lead,sd)
    if few:
        for j in J: r=one9(j); print(j[3:5],cell(r[1:]),flush=True)
        sys.exit()
    with Pool(4) as p:
        for r in p.imap_unordered(one9,J):
            T[r[0][2:5]]=r[1:]
            if len(T)%20==0: print(len(T),'%.0f s'%(time.time()-t0),flush=True); pickle.dump(T,open(fn,'wb'))
    pickle.dump(T,open(fn,'wb')); B=Driver(ch,200,0).bends
    for b in range(6):
        print('m%d'%(700+2*B[b][0]),'%8s'%'',''.join('%18s'%h for h in DEF))
        for m in ATT9: print('%11s'%m,''.join('%18s'%cell(T[b,m,h]) for h in DEF))
    print('ALL')
