import json,sys
from newbase import *
K1=60/(2*np.pi*.31)*3.58*4.55; MU=1.0
ROADS=dict(down=('irohazaka','clean',350,1130),up=('akagi','fujiwara_uh',20,650))
def road(w):
    t,key,a,b=ROADS[w]; q=setup('clean'); q['model']['mu']=MU; q['model']['springs']={}; q['model']['brake']=9000.; q['model']['inertia']=1.46
    if w=='up':
        c=json.load(open(HERE+'/../../build/practice_akagi.json'))['cars'][key]
        for x in('curv','slope','width'): q[x]=np.array(c[x][a:b])
    q.update(way='best',widest=1.3,tries=600); return q
def solve(w,low,cl,g):
    q=road(w); q.update(low=low,clutch=cl)
    if g is not None: q['guess']=g
    _,t,bad,o,_=fw.drive((w,q,[])); return o,q,bad
def clock(o,q): return np.cumsum(2/o[0]*(1-o[3]*np.array(q['curv'])))
def gears(v,sel):   # sel: (a,b,V)
    n=len(v); low=np.zeros(n); cl=np.ones(n)
    for a,b,V in sel:
        i=a+int(np.argmin(v[a:b]))
        if v[i]>V*.97: continue
        s=e=i
        while s>a and v[s-1]<V: s-=1
        while e<b-1 and v[e+1]<V: e+=1
        low[s:e+1]=1; cl[e+1:e+1+max(1,int(round(.2*v[e]/2)))]=0
    return low,cl
def first(j):
    w,rpm,C,base=j; o=base
    for _ in range(3): low,cl=gears(o[0],[(a,b,rpm/K1) for a,b in C]); o,q,bad=solve(w,low,cl,o)
    return w,rpm,o,bad
def save(name,w,o,q):
    np.save(S+'pk_%s.npy'%name,o); np.save(S+'pk_%s_w.npy'%name,q['spins']); np.save(S+'pk_%s_g.npy'%name,np.array([q['low'],q['clutch']]))
def start(w):
    n=len(road(w)['curv']); g=np.load(S+'m10_2nd.npy') if w=='down' else None; return (w,)+solve(w,np.zeros(n),np.ones(n),g)
def last(j):
    w,sel,base=j; o=base
    for _ in range(3): low,cl=gears(o[0],sel); o,q,bad=solve(w,low,cl,o)
    return w,sel,o,q,bad
if __name__=='__main__':
    with Pool(4) as p:
        B={}; CC={}
        for w,o,q,bad in p.imap_unordered(start,['down','up']):
            v=o[0]; n=len(v); keep=[]
            for i in range(12,n-12):
                if v[i]==v[i-12:i+13].min() and v[i]<12.5 and (not keep or i-keep[-1]>15): keep.append(i)
            cuts=[0]+[keep[j]+int(np.argmax(v[keep[j]:keep[j+1]])) for j in range(len(keep)-1)]+[n-1]; CC[w]=list(zip(cuts[:-1],cuts[1:])); B[w]=(o,q,bad,keep); save(w+'_2nd',w,o,q); print(w,'second only','NOT' if bad else 'ok','%.2f'%clock(o,q)[-1],flush=True)
        F={}
        for w,rpm,o,bad in p.imap_unordered(first,[(w,r,CC[w],B[w][0]) for w in B for r in(6600,7400)],chunksize=1):
            if not bad: F[w,rpm]=clock(o,B[w][1]),o
        jobs=[]
        for w in B:
            sel=[]; t2=clock(B[w][0],B[w][1])
            for (a,b),i in zip(CC[w],B[w][3]):
                c=[(F[w,r][0][b]-F[w,r][0][a]-t2[b]+t2[a],r) for r in(6600,7400) if (w,r) in F]
                print('  %s %d m: 2nd slowest %.0f km/h, first %s'%(w,2*(ROADS[w][2]+i),B[w][0][0][i]*3.6,' '.join('%+.2f s'%x[0] for x in c)))
                if c and min(c)[0]<-.02: sel.append((a,b,min(c)[1]/K1))
            jobs.append((w,sel,B[w][0]))
        for w,sel,o,q,bad in p.imap_unordered(last,jobs):
            save(w+'_pick',w,o,q); a=50 if w=='down' else 100; z=slice(200,725) if w=='down' else slice(105,600); d=[clock(x,q)[z.stop-1]-clock(x,q)[z.start] for x in(B[w][0],o)]
            sp=q['spins'][2:]*q['model']['peak']*100; print(w,'first in',len(sel),'of',len(CC[w]),'NOT' if bad else 'ok','2nd only %.2f chosen %.2f'%tuple(d),'spin most %.0f body most %.0f'%(sp[:,z].max(),np.degrees(abs(o[1][z])).max()),flush=True)
    print('ALL')
