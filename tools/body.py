"""What both programs of the car share besides the tires: the size of the body, what hands can do, and what the body stands on.
test_car.py drives it second by second, best_lap.py searches the fastest lap with it. The numbers of the AE86 are in car.py."""
import numpy as np

HALF_WIDTH, HALF_LENGTH = 0.82, 2.01
FULL_LOCK = 0.63        # rad at the front wheels, 36 degrees: an AE86 turns in 4.8 m
WHEEL_RATE = 0.8        # rad/s there: about 730 degrees a second at the steering wheel (16 : 1), quick hands
LSD_PRELOAD_N, LSD_BITES_MPS = 150.0, 0.4     # push at the wheels it always carries over; how soon the plates bite
WHEEL_KG, ENGINE_KG = 9.0, 52.0         # what a wheel, and half an engine in second, weigh against being spun up (at the tread)
WHEEL_M = 0.31
ROLLING_G = 0.015        # what rolls and rubs, on top of the air
ENGINE_BRAKE_G = 0.07   # the driven wheels with the foot off


def springs(m):
    """What the body stands on. Steady braking and cornering load the wheels exactly as without it; it says how long that
    takes and how far the nose goes down and the body leans. Rates at the wheel N/m (an AE86 from the factory: 1.8 kg/mm in
    front, 2.2 behind), heights of the roll centres m."""
    s = {"front": 16500.0, "rear": 21000.0, "bars": 14000.0, "centre_f": 0.08, "centre_r": 0.28, "straight": 0.25, "damping": 0.35,
         "nod_inertia": 1.3, "lean_inertia": 0.38}        # these two times the mass
    s.update(m["springs"])
    a, b = m["wheelbase"] * (1 - m["front_weight"]), m["wheelbase"] * m["front_weight"]
    s["arm"] = m["cg"] - m["front_weight"] * s["centre_f"] - (1 - m["front_weight"]) * s["centre_r"]
    s["k_pitch"] = 2 * s["front"] * a * a + 2 * s["rear"] * b * b
    s["k_roll"] = (s["front"] * m["track_f"] ** 2 + s["rear"] * m["track_r"] ** 2) / 2 + s["bars"]
    s["i_pitch"], s["i_roll"] = s["nod_inertia"] * m["mass"], s["lean_inertia"] * m["mass"] + m["mass"] * s["arm"] ** 2
    for way in ("pitch", "roll"):
        s["c_" + way] = 2 * s["damping"] * np.sqrt(s["k_" + way] * s["i_" + way])
    # so that the front carries the same share of the leaning as before
    s["front_share"] = (m["roll"] * m["cg"] - m["front_weight"] * s["centre_f"]) / s["arm"]
    return s
