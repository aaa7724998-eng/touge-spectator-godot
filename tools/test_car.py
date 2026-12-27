#!/usr/bin/env python3
"""The car of four_wheel.py driven second by second instead of metre by metre: hands and feet go in, the car does what the
physics says, down to standing still, sideways and backwards. The same springs, loads and contact patch.

What only this one can do:
- a brake is friction: it takes what it needs to hold the wheel still, or all it has. A wheel that stands scrapes one spot
- rubber has to be stretched before it pushes (RELAX_*: metres of rolling), also when the car stands: it rocks back on them
- the engine turns by itself while the clutch is down: revs, then let go, and the plates throw them at the rear wheels
- on a slope the car stands as long as the brakes hold it

Needs numpy and numba. m and engine: the "model" and "engine" of a car of four_wheel.py.
"""
import numba as nb
import numpy as np
import four_wheel as fw
import tire

G = 9.81
DT = 0.0005
RELAX_ALONG, RELAX_ACROSS = 0.30, 0.40     # estimates
HAND_BRAKE_N = 5200.0                      # both rear wheels together, at the tread: enough to lock them. An estimate
CLUTCH_RPM = 1300.0                        # below that the left foot is on the clutch, or the engine would stall
CLUTCH_NM = 300.0                          # what the plates carry over while they slip: about twice the engine. An estimate
ENGINE_KGM2 = 2 * fw.ENGINE_KG * (fw.WHEEL_M / (2.02 * 4.55)) ** 2     # the same engine and flywheel as in four_wheel.py, AE86 gears
# The steering wheel turns by itself: the front tires push sideways a little behind the point they are steered around, so they
# swing round to where they are going. Hands hold it, move it or let go. All of these are estimates.
TRAIL_M, TIRE_TRAIL_M = 0.030, 0.030       # by the caster; and by the tire itself, which is gone once the tire slides
STEER_RATIO = 16.0
STEER_KGM2 = 1.6 + 0.060 * STEER_RATIO ** 2      # both front wheels, and the steering wheel through the ratio
STEER_RUB_NM, STEER_DAMP = 2.0 * STEER_RATIO, 40.0
HANDS_NM = 15.0 * STEER_RATIO              # what two hands on the wheel can do
MASTER_WHEEL = 6.0                         # rad/s at the road wheels, 5500 degrees a second at the steering wheel: no limit in practice
LOG_EVERY = 20                             # steps: a row every 10 ms


def numbers(m, engine):
    s = fw.springs(m)
    t = m.get("tire") or dict(cap=0.0, low=1.0, radius=fw.WHEEL_M, tread=1.0)
    keys = [m["mass"], m["cg"], m["wheelbase"], m["front_weight"], m["track_f"], m["track_r"], m["roll"], m["mu"], m["load_sens"],
            m["front_rated"], m["rear_rated"], m["peak"], m["full"], m["kinetic"], m["brake"], m["bias"], m["inertia"], m["lsd"],
            s["straight"], s["k_pitch"], s["c_pitch"], s["i_pitch"], s["k_roll"], s["c_roll"], s["i_roll"], s["arm"],
            s["front_share"], s["centre_f"], s["centre_r"], engine["torque"], engine["idle"], engine["red"], engine["final"], t["cap"], t["low"], t["radius"], t["tread"], m.get("air", 20.0),
            engine.get("shift", 8150.0), engine.get("clutch", CLUTCH_NM)]
    return np.array(keys, dtype=float), np.array(engine["gears"], dtype=float), np.array(engine["curve"], dtype=float)


@nb.njit(cache=True)
def step(z, hands, p, gears, curve, grip_at, up, log, uphill=0.0):
    """One step of DT. z: x y heading, ahead, across, turning, 4 wheels, 4 stretched along, 4 across, nose, its speed, lean, its
    speed, g ahead, g sideways, steer, gas, brake, hand brake, gear, time without drive, time, revs of the engine, clutch pedal,
    clutch slips (1) or holds (0), how fast the wheel is steered, what the front tires do to it, 4 times what the tread lost,
    4 times how warm the skin of the tire is (degrees C), 4 times its body.
    hands: what the driver wants of steer, gas, brake, hand brake, clutch (1: pedal down), and how firmly the
    wheel is held: 0 lets go, 1 holds, 2 is a master (hands and feet are where he wants them, however hard the tires pull at the wheel), less than 0 is the old way, the hands decide and the tires have no say. grip_at: how good the road is under each wheel."""
    (mass, cg, base, fore_w, track_f, track_r, roll, mu, sens, rated_f, rated_r, peak, full, kinetic, brake_n, bias, inertia, lsd,
     straight, k_p, c_p, i_p, k_r, c_r, i_r, arm, front_share, centre_f, centre_r, torque, idle, red, final,
     cap, low, radius, tread, air, shift_at, clutch_nm) = p       # cap 0: the old, made up tire
    a, b, weight = base * (1 - fore_w), base * fore_w, mass * G
    if hands[5] >= 2:
        z[34] = min(max((hands[0] - z[24]) / .005, -MASTER_WHEEL), MASTER_WHEEL)
        z[24] = min(max(z[24] + DT * z[34], -fw.FULL_LOCK), fw.FULL_LOCK)
    elif hands[5] >= 0:
        push = min(max(hands[5] * (2500 * (hands[0] - z[24]) - 220 * z[34]), -HANDS_NM), HANDS_NM) + z[35] - STEER_DAMP * z[34]
        moved = z[34] + DT * push / STEER_KGM2
        rubs = DT * STEER_RUB_NM / STEER_KGM2
        z[34] = 0.0 if abs(moved) <= rubs else moved - np.sign(moved) * rubs
        z[24] += DT * z[34]
        if abs(z[24]) > fw.FULL_LOCK:
            z[24], z[34] = np.sign(z[24]) * fw.FULL_LOCK, 0.0
    for j, on, off in ((24, fw.WHEEL_RATE, fw.WHEEL_RATE), (25, 1 / .15, 1 / .10), (26, 1 / .12, 1 / .10), (27, 1 / .10, 1 / .10)):
        if j == 24 and hands[5] >= 0:
            continue
        quick = 5.0 if hands[5] >= 2 else 1.0
        z[j] += min(max(hands[j - 24] - z[j], -off * DT * quick), on * DT * quick)
    z[32] += min(max(hands[4] - z[32], -DT / .04), DT / .06)      # a kick: the foot slips off the pedal
    psi, vx, vy, r = z[2], z[3], z[4], z[5]
    steer, gas, brake, hand = z[24], z[25], z[26], z[27]

    # weight: part of it goes through the arms at once, the rest has to press the springs
    nod, on_p = -z[22] * weight * cg, k_p * z[18] + c_p * z[19]
    front = weight * fore_w + (nod * straight + on_p) / base
    on_r = k_r * z[20] + c_r * z[21]
    # the engine
    gear = int(z[28])
    per_mps = 60 / (2 * np.pi * radius) * gears[gear] * final
    engine_kg = ENGINE_KGM2 / 2 * (gears[1] * final / radius) ** 2
    rpm = (z[8] + z[9]) / 2 * per_mps
    if rpm > shift_at and gear < len(gears) - 1 and gas > .3 and z[29] <= 0 and z[33] == 0:
        z[28], z[29] = gear + 1, .2
    z[29] -= DT
    in_gear = z[29] <= 0 and not (rpm < CLUTCH_RPM and gas < .05)
    engine = 0.0
    if z[32] > .02 and z[33] == 0:
        z[33], z[31] = 1.0, max(rpm, idle)
    if z[33] > 0:               # plates slip: the engine for itself, the wheels get what the plates carry
        turns, in_gear = z[31], False
        own = np.interp(min(max((turns - idle) / (red - idle), .15), 1.05), curve[0], curve[1]) * (1 - np.tanh((turns - red) / 150)) / 2
        ratio = per_mps * 2 * np.pi / 60         # rad/s of the engine for a m/s at the wheels
        own = gas * own * torque - (1 - gas) * fw.ENGINE_BRAKE_G * weight / ratio
        gap = turns - rpm
        carried = clutch_nm * (1 - z[32]) * np.sign(gap)
        z[31] = max(turns + DT * (own - carried) / ENGINE_KGM2 * 30 / np.pi, idle)
        engine = carried * .90 * ratio
        if z[32] < .02 and (z[31] - rpm) * gap <= 0 or z[32] < .02 and abs(gap) < 30:
            z[33] = 0.0
    if in_gear:
        full_gas = np.interp(min(max((rpm - idle) / (red - idle), .15), 1.05), curve[0], curve[1]) * (1 - np.tanh((rpm - red) / 150)) / 2
        engine = gas * full_gas * torque * .90 * per_mps * 2 * np.pi / 60 - (1 - gas) * fw.ENGINE_BRAKE_G * weight
    over = np.tanh((z[9] - z[8]) / fw.LSD_BITES_MPS) * (fw.LSD_PRELOAD_N + lsd * np.sqrt(engine * engine + 1e4)) / 2

    fx, fy, spin, push_x, push_y, z[35] = 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    for i in range(4):
        fore, right = i < 2, 1 if i % 2 else -1
        wide = track_f if fore else track_r
        load = front if fore else weight - front
        held_up = front_share if fore else 1 - front_share
        rolled = (on_r * held_up + z[23] * weight * (centre_f * fore_w if fore else centre_r * (1 - fore_w))) / wide
        most = max(load * .49, 1.0)
        load = max(load / 2 - right * most * np.tanh(rolled / most), 10.0)
        best = peak
        if cap > 0:
            grip = tire.grip(load, cap, mu, z[40 + i]) * grip_at[i]
            best = tire.STEEP * grip / tire.stiff(load, cap, low, z[40 + i])       # the slide at which it holds best
        else:
            grip = load * mu * grip_at[i] * (1 - sens * (load / (rated_f if fore else rated_r) - 1))
        c, d = (np.cos(steer), np.sin(steer)) if fore else (1.0, 0.0)
        hx, hy = vx - r * right * wide / 2, vy + (a if fore else -b) * r
        along, across = hx * c + hy * d, hy * c - hx * d
        # how the tread slides over the road, and how far the rubber is stretched by it
        sx, sy = z[6 + i] - along, -across
        sliding, going = np.sqrt(sx * sx + sy * sy), np.sqrt(along * along + across * across)
        z[10 + i] += DT * (sx - going * z[10 + i]) / RELAX_ALONG
        z[14 + i] += DT * (sy - going * z[14 + i]) / RELAX_ACROSS
        far = np.sqrt(z[10 + i] ** 2 + z[14 + i] ** 2)
        limit = best + (1 - best) * min(sliding / 1.5, 1.0) + max(sliding / 1.5 - 1, 0.0)     # standing rubber cannot be stretched past its grip
        if far > limit:
            z[10 + i] *= limit / far
            z[14 + i] *= limit / far
        if cap > 0:
            s = z[10 + i] / best * tire.ALONG
        else:
            s = z[10 + i] / peak
            s *= 1 + .4 / (1 + (s / .8) ** 4)
        t = z[14 + i] / best
        rub = np.sqrt(s * s + t * t + 1e-8)
        if cap > 0:
            share = tire.share(rub)
        else:
            u = min(max((rub - 1) / (full - 1), 0.0), 1.0)
            share = 1 - (1 - min(rub, 1.0)) ** 2 - (1 - kinetic) * u * u * (3 - 2 * u)
        tx, ty = grip * share * s / rub, grip * share * t / rub
        soft = 1250 * max(0.0, 1 - going / .6)          # rubber eats a little of the rocking
        tx, ty = tx + soft * sx, ty + soft * sy
        whole = np.sqrt(tx * tx + ty * ty)
        if whole > grip:
            tx, ty = tx * grip / whole, ty * grip / whole
        rubbed = np.sqrt(tx * tx + ty * ty) * sliding
        z[36 + i] += DT * rubbed      # what the tread loses, J. Only counted: the grip does not know of it yet
        if cap > 0:
            z[40 + i], z[44 + i] = tire.warm(z[40 + i], z[44 + i], rubbed, load * abs(z[6 + i]), air, tread, DT)
        # the wheel: what the engine and the road do to it, then the brake holds against that
        kg = fw.WHEEL_KG
        works = 0.0
        if not fore:
            works = engine / 2 + (over if i == 2 else -over)
            if in_gear:
                kg += engine_kg * (gears[gear] / gears[1]) ** 2
        free = z[6 + i] + DT * (works - tx) / kg
        hold = brake * brake_n * (bias if fore else 1 - bias) / 2 + (0.0 if fore else hand * HAND_BRAKE_N / 2)
        most = DT * hold / kg
        z[6 + i] = 0.0 if abs(free) <= most else free - np.sign(free) * most
        if fore:
            z[35] -= ty * (TRAIL_M + TIRE_TRAIL_M * max(1 - rub, 0.0))
        px, py = tx * c - ty * d, tx * d + ty * c
        push_x, push_y = push_x + px, push_y + py
        spin += (a if fore else -b) * py - right * wide / 2 * px
        log[12 + i], log[16 + i], log[20 + i] = load, rub, z[6 + i]
    speed = np.sqrt(vx * vx + vy * vy)
    rolls = (fw.ROLLING_G * weight * min(speed / .1, 1.0) + .42 * speed * speed) / max(speed, .1)
    # up: how steep the road climbs along the heading uphill
    fx, fy = push_x - rolls * vx - weight * up * np.cos(psi - uphill), push_y - rolls * vy + weight * up * np.sin(psi - uphill)
    z[22] += (push_x / weight - z[22]) * DT / .01
    z[23] += (push_y / weight - z[23]) * DT / .01
    turn = spin / (inertia * mass)
    z[19] += DT * (-z[22] * weight * cg * (1 - straight) - on_p) / i_p
    z[21] += DT * ((z[23] + z[20]) * weight * arm - on_r) / i_r
    z[18] += DT * z[19]
    z[20] += DT * z[21]
    z[3] += DT * (fx / mass + vy * r)
    z[4] += DT * (fy / mass - vx * r)
    z[5] += DT * turn
    z[0] += DT * (vx * np.cos(psi) - vy * np.sin(psi))
    z[1] += DT * (vx * np.sin(psi) + vy * np.cos(psi))
    z[2] += DT * r
    z[30] += DT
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
        self.z = np.zeros(48)
        self.z[3] = self.z[6:10] = kmh / 3.6
        self.z[28] = gear - 1
        self.z[40:48] = tire.WARM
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


class Foot:
    """A good driver's brake foot. Knows about how hard (0.95: with the brakes of an AE86, 0.91 g) the car can be braked while it corners this hard, goes there at once,
    then feels the front tires and gives or takes a little. No computer in the car, and the foot moves no faster than a foot."""

    def __init__(self, full=0.95, knows=0.95, corner_g=0.95, on_s=0.25):
        self.full, self.knows, self.corner_g, self.on_s = full, knows, corner_g, on_s
        self.at, self.more = 0.0, 0.0

    def press(self, car):
        busy = min(abs(car.z[23]) / self.corner_g, 1.0)
        # the front axle is felt through the wheel and the seat as one thing, mostly the tire that carries the weight
        front = car.row[12:14]
        use = float(front @ np.minimum(car.row[16:18], 1.5) / max(front.sum(), 1.0))
        if self.at > 0.3 * self.knows * np.sqrt(1 - busy * busy):
            self.more += DT * float(np.clip(2.0 * (self.full - use), -2.5, 0.35))
            self.more = min(max(self.more, -0.5), 0.3)
        want = max(self.knows * np.sqrt(1 - busy * busy) + self.more, 0.0)
        self.at = min(self.at + DT / self.on_s, want, 1.0)
        return self.at
