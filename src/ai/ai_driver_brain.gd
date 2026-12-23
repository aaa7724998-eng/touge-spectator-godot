class_name AIDriverBrain
extends Node

## Reference-grade Simcade Touge AI Controller:
## - Stanley + Curvature Feed-Forward + Yaw-Damped steering (zero straight-line snaking)
## - Structured 4-phase Drift state machine (ENTRY -> SUSTAIN -> EXIT) with CORRECT-SIGN counter-steer
## - Razor-sharp O-I-O Grip mode keeping tire slip < 8-10 deg
## - Bounded, believable mistake model (minor execution loss only; rare explicit final-stretch gamble)

enum DriftPhase { NONE, ENTRY, SUSTAIN, EXIT }

var vehicle: TougeVehicle = null
var opponent: TougeVehicle = null
var driver_profile: DriverProfile = null
var track_query: TrackQueryService = null

var evaluator := ManeuverEvaluator.new()
var _rng := RandomNumberGenerator.new()
var _allow_final_gamble: bool = true

var drift_phase: DriftPhase = DriftPhase.NONE
var _drift_entry_timer: float = 0.0
var _drift_exit_timer: float = 0.0
var _smoothed_target_lat: float = 0.0
var _mistake_timer: float = 0.0
var _mistake_cooldown: float = 9.0
var _mistake_side: float = 1.0
var _filtered_yaw_rate: float = 0.0
var _stuck_timer: float = 0.0

var active_style_key: String = "STYLE_DRIFT"
var active_maneuver_id: StringName = &""
var active_maneuver_key: String = ""


func setup(
	v: TougeVehicle,
	opp: TougeVehicle,
	driver: DriverProfile,
	query: TrackQueryService,
	seed_value: int = -1,
	allow_final_gamble: bool = true
) -> void:
	vehicle = v
	opponent = opp
	driver_profile = driver
	track_query = query
	_allow_final_gamble = allow_final_gamble
	active_style_key = driver.get_style_key() if driver != null else "STYLE_DRIFT"
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	evaluator.reset()
	drift_phase = DriftPhase.NONE
	_drift_entry_timer = 0.0
	_drift_exit_timer = 0.0
	_smoothed_target_lat = v.lateral_offset_m if v != null else 0.0
	_mistake_timer = 0.0
	_mistake_cooldown = 9.0
	_filtered_yaw_rate = 0.0
	_stuck_timer = 0.0


func _physics_process(delta: float) -> void:
	if vehicle == null or driver_profile == null or track_query == null:
		return
	if vehicle.race_frozen:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.0
		vehicle.steer_input = 0.0
		vehicle.handbrake_input = false
		vehicle.target_slip_angle_deg = 0.0
		vehicle.is_gamble_active = false
		drift_phase = DriftPhase.NONE
		vehicle.drift_phase_name = &"NONE"
		_smoothed_target_lat = vehicle.lateral_offset_m
		_filtered_yaw_rate = 0.0
		return

	var opponent_gap_m := 999.0
	var opponent_lat := 0.0
	if opponent != null and is_instance_valid(opponent):
		opponent_gap_m = opponent.track_progress_m - vehicle.track_progress_m
		opponent_lat = opponent.lateral_offset_m

	var progress_ratio := clampf(vehicle.track_progress_m / maxf(track_query.total_length_m, 1.0), 0.0, 1.0)
	var curv_ahead := track_query.get_max_abs_curvature_ahead(vehicle.track_progress_m, 8.0, 90.0)
	var man := evaluator.evaluate(
		delta,
		vehicle,
		driver_profile,
		opponent_gap_m,
		curv_ahead,
		vehicle.current_sector,
		_rng,
		progress_ratio,
		_allow_final_gamble
	)

	active_maneuver_id = man["maneuver_id"]
	active_maneuver_key = man["label_key"]
	vehicle.headlights_on = bool(man["headlights_on"])
	vehicle.is_gamble_active = (active_maneuver_id == &"final_gamble")

	if bool(man["newly_triggered"]):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, active_maneuver_id, active_maneuver_key)

	var is_drift_driver := (driver_profile.preferred_style == DriverProfile.DrivingStyle.DRIFT)
	var is_grip_driver := (driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP)
	vehicle.is_grip_mode = is_grip_driver and (active_maneuver_id != &"final_gamble")

	# Plan multi-sample speed & C1-smooth racing line
	var brake_fade_mult := vehicle.tires.get_brake_fade_multiplier()
	var plan := RacingLinePlanner.compute_target_state(
		track_query,
		vehicle.track_progress_m,
		vehicle.speed_mps,
		driver_profile,
		vehicle.vehicle_spec,
		active_maneuver_id,
		opponent_lat,
		opponent_gap_m,
		brake_fade_mult,
		vehicle.is_gamble_active
	)

	var raw_target_lat := float(plan["target_lat"])
	var target_speed_mps := float(plan["target_speed_mps"])
	var v_corner_safe_mps := float(plan["v_corner_safe_mps"])
	var curv_ff := float(plan["curvature_feedforward"])
	var abs_curv_now := absf(vehicle.current_curvature)
	var lookahead_sample: Dictionary = plan["lookahead_sample"]

	# Bounded rubber-band pacing (straightaways only — NEVER exceeds physical corner entry speed!)
	if opponent_gap_m > 22.0 and opponent_gap_m < 90.0:
		target_speed_mps = minf(target_speed_mps * 1.05, v_corner_safe_mps)
	elif opponent_gap_m < -30.0 and opponent_gap_m > -90.0:
		target_speed_mps *= 0.96

	# Bounded, believable Minor Execution Loss (NO sinusoidal steering wobble, NO unforced spins)
	_mistake_cooldown = maxf(0.0, _mistake_cooldown - delta)
	if _mistake_timer > 0.0:
		_mistake_timer -= delta
	elif _mistake_cooldown <= 0.0 and absf(opponent_gap_m) < 16.0 and abs_curv_now > 0.012:
		var pressure := 1.0 - driver_profile.composure_under_pressure
		var mistake_prob := driver_profile.base_mistake_probability * (0.25 + pressure * 1.4) * delta
		if _rng.randf() < mistake_prob:
			_mistake_timer = _rng.randf_range(0.55, 0.90)
			_mistake_cooldown = 16.0
			_mistake_side = -signf(vehicle.current_curvature) if abs_curv_now > 0.005 else 1.0

	var cur_sample := track_query.sample_at(vehicle.track_progress_m)
	var road_half_w := float(cur_sample["width"]) * 0.5
	var max_lat := maxf(1.4, road_half_w - 1.55)

	if _mistake_timer > 0.0:
		raw_target_lat = clampf(raw_target_lat + _mistake_side * 0.45, -max_lat, max_lat)
		target_speed_mps *= lerpf(0.92, 0.88, 1.0 - driver_profile.composure_under_pressure)

	# Smooth proportional side-by-side racing lateral buffer (zero step jumps)
	var abs_gap := absf(opponent_gap_m)
	var lat_dist := absf(opponent_lat - vehicle.lateral_offset_m)
	if abs_gap < 6.0 and lat_dist < 2.6:
		var repel_dir := signf(vehicle.lateral_offset_m - opponent_lat)
		if repel_dir == 0.0:
			repel_dir = 1.0 if vehicle.slot_index == 0 else -1.0
		var gap_w := clampf(1.0 - abs_gap / 6.0, 0.0, 1.0)
		var lat_w := clampf(1.0 - lat_dist / 2.6, 0.0, 1.0)
		raw_target_lat = clampf(raw_target_lat + repel_dir * 1.15 * gap_w * lat_w, -max_lat, max_lat)

	# Low-pass filter target lateral offset for butter-smooth transitions
	_smoothed_target_lat = lerpf(_smoothed_target_lat, raw_target_lat, clampf(delta * 3.0, 0.0, 1.0))

	# --- 4-PHASE DRIFT STATE MACHINE ---
	var want_drift_now := (bool(man["want_drift"]) and not is_grip_driver)
	var peak_curv_ahead := float(curv_ahead["abs_curvature"])
	var dist_to_peak := float(curv_ahead["distance_ahead"])
	var corner_sign := signf(vehicle.current_curvature) if abs_curv_now > 0.010 else signf(float(curv_ahead["signed_curvature"]))

	var want_handbrake := false
	var target_slip_deg := 0.0
	var drift_throttle_floor := 0.0

	if want_drift_now and vehicle.speed_kmh > 38.0:
		var in_corner_zone := (abs_curv_now > 0.014) or (peak_curv_ahead > 0.018 and dist_to_peak < 24.0)
		match drift_phase:
			DriftPhase.NONE:
				if in_corner_zone:
					drift_phase = DriftPhase.ENTRY
					_drift_entry_timer = 0.0
			DriftPhase.ENTRY:
				_drift_entry_timer += delta
				var slip_mag := lerpf(21.0, 31.0, clampf(abs_curv_now / 0.030, 0.0, 1.0))
				if driver_profile.preferred_style == DriverProfile.DrivingStyle.HYBRID:
					slip_mag *= 0.62
				target_slip_deg = -corner_sign * slip_mag
				if abs_curv_now > 0.018 and absf(vehicle.slip_angle_deg) < 14.0 and _drift_entry_timer < 0.22 and vehicle.speed_kmh > 46.0:
					want_handbrake = true
				if absf(vehicle.slip_angle_deg) >= 15.0 or _drift_entry_timer >= 0.30:
					drift_phase = DriftPhase.SUSTAIN
			DriftPhase.SUSTAIN:
				var sustain_mag := lerpf(22.0, 33.0, clampf(abs_curv_now / 0.030, 0.0, 1.0))
				if driver_profile.preferred_style == DriverProfile.DrivingStyle.HYBRID:
					sustain_mag *= 0.60
				target_slip_deg = -corner_sign * sustain_mag
				drift_throttle_floor = 0.44
				if abs_curv_now < 0.011 and dist_to_peak > 22.0:
					drift_phase = DriftPhase.EXIT
					_drift_exit_timer = 0.0
			DriftPhase.EXIT:
				_drift_exit_timer += delta
				target_slip_deg = 0.0
				if _drift_exit_timer >= 0.32 or absf(vehicle.slip_angle_deg) < 6.0:
					drift_phase = DriftPhase.NONE
	else:
		drift_phase = DriftPhase.NONE
		target_slip_deg = 0.0

	vehicle.target_slip_angle_deg = target_slip_deg
	vehicle.max_slip_envelope_deg = 36.0 if is_drift_driver else (24.0 if driver_profile.preferred_style == DriverProfile.DrivingStyle.HYBRID else 9.5)
	vehicle.drift_phase_name = [&"NONE", &"ENTRY", &"SUSTAIN", &"EXIT"][int(drift_phase)]

	# Dynamic style badge
	if vehicle.is_drifting or drift_phase == DriftPhase.SUSTAIN:
		active_style_key = "STYLE_DRIFT"
	else:
		active_style_key = "STYLE_GRIP"

	# --- STANLEY + CURVATURE FEED-FORWARD + YAW-DAMPED STEERING ---
	var target_world: Vector3 = lookahead_sample["pos"] + lookahead_sample["right"] * _smoothed_target_lat
	var fwd := -vehicle.global_transform.basis.z
	var right := vehicle.global_transform.basis.x
	var up := vehicle.global_transform.basis.y

	var to_target := target_world - vehicle.global_position
	var local_x := to_target.dot(right)
	var local_z := maxf(to_target.dot(fwd), 1.5)
	var aim_angle := atan2(local_x, local_z)

	var cross_track_err := _smoothed_target_lat - vehicle.lateral_offset_m
	var stanley_term := atan2(cross_track_err * 0.48, maxf(vehicle.speed_mps, 8.0))

	var ackermann_rad := atan(2.50 * curv_ff)
	var ff_steer := ackermann_rad / deg_to_rad(TougeVehicle.MAX_STEER_DEG)

	var speed_norm := clampf(vehicle.speed_mps / 40.0, 0.0, 1.0)
	var aim_gain := lerpf(1.36, 0.85, speed_norm)
	var stanley_gain := lerpf(0.68, 0.42, speed_norm)
	var steer := aim_angle * aim_gain + stanley_term * stanley_gain + ff_steer * 0.80

	# Low-pass filtered yaw-rate damping (eliminates 120Hz trimesh seam tremor!)
	var raw_yaw_rate := vehicle.angular_velocity.dot(up)
	_filtered_yaw_rate = lerpf(_filtered_yaw_rate, raw_yaw_rate, clampf(delta * 10.0, 0.0, 1.0))
	steer += _filtered_yaw_rate * lerpf(0.05, 0.10, speed_norm)

	# CORRECT-SIGN counter-steer during drift sustain:
	# slip_angle_deg > 0 => tail RIGHT / nose LEFT => steer RIGHT (+slip_rad) to hold golden angle!
	if drift_phase == DriftPhase.SUSTAIN or (absf(vehicle.slip_angle_deg) > 14.0 and not is_grip_driver):
		var slip_rad := deg_to_rad(vehicle.slip_angle_deg)
		var cs_gain := lerpf(0.32, 0.48, driver_profile.focus)
		steer += slip_rad * cs_gain
	elif is_grip_driver and absf(vehicle.slip_angle_deg) > 5.5:
		steer += deg_to_rad(vehicle.slip_angle_deg) * 0.58

	steer = clampf(steer, -1.0, 1.0)

	# --- THROTTLE & BRAKE CONTROLLER ---
	var speed_err := target_speed_mps - vehicle.speed_mps
	var throttle := 0.0
	var brake := 0.0
	if speed_err > -0.6:
		throttle = clampf(0.42 + speed_err * 0.17, 0.0, 1.0)
	else:
		brake = clampf((-speed_err - 0.3) * 0.24, 0.0, 1.0)
		throttle = drift_throttle_floor if drift_phase == DriftPhase.SUSTAIN else 0.0

	if is_grip_driver and absf(vehicle.slip_angle_deg) > 6.5:
		throttle *= clampf(1.0 - (absf(vehicle.slip_angle_deg) - 6.5) * 0.12, 0.35, 1.0)

	if vehicle.speed_mps < 2.2:
		_stuck_timer += delta
		if _stuck_timer > 1.5:
			throttle = 1.0
			brake = 0.0
			want_handbrake = false
			steer = clampf(-vehicle.lateral_offset_m * 0.20, -0.5, 0.5)
	else:
		_stuck_timer = 0.0

	# Context-aware steering filter: calm and steady on straights, responsive in corners
	var on_straight := (abs_curv_now < 0.009 and absf(curv_ff) < 0.009)
	var steer_rate := 1.45 if on_straight else lerpf(3.4, 2.6, speed_norm)
	var steer_blend := 5.5 if on_straight else 8.2
	var max_step := steer_rate * delta
	var filtered_steer := lerpf(vehicle.steer_input, steer, clampf(delta * steer_blend, 0.0, 1.0))
	vehicle.steer_input = clampf(filtered_steer, vehicle.steer_input - max_step, vehicle.steer_input + max_step)
	vehicle.throttle_input = lerpf(vehicle.throttle_input, throttle, clampf(delta * 10.0, 0.0, 1.0))
	vehicle.brake_input = lerpf(vehicle.brake_input, brake, clampf(delta * 12.0, 0.0, 1.0))
	vehicle.handbrake_input = want_handbrake
