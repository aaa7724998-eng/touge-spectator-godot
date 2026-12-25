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

const MASTER_FEEL: float = 0.95            # car_feel of somebody who always finds the limit
const EDGE_LOST: float = 1.4               # speed share the others keep back per car_feel missing
const EDGE_LOST_AWD: float = 0.8           # four driven wheels: open the throttle and the drift holds itself
const GUTTER_RAIL_SHARE: float = 0.75      # share of the drain's pull drivers dare to count on
const CLIMB_GRADE: float = 0.03


## 1 = this driver wants to slide here. Who only drifts downhill grips where the road climbs: a slide
## has to be fed with power, and downhill the mountain feeds it.
static func get_slide_will(driver: DriverProfile, slope: float) -> float:
	return 1.0 - smoothstep(0.0, CLIMB_GRADE, slope) if driver.drifts_downhill_only else 1.0


## How close to all four tires' limit this driver holds a four-wheel drift. The master: exactly on it.
static func get_edge(driver: DriverProfile, spec: VehicleSpec) -> float:
	return minf(1.0 - (MASTER_FEEL - driver.car_feel) * (EDGE_LOST_AWD if spec.drivetrain == VehicleSpec.Drivetrain.AWD else EDGE_LOST), 1.0)


static func get_style_line(style: DriverProfile.DrivingStyle) -> TrackQueryService.Line:
	return TrackQueryService.Line.GRIP if style == DriverProfile.DrivingStyle.GRIP else TrackQueryService.Line.DRIFT


static func _get_brake_accel(spec: VehicleSpec, tires: SimcadeTireModel, surface_mu: float = 1.0) -> float:
	return minf(spec.max_brake_force_n * tires.get_brake_fade_multiplier() / spec.mass_kg, spec.get_brake_limit() * tires.get_tire_grip_multiplier() * surface_mu)


## How hard this driver plans to brake in a straight line on the flat, m/s².
static func get_planned_decel(driver: DriverProfile, spec: VehicleSpec, tires: SimcadeTireModel) -> float:
	return _get_brake_accel(spec, tires) * driver.get_limit_share()


## Extra pull, in g, that drivers dare to count on with their wheels in the drain of a hairpin.
static func get_rail_grip(sector: TrackSector, driver: DriverProfile) -> float:
	if sector == null or sector.gutter_hook_grip_bonus <= 0.0:
		return 0.0
	return GUTTER_RAIL_SHARE * driver.get_limit_share() * TougeVehicle.GUTTER_RAIL_ACCEL / GRAVITY


## Sideways grip, in g, that this driver counts on at this spot of the road: what the car can really do
## with this weight on these tires on this grade, times how much of it the driver dares to use.
static func get_corner_grip(query: TrackQueryService, at: float, driver: DriverProfile, spec: VehicleSpec, tires: SimcadeTireModel, slides: DriftPlan = null) -> float:
	var slope := query.sample_slope_at(at)
	if slides != null and slides.four_wheel_at(at):
		return spec.get_balanced_limit(slope) * tires.get_tire_grip_multiplier() * (tires.get_front_wear_grip() + tires.get_rear_wear_grip()) * 0.5
	return spec.get_corner_limit(slope, slides != null and slides.is_slide(at)) * tires.get_tire_grip_multiplier() * minf(tires.get_front_wear_grip(), tires.get_rear_wear_grip()) * driver.get_limit_share()


## gutter_weight: 0 = normal line, 1 = inside wheels in the drain.
## live: the detour worked out around the other car. Its real curvature decides how fast each metre can
## be taken, and with that where the brakes go on.
## feel: this driver's idea of the limit away from the practised line, 1 = exactly right.
## slides: where this driver goes sideways. Sliding rubber holds less, and only there.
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
	early_m: float = 0.0,
	slides: DriftPlan = null
) -> Dictionary:
	var line := own_line if own_line >= 0 else int(get_style_line(driver.preferred_style))
	var cur_sample := query.sample_at(progress_m)
	var sector: TrackSector = cur_sample["sector"]
	var surface_mu := sector.surface_friction_mult if sector != null else 1.0
	var brake_accel := _get_brake_accel(spec, tires, surface_mu)
	var brake_use := driver.get_limit_share()
	if active_maneuver == &"late_brake":
		brake_use += 0.07
	elif active_maneuver == &"final_gamble":
		brake_use += 0.07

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
		var tight := TrackQueryService.hairpin_factor(absf(road_curv))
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
			var mu := get_corner_grip(query, at, driver, spec, tires, slides) * surface_mu
			mu += get_rail_grip(sector, driver) * gutter_weight * tight
			# A four-wheel drift is the whole of the tires, always: no reserve, and nothing more when all out.
			var pace := minf(pace_mult / RaceForm.CRUISE_EFFORT, get_edge(driver, spec)) if slides != null and slides.four_wheel_at(at) else pace_mult
			v_corner = minf(MAX_SPEED_MPS, sqrt(mu * GRAVITY / curv) * pace * lerpf(1.0, feel, off_line))
		if slides != null and slides.has_edge() and off_line < 1.0 and gutter_weight < 0.01:
			# On their own practised line they know the speed, with the angle that belongs to it.
			v_corner = lerpf(slides.speed_at(at) * minf(pace_mult / RaceForm.CRUISE_EFFORT, 1.0), v_corner, off_line)
			if active_maneuver == &"final_gamble":
				v_corner *= 1.02
		if early > 0.0:
			var own := v_corner
			v_corner = minf(own, lerpf(own, later1, early) if early <= 1.0 else lerpf(later1, later2, early - 1.0))
			later2 = later1
			later1 = own
		var cornering := minf(ahead_speed / v_corner, 1.0)
		var left_over := sqrt(maxf(1.0 - pow(cornering, 4.0), 0.0))
		var decel := maxf(0.4, brake_accel * brake_use * left_over + slope * GRAVITY)
		target_speed = minf(v_corner, sqrt(ahead_speed * ahead_speed + 2.0 * decel * PROFILE_STEP_M))
		if i == 0:
			break
		ahead_speed = target_speed
	if slides != null and slides.has_edge() and gutter_weight < 0.01:
		# They know this road: the practised speed already has its braking point in it.
		var beside := minf(absf(live.sample(progress_m).x) * 0.8, 1.0) if detour else 0.0
		target_speed = lerpf(slides.speed_at(progress_m) * minf(pace_mult / RaceForm.CRUISE_EFFORT, 1.0), target_speed, beside)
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
