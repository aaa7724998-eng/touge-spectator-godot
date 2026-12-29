"""The other twelve cars, like car.py (AE86) and gtr.py (GT-R). Body, gears, tires, weights from the makers' data sheets as commonly quoted; how strong
the engine of each driver is follows the comic where it says so, else a usual tune (fight_school/SOURCES.md says what is an estimate).
Everything that is not a sheet number follows one rule for all: turning inertia with the wheelbase squared, brake balance with the weight on the nose,
the height of the middle, springs with the weight. Nobody has a number of their own that the car did not have."""
import numpy as np
import body, tire

# front share of the engine: 0 rear, 1 front, .5 all four with plates in oil between the axles (centre, N at the wheels)
# kg empty, wheelbase, tracks, share on the front, height of the middle, inertia / wheelbase^2, front share of the leaning | tires | gears, final | engine: idle, red,
# most Nm at, PS at, Nm without turbos (0: none) | discs kg, m front and rear | box: nose, tail, half width | drag
C = {
 'levin': dict(kg=950, wb=2.400, tf=1.355, tr=1.350, fw=.54, cg=.50, k=.278, roll=.54, lsd=.72, tires=("185/60R14", 82), gears=(3.587, 2.022, 1.384, 1.0, .861), final=4.30,
               idle=1000, red=7700, nm=(196, 4400), ps=(185, 6900), na=125., discs=((3.7, .234), (3.0, .231)), box=(2.0, 2.1, .8), drag=.42),
 'na6':   dict(kg=940, wb=2.265, tf=1.405, tr=1.420, fw=.52, cg=.45, k=.255, roll=.53, lsd=.65, tires=("185/60R14", 82), gears=(3.136, 1.888, 1.330, 1.0, .814), final=4.30,
               idle=1000, red=7600, nm=(160, 5500), ps=(150, 7000), na=0., discs=((3.6, .235), (2.9, .231)), box=(1.85, 2.10, .82), drag=.42),
 'sil80': dict(kg=1190, wb=2.475, tf=1.465, tr=1.460, fw=.55, cg=.49, k=.272, roll=.54, lsd=.72, tires=("205/60R15", 91), gears=(3.321, 1.902, 1.308, 1.0, .759), final=4.083,
               idle=950, red=7500, nm=(300, 4200), ps=(250, 6400), na=150., discs=((5.6, .257), (4.0, .258)), box=(2.0, 2.45, .85), drag=.42),
 's15':   dict(kg=1240, wb=2.525, tf=1.470, tr=1.460, fw=.55, cg=.49, k=.270, roll=.54, lsd=.72, tires=("205/55R16", 89), gears=(3.626, 2.200, 1.541, 1.213, 1.0, .767), final=3.692,
               idle=950, red=7600, nm=(320, 4600), ps=(280, 6500), na=155., discs=((6.6, .280), (4.0, .258)), box=(2.0, 2.45, .85), drag=.43),
 'fc3s':  dict(kg=1250, wb=2.430, tf=1.450, tr=1.440, fw=.505, cg=.48, k=.245, roll=.53, lsd=.62, tires=("205/55R16", 89), gears=(3.475, 2.002, 1.366, 1.0, .711), final=4.10,
               idle=950, red=8000, nm=(305, 4600), ps=(280, 6800), na=140., discs=((6.6, .276), (5.0, .273)), box=(1.95, 2.35, .84), drag=.40),
 'fd3s':  dict(kg=1260, wb=2.425, tf=1.460, tr=1.460, fw=.50, cg=.46, k=.235, roll=.52, lsd=.62, tires=("225/50R16", 92), gears=(3.483, 2.015, 1.391, 1.0, .719), final=4.10,
               idle=950, red=8200, nm=(355, 5000), ps=(330, 6900), na=145., discs=((7.4, .294), (6.0, .294)), box=(1.95, 2.35, .87), drag=.38),
 'sw20':  dict(kg=1250, wb=2.400, tf=1.470, tr=1.450, fw=.43, cg=.47, k=.220, roll=.55, lsd=.60, tires=("205/55R15", 88), gears=(3.230, 1.913, 1.258, .918, .731), final=4.285,
               idle=950, red=7600, nm=(304, 4000), ps=(250, 6200), na=160., discs=((6.4, .275), (5.6, .281)), box=(1.75, 2.42, .85), drag=.41),
 'eg6':   dict(kg=1050, wb=2.570, tf=1.475, tr=1.465, fw=.61, cg=.49, k=.240, roll=.44, lsd=.60, tires=("195/55R15", 84), gears=(3.230, 2.105, 1.458, 1.107, .848), final=4.40,
               idle=1050, red=8600, nm=(172, 7000), ps=(190, 8000), na=0., discs=((4.6, .262), (2.8, .239)), box=(1.85, 2.22, .85), drag=.42, front=1.),
 'dc2':   dict(kg=1070, wb=2.570, tf=1.480, tr=1.475, fw=.62, cg=.48, k=.245, roll=.43, lsd=.62, tires=("205/50R16", 87), gears=(3.230, 2.105, 1.458, 1.107, .848), final=4.785,
               idle=1050, red=8900, nm=(194, 7000), ps=(215, 8200), na=0., discs=((5.6, .282), (3.2, .260)), box=(1.90, 2.48, .85), drag=.41, front=1.),
 'evo3':  dict(kg=1260, wb=2.510, tf=1.465, tr=1.470, fw=.61, cg=.51, k=.268, roll=.48, lsd=.60, tires=("205/60R15", 91), gears=(2.750, 1.684, 1.160, .862, .617), final=5.358,
               idle=950, red=7600, nm=(380, 3800), ps=(300, 6250), na=150., discs=((6.4, .276), (3.8, .284)), box=(1.95, 2.36, .85), drag=.47, front=.5, centre=2600.),
 'evo4':  dict(kg=1310, wb=2.510, tf=1.470, tr=1.470, fw=.61, cg=.51, k=.268, roll=.48, lsd=.60, tires=("205/50R16", 87), gears=(2.785, 1.950, 1.407, 1.031, .761), final=4.529,
               idle=950, red=7600, nm=(410, 3700), ps=(325, 6500), na=155., discs=((7.4, .294), (4.0, .284)), box=(1.95, 2.38, .85), drag=.46, front=.5, centre=2600.),
 'gc8':   dict(kg=1250, wb=2.520, tf=1.465, tr=1.455, fw=.59, cg=.48, k=.258, roll=.49, lsd=.60, tires=("205/50R16", 87), gears=(3.166, 1.882, 1.296, .972, .738), final=4.444,
               idle=950, red=7900, nm=(385, 4000), ps=(315, 6600), na=150., discs=((7.4, .294), (4.4, .266)), box=(1.95, 2.40, .85), drag=.46, front=.5, centre=2600.),
}
FILES = {'ae86': 'ae86_fr', 'r32': 'r32_awd', 'levin': 'levin_fr', 'na6': 'na6_fr', 'sil80': 'sil80_fr', 's15': 's15_fr', 'fc3s': 'fc3s_fr', 'fd3s': 'fd3s_fr',
         'sw20': 'sw20_mr', 'eg6': 'ek9_ff', 'dc2': 'dc2_ff', 'evo3': 'evo3_awd', 'evo4': 'evo4_awd', 'gc8': 'gc8_awd'}


def torque_of(c):
    """Nm at the engine over the revs, from the two numbers everybody quotes. With turbos it comes up quickly and stays, without it rises slowly; past the most power it falls"""
    (nm, at), (ps, high) = c['nm'], c['ps']
    top = ps * 735.5 / (high * np.pi / 30)                 # Nm at the most power
    low = ((1500, .42), (2500, .60), (.85 * at, .93)) if c['na'] else ((1500, .62), (3000, .78), (4500, .90))
    pts = [(r, k * nm) for r, k in low if r < at] + [(at, nm), ((at + high) / 2, max((nm + top) / 2, top * 1.01) * 1.012), (high, top), (c['red'], top * (1 - 1.35 * (c['red'] - high) / high))]
    return sorted((float(r), float(n)) for r, n in pts)


def engine(name):
    c = C[name]; T = torque_of(c); most = max(n for _, n in T)
    e = dict(torque=most, curve=(tuple((r - c['idle']) / (c['red'] - c['idle']) for r, _ in T), tuple(n / most for _, n in T)), gears=c['gears'], final=c['final'],
             idle=float(c['idle']), red=float(c['red']), shift=c['red'] - 200., clutch=max(1.6 * most, 230.), kgm2=.13 + .00025 * most)
    if c['na']:
        e['blown_from'] = c['na']
    return e


def put_on(m, name, people_kg=60.0):
    c = C[name]; w = c['kg'] + people_kg; a = c['wb'] * (1 - c['fw'])
    stiff = w / 1010.
    m.update(mass=w, wheelbase=c['wb'], track_f=c['tf'], track_r=c['tr'], front_weight=c['fw'], cg=c['cg'], front_drive=0.0, downforce=0.0, inertia=c['k'] * c['wb'] ** 2, roll=c['roll'],
             lsd=c['lsd'], brake=11.9 * w, bias=c['fw'] + .17, drag=c['drag'], half=(c['box'][2] + .02, (c['box'][0] + c['box'][1]) / 2), box=c['box'],
             hands=(a, c['red'] - 700., c['red'] + 100., c['red'] - 700., .11, 6.), driven_front=c.get('front', 0.), centre_n=c.get('centre', 0.))
    m['springs'] = dict(front=16500. * stiff * 1.25 * c['fw'] / .53, rear=21000. * stiff * 1.1, bars=16000. * stiff, centre_f=.07, centre_r=.12, nod_inertia=c['k'] * c['wb'] ** 2 * .95, lean_inertia=.31)
    if c['box'][2] < .82:
        m.pop('half')
    return tire.put_on(m, *c['tires'])
