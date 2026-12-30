class_name ShowDriver
extends RaceDriver

## A car that is shown, not reckoned out: ShowDuel says where on the road it is, this gives it the angle, the wheels, the pedals and the weight of the body
## that somebody who drives like that would have. No tires in here. Everything runs on curves without kinks, so nothing can wag.

const HAIRPIN: float = 0.020              # 1/m: from here a bend is one to be sideways in
const COMES_M: float = 20.0               # the tail begins to come round so far before the bend, on the brakes ...
const COMES_IN_M: float = 24.0            # ... and is out after so many metres
const GOES_M: float = 14.0                # it begins to come back so far before the end of the bend ...
const GOES_IN_M: float = 34.0             # ... and is straight after so many metres
const SWINGS: float = 0.12                # a little to the other side first: the weight goes over
const PIVOT_M: float = 0.6                # the nose stays on the line, the tail goes out
const HANDS: float = 0.35                 # so much of the angle the front wheels turn against it: near straight ahead, gas steers
const SMOKES_FROM: float = 1.15            # of `rub`: a tail that is out is always seen to smoke
const WALL_M: float = 0.15                 # so close the body gets to the barrier
const LEANS: float = 0.075                # rad per g
const NODS: float = 0.050
const SPRING: float = 11.0                # rad/s of the body on its springs
const DAMPS: float = 0.45

var most_rad: float = 0.0                 # their angle in a hairpin
var goes_inside: bool = false
var _angles: PackedFloat64Array = PackedFloat64Array()
var _speed: float = 0.0
var _path: float = 0.0
var _before: Vector2 = Vector2.INF


## p_most_deg: how far this one lets the tail out in a hairpin
func prepare(p_most_deg: float) -> void:
	most_rad = deg_to_rad(p_most_deg)
	_angles.resize(_count)
	_angles.fill(0.0)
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
		var way := signf(_curv[a])
		var most := most_rad * lerpf(0.45, 1.0, clampf((tightest - HAIRPIN) / 0.045, 0.0, 1.0)) * way
		var from := a * STEP - COMES_M
		var back := i * STEP - GOES_M
		for j in range(maxi(int(from / STEP) - 14, 0), mini(int((back + GOES_IN_M) / STEP) + 2, _count)):
			var s := j * STEP
			var out := smoothstep(from, from + COMES_IN_M, s) * (1.0 - smoothstep(back, back + GOES_IN_M, s))
			var swing := smoothstep(from - 24.0, from - 8.0, s) * (1.0 - smoothstep(from - 8.0, from + 8.0, s))
			_angles[j] += most * (out - SWINGS * swing)


func angle_at(s: float) -> float:
	var f := clampf(s / STEP, 1.0, _count - 2.001)
	var i := int(f)
	return cubic_interpolate(_angles[i], _angles[i + 1], _angles[i - 1], _angles[mini(i + 2, _count - 1)], f - i)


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


## Here you are now. calm: 0..1, how much of the angle is kept back because somebody is beside
func show_at(s: float, lane: float, calm: float, delta: float) -> void:
	var z := car.z
	var angle := angle_at(s) * (1.0 - calm)
	at_m = s
	lat_m = lane - PIVOT_M * sin(angle)
	var room := road.width_at(s) / 2.0 - WALL_M - car.half_width * cos(angle) - car.tail_m * absf(sin(angle))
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
	z[RealCar.G_AHEAD] = lerpf(z[RealCar.G_AHEAD], gains / GRAVITY, soft)
	z[RealCar.G_SIDE] = lerpf(z[RealCar.G_SIDE], _speed * _speed * bend / GRAVITY, soft)
	_swing(RealCar.NOSE, -z[RealCar.G_AHEAD] * NODS, delta)
	_swing(RealCar.LEAN, clampf(z[RealCar.G_SIDE], -1.3, 1.3) * LEANS, delta)
	for i in range(4):
		var is_rear := i >= 2
		car.rub[i] = clampf(0.35 + absf(z[RealCar.G_SIDE]) * 0.3 + slides * (1.45 if is_rear else 0.75), 0.0, 2.4)
		z[RealCar.WHEEL + i] = _speed * (1.0 + (0.22 * slides * z[RealCar.GAS] if is_rear else 0.0))
	_shift()
	z[RealCar.BOOST] = lerpf(z[RealCar.BOOST], z[RealCar.GAS], 1.0 - exp(-delta * 3.0))


func _swing(what: int, to: float, delta: float) -> void:
	var speed := what + 1
	car.z[speed] += (SPRING * SPRING * (to - car.z[what]) - 2.0 * DAMPS * SPRING * car.z[speed]) * delta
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


func is_sliding() -> bool:
	return absf(car.get_angle()) > 0.2


func is_inside() -> bool:
	return goes_inside
