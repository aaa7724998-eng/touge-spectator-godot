class_name RealCar
extends RefCounted

## The new physics: tools/test_car.py, tools/tire.py and tools/body.py line by line, so that what was measured and approved there is
## what drives here. Never tune anything in this file: change the Python first, then copy it. tests/real_car_test.tscn drives both the
## same way and compares. The numbers of a car (p, gears, curve) come from Python too, with the notes (RoadNotes).
##
## A flat world of its own: x along the road at the start, y to the right, turning + = to the right. TougeVehicle lays it on the mountain.
## Left out: hands that can be torn off the wheel. In the game hands and feet are where the driver wants them.

const G: float = 9.81
const RELAX_ALONG: float = 0.30
const RELAX_ACROSS: float = 0.40
const HAND_BRAKE_N: float = 5200.0
const CLUTCH_RPM: float = 1300.0
const WHEEL_KG: float = 9.0
const ENGINE_KG: float = 52.0
const ENGINE_KGM2: float = 2.0 * ENGINE_KG * (0.31 / (2.02 * 4.55)) * (0.31 / (2.02 * 4.55))
const ROLLING_G: float = 0.015
const ENGINE_BRAKE_G: float = 0.07
const LSD_PRELOAD_N: float = 150.0
const LSD_BITES_MPS: float = 0.4
# only a car that has them: a clutch to the front wheels, and turbos (tools/gtr.py)
const FRONT_BITES_MPS: float = 0.8
const FRONT_SLIP: float = 0.08
const FRONT_S: float = 0.12
const FRONT_SIDE: float = 1.5
const MIDDLE_BITES_MPS: float = 1.0        # a car whose front wheels are always driven: the plates between the axles
const SPOOL_S: float = 0.35
const SPOOL_RPM: float = 4500.0
const SPOOL_DOWN_S: float = 0.8
const FULL_LOCK: float = 0.63
const MASTER_WHEEL: float = 6.0
# the tire
const B: float = 1.5447
const C: float = 1.4412
const E: float = -0.6777
const STEEP: float = B * C
const ALONG: float = 1.2409594426       # sin(9.5 degrees) / 0.133
const CAP_REF: float = 7357.5
const SENS: float = 0.156 * CAP_REF / 3000.0
const LOAD_REF: float = 3000.0 / CAP_REF
const S1: float = 15.597
const S2: float = 3.409
const S3: float = 2.346
const S4: float = 0.998
const WARM: float = 40.0
const GRIP_HEAT: float = 0.0018
const SOFT_HEAT: float = 0.0092
const COLDEST: float = 36.0
const SKIN_J: float = 898.0
const BODY_J: float = 12411.0
const INWARD_W: float = 438.0
const COOL_W: float = 99.0
const INTO: float = 0.5
const ROLLING: float = 0.01
# what a drive does to the car (tools/wear.py)
const COOLS: float = 0.00158
const COOLS_KMH: float = 3.87e-5
const IRON: float = 447.0
const IRON_K: float = 0.35
const FADE_AT: Array[float] = [200.0, 280.0, 350.0, 450.0]
const FADE_TO: Array[float] = [1.0, 0.90, 0.82, 0.74]
const WEARS_MOST: float = 0.30
const DISC_COLD: float = 20.0
# against a barrier (tools/knocks.py)
const RUB: float = 0.9
const WALL_BACK: float = 0.15
const CAR_BACK: float = 0.2
const SCRAPE: float = 0.6

## What the notes of the AE86 do not say: they were written before there was another car. Places 34 on in `p` of tools/test_car.py
const OF_AE86: Array[float] = [0.42, ENGINE_KGM2, 0.0, 0.0, 2.0, 2.1, 0.8, 1.128, 7000.0, 7800.0, 7000.0, 0.10, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0]

## What is where in `z`, the same places as in test_car.py
enum {
	X, Y, HEADING, AHEAD, ACROSS, TURNING, WHEEL, STRETCH_ALONG = 10, STRETCH_ACROSS = 14, NOSE = 18, NOSE_SPEED, LEAN, LEAN_SPEED,
	G_AHEAD, G_SIDE, STEER, GAS, BRAKE, HAND_BRAKE, GEAR, NO_DRIVE, TIME, REVS, CLUTCH, SLIPS, STEER_SPEED, RUBBED_OFF = 36, SKIN = 40, BODY = 44, FRONT_AXLE = 48, BOOST, DISC,
}

var z: PackedFloat64Array = PackedFloat64Array()
var rub: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])    # 1.0 = all static friction is used
var load_n: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var rpm: float = 1000.0
var to_fore: float = 0.0                   # share of the engine that goes straight to the front wheels: 0 rear-wheel drive, 1 front-wheel drive
var gears: PackedFloat64Array
var curve_x: PackedFloat64Array
var curve_y: PackedFloat64Array
var front_m: float                         # how far the front wheels are ahead of the middle of the car
var grabs_rad: float                       # between the front wheels and the way they go: there they hold best, further only makes them push
var nose_lift: float                       # so much less gas for every rad the hands want and the nose does not take
var half_width: float
var nose_m: float                          # from the centre of gravity to the front end
var wheelbase_m: float
var tail_m: float                          # from the middle to the end of the car
var up_from_rpm: float
var up_at_rpm: float
var down_to_rpm: float
var _p: PackedFloat64Array


func _init(p: PackedFloat64Array, p_gears: PackedFloat64Array, p_curve_x: PackedFloat64Array, p_curve_y: PackedFloat64Array) -> void:
	_p = p.duplicate()
	to_fore = p[52] if p.size() > 52 else 0.0
	for i in range(_p.size() - 34, OF_AE86.size()):
		_p.append(OF_AE86[i])
	front_m = _p[41]
	grabs_rad = _p[45]
	nose_lift = _p[46]
	half_width = _p[40] + 0.02
	tail_m = _p[39]
	nose_m = _p[38]
	wheelbase_m = _p[2]
	up_from_rpm = _p[42]
	up_at_rpm = _p[43]
	down_to_rpm = _p[44]
	gears = p_gears
	curve_x = p_curve_x
	curve_y = p_curve_y
	z.resize(54)
	stand()


## Standing still in first gear, on tires as warm as the notes reckon with.
func stand(at: Vector2 = Vector2.ZERO, heading: float = 0.0) -> void:
	z.fill(0.0)
	z[X] = at.x
	z[Y] = at.y
	z[HEADING] = heading
	z[REVS] = _p[24]
	for i in range(8):
		z[SKIN + i] = WARM
	for i in range(4):
		z[DISC + i] = DISC_COLD


## Another road than dry asphalt: snow holds less.
func drive_on(share: float) -> void:
	_p[7] *= share


## What the engine gives in this gear against what somebody may put on the road, m/s2: the share of the gas for it
func get_gas_for(mps2: float) -> float:
	return mps2 * _p[29] * _p[0] / (0.9 * _p[23] * gears[int(z[GEAR])] * _p[26])


## Something beside the tires pushes the middle of the car: m/s to the right, rad/s with it
func push_across(mps: float, turns: float) -> void:
	z[ACROSS] += mps
	z[TURNING] += turns


## Does this one wear at all? The cars that drive a way alone do not.
func wears() -> bool:
	return _p[47] > 0.0 or _p[48] > 0.0


func drives_front() -> bool:
	return _p[36] > 0.0 or to_fore > 0.0


## How fast the wheels turn that hang on the engine, m/s at the tread
func get_driven_mps() -> float:
	return lerpf((z[8] + z[9]) / 2.0, (z[6] + z[7]) / 2.0, to_fore)


func get_fastest_driven_mps() -> float:
	var front := maxf(z[6], z[7])
	var rear := maxf(z[8], z[9])
	return rear if to_fore == 0.0 else (front if to_fore == 1.0 else maxf(front, rear))


## What is left of the grip of a tire that has rubbed off so many J.
func tire_left(i: int) -> float:
	return 1.0 - minf(_p[47] * z[RUBBED_OFF + i] / 1e6 / _p[30], WEARS_MOST) if _p[47] > 0.0 else 1.0


## What is left of the brake of a wheel.
func brake_left(i: int) -> float:
	return _bites(z[DISC + i]) if _p[48] > 0.0 else 1.0


## The weaker axle, and front and rear brake by their shares.
func get_left() -> Vector2:
	return Vector2(minf(tire_left(0) + tire_left(1), tire_left(2) + tire_left(3)) / 2.0,
		_p[9] * (brake_left(0) + brake_left(1)) / 2.0 + (1.0 - _p[9]) * (brake_left(2) + brake_left(3)) / 2.0)


func get_brake_g() -> float:
	return _p[8] / _p[0]


func _bites(hot: float) -> float:
	if hot <= FADE_AT[0]:
		return FADE_TO[0]
	for i in range(1, 4):
		if hot <= FADE_AT[i]:
			return lerpf(FADE_TO[i - 1], FADE_TO[i], (hot - FADE_AT[i - 1]) / (FADE_AT[i] - FADE_AT[i - 1]))
	return FADE_TO[3]


func get_speed() -> float:
	return sqrt(z[AHEAD] * z[AHEAD] + z[ACROSS] * z[ACROSS])


## How far the car goes to the right of its nose, rad.
func get_angle() -> float:
	return atan2(z[ACROSS], z[AHEAD]) if get_speed() > 1.0 else 0.0


## Turns of the engine for a m/s at the driven wheels, in a gear of 1 : 1.
func get_rpm_per_mps() -> float:
	return 60.0 / (TAU * _p[29]) * _p[26]


func _torque_at(turns: float) -> float:
	var at := clampf((turns - _p[24]) / (_p[25] - _p[24]), 0.15, 1.05)
	var n := curve_x.size()
	if at <= curve_x[0]:
		return curve_y[0]
	for i in range(1, n):
		if at <= curve_x[i]:
			return lerpf(curve_y[i - 1], curve_y[i], (at - curve_x[i - 1]) / (curve_x[i] - curve_x[i - 1]))
	return curve_y[n - 1]


## `steps` times `dt` seconds. up: how steep the road climbs along the heading `uphill`.
func step(steps: int, dt: float, want_steer: float, want_gas: float, want_brake: float, want_hand: float, want_clutch: float, up: float, uphill: float) -> void:
	var s := z
	var mass := _p[0]
	var cg := _p[1]
	var base := _p[2]
	var fore_w := _p[3]
	var track_f := _p[4]
	var track_r := _p[5]
	var mu := _p[7]
	var brake_n := _p[8]
	var bias := _p[9]
	var inertia := _p[10]
	var lsd := _p[11]
	var straight := _p[12]
	var k_p := _p[13]
	var c_p := _p[14]
	var i_p := _p[15]
	var k_r := _p[16]
	var c_r := _p[17]
	var i_r := _p[18]
	var arm := _p[19]
	var front_share := _p[20]
	var centre_f := _p[21]
	var centre_r := _p[22]
	var torque := _p[23]
	var idle := _p[24]
	var red := _p[25]
	var final := _p[26]
	var cap := _p[27]
	var low := _p[28]
	var radius := _p[29]
	var tread := _p[30]
	var air := _p[31]
	var shift_at := _p[32]
	var clutch_nm := _p[33]
	var drag := _p[34]
	var engine_kgm2 := _p[35]
	var front_nm := _p[36]
	var blown_from := _p[37]
	var centre_n := _p[53]
	var tread_share := _p[47]
	var has_discs := _p[48] > 0.0
	var a := base * (1.0 - fore_w)
	var b := base * fore_w
	var weight := mass * G
	var engine_kg := engine_kgm2 / 2.0 * (gears[1] * final / radius) * (gears[1] * final / radius)
	var top_gear := gears.size() - 1
	for _n in range(steps):
		s[34] = clampf((want_steer - s[24]) / 0.005, -MASTER_WHEEL, MASTER_WHEEL)
		s[24] = clampf(s[24] + dt * s[34], -FULL_LOCK, FULL_LOCK)
		s[25] += clampf(want_gas - s[25], -50.0 * dt, dt * 5.0 / 0.15)
		s[26] += clampf(want_brake - s[26], -50.0 * dt, dt * 5.0 / 0.12)
		s[27] += clampf(want_hand - s[27], -50.0 * dt, 50.0 * dt)
		s[32] += clampf(want_clutch - s[32], -dt / 0.04, dt / 0.06)
		var psi := s[2]
		var vx := s[3]
		var vy := s[4]
		var r := s[5]
		var steer := s[24]
		var gas := s[25]
		var brake := s[26]
		var hand := s[27]

		# weight
		var nod := -s[22] * weight * cg
		var on_p := k_p * s[18] + c_p * s[19]
		var front := weight * fore_w + (nod * straight + on_p) / base
		var on_r := k_r * s[20] + c_r * s[21]
		# the engine
		var gear := int(s[28])
		var per_mps := 60.0 / (TAU * radius) * gears[gear] * final
		rpm = ((s[8] + s[9]) / 2.0 if to_fore == 0.0 else lerpf((s[8] + s[9]) / 2.0, (s[6] + s[7]) / 2.0, to_fore)) * per_mps
		if rpm > shift_at and gear < top_gear and gas > 0.3 and s[29] <= 0.0 and s[33] == 0.0:
			s[28] = gear + 1
			s[29] = 0.2
		s[29] -= dt
		var in_gear := s[29] <= 0.0 and not (rpm < CLUTCH_RPM and gas < 0.05)
		var engine := 0.0
		if s[32] > 0.02 and s[33] == 0.0:
			s[33] = 1.0
			s[31] = maxf(rpm, idle)
		if s[33] > 0.0:
			var turns := s[31]
			in_gear = false
			var own := _torque_at(turns)
			if blown_from > 0.0:
				own = minf(own, blown_from) + s[BOOST] * maxf(own - blown_from, 0.0)
			own *= (1.0 - tanh((turns - red) / 150.0)) / 2.0
			var ratio := per_mps * TAU / 60.0
			own = gas * own * torque - (1.0 - gas) * ENGINE_BRAKE_G * weight / ratio
			var gap := turns - rpm
			var carried := clutch_nm * (1.0 - s[32]) * signf(gap)
			s[31] = maxf(turns + dt * (own - carried) / engine_kgm2 * 30.0 / PI, idle)
			engine = carried * 0.90 * ratio
			if s[32] < 0.02 and ((s[31] - rpm) * gap <= 0.0 or absf(gap) < 30.0):
				s[33] = 0.0
		if in_gear:
			var full_gas := _torque_at(rpm)
			if blown_from > 0.0:
				full_gas = minf(full_gas, blown_from) + s[BOOST] * maxf(full_gas - blown_from, 0.0)
			full_gas *= (1.0 - tanh((rpm - red) / 150.0)) / 2.0
			engine = gas * full_gas * torque * 0.90 * per_mps * TAU / 60.0 - (1.0 - gas) * ENGINE_BRAKE_G * weight
		if blown_from > 0.0:
			var spun := maxf(s[31] if s[33] > 0.0 else rpm, idle)
			s[BOOST] += dt * (gas - s[BOOST]) / (SPOOL_S * pow(SPOOL_RPM / spun, 1.5) if gas > s[BOOST] else SPOOL_DOWN_S)
		var to_front := 0.0
		if front_nm > 0.0:
			var away := (s[8] + s[9] - s[6] - s[7]) / 2.0
			var slips := away / maxf(vx, 3.0)
			slips = (slips + sqrt(slips * slips + 1e-4)) / 2.0
			s[FRONT_AXLE] += dt * (front_nm * tanh(slips / FRONT_SLIP) / (1.0 + FRONT_SIDE * s[23] * s[23]) - s[FRONT_AXLE]) / FRONT_S
			to_front = s[FRONT_AXLE] * final / radius * tanh(away / FRONT_BITES_MPS)
			engine -= to_front
		var over_f := 0.0
		if to_fore > 0.0:
			var give := to_fore * engine
			if to_fore < 1.0:
				give += centre_n * tanh((s[8] + s[9] - s[6] - s[7]) / 2.0 / MIDDLE_BITES_MPS)
			to_front += give
			engine -= give
			if to_fore == 1.0:
				over_f = tanh((s[7] - s[6]) / LSD_BITES_MPS) * (LSD_PRELOAD_N + lsd * sqrt(to_front * to_front + 1e4)) / 2.0
		var over := tanh((s[9] - s[8]) / LSD_BITES_MPS) * (LSD_PRELOAD_N + lsd * sqrt(engine * engine + 1e4)) / 2.0
		if to_fore == 1.0:
			over = 0.0

		var spin := 0.0
		var push_x := 0.0
		var push_y := 0.0
		var cos_steer := cos(steer)
		var sin_steer := sin(steer)
		for i in range(4):
			var fore := i < 2
			var right := 1.0 if i & 1 else -1.0
			var wide := track_f if fore else track_r
			var far_ahead := a if fore else -b
			var on_axle := front if fore else weight - front
			var rolled := (on_r * (front_share if fore else 1.0 - front_share) + s[23] * weight * (centre_f * fore_w if fore else centre_r * (1.0 - fore_w))) / wide
			var most := maxf(on_axle * 0.49, 1.0)
			var load := maxf(on_axle / 2.0 - right * most * tanh(rolled / most), 10.0)
			var skin := s[40 + i]
			var heat := maxf(skin, COLDEST) - WARM
			var part := load / cap
			var grip := load * mu * (1.0 - SENS * (part - LOAD_REF)) * (1.0 - GRIP_HEAT * heat)
			if tread_share > 0.0:
				grip *= 1.0 - minf(tread_share * s[36 + i] / 1e6 / tread, WEARS_MOST)
			var stiff := cap * S1 * low * sin(S2 * atan(pow(part / S3, S4))) / (1.0 + SOFT_HEAT * heat)
			var best := STEEP * grip / stiff
			var c := cos_steer if fore else 1.0
			var d := sin_steer if fore else 0.0
			var hx := vx - r * right * wide / 2.0
			var hy := vy + far_ahead * r
			var along := hx * c + hy * d
			var across := hy * c - hx * d
			var wheel := s[6 + i]
			var sx := wheel - along
			var sy := -across
			var sliding := sqrt(sx * sx + sy * sy)
			var going := sqrt(along * along + across * across)
			var st := s[10 + i]
			var sc := s[14 + i]
			st += dt * (sx - going * st) / RELAX_ALONG
			sc += dt * (sy - going * sc) / RELAX_ACROSS
			var far := sqrt(st * st + sc * sc)
			var limit := best + (1.0 - best) * minf(sliding / 1.5, 1.0) + maxf(sliding / 1.5 - 1.0, 0.0)
			if far > limit:
				st *= limit / far
				sc *= limit / far
			s[10 + i] = st
			s[14 + i] = sc
			var sl := st / best * ALONG
			var tl := sc / best
			var used := sqrt(sl * sl + tl * tl + 1e-8)
			var x := B * used
			var hold := grip * sin(C * atan(x - E * (x - atan(x)))) / used
			var soft := 1250.0 * maxf(0.0, 1.0 - going / 0.6)
			var tx := hold * sl + soft * sx
			var ty := hold * tl + soft * sy
			var whole := sqrt(tx * tx + ty * ty)
			if whole > grip:
				tx *= grip / whole
				ty *= grip / whole
				whole = grip
			var rubbed := whole * sliding
			var inner := s[44 + i]
			var inward := INWARD_W * (skin - inner)
			s[36 + i] += dt * rubbed
			s[40 + i] = skin + dt * (INTO * rubbed / tread - inward - COOL_W * (skin - air)) / SKIN_J
			s[44 + i] = inner + dt * (ROLLING * load * absf(wheel) / tread + inward) / BODY_J
			var kg := WHEEL_KG
			var works := to_front / 2.0 + (over_f if i == 0 else -over_f)
			if fore and in_gear and to_fore > 0.0:
				kg += to_fore * engine_kg * (gears[gear] / gears[1]) * (gears[gear] / gears[1])
			var held := brake * brake_n * (bias if fore else 1.0 - bias) / 2.0
			if not fore:
				works = engine / 2.0 + (over if i == 2 else -over)
				held += hand * HAND_BRAKE_N / 2.0
				if in_gear:
					kg += (1.0 - to_fore) * engine_kg * (gears[gear] / gears[1]) * (gears[gear] / gears[1])
			var free := wheel + dt * (works - tx) / kg
			if has_discs:
				held *= _bites(s[50 + i])
			var stops := dt * held / kg
			s[6 + i] = 0.0 if absf(free) <= stops else free - signf(free) * stops
			if has_discs:
				var disc_kg := _p[48] if fore else _p[49]
				var out := (COOLS + COOLS_KMH * sqrt(vx * vx + vy * vy) * 3.6) * (_p[50] if fore else _p[51]) * disc_kg * (IRON + IRON_K * 250.0) * (s[50 + i] - DISC_COLD)
				s[50 + i] += dt * (minf(absf(free) * kg / dt, held) * absf(s[6 + i]) - out) / (disc_kg * (IRON + IRON_K * s[50 + i]))
			var px := tx * c - ty * d
			var py := tx * d + ty * c
			push_x += px
			push_y += py
			spin += far_ahead * py - right * wide / 2.0 * px
			load_n[i] = load
			rub[i] = used
		var speed := sqrt(vx * vx + vy * vy)
		var rolls := (ROLLING_G * weight * minf(speed / 0.1, 1.0) + drag * speed * speed) / maxf(speed, 0.1)
		var fx := push_x - rolls * vx - weight * up * cos(psi - uphill)
		var fy := push_y - rolls * vy + weight * up * sin(psi - uphill)
		s[22] += (push_x / weight - s[22]) * dt / 0.01
		s[23] += (push_y / weight - s[23]) * dt / 0.01
		s[19] += dt * (-s[22] * weight * cg * (1.0 - straight) - on_p) / i_p
		s[21] += dt * ((s[23] + s[20]) * weight * arm - on_r) / i_r
		s[18] += dt * s[19]
		s[20] += dt * s[21]
		s[3] += dt * (fx / mass + vy * r)
		s[4] += dt * (fy / mass - vx * r)
		s[5] += dt * spin / (inertia * mass)
		s[0] += dt * (vx * cos(psi) - vy * sin(psi))
		s[1] += dt * (vx * sin(psi) + vy * cos(psi))
		s[2] += dt * r
		s[30] += dt
		if s[33] > 0.0:
			rpm = s[31]
	z = s


## The barrier gives way to nobody, and it rubs (knocks.wall). -> how much speed the hardest corner got from it, m/s
func meet_wall(road: NoteRoad, near_m: float) -> float:
	var hit := 0.0
	var inertia := _p[10]
	for corner: Vector2 in [Vector2(_p[38], _p[40]), Vector2(_p[38], -_p[40]), Vector2(-_p[39], _p[40]), Vector2(-_p[39], -_p[40])]:
		var p := corner.rotated(z[HEADING])
		var there := road.find(z[X] + p.x, z[Y] + p.y, 0.0, near_m)
		var deep := absf(there.y) - road.width_at(there.x) / 2.0
		if deep <= 0.0:
			continue
		var h := road.heading_at(there.x)
		var t := Vector2(cos(h), sin(h))
		var n := Vector2(-t.y, t.x) * -signf(there.y)
		var v := Vector2(z[AHEAD], z[ACROSS]).rotated(z[HEADING])
		var u := v + z[TURNING] * Vector2(-p.y, p.x)
		var xn := p.cross(n)
		var xt := p.cross(t)
		z[X] += n.x * deep
		z[Y] += n.y * deep
		if u.dot(n) < 0.0:
			var blow := -(1.0 + WALL_BACK) * u.dot(n) / (1.0 + xn * xn / inertia)
			var rubs := -signf(u.dot(t)) * minf(RUB * blow, absf(u.dot(t)) / (1.0 + xt * xt / inertia))
			v = (v + blow * n + rubs * t).rotated(-z[HEADING])
			z[AHEAD] = v.x
			z[ACROSS] = v.y
			z[TURNING] += (blow * xn + rubs * xt) / inertia
			hit = maxf(hit, blow)
	return hit


func get_mass() -> float:
	return _p[0]


## Two cars that touch push each other apart: equal and opposite, at the corner that is inside the other car (knocks.bump). -> how much speed
## this one gets from it, m/s
func meet_car(other: RealCar) -> float:
	var ahead: Array[Vector2] = [Vector2.from_angle(z[HEADING]), Vector2.from_angle(other.z[HEADING])]
	var cars: Array[RealCar] = [self, other]
	var place: Array[Vector2] = []
	var half: Array[Vector2] = []
	var middle: Array[Vector2] = []
	for i in range(2):
		var p := cars[i]._p
		place.append(Vector2(cars[i].z[X], cars[i].z[Y]))
		half.append(Vector2((p[38] + p[39]) / 2.0, p[40]))
		middle.append(place[i] - (p[39] - p[38]) / 2.0 * ahead[i])
	var gap := -9.0
	var n := Vector2.ZERO
	for axis: Vector2 in [ahead[0], ahead[0].orthogonal() * -1.0, ahead[1], ahead[1].orthogonal() * -1.0]:
		var d := (middle[1] - middle[0]).dot(axis)
		var g := absf(d)
		for i in range(2):
			g -= half[i].x * absf(ahead[i].dot(axis)) + half[i].y * absf(ahead[i].cross(axis))
		if g > gap:
			gap = g
			n = axis * signf(d)
	if gap >= 0.0:
		return 0.0
	var sum := Vector2.ZERO
	var inside := 0
	for i in range(2):
		for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var at := middle[i] + (half[i] * corner).rotated(cars[i].z[HEADING])
			var seen := (at - middle[1 - i]).rotated(-cars[1 - i].z[HEADING])
			if absf(seen.x) <= half[1 - i].x + 0.02 and absf(seen.y) <= half[1 - i].y + 0.02:
				sum += at
				inside += 1
	var hit := sum / inside if inside > 0 else (middle[0] + middle[1]) / 2.0
	var mass: Array[float] = [_p[0], other._p[0]]
	var spin: Array[float] = [_p[10] * _p[0], other._p[10] * other._p[0]]
	var arm: Array[Vector2] = [hit - place[0], hit - place[1]]
	var v: Array[Vector2] = []
	for i in range(2):
		v.append(Vector2(cars[i].z[AHEAD], cars[i].z[ACROSS]).rotated(cars[i].z[HEADING]))
	var blow := 0.0
	var side := Vector2(-n.y, n.x)
	for push: Vector2 in [n, side]:
		var meet := (v[1] + other.z[TURNING] * Vector2(-arm[1].y, arm[1].x) - v[0] - z[TURNING] * Vector2(-arm[0].y, arm[0].x)).dot(push)
		var x0 := arm[0].cross(push)
		var x1 := arm[1].cross(push)
		var resists := 1.0 / mass[0] + 1.0 / mass[1] + x0 * x0 / spin[0] + x1 * x1 / spin[1]
		var j := 0.0
		if push == n:
			if meet >= 0.0:
				break
			j = -(1.0 + CAR_BACK) * meet / resists
			blow = j
		else:
			j = -signf(meet) * minf(SCRAPE * blow, absf(meet) / resists)
		v[0] -= push * j / mass[0]
		v[1] += push * j / mass[1]
		z[TURNING] -= j * x0 / spin[0]
		other.z[TURNING] += j * x1 / spin[1]
	for i in range(2):
		var own := v[i].rotated(-cars[i].z[HEADING])
		cars[i].z[AHEAD] = own.x
		cars[i].z[ACROSS] = own.y
		cars[i].z[X] += n.x * gap / 2.0 * (1.0 if i == 0 else -1.0)
		cars[i].z[Y] += n.y * gap / 2.0 * (1.0 if i == 0 else -1.0)
	return blow / mass[0]
