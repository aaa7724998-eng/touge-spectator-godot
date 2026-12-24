class_name DriftPlan
extends RefCounted

## The shape of every slide on this road, worked out before the start: how far the tail hangs out at
## each metre. A slide is one movement: the car is thrown in before the bend, holds one angle
## through it and is straight again where the bend ends. The tighter the bend, the bigger the angle;
## fast sweepers are not slid at all.

const STEP_M: float = 2.0
const HAIRPIN_CURVATURE: float = 0.077    # R 13: the full angle
const MIN_CURVATURE: float = 0.012
const THROW_IN_S: float = 0.90
const STRAIGHTEN_S: float = 0.85
const CORNER_G: float = 11.0

var _angles: PackedFloat32Array = PackedFloat32Array()


## full_angle_deg: slide in a hairpin. sweeper_share: how much of it the driver uses in faster bends.
func build(query: TrackQueryService, line: int, full_angle_deg: float, sweeper_share: float, driver: DriverProfile = null) -> void:
	var n := int(query.total_length_m / STEP_M) + 1
	_angles.resize(n)
	_angles.fill(0.0)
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
			if will > 0.5:
				_add_corner(query, line, i, j, side, line_peak, get_angle(road_peak, full_angle_deg, sweeper_share))
		i = maxi(j, i + 1)


static func for_driver(query: TrackQueryService, driver: DriverProfile, spec: VehicleSpec, line: int) -> DriftPlan:
	var plan := DriftPlan.new()
	if driver.preferred_style != DriverProfile.DrivingStyle.GRIP:
		var sweepers := 1.0 if driver.preferred_style == DriverProfile.DrivingStyle.DRIFT else 0.6
		plan.build(query, line, spec.optimal_drift_slip_deg + 4.0, sweepers, driver)
	return plan


static func get_angle(abs_curvature: float, full_angle_deg: float, sweeper_share: float) -> float:
	var size := sqrt(clampf(abs_curvature / HAIRPIN_CURVATURE, 0.0, 1.1))
	var share := lerpf(sweeper_share, 1.0, TrackQueryService.hairpin_factor(abs_curvature))
	return full_angle_deg * size * share * smoothstep(0.010, 0.017, abs_curvature)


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
		var rise := _ease((at - (turn_in - throw * 0.82)) / throw)
		var fall := 1.0 - _ease((at - (turn_out - straighten * 0.75)) / straighten)
		_angles[k] += -side * angle * minf(rise, fall)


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


## Degrees per metre: is the car being thrown in, or gathered up?
func change_at(dist_m: float) -> float:
	return (angle_at(dist_m + STEP_M) - angle_at(dist_m - STEP_M)) / (2.0 * STEP_M)
