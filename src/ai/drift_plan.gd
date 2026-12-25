class_name DriftPlan
extends RefCounted

## The shape of every slide on this road, worked out before the start: how far the tail hangs out at
## each metre. A slide is one movement: the car is thrown in before the bend, holds one angle
## through it and is straight again where the bend ends. The tighter the bend, the bigger the angle;
## fast sweepers are not slid at all: rubber that slides holds less, and at speed nothing pays that back.
## Nobody slides for show: every driver has tried each bend both ways (tools/learn_slides.py) and grips
## through those where that was quicker.

const STEP_M: float = 2.0
const HAIRPIN_CURVATURE: float = 0.077    # R 13: the full angle
const MIN_CURVATURE: float = 0.012
const TOO_FAST_CURVATURE: float = 0.022  # R 45: a slide only costs speed there, no engine holds it up
const THROW_IN_S: float = 0.90
## Share of the throw that happens before the line bends. Until the rear lets go, every degree of
## angle also turns the car: thrown too early it dives to the inside.
const THROW_BEFORE: float = 0.6
const STRAIGHTEN_S: float = 1.8
const LEAST_ANGLE_DEG: float = 10.0       # less than this is not a slide: the tires still roll
const FOUR_WHEEL_LEAD: int = 10            # steps before and after the bend
const SLIDING_DEG: float = 6.0
const POWER_TO_HOLD: float = 0.7          # the rest of the pedal is there to balance the car with
const CORNER_G: float = 11.0

## Bends that are slid, from and to, in metres along the way driven.
var bends: Array[Vector2] = []
## Bends taken in a four-wheel drift, from and to.
var _four_wheel: PackedByteArray = PackedByteArray()
## The four-wheel drift as practised (PracticedLines.drifts), FIELDS numbers per spot.
enum Field { SPEED, ANGLE, YAW, PLACE, HEADING, FRONT_SLIP, PEDAL }
const FIELDS: int = 7
var _drift: PackedFloat32Array = PackedFloat32Array()
## What hands and feet do together, HANDS numbers per spot: practised wheel (rad) and pedal, then for each of them what
## it takes per unit the car is off in speed, angle, turning, place, direction, wheel, pedal (four_wheel.py).
const HANDS: int = 16
var hands: PackedFloat32Array = PackedFloat32Array()
var _angles: PackedFloat32Array = PackedFloat32Array()


## full_angle_deg: slide in a hairpin. sweeper_share: how much of it the driver uses in faster bends.
func build(query: TrackQueryService, line: int, full_angle_deg: float, sweeper_share: float, driver: DriverProfile = null, spec: VehicleSpec = null, gripped: PackedInt32Array = []) -> void:
	var n := int(query.total_length_m / STEP_M) + 1
	_angles.resize(n)
	_angles.fill(0.0)
	bends.clear()
	_four_wheel.resize(n)
	_four_wheel.fill(0)
	var i := 0
	while i < n:
		var side := signf(query.curvature_at(i * STEP_M))
		var road_peak := 0.0
		var line_peak := 0.0
		var j := i
		while j < n and query.curvature_at(j * STEP_M) * side > MIN_CURVATURE:
			road_peak = maxf(road_peak, query.curvature_at(j * STEP_M) * side)
			line_peak = maxf(line_peak, query.line_curvature_at(j * STEP_M, line) * side)
			j += 1
		if j > i and line_peak > 0.005:
			var will := 1.0 if driver == null else RacingLinePlanner.get_slide_will(driver, query.sample_slope_at((i + j) * 0.5 * STEP_M))
			if will > 0.5 and driver != null and driver.four_wheel_drift:
				for k in range(maxi(i - FOUR_WHEEL_LEAD, 0), mini(j + FOUR_WHEEL_LEAD, n)):
					_four_wheel[k] = 1
			elif will > 0.5:
				var angle := get_angle(road_peak, full_angle_deg, sweeper_share)
				if spec != null:
					angle = minf(angle, get_angle_power_can_hold(spec, line_peak, query.sample_slope_at((i + j) * 0.5 * STEP_M)))
				if angle >= LEAST_ANGLE_DEG and not gripped.has(int(i * STEP_M)):
					bends.append(Vector2(i, j) * STEP_M)
					_add_corner(query, line, i, j, side, line_peak, angle)
		i = maxi(j, i + 1)


static func for_driver(query: TrackQueryService, driver: DriverProfile, spec: VehicleSpec, line: int, try_all: bool = false) -> DriftPlan:
	var plan := DriftPlan.new()
	var practiced := query.track_data.practiced if query.track_data != null else null
	if practiced != null:
		var drift: PackedByteArray = practiced.drifts.get(PracticedLines.get_key(driver.driver_id, query.active_direction), PackedByteArray())
		if not drift.is_empty() and absf(practiced.road_length_m - query.total_length_m) < 0.5:
			plan.learn(drift)
	if driver.preferred_style != DriverProfile.DrivingStyle.GRIP or driver.four_wheel_drift:
		var sweepers := 1.0 if driver.preferred_style == DriverProfile.DrivingStyle.DRIFT else 0.6
		var gripped := practiced.get_gripped_bends(driver.driver_id, query.active_direction) if practiced != null and not try_all else PackedInt32Array()
		plan.build(query, line, spec.optimal_drift_slip_deg + 4.0, sweepers, driver, spec, gripped)
	return plan


## A tail that hangs out drags the car back; the engine has to push as much, or the slide dies. Weak
## engines hold less, a climb takes from it and a descent gives.
static func get_angle_power_can_hold(spec: VehicleSpec, line_peak: float, slope: float) -> float:
	var side := spec.get_corner_limit(slope, true) * 9.81
	var push := spec.get_push_at(sqrt(side / line_peak)) - slope * 9.81
	return rad_to_deg(asin(clampf(push * POWER_TO_HOLD / (side * (1.0 - spec.front_weight)), 0.0, 0.9)))


static func get_angle(abs_curvature: float, full_angle_deg: float, sweeper_share: float) -> float:
	var size := sqrt(clampf(abs_curvature / HAIRPIN_CURVATURE, 0.0, 1.1))
	var share := lerpf(sweeper_share, 1.0, TrackQueryService.hairpin_factor(abs_curvature))
	return full_angle_deg * size * share * smoothstep(TOO_FAST_CURVATURE, TOO_FAST_CURVATURE + 0.008, abs_curvature)


func _add_corner(query: TrackQueryService, line: int, from: int, to: int, side: float, line_peak: float, angle: float) -> void:
	# Where the line itself really turns, which is later and longer than the road does.
	var a := from
	var b := to
	while a < to and query.line_curvature_at(a * STEP_M, line) * side < line_peak * 0.5:
		a += 1
	while b > a and query.line_curvature_at(b * STEP_M, line) * side < line_peak * 0.5:
		b -= 1
	var speed := sqrt(CORNER_G / line_peak)
	var turn_in := a * STEP_M
	var turn_out := b * STEP_M
	var throw := speed * THROW_IN_S
	var straighten := speed * STRAIGHTEN_S
	var first := maxi(0, int((turn_in - throw) / STEP_M) - 1)
	var last := mini(_angles.size() - 1, int((turn_out + straighten) / STEP_M))
	for k in range(first, last + 1):
		var at := k * STEP_M
		var rise := _ease((at - (turn_in - throw * THROW_BEFORE)) / throw)
		var fall := 1.0 - _ease((at - (turn_out - straighten * 0.75)) / straighten)
		_angles[k] += -side * angle * minf(rise, fall)


## A lap known by heart: FIELDS half floats every DRIFT_STEP_M.
func learn(lap: PackedByteArray) -> void:
	_drift.resize(lap.size() / 2)
	for i in range(_drift.size()):
		_drift[i] = lap.decode_half(i * 2)


func learn_hands(numbers: PackedByteArray) -> void:
	hands.resize(numbers.size() / 2)
	for i in range(hands.size()):
		hands[i] = numbers.decode_half(i * 2)


func read_hands(dist_m: float, field: int) -> float:
	var f := clampf(dist_m / PracticedLines.DRIFT_STEP_M, 0.0, hands.size() / HANDS - 1.001)
	var i := int(f)
	return lerpf(hands[i * HANDS + field], hands[(i + 1) * HANDS + field], f - i)


func has_edge() -> bool:
	return not _drift.is_empty()


func _read(dist_m: float, field: int) -> float:
	var f := clampf(dist_m / PracticedLines.DRIFT_STEP_M, 0.0, _drift.size() / FIELDS - 1.001)
	var i := maxi(int(f), 0)
	return lerpf(_drift[i * FIELDS + field], _drift[(i + 1) * FIELDS + field], f - i)


## Signed angle of the car here, degrees.
func edge_at(dist_m: float) -> float:
	return rad_to_deg(_read(dist_m, Field.ANGLE))


func speed_at(dist_m: float) -> float:
	return _read(dist_m, Field.SPEED)


static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Signed slip angle wanted here (+ = nose left of the path, as in a left-hand slide).
func angle_at(dist_m: float) -> float:
	if _angles.is_empty():
		return 0.0
	var f := clampf(dist_m / STEP_M, 0.0, _angles.size() - 1.0)
	var i := int(f)
	return lerpf(_angles[i], _angles[mini(i + 1, _angles.size() - 1)], f - i)


func four_wheel_at(dist_m: float) -> bool:
	return not _four_wheel.is_empty() and _four_wheel[clampi(int(dist_m / STEP_M), 0, _four_wheel.size() - 1)] == 1


func is_slide(dist_m: float) -> bool:
	return absf(angle_at(dist_m)) > SLIDING_DEG


## Degrees per metre: is the car being thrown in, or gathered up?
func change_at(dist_m: float) -> float:
	return (angle_at(dist_m + STEP_M) - angle_at(dist_m - STEP_M)) / (2.0 * STEP_M)
