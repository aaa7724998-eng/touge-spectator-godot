"""The fastest way down a road, third link. The clock is the only judge: the approved tire and car (tire.py, car.py), the same
forces as test_car.py, written for a solver that moves every metre of the lap at once until none of them can be quicker.

Nobody is told a line, an angle or a style, hands and feet are as quick as they like, any gear, any pedal together with any other,
and the hand brake. What is left are walls and physics:
- the car may touch the barriers but not push into them
- a shift up takes SHIFT_S without drive; the wheels start at the speed of the road
- the tires warm up, skin and body
What it does not have: rubber that needs a third of a metre to stretch (the grid is 1 or 2 m), and clutch kicks."""
import casadi as ca
import numpy as np

import body
import test_car as tc
import tire

G = 9.81
CLEAR = 0.0
SHIFT_S = 0.20
BESIDE = 0.10           # m between the car and the middle of the road when it keeps to its half
NX, NU = 17, 10         # speed angle turning place direction | nose its-speed lean its-speed | 4 skins 4 bodies (degrees / 40)
                        # steer gas brake hand | 4 wheels, how much faster than the car | g ahead, g sideways


def more(m, e):
    """states on top of NX: the boost, how hard the front clutch is pressed (of the most)"""
    return 2 if m.get("front_nm") and e.get("blown_from") else 0


def model(m, e, feels=False):
    """state, hands, curvature, slope, ratio of the gear, clutch (1 drives) -> change per second, metres of road per second, how much
    faster the wheels want to turn (m/s2), what the g should be, how full each tire is, W rubbed away by each"""
    s, t = body.springs(m), m["tire"]
    mass, wheelbase, weight = m["mass"], m["wheelbase"], m["mass"] * G
    a, b = wheelbase * (1 - m["front_weight"]), wheelbase * m["front_weight"]
    X, U, k, up, ratio, clutch = ca.SX.sym("x", NX + more(m, e)), ca.SX.sym("u", NU), ca.SX.sym("k"), ca.SX.sym("up"), ca.SX.sym("g"), ca.SX.sym("c")
    slip = ca.SX.sym("slip")        # feels: one more input, the grip of the road here against a normal one
    v, be, r, lat, xi, nose, nose_v, lean, lean_v = (X[i] for i in range(9))
    skin, core = X[9:13] * 40, X[13:17] * 40
    steer, gas, brake, hand = (U[i] for i in range(4))
    gx, gy = U[8], U[9]
    vx, vy = v * ca.cos(be), v * ca.sin(be)
    # weight
    nod, on_p = -gx * weight * m["cg"], s["k_pitch"] * nose + s["c_pitch"] * nose_v
    front = weight * m["front_weight"] + (nod * s["straight"] + on_p) / wheelbase
    on_r = s["k_roll"] * lean + s["c_roll"] * lean_v
    # engine
    per = ratio * e["final"] / t["radius"]                  # rad/s of the engine for a m/s
    rpm = v * (1 + (U[6] + U[7]) / 2) * per * 30 / np.pi
    x_ = np.linspace(.15, 1.05, 60)
    many = 11 if more(m, e) else 7
    curve = np.polyfit(x_, np.interp(x_, *e["curve"]), many)
    x = ca.fmin(ca.fmax((rpm - e["idle"]) / (e["red"] - e["idle"]), .15), 1.05)
    full = sum(c * x ** (many - i) for i, c in enumerate(curve))
    extra = []
    if more(m, e):
        own, both = e["blown_from"] / e["torque"], full
        over_ = (both - own + ca.sqrt((both - own) ** 2 + 1e-4)) / 2       # what only the turbos give
        full = both - over_ * (1 - X[NX])
        hungry = ca.fmax(rpm, e["idle"])
        up_ = (1 + ca.tanh((gas - X[NX]) / .05)) / 2
        extra.append((gas - X[NX]) * (up_ * (hungry / tc.SPOOL_RPM) ** 1.5 / tc.SPOOL_S + (1 - up_) / tc.SPOOL_DOWN_S))
    full = full * (1 - ca.tanh((rpm - e["red"]) / 150)) / 2 * e["torque"] * .90 * per
    engine = clutch * (gas * full - (1 - gas) * body.ENGINE_BRAKE_G * weight)
    to_front = 0
    if more(m, e):
        away = v * (U[6] + U[7] - U[4] - U[5]) / 2
        slips = away / ca.fmax(vx, 3)
        slips = (slips + ca.sqrt(slips * slips + 1e-4)) / 2
        extra.append((ca.tanh(slips / tc.FRONT_SLIP) / (1 + tc.FRONT_SIDE * gy ** 2) - X[NX + 1]) / tc.FRONT_S)
        to_front = X[NX + 1] * m["front_nm"] * e["final"] / t["radius"] * ca.tanh(away / tc.FRONT_BITES_MPS)
        engine = engine - to_front
    engine_kg = e.get("kgm2", tc.ENGINE_KGM2) / 2 * per ** 2
    wheel = [v * (1 + U[4 + i]) for i in range(4)]
    over = ca.tanh((wheel[3] - wheel[2]) / body.LSD_BITES_MPS) * (body.LSD_PRELOAD_N + m["lsd"] * ca.sqrt(engine * engine + 1e4)) / 2
    fx, fy, spin, faster, fills, rubbed, heat, warm = 0, 0, 0, [], [], [], [], []
    for i in range(4):
        fore, right = i < 2, 1 if i % 2 else -1
        wide = m["track_f"] if fore else m["track_r"]
        load = front if fore else weight - front
        held = s["front_share"] if fore else 1 - s["front_share"]
        rolled = (on_r * held + gy * weight * (s["centre_f"] * m["front_weight"] if fore else s["centre_r"] * (1 - m["front_weight"]))) / wide
        most = load * .49
        load = load / 2 - right * most * ca.tanh(rolled / most)
        hot = 36 + 2 * ca.log1p(ca.exp((skin[i] - 36) / 2))         # below 36 degrees nothing changes, without a corner
        grip = load * m["mu"] * (slip if feels else 1) * (1 - tire.SENS * (load / t["cap"] - tire.LOAD_REF)) * (1 - tire.GRIP_HEAT * (hot - tire.WARM))
        best = tire.STEEP * grip * (1 + tire.SOFT_HEAT * (hot - tire.WARM)) / tire.stiff_ca(load, t["cap"], t["low"])
        c, d = (ca.cos(steer), ca.sin(steer)) if fore else (1, 0)
        hx, hy = vx - r * right * wide / 2, vy + (a if fore else -b) * r
        along, across = hx * c + hy * d, hy * c - hx * d
        going, sx, sy = ca.sqrt(along ** 2 + across ** 2 + 1e-2), wheel[i] - along, -across
        q, p = sx / going / best * tire.ALONG, sy / going / best
        rub = ca.sqrt(q * q + p * p + 1e-6)
        hold = grip * tire.share_ca(rub) / rub
        tx, ty = hold * q, hold * p
        stops = (brake * m["brake"] * (m["bias"] if fore else 1 - m["bias"]) / 2 + (0 if fore else hand * tc.HAND_BRAKE_N / 2)) * ca.tanh(wheel[i] / .3)
        works = (to_front / 2 if fore else engine / 2 + (over if i == 2 else -over)) - stops
        faster.append((works - tx) / (body.WHEEL_KG + (0 if fore else clutch * engine_kg)))
        px, py = tx * c - ty * d, tx * d + ty * c
        fx, fy, spin = fx + px, fy + py, spin + (a if fore else -b) * py - right * wide / 2 * px
        lost = ca.sqrt(tx * tx + ty * ty + 1) * ca.sqrt(sx * sx + sy * sy + 1e-4)
        inward = tire.INWARD_W * (skin[i] - core[i])
        warm.append((tire.INTO * lost / t["tread"] - inward - tire.COOL_W * (skin[i] - m["air"])) / tire.SKIN_J / 40)
        heat.append((tire.ROLLING * load * wheel[i] / t["tread"] + inward) / tire.BODY_J / 40)
        fills.append(rub)
        rubbed.append(lost)
    g_is = ca.vertcat(fx, fy) / weight
    holds = body.ROLLING_G * weight + m.get("drag", .42) * v * v
    ax = (fx - holds * ca.cos(be) - weight * up * ca.cos(xi)) / mass
    ay = (fy - holds * ca.sin(be) + weight * up * ca.sin(xi)) / mass
    dx = ca.vertcat(ax * ca.cos(be) + ay * ca.sin(be), (ay * ca.cos(be) - ax * ca.sin(be)) / v - r, spin / (m["inertia"] * mass),
                    v * ca.sin(xi + be), 0, nose_v, (-gx * weight * m["cg"] * (1 - s["straight"]) - on_p) / s["i_pitch"],
                    lean_v, ((gy + lean) * weight * s["arm"] - on_r) / s["i_roll"], *warm, *heat, *extra)
    ds = v * ca.cos(xi + be) / (1 - lat * k)
    dx[4] = r - k * ds
    return ca.Function("f", [X, U, k, up, ratio, clutch] + ([slip] if feels else []), [dx, ds, ca.vertcat(*faster), g_is, ca.vertcat(*fills), ca.vertcat(*rubbed)])


def solve(car, guess, gear, clutch, step=2.0, clear=CLEAR, start=12.0, tries=600, calm=0.0, seconds=1500., show=False, hang=None, hand_brake=True, full=None, slides=None, lane=None, drifts=(), most=None, out=None):
    """car: model, engine, curv, slope, width (one value every step m). guess: (states, hands). gear, clutch: one per place. hang: this much
    tail out at least (radians, + to the left), only to begin the search somewhere else.
    hand_brake: may they use it? full: how hard the front and the rear tires may work at most, 1 is where they hold best
    lane: +1 or -1: the whole car stays on the right (left) half of the road, so that another one fits beside it
    drifts: (from, to, rear, front) places where the two rear tires together, and the two front ones, work at least that hard: a four-wheel drift
    most: for every place how hard a front and a rear tire may work there; out: for every place the least angle of the car, + to the left, and the most
    slides: (from, to, how much) places where the outer rear tire works at least that hard: a drift"""
    k = np.convolve(np.pad(np.array(car["curv"], float), 2, "edge"), np.ones(5) / 5, "valid") if car.get("soften", True) else np.array(car["curv"], float)
    up, half, n = np.array(car["slope"], float), np.array(car["width"], float) / 2 - clear - car["model"].get("half", (body.HALF_WIDTH,))[0], len(k)
    m, e = car["model"], car["engine"]
    nx, long = NX + more(m, e), m.get("half", (0, body.HALF_LENGTH))[1]
    f = model(m, e).map(n)
    o = ca.Opti()
    X, U = o.variable(nx, n), o.variable(NU, n)
    row = lambda x: ca.DM(np.asarray(x, float)).T
    dx, ds, faster, g_is, works, _ = f(X, U, row(k), row(up), row([e["gears"][int(g)] for g in gear]), row(clutch))
    slow = 1 / ds                                   # seconds per metre
    each = dx * ca.repmat(slow, nx, 1)
    o.subject_to(ca.vec(X[:, 1:] - X[:, :-1] - step * (each[:, 1:] + each[:, :-1]) / 2) == 0)
    wheel = ca.repmat(X[0, :], 4, 1) * (1 + U[4:8, :])
    o.subject_to(ca.vec(wheel[:, 1:] - wheel[:, :-1] - step * faster[:, 1:] * ca.repmat(slow[1:], 4, 1)) / 5 == 0)
    o.subject_to(ca.vec(U[8:, :] - g_is) == 0)
    for s in (1, -1):
        end = ca.vec(X[3, :] + s * long * ca.sin(X[4, :]))
        to = m.get("half", (body.HALF_WIDTH,))[0] + BESIDE
        o.subject_to(end <= (half if lane != -1 else -to * np.ones(n)))
        o.subject_to(end >= (-half if lane != 1 else to * np.ones(n)))
    o.subject_to(o.bounded(3, ca.vec(X[0, :]), 60))
    o.subject_to(o.bounded(-2.5, ca.vec(X[1, :]), 2.5))
    o.subject_to(o.bounded(-body.FULL_LOCK, ca.vec(U[0, :]), body.FULL_LOCK))
    o.subject_to(o.bounded(0, ca.vec(U[1:4 if hand_brake else 3, :]), 1))
    if not hand_brake:
        o.subject_to(ca.vec(U[3, :]) == 0)
    o.subject_to(o.bounded(-1.02, ca.vec(U[4:8, :]), 3))
    if slides is not None:
        i, j, least = slides
        o.subject_to(works[2 if car['curv'][(i + j) // 2] > 0 else 3, i:j].T >= least)
    if most is not None:
        o.subject_to(ca.vec(works[:, 1:]) <= ca.vec(ca.DM(np.asarray(most, float)[[0, 0, 1, 1], 1:])))
    if out is not None:
        o.subject_to(o.bounded(row(out[0][1:]).T, X[1, 1:].T, row(out[1][1:]).T))
    for i, j, rear, front in drifts:
        o.subject_to((works[2, i:j] + works[3, i:j]).T / 2 >= rear)
        if front > 0:
            o.subject_to((works[0, i:j] + works[1, i:j]).T / 2 >= front)
    if full is not None:
        o.subject_to(ca.vec(works[:2, 1:]) <= full[0])
        o.subject_to(ca.vec(works[2:, 1:]) <= full[1])
    o.subject_to(X[0, 0] == start)
    o.subject_to(X[5:9, 0] == 0)
    o.subject_to(X[9:NX, 0] == car.get("warm", 1.0))
    if nx > NX:
        o.subject_to(X[NX:, 0] == 0)
        o.subject_to(o.bounded(-.05, ca.vec(X[NX:, :]), 1.05))
    o.subject_to(o.bounded(-.03, U[4:8, 0], .03))
    for i in np.flatnonzero(hang) if hang is not None else ():
        o.subject_to(X[1, int(i)] * np.sign(hang[i]) >= abs(hang[i]))
    turn = U[:4, 1:] - U[:4, :-1]
    o.minimize(step * (ca.sum2(slow) - (slow[0] + slow[n - 1]) / 2) + calm * (ca.sumsqr(turn[0, :]) + .05 * ca.sumsqr(turn[1:, :])))      # of ways just as quick the calm one
    o.set_initial(X, guess[0])
    o.set_initial(U, guess[1])
    o.solver("ipopt", {"print_time": 0}, {"max_iter": tries, "print_level": 5 if show else 0, "sb": "yes", "tol": 1e-5, "acceptable_tol": 1e-3,
                                          "acceptable_iter": 8, "max_cpu_time": seconds})
    try:
        o.solve()
        ok = True
    except RuntimeError:
        ok = False
    get = o.debug.value
    X, U, slow = np.array(get(X)), np.array(get(U)), np.array(get(slow)).ravel()
    return dict(X=X, U=U, ok=ok, why=o.stats()["return_status"], tries=o.stats()["iter_count"], gear=np.array(gear), clutch=np.array(clutch),
                t=np.r_[0, np.cumsum(step * (slow[1:] + slow[:-1]) / 2)], step=step)


def fills(car, lap):
    k = np.convolve(np.pad(np.array(car["curv"], float), 2, "edge"), np.ones(5) / 5, "valid")
    f = model(car["model"], car["engine"]).map(len(k))
    return np.array(f(lap["X"], lap["U"], ca.DM(k).T, ca.DM(np.array(car["slope"], float)).T, ca.DM([car["engine"]["gears"][int(g)] for g in lap["gear"]]).T, ca.DM(lap["clutch"] * 1.).T)[4])


def gears(car, lap, first=()):
    """The gear for every place from the speed, as high revs as they go; first: pieces (from, to) where first gear may be used.
    Up costs SHIFT_S without drive."""
    e, v = car["engine"], lap["X"][0]
    top = [e["shift"] * np.pi / 30 / (g * e["final"] / car["model"]["tire"]["radius"]) for g in e["gears"]]
    gear = np.array([1 + sum(x > y for y in top[1:-1]) for x in v])
    for a, b in first:
        gear[a:b][v[a:b] < top[0]] = 0
    clutch = np.ones(len(v))
    for i in np.flatnonzero(np.diff(gear) > 0):
        clutch[i + 1:i + 1 + max(1, int(round(SHIFT_S * v[i] / lap["step"])))] = 0
    return gear, clutch
