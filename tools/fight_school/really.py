# The driver of tools/drive.py down the six hairpins; seconds between metre 458 and 1468, like lap_new.py. really.py NAME memory=new_middle look=.1 knows=1 look_m=110 clear=0 end=1500
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import pickle,numpy as np,drive as dr
FROM,TO=458.,1468.; D=os.path.dirname(os.path.abspath(__file__))+'/data/lap3/'
if __name__=='__main__':
    o=dict(a.split('=') for a in sys.argv[2:]); lap=o.pop('memory',None); wet=o.pop('slippery',None); o={k:float(v) for k,v in o.items()}; o['memory']=lap and pickle.load(open(D+lap+'.pkl','rb')); end=o.pop('end',1500.); m,e=dr.ae86(); r=dr.Road(); t0=time.time(); print(sys.argv[1:],flush=True)
    k,d=dr.drive(r,m,e,end,slippery=[tuple(float(x) for x in w.split(',')) for w in wet.split('/')] if wet else (),tell=lambda x:print(x,'(%.0f s)'%(time.time()-t0),flush=True),**o); np.save(D+'real_%s.npy'%sys.argv[1],k); room=r.get('width',k[:,1])/2-.82-abs(k[:,5])-abs(2.01*np.sin(k[:,6]))
    z=(k[:,1]>=FROM)&(k[:,1]<=TO); print('RESULT',sys.argv[1:],'T %.2f s'%(np.interp(TO,k[:,1],k[:,0])-np.interp(FROM,k[:,1],k[:,0])) if k[-1,1]>=TO else 'stopped at %.0f m'%k[-1,1],'| whole way: least room %.2f m at %.0f, slowest %.0f fastest %.0f km/h, tail most %.0f, thought again %d, saved it %d, no idea %d'%(room.min(),k[room.argmin(),1],k[:,2].min()*3.6,k[:,2].max()*3.6,np.degrees(abs(k[:,3])).max(),d.again,d.saved,d.failed),flush=True)
