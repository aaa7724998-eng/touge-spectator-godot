class_name ShowDuel
extends RoadDuel

## Two cars with one rhythm. The road has a speed for every metre (the pace); each of the two is only some tenths of a second before or behind it. So who
## follows brakes where the other braked and never runs into him; closing in, going beside and passing is that time changing slowly, and the half of the
## road each one keeps to. What happens is a list of cues (metre of the road, what it is there), smooth in between.

const PACE_G: float = 1.30                # how fast bends are taken, for the eye: a third above what the tires would hold
const PULLS: float = 4.6                  # m/s2 out of a bend
const SLOWS: float = 7.5                  # and into it
const FASTEST_MPS: float = 27.0
const STEP: float = 0.05                  # s between two entries of the pace

var cues: Array[Dictionary] = [{}, {}]    # for each car: "behind" seconds, "own" and "right" shares of the lines, "calm" of the angle: Array of [metre, value]
var told: Array[Array] = []               # [metre, car, why, half of the road, is it the inside]: what the spectators hear
var closest_m: float = INF                # between the two bodies, so far (tools)
var _pace: PackedFloat64Array = PackedFloat64Array()
var _now: float = 0.0


func _init(a: ShowDriver, b: ShowDriver, from_m: float) -> void:
	super(a, b)
	_reckon_pace(a, from_m)


func _reckon_pace(driver: ShowDriver, from_m: float) -> void:
	var road := driver.road
	var count := road.headings.size()
	var speeds := PackedFloat64Array()
	speeds.resize(count)
	for i in range(count):
		var s := i * RoadSkill.STEP_M
		var x := driver.lane_at(s - 6.0, 1.0, 0.0)
		var y := driver.lane_at(s, 1.0, 0.0)
		var w := driver.lane_at(s + 6.0, 1.0, 0.0)
		var bend := absf(driver.curve_at(s) + (x - 2.0 * y + w) / 36.0)
		speeds[i] = minf(sqrt(PACE_G * 9.81 / maxf(bend, 1e-3)), FASTEST_MPS)
	for i in range(1, count):
		speeds[i] = minf(speeds[i], sqrt(speeds[i - 1] * speeds[i - 1] + 2.0 * PULLS * RoadSkill.STEP_M))
	for i in range(count - 2, -1, -1):
		speeds[i] = minf(speeds[i], sqrt(speeds[i + 1] * speeds[i + 1] + 2.0 * SLOWS * RoadSkill.STEP_M))
	for _turn in range(3):                    # no jerks
		var before := speeds.duplicate()
		for i in range(4, count - 4):
			var sum := 0.0
			for j in range(-4, 5):
				sum += before[i + j]
			speeds[i] = sum / 9.0
	var s := from_m
	while s < road.length_m - 6.0:
		_pace.append(s)
		var at := s / RoadSkill.STEP_M
		s += lerpf(speeds[int(at)], speeds[int(at) + 1], at - int(at)) * STEP


## Where the pace is at this moment
func pace_at(time_s: float) -> float:
	var f := clampf(time_s / STEP, 1.0, _pace.size() - 3.001)
	var i := int(f)
	return cubic_interpolate(_pace[i], _pace[i + 1], _pace[i - 1], _pace[i + 2], f - i)


static func _read(list: Array, s: float) -> float:
	if list.is_empty() or s <= float(list[0][0]):
		return 0.0 if list.is_empty() else float(list[0][1])
	for i in range(1, list.size()):
		if s < float(list[i][0]):
			var t := (s - float(list[i - 1][0])) / (float(list[i][0]) - float(list[i - 1][0]))
			return lerpf(float(list[i - 1][1]), float(list[i][1]), t * t * t * (t * (t * 6.0 - 15.0) + 10.0))
	return float(list[-1][1])


func start_at(time_s: float) -> void:
	_now = time_s
	for driver: ShowDriver in both:
		driver.car.stand()
		driver.car.z[RealCar.GEAR] = 1.0
		driver._before = Vector2.INF
		driver._speed = 0.0
	closest_m = INF
	for _i in range(60):                      # until the bodies sit on their springs
		step(TICK)


func step(dt: float) -> void:
	_now += dt
	var pace := pace_at(_now)
	for i in range(2):
		var driver := both[i] as ShowDriver
		var mine: Dictionary = cues[i]
		var s := pace_at(_now - _read(mine["behind"], pace))
		driver.show_at(s, driver.lane_at(s, _read(mine["own"], pace), _read(mine["right"], pace)), _read(mine["calm"], pace), dt)
	for i in range(2):
		var gap := both[1 - i].at_m - both[i].at_m
		var seconds := absf(gap) / maxf(both[i].car.get_speed(), 3.0)
		both[i].ahead_s = seconds if gap > 0.0 else INF
		both[i].behind_s = seconds if gap <= 0.0 else INF
		both[i].near = absf(gap) < 12.0
	while not told.is_empty() and pace >= float(told[0][0]):
		var word: Array = told.pop_front()
		both[int(word[1])].why = String(word[2])
		both[int(word[1])].side = int(word[3])
		(both[int(word[1])] as ShowDriver).goes_inside = bool(word[4])
		both[int(word[1])].moves += 1
	closest_m = minf(closest_m, _get_room())


func is_done() -> bool:
	return _now > (_pace.size() - 4) * STEP


## Metres between the two bodies, seen from above; below 0 they would touch
func _get_room() -> float:
	var best := -INF
	var a := both[0].car
	var b := both[1].car
	var between := Vector2(b.z[RealCar.X] - a.z[RealCar.X], b.z[RealCar.Y] - a.z[RealCar.Y])
	for heading: float in [a.z[RealCar.HEADING], a.z[RealCar.HEADING] + PI / 2.0, b.z[RealCar.HEADING], b.z[RealCar.HEADING] + PI / 2.0]:
		var axis := Vector2.from_angle(heading)
		var room := absf(between.dot(axis))
		for car: RealCar in [a, b]:
			var nose := Vector2.from_angle(car.z[RealCar.HEADING])
			room -= absf(nose.dot(axis)) * (car.nose_m + car.tail_m) / 2.0 + absf(nose.orthogonal().dot(axis)) * car.half_width
		best = maxf(best, room)
	return best


func pace_m() -> float:
	return pace_at(_now)
