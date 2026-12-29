"""What a drive does to the car, third link: the tread that is rubbed off and the discs that get hot. Only a car that is told so (tires_out)
has it; all others stay as they were. How warm the tire itself gets is in tire.py. Sources: fight_school/SOURCES.md, 磨耗.

discs      one lump of iron each. All that the brake takes goes in; the air takes it out again, the faster the more. That was measured on a
           real car (Volvo, Chalmers 2012, 162888.pdf, figures 4.11 and 4.12: 500 to 118 degrees in 680 s at 18 km/h, 550 to 95 in 375 s at 90)
fade       front pads in a brake test of 15 stops (same paper, figure 4.7): .45 cold, .33 from 450 degrees on, and then no less
tread      force times sliding, as z[36] of test_car.py counts it. How much grip that costs was NOT found: tests of worn street tires say dry
           grip hardly falls at all. What is here is for the race, larger than life, by the owner's word"""
import numba as nb
import numpy as np

import cars

COOLS, COOLS_KMH = .00158, 3.87e-5             # share of the heat over the air's that goes in a second: standing (nearly) and more for every km/h
OF_KG_M2 = 95.0                                # of a disc like the one measured, kg over diameter squared (316 x 28 mm, some 9.5 kg, an estimate)
IRON, IRON_K = 447.0, .35                      # J/kgK at 0 degrees and more for every degree
FADE = np.array([200., 280., 350., 450.]), np.array([1., .90, .82, .74])
TREAD = .08                                    # of the grip for 1000 kJ rubbed off a tire with the tread of tire.TREAD_REF
MOST = .30                                     # it never loses more
AIR = 20.0
# kg of one disc front and rear, diameters in m
DISCS = {'ae86': ((3.7, .234), (3.0, .231)), 'r32': ((8.8, .296), (5.4, .297))}


def tires_out(m, who, tread=None, discs=True):
    (f, df), (r, dr) = DISCS[who] if who in DISCS else cars.C[who]['discs']
    cool = lambda kg, d: OF_KG_M2 / (kg / d ** 2)
    m['wears'] = (TREAD if tread is None else tread, *((f, r, cool(f, df), cool(r, dr)) if discs else (0., 0., 1., 1.)))
    return m


@nb.njit(cache=True)
def bites(hot):
    """What is left of a brake when its disc is so hot"""
    return np.interp(hot, FADE[0], FADE[1])


@nb.njit(cache=True)
def disc(hot, watt, mps, kg, cools, dt):
    c = IRON + IRON_K * hot
    air = (COOLS + COOLS_KMH * mps * 3.6) * cools * kg * (IRON + IRON_K * 250) * (hot - AIR)
    return hot + dt * (watt - air) / (kg * c)


@nb.njit(cache=True)
def left(rubbed_j, tread, share):
    """What is left of the grip of a tire that has rubbed off so much"""
    return 1 - min(share * rubbed_j / 1e6 / tread, MOST)
