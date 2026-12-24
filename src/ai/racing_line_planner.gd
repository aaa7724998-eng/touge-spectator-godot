class_name RacingLinePlanner
extends RefCounted

## Turns "where am I and what do I want" into a lateral target and a speed.
## Lines come from TrackQueryService (baked out-in-out lines); speed comes from the grip this car
## really has in each corner ahead and from how hard this car can really brake.

const GRAVITY: float = 9.81
const MAX_SPEED_MPS: float = 56.0          # beyond what any car reaches here: power decides, not a cap
const MIN_CORNER_SPEED_MPS: float = 7.0
const BRAKE_LOOKAHEAD_M: float = 132.0
const BRAKE_USE: float = 0.74              # share of the possible deceleration drivers plan with

const NOSE_HEAVY_CLIMB: float = 29.0
const GUTTER_RAIL_SHARE: float = 0.55      # share of the drain's pull drivers dare to count on

## Sliding rotates the car early and lets the driver stand on the throttle through a hairpin.
## (Only downhill: uphill the one drift driver there is drives on grip.)
const DRIFT_HAIRPIN_BONUS: float = 1.23
const DRIFT_SWEEPER_BONUS: float = 1.04     # and they keep the car flowing through the fast ones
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


static func get_base_line(style: DriverProfile.DrivingStyle) -> TrackQueryService.Line:
	return TrackQueryService.Line.GRIP if style == DriverProfile.DrivingStyle.GRIP else TrackQueryService.Line.DRIFT


## gutter_weight: 0 = normal line, 1 = inside wheels in the drain.
## lat_shift_m: how far traffic currently pushes the car off its line.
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
	lat_shift_m: float = 0.0,
	pace_mult: float = 1.0
) -> Dictionary:
	var line := get_base_line(driver.preferred_style)
	var cur_sample := query.sample_at(progress_m)
	var sector: TrackSector = cur_sample["sector"]
	var surface_mu := sector.surface_friction_mult if sector != null else 1.0
	var gutter_bonus := sector.gutter_hook_grip_bonus if sector != null else 0.0
	var tire_mu := (spec.front_grip_coeff + spec.rear_grip_coeff) * 0.5 * surface_mu
	var risk_mult := lerpf(0.86, 0.92, driver.risk_tolerance)
	var corner_mu := tire_mu * tires.get_tire_grip_multiplier() * tires.get_front_wear_grip() * risk_mult / pow(spec.front_push, 1.5)

	var brake_accel := minf(spec.max_brake_force_n * tires.get_brake_fade_multiplier() / spec.mass_kg, tire_mu * GRAVITY)
	var brake_use := BRAKE_USE
	var style_brake := float(STYLE_BRAKE_USE[driver.preferred_style])
	if active_maneuver == &"late_brake":
		brake_use += 0.08
	elif active_maneuver == &"final_gamble":
		brake_use += 0.12

	# Braking envelope: the slowest corner ahead that we could still not brake for decides.
	var target_speed := MAX_SPEED_MPS
	var off_line := clampf(absf(lat_shift_m) / 2.0, 0.0, 1.0)
	var reaction_m := 1.5 + speed_mps * 0.10
	var d := 0.0
	while d <= BRAKE_LOOKAHEAD_M:
		var at := progress_m + d
		var road_curv := query.curvature_at(at)
		var curv := absf(query.line_curvature_at(at, line))
		if gutter_weight > 0.01 and d < 60.0:
			curv = lerpf(curv, absf(query.line_curvature_at(at, TrackQueryService.Line.GUTTER)), gutter_weight)
		if off_line > 0.05 and d < 40.0:
			# Off the racing line the car follows the road's own bend at that offset.
			var lat := query.line_lat_at(at, line) + lat_shift_m
			curv = lerpf(curv, maxf(curv, absf(road_curv) / maxf(1.0 - road_curv * lat, 0.45)), off_line)
		if curv > 0.002:
			var abs_road := absf(road_curv)
			var tight := TrackQueryService.hairpin_factor(abs_road)
			var mu := corner_mu * SimcadeTireModel.get_corner_multiplier(spec, abs_road) * get_style_grip_share(driver.preferred_style, abs_road)
			# Every car turns with its front tires; an FF car asks everything of them.
			var grade := SimcadeTireModel.get_grade_load(query.sample_slope_at(at), true)
			var felt := 1.0 if spec.drivetrain == VehicleSpec.Drivetrain.FF else 0.5
			if grade < 1.0:
				felt += (spec.front_push - 1.0) * NOSE_HEAVY_CLIMB  # a nose-heavy car, gone light, pushes worst
			mu *= 1.0 + (grade - 1.0) * felt
			mu += (gutter_bonus + GUTTER_RAIL_SHARE * TougeVehicle.GUTTER_RAIL_ACCEL / GRAVITY) * gutter_weight * tight
			var v_corner := sqrt(mu * GRAVITY / curv) * pace_mult
			if active_maneuver == &"late_brake" or active_maneuver == &"final_gamble":
				v_corner *= 1.02
			var slope_accel := query.sample_slope_at(progress_m + d * 0.5) * GRAVITY
			# Thrown sideways, a car keeps slowing down while it turns: drift drivers brake later there.
			var decel := maxf(3.0, brake_accel * (brake_use + style_brake * tight) + slope_accel)
			target_speed = minf(target_speed, sqrt(v_corner * v_corner + 2.0 * decel * maxf(0.0, d - reaction_m)))
		d += 3.0

	target_speed = clampf(target_speed, MIN_CORNER_SPEED_MPS, MAX_SPEED_MPS)

	# Short preview at hairpin speed, long on the straights
	var lookahead_m := clampf(3.0 + speed_mps * 0.46, 6.5, 25.0)
	var aim_dist := progress_m + lookahead_m
	var target_lat := query.line_lat_at(aim_dist, line)
	if gutter_weight > 0.01:
		target_lat = lerpf(target_lat, query.line_lat_at(aim_dist, TrackQueryService.Line.GUTTER), gutter_weight)

	return {
		"target_speed_mps": target_speed,
		"target_lat": target_lat,
		"lookahead_m": lookahead_m,
		"line_curvature": query.line_curvature_at(progress_m + 2.0, line),
	}
