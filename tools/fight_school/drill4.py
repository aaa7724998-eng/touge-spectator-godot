from drill1 import *
MOVES={}
for k,(n1,dx) in enumerate([(-42,0),(-42,4),(-28,0),(-28,4)]): MOVES['in%d'%k]=('in',n1,dx,None,None); MOVES['out%d'%k]=('out',n1,dx,None,None)
for k,(at,D) in enumerate([(-5,12),(-5,20),(3,12),(3,20)]): MOVES['cross%d'%k]=('out',-28,0,at,D)
MOVES['none']=(None,0,0,None,None)
def script(d,bend,move,s):
    """The whole way through one hairpin for a move, from where he is (node s): reference line and corrections."""
    i,j,turn=bend; w,n1,dx,at,D=MOVES[move]
    if w is None: return d.F,d.K
    inside=2 if turn>0 else 1; lane=inside if w=='in' else 3-inside; mix=lambda F,K,m,a,D:_mix(d,F,K,m,a,D); F,K=mix(d.F,d.K,lane,max(i+n1,s+1),14)
    if dx:      # the brake later: the speeds come some metres further on, and he has to be back at the right one by the middle of the bend
        n=np.arange(780.); mid=(i+j)/2; back=dx*np.clip((mid-n)/(mid-i+6),0,1)*(n>=s); G=F.copy()
        for c in(0,5,7): G[c]=np.interp(n-back,n,F[c])
        F=G
    if at is not None: F,K=mix(F,K,inside,(i+j)/2+at,D)
    return F,K
def _mix(d,X,KX,m,a,D):
    w=np.clip((np.arange(780)-a)/D,0,1); w=w*w*(3-2*w); Y=d.LN[m]['F']; F=X*(1-w)+Y*w; F[4]+=np.gradient(w)/2*(Y[3]-X[3]); q=(w>0)&(w<1); F[0]=np.where(q,np.minimum(X[0],Y[0]),F[0]); F[5]=np.where(q,np.minimum(X[5],Y[5]),F[5]); return F,KX*(1-w[:,None,None])+d.KK[m]*w[:,None,None]
class Attack(Driver):
    move='none'; bend=None; on=False
    def decide(s,o,t):
        w=MOVES[s.move]
        if w[0] is None: s.why='line'; return
        i,j,turn=s.bend
        if not s.on and s.s>=i+w[1]-3: s.F,s.K=script(s,s.bend,s.move,s.s); s.on=True; s.why='go'; s.tell(t,s.move)
        if not s.on: s.why='line'
        else:
            inside=2 if turn>0 else 1; lane=inside if w[0]=='in' else 3-inside; s.mode=lane if w[3] is None or s.s<(i+j)/2+w[3] else inside; s.side=0
def one4(q):
    ch,le,bi,mv,sd=q; f=Driver(le,200,sd); g=Attack(ch,200,sd+100); b=f.bends[bi]; pe=f.bends[bi-1][1] if bi else 176; a=max(b[0]-52,pe-4); g.move=mv; g.bend=b
    for x,n in((f,a+5),(g,a)): x.c=place(x.LN[0],n); x.z=x.c.z; x.row=x.c.row; x.j=n-1; x.s=float(n); x.lat=float(x.F[3][n])
    # five metres between the bumpers: move the one in front back or forward along his line
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5])); 
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    t=0.; H=[]; C=[]; end=min(b[1]+30,752)
    while max(f.s,g.s)<end and t<14:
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
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat))
        if min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))<1.5: break
    C=np.array(C); adv=2*(C[:,2]-C[:,1]); return q,adv[-1],(abs(adv)<4.1).sum()*.1,H,C,(f.out[:f.no],g.out[:g.no])
if __name__=='__main__':
    ch,le=sys.argv[1:3]; t0=time.time(); d=Driver(ch,200,0); print([(700+2*i,700+2*j,t) for i,j,t in d.bends],flush=True); J=[(ch,le,b,m,0) for b in range(len(d.bends)) for m in MOVES]; T={}
    one4((ch,le,0,'none',0)) ; print('ready %.0f s, %d'%(time.time()-t0,len(J)),flush=True)
    with Pool(4) as p:
        for q,adv,bes,H,C,L in p.imap_unordered(one4,J): T[q[2:4]]=(adv,bes,H,C,L); (len(T)%13==0) and print(len(T),'%.0f s'%(time.time()-t0),flush=True)
    import pickle; pickle.dump(T,open(S+'drill4_%s_%s.pkl'%(ch,le),'wb'))
    for b in range(len(d.bends)):
        print('hairpin m%d: '%(700+2*d.bends[b][0])+' | '.join('%s %+.0f%s%s'%(m,T[b,m][0],' b%.1f'%T[b,m][1] if T[b,m][1] else '',''.join(sorted({' T%.0f'%max(h[2] for h in T[b,m][2] if h[0]=='touch') if h[0]=='touch' else (' Wme' if h[0]=='wall me' else ' Wl') for h in T[b,m][2]}))) for m in MOVES))
    print('ALL')
