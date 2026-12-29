#!/usr/bin/env python3
"""The car, driven second by second: hands and feet go in, the car does what the physics says, down to standing still, sideways
and backwards. best_lap.py has the same springs, loads and contact patch, metre by metre.

What only this one can do:
- a brake is friction: it takes what it needs to hold the wheel still, or all it has. A wheel that stands scrapes one spot
- rubber has to be stretched before it pushes (RELAX_*: metres of rolling), also when the car stands: it rocks back on them
- the engine turns by itself while the clutch is down: revs, then let go, and the plates throw them at the rear wheels
- on a slope the car stands as long as the brakes hold it

Needs numpy and numba. m and engine: see car.py.
"""
import numba as nb
import numpy as np

import body
import tire
import wear

G = 9.81
DT = 0.0005
RELAX_ALONG, RELAX_ACROSS = 0.30, 0.40     # estimates
HAND_BRAKE_N = 5200.0                      # both rear wheels together, at the tread: enough to lock them. An estimate
CLUTCH_RPM = 1300.0                        # below that the left foot is on the clutch, or the engine would stall
CLUTCH_NM = 300.0                          # what the plates carry over while they slip: about twice the engine. An estimate
ENGINE_KGM2 = 2 * body.ENGINE_KG * (body.WHEEL_M / (2.02 * 4.55)) ** 2     # engine and flywheel, AE86 gears
# The steering wheel turns by itself: the front tires push sideways a little behind the point they are steered around, so they
# swing round to where they are going. Hands hold it, move it or let go. All of these are estimates.
TRAIL_M, TIRE_TRAIL_M = 0.030, 0.030       # by the caster; and by the tire itself, which is gone once the tire slides
STEER_RATIO = 16.0
STEER_KGM2 = 1.6 + 0.060 * STEER_RATIO ** 2      # both front wheels, and the steering wheel through the ratio
STEER_RUB_NM, STEER_DAMP = 2.0 * STEER_RATIO, 40.0
HANDS_NM = 15.0 * STEER_RATIO              # what two hands on the wheel can do
MASTER_WHEEL = 6.0                         # rad/s at the road wheels, 5500 degrees a second at the steering wheel: no limit in practice
# Only a car that has them (gtr.py): a clutch between the gearbox and the front wheels, and turbos. For all others nothing changes.
FRONT_BITES_MPS = 0.8                      # how much faster than the front the rear has to turn for the plates to carry all they are pressed for
FRONT_SLIP, FRONT_S = 0.08, 0.12           # rear wheels this much too fast: pressed three quarters; and how long the oil takes, s
FRONT_SIDE = 1.5                           # in a bend less: at 1 g sideways 1 / (1 + this)
SPOOL_S, SPOOL_RPM, SPOOL_DOWN_S = 0.35, 4500.0, 0.8     # the turbos: how long they take at so many revs (longer below), and to run down
MIDDLE_BITES_MPS = 1.0                     # a car whose front wheels are always driven: how soon the plates between the axles carry over. An estimate
FRONT_AXLE, BOOST, DISC, NZ = 48, 49, 50, 54   # where in z: Nm the front clutch is pressed for, share of the boost, degrees of the four brake discs
LOG_EVERY = 20                             # steps: a row every 10 ms


def numbers(m, engine):
    s = body.springs(m)
    t = m["tire"]
    keys = [m["mass"], m["cg"], m["wheelbase"], m["front_weight"], m["track_f"], m["track_r"], m["roll"], m["mu"],
            m["brake"], m["bias"], m["inertia"], m["lsd"],
            s["straight"], s["k_pitch"], s["c_pitch"], s["i_pitch"], s["k_roll"], s["c_roll"], s["i_roll"], s["arm"],
            s["front_share"], s["centre_f"], s["centre_r"], engine["torque"], engine["idle"], engine["red"], engine["final"], t["cap"], t["low"], t["radius"], t["tread"], m.get("air", 20.0),
            engine.get("shift", 8150.0), engine.get("clutch", CLUTCH_NM), m.get("drag", .42), engine.get("kgm2", ENGINE_KGM2),
            m.get("front_nm", 0.0), engine.get("blown_from", 0.0), *m.get("box", (2.0, 2.1, .8)), *m.get("hands", (1.128, 7000., 7800., 7000., .10, 0.)), *m.get('wears', (0., 0., 0., 1., 1.)), m.get('driven_front', 0.0), m.get('centre_n', 0.0)]
    return np.array(keys, dtype=float), np.array(engine["gears"], dtype=float), np.array(engine["curve"], dtype=float)


@nb.njit(cache=True)
def driven(z, to_fore):
    """How fast the wheels turn that hang on the engine"""
    behind = (z[8] + z[9]) / 2
    return behind if to_fore == 0 else to_fore * (z[6] + z[7]) / 2 + (1 - to_fore) * behind


@nb.njit(cache=True)
def step(z, hands, p, gears, curve, grip_at, up, log, uphill=0.0, dt=DT):
    """One step of dt. z: x y heading, ahead, across, turning, 4 wheels, 4 stretched along, 4 across, nose, its speed, lean, its
    speed, g ahead, g sideways, steer, gas, brake, hand brake, gear, time without drive, time, revs of the engine, clutch pedal,
    clutch slips (1) or holds (0), how fast the wheel is steered, what the front tires do to it, 4 times what the tread lost,
    4 times how warm the skin of the tire is (degrees C), 4 times its body.
    hands: what the driver wants of steer, gas, brake, hand brake, clutch (1: pedal down), and how firmly the
    wheel is held: 0 lets go, 1 holds, 2 is a master (hands and feet are where he wants them, however hard the tires pull at the wheel), less than 0 is the old way, the hands decide and the tires have no say. grip_at: how good the road is under each wheel."""
    (mass, cg, base, fore_w, track_f, track_r, roll, mu, brake_n, bias, inertia, lsd,
     straight, k_p, c_p, i_p, k_r, c_r, i_r, arm, front_share, centre_f, centre_r, torque, idle, red, final,
     cap, low, radius, tread, air, shift_at, clutch_nm, drag, engine_kgm2, front_nm, blown_from) = p[:38]
    tread_share, disc_f, disc_r, cools_f, cools_r = p[47:52]        # wear.py; 0: nothing wears
    to_fore, centre_n = p[52], p[53]           # share of the engine that goes straight to the front wheels, and what the middle differential carries over, N
    a, b, weight = base * (1 - fore_w), base * fore_w, mass * G
    if hands[5] >= 2:
        z[34] = min(max((hands[0] - z[24]) / .005, -MASTER_WHEEL), MASTER_WHEEL)
        z[24] = min(max(z[24] + dt * z[34], -body.FULL_LOCK), body.FULL_LOCK)
    elif hands[5] >= 0:
        push = min(max(hands[5] * (2500 * (hands[0] - z[24]) - 220 * z[34]), -HANDS_NM), HANDS_NM) + z[35] - STEER_DAMP * z[34]
        moved = z[34] + dt * push / STEER_KGM2
        rubs = dt * STEER_RUB_NM / STEER_KGM2
        z[34] = 0.0 if abs(moved) <= rubs else moved - np.sign(moved) * rubs
        z[24] += dt * z[34]
        if abs(z[24]) > body.FULL_LOCK:
            z[24], z[34] = np.sign(z[24]) * body.FULL_LOCK, 0.0
    for j, on, off in ((24, body.WHEEL_RATE, body.WHEEL_RATE), (25, 1 / .15, 1 / .10), (26, 1 / .12, 1 / .10), (27, 1 / .10, 1 / .10)):
        if j == 24 and hands[5] >= 0:
            continue
        quick = 5.0 if hands[5] >= 2 else 1.0
        z[j] += min(max(hands[j - 24] - z[j], -off * dt * quick), on * dt * quick)
    z[32] += min(max(hands[4] - z[32], -dt / .04), dt / .06)      # a kick: the foot slips off the pedal
    psi, vx, vy, r = z[2], z[3], z[4], z[5]
    steer, gas, brake, hand = z[24], z[25], z[26], z[27]

    # weight: part of it goes through the arms at once, the rest has to press the springs
    nod, on_p = -z[22] * weight * cg, k_p * z[18] + c_p * z[19]
    front = weight * fore_w + (nod * straight + on_p) / base
    on_r = k_r * z[20] + c_r * z[21]
    # the engine
    gear = int(z[28])
    per_mps = 60 / (2 * np.pi * radius) * gears[gear] * final
    engine_kg = engine_kgm2 / 2 * (gears[1] * final / radius) ** 2
    rpm = driven(z, to_fore) * per_mps
    if rpm > shift_at and gear < len(gears) - 1 and gas > .3 and z[29] <= 0 and z[33] == 0:
        z[28], z[29] = gear + 1, .2
    z[29] -= dt
    in_gear = z[29] <= 0 and not (rpm < CLUTCH_RPM and gas < .05)
    engine = 0.0
    if z[32] > .02 and z[33] == 0:
        z[33], z[31] = 1.0, max(rpm, idle)
    if z[33] > 0:               # plates slip: the engine for itself, the wheels get what the plates carry
        turns, in_gear = z[31], False
        own = np.interp(min(max((turns - idle) / (red - idle), .15), 1.05), curve[0], curve[1])
        if blown_from > 0:
            own = min(own, blown_from) + z[BOOST] * max(own - blown_from, 0.0)
        own = own * (1 - np.tanh((turns - red) / 150)) / 2
        ratio = per_mps * 2 * np.pi / 60         # rad/s of the engine for a m/s at the wheels
        own = gas * own * torque - (1 - gas) * body.ENGINE_BRAKE_G * weight / ratio
        gap = turns - rpm
        carried = clutch_nm * (1 - z[32]) * np.sign(gap)
        z[31] = max(turns + dt * (own - carried) / engine_kgm2 * 30 / np.pi, idle)
        engine = carried * .90 * ratio
        if z[32] < .02 and (z[31] - rpm) * gap <= 0 or z[32] < .02 and abs(gap) < 30:
            z[33] = 0.0
    if in_gear:
        full_gas = np.interp(min(max((rpm - idle) / (red - idle), .15), 1.05), curve[0], curve[1])
        if blown_from > 0:              # without the turbos it has this much, the rest comes with the boost
            full_gas = min(full_gas, blown_from) + z[BOOST] * max(full_gas - blown_from, 0.0)
        full_gas = full_gas * (1 - np.tanh((rpm - red) / 150)) / 2
        engine = gas * full_gas * torque * .90 * per_mps * 2 * np.pi / 60 - (1 - gas) * body.ENGINE_BRAKE_G * weight
    if blown_from > 0:
        turns = max(z[31] if z[33] > 0 else rpm, idle)
        z[BOOST] += dt * (gas - z[BOOST]) / (SPOOL_S * (SPOOL_RPM / turns) ** 1.5 if gas > z[BOOST] else SPOOL_DOWN_S)
    to_front = 0.0
    if front_nm > 0:                    # it feels the rear wheels run away from the front ones, and presses the plates
        away = (z[8] + z[9] - z[6] - z[7]) / 2
        slips = away / max(vx, 3.0)
        slips = (slips + np.sqrt(slips * slips + 1e-4)) / 2
        z[FRONT_AXLE] += dt * (front_nm * np.tanh(slips / FRONT_SLIP) / (1 + FRONT_SIDE * z[23] ** 2) - z[FRONT_AXLE]) / FRONT_S
        to_front = z[FRONT_AXLE] * final / radius * np.tanh(away / FRONT_BITES_MPS)
        engine -= to_front
    over_f = 0.0
    if to_fore > 0:                     # front wheels that are always driven: a middle differential with plates in oil, or no driven rear wheels at all
        give = to_fore * engine + centre_n * np.tanh((z[8] + z[9] - z[6] - z[7]) / 2 / MIDDLE_BITES_MPS) * (to_fore < 1)
        to_front += give
        engine -= give
        if to_fore == 1:
            over_f = np.tanh((z[7] - z[6]) / body.LSD_BITES_MPS) * (body.LSD_PRELOAD_N + lsd * np.sqrt(to_front * to_front + 1e4)) / 2
    over = np.tanh((z[9] - z[8]) / body.LSD_BITES_MPS) * (body.LSD_PRELOAD_N + lsd * np.sqrt(engine * engine + 1e4)) / 2
    if to_fore == 1:
        over = 0.0

    fx, fy, spin, push_x, push_y, z[35] = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    for i in range(4):
        fore, right = i < 2, 1 if i % 2 else -1
        wide = track_f if fore else track_r
        load = front if fore else weight - front
        held_up = front_share if fore else 1 - front_share
        rolled = (on_r * held_up + z[23] * weight * (centre_f * fore_w if fore else centre_r * (1 - fore_w))) / wide
        most = max(load * .49, 1.0)
        load = max(load / 2 - right * most * np.tanh(rolled / most), 10.0)
        grip = tire.grip(load, cap, mu, z[40 + i]) * grip_at[i]
        if tread_share > 0:
            grip *= wear.left(z[36 + i], tread, tread_share)
        best = tire.STEEP * grip / tire.stiff(load, cap, low, z[40 + i])       # the slide at which it holds best
        c, d = (np.cos(steer), np.sin(steer)) if fore else (1.0, 0.0)
        hx, hy = vx - r * right * wide / 2, vy + (a if fore else -b) * r
        along, across = hx * c + hy * d, hy * c - hx * d
        # how the tread slides over the road, and how far the rubber is stretched by it
        sx, sy = z[6 + i] - along, -across
        sliding, going = np.sqrt(sx * sx + sy * sy), np.sqrt(along * along + across * across)
        z[10 + i] += dt * (sx - going * z[10 + i]) / RELAX_ALONG
        z[14 + i] += dt * (sy - going * z[14 + i]) / RELAX_ACROSS
        far = np.sqrt(z[10 + i] ** 2 + z[14 + i] ** 2)
        limit = best + (1 - best) * min(sliding / 1.5, 1.0) + max(sliding / 1.5 - 1, 0.0)     # standing rubber cannot be stretched past its grip
        if far > limit:
            z[10 + i] *= limit / far
            z[14 + i] *= limit / far
        s = z[10 + i] / best * tire.ALONG
        t = z[14 + i] / best
        rub = np.sqrt(s * s + t * t + 1e-8)
        share = tire.share(rub)
        tx, ty = grip * share * s / rub, grip * share * t / rub
        soft = 1250 * max(0.0, 1 - going / .6)          # rubber eats a little of the rocking
        tx, ty = tx + soft * sx, ty + soft * sy
        whole = np.sqrt(tx * tx + ty * ty)
        if whole > grip:
            tx, ty = tx * grip / whole, ty * grip / whole
        rubbed = np.sqrt(tx * tx + ty * ty) * sliding
        z[36 + i] += dt * rubbed      # what the tread loses, J. Only counted: the grip does not know of it yet
        z[40 + i], z[44 + i] = tire.warm(z[40 + i], z[44 + i], rubbed, load * abs(z[6 + i]), air, tread, dt)
        # the wheel: what the engine and the road do to it, then the brake holds against that
        kg = body.WHEEL_KG
        works = 0.0
        if fore:
            works = to_front / 2 + (over_f if i == 0 else -over_f)        # an open differential, but for a car driven by the front wheels alone
            if in_gear and to_fore > 0:
                kg += to_fore * engine_kg * (gears[gear] / gears[1]) ** 2
        else:
            works = engine / 2 + (over if i == 2 else -over)
            if in_gear:
                kg += (1 - to_fore) * engine_kg * (gears[gear] / gears[1]) ** 2
        free = z[6 + i] + dt * (works - tx) / kg
        hold = brake * brake_n * (bias if fore else 1 - bias) / 2 + (0.0 if fore else hand * HAND_BRAKE_N / 2)
        if disc_f > 0:
            hold *= wear.bites(z[DISC + i])
        most = dt * hold / kg
        z[6 + i] = 0.0 if abs(free) <= most else free - np.sign(free) * most
        if disc_f > 0:                      # a wheel that stands warms nothing
            z[DISC + i] = wear.disc(z[DISC + i], min(abs(free) * kg / dt, hold) * abs(z[6 + i]), np.sqrt(vx * vx + vy * vy), disc_f if fore else disc_r, cools_f if fore else cools_r, dt)
        if fore:
            z[35] -= ty * (TRAIL_M + TIRE_TRAIL_M * max(1 - rub, 0.0))
        px, py = tx * c - ty * d, tx * d + ty * c
        push_x, push_y = push_x + px, push_y + py
        spin += (a if fore else -b) * py - right * wide / 2 * px
        log[12 + i], log[16 + i], log[20 + i] = load, rub, z[6 + i]
    speed = np.sqrt(vx * vx + vy * vy)
    rolls = (body.ROLLING_G * weight * min(speed / .1, 1.0) + drag * speed * speed) / max(speed, .1)
    # up: how steep the road climbs along the heading uphill
    fx, fy = push_x - rolls * vx - weight * up * np.cos(psi - uphill), push_y - rolls * vy + weight * up * np.sin(psi - uphill)
    z[22] += (push_x / weight - z[22]) * dt / .01
    z[23] += (push_y / weight - z[23]) * dt / .01
    turn = spin / (inertia * mass)
    z[19] += dt * (-z[22] * weight * cg * (1 - straight) - on_p) / i_p
    z[21] += dt * ((z[23] + z[20]) * weight * arm - on_r) / i_r
    z[18] += dt * z[19]
    z[20] += dt * z[21]
    z[3] += dt * (fx / mass + vy * r)
    z[4] += dt * (fy / mass - vx * r)
    z[5] += dt * turn
    z[0] += dt * (vx * np.cos(psi) - vy * np.sin(psi))
    z[1] += dt * (vx * np.sin(psi) + vy * np.cos(psi))
    z[2] += dt * r
    z[30] += dt
    log[0], log[1], log[2], log[3], log[4] = z[30], z[0], z[1], z[2], speed * 3.6
    if speed > 1.0:         # which way a car that hardly moves slides says nothing
        log[5] = np.arctan2(vy, vx)
    log[6], log[7], log[8], log[9], log[10], log[11] = r, steer, gas, max(brake, hand), z[22], z[23]
    log[30] = hands[5]
    log[28], log[29] = z[31] if z[33] > 0 else rpm, z[32]
    log[24], log[25], log[26], log[27] = z[28] + 1, z[18], z[20], hand


class Car:
    def __init__(self, m, engine, kmh, gear=2, up=0.0):
        self.m, self.p, self.up = m, numbers(m, engine), up
        self.z = np.zeros(NZ)
        self.z[3] = self.z[6:10] = kmh / 3.6
        self.z[28] = gear - 1
        self.z[40:48] = tire.WARM
        self.z[DISC:DISC + 4] = wear.AIR
        self.grip_at = np.ones(4)
        self.row, self.log, self.n = np.zeros(31), [], 0

    t = property(lambda s: s.z[30])
    v = property(lambda s: float(np.hypot(s.z[3], s.z[4])))
    turning = property(lambda s: s.z[5])
    steer = property(lambda s: s.z[24])
    slip = property(lambda s: float(np.arctan2(s.z[4], s.z[3])) if s.v > .3 else 0.0)

    def step(self, steer, gas, brake, hand=0.0, clutch=0.0, hold=-1.0):
        step(self.z, np.array([steer, gas, brake, hand, clutch, hold], dtype=float), *self.p, self.grip_at, self.up, self.row)
        if self.n % LOG_EVERY == 0:
            self.log.append(self.row.copy())
        self.n += 1
