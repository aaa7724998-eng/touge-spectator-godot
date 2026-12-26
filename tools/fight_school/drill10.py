from drill7 import *
import drill4
# round the outside: beside him to the way out, where he then has no room to run wide; and this outside is the inside of the next hairpin
for n,(n1,dx) in {'out32':(-34,2),'out34':(-34,4),'out36':(-34,6),'out24':(-26,4),'out26':(-26,6)}.items(): drill4.MOVES[n]=('out',n1,dx,None,None)
ENTRY={'pinch0':'pinch0@.95','pinch10':'pinch10@.95','rush0':'rush4@.95','rush2':'rush4@.95','rush4':'rush4@.95','nose0':'nose0@.9','nose15':'nose15@.9','nose30':'nose30@.9'}      # nose15: the tail 15 degrees out at least on the way in
class Rush(Attack):      # fast in, slow out: the nose is to be in front of him before he turns in; what the way out costs is his trouble too
    done=False
    def decide(s,o,t):
        i,j,turn=s.bend; dx=int(s.move[4:]) if s.move[:4]=='rush' else 0; lane=1 if turn>0 else 2
        if not s.on and s.s>=i-36: s.F,s.K=blend(s.F,s.K,ENTRY[s.move],s.s+1,12); s.F=brakes(s.F,s.s,i,j,dx) if dx else s.F; s.on=True; s.why='go'
        if not s.on: s.why='line'; return
        s.mode=lane; s.side=0
        if not s.done and s.s>j: s.done=True; s.F,s.K=drill4._mix(s,s.F,s.K,lane,s.s+1,10)
WIDE=('rush0','rush2','rush4','out32','out34','out36','out24','out26'); DEF10=('line','early','soon')
def one10(q):
    ch,le,bi,mv,how,lead,sd=q; f=Defend(le,200,sd); g=(Rush if mv in ENTRY else Attack)(ch,200,sd+100); b=f.bends[bi]; nx=f.bends[bi+1]; pe=f.bends[bi-1][1] if bi else 176; a=max(b[0]-52,pe-4); f.bend=g.bend=b; f.how=how; g.move=mv
    for x,n in((f,a+(lead+4.1)/2),(g,a)):      # lead: metres of road between the bumpers
        k=int(n); x.c=place(x.LN[0],k); x.z=x.c.z; x.row=x.c.row; x.j=k-1; h=x.z[2]; x.z[0]+=2*(n-k)*np.cos(h); x.z[1]+=2*(n-k)*np.sin(h); x.s=float(n); x.lat=float(x.F[3][k])
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    t=0.; H=[]; C=[]; end=min(nx[1]+12,752)
    while max(f.s,g.s)<end and t<24:
        for x,y in((f,g),(g,f)): x.sees(y,t)
        for x,y in((f,g),(g,f)): x.decide(y,t)
        for x in(f,g): x.think()
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01)
            for w in(f,g):
                r=wall(w)
                if r>.3: H.append(('wall '+('lead' if w is f else 'me'),round(700+2*w.s),round(r*3.6,1)))
            J=bump(f,g)
            if J>0: H.append(('touch',round(700+2*g.s),round(J*3.6,1)))
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat,np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]),*[np.degrees(np.arctan2(x.z[4],x.z[3])) for x in(f,g)]))
        if min(C[-1][5:7])<1.5: break
    C=np.array(C); adv=2*(C[:,2]-C[:,1]); at=lambda n:adv[min(np.searchsorted(np.maximum(C[:,1],C[:,2]),n),len(C)-1)]
    return q,adv[-1],(abs(adv)<3.3).sum()*.1,H,C,(f.out[:f.no],g.out[:g.no]),(at((b[0]+b[1])/2),at(b[1]),at(nx[0]))
def cell10(r):
    m=lambda n:max([h[2] for h in r[2] if h[0]==n],default=0); a=r[5]; return '%+.0f/%+.0f/%+.0f/%+.0f'%(*a,r[0])+('b%.0f'%r[1] if r[1]>=.5 else '')+''.join('%s%.0f'%(y,m(n)) for y,n in(('T','touch'),('Wa','wall me'),('Wd','wall lead')) if m(n)>=1.5)+('!' if r[3][-1,5:7].min()<4 else '')
if __name__=='__main__':
    ch,le,lead,sd=sys.argv[1],sys.argv[2],float(sys.argv[3]),int(sys.argv[4]); few=len(sys.argv)>5; pick=sys.argv[5].split(',') if few else (); t0=time.time()
    for n in(ch,le):
        for v in(*X[n],CUT[n],*sorted({ENTRY[m] for m in pick if m in ENTRY} or {'rush4@.95'})): gains(v)
    J=[(ch,le,b,m,h,lead,sd) for b in range(5) for m in WIDE for h in DEF10]
    if few: J=[(ch,le,b,m,h,lead,sd+e) for b in(1,2,3,4) for m in pick for e in(0,1) for h in('early','line')]      # a quick look: drill10.py four@.95 grip@.95 3 0 nose0,nose30
    T={}; print('ready %d'%len(J),flush=True); fn=S+'wide_%s_%s_%g_%d.pkl'%(ch,le,lead,sd)
    with Pool(4) as p:
        for r in p.imap_unordered(one10,J):
            T[r[0][2:5]+((r[0][6],) if few else ())]=r[1:]
            if few: print(r[0][2:5],r[0][6],cell10(r[1:]),flush=True)
            elif len(T)%15==0: print(len(T),'%.0f s'%(time.time()-t0),flush=True); pickle.dump(T,open(fn,'wb'))
    if few: pickle.dump(T,open(fn.replace('wide_','look_'),'wb')); sys.exit()
    pickle.dump(T,open(fn,'wb')); B=Driver(ch,200,0).bends
    print('metres I am ahead: middle of the bend / its end / start of the next bend / end of the next bend')
    for b in range(5):
        print('m%d'%(700+2*B[b][0]),'%8s'%'',''.join('%32s'%h for h in DEF10))
        for m in WIDE: print('   %8s'%m,''.join('%32s'%cell10(T[b,m,h]) for h in DEF10))
    print('ALL')
