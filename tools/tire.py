"""The one tire everybody drives on. Everything in here was measured, nothing was made up:
a modern street tire, P225/60R16, side force up to 28 degrees and braking up to 80 % slip, at several loads (Salaani,
SAE 2007-01-0816, printed in Brach, SAE 2009-01-0102, figures 3 and 4). tools/fight_school/tire_data.py reads the figure.

What the measurements say:
- sideways and lengthways it is the same curve, once each is counted in its own best slip (9.5 degrees; 13 %)
- past the best slip it lets go slowly: 97 % at 14 degrees, 93 % at 20, 89 % at 28; braking 85 % at 60 % slip
- twice the load, 12 % less grip per kilo
Fitted with one Magic Formula, 1.8 % off on average.
What it does NOT say: how good the road is (mu: 1.0, chosen by the owner; this tire had 1.13 at 3000 N on its test belt),
what happens beyond 28 degrees sideways (the curve simply goes on, and ends at 83 % like a locked wheel), and heat.
Width and size are not in here yet: this is the base they start from."""
import numba as nb
import numpy as np

BEST_SIDEWAYS = np.sin(np.radians(9.5))     # across the tread, share of the speed
BEST_ALONG = 0.133                          # wheel slower or faster than the road, share of the speed
B, C, E = 1.5447, 1.4412, -0.6777
LOAD_SENS, RATED_N = 0.156, 3000.0


@nb.njit(cache=True)
def share(rub):
    """How much of its grip a tire uses: rub is its slip, 1 = where it holds best."""
    x = B * rub
    return np.sin(C * np.arctan(x - E * (x - np.arctan(x))))


def share_ca(rub):
    import casadi as ca
    x = B * rub
    return ca.sin(C * ca.atan(x - E * (x - ca.atan(x))))


def put_on(m):
    """This tire on a car's model."""
    m.update(tire=1.0, peak=BEST_SIDEWAYS, along=BEST_ALONG, load_sens=LOAD_SENS, front_rated=RATED_N, rear_rated=RATED_N, full=1.0, kinetic=1.0)
    return m
