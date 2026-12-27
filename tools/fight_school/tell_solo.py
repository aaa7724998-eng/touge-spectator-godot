# What came out of solo.py exam and more: tables and the pictures. tell_solo.py OUTDIR
import sys,pickle,json,numpy as np
import os; HERE=os.path.dirname(os.path.abspath(__file__)); W=HERE+'/data/wear/'
XS=(0.,.5,1.,1.5,2.,3.,4.); D=pickle.load(open(W+'exam.pkl','rb')); P=json.load(open(W+'practised.json')); V=json.load(open(W+'worth.json')); NAME=dict(four='最快跑法',grip='抓地跑法'); HOW=dict(wear='省胎',even='平均放慢')
bad=lambda p:p is None or p['lock']>=.3 or p['off']>=1. or p['wall']>=4
def cell(who,how,x,e):
    if x==0: how='wear'
    return [D[k][0] for k in sorted(D) if k[:4]==(who,how,x,e)]
def sums(who,how,x,e):
    r=cell(who,how,x,e); t=np.array([q['T'] for q in r])-P[who]['fastest']; ok=np.isfinite(t); pp=[p for q in r for p in q['per']]; v=V[who+' down']; L=np.array([q['loss'] for q in r])[ok]; per=np.array([[p['t'] for p in q['per']] for q in r if all(q['per'])]); seen=[q['per'][:next((k for k,p in enumerate(q['per']) if p is None),5)+1] for q in r]; b=[np.array([bad(p) for p in z]) for z in seen]
    f=lambda n,lim:sum(1 for p in pp if p and p[n]>=lim)
    return dict(n=len(r),done=int(ok.sum()),t=t[ok].mean(),med=np.median(t[ok]),sd=t[ok].std(ddof=1) if ok.sum()>1 else 0.,L=L.mean(0),worth=(v['front']*L[:,:2].sum(1)+v['rear']*L[:,2:].sum(1)).mean(),lock=f('lock',.3),wide=f('off',1.),wall=f('wall',4.),none=sum(z[-1] is None for z in seen),bad=sum(int(z.sum()) for z in b),bends=sum(map(len,b)),byrun=np.array([z.mean() for z in b]),load=np.mean([q['load'] for q in r],0),per=per.mean(0),slide=np.mean([sum(p['slide'] for p in q['per'] if p) for q in r]),four=np.mean([sum(p['four'] for p in q['per'] if p) for q in r]),tail=np.median([q['spin'] for q in r]))
if __name__=='__main__':
    np.set_printoptions(precision=2,suppress=True,linewidth=200); R={(w,h,x,e):sums(w,h,x,e) for w in NAME for h in HOW for x in XS for e in(0,1)}
    for e in(0,1):
        print('\n=== with the same human errors in every bend' if e else '\n=== without errors')
        for w in NAME:
            z=R[w,'wear',0.,e]
            for x in XS:
                for h in HOW:
                    if x==0 and h=='even': continue
                    r=R[w,h,x,e]; o=R[w,'even',x,e]['worth']; print('%s %s asked %.1f | %d laps, round %d, slower %+.2f (median %+.2f, +-%.2f) | wear FL FR RL RR'%(w,h,x,r['n'],r['done'],r['t'],r['med'],r['sd']),r['L'].round(0),'worth %.0f%%'%(100*r['worth']/z['worth']),'| stood %d wide %d wall %d not through %d = bad bends %d of %d'%(r['lock'],r['wide'],r['wall'],r['none'],r['bad'],r['bends']),'| rears sliding %.1f s, all four at the limit %.1f s'%(r['slide'],r['four']),'| extra per bend',(r['per']-z['per']).round(2))
    print('\nbad bends with errors, all paces from 0.5 to 4 together; and what went wrong with it: braking too late, or the foot too hard')
    for w in NAME:
        for h in HOW:
            pp=[p for x in XS[1:] for q in cell(w,h,x,1) for p in q['per'] if p]; g=lambda c:'%.0f%% of %d'%(100*np.mean([bad(p) for p in pp if c(p)]),sum(map(bool,map(c,pp)))); print(w,h,'brakes >4 m late',g(lambda p:p['late']>4),'| 0-4 m late',g(lambda p:0<p['late']<=4),'| early',g(lambda p:p['late']<=0),'|| foot >8% weak',g(lambda p:p['foot']<-.08),'| foot >8% hard',g(lambda p:p['foot']>.08))
    print('\nloads N',{w:R[w,'wear',0.,0]['load'].round(0) for w in NAME})
    for w in NAME:      # same seeds against each other
        d=np.concatenate([R[w,'even',x,1]['byrun']-R[w,'wear',x,1]['byrun'] for x in XS[1:]]); print(w,'bad bends: even %.1f%%, saving %.1f%%, difference %.1f +- %.1f'%(100*np.mean([R[w,'even',x,1]['byrun'].mean() for x in XS[1:]]),100*np.mean([R[w,'wear',x,1]['byrun'].mean() for x in XS[1:]]),100*d.mean(),196*d.std(ddof=1)/len(d)**.5))
    if len(sys.argv)>1:
        import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt; from matplotlib import font_manager as fm
        fn=HERE+'/../../assets/fonts/NotoSansTC-Regular.otf'; fm.fontManager.addfont(fn); plt.rcParams.update({'font.family':fm.FontProperties(fname=fn).get_name(),'font.size':12,'axes.spines.top':False,'axes.spines.right':False,'axes.edgecolor':'#999','axes.grid':True,'grid.color':'#e8e8e8','axes.axisbelow':True,'text.color':'#191919','axes.labelcolor':'#666','xtick.color':'#666','ytick.color':'#666','figure.dpi':150,'axes.unicode_minus':False})
        C=('#257de0','#f47230','#00b894'); X=np.array(XS)
        f,a=plt.subplots(2,2,figsize=(12,9),sharex=True)      # asked and driven; mistakes
        for c,w in enumerate(NAME):
            p=a[0,c]; p.plot([0,4.6],[0,4.6],color='#bbb',lw=1,ls='--'); p.text(4.05,3.75,'完全準',color='#888',fontsize=10)
            for e,col,n in((0,C[0],'沒加誤差'),(1,C[1],'加固定誤差')): y=[R[w,'wear',x,e]['t'] for x in XS]; s=[R[w,'wear',x,e]['sd'] for x in XS]; p.errorbar(X,y,s if e else None,color=col,lw=2,marker='o',ms=7,capsize=3,label=n)
            p.set_title(NAME[w]+'：實際慢幾秒',loc='left'); p.legend(frameon=False); p.set_ylabel('秒')
            p=a[1,c]
            for h,col in(('wear',C[0]),('even',C[1])): y=[100*R[w,h,x,1]['byrun'].mean() for x in XS]; s=[196*R[w,h,x,1]['byrun'].std(ddof=1)/R[w,h,x,1]['n']**.5 for x in XS]; p.errorbar(X+(.04 if h=='even' else -.04),y,s,color=col,lw=2,marker='o',ms=7,capsize=3,label=HOW[h])
            p.set_title(NAME[w]+'：失誤的彎（加固定誤差）',loc='left'); p.set_ylabel('% 的彎'); p.set_ylim(0); p.set_xlabel('指定慢幾秒（0.5、1.5、3 沒練過）'); p.legend(frameon=False)
        f.tight_layout(); f.savefig(sys.argv[1]+'/time_and_mistakes.png',facecolor='white')
        f,a=plt.subplots(2,4,figsize=(15,8),sharex=True,sharey=True)      # each wheel
        for c,w in enumerate(NAME):
            for i,n in enumerate(('左前','右前','左後','右後')):
                p=a[c,i]
                for h,col in(('wear',C[0]),('even',C[1])): y=[R[w,h,x,1]['L'][i] for x in XS]; p.plot(X,y,color=col,lw=2,marker='o',ms=6,label=HOW[h]); p.annotate('%.0f'%y[-1],(4,y[-1]),xytext=(6,-9 if h=='wear' else 4),textcoords='offset points',color='#191919',fontsize=10)
                p.set_title('%s　%s'%(NAME[w],n),loc='left'); p.set_ylim(0); p.set_xlim(-.2,4.6)
                if i==0: p.set_ylabel('磨耗（千焦）')
                if c: p.set_xlabel('指定慢幾秒')
        a[0,0].legend(frameon=False,loc='lower left'); f.tight_layout(); f.savefig(sys.argv[1]+'/wear_by_wheel.png',facecolor='white')
    M=pickle.load(open(W+'more.pkl','rb')); print('\nanother pace in every bend; and less grip in front or behind (hands from fresh tires), with errors')
    for w in NAME:
        r=[(k,M[k][0]) for k in sorted(M,key=str) if k[0]==w and k[2]=='mix']; pp=[(p,x) for k,q in r for p,x in zip(q['per'],np.random.default_rng(k[4]).random(6)*4)]; ask=[(np.random.default_rng(k[4]).random(6)*4).mean() for k,q in r]; got=[q['T']-P[w]['fastest'] for k,q in r]
        print(w,'mixed paces, mean asked',np.round(ask,1),'drove',np.round(got,1),'bad bends %d of %d'%(sum(bad(p) for p,_ in pp),len(pp)),'| by pace asked for that bend: under 1.5: %d of %d, over: %d of %d'%(sum(bad(p) for p,x in pp if x<1.5),sum(x<1.5 for p,x in pp),sum(bad(p) for p,x in pp if x>=1.5),sum(x>=1.5 for p,x in pp)))
        for x in(0.,2.):
            base=[D[w,'wear',x,1,s][0] for s in range(101,109)]
            for g,q in [('fresh',base)]+[(g,[M[w,'wear',x,1,s,g][0] for s in range(101,109)]) for g in((1,1,.97,.97),(1,1,.94,.94),(1,1,.9,.9),(.94,.94,1,1))]:
                seen=[p for z in q for p in z['per'][:next((k for k,p in enumerate(z['per']) if p is None),5)+1]]; print('  %s asked %.0f grip %s: bad bends %d of %d, laps not finished %d of 8, spun (tail over 45 deg) %d, tail most (median) %.0f deg, slower %.2f'%(w,x,g if g=='fresh' else 'front %d%% rear %d%%'%(100*g[0],100*g[2]),sum(map(bad,seen)),len(seen),sum(not np.isfinite(z['T']) for z in q),sum(z['spin']>45 for z in q),np.median([z['spin'] for z in q]),np.nanmean([z['T'] for z in q])-P[w]['fastest']))
