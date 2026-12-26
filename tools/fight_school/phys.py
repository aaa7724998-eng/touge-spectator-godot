from roads import *; import roads; roads.A,roads.Z=350,1130
fw.learn_corrections=lambda *a:None
def go(j):
    r,settle,kin,full,g=j; q=car(r); q['model'].update(settle=settle); 
    if kin: q['model'].update(kinetic=kin,full=full)
    q.update(way='best',widest=1.3,tries=700,guess=np.load(S+'new_%s.npy'%r)); _,t,bad,o,_=fw.drive((r,q,[])); np.save(S+'ph_%s_%s_%s_%s_%s.npy'%j,o); return j,bad,o,q
def tell2(j,bad,o,q):
    k=np.array(q['curv']); c=(abs(k)>1/20)&(np.arange(780)>=200)&(np.arange(780)<725); s=slice(200,725); sg=np.sign(k); br=o[7][s]>.15; pk=q['model']['peak']; at=700+2*np.arange(780)
    st=np.degrees(o[5]); n=0; way=0; last=st[200]
    for x in st[200:725]:
        if way>=0 and x<last-1.5: way=-1; n+=1; last=x
        elif way<=0 and x>last+1.5: way=1; n+=1; last=x
        elif (x-last)*way>0: last=x
    print(j,'NOT' if bad else 'ok','%.2f s'%(2/o[0][s]*(1-o[3][s]*k[s])).sum(),'| body %.1f most %.0f wheel %+.1f | front slip braking: most %.0f%% | reversals %d | both pedals %.0f%%'%(np.median((-np.degrees(o[1])*sg)[c]),abs(np.degrees(o[1][s])).max(),np.median((st*sg)[c]),100*abs(o[8][s][br]).max()/pk,n,100*((o[6][s]>.05)&(o[7][s]>.05)).mean()))
    i=(1244-700)//2; print('   wheel 1244..1340: '+' '.join('%+.0f'%x for x in st[i:i+48:3])+'   brake '+' '.join('%.0f'%(x*100) for x in o[7][i:i+27:3]),flush=True)
if __name__=='__main__':
    J=[('clean',.02,0,0,0),('clean',.15,0,0,0),('clean',.25,0,0,0),('clean',.15,.78,3,0),('clean',.15,.7,2.5,0),('leaves',.15,0,0,0),('gravel',.15,0,0,0)]
    with Pool(4) as p:
        for x in p.imap_unordered(go,J): tell2(*x)
