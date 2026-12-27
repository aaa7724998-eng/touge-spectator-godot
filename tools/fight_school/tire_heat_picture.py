# How fast the tire warms and cools next to what was measured. tire_heat_picture.py FONT OUT.png
import sys; import numpy as np; from tire_check import *; import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt; from matplotlib import font_manager as fm
f=lambda s:fm.FontProperties(fname=sys.argv[1],size=s)
D=np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)),'tire_heat.npz')); d=tire.size('275/35R18',95)['tread']; t=tire.size('205/60R16',96)['tread']
P=(('實車甩尾：後輪',.1,heats(D['QR']*500,.1,37,25,d),D['TR']),('同一台車：前輪',.1,heats(D['QF']*500,.1,43,25,d),D['TF']),('試驗機：側滑 8 度，5 秒',.05,heats(D['cq']*1000,.05,33.5,33.5,t,1.),D['cy']))
fig,ax=plt.subplots(1,3,figsize=(12,4.4),sharey=True,facecolor='#fcfcfb')
for a,(n,dt,o,y) in zip(ax,P):
    x=np.arange(len(y))*dt; a.set_facecolor('#fcfcfb'); a.plot(x,y,color='#8a8984',lw=5,alpha=.55,solid_capstyle='round',label='實測'); a.plot(x,o,color='#2a78d6',lw=2,label='我們的輪胎'); a.set_title(n,fontproperties=f(14),loc='left',pad=10); a.set_ylim(20,95); a.grid(axis='y',color='#e6e5e0',lw=.8); a.set_axisbelow(True); a.tick_params(length=0,colors='#52514e'); a.set_xlabel('秒',fontproperties=f(11),color='#52514e')
    for s in a.spines.values(): s.set_visible(False)
ax[0].set_ylabel('輪胎表面溫度（°C）',fontproperties=f(11),color='#52514e'); ax[0].legend(prop=f(12),frameon=False,loc='lower right')
fig.tight_layout(); fig.savefig(sys.argv[2],dpi=170)
