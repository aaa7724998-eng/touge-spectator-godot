import sys,json,copy,time,numpy as np
from multiprocessing import Pool
import os
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,os.path.dirname(HERE)); import four_wheel as fw
S=HERE+'/data/'
# What is compiled and what the hands have learned belongs to one physics: change the car and both are made again.
# (Numba keeps old code when only an imported file changes. Hands once learned on yesterday's steering wheel that way.)
import hashlib,tempfile
_of=lambda *names:hashlib.md5(b''.join(open(f,'rb').read() for f in [os.path.dirname(HERE)+'/test_car.py',os.path.dirname(HERE)+'/tire.py']+[HERE+'/%s.py'%n for n in names])).hexdigest()[:10]
KS=tempfile.gettempdir()+'/fight_school_hands_'+_of('surf','drivelap')+'/'; os.environ['NUMBA_CACHE_DIR']=tempfile.gettempdir()+'/fight_school_code_'+_of('surf','drivelap','think','chase','duel')
os.makedirs(KS,exist_ok=True)
A,Z=530,1080; C=json.load(open(S+'practice_irohazaka.json'))['cars']['grip_dh']
# grip compared with clean, kinetic/static, degrees at 100 %
R={'clean':(1,.78,8),'wet':(.75,.82,7),'dusty':(.8,.93,11),'leaves':(.65,.96,14),'gravel':(.55,1.0,20)}
def car(road):
    q=copy.deepcopy(C); m=q['model']; m.pop('creep',None); g,kin,pk=R[road]
    m.update(mu=1.22*g,kinetic=kin,peak=np.radians(pk),edge_from=1.0,edge_to=1.0,full=3 if road=='clean' else max(32/pk,1.7)); q.update(chunk=9999,tries=600,slides=True)
    for k in('curv','slope','width'): q[k]=q[k][A:Z]
    return q
def one(j):
    road,way,src=j; q=car(road); q['way']=way; t0=time.time(); z=np.load(S+'laps/irohazaka__%s_dh.npy'%src)[:,A:Z].copy(); s=R[road][0]**.5; z[0]*=s; z[2]*=s; q['guess']=z
    fw.learn_corrections=lambda *a:None
    _,t,bad,o,_=fw.drive((road+way,q,[])); np.save(S+'road_%s_%s_%s.npy'%j,o); return j,bad,t,time.time()-t0,o
def tell(j,bad,t,sec,o):
    q=car(j[0]); k=np.array(q['curv']); M=q['model']; b=M['wheelbase']*M['front_weight']; sg=np.sign(k); R_=np.degrees(abs(np.arctan2(o[0]*np.sin(o[1])-b*o[2],o[0]*np.cos(o[1])))); s=np.arange(len(k))
    r='%-7s %-5s from %-5s %s %.2f s'%(*j,'NOT' if bad else 'ok ',t)
    for nm,c in(('hairpin',abs(k)>1/20),('sweeper',(abs(k)<1/28)&(abs(k)>1/70))):
        c=c&(s>15); r+=' | %s body %.1f max %.0f steer %+.1f slip f %.0f r %.0f'%(nm,np.median(-np.degrees(o[1]*sg)[c]),abs(np.degrees(o[1][c])).max(),np.median((np.degrees(o[5])*sg)[c]),np.degrees(np.median(abs(o[8][c]))),np.median(R_[c]))
    print(r,'(%.0f s)'%sec,flush=True)
if __name__=='__main__':
    J=[(r,w,g) for w,g in(('best','grip'),('best','rally')) for r in R]
    with Pool(4) as p:
        for x in p.imap_unordered(one,J): tell(*x)
    print('ALL')
