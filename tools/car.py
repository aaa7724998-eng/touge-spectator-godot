"""The AE86, second link: everything between the tires and the driver. Sources in fight_school/SOURCES.md; checked by
fight_school/car_check.py, which gives it the factory engine and compares it with a road test of 1984."""
import tire

IDLE, RED = 1000.0, 7700.0
# A tuned 4A-GE (cams, ported head, exhaust) in a car on a Dynojet, 14-10-2007: rpm, Nm at the wheels. 134.8 hp there, some 150 at
# the engine, what the comic says of the engine Bunta built. The hole at 7000, a lean mixture by its owner's words, is left out
DYNO = ((2200, 125), (2600, 140), (3000, 133), (3500, 137), (4000, 144), (4500, 146), (5000, 150), (5500, 146), (6000, 144), (6500, 140), (7000, 135), (7500, 125))
LOSS = 0.90             # what the gearbox and the axle leave, an estimate; the wheels get what was measured, whatever it is
GEARS = (3.587, 2.022, 1.384, 1.0, 0.861)       # T50
FINAL = 4.30


def engine(factory=False):
    top = max(n for _, n in DYNO) / LOSS
    curve = tuple((r - IDLE) / (RED - IDLE) for r, _ in DYNO), tuple(n / LOSS / top for _, n in DYNO)
    # from the factory 145 Nm at 5200 and 91 kW at 6600: the same shape, lower, is within 3 % of both
    return dict(torque=145.0 if factory else top, curve=curve, gears=GEARS, final=FINAL, idle=IDLE, red=RED, shift=7550.0, clutch=230.0)


def put_on(m, people_kg=60.0):
    """The body, the suspension and the brakes of an AE86 on a model of four_wheel.py, on its own tires."""
    m.update(mass=950.0 + people_kg, wheelbase=2.400, track_f=1.355, track_r=1.350, front_weight=0.53, cg=0.50, front_drive=0.0, downforce=0.0,
             inertia=1.60, roll=0.54, lsd=0.72, brake=12000.0, bias=0.70)
    m["springs"] = dict(nod_inertia=1.52, lean_inertia=0.28)
    return tire.put_on(m)
