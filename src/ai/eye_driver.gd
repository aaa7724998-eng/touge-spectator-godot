class_name EyeDriver
extends NoteDriver

## Drives the new car by eye (tools/fight_school/four_eye.py, line by line): a line, a speed for every metre, and what hands and feet are used to
## do in a bend. No answers metre by metre: it looks a little ahead and steers. The four-wheel drift as the owner wants it: begun by the weight of the
## car, never by the hand brake; while the front tires are used up the right foot holds the angle, and the angle is the brake; when they hold again the
## hands take over.

const SLIDE: int = 17            # numbers for each bend, RoadNotes.slides: from, to, side | speed (already in the rows), turn in so many m before,
#                                  brake, let go over so many m, swing the other way, over so many m, tail, gas, foot, back, hands, front, place, course
const SEES_S: float = 0.12
const CALM_S: float = 0.50
const GRAVITY: float = 9.81
const WHEEL_RATE: float = 0.8    # rad/s at the front wheels (body.py)

var late_m: float = 0.0          # a mistake: hands and feet are so many metres late
var foot_steers: float = 0.0     # 1: the front tires are used up and the right foot steers, 0: the hands do
var _slides: PackedFloat32Array
var _which: int = -1
var _slid: float = 0.0
var _steer: float = 0.0
var _gas: float = 0.0
var _brake: float = 0.0


func stand(p_ahead_m: float = 0.0, p_lat_m: float = NAN) -> void:
	super.stand(p_ahead_m, p_lat_m)
	_slides = notes.slides
	_which = -1
	_slid = 0.0
	_steer = 0.0
	_gas = 0.0
	_brake = 0.0
	foot_steers = 0.0


func _at(m: float, column: int) -> float:
	var count := _rows.size() / RoadNotes.ROW
	var f := clampf((m - notes.first_m) / RoadNotes.STEP_M, 0.0, count - 1.001)
	var i := int(f) * RoadNotes.ROW + column
	return lerpf(_rows[i], _rows[i + RoadNotes.ROW], f - int(f))


func tick(delta: float) -> void:
	var z := car.z
	var s := at_m
	var v := maxf(car.get_speed(), 1.0)
	var beta := atan2(z[RealCar.ACROSS], z[RealCar.AHEAD])
	var f := s - late_m
	# the slide they are at: the last one they have begun to get ready for
	var j := maxi(_which, 0)
	while (j + 1) * SLIDE < _slides.size() and f >= _slides[(j + 1) * SLIDE] - _slides[(j + 1) * SLIDE + 4] - _slides[(j + 1) * SLIDE + 8]:
		j += 1
	if j != _which:
		_which = j
		_slid = 0.0
	var b := _slides.slice(j * SLIDE, (j + 1) * SLIDE)
	var x := b[0]
	var y := b[1]
	var side := b[2]
	var turn_at := x - b[4]
	var trail_m := b[6]
	var swing := b[7]
	var swing_m := b[8]
	var tail := b[9]
	var tail_out := -side * beta
	var far := maxf(CALM_S * v, 5.0)
	var away := side * b[15] * clampf((s - x + 15.0) / 15.0, 0.0, 1.0) * clampf((y + 10.0 - s) / 15.0, 0.0, 1.0)
	var off := lat_m - _at(s, 3) - away
	var way := direction_rad + beta - _at(s, 4)
	var bend := _at(s + SEES_S * v, 2) - off / (far * far) - way / far * 1.6
	var asks := bend * v * v / (GRAVITY * 0.95)
	var nose := atan2(z[RealCar.ACROSS] + car.front_m * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 1.0))
	var inside := turn_at <= f and f < y + 25.0
	# how far out the tail should be: comes in as the car turns, further if it runs wide, goes home at the end
	var want_tail := 0.0
	if inside:
		want_tail = clampf(tail * minf((f - turn_at) / 14.0, 1.0) + b[16] * maxf(-side * off, -1.0), 0.0, 1.5 * tail) * clampf((y - b[12] + 16.0 - s) / 16.0, 0.0, 1.0)
	# what the front tires still have to give decides who steers
	foot_steers = clampf((side * asks - 0.70) / 0.25, 0.0, 1.0) if inside and want_tail > 0.0 else 0.0
	var phi := 0.62 * asks * car.grabs_rad + 0.22 * (bend * v - z[RealCar.TURNING])
	var most := car.grabs_rad
	if inside:
		phi += 0.22 * b[13] * (beta + side * want_tail) * (1.0 - foot_steers if tail_out < want_tail else 1.0)
		_slid = maxf(_slid, minf(tail_out / (0.6 * tail), 1.0))
		var fresh := (1.0 - _slid) * clampf((turn_at + 34.0 - f) / 6.0, 0.0, 1.0)      # turning in: the front gets all it can hold until the tail has come
		most *= b[14]
		phi = phi * (1.0 - fresh) + fresh * side * most * minf((f - turn_at) / 4.0 + 0.1, 1.0)
	phi = clampf(phi, -most, most)
	if turn_at - swing_m <= f and f < turn_at:
		phi = phi * (1.0 - swing) - side * swing * car.grabs_rad * sin(PI * (f - turn_at + swing_m) / swing_m)
	var turns := WHEEL_RATE * delta
	var steer := minf(minf(maxf(maxf(nose + phi, _steer - turns), -FULL_LOCK), _steer + turns), FULL_LOCK)
	planned_mps = _at(f, 0)
	var ahead := maxf(0.10 * v, 2.0)
	var soon := _at(f + ahead, 0)
	var acc := (soon * soon - planned_mps * planned_mps) / 2.0 / ahead + 2.5 * (planned_mps - v)
	var left := sqrt(maxf(1.0 - pow(minf(absf(asks), 1.0), 2.0), 0.06))
	var fastest := maxf(maxf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]), maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3])) / v - 1.0
	var slowest := minf(minf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]), minf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3])) / v - 1.0
	var gas := clampf(0.25 + acc / 4.0, 0.0, 1.0) if acc > -0.4 else 0.0
	var brake := minf(-acc / 9.5, 1.0) if acc <= -0.4 else 0.0
	if inside:
		if f < turn_at + trail_m and _slid < 1.0:
			brake = b[5] * (1.0 - (f - turn_at) / trail_m) * (1.0 - _slid)      # once it is out the angle is the brake
			gas = 0.0
		else:
			brake = 0.0
			var goes_out := -side * (z[RealCar.G_SIDE] * GRAVITY / v - z[RealCar.TURNING])
			var holds := b[10] + b[11] * (want_tail - tail_out) - 0.25 * goes_out
			var eases := 1.0 - 0.85 * clampf((tail_out - want_tail - 0.03) / 0.12, 0.0, 1.0)
			var came := _slid >= 1.0 or f > turn_at + 34.0                # not before the weight has done it
			gas = foot_steers * holds + (1.0 - foot_steers) * maxf(gas, 0.35 if want_tail > 0.0 else 0.0) * eases if came else 0.0
	elif not car.drives_front():
		gas = minf(gas, maxf(1.15 * left, 0.15))
	if want_tail == 0.0:
		gas *= 1.0 - clampf((fastest - HOLDS) / LETS_GO, 0.0, 1.0)
	brake *= 1.0 - clampf((-slowest - HOLDS) / LETS_GO, 0.0, 1.0)
	if not launched:           # off the line: the foot holds the wheels just loose
		steer = clampf((_at(s, 3) - lat_m) * 0.1 - direction_rad, -0.2, 0.2)
		gas = clampf(1.0 - (maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) - v - LAUNCH_SLIP) * 0.4, 0.25, 1.0)
		_gas = gas
		brake = 0.0
	if at_m > finish_m:
		gas = 0.0
		brake = STOPS_WITH
	# a foot moves, it does not jump
	var quick := delta * 120.0
	gas = minf(minf(maxf(maxf(gas, _gas - 0.06 * quick), 0.0), _gas + 0.05 * quick), 1.0)
	brake = minf(minf(maxf(maxf(brake, _brake - 0.06 * quick), 0.0), _brake + 0.08 * quick), 1.0)
	_steer = steer
	_gas = gas
	_brake = brake
	if z[RealCar.SLIPS] == 0.0 and z[RealCar.NO_DRIVE] <= 0.0:
		var now := int(z[RealCar.GEAR])
		var revs := (z[RealCar.WHEEL + 2] + z[RealCar.WHEEL + 3]) / 2.0 * car.get_rpm_per_mps()
		var gear := int(_rows[mini(int((s - notes.first_m) / RoadNotes.STEP_M) + 1, _rows.size() / RoadNotes.ROW - 1) * RoadNotes.ROW + 9])
		if now < car.gears.size() - 1 and gas > 0.3 and ((gear > now and revs * car.gears[now] > car.up_from_rpm) or revs * car.gears[now] > car.up_at_rpm):
			z[RealCar.GEAR] = now + 1
			z[RealCar.NO_DRIVE] = SHIFT_S
			car.z = z
		elif gear < now and revs * car.gears[gear] < car.down_to_rpm and launched:
			z[RealCar.GEAR] = gear
			car.z = z
	car.step(SUBSTEPS, delta / SUBSTEPS, steer, gas, brake, 0.0, 0.0, road.slope_at(at_m), road.heading_at(at_m))
	launched = launched or car.get_speed() > NOTES_FROM_MPS
	wall_mps = 0.0
	var reach := car.half_width + car.tail_m * absf(sin(direction_rad)) + 0.3
	if absf(lat_m) + reach > road.width_at(at_m) / 2.0:
		wall_mps = car.meet_wall(road, at_m)
	var place := road.find(car.z[RealCar.X], car.z[RealCar.Y], car.z[RealCar.HEADING], at_m)
	at_m = place.x
	lat_m = place.y
	direction_rad = place.z
