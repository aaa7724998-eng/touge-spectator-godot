"""Nakazato's Skyline GT-R (BNR32): everything between the tires and the driver, like car.py for the AE86. Sources in
fight_school/SOURCES.md; checked by fight_school/gtr_check.py against road tests and what CAR wrote about it in 1990.

What it has and the AE86 does not (test_car.py works it out):
- the rear wheels are driven, the front ones only get what a wet clutch passes on, and that is pressed when the rear wheels run away
- two turbos: below 4600 turns there is not much, and the foot has to wait for them
Left out: the rear wheels that steer a degree (Super HICAS), the ABS (the driver's foot does it, follow.py)."""
import car, tire

IDLE, RED = 950.0, 8000.0
# rpm, Nm at the engine: a BNR32 with the engine and the turbos it was built with, boost at 1.2 kg, on a Dynapack (Garage Rise Up, 2023-09-07),
# both graphs read and compared: 386.7 PS at 6238, 48.95 kgm at 4608. Nakazato's has 380 by the word of the official site. After 7200 nobody measured: it goes on down
DYNO = ((2000, 214), (2200, 185), (2500, 202), (3000, 229), (3500, 289), (4000, 361), (4300, 425), (4608, 480), (5000, 468), (5500, 469),
        (6000, 444), (6238, 435), (6500, 417), (6800, 390), (7000, 366), (7200, 354), (7600, 310), (8000, 262))
NAKAZATO = 380.0 / 386.7
HUBS = 1 / 1.15 / 0.90          # the graph is what the hubs gave times 1.15; test_car.py takes 0.90 of an engine to the wheels
# the same engine from the factory: 280 PS at 6800, 353 Nm at 4400 (Nissan). The shape is a stand-in, flat as turbos held at a boost are
STOCK = ((2000, 190), (2500, 215), (3000, 260), (3500, 310), (4000, 343), (4400, 353), (5000, 348), (5500, 338), (6000, 322), (6500, 302), (6800, 289), (7200, 265), (7600, 235), (8000, 200))
WITHOUT_TURBOS_NM = 205.0       # 80 Nm a litre at 8.5 : 1, an estimate
GEARS = (3.214, 1.925, 1.302, 1.000, 0.752)      # FS5R30A
FINAL = 4.111


def engine(factory=False):
    table, k = (STOCK, 1.0) if factory else (DYNO, NAKAZATO * HUBS)
    top = max(n for _, n in table) * k
    curve = tuple((r - IDLE) / (RED - IDLE) for r, _ in table), tuple(n * k / top for _, n in table)
    return dict(torque=top, curve=curve, gears=GEARS, final=FINAL, idle=IDLE, red=RED, shift=7500.0, clutch=600.0, kgm2=0.25, blown_from=WITHOUT_TURBOS_NM)


def put_on(m, people_kg=60.0):
    m.update(mass=1430.0 + people_kg, wheelbase=2.615, track_f=1.480, track_r=1.480, front_weight=0.59, cg=0.52, front_drive=0.0, downforce=0.0,
             inertia=1.78, roll=0.57, lsd=0.50, brake=17700.0, bias=0.76, drag=.48, front_nm=600.0,
             half=(0.88, 2.27), box=(1.90, 2.60, .86), hands=(1.072, 6900., 8100., 6900., .115, 12.), foot=(.6, .18))
    m["springs"] = dict(front=33000.0, rear=24000.0, bars=22000.0, centre_f=0.06, centre_r=0.10, nod_inertia=1.75, lean_inertia=0.31)
    return tire.put_on(m, "225/50R16", 92)
