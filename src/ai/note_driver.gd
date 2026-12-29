class_name NoteDriver
extends RefCounted

## Drives the new car (RealCar) by the notes, exactly like tools/follow.py: hands and feet do what the notes say for this metre, and
## when the car is a little off they do a little more or less. No thinking on the way: a phone could not do it, and a driver who knows
## the road does not need it.

const SUBSTEPS: int = 8
const MOST_WHEEL: float = 0.12
const MOST_WHEEL_WORN: float = 0.35         # worn tires let the tail go further: then as much opposite lock as it takes
const MOST_PEDAL: float = 0.5
const SHIFT_S: float = 0.2
const LAUNCH_RPM: float = 4500.0
const LAUNCH_SLIP: float = 1.0             # m/s the rear wheels may be too fast off the line
const HOLDS: float = 0.10                  # a wheel this much slower (faster) than the car, or as much as in the notes: from there the
const LETS_GO: float = 0.08                # foot comes up, and so much later it is up. A driver feels a wheel lock or spin
const NOTES_FROM_MPS: float = 6.0
const STOPS_WITH: float = 0.45             # of the brake, after the finish line
# Too far from the notes the small corrections are no help (those of a slide even turn the wheel the wrong way once the car has stopped sliding).
# Then a person looks at the road and drives by themselves until they are back on their line. All numbers as in tools/follow.py
const GIVES_UP: Array[float] = [4.0, 0.16, 0.7, 1.8, 0.22]
const BACK: float = 0.45
const BACK_S: float = 0.25
const LOOKS_S: float = 0.75
const LOOKS_M: float = 7.0
const SURE: float = 7.4
const FULL_LOCK: float = 0.63               # rad at the front wheels (body.py)
const LEAST_FOOT: float = 0.15
const SPUN: float = 1.2
const GETS_GOING_S: float = 2.0
# Tires that wear and brakes that get hot: the same line, as fast as they still allow (fit in tools/follow.py)
const LATEST_ROWS: int = 8                # no feet are later than this
const FIT_EVERY_M: float = 40.0
const FIT_ROWS: int = 120
const BENDS_AT: float = 5.0
const LOOSE: float = 0.08
const LIFTS_AT: float = 2.0                 # m/s: holding back this much for the car in front, the foot is off the gas
const DISC_AT_START: float = 150.0
# rear-wheel drive on worn tires: the tail this much (rad) further out than noted, the foot begins to lift; so much later it is off by TAIL_MOST
const TAIL_FREE: float = 0.025
const TAIL_OFF: float = 0.09
const TAIL_MOST: float = 0.85

var car: RealCar
var road: NoteRoad
var notes: RoadNotes
var finish_m: float = INF
var at_m: float = 0.0
var lat_m: float = 0.0
var direction_rad: float = 0.0             # against the road, + = nose to the right
var launched: bool = false
var wall_mps: float = 0.0                  # speed the barrier gave back in this tick
var planned_mps: float = 0.0
var person: RoadPerson = null              # null: a machine that follows the notes
var is_on_their_own: bool = false          # off the notes, finding the way back
var effort: float = 1.0                    # share of the grip they use; below 1 they keep some in hand (RoadNerves)
var holds_mps: float = 0.0                 # they hold back because of a car in front
var _back_s: float = 0.0
var tires_left: float = 1.0                # what they feel is left, against new ones
var brakes_left: float = 1.0
var _press: float = 1.0                    # what is left of the brakes against when the notes were practised
var tires_against_notes: float = 1.0       # what is left of the tires against when the notes were practised
var _judged_m: float = -INF
var _noted: PackedFloat32Array             # the notes as they were practised; _rows: as they are driven
var _used: PackedFloat32Array
var _rows: PackedFloat32Array
var _answers: PackedFloat32Array
var _stands_s: float = 0.0                 # still to go until a car that has spun sets off again
var _stood: Vector3 = Vector3.ZERO         # where it stood and how it pointed: metres along, right, direction


func _init(p_notes: RoadNotes, query: TrackQueryService, p_person: RoadPerson = null) -> void:
	notes = p_notes
	person = p_person
	road = NoteRoad.new(query)
	car = RealCar.new(notes.car, notes.gears, notes.curve_x, notes.curve_y)
	finish_m = query.total_length_m - TrackQueryService.FINISH_RUN_OFF_M
	stand()


## p_ahead_m: further on than the notes begin, when somebody else stands behind. p_lat_m: beside the line, when somebody stands next to it
func stand(p_ahead_m: float = 0.0, p_lat_m: float = NAN) -> void:
	_noted = person.rows if person != null else notes.rows
	_rows = _noted.duplicate() if car.wears() else _noted
	_used = person.used if person != null else notes.used
	tires_left = 1.0
	brakes_left = 1.0
	_press = 1.0
	_judged_m = -INF
	_answers = person.answers if person != null else notes.answers
	is_on_their_own = false
	_back_s = 0.0
	_stands_s = 0.0
	effort = 1.0
	holds_mps = 0.0
	at_m = notes.first_m + p_ahead_m
	lat_m = _rows[3] if is_nan(p_lat_m) else p_lat_m
	direction_rad = _rows[4] if p_ahead_m == 0.0 and is_nan(p_lat_m) else 0.0
	car.stand(road.point_at(at_m, lat_m), road.heading_at(at_m) + direction_rad)
	car.z[RealCar.CLUTCH] = 1.0
	car.z[RealCar.SLIPS] = 1.0
	car.z[RealCar.REVS] = LAUNCH_RPM
	car.rpm = LAUNCH_RPM
	for i in range(4):
		car.z[RealCar.DISC + i] = DISC_AT_START
	launched = false
	wall_mps = 0.0


## They have made up their mind about the next bend.
func take_up_plan() -> void:
	var now := clampi(int((at_m - notes.first_m) / RoadNotes.STEP_M), 0, _rows.size() / RoadNotes.ROW - 1)
	var driven := _rows
	_noted = person.rows
	_used = person.used
	_answers = person.answers
	_rows = _noted.duplicate()          # hands and line too; _judge() only fits speed and feet
	for row in range(maxi(now - LATEST_ROWS, 0), now + 1):       # they do not go faster just here because of it, and late feet are still a little behind
		for j: int in [0, 2, 6, 7]:
			_rows[row * RoadNotes.ROW + j] = driven[row * RoadNotes.ROW + j]
	_judged_m = -INF


## From now on somebody writes into the notes while they are driven: they must not be those of the person.
func own_rows() -> void:
	_noted = person.rows.duplicate()
	_answers = person.answers.duplicate()
	_used = person.used.duplicate()


## Other notes from this row on, for the line they have chosen beside somebody (RoadFight); fitted at once to what is left.
func take_rows(from: int, rows: PackedFloat32Array, answers: PackedFloat32Array, used: PackedFloat32Array) -> void:
	for i in range(rows.size()):
		_noted[from * RoadNotes.ROW + i] = rows[i]
		if i >= RoadNotes.ROW:        # the row they are in stays as it is driven
			_rows[from * RoadNotes.ROW + i] = rows[i]
	for i in range(answers.size()):
		_answers[from * RoadNotes.ANSWERS + i] = answers[i]
	for i in range(used.size()):
		_used[from * 2 + i] = used[i]
	_judged_m = -INF


## How fast they mean to be at that row, as far as they have thought ahead.
func get_planned_mps(row: int) -> float:
	return _rows[mini(row * RoadNotes.ROW, _rows.size() - RoadNotes.ROW)]


## What the notes say about the speed where the car is.
func get_noted_mps() -> float:
	return _noted[clampi(int((at_m - notes.first_m) / RoadNotes.STEP_M), 0, _noted.size() / RoadNotes.ROW - 1) * RoadNotes.ROW]


## Nobody can stop from full speed in the 45 m behind the finish line: there the drive is over.
func is_over() -> bool:
	return at_m > road.length_m - 4.0 or (launched and car.get_speed() < 0.5 and (person == null or at_m > finish_m))


## A person with the brakes later than they should be, right now.
func brake_is_late() -> bool:
	return person != null and person.misjudged[clampi(int((at_m - notes.first_m) / RoadNotes.STEP_M), 0, person.misjudged.size() / RoadPerson.COLUMNS - 1) * RoadPerson.COLUMNS + RoadPerson.LATE] > 1.0


func _get_row(i: int, column: int) -> float:
	return _rows[i * RoadNotes.ROW + column]


func tick(delta: float) -> void:
	if _stands_s > 0.0:
		_turn_round(delta)
		return
	if car.wears() and at_m > _judged_m + FIT_EVERY_M:
		_judge()
	var z := car.z
	var count := _rows.size() / RoadNotes.ROW
	var f := clampf((at_m - notes.first_m) / RoadNotes.STEP_M, 0.0, count - 1.001)
	var i := int(f)
	var t := f - i
	var next := mini(i + 1, count - 1)
	var speed := car.get_speed()
	var now: Array[float] = [speed, atan2(z[RealCar.ACROSS], z[RealCar.AHEAD]), z[RealCar.TURNING], lat_m, direction_rad]
	var wheel_more := 0.0
	var pedal_more := 0.0
	planned_mps = lerpf(_get_row(i, 0), _get_row(next, 0), t)
	var wanted_mps := planned_mps
	var feet := next                       # the row the feet are at
	var patience := 0.0
	if person != null:                     # what they misjudge here: the feet and the speed they want are those of some metres ago
		var wrong := i * RoadPerson.COLUMNS
		patience = person.misjudged[wrong + RoadPerson.PATIENT]
		if person.misjudged[wrong + RoadPerson.LATE] != 0.0:
			var late := maxf(f - person.misjudged[wrong + RoadPerson.LATE] / RoadNotes.STEP_M, 0.0)
			feet = mini(int(late) + 1, count - 1)
			wanted_mps = lerpf(_get_row(feet - 1, 0), _get_row(feet, 0), late - int(late))
		now[0] += person.misjudged[wrong + RoadPerson.FAST]
		now[3] += person.misjudged[wrong + RoadPerson.RIGHT]
	for j in range(5):
		var off := now[j] + (holds_mps if j == 0 else 0.0) - (wanted_mps if j == 0 else lerpf(_get_row(i, j), _get_row(next, j), t))
		var a := i * RoadNotes.ANSWERS + j
		var b := next * RoadNotes.ANSWERS + j
		wheel_more -= off * lerpf(_answers[a], _answers[b], t)
		pedal_more -= off * lerpf(_answers[a + 5], _answers[b + 5], t)
	var steer_noted := lerpf(_get_row(i, 5), _get_row(next, 5), t)
	var goes := atan2(z[RealCar.ACROSS] + car.front_m * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 3.0))
	var is_worn := minf(tires_left, brakes_left) < 1.0
	var most_wheel := MOST_WHEEL_WORN if is_worn else MOST_WHEEL
	var want := steer_noted + clampf(wheel_more, -most_wheel, most_wheel)
	var steer := clampf(want, minf(goes - car.grabs_rad, steer_noted), maxf(goes + car.grabs_rad, steer_noted))
	pedal_more = clampf(pedal_more, -MOST_PEDAL, MOST_PEDAL)
	if (want - steer) * z[RealCar.TURNING] > 0.0:      # the nose does not take what the hands want: lift, the weight goes forward
		pedal_more -= car.nose_lift * absf(want - steer)
	# The feet: what the notes say for the next 2 m. More speed is first less brake, then more gas; less the other way round.
	var gas := _get_row(feet, 6)
	var brake := _get_row(feet, 7)
	var hand := _get_row(feet, 8)
	var gear := int(_get_row(feet, 9))
	if pedal_more > 0.0:
		var left := maxf(pedal_more - brake, 0.0)
		brake = maxf(brake - pedal_more, 0.0)
		gas = minf(gas + left, 1.0)
	else:
		var left := maxf(-pedal_more - gas, 0.0)
		gas = maxf(gas + pedal_more, 0.0)
		brake = minf(brake + left, 1.0)
	var against := maxf(speed, 1.0)
	var front_slow := minf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]) / against - 1.0
	var rear_slow := minf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) / against - 1.0
	var rear_fast := maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) / against - 1.0
	var locks := maxf(minf(lerpf(_get_row(i, 10), _get_row(next, 10), t), -HOLDS) - front_slow, minf(lerpf(_get_row(i, 11), _get_row(next, 11), t), -HOLDS) - rear_slow)
	var spins := rear_fast - maxf(lerpf(_get_row(i, 12), _get_row(next, 12), t), HOLDS)
	brake *= 1.0 - clampf(locks / LETS_GO, 0.0, 1.0)
	gas *= 1.0 - clampf(spins / LETS_GO, 0.0, 1.0)
	var press := _press
	if is_worn and not car.drives_front():
		var tail := car.get_angle()
		var further := (tail - lerpf(_get_row(i, 1), _get_row(next, 1), t)) * (1.0 if tail > 0.0 else -1.0)
		gas *= 1.0 - TAIL_MOST * clampf((further - TAIL_FREE) / TAIL_OFF, 0.0, 1.0)
	if holds_mps > 0.0:    # not into the car in front: the foot comes up before it brakes
		gas *= 1.0 - minf(holds_mps / LIFTS_AT, 1.0)
	launched = launched or speed >= NOTES_FROM_MPS
	if person != null and launched and at_m < finish_m:
		var far := absf(speed - wanted_mps) / GIVES_UP[0]
		var real: Array[float] = [speed, car.get_angle(), z[RealCar.TURNING], lat_m, direction_rad]
		for j in range(1, 5):
			far = maxf(far, absf(real[j] - lerpf(_get_row(i, j), _get_row(next, j), t)) / GIVES_UP[j])
		if far > patience:
			is_on_their_own = true
			_back_s = 0.0
		elif far < BACK and is_on_their_own:
			_back_s += delta
			is_on_their_own = _back_s <= BACK_S
		if is_on_their_own:
			var own := _find_own_way()
			steer = own.x
			gas = own.y
			brake = own.z
			hand = 0.0
			press = brakes_left
			if absf(car.get_angle()) > SPUN:
				steer = 0.0
				gas = 0.0
				brake = 1.0
	if not launched:       # off the line: the clutch comes up, the right foot holds the rear wheels just loose
		steer = _find_own_way().x if is_on_their_own else clampf((lerpf(_get_row(i, 3), _get_row(next, 3), t) - lat_m) * 0.1 - direction_rad, -0.2, 0.2)
		gas = clampf(1.0 - (maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) - speed - LAUNCH_SLIP) * 0.4, 0.25, 1.0)
		brake = 0.0
		hand = 0.0
	elif at_m > finish_m:
		gas = 0.0
		hand = 0.0
		brake = STOPS_WITH
	if press != 1.0:       # hot brakes: the foot presses harder
		brake = minf(brake / press, 1.0)
	# Hands on the lever. The notes say which gear, the engine says whether it can already be done; once it is done it stays. Up when the
	# notes say so and it turns fast enough, or when it gives nothing more; down only when the lower gear does not turn too fast.
	if z[RealCar.SLIPS] == 0.0 and z[RealCar.NO_DRIVE] <= 0.0:
		var now_in := int(z[RealCar.GEAR])
		var turns := (z[RealCar.WHEEL + 2] + z[RealCar.WHEEL + 3]) / 2.0 * car.get_rpm_per_mps()
		if now_in < car.gears.size() - 1 and gas > 0.3 and ((gear > now_in and turns * car.gears[now_in] > car.up_from_rpm) or turns * car.gears[now_in] > car.up_at_rpm):
			z[RealCar.GEAR] = now_in + 1
			z[RealCar.NO_DRIVE] = SHIFT_S
			car.z = z
		elif gear < now_in and launched and turns * car.gears[gear] < car.down_to_rpm:
			z[RealCar.GEAR] = gear
			car.z = z
	car.step(SUBSTEPS, delta / SUBSTEPS, steer, gas, brake, hand, 0.0, road.slope_at(at_m), road.heading_at(at_m))
	wall_mps = 0.0
	var reach := car.half_width + car.tail_m * absf(sin(direction_rad)) + 0.3
	if absf(lat_m) + reach > road.width_at(at_m) / 2.0:
		wall_mps = car.meet_wall(road, at_m)
	var place := road.find(car.z[RealCar.X], car.z[RealCar.Y], car.z[RealCar.HEADING], at_m)
	at_m = place.x
	lat_m = place.y
	direction_rad = place.z
	if person != null and launched and at_m < finish_m and car.get_speed() < 1.5:
		_stands_s = GETS_GOING_S
		_stood = place


## What do tires and brakes still give? The notes for the next 240 m are fitted to it: same line, same angles, sqrt(grip) as fast through a bend;
## on the straights the foot stays down and the brakes come sooner. Line by line follow.fit
func _judge() -> void:
	_judged_m = at_m
	var left := car.get_left()
	tires_left = left.x
	brakes_left = left.y
	var from := maxi(int((at_m - notes.first_m) / RoadNotes.STEP_M), 0)
	var total := _rows.size() / RoadNotes.ROW
	var all := tires_left
	_press = brakes_left
	if not _used.is_empty():
		var then := mini(from, _used.size() / 2 - 1) * 2
		all /= _used[then]
		_press /= _used[then + 1]
	tires_against_notes = all
	all = minf(all, 1.0)
	var b := minf(_press, 1.0)
	var n := mini(FIT_ROWS, total - from - 1)
	if n < 3:
		return
	var brake_g := car.get_brake_g()
	var u := PackedFloat64Array()
	var a := PackedFloat64Array()
	var local := PackedFloat64Array()
	var most := PackedFloat64Array()
	var g := PackedFloat64Array()          # of the grip they want to use, row by row
	for each: PackedFloat64Array in [u, a, local, most, g]:
		each.resize(n)
	for k in range(n):
		var i := (from + k) * RoadNotes.ROW
		var v := _noted[i]
		a[k] = (_noted[i + RoadNotes.ROW] * _noted[i + RoadNotes.ROW] - v * v) / 4.0
		g[k] = all * (1.0 - (1.0 - effort) * person.misjudged[(from + k) * RoadPerson.COLUMNS + RoadPerson.IN_HAND]) if person != null else all
		local[k] = 1.0 - (1.0 - g[k]) * minf(absf(_noted[i + 2]) * v / BENDS_AT, 1.0)
		u[k] = v * v / 2.0 * local[k]
	for k in range(n):
		var hard := 0.0
		for m in range(k, mini(k + 6, n)):
			hard = maxf(hard, -a[m])
		most[k] = minf(hard * g[k], maxf(brake_g * b - 0.7, 2.0))
	if from > 0:
		var now := _rows[from * RoadNotes.ROW]
		u[0] = minf(u[0], now * now / 2.0)
	for k in range(1, n):
		if a[k - 1] > 0.0:
			u[k] = minf(u[k], u[k - 1] + 2.0 * a[k - 1] * (g[k] if _noted[(from + k) * RoadNotes.ROW + 12] > LOOSE else 1.0))
	for k in range(n - 2, -1, -1):
		if u[k] > u[k + 1]:
			u[k] = minf(u[k], u[k + 1] + 2.0 * maxf(maxf(most[k], -a[k] * g[k]), 0.5))
	for k in range(n):
		var i := (from + k) * RoadNotes.ROW
		var v := sqrt(2.0 * u[k])
		var less := local[k] * a[k]
		var d := ((u[k + 1] - u[k]) / 2.0 - less) / brake_g if k < n - 1 else 0.0
		var gas := _noted[i + 6] * local[k]
		var brake := _noted[i + 7] * local[k]
		if d < 0.0:
			brake += maxf(-d - gas, 0.0)
			gas = maxf(gas + d, 0.0)
		_rows[i] = v
		_rows[i + 2] = _noted[i + 2] * v / _noted[i]
		_rows[i + 6] = gas
		_rows[i + 7] = minf(brake, 1.0)


## No notes for what is happening: look at the point where the own line goes on, let the front wheels take what they can hold, slow down until it
## fits. x: wheel, y: gas, z: brake
func _find_own_way() -> Vector3:
	var z := car.z
	var count := _rows.size() / RoadNotes.ROW
	var v := maxf(car.get_speed(), 1.0)
	var far := maxf(LOOKS_S * v, LOOKS_M)
	var f := clampf((at_m + far - notes.first_m) / RoadNotes.STEP_M, 0.0, count - 1.001)
	var right := lerpf(_get_row(int(f), 3), _get_row(int(f) + 1, 3), f - int(f))
	var q := clampf((at_m + far) / NoteRoad.STEP_M, 0.0, road.headings.size() - 1.001)
	var k := int(q)
	var h := lerpf(road.headings[k], road.headings[k + 1], q - k)
	var dx := lerpf(road.xs[k], road.xs[k + 1], q - k) - sin(h) * right - z[RealCar.X]
	var dy := lerpf(road.ys[k], road.ys[k + 1], q - k) + cos(h) * right - z[RealCar.Y]
	var goes := atan2(z[RealCar.ACROSS], z[RealCar.AHEAD])
	var off := atan2(dy, dx) - (z[RealCar.HEADING] + goes)
	off = atan2(sin(off), cos(off))
	var bend := 2.0 * sin(off) / maxf(sqrt(dx * dx + dy * dy), 1.0)
	var sure := SURE * tires_left
	var asks := bend * v * v / sure
	var nose := atan2(z[RealCar.ACROSS] + car.front_m * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 1.0))
	var steer := nose + clampf(0.8 * asks * car.grabs_rad + 0.25 * (bend * v - z[RealCar.TURNING]), -car.grabs_rad, car.grabs_rad)
	var now := clampf((at_m - notes.first_m) / RoadNotes.STEP_M, 0.0, count - 1.001)
	var j := int(now)
	var fast := minf(lerpf(_get_row(j, 0), _get_row(j + 1, 0), now - j), sqrt(sure / maxf(absf(bend), 1e-3)))
	for m in range(1, 16):
		var then := _get_row(mini(j + m, count - 1), 0)
		fast = minf(fast, sqrt(then * then + 24.0 * tires_left * brakes_left * m))
	var left := sqrt(maxf(1.0 - pow(minf(absf(asks), 1.0), 2.0), LEAST_FOOT))
	var more := 0.35 * (fast - v)
	var slides := clampf((absf(goes) - 0.14) / 0.15, 0.0, 1.0)
	var gas := clampf(more, 0.0, left) * (1.0 - 0.8 * slides)
	var brake := clampf(-more, 0.0, 0.7 * left) * (1.0 - slides)
	var slowest := minf(minf(z[RealCar.WHEEL], z[RealCar.WHEEL + 1]), minf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3])) / v - 1.0
	var fastest := maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) / v - 1.0
	brake *= 1.0 - clampf((-slowest - HOLDS) / LETS_GO, 0.0, 1.0)
	gas *= 1.0 - clampf((fastest - HOLDS) / LETS_GO, 0.0, 1.0)
	return Vector3(clampf(steer, -FULL_LOCK, FULL_LOCK), gas, brake)


## The car stands, perhaps the wrong way round. Python only counts the time; here it is seen: turned round slowly on the spot, then off again.
func _turn_round(delta: float) -> void:
	_stands_s -= delta
	wall_mps = 0.0
	var time := car.z[RealCar.TIME] + delta
	var warm := car.z.slice(RealCar.RUBBED_OFF, RealCar.RUBBED_OFF + 12)
	var discs := car.z.slice(RealCar.DISC, RealCar.DISC + 4)
	var t := smoothstep(0.0, 1.0, 1.0 - maxf(_stands_s, 0.0) / GETS_GOING_S)
	lat_m = lerpf(_stood.y, clampf(_stood.y, -2.0, 2.0), t)
	direction_rad = lerpf(_stood.z, 0.0, t)
	car.stand(road.point_at(at_m, lat_m), road.heading_at(at_m) + direction_rad)
	car.z[RealCar.CLUTCH] = 1.0
	car.z[RealCar.SLIPS] = 1.0
	car.z[RealCar.REVS] = LAUNCH_RPM
	car.rpm = LAUNCH_RPM
	car.z[RealCar.TIME] = time
	for i in range(12):
		car.z[RealCar.RUBBED_OFF + i] = warm[i]
	for i in range(4):
		car.z[RealCar.DISC + i] = discs[i]
	launched = false
	is_on_their_own = true
	_back_s = 0.0
