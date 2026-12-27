from sfread import *
import time
def hang(q,deg):
    k=np.array(q['curv']); h=np.zeros(len(k))
    for i,j,R,d in [(i,j,R,d) for i,j,R,d in bends_all(k)]:
        if d>100: n=j-i; a,b=i+int(.2*n),i+int(.8*n); h[a:b]=np.radians(deg)*np.sign(k[(i+j)//2])
    return h
def bends_all(k0):
    k=np.convolve(k0,np.ones(7)/7,'same'); on=abs(k)>1/70; out=[]; i=5
    while i<len(k)-5:
        if on[i]:
            j=i
            while j<len(k)-5 and on[j] and k[j]*k[i]>0: j+=1
            if (j-i)*2>16: out.append((i,j,1/abs(k[i:j]).max(),np.degrees(abs(k[i:j].sum()*2))))
            i=j
        i+=1
    return out
def lanes(q,cover):      # in every hairpin: stay outside till late in the bend, or hold the inside till the middle of it
    k=np.array(q['curv']); lo=np.full(780,-np.inf); hi=np.full(780,np.inf)
    for i,j,R,d in bends_all(k):
        if d<100: continue
        t=np.sign(k[(i+j)//2]); a,b=(i-20,i+int(.45*(j-i))) if cover else (i-8,i+int(.4*(j-i))); m=1.2 if cover else -1.
        for n in range(a,b):
            if (t>0)==cover: lo[n]=abs(m)
            else: hi[n]=-abs(m)
    q['least']=lo; q['most']=hi
def cut(q,wide,apex):      # wide until the one in front leaves the inside, the nose across behind his tail, at the apex and out along the inside
    k=np.array(q['curv']); lo=np.full(780,-np.inf); hi=np.full(780,np.inf)
    for i,j,R,d in bends_all(k):
        if d<100: continue
        t=np.sign(k[(i+j)//2]); L=j-i
        for a,b,m,inn in((i-8,i+int(wide*L),1.,0),(i+int(apex*L),j+8,1.5,1)):
            for n in range(a,b):
                if (t>0)==bool(inn): lo[n]=m
                else: hi[n]=-m
    q['least']=lo; q['most']=hi
def rush(q,w):      # fast in, slow out: round the outside, and only the way in and the first half of the bend count w times
    k=np.array(q['curv']); lo=np.full(780,-np.inf); hi=np.full(780,np.inf); h=np.ones(780)
    for i,j,R,d in bends_all(k):
        if d<100: continue
        t=np.sign(k[(i+j)//2]); h[i-24:(i+j)//2]=w
        for n in range(i-10,j+4):
            if t>0: hi[n]=-1.
            else: lo[n]=1.
    q['least']=lo; q['most']=hi; q['hurry']=h
def nose(q,deg,w=4):      # round the outside with the nose in front by the middle of the bend; from there on wherever it wants. deg: the tail out on the way in, at least
    rush(q,w); k=np.array(q['curv']); h=np.zeros(780)
    for i,j,R,d in bends_all(k):
        if d<100: continue
        m=(i+j)//2; q['least'][m:j+4]=-np.inf; q['most'][m:j+4]=np.inf; h[i+2:m+2]=np.radians(deg)*np.sign(k[m])
    if deg: q['hang']=h
def pinch(q,tight,w=4):      # fast in round the outside, and once the nose is in front close up to him: the short way round, and he is locked in on the inside
    k=np.array(q['curv']); lo=np.full(780,-np.inf); hi=np.full(780,np.inf); h=np.ones(780)
    for i,j,R,d in bends_all(k):
        if d<100: continue
        t=np.sign(k[(i+j)//2]); L=j-i; h[i-24:j]=w
        for n in range(i-10,j+2):      # metres outside of the middle of the road: least, most
            a,b=(.8,9.) if n<i+.25*L else (-1.2,9.) if n<i+.5*L else (-1.2,tight)
            if t>0: hi[n]=-a; lo[n]=-b
            else: lo[n]=a; hi[n]=b
    q['least']=lo; q['most']=hi; q['hurry']=h
def one(jj):
    j,_,keep=jj.partition('@')
    q=road('down'); keep=float(keep or 1)
    q['model']=dict(q['model'],mu=q['model']['mu']*keep); n=780; q.update(low=np.zeros(n),clutch=np.ones(n),calm=.03,widest=3.,nose=1e3,tries=900); src='sf_dry_a.npy' if j=='four' or j in('left','right','gleft','gright') else 'sf_dry_%s.npy'%j
    if j=='grip' or j[0]=='g': q.update(rear_most=1.0)
    if j in('left','right','gleft','gright'): q.update(side=1 if j[-5:]=='right' else -1,side_m=1.0); src='sf_dry_grip@.95.npy'
    if j.lstrip('g') in('cuta','cutb'): cut(q,*{'a':(.5,.75),'b':(.6,.85)}[j[-1]]); src='sf_dry_glate@.95.npy' if j[0]=='g' else 'sf_dry_late@.95.npy'
    if j in('late','glate','cover','gcover'): lanes(q,j[-5:]=='cover'); src='sf_dry_grip@.95.npy' if j[0]=='g' else 'sf_dry_four@.95.npy'
    if j.startswith('rush'): rush(q,float(j[4:])); src='sf_dry_late@.95.npy'
    if j.startswith('nose'): nose(q,float(j[4:])); src='sf_dry_rush4@.95.npy'
    if j.startswith('pinch'): pinch(q,float(j[5:])/10); src='sf_dry_four@.95.npy'
    if j.startswith('drift'): q.update(hang=hang(q,float(j[5:])))
    if not os.path.exists(S+src): src=src.replace('.npy','@.95.npy')
    g=np.load(S+src).copy(); g[3]=np.clip(g[3],1.05,9) if j[-5:]=='right' else (np.clip(g[3],-9,-1.05) if j[-4:]=='left' else g[3]); g[3]=np.clip(g[3],q.get('least',np.full(780,-9.)),q.get('most',np.full(780,9.))); g[3]=np.where(np.isnan(g[3]),0,g[3]); q['guess']=g; t0=time.time(); _,t,bad,o,_=fw.drive((j,q,[])); np.save(S+'sf_dry_%s.npy'%jj,o); np.save(S+'sf_dry_%s_w.npy'%jj,q['spins']); np.save(S+'sf_dry_%s_b.npy'%jj,q['body']); return jj,o,q,bad,time.time()-t0
if __name__=='__main__':
    with Pool(4) as p:
        for j,o,q,bad,s in p.imap_unordered(one,sys.argv[1:],chunksize=1): look('%s (%.0f s)'%(j,s),'down',o,q,bad)
    print('ALL')
