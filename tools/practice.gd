extends Node

## Writes down everything a driver needs to know to look for the fastest line: the road, how much of
## it the car may use, its grip in every bend, its engine and its brakes. practice.py then drives
## thousands of imaginary laps with it. See tools/run_practice.sh.

const BEST_SHARE: float = 0.944      # get_limit_share() of the very best
const STEP_M: float = 2.0
const SLIDE_CLEARANCE_M: float = 0.38  # lively cars: nobody places them to the hand
const ENGINE_STEPS: int = 60
const POWER_USED: float = 0.88         # gear changes, and feeding the power in
const DRAIN_ROOM_M: float = 0.74        # the lip pulls a car further in than it steers
const CLEARANCE_M: float = 0.45        # daylight between bodywork and barrier


func _ready() -> void:
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	var stage := (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(stage)
	await get_tree().process_frame
	for track in WorldSim.tracks:
		stage.use_track(track)
		var query := stage.track_query
		var tuned: StringName = &""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--tune="):
				tuned = StringName(arg.trim_prefix("--tune="))  # only this driver, with every part in turn
		var out := {"road_length": query.total_length_m, "step": STEP_M, "cars": {}}
		for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
			if not track.supports(direction):
				continue
			query.set_direction(direction)
			if tuned != &"":
				var tuner := WorldSim.get_driver_by_id(tuned).for_direction(direction == RaceRule.Direction.DOWNHILL)
				var bare := WorldSim.get_vehicle_by_id(tuner.default_vehicle_id).duplicate() as VehicleSpec
				bare.setups = {}
				out["cars"]["AS_BUILT_%s" % PracticedLines.get_key(&"", direction)] = _describe(query, tuner, false, bare)
				for part: String in VehicleSpec.SETUPS:
					out["cars"]["%s_%s" % [part, PracticedLines.get_key(&"", direction)]] = _describe(query, tuner, false, bare.with_parts([part]))
				continue
			for base in WorldSim.drivers:
				var driver := base.for_direction(direction == RaceRule.Direction.DOWNHILL)
				for in_drain: bool in ([false, true] if driver.gutter_hook_affinity > 0.0 and track.sectors.any(func(s: TrackSector) -> bool: return s.gutter_side != TrackSector.GutterSide.NONE) else [false]):
					out["cars"][PracticedLines.get_key(base.driver_id, direction, in_drain)] = _describe(query, driver, in_drain)
		var file := FileAccess.open(("res://build/tuning/practice_%s.json" if tuned != &"" else "res://build/practice_%s.json") % track.track_id, FileAccess.WRITE)
		file.store_string(JSON.stringify(out))
		file.close()
	get_tree().quit()


func _describe(query: TrackQueryService, driver: DriverProfile, in_drain: bool, car_to_try: VehicleSpec = null) -> Dictionary:
	var spec := car_to_try if car_to_try != null else WorldSim.get_vehicle_by_id(driver.default_vehicle_id).for_road(query.track_data.track_id, query.active_direction)
	var tires := SimcadeTireModel.new()
	var slides := driver.four_wheel_drift or (driver.preferred_style != DriverProfile.DrivingStyle.GRIP and not in_drain)
	var angles := DriftPlan.for_driver(query, driver, spec, RacingLinePlanner.get_style_line(driver.preferred_style)) if slides else DriftPlan.new()
	var clearance := CLEARANCE_M + (SLIDE_CLEARANCE_M if (driver.drift_bias > 0.7 or driver.four_wheel_drift) else 0.0)
	var car := {"x": [], "z": [], "rx": [], "rz": [], "lo": [], "hi": [], "mu": [], "slope": [], "slip": [], "drain": [], "rail": [], "accel": [], "curv": [], "width": [], "push": []}
	var count := int(query.total_length_m / STEP_M) + 1
	for i in range(count):
		var at := i * STEP_M
		var p := query.point_at(at, 0.0)
		var r := query.point_at(at, 1.0) - p
		car["x"].append(p.x)
		car["curv"].append(query.curvature_at(at))
		car["width"].append(float(query.sample_at(at)["width"]))
		car["z"].append(p.z)
		car["rx"].append(r.x)
		car["rz"].append(r.z)
		var room := query.get_room(at, clearance)
		car["slip"].append(deg_to_rad(angles.angle_at(at)))
		car["lo"].append(room.x)
		car["hi"].append(room.y)
		car["slope"].append(query.sample_slope_at(at))
		var mu := RacingLinePlanner.get_corner_grip(query, at, driver, spec, tires, angles)
		var curvature := query.curvature_at(at)
		var tight := TrackQueryService.hairpin_factor(absf(curvature))
		var sample := query.sample_at(at)
		var rail := 0.0
		if in_drain:
			if tight > 0.5 and int(sample["gutter_side"]) != TrackSector.GutterSide.NONE:
				rail = RacingLinePlanner.get_rail_grip(sample["sector"], driver) * tight
				var side := int(curvature > 0.0)
				car["hi" if side == 1 else "lo"][-1] = signf(curvature) * (float(sample["width"]) * 0.5 - DRAIN_ROOM_M)
		car["drain"].append(signf(curvature) * (float(sample["width"]) * 0.5 - TrackQueryService.GUTTER_LINE_MARGIN_M))
		car["rail"].append(rail)
		car["mu"].append(mu * pow(RacingLinePlanner.get_edge(driver, spec), 2.0) if angles.four_wheel_at(at) else mu * RaceForm.CRUISE_EFFORT * RaceForm.CRUISE_EFFORT)
	# The whole car, for those who practise with angle and pedals too (tools/four_wheel.py): everybody.
	car["whole_car"] = not in_drain
	car["slides"] = driver.four_wheel_drift and driver.preferred_style != DriverProfile.DrivingStyle.GRIP
	car["feel"] = minf(driver.get_limit_share() / BEST_SHARE, 1.0)
	car["model"] = {
		"mass": spec.mass_kg, "front_weight": spec.front_weight, "wheelbase": spec.wheelbase_m, "cg": spec.cg_height_m,
		"front_rated": spec.front_tire_load_n, "rear_rated": spec.rear_tire_load_n, "roll": spec.front_roll_share,
		"brake": spec.max_brake_force_n, "bias": spec.brake_bias_front, "front_drive": spec.front_torque_ratio,
		"inertia": TougeVehicle.YAW_INERTIA_PER_KG, "track": SimcadeTireModel.TRACK_M, "downforce": TougeVehicle.DOWNFORCE,
		"mu": SimcadeTireModel.MU * tires.get_tire_grip_multiplier(), "load_sens": SimcadeTireModel.LOAD_SENSITIVITY,
		"kinetic": SimcadeTireModel.KINETIC, "peak": SimcadeTireModel.PEAK_SLIP_RAD, "edge_from": SimcadeTireModel.EDGE_FROM,
		"edge_to": SimcadeTireModel.EDGE_TO, "rise": SimcadeTireModel.EDGE_RISE, "full": SimcadeTireModel.FULL_SLIDE,
		"creep": [SimcadeTireModel.CREEP_GAIN, SimcadeTireModel.CREEP_FROM, SimcadeTireModel.CREEP_FULL.x, SimcadeTireModel.CREEP_FULL.y, SimcadeTireModel.CREEP_TO],
	}
	car["brake"] = RacingLinePlanner.get_planned_decel(driver, spec, tires)
	car["traction"] = SimcadeTireModel.get_drive_limit(spec)
	car["rear_share"] = 1.0 - spec.front_weight   # a slide drags this much of the grip backwards
	car["drag"] = 0.42 / spec.mass_kg
	# Full throttle through the gears, sampled at whole m/s.
	var engine := DrivetrainSolver.new()
	for v in range(0, 60):
		engine.settle(spec, float(v))
		var force := 0.0
		for _k in range(ENGINE_STEPS):  # then the first second and a bit of full throttle, turbo lag included
			force += float(engine.step(spec, float(v), 1.0, 0.02)["total_drive_force_n"]) / ENGINE_STEPS
		car["accel"].append(force / spec.mass_kg * POWER_USED - TougeVehicle.ROLLING_LOSS * v)
		car["push"].append(force / spec.mass_kg)
	# Out of a hairpin the engine is still waking up; on a straight it has been awake for long, and every gear is
	# held until it is done: one run through the gears.
	engine.settle(spec, 8.0)
	var speed := 8.0
	var sums := PackedFloat32Array()
	var counts := PackedInt32Array()
	sums.resize(60)
	counts.resize(60)
	while speed < 59.4:
		var push := float(engine.step(spec, speed, 1.0, 1.0 / 120.0)["total_drive_force_n"]) / spec.mass_kg
		sums[int(speed + 0.5)] += push
		counts[int(speed + 0.5)] += 1
		speed += maxf(push - TougeVehicle.ROLLING_LOSS * speed, 0.7) / 120.0
	for v in range(0, 60):
		var awake: float = sums[v] / counts[v] if counts[v] > 0 else car["push"][v]
		car["push"][v] = lerpf(car["push"][v], awake, smoothstep(13.0, 22.0, float(v))) - TougeVehicle.ROLLING_LOSS * v
	return car

