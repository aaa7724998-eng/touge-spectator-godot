class_name BroadcastDirector
extends Node

enum CameraMode { AUTO, CHASE, HELICOPTER, TRACKSIDE, BUMPER_WHEEL }

var active_camera: Camera3D = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var track_builder: TougeTrackBuilder = null
var track_query: TrackQueryService = null

var mode: CameraMode = CameraMode.AUTO
var current_shot: CameraMode = CameraMode.CHASE
var focus_slot: int = 0

var _shot_timer: float = 0.0
var _min_shot_dur: float = 3.2
var _max_shot_dur: float = 7.2
var _last_maneuver_time: float = -10.0
var _elapsed: float = 0.0
var _cut_snap: bool = true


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
	if not EventBus.maneuver_triggered.is_connected(_on_maneuver_triggered):
		EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	if not EventBus.overtake_occurred.is_connected(_on_overtake_occurred):
		EventBus.overtake_occurred.connect(_on_overtake_occurred)
	_emit_mode()


func set_mode(new_mode: CameraMode) -> void:
	mode = new_mode
	if mode != CameraMode.AUTO:
		current_shot = mode
		_cut_snap = true
	_emit_mode()


func toggle_focus_car() -> void:
	focus_slot = 1 - focus_slot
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
	focus_slot = slot
	_last_maneuver_time = _elapsed
	if mode == CameraMode.AUTO:
		if maneuver_id == &"gutter_hook" or maneuver_id == &"late_brake":
			current_shot = CameraMode.BUMPER_WHEEL
			_shot_timer = 2.4
			_cut_snap = true
		elif maneuver_id == &"blind_attack":
			current_shot = CameraMode.CHASE
			_shot_timer = 3.0
			_cut_snap = true
		SimClock.trigger_slowmo(0.38, 0.95)


func _on_overtake_occurred(new_leader_slot: int, _pass_speed_kmh: float) -> void:
	focus_slot = new_leader_slot
	if mode == CameraMode.AUTO:
		current_shot = CameraMode.TRACKSIDE
		_shot_timer = 2.6
		_cut_snap = true
	SimClock.trigger_slowmo(0.30, 1.25)


func _process(delta: float) -> void:
	if active_camera == null or vehicle_a == null or vehicle_b == null:
		return

	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)
	_elapsed += real_dt

	if mode == CameraMode.AUTO:
		_shot_timer -= real_dt
		if _shot_timer <= 0.0:
			_pick_auto_shot()

	_update_camera_transform(real_dt)


func _pick_auto_shot() -> void:
	var gap := absf(vehicle_a.track_progress_m - vehicle_b.track_progress_m)
	var drift_peak := maxf(absf(vehicle_a.slip_angle_deg), absf(vehicle_b.slip_angle_deg))
	var focus := get_focus_vehicle()

	# Excitement-weighted broadcast cut logic
	var scores := {
		CameraMode.CHASE: 0.55 + (0.25 if gap < 14.0 else 0.0),
		CameraMode.HELICOPTER: 0.42 + (0.35 if (gap > 16.0 or focus.current_sector != null and focus.current_sector.has_blind_crest) else 0.0),
		CameraMode.TRACKSIDE: 0.48 + (0.38 if absf(focus.current_curvature) > 0.022 else 0.0),
		CameraMode.BUMPER_WHEEL: 0.28 + (0.52 if drift_peak > 14.0 else 0.0),
	}

	# Penalize staying on the exact same angle twice in a row
	scores[current_shot] = float(scores[current_shot]) * 0.45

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
	var target_car := get_focus_vehicle()
	var other_car := vehicle_b if target_car == vehicle_a else vehicle_a
	var fwd := -target_car.global_transform.basis.z
	var right := target_car.global_transform.basis.x
	var up := Vector3.UP

	var desired_pos := target_car.global_position - fwd * 7.2 + up * 2.8
	var look_target := target_car.global_position + fwd * 5.0 + up * 0.9
	var desired_fov := 64.0

	match current_shot:
		CameraMode.CHASE:
			desired_pos = target_car.global_position - fwd * 6.8 + right * (target_car.slip_angle_deg * 0.04) + up * 2.65
			var mid := target_car.global_position.lerp(other_car.global_position, 0.22 if target_car.global_position.distance_to(other_car.global_position) < 26.0 else 0.0)
			look_target = mid + fwd * 4.5 + up * 0.85
			desired_fov = clampf(60.0 + target_car.speed_kmh * 0.12, 60.0, 76.0)
		CameraMode.HELICOPTER:
			var mid_p := target_car.global_position.lerp(other_car.global_position, 0.5)
			desired_pos = mid_p + Vector3(13.0, 18.5, 11.0)
			look_target = mid_p + fwd * 2.0
			desired_fov = 56.0
		CameraMode.TRACKSIDE:
			desired_pos = _find_nearest_apex_cam_pos(target_car)
			look_target = target_car.global_position.lerp(other_car.global_position, 0.35) + up * 0.7
			desired_fov = clampf(44.0 + desired_pos.distance_to(target_car.global_position) * 0.22, 38.0, 58.0)
		CameraMode.BUMPER_WHEEL:
			var side_sign := -1.0 if target_car.slip_angle_deg >= 0.0 else 1.0
			desired_pos = target_car.global_position + right * (2.35 * side_sign) + fwd * 1.15 + up * 0.62
			look_target = target_car.global_position + fwd * 0.4 + up * 0.42
			desired_fov = 68.0

	if _cut_snap:
		active_camera.global_position = desired_pos
		active_camera.fov = desired_fov
		_cut_snap = false
	else:
		active_camera.global_position = active_camera.global_position.lerp(desired_pos, clampf(dt * 6.5, 0.0, 1.0))
		active_camera.fov = lerpf(active_camera.fov, desired_fov, clampf(dt * 5.0, 0.0, 1.0))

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
	return car.global_position + car.global_transform.basis.x * 9.0 + Vector3.UP * 3.4
