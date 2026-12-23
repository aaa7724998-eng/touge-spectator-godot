class_name AIDriverBrain
extends Node

var vehicle: TougeVehicle = null
var opponent: TougeVehicle = null
var driver_profile: DriverProfile = null
var track_query: TrackQueryService = null

var evaluator := ManeuverEvaluator.new()
var _rng := RandomNumberGenerator.new()
var _mistake_timer: float = 0.0
var _mistake_cooldown: float = 6.0
var _stuck_timer: float = 0.0
var active_style_key: String = "STYLE_DRIFT"
var active_maneuver_id: StringName = &""
var active_maneuver_key: String = ""


func setup(v: TougeVehicle, opp: TougeVehicle, driver: DriverProfile, query: TrackQueryService) -> void:
	vehicle = v
	opponent = opp
	driver_profile = driver
	track_query = query
	active_style_key = driver.get_style_key() if driver != null else "STYLE_DRIFT"
	_rng.randomize()
	evaluator.reset()


func _physics_process(delta: float) -> void:
	if vehicle == null or driver_profile == null or track_query == null:
		return
	if vehicle.race_frozen:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.0
		vehicle.steer_input = 0.0
		vehicle.handbrake_input = false
		return

	var opponent_gap_m := 999.0
	var opponent_lat := 0.0
	if opponent != null and is_instance_valid(opponent):
		opponent_gap_m = opponent.track_progress_m - vehicle.track_progress_m
		opponent_lat = opponent.lateral_offset_m

	var curv_ahead := track_query.get_max_abs_curvature_ahead(vehicle.track_progress_m, 10.0, 95.0)
	var man := evaluator.evaluate(
		delta,
		vehicle,
		driver_profile,
		opponent_gap_m,
		curv_ahead,
		vehicle.current_sector,
		_rng
	)

	active_maneuver_id = man["maneuver_id"]
	active_maneuver_key = man["label_key"]
	vehicle.headlights_on = bool(man["headlights_on"])

	if bool(man["newly_triggered"]):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, active_maneuver_id, active_maneuver_key)

	# Determine active driving style badge dynamically
	if vehicle.is_drifting or (bool(man["want_drift"]) and float(curv_ahead["abs_curvature"]) > 0.018):
		active_style_key = "STYLE_DRIFT"
	else:
		active_style_key = "STYLE_GRIP"

	var plan := RacingLinePlanner.compute_target_state(
		track_query,
		vehicle.track_progress_m,
		vehicle.speed_mps,
		driver_profile,
		vehicle.vehicle_spec,
		active_maneuver_id,
		opponent_lat,
		opponent_gap_m
	)

	var target_world: Vector3 = plan["target_world"]
	var target_speed_mps := float(plan["target_speed_mps"])

	# Small rubber-band tension keeper so battles stay thrillingly tight without breaking physics fairness
	if opponent_gap_m > 26.0 and opponent_gap_m < 62.0:
		target_speed_mps *= 1.07
	elif opponent_gap_m < -38.0 and opponent_gap_m > -62.0:
		target_speed_mps *= 0.96

	# Occasional subtle human mistake influenced by composure_under_pressure
	_mistake_cooldown = maxf(0.0, _mistake_cooldown - delta)
	if _mistake_timer > 0.0:
		_mistake_timer -= delta
	elif _mistake_cooldown <= 0.0 and absf(opponent_gap_m) < 18.0:
		var pressure := 1.0 - driver_profile.composure_under_pressure
		if _rng.randf() < driver_profile.base_mistake_probability * (0.5 + pressure) * delta:
			_mistake_timer = 0.55
			_mistake_cooldown = 14.0

	# Steering angle toward lookahead target + smooth drift counter-steer blending
	var to_target := (target_world - vehicle.global_position)
	var fwd := -vehicle.global_transform.basis.z
	var right := vehicle.global_transform.basis.x
	var local_x := to_target.dot(right)
	var local_z := maxf(to_target.dot(fwd), 0.1)
	var aim_angle := atan2(local_x, local_z)

	var steer := clampf(aim_angle * 2.15, -1.0, 1.0)
	if vehicle.is_drifting:
		# Subtle counter-steer stabilization to hold photogenic drift angles
		var slip_rad := deg_to_rad(vehicle.slip_angle_deg)
		steer = clampf(steer - slip_rad * 0.42 * driver_profile.focus, -1.0, 1.0)

	# Side-by-side clean racing nudge avoidance
	if absf(opponent_gap_m) < 5.5 and absf(opponent_lat - vehicle.lateral_offset_m) < 2.25:
		var repel_dir := signf(vehicle.lateral_offset_m - opponent_lat)
		if repel_dir == 0.0:
			repel_dir = 1.0 if vehicle.slot_index == 0 else -1.0
		steer = clampf(steer + repel_dir * 0.24, -1.0, 1.0)

	if _mistake_timer > 0.0:
		steer = clampf(steer + 0.18 * sin(_mistake_timer * 10.0), -1.0, 1.0)
		target_speed_mps *= 0.90

	# Throttle & brake controller
	var speed_err := target_speed_mps - vehicle.speed_mps
	var throttle := 0.0
	var brake := 0.0
	if speed_err > -0.8:
		throttle = clampf(0.45 + speed_err * 0.16, 0.0, 1.0)
	else:
		brake = clampf((-speed_err - 0.5) * 0.18, 0.0, 1.0)
		throttle = 0.12 if vehicle.is_drifting else 0.0

	# Drift initiation with brief handbrake pulse on sharp hairpins for drift specialists
	var want_handbrake := (
		bool(man["want_drift"])
		and float(curv_ahead["abs_curvature"]) > 0.028
		and float(curv_ahead["distance_ahead"]) < 26.0
		and vehicle.speed_kmh > 62.0
		and absf(vehicle.slip_angle_deg) < 13.0
	)

	# Anti-stuck safeguard
	if vehicle.speed_mps < 2.5:
		_stuck_timer += delta
		if _stuck_timer > 1.8:
			throttle = 1.0
			brake = 0.0
			steer = clampf(-vehicle.lateral_offset_m * 0.25, -0.6, 0.6)
	else:
		_stuck_timer = 0.0

	vehicle.steer_input = lerpf(vehicle.steer_input, steer, clampf(delta * 10.5, 0.0, 1.0))
	vehicle.throttle_input = throttle
	vehicle.brake_input = brake
	vehicle.handbrake_input = want_handbrake
