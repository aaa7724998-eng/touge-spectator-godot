class_name BroadcastDirector
extends Node

## Portrait-first (9:20 KEEP_WIDTH) Broadcast Director Camera Controller.
## Frames trailing car (lower-mid) -> lead car (center) -> upcoming corner (upper-mid)
## inside the unobstructed middle 55-60% battle band.

enum CameraMode { AUTO, CHASE, HELICOPTER, TRACKSIDE, BUMPER_WHEEL, SHOWCASE, GRID_INTRO }

const CAMERA_PITCH_FOLLOW: float = 0.25

var active_camera: Camera3D = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var track_builder: TougeTrackBuilder = null
var track_query: TrackQueryService = null

var mode: CameraMode = CameraMode.AUTO
var current_shot: CameraMode = CameraMode.CHASE
var focus_slot: int = 0

var _shot_timer: float = 0.0
var _min_shot_dur: float = 3.6
var _max_shot_dur: float = 7.6
var _elapsed: float = 0.0
var _cut_snap: bool = true
var _showcase_angle: float = 0.0


func setup(
	cam: Camera3D,
	va: TougeVehicle,
	vb: TougeVehicle,
	builder: TougeTrackBuilder,
	query: TrackQueryService
) -> void:
	active_camera = cam
	vehicle_a = va
	vehicle_b = vb
	track_builder = builder
	track_query = query
	if active_camera != null:
		active_camera.keep_aspect = Camera3D.KEEP_WIDTH
		active_camera.fov = 52.0
	if not EventBus.maneuver_triggered.is_connected(_on_maneuver_triggered):
		EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	if not EventBus.overtake_occurred.is_connected(_on_overtake_occurred):
		EventBus.overtake_occurred.connect(_on_overtake_occurred)
	_cut_snap = true
	_emit_mode()


func set_mode(new_mode: CameraMode) -> void:
	mode = new_mode
	if mode != CameraMode.AUTO:
		current_shot = mode
		_cut_snap = true
	_emit_mode()


func set_showcase_mode(enabled: bool) -> void:
	if enabled:
		mode = CameraMode.SHOWCASE
		current_shot = CameraMode.SHOWCASE
		_cut_snap = true
	elif mode == CameraMode.SHOWCASE:
		mode = CameraMode.AUTO
		current_shot = CameraMode.CHASE
		_cut_snap = true
	_emit_mode()


func set_grid_intro_mode(enabled: bool) -> void:
	if enabled:
		mode = CameraMode.GRID_INTRO
		current_shot = CameraMode.GRID_INTRO
		_cut_snap = true
	elif mode == CameraMode.GRID_INTRO:
		mode = CameraMode.AUTO
		current_shot = CameraMode.CHASE
		_cut_snap = true
	_emit_mode()


func toggle_focus_car() -> void:
	focus_slot = 1 - focus_slot
	EventBus.focus_car_changed.emit(focus_slot)


func set_focus_car(slot: int) -> void:
	focus_slot = clampi(slot, 0, 1)
	EventBus.focus_car_changed.emit(focus_slot)


func get_focus_vehicle() -> TougeVehicle:
	return vehicle_a if focus_slot == 0 else vehicle_b


func _emit_mode() -> void:
	var key := "CAM_AUTO"
	match mode:
		CameraMode.CHASE:
			key = "CAM_CHASE"
		CameraMode.HELICOPTER:
			key = "CAM_HELI"
		CameraMode.TRACKSIDE:
			key = "CAM_TRACKSIDE"
		CameraMode.BUMPER_WHEEL:
			key = "CAM_BUMPER"
	EventBus.camera_mode_changed.emit(key, mode == CameraMode.AUTO)


func _on_maneuver_triggered(slot: int, maneuver_id: StringName, _label_key: String) -> void:
	if mode == CameraMode.SHOWCASE or mode == CameraMode.GRID_INTRO:
		return
	focus_slot = slot
	if mode == CameraMode.AUTO:
		if maneuver_id == &"gutter_hook" or maneuver_id == &"late_brake":
			current_shot = CameraMode.BUMPER_WHEEL
			_shot_timer = 2.4
			_cut_snap = true
		elif maneuver_id in [&"blind_attack", &"final_gamble", &"outside_pass", &"inside_pass", &"switchback", &"finish"]:
			current_shot = CameraMode.CHASE
			_shot_timer = 3.2
			_cut_snap = true
		# Commit/mistake calls are commentary beats, not set-piece moves.
		if maneuver_id not in [&"commit", &"mistake", &"wall_hit", &"understeer", &"outside_pass", &"all_out"]:
			SimClock.trigger_slowmo(0.38, 0.90)


func _on_overtake_occurred(new_leader_slot: int, _pass_speed_kmh: float) -> void:
	if mode == CameraMode.SHOWCASE or mode == CameraMode.GRID_INTRO:
		return
	focus_slot = new_leader_slot
	if mode == CameraMode.AUTO:
		current_shot = CameraMode.TRACKSIDE
		_shot_timer = 2.8
		_cut_snap = true
	SimClock.trigger_slowmo(0.32, 1.15)


func _process(delta: float) -> void:
	if active_camera == null or vehicle_a == null or vehicle_b == null:
		return

	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)
	_elapsed += real_dt
	_showcase_angle += real_dt * 0.28

	if mode == CameraMode.AUTO:
		_shot_timer -= real_dt
		if _shot_timer <= 0.0:
			_pick_auto_shot()

	_update_camera_transform(real_dt)


func _pick_auto_shot() -> void:
	var gap := absf(vehicle_a.track_progress_m - vehicle_b.track_progress_m)
	var drift_peak := maxf(absf(vehicle_a.slip_angle_deg), absf(vehicle_b.slip_angle_deg))
	var focus := get_focus_vehicle()

	var scores := {
		CameraMode.CHASE: 0.65 + (0.28 if gap < 18.0 else 0.0),
		CameraMode.HELICOPTER: 0.50 + (0.36 if (gap > 16.0 or (focus.current_sector != null and focus.current_sector.has_blind_crest)) else 0.0),
		CameraMode.TRACKSIDE: 0.44 + (0.34 if absf(focus.current_curvature) > 0.020 else 0.0),
		CameraMode.BUMPER_WHEEL: 0.24 + (0.48 if drift_peak > 16.0 else 0.0),
	}

	scores[current_shot] = float(scores[current_shot]) * 0.42

	var best_cam := CameraMode.CHASE
	var best_score := -1.0
	for k in scores.keys():
		if float(scores[k]) > best_score:
			best_score = float(scores[k])
			best_cam = k

	current_shot = best_cam
	_shot_timer = randf_range(_min_shot_dur, _max_shot_dur)
	_cut_snap = (best_cam == CameraMode.TRACKSIDE or best_cam == CameraMode.BUMPER_WHEEL)


func _update_camera_transform(dt: float) -> void:
	var lead_car := vehicle_a if vehicle_a.track_progress_m >= vehicle_b.track_progress_m else vehicle_b
	var chase_car := vehicle_b if lead_car == vehicle_a else vehicle_a
	var target_car := get_focus_vehicle()
	var other_car := vehicle_b if target_car == vehicle_a else vehicle_a

	var fwd := -target_car.global_transform.basis.z
	var right := target_car.global_transform.basis.x
	var up := Vector3.UP

	var sample_tan := fwd
	if track_query != null:
		var s := track_query.sample_at(target_car.track_progress_m)
		sample_tan = (s["tangent"] as Vector3).normalized()
	var road_right := sample_tan.cross(up).normalized()
	if road_right.length_squared() < 0.001:
		road_right = right
	# Following the road's pitch exactly makes every grade look flat. Keep the camera mostly level,
	# so the road visibly falls away on a descent and rises into the frame on a climb.
	sample_tan = Vector3(sample_tan.x, sample_tan.y * CAMERA_PITCH_FOLLOW, sample_tan.z).normalized()

	var desired_pos := target_car.global_position - sample_tan * 9.5 + up * 4.5
	var look_target := target_car.global_position + sample_tan * 8.0 + up * 0.8
	var desired_fov := 52.0

	match current_shot:
		CameraMode.SHOWCASE:
			var mid_s := vehicle_a.global_position.lerp(vehicle_b.global_position, 0.5)
			var orbit_offset := road_right * (sin(_showcase_angle) * 7.8) - sample_tan * (cos(_showcase_angle) * 6.5 + 4.5) + up * 4.2
			desired_pos = mid_s + orbit_offset
			look_target = mid_s + sample_tan * 3.0 + up * 0.9
			desired_fov = 50.0
		CameraMode.GRID_INTRO:
			var mid_g := vehicle_a.global_position.lerp(vehicle_b.global_position, 0.5)
			desired_pos = mid_g - sample_tan * 11.2 + road_right * 2.8 + up * 4.4
			look_target = mid_g + sample_tan * 9.0 + up * 0.85
			desired_fov = 52.0
		CameraMode.CHASE:
			# Portrait vertical stack: anchor behind trailing car (lower-mid) -> lead car (center) -> corner ahead (upper-mid)
			var pair_dist := lead_car.global_position.distance_to(chase_car.global_position)
			if pair_dist < 28.0:
				var anchor := chase_car.global_position
				var lead_fwd := (-lead_car.global_transform.basis.z).normalized()
				desired_pos = anchor - sample_tan * 9.6 + road_right * (chase_car.slip_angle_deg * 0.035 + 1.1) + up * 4.65
				look_target = anchor.lerp(lead_car.global_position, 0.62) + lead_fwd * 6.5 + up * 0.9
				desired_fov = clampf(50.0 + target_car.speed_kmh * 0.045, 50.0, 56.0)
			else:
				desired_pos = target_car.global_position - sample_tan * 9.2 + road_right * (target_car.slip_angle_deg * 0.04 + 0.8) + up * 4.4
				look_target = target_car.global_position + sample_tan * 8.5 + up * 0.85
				desired_fov = clampf(50.0 + target_car.speed_kmh * 0.05, 50.0, 56.0)
		CameraMode.HELICOPTER:
			# Align helicopter vertically along track tangent so mountain corners climb up the 9:20 portrait frame
			var mid_p := target_car.global_position.lerp(other_car.global_position, 0.45 if target_car.global_position.distance_to(other_car.global_position) < 42.0 else 0.0)
			desired_pos = mid_p - sample_tan * 15.5 + road_right * 7.5 + up * 22.0
			look_target = mid_p + sample_tan * 10.5
			desired_fov = 46.0
		CameraMode.TRACKSIDE:
			desired_pos = _find_nearest_apex_cam_pos(target_car)
			look_target = target_car.global_position.lerp(other_car.global_position, 0.35 if target_car.global_position.distance_to(other_car.global_position) < 32.0 else 0.0) + up * 0.8
			desired_fov = clampf(40.0 + desired_pos.distance_to(target_car.global_position) * 0.14, 38.0, 48.0)
		CameraMode.BUMPER_WHEEL:
			var side_sign := -1.0 if target_car.slip_angle_deg >= 0.0 else 1.0
			desired_pos = target_car.global_position + right * (2.65 * side_sign) - fwd * 1.1 + up * 1.15
			look_target = target_car.global_position + fwd * 1.8 + up * 0.55
			desired_fov = 54.0

	if _cut_snap:
		active_camera.global_position = desired_pos
		active_camera.fov = desired_fov
		_cut_snap = false
	else:
		active_camera.global_position = active_camera.global_position.lerp(desired_pos, clampf(dt * 6.0, 0.0, 1.0))
		active_camera.fov = lerpf(active_camera.fov, desired_fov, clampf(dt * 4.8, 0.0, 1.0))

	if active_camera.global_position.distance_squared_to(look_target) > 0.05:
		active_camera.look_at(look_target, up)


func _find_nearest_apex_cam_pos(car: TougeVehicle) -> Vector3:
	if track_builder != null and not track_builder.trackside_cameras.is_empty():
		var best_pos: Vector3 = track_builder.trackside_cameras[0]["position"]
		var best_d := INF
		for entry in track_builder.trackside_cameras:
			var p: Vector3 = entry["position"]
			var d := p.distance_squared_to(car.global_position)
			if d < best_d:
				best_d = d
				best_pos = p
		if best_d < 16000.0:
			return best_pos
	return car.global_position + car.global_transform.basis.x * 9.0 + Vector3.UP * 3.8
