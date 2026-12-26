# The chaser and the leader learn from their fights, in turns. See README. league.py train 3 | exam | time
from habits import *
D=S+'league/'; os.makedirs(D,exist_ok=True); TRAIN=(0,1,2); NEW=4      # hairpins 1-4 are for training; 5 and 6 are only seen in the exam
ALONE={}
def judge(r,al):
    """The marks. The same for every generation; changed only when the owner says so."""
    q,C,H,*_=r; adv=2*(C[:,2]-C[:,1]); end=adv[-1]; near=adv>-8; hard=lambda n,v:max([h[2] for h in H if h[0]==n],default=0.)>=v
    loss=C[-1,0]-np.interp(C[-1,1],al[:,1],al[:,0]); f=lambda n:min(int(np.searchsorted(C[:,1],n)),len(C)-1); ex=[]
    for i,j,t in Driver_bends[q[2]:q[2]+2]:
        if C[-1,1]>j+5: ex.append(max(3.6*(np.interp(j+5,al[:,1],al[:,2])-C[f(j+5),5]),0) if near[f(j+5)] else 0.)
    lock=C[near,7].sum(); off=.1*(abs(C[near,9])>.8).sum(); press=min(4.,2*max(loss,0)*near.mean()+1.5*lock+off+.1*sum(ex)); crash=hard('touch',4.)
    bad=[0.,0.]; stop=[C[:,5].min()*3.6<15,C[:,6].min()*3.6<15]
    for w,n in enumerate(('wall lead','wall me')): bad[w]=6*hard(n,4.)+6*bool(stop[w])+(6 if crash else 1 if hard('touch',1.5) else 0)
    past=end>4.1 and not crash; held=end<0 and not crash
    return dict(chase=(10. if past else press)-min(bad[1],12),flee=(10. if held else 0.)-3*max(loss-.3,0)-min(bad[0],12),past=past,held=held,crash=crash,wreck=bool(crash or max(bad)>=6),lock=lock,loss=loss,press=press,beside=.1*(abs(adv)<3.3).sum(),end=end,touch=hard('touch',1.5))
def init(al,bn):
    global ALONE,Driver_bends
    ALONE=al; Driver_bends=bn
def play(q): r=fight(q); return judge(r,ALONE[q[2]]),r
def light(q): j,r=play(q); return j
def key(h): return tuple(round(v,3) for v in h.values())
class Room:
    def __enter__(s):
        for n in(*NAMES,X[NAMES[1]][1],ENTRY['pinch10'],*LANES[NAMES[0]],*LANES[NAMES[1]]): gains(n)
        with Pool(4) as p: al=dict(zip(range(5),p.map(alone,range(5))))
        bn=Driver(NAMES[0],200,0).bends; init(al,bn); s.p=Pool(4,init,(al,bn)); s.n=0; return s
    def __exit__(s,*a): s.p.terminate()
    def run(s,J,full=False): s.n+=len(J); return s.p.map(play if full else light,J,chunksize=1)
def wish(h,side,rng,wide):
    return {k:float(np.clip(h[k]+rng.normal()*wide*(b-a),a,b)) for k,(a,b,_) in side.items()}
def turn(room,who,G,g,rng,log):
    """One side learns against the newest of the other side (half of the fights) and all its former selves (the other half)."""
    side=CHASE if who=='chase' else FLEE; other='flee' if who=='chase' else 'chase'; me=G[who][-1]; opp=G[other]; wide=.25*.85**(g-1)
    def fights(n): return [(opp[-1] if k%2==0 or len(opp)==1 else opp[int(rng.integers(len(opp)-1))],TRAIN[k%3],int(rng.integers(1000,9000))) for k in range(n)]
    def marks(cs,sc):
        J=[((c,o,b,sd) if who=='chase' else (o,c,b,sd)) for c in cs for o,b,sd in sc]; r=room.run(J); return [[x[who] for x in r[k*len(sc):(k+1)*len(sc)]] for k in range(len(cs))]
    c=[me]+[wish(me,side,rng,wide) for _ in range(5)]; a=marks(c,fights(6)); order=sorted(range(1,6),key=lambda k:-np.mean(a[k]))[:2]; fin=[me]+[c[k] for k in order]; b=marks(fin,fights(8)); m=[np.mean(x) for x in b]; best=int(np.argmax(m)); d=np.array(b[best])-np.array(b[0])
    print('  %s learns: trial marks %s | the best two again on new fights %s, the old self %.1f -> %s'%(who,' '.join('%.1f'%np.mean(x) for x in a),' '.join('%.1f'%x for x in m[1:]),m[0],'keeps the old habits' if best==0 else 'new habits, +%.1f a fight (give or take %.1f)'%(d.mean(),1.96*d.std(ddof=1)/len(d)**.5)),flush=True)
    log.append(dict(who=who,gen=g,tried=c,trial=a,again=b,order=order,best=best)); G[who].append(dict(fin[best]))
def say(h): return ' '.join('%s %.1f'%x for x in h.items())
def exam_list(): r=np.random.default_rng(99); return [(NEW if k%2 else TRAIN[(k//2)%3],int(r.integers(90000,99000))) for k in range(32)]
def exam(room,pairs,G):
    E=exam_list(); out={}; J=[]; seen={}
    for a,b in pairs:
        for bi,sd in E:
            k=(key(G['chase'][a]),key(G['flee'][b]),bi,sd)
            if k not in seen: seen[k]=len(J); J.append((G['chase'][a],G['flee'][b],bi,sd))
    R=room.run(J,True)
    for a,b in pairs: out[a,b]=[R[seen[key(G['chase'][a]),key(G['flee'][b]),bi,sd]] for bi,sd in E]
    return out
def tell(o):
    for (a,b),rs in o.items():
        for nm,z in(('all',rs),('new bends',rs[1::2]),('known bends',rs[0::2])):
            q=[r[0] for r in z]; n=len(q); p=np.mean([x['past'] for x in q]); print('chaser %d - leader %d %-11s %2d fights | past %2d (%.0f%%, give or take %.0f) held %2d wrecks %2d | marks chaser %.1f leader %.1f | leader loses %.2f s, front locked %.1f s | beside %.1f s | touched %d'%(a,b,nm,n,sum(x['past'] for x in q),100*p,196*(max(p*(1-p),.04)/n)**.5,sum(x['held'] for x in q),sum(x['wreck'] for x in q),np.mean([x['chase'] for x in q]),np.mean([x['flee'] for x in q]),np.mean([x['loss'] for x in q]),np.mean([x['lock'] for x in q]),np.mean([x['beside'] for x in q]),sum(x['touch'] for x in q)))
if __name__=='__main__':
    what=sys.argv[1]; t0=time.time(); G={'chase':[first(CHASE)],'flee':[first(FLEE)]}
    with Room() as room:
        if what=='time':
            t0=time.time(); r=room.run([(G['chase'][0],G['flee'][0],b,1000+b+10*k) for k in range(2) for b in(0,1,2,4)],True)
            for x,z in r: print({k:(round(float(v),2)) for k,v in x.items()},'| %.0f s of one core, %.1f s of race |'%(z[5],z[1][-1,0]),z[4])
            print('8 fights in %.0f s on 4 cores'%(time.time()-t0))
        if what=='train':
            rng=np.random.default_rng(5); log=[]
            for g in range(1,int(sys.argv[2])+1):
                print('generation %d, %.0f min'%(g,(time.time()-t0)/60),flush=True)
                for who in('chase','flee'): turn(room,who,G,g,rng,log)
                print('  chaser:',say(G['chase'][-1]),'\n  leader:',say(G['flee'][-1]),'| %d fights so far'%room.n,flush=True); json.dump(dict(habits=G,log=log),open(D+'habits.json','w'),indent=1)
            what='exam'
        if what=='exam':
            G=json.load(open(D+'habits.json'))['habits']; n=len(G['chase'])-1; pairs=[(k,k) for k in range(n+1)]+[(n,0),(0,n)]; o=exam(room,pairs,G); pickle.dump(o,open(D+'exam.pkl','wb')); tell(o); json.dump({'%d-%d'%k:[{a:(b if isinstance(b,(bool,np.bool_)) else float(b)) for a,b in r[0].items()} for r in v] for k,v in o.items()},open(D+'exam.json','w'),default=bool)
        print('%d fights, %.0f min. DONE'%(room.n,(time.time()-t0)/60))
