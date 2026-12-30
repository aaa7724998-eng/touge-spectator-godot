class_name RaceDriver
extends EyeDriver

## Somebody who races: drives by eye (EyeDriver) on the line they have learned (RoadSkill), and works out while driving how fast that line can be
## driven with what is left of tires and brakes and with how much they dare. What they misjudge, what the other car does to their nerves, and how
## they pass and close doors is here too. Nobody is ever faster than they have learned; a mistake is only "hands and feet some metres late".
##
## There is room for two cars only when each keeps to a half of the road. _cross() goes over from one line to another; the speed always comes from the line
## that is really driven, so going over costs what it costs.

const STEP: float = 2.0
const ROWS: int = 150                # of 2 m that they plan ahead, and how often
const PLANS_EVERY_M: float = 24.0
const BRAKES: float = 0.80           # by_eye.BRAKES: share of the grip they dare to brake with
const FASTEST: float = 75.0
const BEND: float = 0.008            # 1/m: from there it is a bend
const DECIDES_M: float = 90.0        # before a bend they make up their mind about it
const DISCS_START_C: float = 150.0

# nerves
const FELT_S: float = 1.6            # somebody behind: from there on they feel it, and where it is worst
const CLOSE_S: float = 0.6
const LOSING_S: float = 1.5          # somebody getting away: the chaser starts to worry, and is nearly beaten
const LOST_S: float = 3.5
const GONE_S: float = 6.0
const CALMS_S: float = 45.0
const AFTER: float = 0.15            # left of it after a bend that went wrong
const SAVED: float = 0.4
const SETTLES_S: float = 3.0         # after the start nobody thinks about the other one yet

# how much of what they can do they use
const EASY: float = 0.80
const EASE_S: float = 1.8            # lights this far back do not matter
const PRESSED_S: float = 0.7

# two cars
const NOTICES_S: float = 0.25        # until they notice what the other one does
const CROSS: float = 3.5             # going over to another line, m/s2 sideways
const CROSS_M: float = 24.0
const NOSE_M: float = 1.2            # behind somebody on the same line: metres between nose and tail, and so many seconds more
const NOSE_S: float = 0.10
const LIFTS: float = 8.0
const MOST_HOLD_MPS: float = 6.0
const HARD: float = 5.0              # m/s2: when it takes more than that not to run into him, everything else is forgotten
const TRIES_S: float = 0.9           # closer than this to the car in front they think of passing
const INSIDE_M: float = 3.2          # so much of him (centre to centre) may still be in front when he turns in
const OUTSIDE_M: float = 0.8
const SURE_M: float = 1.5
const RECKONS_S: float = 0.2
const REAR_WHEEL_M: float = 0.8      # his nose this far past the tail: the door stays open
const CLEAR_M: float = 1.5
const SEES_BEND_M: float = 110.0
const REACH: int = 100               # rows they reckon ahead
const LEAVES_M: float = 1.85         # sideways between the middles of two cars that pass each other
const TOUCH_M: float = 6.0
const STRANGER: float = 0.94          # of the grip: who has never been on this road
const DARK_S: float = 3.0            # with the lights off, and how much later the other one notices
const DARK_NOTICES_S: float = 0.45

# the drain covers of Akina: only who aims for them, and only downhill. The lip carries a part of the cornering like a rail; the tires do the rest
const DRAIN_BEND: float = 0.035      # 1/m of the road
const DRAIN_CATCHES_M: float = 2.3    # from the barrier to the middle of the car: the inside wheels are in the drain
const DRAIN_CARRIES: float = 0.40
const DRAIN_MOST: float = 5.0        # m/s2

var who: DriverProfile
var skill: RoadSkill
var other: RaceDriver = null
var level: float = 0.0               # nerves: 0 calm, 1 too much
var ahead_s: float = INF             # to the car in front; INF: nobody there
var behind_s: float = INF
var broken: int = 0                  # how often it was too much
var side: int = 0                    # the half they keep to: 1 right, -1 left, 0 the own line
var near: bool = false
var moves: int = 0                   # how often they changed sides, and why the last time
var why: String = ""
var knock_mps: float = 0.0
var is_flawless: bool = false        # for tests and films: misjudges nothing
var spins: int = 0
var is_dark: bool = false            # attacks without lights
var is_gambling: bool = false        # near the end, behind, everything on one card
var is_hooked: bool = false          # wheels in the drain

var _rng: RandomNumberGenerator
var _numbers: CarNumbers
var _count: int = 0
var _curv: PackedFloat64Array = PackedFloat64Array()
var _own: PackedFloat64Array = PackedFloat64Array()
var _right: PackedFloat64Array = PackedFloat64Array()
var _left: PackedFloat64Array = PackedFloat64Array()
var _grip: PackedFloat64Array = PackedFloat64Array()
var _grip_sliding: PackedFloat64Array = PackedFloat64Array()
var _foot: PackedFloat64Array = PackedFloat64Array()
var _gears: PackedByteArray = PackedByteArray()
var _weights: PackedFloat64Array = PackedFloat64Array()      # how much of the right and of the left half, row by row
var _y: PackedFloat64Array = PackedFloat64Array()            # the line as it is driven: place, direction, bend, speed
var _xi: PackedFloat64Array = PackedFloat64Array()
var _k: PackedFloat64Array = PackedFloat64Array()
var _v: PackedFloat64Array = PackedFloat64Array()
var _fast_right: PackedFloat64Array = PackedFloat64Array()   # what either half allows on fresh tires
var _fast_left: PackedFloat64Array = PackedFloat64Array()
var _room: PackedFloat64Array = PackedFloat64Array()
var _starts: PackedInt32Array = PackedInt32Array()           # row by row: where the next bend begins (this row, if it is in one), and the first row after it
var _ends: PackedInt32Array = PackedInt32Array()
var _sides: PackedInt32Array = PackedInt32Array()            # +1 a bend to the right
var _planned_m: float = -INF
var _decided: int = -1               # the bend (its first row) they have made up their mind about
var _wide_m: float = 0.0
var _gap_seen: PackedFloat64Array = PackedFloat64Array()     # what the other one did: place, side, when
var _looked_s: float = -1.0
var _settled: int = 0
var _blocked: int = -1
var _rests: int = -1
var _crossed: int = -1
var _passed: PackedFloat64Array = PackedFloat64Array()       # when they were at every metre, and how fast
var _fast: PackedFloat64Array = PackedFloat64Array()
var _still_s: float = 0.0
var _most: float = 1.0                # effort when everything is given
var _dark_till_s: float = -1.0
var _has_been_dark: int = 0
var _thought_of_gamble: bool = false
var _drains: PackedByteArray = PackedByteArray()             # 1: here they put the inside wheels into the drain


func _init(p_who: DriverProfile, numbers: CarNumbers, p_skill: RoadSkill, query: TrackQueryService, rng: RandomNumberGenerator) -> void:
	who = p_who
	skill = p_skill
	_rng = rng
	_numbers = numbers
	var made := RoadNotes.new()
	made.car = numbers.car
	made.gears = numbers.gears
	made.curve_x = numbers.curve_x
	made.curve_y = numbers.curve_y
	made.rows.resize(RoadNotes.ROW * 2)
	made.slides = skill.slides.get(numbers.vehicle_id, PackedFloat32Array())
	_slides = made.slides
	_learn(query)
	made.slides = _slides
	super(made, query)
	car.drive_on(skill.holds)
	holds = skill.holds
	_most = _dares()
	effort = _most
	may_slide = false
	_fast_right.resize(_count)
	_fast_left.resize(_count)
	# once, before the race: how fast either half can be driven
	_reckon_speeds(_right, 1, _count - 1, FASTEST, _fast_right, _k)
	_reckon_speeds(_left, 1, _count - 1, FASTEST, _fast_left, _k)
	may_slide = true
	catches = true


func _learn(query: TrackQueryService) -> void:
	_count = skill.count
	for each: PackedFloat64Array in [_curv, _own, _right, _left, _grip, _grip_sliding, _foot, _y, _xi, _k, _v]:
		each.resize(_count)
	_gears.resize(_count)
	_starts.resize(_count)
	_ends.resize(_count)
	_sides.resize(_count)
	_weights.resize(_count * 2)
	var data: PackedByteArray = skill.cars[_numbers.vehicle_id]
	for i in range(_count):
		var at := i * RoadSkill.NUMBERS * 2
		_curv[i] = query.curvature_at(i * STEP)
		_own[i] = data.decode_s16(at) / 5000.0
		_grip[i] = data.decode_s16(at + 2) / 1000.0
		_foot[i] = data.decode_s16(at + 4) / 100.0
		_gears[i] = data.decode_s16(at + 6)
		_grip_sliding[i] = data.decode_s16(at + 8) / 1000.0
		_right[i] = skill.halves.decode_s16(i * 2) / 5000.0
		_left[i] = skill.halves.decode_s16((_count + i) * 2) / 5000.0
	_find_drains(query)
	var start := _count
	var end := _count
	var way := 0
	for i in range(_count - 1, -1, -1):
		var bend := _bend_of(_own, i)
		var now := int(signf(bend)) if absf(bend) > BEND else 0
		if now != 0:
			if now != way:
				end = i + 1
			start = i
		way = now
		_sides[i] = now
		_starts[i] = start
		_ends[i] = end


## The five hairpins with drain covers: whoever dares goes for the inside there, and the lip of the drain allows more
func _find_drains(query: TrackQueryService) -> void:
	_drains.resize(_count)
	if who.gutter_hook_affinity < 0.5 or skill.direction != RaceRule.Direction.DOWNHILL:
		return
	var goes := PackedFloat64Array()
	goes.resize(_count)
	for i in range(_count):
		var sector := query.sample_at(i * STEP)["sector"] as TrackSector
		if sector == null or sector.gutter_side == TrackSector.GutterSide.NONE or absf(_curv[i]) < DRAIN_BEND:
			continue
		var is_there := sector.gutter_side == TrackSector.GutterSide.BOTH or (sector.gutter_side == TrackSector.GutterSide.RIGHT) == (_curv[i] > 0.0)
		if is_there and float(query.sample_at(i * STEP)["width"]) / 2.0 - _own[i] * signf(_curv[i]) < DRAIN_CATCHES_M - 0.2:
			goes[i] = signf(_curv[i])
			_drains[i] = 1
	for turn in range(2):                       # nothing changes all at once
		var smooth := goes.duplicate()
		for i in range(3, _count - 3):
			var sum := 0.0
			for j in range(-2, 3):
				sum += goes[i + j]
			smooth[i] = sum / 5.0
		goes = smooth
	for i in range(_count):
		if goes[i] != 0.0:
			_grip[i] *= 1.0 + DRAIN_CARRIES * absf(goes[i])
			_grip_sliding[i] = _grip[i]
	var kept := PackedFloat32Array()            # one way through a bend: where the drain pulls them round nobody lets the tail out
	for at in range(0, _slides.size(), SLIDE):
		var from := int(_slides[at] / STEP)
		var to := int(_slides[at + 1] / STEP)
		if not _drains.slice(maxi(from - 10, 0), to + 10).has(1):
			kept.append_array(_slides.slice(at, at + SLIDE))
			continue
		for i in range(maxi(from - 25, 0), mini(to + 25, _count)):
			_grip_sliding[i] = _grip[i]
	_slides = kept


func _bend_of(line: PackedFloat64Array, i: int) -> float:
	var l := maxi(i - 1, 0)
	var r := mini(i + 1, _count - 1)
	return (_curv[i] + (line[r] - 2.0 * line[i] + line[l]) / (STEP * STEP)) / maxf(1.0 - _curv[i] * line[i], 0.3)


# What sort of driver -----------------------------------------------------------------------------------------------------------------------------

## What they get out of the car at most: what they once managed here, less what they cannot feel and what they do not know of the road.
func _dares() -> float:
	var knows := 1.0 if who.home_pass_id == skill.track_id else lerpf(STRANGER, 1.0, who.learns_roads)
	return lerpf(0.955, 1.0, clampf((who.car_feel - 0.6) / 0.35, 0.0, 1.0)) * knows


func _holds_out_s() -> float:
	return lerpf(25.0, 175.0, clampf((who.composure_under_pressure - 0.4) / 0.55, 0.0, 1.0))


func _shakes() -> float:
	return 1.0 + lerpf(1.3, 0.4, who.composure_under_pressure) * level


# On the grid -------------------------------------------------------------------------------------------------------------------------------------

## p_ahead_m: in front of somebody on the grid. p_lat_m is not used here: see p_side of line_up()
func stand(p_ahead_m: float = 0.0, _p_lat_m: float = NAN) -> void:
	line_up(p_ahead_m, 0)


func line_up(p_ahead_m: float, p_side: int) -> void:
	if car == null:
		return
	super.stand(0.0, 0.0)
	side = p_side
	for i in range(_count):
		_weights[i * 2] = 1.0 if side == 1 else 0.0
		_weights[i * 2 + 1] = 1.0 if side == -1 else 0.0
	_v.fill(FASTEST)          # nobody plans to be slow off the line: the foot stays down until something ahead asks for less
	level = 0.0
	broken = 0
	moves = 0
	why = ""
	near = false
	holds = skill.holds
	late_m = 0.0
	_wide_m = 0.0
	_planned_m = -INF
	_decided = -1
	_settled = 0
	_blocked = -1
	_rests = -1
	_crossed = -1
	_looked_s = -1.0
	_still_s = 0.0
	is_dark = false
	is_gambling = false
	is_hooked = false
	_dark_till_s = -1.0
	_has_been_dark = 0
	_thought_of_gamble = false
	_gap_seen.clear()
	at_m = notes.first_m + p_ahead_m
	_passed.resize(int(road.length_m) + 4)
	_passed.fill(INF)
	_fast.resize(_passed.size())
	_fast.fill(0.0)
	for m in range(int(at_m) + 1):
		_passed[m] = 0.0
	lat_m = _mix(int(at_m / STEP))
	direction_rad = 0.0
	car.stand(road.point_at(at_m, lat_m), road.heading_at(at_m))
	car.z[RealCar.CLUTCH] = 1.0
	car.z[RealCar.SLIPS] = 1.0
	car.z[RealCar.REVS] = LAUNCH_RPM
	car.rpm = LAUNCH_RPM
	for i in range(4):
		car.z[RealCar.DISC + i] = DISCS_START_C


func is_over() -> bool:
	return at_m > road.length_m - 4.0 or (at_m > finish_m and car.get_speed() < 0.5)


func get_noted_mps() -> float:
	return _v[_here()]


func _here() -> int:
	return clampi(int(at_m / STEP), 0, _count - 5)


# The line and its speed --------------------------------------------------------------------------------------------------------------------------

func _at(m: float, column: int) -> float:
	var f := clampf(m / STEP, 0.0, _count - 1.001)
	var i := int(f)
	var t := f - i
	match column:
		0:
			return lerpf(_v[i], _v[i + 1], t)
		2:
			return lerpf(_k[i], _k[i + 1], t)
		3:
			return lerpf(_y[i], _y[i + 1], t) + _wide_m
		_:
			return lerpf(_xi[i], _xi[i + 1], t)


func _gear_at(s: float) -> int:
	return _gears[mini(int(s / STEP) + 1, _count - 1)]


func _most_gas(s: float, left: float) -> float:
	return maxf(car.get_gas_for(1.15 * holds * left * _foot[mini(int(s / STEP), _count - 1)]), 0.10)


func _mix(i: int) -> float:
	var r := _weights[i * 2]
	var l := _weights[i * 2 + 1]
	return (1.0 - r - l) * _own[i] + r * _right[i] + l * _left[i]


func _plan() -> void:
	_planned_m = at_m
	var worn := car.get_left() if car.wears() else Vector2.ONE
	tires_left = worn.x
	brakes_left = worn.y
	holds = skill.holds * tires_left
	var a := maxi(_here() - 1, 1)
	var b := mini(a + ROWS, _count - 1)
	for i in range(a - 1, b + 1):
		_y[i] = _mix(i)
	var began := _v[a]
	_reckon_speeds(_y, a, b, began, _v, _k)
	for i in range(a, b):
		_xi[i] = (_y[i + 1] - _y[i - 1]) / (2.0 * STEP)


## How fast can this line be driven from row a to b, begun at began? The same as by_eye.profile
func _reckon_speeds(line: PackedFloat64Array, a: int, b: int, began: float, v: PackedFloat64Array, k: PackedFloat64Array) -> void:
	var g := _room
	if g.size() < b - a:
		g.resize(b - a)
	var share := holds * effort * GRAVITY
	var share_sliding := holds * maxf(effort, 0.985) * GRAVITY
	var power := _numbers.pulls[0] * minf(effort / _most, 1.0)      # in no hurry: the foot does not go to the floor either
	var hold := _numbers.pulls[1] / GRAVITY
	var air := _numbers.pulls[2]
	var brakes := 0.92 * car.get_brake_g() * brakes_left        # hot brakes only matter when they give less than the tires hold
	for i in range(a, b):
		var bend := (_curv[i] + (line[i + 1] - 2.0 * line[i] + line[i - 1]) / 4.0) / maxf(1.0 - _curv[i] * line[i], 0.3)
		var grip := _grip_sliding[i] * share_sliding if may_slide and _grip_sliding[i] != _grip[i] else _grip[i] * share
		k[i] = bend
		g[i - a] = grip
		v[i] = minf(sqrt(grip / maxf(absf(bend), 1e-4)), FASTEST)
	v[a] = minf(v[a], maxf(began, 3.0))
	for i in range(a, b - 1):
		var now := v[i]
		var grip := g[i - a]
		var used := now * now * k[i] / grip
		var pull := minf(power / now, hold * grip * sqrt(maxf(1.0 - used * used, 0.0))) - air * now * now - GRAVITY * road.slopes[i]
		v[i + 1] = minf(v[i + 1], sqrt(maxf(now * now + 4.0 * pull, 9.0)))
	for i in range(b - 2, a - 1, -1):
		var next := v[i + 1]
		var grip := g[i - a]
		var used := next * next * k[i] / grip
		v[i] = minf(v[i], sqrt(next * next + 4.0 * maxf(minf(BRAKES * grip * sqrt(maxf(1.0 - used * used, 0.0)), brakes) - GRAVITY * road.slopes[i], GRAVITY * 0.3)))


# Driving -----------------------------------------------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if _stands_s > 0.0:
		_turn_round(delta)
		is_on_their_own = true
		if _stands_s <= 0.0:
			_planned_m = -INF
			_steer = 0.0
			_gas = 0.0
			_brake = 0.0
			_v[_here()] = FASTEST
		return
	if at_m > _planned_m + PLANS_EVERY_M:
		_plan()
	super.tick(delta)
	_ride_drain(delta)
	var angle := car.get_angle()
	is_on_their_own = launched and (absf(lat_m - _at(at_m, 3)) > 1.7 or absf(angle) > 0.62)
	# it has come to a stop somewhere it should not, or stands the wrong way round
	var is_stuck := launched and at_m < finish_m and (car.get_speed() < 2.0 or absf(direction_rad) > 1.9)
	_still_s = _still_s + delta if is_stuck else 0.0
	if _still_s > 0.6:
		_still_s = 0.0
		spins += 1
		_stands_s = GETS_GOING_S
		_stood = Vector3(at_m, lat_m, direction_rad)


## The inside wheels are in the drain: its lip pulls the car round
func _ride_drain(delta: float) -> void:
	var i := _here()
	var inside := signf(_curv[i])
	is_hooked = _drains[i] == 1 and side == 0 and launched and road.width_at(at_m) / 2.0 - lat_m * inside < DRAIN_CATCHES_M and absf(car.get_angle()) < 0.5
	if not is_hooked:
		return
	var v := car.get_speed()
	var pull := inside * minf(DRAIN_CARRIES * absf(_k[i]) * v * v, DRAIN_MOST) * delta
	car.push_across(pull, pull / maxf(v, 5.0))


## Before every tick, when there is another car.
func think(now_s: float, delta: float) -> void:
	_make_up_mind()
	ahead_s = INF
	behind_s = INF
	if other.at_m > at_m:
		ahead_s = now_s - other._passed[int(at_m)]
	else:
		behind_s = now_s - _passed[int(other.at_m)]
	if now_s > SETTLES_S:
		_feel(delta)
	# who leads and sees no lights in the mirror drives at eight tenths; the closer the lights, the less is kept. Who is behind keeps nothing, and at the end nobody does
	var pushes := maxf(clampf((EASE_S - behind_s) / (EASE_S - PRESSED_S), 0.0, 1.0), level) if ahead_s == INF else 1.0
	if at_m > finish_m - RaceRuleController.LAST_SPURT_M:
		pushes = 1.0
	var wants := _dares() * lerpf(EASY, 1.0, pushes)
	_have_ideas(now_s)
	if is_gambling:
		wants = 1.0
	if absf(wants - effort) > 0.004:
		effort = move_toward(effort, wants, delta * 0.05)
	holds_mps = _look(now_s)
	var slides_now := side == 0 and not (near and absf(other.at_m - at_m) < 7.0) and _weights[_here() * 2] + _weights[_here() * 2 + 1] < 0.02
	if slides_now != may_slide and foot_steers == 0.0:
		may_slide = slides_now
		_planned_m = -INF


## After it.
func remember(from_m: float) -> void:
	for m in range(int(from_m) + 1, mini(int(at_m) + 1, _passed.size())):
		_passed[m] = car.z[RealCar.TIME]
		_fast[m] = car.get_speed()


## Lights off for a pass nobody sees coming; and close to the end somebody who is behind may put everything on one card
func _have_ideas(now_s: float) -> void:
	if is_dark and (now_s > _dark_till_s or other.at_m < at_m - 3.0):
		is_dark = false
	var left := finish_m - at_m
	if not _thought_of_gamble and left < 600.0 and other.at_m > at_m:
		_thought_of_gamble = true
		is_gambling = ahead_s < 1.6 and _rng.randf() < 0.65 * who.risk_tolerance


func _go_dark(now_s: float) -> void:
	if not is_dark and _has_been_dark < 2 and _rng.randf() < 0.45 * who.blind_attack_affinity:
		is_dark = true
		_has_been_dark += 1
		_dark_till_s = now_s + DARK_S


# Nerves and mistakes -----------------------------------------------------------------------------------------------------------------------------

func _feel(delta: float) -> void:
	var worry := clampf((FELT_S - behind_s) / (FELT_S - CLOSE_S), 0.0, 1.0)
	if ahead_s < GONE_S:
		worry = maxf(worry, clampf((ahead_s - LOSING_S) / (LOST_S - LOSING_S), 0.0, 1.0))
	level = minf(level + worry * delta / _holds_out_s(), 1.0) if worry > 0.0 else maxf(level - delta / CALMS_S, 0.0)


## A new bend is coming: what will they misjudge there?
func _make_up_mind() -> void:
	var at := _starts[_here()]
	if at >= _count or at == _decided or at * STEP - at_m > DECIDES_M:
		return
	_decided = at
	if is_flawless:
		return
	var shaky := _shakes()
	late_m = _rng.randfn(0.0, lerpf(0.75, 0.25, who.focus) * shaky)
	_wide_m = _rng.randfn(0.0, 0.09 * shaky)
	var breaks := level >= 1.0
	if breaks or _rng.randf() < who.base_mistake_probability * (1.5 if is_gambling else 0.5) * shaky * shaky:
		late_m = _rng.randf_range(2.0, 4.5) * (1.3 if breaks else 1.0)
		if breaks:
			level = AFTER
			broken += 1
		else:
			level *= 1.0 - SAVED


# The other car -----------------------------------------------------------------------------------------------------------------------------------

## What to do about the other one. -> m/s to hold back
func _look(now_s: float) -> float:
	_gap_seen.append_array([other.lat_m, other.side, now_s])
	while now_s - _gap_seen[2] > NOTICES_S + (DARK_NOTICES_S if other.is_dark else 0.0) - 0.004:
		_gap_seen = _gap_seen.slice(3)
	if other._stands_s > 0.0 or _stands_s > 0.0:
		near = false
		return 0.0
	var his_side := int(_gap_seen[1]) if absf(_gap_seen[0]) > 0.3 else 0
	var v := car.get_speed()
	var u := other.car.get_speed()
	var ds := other.at_m - at_m
	var right := other.lat_m - lat_m
	var away := 1 if right <= 0.0 else -1
	var row := _here()
	near = absf(ds) < TRIES_S * maxf(v, 8.0) + 4.0
	if ds > 0.0:
		var gap := ds - car.nose_m - other.car.tail_m            # between my nose and his tail
		var is_apart := absf(right) > LEAVES_M
		var was := other._fast[int(at_m)]
		if was <= 0.0:
			was = u
		var looks := now_s >= _looked_s + RECKONS_S and gap < TRIES_S * v and row > 30
		if looks:
			_looked_s = now_s
		if gap < 0.0:                                            # beside him: my half is the one he is not on
			if side == 0 or not is_apart and side * right > 0.0:
				go(away, "beside", true)
		elif side != 0:
			if gap > TRIES_S * v:
				go(0, "out of touch")
			elif looks and _starts[row] != row:
				var to := _reckon(his_side if gap > 0.5 else 0)
				if to != 0 and to != side and _crossed < row:     # shut: over to the other side, once
					_crossed = _after_bend()
					go(to, "the other side")
				elif to != side:
					_rests = _after_bend()
					go(0, "no use")
		elif looks and row > _rests and _starts[row] != row:
			var to := _reckon(his_side)
			if to != 0:
				go(to, "attacks")
				if side != 0:
					_go_dark(now_s)
		if is_apart and (side != 0 or his_side != 0):
			return 0.0
		var keep := NOSE_M + NOSE_S * v
		var back := maxf((keep - gap) / maxf(v, 5.0) * LIFTS + v - was, 0.0) if gap < 2.5 * keep else 0.0
		if v > u and (v - u) * (v - u) / 2.0 / maxf(gap - 0.3, 0.1) > HARD:
			back = MOST_HOLD_MPS
		return minf(back, MOST_HOLD_MPS)
	var gap := -ds - car.tail_m - other.car.nose_m               # between his nose and my tail
	if gap < -REAR_WHEEL_M:                                        # he is there: he gets his half
		if side == 0 or side * right > 0.0:
			go(away, "leaves room", true)
	elif gap < CLEAR_M:
		pass
	elif gap < TRIES_S * v:
		var at := _starts[row]
		var metres := (at - row) * STEP
		if at < _count and metres < SEES_BEND_M and metres > 20.0 and at > _blocked and not (his_side == _sides[at] and gap < 4.0):
			_blocked = at + 15
			if _rng.randf() < who.defensive_block_affinity and side != _sides[at]:
				go(_sides[at], "shuts the door")
		elif side != 0 and row > _blocked and at != row:
			go(0, "opens again")
	elif side != 0:
		go(0, "clear")
	return 0.0


## In a bend they take with all four tires past their best
func is_sliding() -> bool:
	return may_slide and _which >= 0 and at_m > _slides[_which * SLIDE] - 15.0 and at_m < _slides[_which * SLIDE + 1] + 10.0 if not _slides.is_empty() else false


func is_inside() -> bool:
	var at := _starts[_here()]
	return at < _count and side == _sides[at]


## For the people who watch: what is this one doing about the other one? "" nothing special
func get_words() -> String:
	if other == null:
		return ""
	if near and absf(other.at_m - at_m) < 4.0:
		return "TEST_DRIVE_BESIDE"
	if side == 0:
		return ""
	return "TEST_DRIVE_ATTACKS" if other.at_m > at_m else "TEST_DRIVE_GUARDS"


## Over to that half (0: the own line). Those who must go as soon as it can be done, the others only when it can be done before the next bend.
func go(to_side: int, p_why: String, must: bool = false) -> void:
	if to_side == side:
		return
	var i := maxi(_here() + 1, _settled)
	if i > _here() + 60:
		return
	var v := maxf(car.get_speed(), 5.0)
	var n := 40
	for _turn in range(3):
		var to := _own[mini(i + n, _count - 1)] if to_side == 0 else (_right if to_side > 0 else _left)[mini(i + n, _count - 1)]
		n = int(maxf(sqrt(5.8 * absf(to - _mix(i)) / CROSS) * v, CROSS_M) / STEP)
	if not must and _starts[i] < i + n:
		if to_side != 0:
			return
		i = maxi(i, _ends[i])                 # home again after the bend
		if i > _here() + 90:
			return
	_cross(i, mini(n, _count - i - 2), to_side)
	side = to_side
	_settled = i + n
	_planned_m = -INF
	moves += 1
	why = p_why


## The weights from what they are at row i to that side in n rows, without a kink
func _cross(i: int, n: int, to_side: int) -> void:
	if n < 1:
		return
	for c in range(2):
		var from := _weights[i * 2 + c]
		var speed := (from - _weights[maxi(i - 1, 0) * 2 + c]) * n
		var to := 1.0 if (c == 0 and to_side == 1) or (c == 1 and to_side == -1) else 0.0
		var d := to - from
		for k in range(n + 1):
			var t := float(k) / n
			_weights[(i + k) * 2 + c] = clampf(from + speed * t + t * t * t * ((10.0 * d - 6.0 * speed) + t * ((-15.0 * d + 8.0 * speed) + t * (6.0 * d - 3.0 * speed))), 0.0, 1.0)
		for k in range(i + n + 1, _count):
			_weights[k * 2 + c] = to


func _after_bend() -> int:
	var row := _here()
	return row + 20 if _starts[row] - row >= REACH or _starts[row] >= _count else _ends[_starts[row]]


## Which half gets them beside him before the bend, 0: neither
func _reckon(his_side: int) -> int:
	var row := _here()
	var at := _starts[row]
	if at - row >= REACH or at >= _count - 5:
		return 0
	var inside := _sides[at]
	var bold := lerpf(-0.8, 1.0, who.overtaking_appetite) + (1.2 if is_gambling else 0.0)
	if inside != his_side and _comes_to(inside, at) < INSIDE_M + bold + (SURE_M if inside == side else 0.0):
		return inside
	if -inside != his_side and _comes_to(-inside, at) < OUTSIDE_M + bold + (SURE_M if -inside == side else 0.0):
		return -inside
	return 0


## He turns into the next bend: how far is he then ahead of me (m), if I take that half now?
func _comes_to(to_side: int, at: int) -> float:
	var i := _here()
	if (at - i) * STEP < other.at_m - at_m + 8.0 or i < 1:
		return INF
	var j := other._here()
	var t := (STEP * j - other.at_m) / maxf(other.car.get_speed(), 3.0)
	while j < at:                              # when is he there
		t += STEP / maxf(other._v[j], 3.0)
		j += 1
	var lane := _fast_right if to_side > 0 else _fast_left
	var share := sqrt(tires_left)
	var v := car.get_speed()
	var s := at_m
	while t > 0.0 and i < at + 30:             # and how far do I get until then
		var pull := minf(_numbers.pulls[0] / maxf(v, 5.0), _numbers.pulls[1] * holds) - _numbers.pulls[2] * v * v - GRAVITY * road.slopes[i]
		v = minf(lane[i] * share, sqrt(maxf(v * v + 4.0 * pull, 9.0)))
		t -= STEP / maxf(v, 3.0)
		s += STEP
		i += 1
	return at * STEP - s - t * v


## After both have driven: do they touch?
static func touch(a: RaceDriver, b: RaceDriver) -> void:
	a.knock_mps = 0.0
	b.knock_mps = 0.0
	if a.is_over() or b.is_over() or a._stands_s > 0.0 or b._stands_s > 0.0 or absf(a.at_m - b.at_m) >= TOUCH_M:
		return
	var hit := a.car.meet_car(b.car)
	if hit > 0.0:
		a.knock_mps = hit
		b.knock_mps = hit * a.car.get_mass() / b.car.get_mass()
