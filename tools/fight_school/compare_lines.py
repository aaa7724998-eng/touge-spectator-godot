from drill7 import *
from widet import T
MORE=sys.argv[1:] or ['rush4@.95']      # the lines to look at, beside the plain ones
B=Driver('four@.95',200,0).bends; c=T('gcover@.95')
print('metres won (+) on the covering leader since 60 m before the bend; each alone. speed at the way in; body angle')
for i,j,turn in B:
    s=i-30; pts=(i-20,i-10,i-4,i,i+6,(i+j)//2,j-6,j,j+10,j+20)
    print('m%d            -40   -20    -8     0   +12   mid   -12   end   +20   +40'%(700+2*i))
    for nm in('left@.95' if turn>0 else 'right@.95','late@.95',*MORE):
        o=T(nm); q=prep(nm); pts=[min(p,770) for p in pts]; be=np.degrees(np.abs(np.load(S+'sf_dry_%s.npy'%nm)[1][i-10:j])).max()
        print('  %-11s'%nm,' '.join('%+5.1f'%(((c[0][p]-c[0][s])-(o[0][p]-o[0][s]))*o[1][p]/3.6) for p in pts),'| in %.0f mid %.0f end %.0f km/h | body most %.0f | side in %.1f mid %.1f end %.1f'%(o[1][i],o[1][(i+j)//2],o[1][j],be,-o[2][i]*turn,-o[2][(i+j)//2]*turn,-o[2][j]*turn))
