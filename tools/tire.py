"""The one tire everybody drives on: any size, warm or cold. What is measured and what is not:

shape      side force up to 28 degrees and braking up to 80 % slip of a 225/60R16 (Salaani, SAE 2007-01-0816, printed in
           Brach, SAE 2009-01-0102, figures 3 and 4). One curve for both ways, 1.8 % off on average. Past the best slip it
           lets go slowly. Beyond 28 degrees nothing was measured: the curve goes on and ends at 82 %, like a locked wheel
load       same tire: twice the load, 12 % less grip per kilo
stiffness  185/60R15 and 235/40R18, 500 to 8500 N (Honda: Toyoshima et al., JSME 2025, doi 10.1299/mej.25-00242, figure 11).
           Counted in what a tire may carry both are one curve, 1 % off. (The paper does not give the load index: 84 and 95 taken.)
           How far a tire has to slide sideways for its best grip follows from this: 6 degrees for an AE86. Salaani measured 9.5
           on his tire, which was a quarter softer than these two
grip and width: only through the load a tire may carry. Car and Driver, one car, 195/65R15 to 225/45R17, both load index 91:
           +2 % on the skidpad; here 0. Wider is not simply more grip; it stays cooler
heat       grip and stiffness: TUV Sued, 36 to 116 degrees C, and a 205/60R16 at Chalmers (master's thesis 2011:02, figures 18
           to 22): 0.18 % of the grip per degree, both
warming    two layers, a thin skin that warms at once and the body under it. Four numbers fitted to three measured curves: rear and
           front tires of a real car drifting on asphalt (Kobayashi, Weber, Gerdes, arXiv 2407.12989, figure 4, 275/35R18) and
           a tire on a test belt (Chalmers, figure 20): 2, 2.5 and 2 degrees off. A short spike of the front tires (61) is missed (48). Nothing is left over to test on
not measured: mu, 1.0 for an AE86 on its own tires at 40 degrees (the owner's choice); below 36 degrees C grip stays as it is there;
           rolling radius 0.97 of the free one; that heat goes with the size of the tread;
           the air that day (25 taken); that on the test belt all the heat stays in the tire (on the road half of it, from the paper)"""
import os
import numba as nb
import numpy as np

B, C, E = 1.5447, 1.4412, -0.6777           # the shape
STEEP = B * C                               # its slope at the start
ALONG = np.sin(np.radians(9.5)) / 0.133     # so much stiffer lengthways than sideways
CAP_REF = 750 * 9.81                        # 225/60R16, load index 98
SENS = 0.156 * CAP_REF / 3000.0             # grip lost for a load as big as the tire may carry, at LOAD_REF of it
LOAD_REF = 3000.0 / CAP_REF
S1, S2, S3, S4, LOW = 15.597, 3.409, 2.346, 0.998, 0.13      # stiffness: S1 sin(S2 atan((n / S3)^S4)) (60 / aspect)^LOW, n the share of the load it may carry
WARM = 40.0                                 # degrees C at which everything above counts
GRIP_HEAT, SOFT_HEAT, COLDEST = 0.0018, 0.0092, 36.0
# one tire of the drifting car. Skin and body: J/K; skin to body, skin to air: W/K; half of what is rubbed away goes into the tire;
# rolling warms the body (0.01 of load times speed, same paper)
SKIN_J, BODY_J, INWARD_W, COOL_W, INTO, ROLLING = 898.0, 12411.0, 438.0, 99.0, 0.5, 0.01
TREAD_REF = 0.275 * (18 * 0.0254 + 2 * 0.275 * 0.35)
LOAD_KG = {79: 437, 80: 450, 81: 462, 82: 475, 83: 487, 84: 500, 85: 515, 86: 530, 87: 545, 88: 560, 89: 580, 90: 600, 91: 615, 92: 630,
           93: 650, 94: 670, 95: 690, 96: 710, 97: 730, 98: 750}


@nb.njit(cache=True)
def share(rub):
    """How much of its grip a tire uses. rub: its slide, 1 is where it holds best."""
    x = B * rub
    return np.sin(C * np.arctan(x - E * (x - np.arctan(x))))


@nb.njit(cache=True)
def grip(load, cap, mu, warmth):
    """N, the most it holds. cap: N it may carry; warmth: degrees C."""
    return load * mu * (1 - SENS * (load / cap - LOAD_REF)) * (1 - GRIP_HEAT * (max(warmth, COLDEST) - WARM))


@nb.njit(cache=True)
def stiff(load, cap, low, warmth):
    """N per rad, sideways. low: (60 / aspect)^LOW."""
    n = load / cap
    return cap * S1 * low * np.sin(S2 * np.arctan((n / S3) ** S4)) / (1 + SOFT_HEAT * (max(warmth, COLDEST) - WARM))


@nb.njit(cache=True)
def warm(skin, body, rubbed, rolled, air, tread, dt):
    """Both temperatures dt later. rubbed: W lost by sliding; rolled: N times m/s; tread: its size, see size()."""
    inward = INWARD_W * (skin - body)
    return (skin + dt * (INTO * rubbed / tread - inward - COOL_W * (skin - air)) / SKIN_J,
            body + dt * (ROLLING * rolled / tread + inward) / BODY_J)


def share_ca(rub):
    import casadi as ca
    x = B * rub
    return ca.sin(C * ca.atan(x - E * (x - ca.atan(x))))


def stiff_ca(load, cap, low):
    import casadi as ca
    return cap * S1 * low * ca.sin(S2 * ca.atan((load / cap / S3) ** S4))


def size(name="185/60R14", index=82):
    """What follows from the writing on the side of a tire."""
    wide, rest = name.split("/")
    aspect, rim = rest.split("R")
    wide, aspect, rim = int(wide) / 1000, int(aspect), int(rim) * 0.0254
    across = rim + 2 * wide * aspect / 100
    tread = wide * across / TREAD_REF
    return dict(name=name, cap=LOAD_KG[index] * 9.81, low=(60 / aspect) ** LOW, radius=0.97 * across / 2, tread=tread)


ROAD_GRIP = float(os.environ.get("ROAD_GRIP", 1.0))      # how good road and rubber are together; the owner lets this number change, not the way it is worked out


def put_on(m, name="185/60R14", index=82, mu=ROAD_GRIP, air=20.0):
    """These tires on a car's model. mu: the road, for an AE86's own tire under a quarter of an AE86. air: degrees C."""
    t = size(name, index)
    own = size()["cap"]
    base = mu / (1 - SENS * (1010 * 9.81 / 4 / own - LOAD_REF))
    load = m["mass"] * 9.81 / 4
    best = STEEP * grip(load, t["cap"], base, WARM) / stiff(load, t["cap"], t["low"], WARM)     # a unit for slides, about the best one
    m.update(tire=t, mu=base, peak=float(best), air=air)
    return m
