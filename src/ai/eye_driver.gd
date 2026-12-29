class_name EyeDriver
extends NoteDriver

## Drives the new car by eye (tools/fight_school/four_eye.py, line by line): a line, a speed for every metre, and what hands and feet are used to
## do in a bend. No answers metre by metre: it looks a little ahead and steers. The four-wheel drift as the owner wants it: the line of grip with a
## slip angle, front and rear tires at their best at once. Trail braking brings the tail out, never the hand brake; then the angle is the brake; while
## the front tires are used up the right foot holds the angle; when they hold again the hands take over.

const SLIDE: int = 18            # numbers for each bend, RoadNotes.slides: from, to, side | speed (already in the rows), turn in so many m before,
#                                  trail braking, over so many m, swing the other way, over so many m, slip of the rear tires, gas, foot, back, hands,
#                                  front, quick (m), loose, deep (m)
const NO_SLIDE: PackedFloat32Array = [1e9, 1e9, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0]
const WIDE_M: float = 0.45       # beside the line on the outside of a bend: from here on they lift
const SCARED: float = 0.15       # rad the rear tires slip: from there somebody who grips begins to catch the car
const SEES_S: float = 0.12
const CALM_S: float = 0.50
const GRAVITY: float = 9.81
const WHEEL_RATE: float = 0.8    # rad/s at the front wheels (body.py)

var late_m: float = 0.0          # a mistake: hands and feet are so many metres late
var foot_steers: float = 0.0     # 1: the front tires are used up and the right foot steers, 0: the hands do
var catches: bool = false        # catches a tail that comes out against their will. Not in the laps of the test drive: they were practised without
var may_slide: bool = true       # false: somebody is beside them, there is room for one car only
var holds: float = 1.0           # how good road and rubber are against dry asphalt and new tires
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


func _gear_at(s: float) -> int:
	return int(_rows[mini(int((s - notes.first_m) / RoadNotes.STEP_M) + 1, _rows.size() / RoadNotes.ROW - 1) * RoadNotes.ROW + 9])


## How far down the foot may go here, when the bend leaves `left` of the grip
func _most_gas(_s: float, left: float) -> float:
	return maxf(1.15 * left, 0.15) if not car.drives_front() else 1.0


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
	var b := _slides.slice(j * SLIDE, (j + 1) * SLIDE) if not _slides.is_empty() else NO_SLIDE
	var x := b[0]
	var y := b[1]
	var side := b[2]
	var turn_at := x - b[4]
	var trail_m := b[6]
	var swing := b[7]
	var swing_m := b[8]
	var tail := b[9]
	# how far the rear tires themselves slip sideways: in a tight bend the middle of the car points elsewhere, by 6 degrees in a hairpin
	var tail_out := -side * atan2(z[RealCar.ACROSS] - (car.wheelbase_m - car.front_m) * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 1.0))
	var rear := (car.rub[2] + car.rub[3]) / 2.0
	var far := maxf(CALM_S * v, 5.0)
	var off := lat_m - _at(s, 3)
	var way := direction_rad + beta - _at(s, 4)
	var bend := _at(s + SEES_S * v, 2) - off / (far * far) - way / far * 1.6
	var asks := bend * v * v / (GRAVITY * 0.95 * holds)
	var nose := atan2(z[RealCar.ACROSS] + car.front_m * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 1.0))
	var inside := may_slide and turn_at <= f and f < y + 25.0
	# how far out the tail should be: comes in as the car turns, goes home at the end
	var want_tail := 0.0
	if inside:
		want_tail = tail * minf((f - turn_at) / 14.0, 1.0) * clampf((y - b[12] + 16.0 - s) / 16.0, 0.0, 1.0)
	# what the front tires still have to give decides who steers
	foot_steers = clampf((side * asks - 0.70) / 0.25, 0.0, 1.0) if inside and want_tail > 0.0 else 0.0
	var phi := 0.62 * asks * car.grabs_rad + 0.22 * (bend * v - z[RealCar.TURNING])
	var most := car.grabs_rad
	if inside:
		phi += 0.22 * b[13] * side * (want_tail - tail_out) * (1.0 - foot_steers if tail_out < want_tail else 1.0)
		if rear >= 1.05 and tail_out > 0.1:        # the rear tires are past their best and the tail is out: the weight has done it
			_slid = 1.0
		var fresh := clampf((turn_at + b[15] - f) / 3.0, 0.0, 1.0) * (1.0 - _slid)
		phi = phi * (1.0 - fresh) + fresh * side * b[14] * car.grabs_rad
		most *= b[14]
	phi = clampf(phi, -most, most)
	if may_slide and turn_at - swing_m <= f and f < turn_at:
		phi = phi * (1.0 - swing) - side * swing * car.grabs_rad * sin(PI * (f - turn_at + swing_m) / swing_m)
	# nobody meant the tail to come out: hands off the bend, foot off the brake
	var scared := clampf((absf(tail_out) - SCARED) / 0.12, 0.0, 1.0) if catches and want_tail == 0.0 else 0.0
	phi *= 1.0 - scared
	var turns := WHEEL_RATE * delta
	var steer := minf(minf(maxf(maxf(nose + phi, _steer - turns), -FULL_LOCK), _steer + turns), FULL_LOCK)
	# later on the brake than the bend asks for: that speed is braked off inside it
	var m := f - b[17] * clampf((x + 5.0 - f) / 5.0, 0.0, 1.0) if may_slide and f > x - 90.0 and f < y else f
	# the nose pushes out of the bend: lift, before the barrier does it
	var wide := 0.0
	if catches and want_tail == 0.0 and absf(bend) > 0.004:
		var turning := signf(_at(s, 2))
		wide = clampf((-turning * off - WIDE_M) / 1.0, 0.0, 1.0) * clampf((-turning * way + 0.03) / 0.04, 0.0, 1.0)
	planned_mps = maxf(_at(m, 0) * (1.0 - 0.18 * wide) - holds_mps, 0.0)
	var ahead := maxf(0.10 * v, 2.0)
	var soon := maxf(_at(m + ahead, 0) * (1.0 - 0.18 * wide) - holds_mps, 0.0)
	var acc := (soon * soon - planned_mps * planned_mps) / 2.0 / ahead + 2.5 * (planned_mps - v)
	var left := sqrt(maxf(1.0 - pow(minf(absf(asks), 1.0), 2.0), 0.06))
	var fastest := maxf(maxf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]), maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3])) / v - 1.0
	var slowest := minf(minf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]), minf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3])) / v - 1.0
	var gas := clampf(0.25 + acc / 4.0, 0.0, 1.0) if acc > -0.4 else 0.0
	var brake := minf(-acc / 9.5 / brakes_left, 1.0) if acc <= -0.4 else 0.0
	if inside:
		# once the weight has brought the tail out the angle takes over from the brake: a foot still on it keeps the front tires busy
		var stays := 1.0
		if _slid >= 1.0:
			stays = clampf((tail_out / maxf(want_tail, 0.01) - 0.6) / 0.4, 0.0, 1.0) * (1.0 - clampf((tail_out - want_tail) / 0.10, 0.0, 1.0))
		if f < turn_at + trail_m and stays > 0.0:
			# trail braking: what the front tires do not need for turning they brake with
			var used_up := minf(absf(z[RealCar.G_SIDE]), 0.97)
			brake = b[5] * sqrt(1.0 - used_up * used_up) * minf((turn_at + trail_m - f) / 5.0, 1.0) * clampf((v - _at(f, 0) + 0.5) / 1.5, 0.0, 1.0) * stays
			gas = 0.0
		else:
			brake = 0.0
			var goes_out := -side * (z[RealCar.G_SIDE] * GRAVITY / v - z[RealCar.TURNING])
			var holds := b[10] + b[11] * (want_tail - tail_out) - 0.25 * goes_out
			var eases := 1.0 - 0.85 * clampf((tail_out - want_tail - 0.03) / 0.12, 0.0, 1.0)
			var came := _slid >= 1.0 or f > (x + y) / 2.0                # not before the weight has done it
			var grabs := 1.0 - clampf((rear - b[16]) / 0.8, 0.0, 1.0)        # a rear tire past its best holds less: the foot feels it
			gas = foot_steers * holds * grabs + (1.0 - foot_steers) * maxf(gas, 0.35 if want_tail > 0.0 else 0.0) * eases * grabs if came else 0.0
	else:
		gas = minf(gas, _most_gas(s, left))
	brake *= 1.0 - 0.8 * scared
	if want_tail == 0.0:
		gas *= 1.0 - 0.7 * wide
		gas *= 1.0 - 0.7 * scared
		gas *= 1.0 - clampf((fastest - HOLDS) / LETS_GO, 0.0, 1.0)
	brake *= 1.0 - clampf((-slowest - HOLDS) / LETS_GO, 0.0, 1.0)
	if not launched:           # off the line: the foot holds the wheels just loose
		steer = clampf((_at(s, 3) - lat_m) * 0.1 - direction_rad, -0.2, 0.2)
		gas = clampf(1.0 - (car.get_fastest_driven_mps() - v - LAUNCH_SLIP) * 0.4, 0.25, 1.0)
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
		var revs := car.get_driven_mps() * car.get_rpm_per_mps()
		var gear := _gear_at(s)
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
