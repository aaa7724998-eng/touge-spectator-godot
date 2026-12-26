extends Node

## Handling checks: does the driving make sense to someone who knows cars?
## Drifts belong in hairpins and stay off the barriers, hitting a barrier hurts, the gutter hook
## only pays off in hairpins, the cars differ, and the road really climbs and dives.
##   godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn

const HAIRPIN_START_M: float = 1811.0
const HAIRPIN_END_M: float = 1930.0
const DRAIN_START_M: float = 5210.0      # one of the five with drain covers
const DRAIN_END_M: float = 5300.0
const HAIRPIN_ENTRY_MPS: float = 27.0  # as they arrive in a race
const APPROACH_M: float = 50.0         # room to line up for the drain
const SWEEPER_M: float = 605.0

var _failures: Array[String] = []
var _stage: RaceStage = null
var _query: TrackQueryService = null
var _car: TougeVehicle = null
var _brain: AIDriverBrain = null


func _ready() -> void:
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)
	_run.call_deferred()


func _run() -> void:
	await get_tree().physics_frame
	_query = _stage.track_query
	_check_road()
	_check_overtake_plan()
	_check_live_line()
	_check_braking_points()
	_check_pressure()
	_check_tire_wear()

	var rule := WorldSim.rules[3].on_track(WorldSim.tracks[0])
	rule.direction = RaceRule.Direction.DOWNHILL
	rule.enable_dramatic_slowmo = false
	var times := {}
	var straights := {}
	for driver in WorldSim.drivers:
		_setup(driver, rule)
		var id := String(driver.driver_id)
		var plain := await _drive(HAIRPIN_START_M - APPROACH_M, HAIRPIN_END_M, HAIRPIN_ENTRY_MPS, &"")
		times[id] = plain["time"]
		_assert(int(plain["hits"]) == 0, "%s takes the hairpin without hitting a barrier" % id)
		_assert(float(plain["min_kmh"]) > 25.0 and float(plain["min_kmh"]) < 60.0, "%s: hairpin is a low-speed corner (%.0f km/h)" % [id, plain["min_kmh"]])
		_assert(float(plain["max_slip"]) < 45.0, "%s stays in control in the hairpin (%.0f deg)" % [id, plain["max_slip"]])
		var slides := _brain.drift_plan.is_slide((HAIRPIN_START_M + HAIRPIN_END_M) * 0.5)
		var wear := _car.tires
		if slides:
			_assert(wear.rear_wear > wear.front_wear, "%s: drifting eats the rear tires (%.3f front, %.3f rear)" % [id, wear.front_wear, wear.rear_wear])
		elif driver.preferred_style == DriverProfile.DrivingStyle.GRIP and not driver.four_wheel_drift:
			_assert(wear.front_wear > wear.rear_wear * 1.3, "%s: grip driving eats the front tires (%.3f front, %.3f rear)" % [id, wear.front_wear, wear.rear_wear])
		if slides:
			# Nobody slides for show: the same car and driver, gripping, must not be quicker.
			var plan := _brain.drift_plan
			_brain.drift_plan = DriftPlan.new()
			var gripping := await _drive(HAIRPIN_START_M - APPROACH_M, HAIRPIN_END_M, HAIRPIN_ENTRY_MPS, &"")
			_brain.drift_plan = plan
			_assert(float(plain["time"]) < float(gripping["time"]) + 0.05, "%s slides because it is quicker (%.2f vs %.2f s)" % [id, plain["time"], gripping["time"]])
		if driver.four_wheel_drift:
			_assert(_brain.drift_plan.four_wheel_at((HAIRPIN_START_M + HAIRPIN_END_M) * 0.5), "%s takes the hairpin in a four-wheel drift" % id)
			# The same car and driver keeping something in reserve must not be quicker.
			var full := _brain.drift_plan
			_brain.drift_plan = DriftPlan.new()
			var reserved := await _drive(HAIRPIN_START_M - APPROACH_M, HAIRPIN_END_M, HAIRPIN_ENTRY_MPS, &"")
			_brain.drift_plan = full
			_assert(float(plain["time"]) < float(reserved["time"]), "%s: four tires on the limit is quicker (%.2f vs %.2f s)" % [id, plain["time"], reserved["time"]])
		if driver.gutter_hook_affinity > 0.0:
			var dry := await _drive(DRAIN_START_M - 40.0, DRAIN_END_M, HAIRPIN_ENTRY_MPS, &"")
			var hooked := await _drive(DRAIN_START_M - 40.0, DRAIN_END_M, HAIRPIN_ENTRY_MPS, &"gutter_hook")
			_assert(float(hooked["time"]) < float(dry["time"]) * 0.93, "%s: gutter hook is faster in a hairpin (%.2f vs %.2f s)" % [id, hooked["time"], dry["time"]])
			_assert(int(hooked["hits"]) == 0, "%s drops into the gutter without hitting the barrier" % id)
		var fast := await _drive(260.0, 560.0, 26.0, &"")
		_assert(float(fast["max_slip"]) < 13.0, "%s does not drift fast bends (%.0f deg)" % [id, fast["max_slip"]])
		var launch := await _drive(40.0, 200.0, 14.0, &"")  # out of a bend, on boost
		straights[id] = launch["time"]

	print("INFO: hairpin %s | launch %s" % [times, straights])
	var in_bend := float(times["fujiwara"]) / float(times["nakazato"])
	_assert(in_bend < float(straights["fujiwara"]) / float(straights["nakazato"]) - 0.02, "Bends hide what the AE86 loses on the straights")
	_assert(float(straights["nakazato"]) < float(straights["fujiwara"]) * 0.97, "The GT-R out-accelerates the AE86")

	_check_turbos()
	await _check_grades()
	await _check_grip_budget()
	_check_ff_handbrake()
	_check_brake_lamps()
	await _check_barriers()
	await _check_across_the_road()

	print("HANDLING TEST: %s" % ("PASS" if _failures.is_empty() else "FAIL (%d)" % _failures.size()))
	for f in _failures:
		print("  - " + f)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _setup(driver: DriverProfile, rule: RaceRule) -> void:
	_stage.start_race(driver, driver, rule, 7, false)
	_stage.rule_controller.begin_race_immediately()
	_stage.rule_controller.abort_match()
	_car = _stage.vehicle_a
	_brain = _stage.brain_a
	_brain.opponent = null
	_brain.form.match_form = 0.0
	_stage.brain_b.vehicle = null
	_stage.vehicle_b.place_on_track(_query.total_length_m - 60.0, 0.0)
	_stage.vehicle_b.race_frozen = true


func _drive(from_m: float, to_m: float, speed: float, move: StringName) -> Dictionary:
	_car.place_on_track(from_m, _query.line_lat_at(from_m, _brain._line))
	_car.race_frozen = false
	_car.linear_velocity = -_car.global_transform.basis.z * speed
	_brain.evaluator.active_maneuver = move
	_brain.evaluator.maneuver_timer = 99.0 if move != &"" else 0.0
	_brain.evaluator.cooldown_timer = 999.0
	var out := {"time": 0.0, "max_slip": 0.0, "min_kmh": 999.0, "hits": 0}
	while _car.track_progress_m < to_m and float(out["time"]) < 30.0:
		await get_tree().physics_frame
		out["time"] = float(out["time"]) + get_physics_process_delta_time()
		out["max_slip"] = maxf(out["max_slip"], absf(_car.slip_angle_deg))
		if float(out["time"]) > 0.5:
			out["min_kmh"] = minf(out["min_kmh"], _car.speed_kmh)
	out["hits"] = _car.wall_hits
	return out


## An FF driver answers understeer with the handbrake, then lets the front wheels pull it straight.
func _check_ff_handbrake() -> void:
	for id: StringName in [&"shingo", &"nakazato"]:
		var driver: DriverProfile = WorldSim.get_driver_by_id(id)
		_car.setup(0, driver, WorldSim.get_vehicle_by_id(driver.default_vehicle_id), _query, 0.0)
		_brain.setup(_car, null, driver, _query, 7, false)
		_car.speed_kmh = 50.0
		_car.front_slide = 1.0
		_car.road_slope = 0.08
		_assert(not _brain._use_ff_handbrake(0.01, 0.06), "Climbing, the handbrake cannot swing the tail out (%s)" % id)
		_car.road_slope = -0.08
		var pulls := _brain._use_ff_handbrake(0.01, 0.06) and _brain._handbrake_s > 0.0
		_assert(pulls == (id == &"shingo"), "Only the FF driver cures understeer with the handbrake (%s)" % id)
		if pulls:
			for i in range(40):
				_brain._use_ff_handbrake(0.01, 0.06)
			_assert(_brain._handbrake_s <= 0.0 and _brain._pull_straight_s > 0.0, "After the handbrake comes the throttle")


## Climbing eats acceleration and diving gives it back, and a weak engine feels that the most.
func _check_grades() -> void:
	var at := 0.0
	var steepest := 0.0
	var d := 60.0
	_query.set_direction(RaceRule.Direction.DOWNHILL)
	while d < _query.total_length_m - 160.0:
		# a straight stretch: the two directions then differ in nothing but the grade
		if float(_query.get_max_abs_curvature_ahead(d, 0.0, 70.0)["abs_curvature"]) < 0.004 and _query.sample_slope_at(d + 30.0) < steepest:
			steepest = _query.sample_slope_at(d + 30.0)
			at = d
		d += 5.0
	var gained := {}
	for id: StringName in [&"fujiwara", &"nakazato", &"shingo", &"kogashiwa"]:
		var driver: DriverProfile = WorldSim.get_driver_by_id(id)
		var both: Array[float] = []
		for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
			_query.set_direction(direction)
			_brain.vehicle = null
			_car.setup(0, driver, WorldSim.get_vehicle_by_id(driver.default_vehicle_id), _query, 0.0)
			_car.place_on_track(at if direction == RaceRule.Direction.DOWNHILL else _query.total_length_m - at - 70.0, 0.0)
			_car.race_frozen = false
			_car.linear_velocity = -_car.global_transform.basis.z * 15.0
			_car.steer_input = 0.0
			_car.throttle_input = 1.0
			for i in range(300):
				await get_tree().physics_frame
			both.append(_car.speed_mps - 15.0)
		gained[id] = both
	_query.set_direction(RaceRule.Direction.DOWNHILL)
	print("INFO: speed gained in 2.5 s [down, up] at %.0f%% grade: %s" % [steepest * 100.0, gained])
	for id: StringName in gained:
		_assert(gained[id][0] > gained[id][1] + 2.0, "%s: gains more speed downhill than up" % id)
	_assert(gained[&"fujiwara"][1] / gained[&"nakazato"][1] < gained[&"fujiwara"][0] / gained[&"nakazato"][0], "Downhill hides the AE86's missing power")


## What the misfiring system and a busy right foot are for, and that a rebuilt car is another car.
func _check_turbos() -> void:
	var boost_left := func(spec: VehicleSpec, blips: bool) -> float:
		var engine := DrivetrainSolver.new()
		engine.blips = blips
		engine.settle(spec, 20.0)
		for i in range(120):
			engine.step(spec, 20.0, 1.0, 1.0 / 120.0)
		for i in range(120):
			engine.step(spec, 20.0, 0.0, 1.0 / 120.0)
		return engine.turbo_boost
	var plain: float = boost_left.call(WorldSim.get_vehicle_by_id(&"evo4_awd"), false)
	_assert(plain < 0.2, "Off the throttle a turbo slows down (%.2f)" % plain)
	_assert(float(boost_left.call(WorldSim.get_vehicle_by_id(&"evo3_awd"), false)) > 0.7, "The misfiring system keeps the boost up")
	_assert(float(boost_left.call(WorldSim.get_vehicle_by_id(&"fd3s_fr"), true)) > float(boost_left.call(WorldSim.get_vehicle_by_id(&"fd3s_fr"), false)) + 0.3, "Stabbing the throttle keeps the boost up")
	var fc := WorldSim.get_vehicle_by_id(&"fc3s_fr")
	_assert(fc.with_parts(["GEARS_SHORT"]).final_drive_ratio > fc.final_drive_ratio and fc.with_parts([]) == fc, "Parts change the car, and only where they are fitted")


## One budget of grip per tire: steering is paid for with speed.
func _check_grip_budget() -> void:
	var straight := await _full_throttle(0.0)
	var weaving := await _full_throttle(0.22)
	_assert(weaving < straight - 0.8, "Weaving costs speed (%.1f vs %.1f m/s)" % [weaving, straight])
	var corner := SimcadeTireModel.get_force(1000.0, 0.0, 0.9)
	var both := SimcadeTireModel.get_force(1000.0, 800.0, 0.9)
	_assert(absf(both.y) < absf(corner.y) * 0.65 and both.length() < 1001.0, "Braking or power takes grip from cornering")
	_assert(SimcadeTireModel.get_side_share(3.0) < SimcadeTireModel.get_side_share(0.95) * 0.93, "Past its limit a tire slides and holds less")
	_assert(SimcadeTireModel.get_side_share(1.0) > 0.999 and SimcadeTireModel.get_side_share(1.6) < 1.0 and SimcadeTireModel.get_slide_amount(0.98) == 0.0, "Up to 100 % it is grip, beyond that it slides")
	_assert(rad_to_deg(SimcadeTireModel.PEAK_SLIP_RAD) < 6.5, "Nobody hangs the tail out on static friction (100 %% at %.1f degrees)" % rad_to_deg(SimcadeTireModel.PEAK_SLIP_RAD))
	for spec in WorldSim.vehicles:
		var id := spec.vehicle_id
		_assert(spec.get_corner_limit(0.10, false) < spec.get_corner_limit(0.0, false) - 0.01, "%s: corners worse on a climb" % id)
		_assert(spec.get_corner_limit(0.0, true) < spec.get_corner_limit(0.0, false), "%s: a slide holds less than grip" % id)
	var gtr := WorldSim.get_vehicle_by_id(&"r32_awd")
	var weight := gtr.mass_kg * 9.81
	var nose := SimcadeTireModel.get_axle_grip(gtr, true, weight * gtr.front_weight, 1.05) / gtr.front_weight
	var tail := SimcadeTireModel.get_axle_grip(gtr, false, weight * (1.0 - gtr.front_weight), 1.05) / (1.0 - gtr.front_weight)
	_assert(nose < tail * 0.98, "The GT-R's heavy nose gives up before its tail")
	_assert(SimcadeTireModel.get_drive_limit(gtr) > SimcadeTireModel.get_drive_limit(WorldSim.get_vehicle_by_id(&"ek9_ff")) * 1.4, "Four driven wheels launch, two front ones spin")
	await _check_sliding()


## Understeer and oversteer are not effects that are switched on: a hand on the wheel or the
## handbrake is all this test uses.
func _check_sliding() -> void:
	var gentle := await _throw(&"r32_awd", 0.14, false, false)
	var greedy := await _throw(&"r32_awd", 1.0, false, false)
	_assert(greedy[1] > 0.8, "Full lock at speed: the front tires slide (%.2f)" % greedy[1])
	_assert(greedy[0] < gentle[0] * 1.25, "Understeer: seven times the lock turns the car no further (%.2f vs %.2f rad)" % [greedy[0], gentle[0]])
	var pulled := await _throw(&"ae86_fr", 0.25, true, false, 14.0, 90)
	_assert(pulled[2] > 0.8 and pulled[3] > 10.0, "Oversteer: the handbrake lets the tail go (%.0f deg)" % pulled[3])
	var powered := await _throw(&"ae86_fr", 0.30, false, true, 10.0, 110)
	var coasting := await _throw(&"ae86_fr", 0.30, false, false, 10.0, 110)
	_assert(powered[3] > coasting[3] + 3.0, "Power takes grip from the driven tail (%.0f vs %.0f deg)" % [powered[3], coasting[3]])


## Turns in on a straight with a fixed wheel. Returns [path turned, front slide, rear slide, slip angle].
func _throw(vehicle_id: StringName, steer: float, handbrake: bool, power: bool, from_mps: float = 18.0, ticks: int = 60) -> Array[float]:
	_brain.vehicle = null
	_car.setup(0, WorldSim.get_driver_by_id(&"nakazato"), WorldSim.get_vehicle_by_id(vehicle_id), _query, 0.0)
	_car.place_on_track(60.0, -3.0)
	_car.race_frozen = false
	_car.linear_velocity = -_car.global_transform.basis.z * from_mps
	_car.steer_input = steer
	_car.throttle_input = 1.0 if power else 0.0
	_car.brake_input = 0.0
	var before := _car.linear_velocity
	var most: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for i in range(ticks):
		if i == 48:
			most[0] = before.angle_to(_car.linear_velocity)
		_car.handbrake_input = handbrake and i > 12
		await get_tree().physics_frame
		most[1] = maxf(most[1], _car.front_slide)
		most[2] = maxf(most[2], _car.rear_slide)
		most[3] = maxf(most[3], absf(_car.slip_angle_deg))
	_car.steer_input = 0.0
	_car.throttle_input = 0.0
	_car.handbrake_input = false
	return most


func _full_throttle(weave: float) -> float:
	_brain.vehicle = null
	_car.place_on_track(60.0, 0.0)
	_car.race_frozen = false
	_car.linear_velocity = -_car.global_transform.basis.z * 14.0
	_car.throttle_input = 1.0
	for i in range(300):
		_car.steer_input = weave * signf(sin(i * TAU / 100.0))
		_car.desired_yaw_rate = _car.steer_input * 2.0
		await get_tree().physics_frame
	var speed := _car.speed_mps
	_car.steer_input = 0.0
	_car.throttle_input = 0.0
	_car.desired_yaw_rate = 0.0
	return speed


func _check_brake_lamps() -> void:
	_car.brake_input = 0.0
	_car._update_visuals(0.01, 0.0, 0.0)
	var dark := not _car.brake_lamps_on
	_car.brake_input = 0.6
	_car._update_visuals(0.01, 0.0, 0.0)
	_assert(dark and _car.brake_lamps_on, "Brake lamps are lit while braking and only then")
	_car.brake_input = 0.0



## Spun round with the nose against the barrier: back out and drive on.
func _check_across_the_road() -> void:
	_setup(WorldSim.get_driver_by_id(&"fujiwara"), WorldSim.rules[3].on_track(WorldSim.tracks[0]))
	_car.place_on_track(800.0, 2.0)
	_car.race_frozen = false
	_car.global_rotate(Vector3.UP, -PI * 0.5)
	var s := 0.0
	while _car.track_progress_m < 830.0 and s < 14.0:
		await get_tree().physics_frame
		s += get_physics_process_delta_time()
	_assert(s < 10.0, "A car across the road backs out and drives on (%.1f s)" % s)


func _check_barriers() -> void:
	var at := 150.0
	var half := float(_query.sample_at(at)["width"]) * 0.5
	var free := await _coast(at, 0.0, 0.0, 40)
	var brush := await _coast(at, half - 0.95, 1.0, 40)
	_assert(brush > free * 0.93, "Brushing a barrier is forgiven (%.1f vs %.1f m/s)" % [brush, free])
	_assert(_car.wall_hits == 0, "A brush does not count as a hit")
	var crash := await _coast(at, half - 0.95, 4.5, 40)
	_assert(crash < free * 0.75, "Hitting a barrier hurts (%.1f vs %.1f m/s)" % [crash, free])
	_assert(_car.wall_hits > 0 and _car.wall_recovery_s > 0.0, "The driver has to gather the car up after a hit")


func _coast(at_m: float, lat_m: float, outward_mps: float, ticks: int) -> float:
	_brain.vehicle = null
	_car.place_on_track(at_m, lat_m)
	_car.race_frozen = false
	var s := _query.sample_at(at_m)
	_car.linear_velocity = (s["tangent"] as Vector3) * 25.0 + (s["right"] as Vector3) * signf(lat_m) * outward_mps
	for _i in range(ticks):
		await get_tree().physics_frame
	return _car.linear_velocity.length()


## Hairpins under 20 m radius, steepest descent and steepest climb each road must offer.
const ROADS: Dictionary = {
	&"akina": [13, -0.07, -0.1], &"myogi": [2, -0.04, 0.04], &"usui": [4, -0.055, 0.09],
	&"akagi": [16, -0.09, -0.1], &"irohazaka": [28, -0.09, -0.1],
	&"shionari": [2, -0.05, 0.02], &"shimonaki": [6, -0.075, 0.075],
	&"shomaru": [7, -0.07, -0.02], &"tsubaki": [5, -0.07, -0.02],
}


## Practice waits until the car in the game and the one in tools/four_wheel.py are the same. Whoever is listed here
## drives the planned racing line. Empty both lists after tools/run_practice.sh.
const NOT_PRACTICED_DRIVERS: Array[StringName] = [&"nagisa", &"reiji", &"toma", &"sayo", &"mako", &"wataru"]
const NOT_PRACTICED_ROADS: Array[StringName] = [&"shionari", &"shimonaki", &"shomaru", &"tsubaki"]


func _check_road() -> void:
	for track in WorldSim.tracks:
		var id := track.track_id
		var began := Time.get_ticks_msec()
		_stage.use_track(track)
		print("INFO: %s built in %d ms" % [id, Time.get_ticks_msec() - began])
		_query = _stage.track_query
		var lengths := track.get_sector_lengths()
		var edge := 0.0
		_assert(lengths.size() == track.sectors.size(), "%s: every sector has its road" % id)
		for i in range(lengths.size()):
			_assert(is_equal_approx(track.sectors[i].start_distance_m, edge), "%s: sector %d data starts where the road does" % [id, i])
			edge += lengths[i]
		_assert(absf(edge - track.total_length_m) < 0.5, "%s: data length matches the road" % id)

		var hairpins := 0
		var in_hairpin := false
		var steepest := 0.0
		var climb := 0.0
		for i in range(_query.get_sample_count()):
			var s := _query.get_downhill_sample(i)
			var tight := absf(float(s["curvature"])) > 1.0 / 20.0
			if tight and not in_hairpin:
				hairpins += 1
			in_hairpin = tight
			steepest = minf(steepest, float(s["slope"]))
			climb = maxf(climb, float(s["slope"]))
		var want: Array = ROADS[id]
		_assert(hairpins == want[0], "%s: %d real hairpins (got %d)" % [id, want[0], hairpins])
		_assert(steepest <= want[1] and climb >= want[2], "%s: falls and climbs (%.0f%% .. %+.0f%%)" % [id, steepest * 100.0, climb * 100.0])
		for driver in WorldSim.drivers:
			for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
				if track.supports(direction):
					var line := track.practiced.get_line(driver.driver_id, direction, _query.total_length_m) if track.practiced != null else PackedFloat32Array()
					var new_here := driver.driver_id in NOT_PRACTICED_DRIVERS or id in NOT_PRACTICED_ROADS
					_assert(line.is_empty() == new_here, "%s %s %s (direction %d)" % [driver.driver_id, "has not practiced" if new_here else "knows", id, direction])
		_check_lines(id)
		_check_apart(id)
	_stage.use_track(WorldSim.tracks[0])
	_query = _stage.track_query


## The road never runs into itself: legs far apart along the way keep their distance.
func _check_apart(id: StringName) -> void:
	var points := _query.get_positions()
	var step := _query.total_length_m / maxf(points.size() - 1, 1)
	var skip := int(45.0 / step)
	var closest := INF
	for i in range(0, points.size(), 4):
		for j in range(i + skip, points.size(), 4):
			closest = minf(closest, Vector2(points[i].x - points[j].x, points[i].z - points[j].z).length())
	_assert(closest > 20.0, "%s: the road keeps clear of itself (%.0f m)" % [id, closest])


## Out-in-out: at each apex the line is on the inside, and before it on the outside.
func _check_lines(id: StringName) -> void:
	for line: TrackQueryService.Line in [TrackQueryService.Line.GRIP, TrackQueryService.Line.DRIFT]:
		var bad := 0
		for i in range(20, _query.get_sample_count() - 20):
			var s := _query.get_downhill_sample(i)
			var c := float(s["curvature"])
			if absf(c) < 1.0 / 16.0 or absf(c) < absf(float(_query.get_downhill_sample(i - 1)["curvature"])) or absf(c) < absf(float(_query.get_downhill_sample(i + 1)["curvature"])):
				continue
			var at := float(s["distance_m"])
			if float(_query.get_max_abs_curvature_ahead(at - 75.0, 0.0, 45.0)["abs_curvature"]) > 1.0 / 45.0:
				continue  # straight out of another bend: no room to set the car up wide
			if _query.line_lat_at(at, line) * signf(c) < 1.0 or _query.line_lat_at(at - 34.0, line) * signf(c) > 0.0:
				bad += 1
		_assert(bad == 0, "%s: line %d runs out-in-out through every hairpin (%d bad)" % [id, line, bad])


## A chaser 8 m behind, on the way to a right-hander (+), who did better_by m/s more at the same spot.
func _plan_after_chase(better_by: float) -> OvertakePlan:
	var plan := OvertakePlan.new()
	for i in range(600):
		var at := 100.0 + i * 0.2
		plan.observe(1.0 / 120.0, at, 20.0 + better_by, 20.0 + better_by, false, at + 8.0, 20.0)
	return plan


func _check_tire_wear() -> void:
	var worn_rear := SimcadeTireModel.new()
	worn_rear.rear_wear = 0.95
	_assert(worn_rear.get_drive_wear_mult(0.0) < 0.86, "Worn rear tires: a rear-driven car has no drive left")
	_assert(worn_rear.get_drive_wear_mult(1.0) == 1.0, "... a front-driven car does not care")
	var worn_front := SimcadeTireModel.new()
	worn_front.front_wear = 0.95
	var driver := WorldSim.drivers[0]
	var speeds: Array[float] = []
	for t: SimcadeTireModel in [SimcadeTireModel.new(), worn_front]:
		var plan := RacingLinePlanner.compute_target_state(_query, HAIRPIN_START_M + 25.0, 15.0, driver, WorldSim.get_vehicle_by_id(driver.default_vehicle_id), &"", 0.0, 999.0, t)
		speeds.append(float(plan["target_speed_mps"]))
	_assert(speeds[1] < speeds[0] * 0.985, "Worn front tires: slower corners (%.1f vs %.1f m/s)" % [speeds[1], speeds[0]])
	var alone := SimcadeTireModel.new()
	var chasing := SimcadeTireModel.new()
	for i in range(100):
		alone.step_wear(0.2, 0.1, 0.0, 1.0, 0.0, 20.0, 0.0, 1.0, 0.1)
		chasing.step_wear(0.2, 0.1, 0.0, 1.0, 0.0, 20.0, 1.0, 1.0, 0.1)
	_assert(chasing.front_wear > alone.front_wear * 1.2 and is_equal_approx(chasing.rear_wear, alone.rear_wear), "Following closely wears the front tires faster")


func _check_pressure() -> void:
	var calm := DriverPressure.new()
	var nervous := DriverPressure.new()
	for i in range(850):
		calm.update(0.02, 6.0, 0.95, 0.5, 1.0)
		nervous.update(0.02, 6.0, 0.48, 0.5, 1.0)
	_assert(nervous.is_breaking() and not calm.is_breaking(), "A nervous driver cracks first (17 s with a car on the bumper)")
	var before := calm.level
	for i in range(250):
		calm.update(0.02, 30.0, 0.95, 0.5, 1.0)
	_assert(calm.level < before - 0.1, "Pulling clear relieves the pressure")
	for i in range(4000):
		calm.update(0.02, 6.0, 0.95, 0.5, 1.0)
	_assert(calm.is_breaking(), "Even a calm driver cracks in the end")
	_assert(calm.get_pace_bonus() > nervous.get_pace_bonus() * 0.99 and calm.get_pace_bonus() > 0.02, "Pressure makes a driver faster")
	calm.release_after_big_mistake()
	_assert(calm.level < 0.2, "A big mistake lets the pressure out")
	var chaser := DriverPressure.new()
	for i in range(500):
		chaser.update(0.02, -8.0, 0.8, 0.5, 1.0)
	_assert(chaser.level == 0.0, "A chaser on the bumper feels no pressure")
	for i in range(500):
		chaser.update(0.02, -35.0, 0.8, 0.5, 1.0)
	_assert(chaser.level > 0.3, "A chaser who is losing the leader does")
	before = chaser.level
	chaser.release_after_small_mistake()
	_assert(chaser.level < before, "A small mistake lets some pressure out")


func _check_overtake_plan() -> void:
	var dt := 1.0 / 120.0
	var plan := _plan_after_chase(-1.0)
	_assert(not plan.decide(dt, true, 8.0, 0.0, 0.05, false, 0.0), "No pass is tried on a faster car")
	plan = _plan_after_chase(1.5)
	_assert(plan.decide(dt, true, 8.0, -1.5, 0.05, false, 0.0) and plan.phase == OvertakePlan.Phase.INSIDE and plan.side == 1.0, "Leader on the outside: go up the inside")
	plan = _plan_after_chase(1.5)
	_assert(plan.decide(dt, true, 8.0, 1.5, 0.05, false, 0.0) and plan.phase == OvertakePlan.Phase.OUTSIDE and plan.side == -1.0, "Leader covers the inside: go round the outside")
	var carried := OvertakePlan.new()
	carried.phase = plan.phase
	carried.side = plan.side
	_assert(plan.decide(dt, true, 5.0, 0.5, 0.05, true, 1.2) and plan.phase == OvertakePlan.Phase.SWITCHBACK and plan.side == 1.0, "Leader washes wide: switch back to the inside")
	_assert(carried.decide(dt, true, 1.0, 0.0, -0.05, false, 0.0) and carried.phase == OvertakePlan.Phase.INSIDE and carried.side == -1.0, "The outside becomes the inside of the next corner")


## The other car sits in front and the right side of the road is free.
func _check_live_line() -> void:
	var line := LiveLine.new()
	line.setup(1000.0)
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var bends := PackedFloat32Array()
	var edges := PackedVector2Array()
	for i in range(LiveLine.COUNT):
		low.append(-3.0)
		high.append(3.0)
		bends.append(0.0)
		edges.append(Vector2(-3.0, 3.0))
	line.solve(LiveLine.get_first(100.0), low, high, edges, bends, 30.0)
	_assert(not line.is_active(), "Free road: the practised line it is")
	low.fill(2.2)
	var speed := 35.0
	var hardest := 0.0
	var widest := 0.0
	var at := 100.0
	while at < 190.0:
		line.solve(LiveLine.get_first(at), low, high, edges, bends, speed * AIDriverBrain.LANE_CHANGE_S)
		for step in range(8):
			at += speed / 120.0
			hardest = maxf(hardest, absf(line.bend_at(at)) * speed * speed)
			widest = maxf(widest, line.shift_at(at))
	_assert(absf(line.shift_at(at) - 2.2) < 0.15, "Blocked: the car ends up in the free lane (%.2f m)" % line.shift_at(at))
	_assert(hardest < 8.0, "Changing lanes at 126 km/h stays well inside the grip (%.1f m/s2)" % hardest)
	_assert(widest < 3.0, "... and never runs into the barrier (%.2f m)" % widest)


## Where to brake follows from the line really driven, and from who is in front.
func _check_braking_points() -> void:
	var driver := WorldSim.drivers[1]
	var spec := WorldSim.get_vehicle_by_id(driver.default_vehicle_id)
	var tires := SimcadeTireModel.new()
	var at := HAIRPIN_START_M - 25.0
	var own := RacingLinePlanner.compute_target_state(_query, at, 25.0, driver, spec, &"", 0.0, 999.0, tires)
	var behind := RacingLinePlanner.compute_target_state(_query, at, 25.0, driver, spec, &"", 0.0, 6.0, tires, 0.0, null, 1.0, -1, TrackQueryService.Line.GUTTER, 1.0, AIDriverBrain.CAR_LENGTH_M)
	var earlier := RacingLinePlanner.compute_target_state(_query, at + AIDriverBrain.CAR_LENGTH_M, 25.0, driver, spec, &"", 0.0, 999.0, tires)
	_assert(absf(float(behind["target_speed_mps"]) - float(earlier["target_speed_mps"])) < 0.6 and float(behind["target_speed_mps"]) < float(own["target_speed_mps"]) - 0.4,
		"Following: brakes a car length sooner (%.1f instead of %.1f m/s)" % [behind["target_speed_mps"], own["target_speed_mps"]])
	var late := RacingLinePlanner.compute_target_state(_query, at, 25.0, driver, spec, &"late_brake", 0.0, 6.0, tires)
	_assert(float(late["target_speed_mps"]) > float(own["target_speed_mps"]) + 0.4, "Passing: brakes later (%.1f m/s)" % late["target_speed_mps"])
	at = HAIRPIN_START_M - 10.0
	own = RacingLinePlanner.compute_target_state(_query, at, 25.0, driver, spec, &"", 0.0, 999.0, tires)
	# Pushed to the inside before the hairpin, there is less of a curve to work with.
	var inside := signf(float(_query.get_max_abs_curvature_ahead(at, 0.0, 90.0)["signed_curvature"]))
	var live := LiveLine.new()
	live.setup(_query.total_length_m)
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var bends := PackedFloat32Array()
	var edges := PackedVector2Array()
	var first := LiveLine.get_first(at)
	for i in range(LiveLine.COUNT):
		var here := (first + i) * LiveLine.STEP_M
		var lat := _query.line_lat_at(here, TrackQueryService.Line.GRIP)
		edges.append(Vector2(-3.2 - lat, 3.2 - lat))
		low.append((1.0 if inside > 0.0 else -3.2) - lat)
		high.append((3.2 if inside > 0.0 else -1.0) - lat)
		bends.append(_query.line_curvature_at(here, TrackQueryService.Line.GRIP))
	for i in range(12):
		live.solve(first, low, high, edges, bends, 20.0)
	var tight := RacingLinePlanner.compute_target_state(_query, at, 25.0, driver, spec, &"", 0.0, 6.0, tires, 0.0, live)
	_assert(float(tight["target_speed_mps"]) < float(own["target_speed_mps"]) - 0.2, "A tighter line needs earlier braking (%.1f m/s)" % tight["target_speed_mps"])


func _assert(ok: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures.append(label)
