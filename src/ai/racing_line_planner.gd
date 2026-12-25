class_name RacingLinePlanner
extends RefCounted

## Turns "where am I and what do I want" into a lateral target and a speed.
## Lines come from TrackQueryService (baked out-in-out lines); speed comes from the grip this car
## really has in each corner ahead and from how hard this car can really brake.

const GRAVITY: float = 9.81
const MAX_SPEED_MPS: float = 56.0          # beyond what any car reaches here: power decides, not a cap
const MIN_CORNER_SPEED_MPS: float = 7.0
const BRAKE_LOOKAHEAD_M: float = 132.0
const PROFILE_STEP_M: float = 3.0
const CONTROL_LAG_S: float = 0.10         # from deciding to the car doing it
const BRAKE_USE: float = 0.86              # share of the possible deceleration drivers plan with

const NOSE_HEAVY_CLIMB: float = 29.0
const GUTTER_RAIL_SHARE: float = 0.45      # share of the drain's pull drivers dare to count on

const CLIMB_GRADE: float = 0.03
## Sliding rotates the car early and lets the driver stand on the throttle through a hairpin.
## (Only downhill: uphill the one drift driver there is drives on grip.)
const DRIFT_HAIRPIN_BONUS: float = 1.6
const DRIFT_SWEEPER_BONUS: float = 1.44     # and they keep the car flowing through the fast ones
const HYBRID_HAIRPIN_BONUS: float = 1.11


const STYLE_BRAKE_USE: Dictionary = {
	DriverProfile.DrivingStyle.DRIFT: 0.07,
	DriverProfile.DrivingStyle.GRIP: -0.03,
	DriverProfile.DrivingStyle.HYBRID: 0.02,
}


static func get_style_grip_share(style: DriverProfile.DrivingStyle, abs_curvature: float) -> float:
	var tight := TrackQueryService.hairpin_factor(abs_curvature)
	match style:
		DriverProfile.DrivingStyle.DRIFT:
			return lerpf(DRIFT_SWEEPER_BONUS, DRIFT_HAIRPIN_BONUS, tight)
		DriverProfile.DrivingStyle.HYBRID:
			return lerpf(1.0, HYBRID_HAIRPIN_BONUS, tight)
		_:
			return 1.0


## The same for this driver on this slope: who only drifts downhill grips where the road climbs.
static func get_driver_grip_share(driver: DriverProfile, abs_curvature: float, slope: float) -> float:
	return lerpf(1.0, get_style_grip_share(driver.preferred_style, abs_curvature), get_slide_will(driver, slope))


static func get_slide_will(driver: DriverProfile, slope: float) -> float:
	return 1.0 - smoothstep(0.0, CLIMB_GRADE, slope) if driver.drifts_downhill_only else 1.0


static func get_style_line(style: DriverProfile.DrivingStyle) -> TrackQueryService.Line:
	return TrackQueryService.Line.GRIP if style == DriverProfile.DrivingStyle.GRIP else TrackQueryService.Line.DRIFT


static func _get_brake_accel(spec: VehicleSpec, tires: SimcadeTireModel, surface_mu: float = 1.0) -> float:
	return minf(spec.max_brake_force_n * tires.get_brake_fade_multiplier() / spec.mass_kg, (spec.front_grip_coeff + spec.rear_grip_coeff) * 0.5 * surface_mu * GRAVITY)


## How hard this driver plans to brake in a straight line on the flat, m/s².
static func get_planned_decel(driver: DriverProfile, spec: VehicleSpec, tires: SimcadeTireModel) -> float:
	return _get_brake_accel(spec, tires) * (BRAKE_USE + float(STYLE_BRAKE_USE[driver.preferred_style]) * 0.5)


## Extra grip, in g, that drivers dare to count on with their wheels in the drain of a hairpin.
static func get_rail_grip(sector: TrackSector, driver: DriverProfile) -> float:
	return (sector.gutter_hook_grip_bonus * driver.get_gutter_skill() if sector != null else 0.0) + GUTTER_RAIL_SHARE * TougeVehicle.GUTTER_RAIL_ACCEL / GRAVITY


## Sideways grip, in g, that this driver counts on at this spot of the road.
static func get_corner_grip(query: TrackQueryService, at: float, driver: DriverProfile, spec: VehicleSpec, tires: SimcadeTireModel) -> float:
	var abs_road := absf(query.curvature_at(at))
	var tire_mu := (spec.front_grip_coeff + spec.rear_grip_coeff) * 0.5
	var risk_mult := lerpf(0.86, 0.92, driver.risk_tolerance)
	var mu := tire_mu * tires.get_tire_grip_multiplier() * tires.get_front_wear_grip() * tires.get_rear_wear_grip() * risk_mult / pow(spec.front_push, 1.5)
	mu *= SimcadeTireModel.get_corner_multiplier(spec, abs_road) * get_driver_grip_share(driver, abs_road, query.sample_slope_at(at))
	# Every car turns with its front tires; an FF car asks everything of them.
	var grade := SimcadeTireModel.get_grade_load(query.sample_slope_at(at), true)
	var felt := 1.0 if spec.drivetrain == VehicleSpec.Drivetrain.FF else 0.5
	if grade < 1.0:
		felt += (spec.front_push - 1.0) * NOSE_HEAVY_CLIMB  # a nose-heavy car, gone light, pushes worst
	return mu * (1.0 + (grade - 1.0) * felt)


## gutter_weight: 0 = normal line, 1 = inside wheels in the drain.
## live: the detour worked out around the other car. Its real curvature decides how fast each metre can
## be taken, and with that where the brakes go on.
## feel: this driver's idea of the limit away from the practised line, 1 = exactly right.
## early_m: brake this much sooner than alone, to brake together with the car right in front.
static func compute_target_state(
	query: TrackQueryService,
	progress_m: float,
	speed_mps: float,
	driver: DriverProfile,
	spec: VehicleSpec,
	active_maneuver: StringName,
	opponent_lat_offset_m: float,
	opponent_gap_m: float,
	tires: SimcadeTireModel,
	gutter_weight: float = 0.0,
	live: LiveLine = null,
	pace_mult: float = 1.0,
	own_line: int = -1,
	drain_line: int = TrackQueryService.Line.GUTTER,
	feel: float = 1.0,
	early_m: float = 0.0
) -> Dictionary:
	var line := own_line if own_line >= 0 else int(get_style_line(driver.preferred_style))
	var cur_sample := query.sample_at(progress_m)
	var sector: TrackSector = cur_sample["sector"]
	var surface_mu := sector.surface_friction_mult if sector != null else 1.0
	var brake_accel := _get_brake_accel(spec, tires, surface_mu)
	var brake_use := BRAKE_USE
	var style_brake := float(STYLE_BRAKE_USE[driver.preferred_style])
	if active_maneuver == &"late_brake":
		brake_use += 0.13
	elif active_maneuver == &"final_gamble":
		brake_use += 0.12

	# Speed limit of every few metres ahead, then backwards from the far end: how fast can the car be
	# here and still be slow enough there? Brakes and cornering share the tires (friction circle), so
	# a driver brakes hard in a straight line and trails off the brakes while turning in.
	var detour := live != null and live.is_active()
	var later1 := MAX_SPEED_MPS   # corner speeds one and two steps further on
	var later2 := MAX_SPEED_MPS
	var early := clampf(early_m / PROFILE_STEP_M, 0.0, 2.0)
	var start_m := progress_m + speed_mps * CONTROL_LAG_S
	var steps := int(BRAKE_LOOKAHEAD_M / PROFILE_STEP_M)
	var ahead_speed := MAX_SPEED_MPS
	var target_speed := MAX_SPEED_MPS
	for i in range(steps, -1, -1):
		var d := i * PROFILE_STEP_M
		var at := start_m + d
		var road_curv := query.curvature_at(at)
		var abs_road := absf(road_curv)
		var tight := TrackQueryService.hairpin_factor(abs_road)
		var bend := query.line_curvature_at(at, line)
		if gutter_weight > 0.01 and d < 60.0:
			bend = lerpf(bend, query.line_curvature_at(at, drain_line), gutter_weight)
		var off_line := 0.0
		if detour:
			var detoured := live.sample(at)
			off_line = minf(absf(detoured.x) * 0.8, 1.0)
			bend = bend / maxf(1.0 - bend * detoured.x, 0.45) + detoured.y
		var curv := absf(bend)
		var slope := query.sample_slope_at(at)
		var v_corner := MAX_SPEED_MPS
		if curv > 0.002:
			var mu := get_corner_grip(query, at, driver, spec, tires) * surface_mu
			mu /= lerpf(1.0, get_driver_grip_share(driver, abs_road, slope), gutter_weight)  # no slide in the drain
			mu += get_rail_grip(sector, driver) * gutter_weight * tight
			v_corner = minf(MAX_SPEED_MPS, sqrt(mu * GRAVITY / curv) * pace_mult * lerpf(1.0, feel, off_line))
			if active_maneuver == &"final_gamble":
				v_corner *= 1.02
		if early > 0.0:
			var own := v_corner
			v_corner = minf(own, lerpf(own, later1, early) if early <= 1.0 else lerpf(later1, later2, early - 1.0))
			later2 = later1
			later1 = own
		var cornering := minf(ahead_speed / v_corner, 1.0)
		var left_over := sqrt(maxf(1.0 - pow(cornering, 4.0), 0.0))
		# Thrown sideways, a car keeps slowing down while it turns: drift drivers brake later there.
		var decel := maxf(0.4, brake_accel * (brake_use + style_brake * tight) * left_over + slope * GRAVITY)
		target_speed = minf(v_corner, sqrt(ahead_speed * ahead_speed + 2.0 * decel * PROFILE_STEP_M))
		if i == 0:
			break
		ahead_speed = target_speed
	# What the plan does right now: the driver's foot follows it instead of chasing the speed.
	var planned_accel := (ahead_speed * ahead_speed - target_speed * target_speed) / (2.0 * PROFILE_STEP_M)
	var brake_feed := clampf((-planned_accel - query.sample_slope_at(progress_m) * GRAVITY) / maxf(brake_accel, 1.0), 0.0, 1.0)

	target_speed = clampf(target_speed, MIN_CORNER_SPEED_MPS, MAX_SPEED_MPS)

	# Short preview at hairpin speed, long on the straights
	var lookahead_m := clampf(3.0 + speed_mps * 0.46, 6.5, 25.0)
	var aim_dist := progress_m + lookahead_m
	var target_lat := query.line_lat_at(aim_dist, line)
	if gutter_weight > 0.01:
		target_lat = lerpf(target_lat, query.line_lat_at(aim_dist, TrackQueryService.Line.GUTTER), gutter_weight)

	return {
		"target_speed_mps": target_speed,
		"brake_feed": brake_feed,
		"planned_accel": planned_accel if target_speed < MAX_SPEED_MPS and target_speed > MIN_CORNER_SPEED_MPS else 0.0,
		"target_lat": target_lat,
		"lookahead_m": lookahead_m,
		"line_curvature": query.line_curvature_at(progress_m + 2.0, line),
	}
