class_name NoteDriver
extends RefCounted

## Drives the new car (RealCar) by the notes, exactly like tools/follow.py: hands and feet do what the notes say for this metre, and
## when the car is a little off they do a little more or less. No thinking on the way: a phone could not do it, and a driver who knows
## the road does not need it.

const SUBSTEPS: int = 8
const MOST_WHEEL: float = 0.12
const MOST_PEDAL: float = 0.5
const GRABS_RAD: float = 0.10              # between the front wheels and the way they go: there they hold best, further only makes them push
const FRONT_M: float = 1.128               # they are this far ahead of the middle of the car
const UP_FROM_RPM: float = 7000.0         # up when the notes say so and the engine turns this fast,
const UP_AT_RPM: float = 7800.0           # or whatever they say: it gives nothing more
const DOWN_TO_RPM: float = 7000.0         # down only when the lower gear does not turn faster than this
const SHIFT_S: float = 0.2
const LAUNCH_RPM: float = 4500.0
const LAUNCH_SLIP: float = 1.0             # m/s the rear wheels may be too fast off the line
const HOLDS: float = 0.10                  # a wheel this much slower (faster) than the car, or as much as in the notes: from there the
const LETS_GO: float = 0.08                # foot comes up, and so much later it is up. A driver feels a wheel lock or spin
const NOTES_FROM_MPS: float = 6.0
const STOPS_WITH: float = 0.45             # of the brake, after the finish line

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


func _init(p_notes: RoadNotes, query: TrackQueryService) -> void:
	notes = p_notes
	road = NoteRoad.new(query)
	car = RealCar.new(notes.car, notes.gears, notes.curve_x, notes.curve_y)
	finish_m = query.total_length_m - TrackQueryService.FINISH_RUN_OFF_M
	stand()


func stand() -> void:
	at_m = notes.first_m
	lat_m = notes.rows[3]
	direction_rad = notes.rows[4]
	car.stand(road.point_at(at_m, lat_m), road.heading_at(at_m) + direction_rad)
	car.z[RealCar.CLUTCH] = 1.0
	car.z[RealCar.SLIPS] = 1.0
	car.z[RealCar.REVS] = LAUNCH_RPM
	car.rpm = LAUNCH_RPM
	launched = false
	wall_mps = 0.0


## Nobody can stop from full speed in the 45 m behind the finish line: there the drive is over.
func is_over() -> bool:
	return at_m > road.length_m - 4.0 or (launched and car.get_speed() < 0.5)


func _get_row(i: int, column: int) -> float:
	return notes.rows[i * RoadNotes.ROW + column]


func tick(delta: float) -> void:
	var z := car.z
	var count := notes.rows.size() / RoadNotes.ROW
	var f := clampf((at_m - notes.first_m) / RoadNotes.STEP_M, 0.0, count - 1.001)
	var i := int(f)
	var t := f - i
	var next := mini(i + 1, count - 1)
	var speed := car.get_speed()
	var now: Array[float] = [speed, atan2(z[RealCar.ACROSS], z[RealCar.AHEAD]), z[RealCar.TURNING], lat_m, direction_rad]
	var wheel_more := 0.0
	var pedal_more := 0.0
	planned_mps = lerpf(_get_row(i, 0), _get_row(next, 0), t)
	for j in range(5):
		var off := now[j] - lerpf(_get_row(i, j), _get_row(next, j), t)
		var a := i * RoadNotes.ANSWERS + j
		var b := next * RoadNotes.ANSWERS + j
		wheel_more -= off * lerpf(notes.answers[a], notes.answers[b], t)
		pedal_more -= off * lerpf(notes.answers[a + 5], notes.answers[b + 5], t)
	var steer_noted := lerpf(_get_row(i, 5), _get_row(next, 5), t)
	var goes := atan2(z[RealCar.ACROSS] + FRONT_M * z[RealCar.TURNING], maxf(z[RealCar.AHEAD], 3.0))
	var steer := clampf(steer_noted + clampf(wheel_more, -MOST_WHEEL, MOST_WHEEL), minf(goes - GRABS_RAD, steer_noted), maxf(goes + GRABS_RAD, steer_noted))
	pedal_more = clampf(pedal_more, -MOST_PEDAL, MOST_PEDAL)
	# The feet: what the notes say for the next 2 m. More speed is first less brake, then more gas; less the other way round.
	var gas := _get_row(next, 6)
	var brake := _get_row(next, 7)
	var hand := _get_row(next, 8)
	var gear := int(_get_row(next, 9))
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
	launched = launched or speed >= NOTES_FROM_MPS
	if not launched:       # off the line: the clutch comes up, the right foot holds the rear wheels just loose
		steer = clampf((lerpf(_get_row(i, 3), _get_row(next, 3), t) - lat_m) * 0.1 - direction_rad, -0.2, 0.2)
		gas = clampf(1.0 - (maxf(z[RealCar.WHEEL + 2], z[RealCar.WHEEL + 3]) - speed - LAUNCH_SLIP) * 0.4, 0.25, 1.0)
		brake = 0.0
		hand = 0.0
	elif at_m > finish_m:
		gas = 0.0
		hand = 0.0
		brake = STOPS_WITH
	# Hands on the lever. The notes say which gear, the engine says whether it can already be done; once it is done it stays.
	if z[RealCar.SLIPS] == 0.0 and z[RealCar.NO_DRIVE] <= 0.0:
		var now_in := int(z[RealCar.GEAR])
		var turns := (z[RealCar.WHEEL + 2] + z[RealCar.WHEEL + 3]) / 2.0 * car.get_rpm_per_mps()
		if now_in < car.gears.size() - 1 and gas > 0.3 and ((gear > now_in and turns * car.gears[now_in] > UP_FROM_RPM) or turns * car.gears[now_in] > UP_AT_RPM):
			z[RealCar.GEAR] = now_in + 1
			z[RealCar.NO_DRIVE] = SHIFT_S
			car.z = z
		elif gear < now_in and launched and turns * car.gears[gear] < DOWN_TO_RPM:
			z[RealCar.GEAR] = gear
			car.z = z
	car.step(SUBSTEPS, delta / SUBSTEPS, steer, gas, brake, hand, 0.0, road.slope_at(at_m), road.heading_at(at_m))
	wall_mps = 0.0
	var reach := RealCar.HALF_WIDTH + 2.1 * absf(sin(direction_rad)) + 0.3
	if absf(lat_m) + reach > road.width_at(at_m) / 2.0:
		wall_mps = car.meet_wall(road, at_m)
	var place := road.find(car.z[RealCar.X], car.z[RealCar.Y], car.z[RealCar.HEADING], at_m)
	at_m = place.x
	lat_m = place.y
	direction_rad = place.z
