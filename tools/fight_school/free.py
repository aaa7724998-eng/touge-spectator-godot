from pick import *
def look(name,w,o,q,bad,base=None):
    z=slice(200,725) if w=='down' else slice(105,600); d=2/o[0][z]; g,b=o[6][z],o[7][z]; st=np.degrees(o[5][z]); sp=q['spins']*q['model']['peak']*100
    rev=lambda x,h:sum(1 for _ in turns(x,h))
    T=(d*(1-o[3][z]*np.array(q['curv'])[z])).sum()
    print('%-14s %s %.2f s | body most %.0f | wheel reversals %d, gas %d, brake %d | both pedals %.1f s | rear wheels %.0f..%+.0f%% front %.0f..%+.0f%% | nose slip most %.0f deg'%(name,'NOT' if bad else 'ok',T,np.degrees(abs(o[1][z])).max(),rev(st,1.5),rev(g,.1),rev(b,.1),d[(g>.05)&(b>.05)].sum(),sp[2:,z].min(),sp[2:,z].max(),sp[:2,z].min(),sp[:2,z].max(),np.degrees(abs(o[8][z])).max()),flush=True)
def turns(x,h):
    way=0; last=x[0]
    for v in x:
        if way>=0 and v<last-h: way=-1; last=v; yield 1
        elif way<=0 and v>last+h: way=1; last=v; yield 1
        elif (v-last)*way>0: last=v
def go(j):
    name,w,src,over=j; q=road(w); n=len(q['curv']); q.update(low=np.zeros(n),clutch=np.ones(n),calm=0.,widest=3.,nose=1e3,tries=700); q.update(over)
    if src.endswith('lap'):
        g=np.load(S+'laps/irohazaka__%s_dh.npy'%src[:-3])[:,350:1130].copy(); g[0]*=.9; g[2]*=.9
    else: g=np.load(S+src)
    q['guess']=g; _,t,bad,o,_=fw.drive((name,q,[])); np.save(S+'fr_%s.npy'%name,o); np.save(S+'fr_%s_w.npy'%name,q['spins']); np.save(S+'fr_%s_b.npy'%name,q.get('body',np.zeros((4,o.shape[1])))); return j,o,q,bad
if __name__=='__main__':
    for w in('down','up'):
        q=road(w); q['spins']=np.load(S+'pk_%s_pick_w.npy'%w); look('before '+w,w,np.load(S+'pk_%s_pick.npy'%w),q,0)
    J=[('down','down','pk_down_pick.npy',{}),('from_grip','down','griplap',{}),('from_rally','down','rallylap',{}),('up','up','pk_up_pick.npy',{})]
    with Pool(4) as p:
        for j,o,q,bad in p.imap_unordered(go,J,chunksize=1): look(j[0],j[1],o,q,bad)
    print("ALL")
