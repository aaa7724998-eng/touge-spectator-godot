class_name RaceDriver
extends NoteDriver

## Somebody who races, made for the eye. Where the car is on the road is worked out by RoadDuel for both together; this one knows the road and the car
## (the line, how fast every metre could be driven alone: RoadSkill, learned with the real physics), and gives the car the angle, wheels, pedals and the
## weight of the body that go with it. No tires are reckoned here, so nothing can wag, and nobody ever runs into somebody.

const STEP: float = 2.0
const BRAKES: float = 0.80               # share of the grip they dare to brake with
const FASTEST: float = 75.0
const STRANGER: float = 0.94             # of the grip: who has never been on this road
const FEELS_M: float = 50.0              # how fast somebody is somewhere is seen over so many metres before and after
const DISCS_START_C: float = 150.0

# the tail
const HAIRPIN: float = 0.020              # 1/m: from here a bend is one to be sideways in
const COMES_M: float = 20.0               # the tail begins to come round so far before the bend, on the brakes ...
const COMES_IN_M: float = 24.0            # ... and is out after so many metres
const GOES_M: float = 14.0                # it begins to come back so far before the end of the bend ...
const GOES_IN_M: float = 34.0             # ... and is straight after so many metres
const SWINGS: float = 0.12                # a little to the other side first: the weight goes over
const LINKS_M: float = 90.0               # bends closer together than this are one long slide for who can do it
const PIVOT_M: float = 0.6                # the nose stays on the line, the tail goes out
const HANDS: float = 0.35                 # so much of the angle the front wheels turn against it: near straight ahead, gas steers
const SMOKES_FROM: float = 1.15           # of `rub`: a tail that is out is always seen to smoke
const WALL_M: float = 0.15                # so close the body gets to the barrier
const NODS: float = 0.65                  # of what it leans
const SPRING: float = 11.0                # rad/s of the body on its springs, for a car that leans SOFT_DEG; less is stiffer
const SOFT_DEG: float = 3.0
const DAMPS: float = 0.45
const WEARS: float = 3.5e-4               # of a tire for every metre, by how hard it works

const FOLLOWS_NEAR_S: float = 0.41        # the best follow this close, the shakiest that far back: concentration, nerve and feeling for the car
const FOLLOWS_FAR_S: float = 0.74
const FOLLOWS_WORST: float = 0.64
const FOLLOWS_BEST: float = 0.95
# the drain covers of Akina: only who aims for them, and only downhill
const DRAIN_BEND: float = 0.035          # 1/m of the road
const DRAIN_CATCHES_M: float = 2.3       # from the barrier to the middle of the car: the inside wheels are in the drain
const DRAIN_CARRIES: float = 0.40
const HOOKS_IN_S: float = 0.45

var who: DriverProfile
var skill: RoadSkill
var other: RaceDriver = null
var pivots_m: float = PIVOT_M
var damps: float = DAMPS
var front_m: float = 2.1                  # the body as it is drawn, from the middle of the car: nose,
var back_m: float = 2.2                   # tail with the pipes,
var half_m: float = 0.87                  # and side
var leans: float = deg_to_rad(2.6)        # rad per g (VehicleSpec.leans_deg)
var links: PackedFloat64Array = PackedFloat64Array()     # where one slide flows into the next
var follows_s: float = FOLLOWS_FAR_S       # as close behind somebody as he dares to drive
var level: float = 0.0               # nerves: 0 calm, 1 too much
var ahead_s: float = INF             # to the car in front; INF: nobody there
var behind_s: float = INF
var side: int = 0                    # the half they keep to: 1 right, -1 left, 0 the own line
var near: bool = false
var is_dark: bool = false            # attacks without lights
var is_gambling: bool = false        # near the end, behind, everything on one card
var is_hooked: bool = false          # wheels in the drain
var grid_m: float = 0.0              # where they stand before the start
var hooks_from_m: float = INF         # the drain they are going for
var hooks_to_m: float = INF
var told: Array[Array] = []           # [id, key]: what the spectators should hear about, taken away by TougeVehicle
var is_on_grid: bool = false         # RoadDuel has not seen that yet

var _rng: RandomNumberGenerator
var _numbers: CarNumbers
var _count: int = 0
var _curv: PackedFloat64Array = PackedFloat64Array()
var _own: PackedFloat64Array = PackedFloat64Array()
var _right: PackedFloat64Array = PackedFloat64Array()
var _left: PackedFloat64Array = PackedFloat64Array()
var _grip: PackedFloat64Array = PackedFloat64Array()
var _grip_sliding: PackedFloat64Array = PackedFloat64Array()
var _v: PackedFloat64Array = PackedFloat64Array()            # how fast, alone
var _alone_s: PackedFloat64Array = PackedFloat64Array()      # when they would be there, alone
var _drains: PackedByteArray = PackedByteArray()             # 1: here they put the inside wheels into the drain
var _angles: PackedFloat64Array = PackedFloat64Array()
var _hook: float = 0.0
var _speed: float = 0.0
var _path: float = 0.0
var _before: Vector2 = Vector2.INF


func _init(p_who: DriverProfile, numbers: CarNumbers, p_skill: RoadSkill, query: TrackQueryService, rng: RandomNumberGenerator) -> void:
	who = p_who
	skill = p_skill
	_rng = rng
	_numbers = numbers
	follows_s = remap(clampf((who.focus + who.composure_under_pressure + who.car_feel) / 3.0, FOLLOWS_WORST, FOLLOWS_BEST), FOLLOWS_WORST, FOLLOWS_BEST, FOLLOWS_FAR_S, FOLLOWS_NEAR_S)
	var made := RoadNotes.new()
	made.car = numbers.car
	made.gears = numbers.gears
	made.curve_x = numbers.curve_x
	made.curve_y = numbers.curve_y
	made.rows.resize(RoadNotes.ROW * 2)
	_learn(query)
	super(made, query)
	_reckon_alone()
	_let_the_tail_out()


func _learn(query: TrackQueryService) -> void:
	_count = skill.count
	for each: PackedFloat64Array in [_curv, _own, _right, _left, _grip, _grip_sliding, _v]:
		each.resize(_count)
	var data: PackedByteArray = skill.cars[_numbers.vehicle_id]
	for i in range(_count):
		var at := i * RoadSkill.NUMBERS * 2
		_curv[i] = query.curvature_at(i * STEP)
		_own[i] = data.decode_s16(at) / 5000.0
		_grip[i] = data.decode_s16(at + 2) / 1000.0
		_grip_sliding[i] = data.decode_s16(at + 8) / 1000.0
		_right[i] = skill.halves.decode_s16(i * 2) / 5000.0
		_left[i] = skill.halves.decode_s16((_count + i) * 2) / 5000.0
	_find_drains(query)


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


func _bend_of(line: PackedFloat64Array, i: int) -> float:
	var l := maxi(i - 1, 0)
	var r := mini(i + 1, _count - 1)
	return (_curv[i] + (line[r] - 2.0 * line[i] + line[l]) / (STEP * STEP)) / maxf(1.0 - _curv[i] * line[i], 0.3)


func _dares() -> float:
	var knows := 1.0 if who.home_pass_id == skill.track_id else lerpf(STRANGER, 1.0, who.learns_roads)
	return lerpf(0.955, 1.0, clampf((who.car_feel - 0.6) / 0.35, 0.0, 1.0)) * knows


func _holds_out_s() -> float:
	return lerpf(25.0, 175.0, clampf((who.composure_under_pressure - 0.4) / 0.55, 0.0, 1.0))


## How fast can they drive every metre, with nobody else there?
func _reckon_alone() -> void:
	var share := skill.holds * _dares() * RealCar.G
	var power := _numbers.pulls[0]
	var hold := _numbers.pulls[1] / RealCar.G
	var air := _numbers.pulls[2]
	var brakes := 0.92 * car.get_brake_g()
	var room := PackedFloat64Array()
	var bends := PackedFloat64Array()
	for i in range(_count):
		room.append(maxf(_grip[i], _grip_sliding[i]) * share)
		bends.append(_bend_of(_own, i))
		_v[i] = minf(sqrt(room[i] / maxf(absf(bends[i]), 1e-4)), FASTEST)
	_v[0] = 3.0
	for i in range(_count - 1):
		var now := _v[i]
		var used := now * now * bends[i] / room[i]
		var pull := minf(power / now, hold * room[i] * sqrt(maxf(1.0 - used * used, 0.0))) - air * now * now - RealCar.G * road.slopes[i]
		_v[i + 1] = minf(_v[i + 1], sqrt(maxf(now * now + 4.0 * pull, 9.0)))
	for i in range(_count - 2, -1, -1):
		var next := _v[i + 1]
		var used := next * next * bends[i] / room[i]
		_v[i] = minf(_v[i], sqrt(next * next + 4.0 * maxf(minf(BRAKES * room[i] * sqrt(maxf(1.0 - used * used, 0.0)), brakes) - RealCar.G * road.slopes[i], RealCar.G * 0.3)))
	_alone_s.resize(_count)
	_alone_s[0] = 0.0
	for i in range(1, _count):
		_alone_s[i] = _alone_s[i - 1] + 2.0 * STEP / (_v[i] + _v[i - 1])


## Seconds they need for a metre around here
func get_slowness(s: float) -> float:
	var a := clampi(int((s - FEELS_M) / STEP), 0, _count - 2)
	var b := clampi(int((s + FEELS_M) / STEP), a + 1, _count - 1)
	return (_alone_s[b] - _alone_s[a]) / ((b - a) * STEP) * (1.0 + 0.3 * (1.0 - tires_left) + 0.015 * level)


## Seconds from here to there, alone
func get_time_between(from_m: float, to_m: float) -> float:
	return _alone_s[clampi(int(to_m / STEP), 0, _count - 1)] - _alone_s[clampi(int(from_m / STEP), 0, _count - 1)]


## How far they let the tail out, metre by metre. Takumi only downhill all the way
func _let_the_tail_out() -> void:
	_angles.resize(_count)
	_angles.fill(0.0)
	var most_rad := deg_to_rad(who.slide_deg) * (0.6 if skill.direction == RaceRule.Direction.UPHILL else 1.0) * lerpf(1.35, 1.0, clampf((skill.holds - 0.5) / 0.4, 0.0, 1.0))
	most_rad = minf(most_rad, deg_to_rad(34.0))
	var bends: Array[Vector3] = []            # from, to, how far
	var i := 0
	while i < _count:
		if absf(_curv[i]) < HAIRPIN:
			i += 1
			continue
		var a := i
		var tightest := 0.0
		while i < _count and absf(_curv[i]) >= HAIRPIN:
			tightest = maxf(tightest, absf(_curv[i]))
			i += 1
		bends.append(Vector3(a * STEP, i * STEP, most_rad * lerpf(0.45, 1.0, clampf((tightest - HAIRPIN) / 0.045, 0.0, 1.0)) * signf(_curv[a])))
	links.clear()
	var links_in := false
	for n in range(bends.size()):
		var bend := bends[n]
		var most := bend.z
		var from := bend.x - COMES_M
		var comes := COMES_IN_M
		var back := bend.y - GOES_M
		var goes := GOES_IN_M
		if links_in:                          # still sideways from the one before: over in one go, with no straight wheel in between
			var middle := (bends[n - 1].y + bend.x) / 2.0
			from = middle - LINKS_M / 2.0
			comes = bend.x + 6.0 - from
		var linked := false
		if n + 1 < bends.size() and who.own_moves.has(&"linked"):
			var free := bends[n + 1].x - bend.y
			linked = bends[n + 1].z * most < 0.0 and free > 14.0 and free < LINKS_M
			if linked:
				goes = (bend.y + bends[n + 1].x) / 2.0 + LINKS_M / 2.0 - back
				links.append(bend.y)
		for j in range(maxi(int(from / STEP) - 14, 0), mini(int((back + goes) / STEP) + 2, _count)):
			var s := j * STEP
			var out := smoothstep(from, from + comes, s) * (1.0 - smoothstep(back, back + goes, s))
			var swing := 0.0 if links_in else smoothstep(from - 24.0, from - 8.0, s) * (1.0 - smoothstep(from - 8.0, from + 8.0, s))
			_angles[j] += most * (out - SWINGS * swing)
		links_in = linked
	for j in range(_count):                   # two bends close together: never more than one of them asks for
		_angles[j] = clampf(_angles[j], -most_rad, most_rad)


# On the grid -------------------------------------------------------------------------------------------------------------------------------------

func stand(_p_ahead_m: float = 0.0, _p_lat_m: float = NAN) -> void:
	line_up(0.0, 0)


## p_ahead_m: in front of somebody on the grid. p_side: which half of the road when they stand side by side, else 0
func line_up(p_ahead_m: float, p_side: int) -> void:
	side = p_side
	level = 0.0
	near = false
	is_dark = false
	is_gambling = false
	is_hooked = false
	_hook = 0.0
	hooks_from_m = INF
	hooks_to_m = INF
	told.clear()
	is_on_their_own = false
	tires_left = 1.0
	launched = false
	wall_mps = 0.0
	ahead_s = INF
	behind_s = INF
	grid_m = notes.first_m + p_ahead_m
	is_on_grid = true
	at_m = grid_m
	lat_m = lane_at(at_m, 1.0 if side == 0 else 0.0, 1.0 if side == 1 else 0.0)
	direction_rad = 0.0
	_speed = 0.0
	_path = 0.0
	_before = Vector2.INF
	car.stand(road.point_at(at_m, lat_m), road.heading_at(at_m))
	car.z[RealCar.REVS] = LAUNCH_RPM
	car.rpm = LAUNCH_RPM
	for i in range(4):
		car.z[RealCar.DISC + i] = DISCS_START_C


func is_over() -> bool:
	return at_m > road.length_m - 4.0


# To look at --------------------------------------------------------------------------------------------------------------------------------------

func angle_at(s: float) -> float:
	var f := clampf(s / STEP, 1.0, _count - 3.001)
	var i := int(f)
	return cubic_interpolate(_angles[i], _angles[i + 1], _angles[i - 1], _angles[i + 2], f - i)


## own: how much of their own line, right: how much of the right half; the rest is the left half
func lane_at(s: float, own: float, right: float) -> float:
	var f := clampf(s / STEP, 1.0, _count - 3.001)
	var i := int(f)
	var t := f - i
	var sum := 0.0
	for each: Array in [[_own, own], [_right, right], [_left, 1.0 - own - right]]:
		var line: PackedFloat64Array = each[0]
		sum += cubic_interpolate(line[i], line[i + 1], line[i - 1], line[i + 2], t) * float(each[1])
	return sum


## How far that would be into the barrier, metres; below 0 there is room
func get_over(s: float, lane: float, calm: float) -> float:
	var angle := angle_at(s) * (1.0 - calm)
	return absf(lane - pivots_m * sin(angle)) - (road.width_at(s) / 2.0 - WALL_M - car.half_width * cos(angle) - car.tail_m * absf(sin(angle)))


## Here you are now. calm: 0..1, how much of the angle is kept back because somebody is beside
func show_at(s: float, lane: float, calm: float, delta: float) -> void:
	var z := car.z
	var angle := angle_at(s) * (1.0 - calm)
	at_m = s
	lat_m = lane - pivots_m * sin(angle)
	var room := road.width_at(s) / 2.0 - WALL_M - car.half_width * cos(angle) - car.tail_m * absf(sin(angle))
	is_hooked = s > hooks_from_m and s < hooks_to_m
	_hook = move_toward(_hook, 1.0 if is_hooked else 0.0, delta / HOOKS_IN_S)
	if _hook > 0.0:
		lat_m = lerpf(lat_m, signf(curve_at(s)) * room, smoothstep(0.0, 1.0, _hook))
	lat_m = clampf(lat_m, -room, room)
	var at := road.point_at(s, lat_m)
	if _before != Vector2.INF:
		var went := road.point_at(s, lane) - _before
		var speed := went.length() / delta
		var gains := (speed - _speed) / delta if _speed > 0.0 else 0.0
		_speed = speed
		var heading := road.heading_at(s)
		var path := wrapf(went.angle() - heading, -PI, PI) if speed > 1.0 else 0.0
		_path = lerpf(_path, path, 1.0 - exp(-delta * 8.0))
		direction_rad = _path + angle
		_move_body(gains, angle, delta)
	_before = road.point_at(s, lane)
	z[RealCar.X] = at.x
	z[RealCar.Y] = at.y
	z[RealCar.HEADING] = road.heading_at(s) + direction_rad
	z[RealCar.AHEAD] = _speed * cos(angle)
	z[RealCar.ACROSS] = -_speed * sin(angle)
	z[RealCar.TIME] += delta
	z[RealCar.NO_DRIVE] = maxf(z[RealCar.NO_DRIVE] - delta, 0.0)
	launched = true


## The body as it is drawn: how far it goes from the middle
func measure(shape: Dictionary) -> void:
	front_m = float(shape["length"]) / 2.0 + 0.03
	back_m = float(shape["length"]) / 2.0 + 0.11
	half_m = float(shape["width"]) / 2.0 + 0.03


## Where the middle of the car would be, and which way it would point, on their own line: x, y, heading
func pose_at(s: float) -> Vector3:
	var angle := angle_at(s)
	var lane := lane_at(s, 1.0, 0.0)
	var at := road.point_at(s, lane - pivots_m * sin(angle))
	var path := atan2((lane_at(s + 1.0, 1.0, 0.0) - lane_at(s - 1.0, 1.0, 0.0)) / 2.0, maxf(1.0 - curve_at(s) * lane, 0.3))
	return Vector3(at.x, at.y, road.heading_at(s) + path + angle)


## Pedals, wheels, rubber and the weight of the body
func _move_body(gains: float, angle: float, delta: float) -> void:
	var z := car.z
	var bend := curve_at(at_m)
	var slides := absf(angle) / deg_to_rad(28.0)
	var soft := 1.0 - exp(-delta * 9.0)
	var brakes := clampf((-gains - 1.5) / 7.0, 0.0, 1.0)
	var gas := clampf((gains + 1.0) / 4.0, 0.0, 1.0)
	if slides > 0.25 and brakes < 0.1:
		gas = maxf(gas, 0.45)
	z[RealCar.BRAKE] = lerpf(z[RealCar.BRAKE], brakes, soft)
	z[RealCar.GAS] = lerpf(z[RealCar.GAS], gas, soft)
	z[RealCar.STEER] = lerpf(z[RealCar.STEER], clampf(bend * car.wheelbase_m * 1.25 - angle * HANDS, -0.55, 0.55), soft)
	z[RealCar.G_AHEAD] = lerpf(z[RealCar.G_AHEAD], gains / RealCar.G, soft)
	z[RealCar.G_SIDE] = lerpf(z[RealCar.G_SIDE], _speed * _speed * bend / RealCar.G, soft)
	_swing(RealCar.NOSE, -z[RealCar.G_AHEAD] * leans * NODS, delta)
	_swing(RealCar.LEAN, clampf(z[RealCar.G_SIDE], -1.3, 1.3) * leans, delta)
	for i in range(4):
		var is_rear := i >= 2
		car.rub[i] = clampf(0.35 + absf(z[RealCar.G_SIDE]) * 0.3 + slides * (1.45 if is_rear else 0.75), 0.0, 2.4)
		z[RealCar.WHEEL + i] = _speed * (1.0 + (0.22 * slides * z[RealCar.GAS] if is_rear else 0.0))
	_rub_off(delta)
	_shift()
	z[RealCar.BOOST] = lerpf(z[RealCar.BOOST], z[RealCar.GAS], 1.0 - exp(-delta * 3.0))


func _swing(what: int, to: float, delta: float) -> void:
	var speed := what + 1
	var spring := SPRING * sqrt(deg_to_rad(SOFT_DEG) / leans)
	car.z[speed] += (spring * spring * (to - car.z[what]) - 2.0 * damps * spring * car.z[speed]) * delta
	car.z[what] += car.z[speed] * delta


func _shift() -> void:
	var gear := int(car.z[RealCar.GEAR])
	var turns := car.z[RealCar.WHEEL + 2] / car._p[29] * 60.0 / TAU * car._p[26]
	var revs := turns * car.gears[gear]
	if revs > car.up_at_rpm * 0.97 and gear < car.gears.size() - 1:
		gear += 1
		car.z[RealCar.NO_DRIVE] = 0.2
	elif gear > 0 and turns * car.gears[gear - 1] < car.up_at_rpm * 0.80:
		gear -= 1
	car.z[RealCar.GEAR] = gear
	car.rpm = lerpf(car.rpm, maxf(turns * car.gears[gear], 1200.0), 0.12)


func curve_at(s: float) -> float:
	var f := clampf(s / STEP, 0.0, _count - 1.001)
	return lerpf(_curv[int(f)], _curv[int(f) + 1], f - int(f))


## What the bars on the screen show: rubber that goes, discs that get hot
func _rub_off(delta: float) -> void:
	var z := car.z
	if not car.wears():
		return
	for i in range(4):
		z[RealCar.RUBBED_OFF + i] += WEARS * _speed * delta * car.rub[i] * car.rub[i] * car._p[30] * 1e6
		z[RealCar.DISC + i] += (z[RealCar.BRAKE] * _speed * (1.5 if i < 2 else 1.0) - 0.035 * (z[RealCar.DISC + i] - 60.0)) * delta
	tires_left = car.get_left().x


func is_sliding() -> bool:
	return absf(car.get_angle()) > 0.2


## For the people who watch: what is this one doing about the other one? "" nothing special
func get_words() -> String:
	if other == null:
		return ""
	if absf(other.at_m - at_m) < 4.0 and launched:
		return "TEST_DRIVE_BESIDE"
	if side == 0:
		return ""
	return "TEST_DRIVE_ATTACKS" if other.at_m > at_m else "TEST_DRIVE_GUARDS"
