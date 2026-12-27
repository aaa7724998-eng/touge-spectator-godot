#!/usr/bin/env python3
"""Practice with the whole car, for everybody. The same car as in the game (one budget per
tire, load transfer, the tires' third state) is driven down the road as fast as it goes, with line, angle, wheel
and pedals free: nobody tells it to drift. Where an angle is quicker, it finds it. Grip drivers
do the same with one rule more: the rear tires never go past the most static friction gives.

Then they drive it in the game (solo_lab), and where that went wrong they leave more room the next time:
give the folder with the solo_lab files and every mistake is remembered in out_dir/care.json.

Needs casadi; run through tools/run_four_wheel.sh.
usage: four_wheel.py build/practice_akina.json out_dir [solo_dir]
"""
import csv, json, os, sys
from multiprocessing import Pool
import casadi as ca
import numpy as np

import tire

G = 9.81
DS = 2.0
HALF_WIDTH, HALF_LENGTH = 0.82, 2.01
CLEAR = 0.55            # daylight to the barrier
FULL_LOCK = 0.63        # rad at the front wheels, 36 degrees: an AE86 turns in 4.8 m
WHEEL_RATE = 0.8        # rad/s there: about 730 degrees a second at the steering wheel (16 : 1), quick hands
GAS_ON, GAS_OFF = 0.35, 0.12            # seconds from nothing to the floor, and back
BRAKE_ON, BRAKE_OFF = 0.20, 0.20
LSD_PRELOAD_N, LSD_BITES_MPS = 150.0, 0.4     # push at the wheels it always carries over; how soon the plates bite
WHEEL_KG, ENGINE_KG = 9.0, 52.0         # what a wheel, and half an engine in second, weigh against being spun up (at the tread)
WHEEL_M = 0.31
ROLLING_G = 0.015        # what rolls and rubs, on top of the air
ENGINE_BRAKE_G = 0.07   # the driven wheels with the foot off
NOSE = 0.92             # share of the front grip used at most: the tail is out, so the nose has an easy life and
                        # something left to correct with. The rear keeps no reserve, it slides anyway
CARE_NOSE, CARE_CLEAR = 0.06, 0.25      # what a mistake adds: less nose, more daylight (m)
MISTAKE_M, BEFORE_M = 1.3, 110.0        # this far off the line is one; what led to it began this far back
CHUNK, LAP = 420, 70    # samples solved at a time, and shared with the next


# car["way"], to compare ways of driving on one road: "best" has no rule at all, the clock decides every angle.
# "grip" keeps the habit from a clean road. Nobody is told an angle.
GRIP_HABIT = 0.1396     # rad of slip at the rear: SimcadeTireModel.PEAK_SLIP_RAD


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


def stretch(spin, m=None):
    """How much of the grip a wheel uses that turns faster or slower than the road, in peaks. A tire is stiffer lengthways than
    sideways: half of its grip at 3 % slip, 70 % at 4.6 %, all of it at 12 % (Magic Formula, dry tarmac). None of that is
    wheelspin yet: a tire can only push while its rubber is stretched. Once it slides, there is no difference any more."""
    if m and m.get("tire"):         # the measured tire: stiffer lengthways, the same curve
        return spin * tire.ALONG
    return spin * (1 + 0.4 / (1 + (spin / 0.8) ** 4))


def build(car):
    """The car as a function: state (speed, angle, turning, place, direction), hands and feet (wheel, gas, brake), curvature
    and slope -> change per metre, seconds per metre, grip left front and rear, slip front and rear."""
    m = car["model"]
    speeds = np.arange(len(car["push"]), dtype=float)
    a, b = m["wheelbase"] * (1 - m["front_weight"]), m["wheelbase"] * m["front_weight"]
    mass = m["mass"]
    sprung = springs(m) if "springs" in m else None

    def share(x):
        if m.get("tire"):
            return tire.share_ca(x)
        ax = x
        up = 1 - (1 - ca.fmin(ax / m["edge_from"], 1 - 1e-4)) ** m["rise"]
        u = ca.fmin(ca.fmax((ax - m["edge_to"]) / (m["full"] - m["edge_to"]), 0), 1)
        return up - (1 - m["kinetic"]) * u * u * (3 - 2 * u)

    def move(x, u, k, up, low=0, clutch=1, worn=None):
        """Four wheels, each with its own place under the car, its own load, its own slide and its own contact patch."""
        v, be, r, lat, xi = (x[i] for i in range(5))      # with springs also: nose down, how fast, leaning left, how fast
        steer, gas, brake = u[0], u[1], u[2]
        vx, vy = v * ca.cos(be), v * ca.sin(be)
        revs = v + (u[5] + u[6]) / 2 * m["peak"] * v if m["front_drive"] < 0.5 else v     # the engine turns with the wheels
        drive = (gas * (clutch * pull(v, revs, low) if engine_data else push(ca.fmin(revs, 55))) - (1 - gas) * ENGINE_BRAKE_G * G) * mass
        stop = brake * m["brake"]
        weight = mass * G + m["downforce"] * v * v
        nod = -u[7] * mass * G * m["cg"]         # u[7]: what the tires really push, in g
        if sprung:                               # part of it goes through the arms at once, the rest has to press the springs
            on_springs = sprung["k_pitch"] * x[5] + sprung["c_pitch"] * x[6]
            nodding = (nod * (1 - sprung["straight"]) - on_springs) / sprung["i_pitch"]
            nod = nod * sprung["straight"] + on_springs
        front = weight * m["front_weight"] + nod / m["wheelbase"]
        lean = u[8] * mass * G * m["cg"]         # u[8]: the same sideways. Pushed to the right, the weight goes to the left
        if sprung:
            on_springs = sprung["k_roll"] * x[7] + sprung["c_roll"] * x[8]
            leaning = ((u[8] + x[7]) * mass * G * sprung["arm"] - on_springs) / sprung["i_roll"]
        rubbed = []
        wheels = []                              # front left, front right, rear left, rear right
        for i in range(4):
            fore, right = i < 2, 1 if i % 2 else -1
            wide = m["track_f"] if fore else m["track_r"]
            load = front if fore else weight - front
            rolled = lean / wide * (m["roll"] if fore else 1 - m["roll"])
            if sprung:
                held_up, centre = (sprung["front_share"], sprung["centre_f"] * m["front_weight"]) if fore else (1 - sprung["front_share"], sprung["centre_r"] * (1 - m["front_weight"]))
                rolled = (on_springs * held_up + u[8] * mass * G * centre) / wide
            most = load * 0.49                   # a wheel in the air carries nothing, and no less
            load = load / 2 - right * most * ca.tanh(rolled / most)
            grip = load * m["mu"] * (1 - m["load_sens"] * (load / (m["front_rated"] if fore else m["rear_rated"]) - 1)) * m.get("grip_f" if fore else "grip_r", 1)
            if worn is not None:      # what is left of the grip of this one tire
                grip = grip * worn[i]
            along, across = vx - r * right * wide / 2, vy + (a if fore else -b) * r
            slip = (steer if fore else 0) - ca.atan2(across, along)
            slip = (ca.sin(slip) if m.get("tire") else slip) / m["peak"]
            size = m.get("tire")
            if size:
                grip = load * m["mu"] * (1 - tire.SENS * (load / size["cap"] - tire.LOAD_REF)) * m.get("grip_f" if fore else "grip_r", 1) * (worn[i] if worn is not None else 1)
                unit = m["peak"] * tire.stiff_ca(load, size["cap"], size["low"]) / (tire.STEEP * grip)      # slides counted in the best one of this load
            spin = u[3 + i]
            pull_ = stretch(spin, m)
            rub = ca.sqrt(slip * slip + pull_ * pull_ + 1e-4)
            hold = grip * (share(rub * unit) if size else share(rub)) / rub
            # One contact patch: the tire pushes against the way it slides, along and across together.
            wheels.append((hold * pull_, hold * slip, along + spin * m["peak"] * v, right * wide / 2, slip))
            if car.get("wear"):      # what the tread loses: the force times how fast it slides over the road, W. Nothing else
                aside_ = across * ca.cos(steer) - along * ca.sin(steer) if fore else across
                rubbed.append(hold * ca.sqrt(slip * slip + pull_ * pull_ + 1e-6) * ca.sqrt((spin * m["peak"] * v) ** 2 + aside_ ** 2 + 1e-6))
        # The differential: the wheel that turns slower gets more, up to what the plates can carry over.
        faster = ca.tanh((wheels[3][2] - wheels[2][2]) / LSD_BITES_MPS)
        engine = drive * (1 - m["front_drive"])
        over = faster * (LSD_PRELOAD_N + m["lsd"] * ca.sqrt(engine * engine + 1e4)) / 2
        # A brake only works against the way a wheel turns: it can stop it, never turn it round.
        held = [stop * (m["bias"] if i < 2 else 1 - m["bias"]) / 2 * ca.tanh(wheels[i][2] / (0.05 * v)) for i in range(4)]
        ahead = drive * m["front_drive"] / 2
        works = (ahead - held[0], ahead - held[1], engine / 2 + over - held[2], engine / 2 - over - held[3])
        engine_kg = own_kg * (1 + low * ((engine_data["gears"][0] / engine_data["gears"][1]) ** 2 - 1) if engine_data else 1)
        spun_up = [(works[i] - wheels[i][0]) / (WHEEL_KG if i < 2 and not m["front_drive"] else WHEEL_KG + engine_kg) for i in range(4)]
        pushed, aside = -mass * G * u[7], -mass * G * u[8]
        rolls = ROLLING_G * mass * G if engine_data else 0      # holds back the car, not the engine
        fx, fy, spun = -0.42 * v * v - rolls - mass * G * up * ca.cos(be), mass * G * up * ca.sin(be), 0
        for i, (lengthways, sideways, _, place, _) in enumerate(wheels):
            c, d = (ca.cos(steer), ca.sin(steer)) if i < 2 else (1, 0)
            px, py = lengthways * c - sideways * d, lengthways * d + sideways * c
            pushed, aside = pushed + px, aside + py
            fx, fy, spun = fx + px, fy + py, spun + (a if i < 2 else -b) * py - place * px
        ds = v * ca.cos(xi + be) / (1 - lat * k)
        dx = ca.vertcat((fx * ca.cos(be) + fy * ca.sin(be)) / mass, (fy * ca.cos(be) - fx * ca.sin(be)) / (mass * v) - r,
                        spun / (m["inertia"] * mass), v * ca.sin(xi + be), r - k * ds)
        if sprung:
            dx = ca.vertcat(dx, x[6], nodding, x[8], leaning)
        told = dx / ds, 1 / ds, ca.vertcat(*[w[2] for w in wheels]), ca.vertcat(*spun_up) / ds, ca.vertcat(pushed, aside) / (mass * G), (steer - ca.atan2(vy + a * r, vx)) / m["peak"], -ca.atan2(vy - b * r, vx) / m["peak"]
        return (*told, ca.vertcat(*rubbed)) if car.get("wear") else told

    X_, U_, k_, up_ = ca.SX.sym("x", 9 if sprung else 5), ca.SX.sym("u", 9), ca.SX.sym("k"), ca.SX.sym("up")
    fit = np.polyfit(speeds[4:56], np.array(car["push"])[4:56], 8)
    push = lambda v: sum(c * v ** (len(fit) - 1 - i) for i, c in enumerate(fit))
    engine_data = car.get("engine")
    own_kg = ENGINE_KG
    if engine_data:         # the same engine to spin up, through its own gears and wheels
        own_kg *= (engine_data["gears"][1] * engine_data["final"] / (m["tire"]["radius"] if m.get("tire") else WHEEL_M) / (2.02 * 4.55 / WHEEL_M)) ** 2
        torque = np.polyfit(np.linspace(0, 1, 40), np.interp(np.linspace(0, 1, 40), *engine_data["curve"]), 4)

    def pull(v, revs, low=0):
        """Full throttle, m/s2 at the driven wheels: the revs come from the wheels themselves, so a wheel that spins takes the
        engine up with it. low: 1 in first gear (car["low"], chosen by the clock), else second or, by the speed, longer."""
        idle, red = engine_data["idle"], engine_data["red"]
        per_mps = [60 / (2 * np.pi * (m["tire"]["radius"] if m.get("tire") else WHEEL_M)) * g * engine_data["final"] for g in engine_data["gears"]]

        def in_gear(k):
            rpm = revs * k
            x = ca.fmin(ca.fmax((rpm - idle) / (red - idle), 0.15), 1.05)
            return (1 - ca.tanh((rpm - red) / 150)) / 2 * sum(c * x ** (4 - j) for j, c in enumerate(torque)) * k
        held = [1] + [(1 + ca.tanh((v - engine_data["shift"] / k) / 0.5)) / 2 for k in per_mps[1:-1]] + [0]
        high = sum((held[i] - held[i + 1]) * in_gear(k) for i, k in enumerate(per_mps[1:]))
        return (low * in_gear(per_mps[0]) + (1 - low) * high) * engine_data["torque"] * 0.90 * 2 * np.pi / 60 / mass     # 0.90 arrives at the wheels

    if "low" in car:
        gear = [ca.SX.sym("low"), ca.SX.sym("clutch")] + ([ca.SX.sym("worn", 4)] if car.get("worn") else [])
        return ca.Function("f", [X_, U_, k_, up_] + gear, list(move(X_, U_, k_, up_, *gear)))
    return ca.Function("f", [X_, U_, k_, up_], list(move(X_, U_, k_, up_)))


def drive(job):
    name, car = job[:2]
    m = car["model"]
    n = len(car["curv"])
    curv, slope, width = (np.array(car[k]) for k in ("curv", "slope", "width"))
    curv = np.convolve(np.pad(curv, 2, "edge"), np.ones(5) / 5, "valid")
    speeds = np.arange(len(car["push"]), dtype=float)
    a, b = m["wheelbase"] * (1 - m["front_weight"]), m["wheelbase"] * m["front_weight"]
    mass = m["mass"]
    care = np.zeros(n)
    for at in job[2]:
        care[max(int((at - BEFORE_M) / DS), 0):int((at + 20) / DS)] += 1
    care = np.minimum(np.convolve(np.pad(care, 10, "edge"), np.ones(21) / 21, "valid"), 4)
    way = car.get("way")
    # How much of a bend it is
    tight = np.clip((np.abs(curv) - 1 / 90) / (1 / 28 - 1 / 90), 0, 1) * np.sign(curv)
    used = ((0.99 if car.get("way") else NOSE) - CARE_NOSE * care) * car["feel"] ** 4
    most = m["edge_from"] * (1 - (1 - used) ** (1 / m["rise"]))   # peaks of front slip

    if way:
        most = np.full(n, car.get("nose", 6.0))
    f = build(car)

    out = np.zeros((9, n))
    start = np.array([12.0, 0, 0, 0, 0])
    first, bad = 0, 0
    while first < n - 1:
        last = min(first + car.get("chunk", CHUNK), n)
        N = last - first
        o = ca.Opti()
        X, U = o.variable(9 if "springs" in m else 5, N), o.variable(9, N)
        k, up, half = curv[first:last], slope[first:last], width[first:last] / 2 - CLEAR - np.minimum(CARE_CLEAR * care[first:last], 0.6)
        F = f.map(N)
        gear = [ca.DM(np.array(car[key][first:last], dtype=float)).T for key in ("low", "clutch")] if "low" in car else []
        dx, dt, turns, spun, pushed, nose, tail = F(X, U, ca.DM(k).T, ca.DM(up).T, *gear)
        o.subject_to(ca.vec(X[:, 1:] - X[:, :-1] - DS * (dx[:, 1:] + dx[:, :-1]) / 2) == 0)
        # Wheels turn by themselves: the engine and the brakes work on them, the road holds them back. What is left over
        # makes them spin or lock. (Looking back a step: a wheel answers in a few hundredths of a second.)
        o.subject_to(ca.vec(turns[:, 1:] - turns[:, :-1] - DS * spun[:, 1:]) / 5 == 0)
        o.subject_to(ca.vec(pushed) == 0)
        if "rear_most" in car:
            half_f, half_r, places = m["track_f"] / 2, m["track_r"] / 2, []
            for i in range(4):
                wide = (half_f if i < 2 else half_r) * (1 if i % 2 else -1)
                along = X[0, :] * ca.cos(X[1, :]) - X[2, :] * wide
                across = X[0, :] * ca.sin(X[1, :]) + (a if i < 2 else -b) * X[2, :]
                slip = ((U[0, :] if i < 2 else 0) - ca.atan2(across, along)) / m["peak"]
                places.append(ca.sqrt(slip ** 2 + stretch(U[3 + i, :], m) ** 2 + 1e-4))
            rubs = ca.vertcat(*places)
        o.subject_to(o.bounded(-1 / m["peak"], ca.vec(U[3:7, :]), 15))
        o.subject_to(o.bounded(-most[first:last], ca.vec(nose), most[first:last]))   # further in is understeer
        if not car["slides"]:
            # Static friction up to its very end is grip. Beyond it is kinetic, and that they never do; how close they
            # dare to go is a matter of feel.
            grips = m["edge_from"] * (1 - (1 - min(car["feel"] ** 4, 0.995)) ** (1 / m["rise"]))
            o.subject_to(o.bounded(-grips, ca.vec(tail), grips))
        miss = 0
        if way == "grip":           # the habit from a clean road: the tail never slides further than is fastest there
            o.subject_to(o.bounded(-GRIP_HABIT, ca.vec(tail) * m["peak"], GRIP_HABIT))
        lean = HALF_LENGTH * ca.sin(X[4, :])
        reach = HALF_WIDTH
        for s in (1, -1):
            o.subject_to(ca.vec(X[3, :] + s * lean) <= half - reach)
            o.subject_to(ca.vec(X[3, :] + s * lean) >= reach - half)
        o.subject_to(o.bounded(4, ca.vec(X[0, :]), 55))
        o.subject_to(o.bounded(-car.get("widest", 0.7), ca.vec(X[1, :]), car.get("widest", 0.7)))
        if "side" in car:      # the other half of the road is taken: + keeps the car right of the middle, - left
            for i in range(first, last):
                o.subject_to(X[3, i - first] * car["side"] >= car["side_m"])
        for i in np.flatnonzero(np.isfinite(car["least"][first:last])) if "least" in car else ():      # to hold the inside or stay outside for a while: metres to the right, at least
            o.subject_to(X[3, int(i)] >= car["least"][first + i])
        for i in np.flatnonzero(np.isfinite(car["most"][first:last])) if "most" in car else ():
            o.subject_to(X[3, int(i)] <= car["most"][first + i])
        for i in np.flatnonzero(car["hang"][first:last]) if "hang" in car else ():      # only to show a style: this much tail out, at least
            o.subject_to(-X[1, int(i)] * np.sign(car["hang"][first + i]) >= abs(car["hang"][first + i]))
        if "rear_most" in car:      # only to show a style: the rear tires never past this, whatever they push
            for i in (2, 3):
                o.subject_to(rubs[i, :] <= car["rear_most"])
        o.subject_to(o.bounded(-FULL_LOCK, ca.vec(U[0, :]), FULL_LOCK))
        o.subject_to(o.bounded(0, ca.vec(U[1:3, :]), 1))
        turn = U[:, 1:] - U[:, :-1]
        o.subject_to(o.bounded(-WHEEL_RATE * DS, ca.vec(turn[0, :] * X[0, 1:]), WHEEL_RATE * DS))
        for foot, on, off in ((1, GAS_ON, GAS_OFF), (2, BRAKE_ON, BRAKE_OFF)):
            o.subject_to(o.bounded(-DS / off, ca.vec(turn[foot, :] * X[0, 1:]), DS / on))
        o.subject_to(X[:5, 0] == start) if first else o.subject_to(X[0, 0] == start[0])
        if "springs" in m:
            o.subject_to(X[5:, 0] == 0)
        calm = car.get("calm", 1.0)       # 0: nothing but the clock. What looks odd then is a hole in the physics
        hurry = ca.DM(np.asarray(car["hurry"][first:last], float)).T if "hurry" in car else 1.0      # to win a place and not a lap: some metres count for more than others
        o.minimize(miss + DS * ca.sum2(dt * hurry) + calm * (0.4 * ca.sumsqr(turn[0, :]) + 0.002 * ca.sumsqr(turn[1:3, :]) + 0.02 * ca.sum2(U[1, :] * U[2, :])))
        guess = np.minimum(np.sqrt(0.75 * G / np.maximum(np.abs(k), 1e-3)), 20)
        o.set_initial(X[0, :], guess)
        o.set_initial(X[2, :], guess * k)
        o.set_initial(U[0, :], k * m["wheelbase"])
        o.set_initial(U[1, :], 0.3)
        if "guess" in car:              # another lap to start from
            o.set_initial(X[:5, :], car["guess"][:5, first:last])
            o.set_initial(U[:3, :], car["guess"][5:8, first:last])
        o.solver("ipopt", {"print_time": 0}, {"max_iter": car.get("tries", 500), "print_level": 0, "sb": "yes", "tol": 1e-4, "acceptable_tol": 1e-3, "acceptable_iter": 5, "max_cpu_time": 400.0})
        try:
            o.solve()
        except RuntimeError:
            bad += 1
            if "tries" in car:
                print(name, o.stats()["return_status"], o.stats()["iter_count"], flush=True)
        value = o.debug.value
        got = np.vstack([value(X)[:5], value(U)[:3]])
        if "springs" in m:
            car.setdefault("body", np.zeros((4, n)))[:, first:last] = value(X)[5:]
        car.setdefault("spins", np.zeros((4, n)))[:, first:last] = value(U)[3:7]
        out[:8, first:last] = got
        if last == n:
            break
        first = last - LAP
        start = got[:5, N - LAP]
    # Hands think in what the front tires do, not in degrees of steering: opposite lock then comes by itself.
    front_travel = np.arctan2(out[0] * np.sin(out[1]) + a * out[2], out[0] * np.cos(out[1]))
    out[8] = out[5] - front_travel
    took = float(np.sum(2 * DS / (out[0, 1:] + out[0, :-1]) * (1 - (out[3, 1:] * curv[1:]))))
    corrections = learn_corrections(f, out, curv, slope) if car.get("hands") else None
    return name, took, bad, out, corrections


# How far off each thing may be before it hurts as much as the others: speed, angle, turning, place, direction.
OFF = np.array([1.5, 0.10, 0.4, 0.4, 0.10])
HANDS, FEET = 0.10, 0.4                     # and how much the wheel (rad) and the pedals may move to put it right
HANDS_LAG, FEET_LAG = 0.05, 0.09            # seconds: AIDriverBrain, the last lines of _physics_process
FINE = 4                                    # steps per sample


def learn_corrections(f, out, curv, slope):
    """What hands and feet do together when the car is not where, or not how, it was practised: linear, for every sample
    of the lap, worked out backwards from the end (time-varying LQR) on the very car that was practised with.
    Rows: wheel and pedal, columns: speed, angle, turning, place, direction, wheel and pedal as they are now."""
    n = out.shape[1]
    X_, U_ = ca.SX.sym("x", 5), ca.SX.sym("u", 3)
    k_, up_ = ca.SX.sym("k"), ca.SX.sym("up")
    dx = f(X_, U_, k_, up_)[0]
    slopes = ca.Function("j", [X_, U_, k_, up_], [ca.jacobian(dx, X_), ca.jacobian(dx, U_)]).map(n)
    a_all, b_all = (np.array(j) for j in slopes(out[:5], out[5:8], ca.DM(curv).T, ca.DM(slope).T))
    q = np.diag(np.concatenate([1 / OFF ** 2, [0, 0]])) * DS / FINE
    r = np.diag([1 / HANDS ** 2, 1 / FEET ** 2]) * DS / FINE
    p, gains = q * 20, np.zeros((n, 2, 7))
    for i in range(n - 1, -1, -1):
        a5, b3 = a_all[:, 5 * i:5 * i + 5], b_all[:, 3 * i:3 * i + 3]
        per_m = 1 / max(out[0, i], 4)
        whole, reach = np.zeros((9, 9)), np.zeros((7, 2))
        whole[:5, :5] = a5
        whole[:5, 5] = b3[:, 0]
        whole[:5, 6] = b3[:, 1] if out[6, i] >= out[7, i] else -b3[:, 2]
        whole[5, 5], whole[6, 6] = -per_m / HANDS_LAG, -per_m / FEET_LAG
        whole[5, 7], whole[6, 8] = per_m / HANDS_LAG, per_m / FEET_LAG
        step = whole * DS / FINE
        e, term = np.eye(9), np.eye(9)
        for j in range(1, 9):
            term = term @ step / j
            e = e + term
        a, b = e[:7, :7], e[:7, 7:]
        for _ in range(FINE):
            gain = np.linalg.solve(r + b.T @ p @ b, b.T @ p @ a)
            p = q + a.T @ p @ (a - b @ gain)
            p = (p + p.T) / 2
        gains[i] = gain
    return gains


def find_mistakes(path):
    """Metres where the car hit something or was far from where it wanted to be; one per bend."""
    rows = list(csv.DictReader(open(path)))
    found = []
    for a, b in zip(rows, rows[1:]):
        at = float(a["m"])
        if at < 60 or (found and at - found[-1] < 60):
            continue
        if float(a["v"]) - float(b["v"]) > 0.9 or abs(float(a["lat"]) - float(a["line"])) > MISTAKE_M:
            found.append(at)
    return found


def main():
    data = json.load(open(sys.argv[1]))
    road = os.path.basename(sys.argv[1])[len("practice_"):-len(".json")]
    os.makedirs(sys.argv[2], exist_ok=True)
    memory = os.path.join(sys.argv[2], "care_%s.json" % road)
    care = json.load(open(memory)) if os.path.exists(memory) else {}
    jobs = []
    for name, car in sorted(data["cars"].items()):
        if not car["whole_car"]:
            continue
        if len(sys.argv) > 3:
            driver, way = name.rsplit("_", 1)
            path = "%s/%s_%s_%s.csv" % (sys.argv[3], driver, road, way)
            fresh = find_mistakes(path) if os.path.exists(path) else []
            if not fresh:
                continue        # nothing to improve
            care[name] = care.get(name, []) + fresh
        jobs.append((name, car, care.get(name, [])))
    json.dump(care, open(memory, "w"))
    with Pool(min(len(jobs), os.cpu_count() or 4) or 1) as pool:
        for name, took, bad, out, corrections in pool.imap_unordered(drive, jobs):
            np.save(os.path.join(sys.argv[2], "%s__%s.npy" % (road, name)), out)
            if corrections is not None:
                # practised wheel and pedal, then the corrections
                np.hstack([out[5][:, None], (out[6] - out[7])[:, None], corrections.reshape(len(corrections), 14)]).astype("<f2").tofile(os.path.join(sys.argv[2], "%s__%s.hands" % (road, name)))
            print("%-10s %-14s %.2f s, biggest angle %.1f deg, %d mistakes in mind%s" % (road, name, took, np.degrees(np.abs(out[1]).max()), len(care.get(name, [])), " (%d parts NOT solved)" % bad if bad else ""), flush=True)


if __name__ == "__main__":
    main()
