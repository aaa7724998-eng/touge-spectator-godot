# Two drivers made of habits (numbers), not of moves: what a fight teaches changes the numbers. Car, tires and road are the same for everybody.
# The lines they can choose from were there before: the inside lane, the outside line that closes up (pinch10), the line that covers the inside.
from drill10 import *
#           name: (least, most, generation 0 = as it was written by hand)
CHASE={'start_m':(40.,110.,68.),     # goes for it so many metres before the bend
       'late_m':(0.,14.,0.),         # brakes so much later than that line says
       'gap_m':(.2,2.5,.5),          # the room he wants to his bumper while he follows
       'wide_m':(-4.,4.,1.),         # goes round the outside once the leader is this far on the inside of the middle of the road, else inside
       'spare_pct':(-2.,4.,0.),      # the same as the leader's: speed he keeps back against his practised lap
       'cross':(0.,1.,0.),           # past the middle of the bend: how far he comes over to the other side (0: stays, 1: all the way; the late apex)
       'stay_m':(0.,140.,0.)}        # out of the bend, still behind: so many metres he goes on, on the side the leader leaves free, before he tucks in again
FLEE={'cover_m':(0.,110.,92.),       # covers the inside from so many metres before the bend; under 8: never
      'deep_m':(-8.,12.,0.),         # brakes so much deeper than the covering line says; less than 0: earlier
      'spare_pct':(-2.,4.,0.)}       # speed he keeps back against his practised lap; -2 uses the same reserve the chaser has for catching up
def first(side): return {k:v[2] for k,v in side.items()}
class Habit(Driver):
    h=None; pace=1.
    def A(s,m):
        if s.pace!=1.: F=m[0].copy(); F[0]*=s.pace; F[5]*=s.pace; m=(F,m[1])
        return Driver.A(s,m)
    def bend_now(s): return next((n for n,b in enumerate(s.bends) if s.s<=b[1]+2),None)
class Chaser(Habit):
    phase='line'; at=None; over=None; on=None
    def set(s,h): s.h=h; s.near=h['gap_m']; s.pace=1-h['spare_pct']/100
    def back(s): s.phase='line'; s.F,s.K=drill4._mix(s,s.F,s.K,0,s.s+1,10); s.mode=0; s.side=0; s.why='line'
    def decide(s,o,t):
        n=s.bend_now()
        if s.phase=='ahead': s.blocked=s.bends[n][0] if n is not None else -1; Driver.decide(s,o,t); return
        if s.adv>4.6: s.back(); s.phase='ahead'; s.tell(t,'past him'); return
        if s.phase=='go' and n!=s.at:      # that bend is over
            e=s.bends[s.at][1]+2
            if s.adv<-4.1 and s.s<e+s.h['stay_m']/2-1 and (n is None or s.s<s.bends[n][0]-s.h['start_m']/2):
                if s.on!=s.at: s.on=s.at; s.mode=1 if o.lat>0 else 2; s.F,s.K=drill4._mix(s,s.F,s.K,s.mode,s.s+1,14); s.wide=False; s.over=None; s.tell(t,'stays on it, '+('left' if s.mode==1 else 'right'))
            elif s.adv<-4.1: s.back(); s.tell(t,'back behind him')
            else:
                if s.wide or s.over==s.at: s.F,s.K=drill4._mix(s,s.F,s.K,s.mode,s.s+1,10); s.wide=False
                s.at=n      # still beside him: this side is the other side of the next bend
        if s.phase=='line' and n is not None:
            i,j,turn=s.bends[n]
            if i-s.h['start_m']/2<=s.s<i-6 and -12<s.adv<0:
                s.wide=o.lat*turn>s.h['wide_m']; inside=2 if turn>0 else 1; s.mode=3-inside if s.wide else inside
                s.F,s.K=blend(s.F,s.K,ENTRY['pinch10'],s.s+1,12) if s.wide else drill4._mix(s,s.F,s.K,inside,s.s+1,14)
                if s.h['late_m']>.2: s.F=brakes(s.F,s.s,i,j,s.h['late_m']/2)
                s.phase='go'; s.at=n; s.tell(t,'outside' if s.wide else 'inside')
        if s.phase=='go' and s.h['cross']>.05 and n==s.at and s.over!=n and s.s>=(s.bends[n][0]+s.bends[n][1])/2:
            c=s.h['cross']; F,K=drill4._mix(s,s.F,s.K,3-s.mode,s.s+1,12); s.F=s.F+c*(F-s.F); s.K=s.K+c*(K-s.K); s.over=n; s.mode=3-s.mode if c>.5 else s.mode; s.tell(t,'comes over')
        s.side=0; s.why='go' if s.phase=='go' else 'line'
class Runner(Habit):
    on=None
    def set(s,h): s.h=h; s.pace=1-h['spare_pct']/100
    def decide(s,o,t):
        n=s.bend_now()
        if n is None: Driver.decide(s,o,t); return
        i,j,turn=s.bends[n]
        if s.why=='block' and s.on!=n: s.F,s.K=drill4._mix(s,s.F,s.K,0,s.s+1,10); s.why='line'; s.mode=0
        if s.on!=n and s.h['cover_m']>=8 and i-s.h['cover_m']/2<=s.s<i+4 and s.adv>4.1:
            s.on=n; s.F,s.K=blend(s.F,s.K,X[s.name][1],s.s+1,14 if i-s.s>20 else 7); s.why='block'; s.tell(t,'covers')
            if abs(s.h['deep_m'])>.2: s.F=brakes(s.F,s.s,i,j,s.h['deep_m']/2)
        s.blocked=i
        if s.why=='block' and s.adv>=3.3: return
        Driver.decide(s,o,t)
def begin(f,g,bi,gap):
    b=f.bends[bi]; pe=f.bends[bi-1][1] if bi else 176; a=max(b[0]-58,pe-4)
    for x,n in((f,a+(gap+4.1)/2),(g,a)):
        k=int(n); x.c=place(x.LN[0],k); x.z=x.c.z; x.row=x.c.row; x.j=k-1; h=x.z[2]; x.z[0]+=2*(n-k)*np.cos(h); x.z[1]+=2*(n-k)*np.sin(h); x.s=float(n); x.lat=float(x.F[3][k])
    v=min(np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]))
    for x in(f,g): x.z[3:5]*=v/np.hypot(*x.z[3:5]); x.z[6:10]*=v/x.z[6:10].mean()
    return min(f.bends[bi+1][1]+12,752)
NAMES=('four@.95','grip@.95')
def alone(bi):
    """The leader with nobody behind him, on his practised lap: when he is where, how fast."""
    f=Habit(NAMES[1],200,7); g=Habit(NAMES[0],200,8); end=begin(f,g,bi,1.); f.adv=99.; f.args=(NOBODY,0,False); t=0.; r=[(0.,f.s,np.hypot(*f.z[3:5]))]
    while f.s<end and t<30:
        f.adv=99.; f.think()
        for i in range(10): f.drive(i*.01,.01)
        f.shift(); t+=.1; r.append((t,f.s,np.hypot(*f.z[3:5])))
    return np.array(r)
def fight(q):
    """Two hairpins. q: habits of the chaser, of the leader, first bend, seed. Returns what happened, nothing is judged here."""
    hc,hf,bi,sd=q; t0=time.time(); gap=.5+np.random.default_rng(sd).random(); f=Runner(NAMES[1],200,sd); g=Chaser(NAMES[0],200,sd+100000); f.set(hf); g.set(hc); end=begin(f,g,bi,gap); t=0.; H=[]; C=[]
    while max(f.s,g.s)<end and t<30:
        for x,y in((f,g),(g,f)): x.sees(y,t)
        for x,y in((f,g),(g,f)): x.decide(y,t)
        for x in(f,g): x.think()
        lock=[0,0]
        for i in range(10):
            f.drive(i*.01,.01); g.drive(i*.01,.01)
            for w,(x,n) in enumerate(((f,'wall lead'),(g,'wall me'))):
                r=wall(x); lock[w]+=max(x.row[16:18])>2
                if r>.3: H.append((n,round(700+2*x.s),round(r*3.6,1)))
            J=bump(f,g)
            if J>0: H.append(('touch',round(700+2*g.s),round(J*3.6,1)))
        f.shift(); g.shift(); t+=.1; C.append((t,f.s,g.s,f.lat,g.lat,np.hypot(*f.z[3:5]),np.hypot(*g.z[3:5]),lock[0]*.01,lock[1]*.01,f.lat-np.interp(f.s,np.arange(780),f.F[3])))
        if min(C[-1][5:7])<1.5: break
    return q,np.array(C),H,(f.out[:f.no:4].copy(),g.out[:g.no:4].copy()),sorted(f.say+g.say),time.time()-t0
