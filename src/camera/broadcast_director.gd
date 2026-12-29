class_name BroadcastDirector
extends Node

## Portrait-first (9:20 KEEP_WIDTH) Broadcast Director Camera Controller.
## Frames trailing car (lower-mid) -> lead car (center) -> upcoming corner (upper-mid)
## inside the unobstructed middle 55-60% battle band.

enum CameraMode { AUTO, CHASE, HELICOPTER, TRACKSIDE, BUMPER_WHEEL, SHOWCASE, GRID_INTRO, PASSING }

const CAMERA_PITCH_FOLLOW: float = 0.25
const EASE_PLACE: float = 5.0              # per second
const EASE_LOOK: float = 6.0
const SPURT_BACK_M: float = 1.9            # the last few hundred metres: closer, lower, wider
const SPURT_DOWN_M: float = 1.75
const SPURT_FOV: float = 5.0
const SHAKE_DEG: float = 1.15               # a crash; a rub is a tenth of it
const SHAKE_HZ: float = 10.5
const SHAKE_DIES: float = 6.5              # per second
const SHAKE_REACH_M: float = 40.0          # knocks further away are only seen
const SLIDE_SEEN_DEG: float = 30.0         # further round than this the camera follows the way the car goes, not its nose
const HANG_BACK_S: float = 0.16            # faster cars pull away from the camera a little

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
var _offset: Vector3 = Vector3.ZERO        # from the car to the camera
var _look: Vector3 = Vector3.ZERO          # from the car to where the camera looks
var _followed: TougeVehicle = null
var _followed_at: Vector3 = Vector3.ZERO
var _beside_road: int = -1      # which of the cameras beside the road
var _wheel_side: float = 1.0
var _spurting: bool = false
var _spurt: float = 0.0                    # 0..1, how far the camera has moved in
var _shake: float = 0.0                    # 0..1, dies away; without a knock the camera is still
var _shake_s: float = 0.0
var _still: bool = false                   # beside the road, it does not travel along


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
		active_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # it moves with the picture, not the physics
		active_camera.keep_aspect = Camera3D.KEEP_WIDTH
		active_camera.fov = 52.0
	if not EventBus.maneuver_triggered.is_connected(_on_maneuver_triggered):
		EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	if not EventBus.overtake_occurred.is_connected(_on_overtake_occurred):
		EventBus.overtake_occurred.connect(_on_overtake_occurred)
	if not EventBus.manga_moment.is_connected(_on_manga_moment):
		EventBus.manga_moment.connect(_on_manga_moment)
	if not EventBus.car_knocked.is_connected(_on_car_knocked):
		EventBus.car_knocked.connect(_on_car_knocked)
	_shake = 0.0
	_beside_road = -1
	if not EventBus.last_spurt_started.is_connected(_on_last_spurt):
		EventBus.last_spurt_started.connect(_on_last_spurt)
		EventBus.round_started.connect(func(_round: int, _lead: int) -> void: _end_spurt())
	_end_spurt()
	_cut_snap = true
	_emit_mode()


func _end_spurt() -> void:
	_spurting = false
	_spurt = 0.0


## Behind the two of them for the start of it, whatever was on before.
func _on_last_spurt(_leader_slot: int, _gap_m: float) -> void:
	_spurting = true
	if mode == CameraMode.AUTO:
		current_shot = CameraMode.CHASE
		_shot_timer = 5.0


## In front of the two of them, low: the picture for the page. Then behind them.
func _on_manga_moment(new_leader_slot: int) -> void:
	if mode != CameraMode.AUTO:
		return
	focus_slot = new_leader_slot
	current_shot = CameraMode.PASSING
	_shot_timer = MangaMoment.STANDS_S
	_cut_snap = true


func _on_car_knocked(slot: int, strength: float) -> void:
	if active_camera == null or mode == CameraMode.SHOWCASE or mode == CameraMode.GRID_INTRO:
		return
	var car := vehicle_a if slot == 0 else vehicle_b
	strength *= 1.0 - smoothstep(12.0, SHAKE_REACH_M, active_camera.global_position.distance_to(car.global_position))
	if strength > _shake:
		_shake = strength
		_shake_s = 0.0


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
		if maneuver_id == &"late_brake":
			current_shot = CameraMode.BUMPER_WHEEL
			_shot_timer = 2.4
			_cut_snap = true
		elif maneuver_id in [&"gutter_hook", &"blind_attack", &"final_gamble", &"outside_pass", &"inside_pass", &"switchback", &"finish"]:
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
	_spurt = move_toward(_spurt, 1.0 if _spurting else 0.0, real_dt / 1.6)
	_showcase_angle += real_dt * 0.28

	if mode == CameraMode.AUTO:
		_shot_timer -= real_dt
		if _shot_timer <= 0.0:
			if current_shot == CameraMode.PASSING:
				current_shot = CameraMode.CHASE
				_shot_timer = 3.2
				_cut_snap = true
			else:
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

	if _spurting:   # no far view now: be with them
		scores[CameraMode.HELICOPTER] = 0.0
		scores[CameraMode.CHASE] += 0.30

	scores[current_shot] = float(scores[current_shot]) * 0.42

	var best_cam := CameraMode.CHASE
	var best_score := -1.0
	for k in scores.keys():
		if float(scores[k]) > best_score:
			best_score = float(scores[k])
			best_cam = k

	current_shot = best_cam
	_shot_timer = randf_range(_min_shot_dur, _max_shot_dur) * (0.7 if _spurting else 1.0)
	_cut_snap = (best_cam == CameraMode.TRACKSIDE or best_cam == CameraMode.BUMPER_WHEEL)


func _update_camera_transform(dt: float) -> void:
	var lead_car := vehicle_a if vehicle_a.track_progress_m >= vehicle_b.track_progress_m else vehicle_b
	var chase_car := vehicle_b if lead_car == vehicle_a else vehicle_a
	var target_car := get_focus_vehicle()
	var other_car := vehicle_b if target_car == vehicle_a else vehicle_a

	# Where the cars are drawn: between two physics ticks. Anything else and they shiver in the picture.
	var target_xf := target_car.get_global_transform_interpolated()
	var target_at := target_xf.origin
	var other_at := other_car.get_global_transform_interpolated().origin
	var fwd := -target_xf.basis.z
	var right := target_xf.basis.x
	var up := Vector3.UP
	var lead_xf := target_xf if lead_car == target_car else other_car.get_global_transform_interpolated()
	var lead_at := lead_xf.origin
	var chase_at := target_at if chase_car == target_car else other_at
	var a_at := target_at if target_car == vehicle_a else other_at
	var b_at := other_at if target_car == vehicle_a else target_at

	var sample_tan := fwd
	if track_query != null:
		var ahead_m := (target_at - target_car.global_position).dot(track_query.tangent_at(target_car.track_progress_m))
		sample_tan = track_query.tangent_at(target_car.track_progress_m + ahead_m)
	var road_right := sample_tan.cross(up).normalized()
	if road_right.length_squared() < 0.001:
		road_right = right
	# Following the road's pitch exactly makes every grade look flat. Keep the camera mostly level,
	# so the road visibly falls away on a descent and rises into the frame on a climb.
	sample_tan = Vector3(sample_tan.x, sample_tan.y * CAMERA_PITCH_FOLLOW, sample_tan.z).normalized()

	var desired_pos := target_at - sample_tan * 9.5 + up * 4.5
	var look_target := target_at + sample_tan * 8.0 + up * 0.8
	var desired_fov := 52.0

	var shot := current_shot
	if shot == CameraMode.TRACKSIDE:
		var beside_road := _find_camera_beside(target_car)
		if beside_road != _beside_road:
			_cut_snap = true   # the next bend is the next camera, not a flight to it
			_beside_road = beside_road
		if beside_road < 0:
			shot = CameraMode.CHASE
			if mode == CameraMode.AUTO:
				current_shot = shot

	match shot:
		CameraMode.SHOWCASE:
			var mid_s := a_at.lerp(b_at, 0.5)
			var orbit_offset := road_right * (sin(_showcase_angle) * 7.8) - sample_tan * (cos(_showcase_angle) * 6.5 + 4.5) + up * 4.2
			desired_pos = mid_s + orbit_offset
			look_target = mid_s + sample_tan * 3.0 + up * 0.9
			desired_fov = 50.0
		CameraMode.GRID_INTRO:
			var mid_g := a_at.lerp(b_at, 0.5)
			desired_pos = mid_g - sample_tan * 11.2 + road_right * 2.8 + up * 4.4
			look_target = mid_g + sample_tan * 9.0 + up * 0.85
			desired_fov = 52.0
		CameraMode.CHASE:
			# Portrait vertical stack: anchor behind trailing car (lower-mid) -> lead car (center) -> corner ahead (upper-mid)
			var pair_dist := lead_at.distance_to(chase_at)
			if pair_dist < 28.0:
				var anchor := chase_at
				var round_by := rad_to_deg(CarSenses.get_slide_angle(lead_car))
				var lead_fwd := (-lead_xf.basis.z).normalized().rotated(up, -deg_to_rad(round_by - clampf(round_by, -SLIDE_SEEN_DEG, SLIDE_SEEN_DEG)))
				desired_pos = anchor - sample_tan * 9.6 + road_right * (clampf(chase_car.slip_angle_deg, -SLIDE_SEEN_DEG, SLIDE_SEEN_DEG) * 0.035 + 1.1) + up * 4.65
				look_target = anchor.lerp(lead_at, 0.62) + lead_fwd * 6.5 + up * 0.9
				desired_fov = clampf(50.0 + target_car.speed_kmh * 0.045, 50.0, 56.0)
			else:
				desired_pos = target_at - sample_tan * 9.2 + road_right * (clampf(target_car.slip_angle_deg, -SLIDE_SEEN_DEG, SLIDE_SEEN_DEG) * 0.04 + 0.8) + up * 4.4
				look_target = target_at + sample_tan * 8.5 + up * 0.85
				desired_fov = clampf(50.0 + target_car.speed_kmh * 0.05, 50.0, 56.0)
			var near := smoothstep(0.0, 1.0, _spurt)
			desired_pos += (sample_tan * SPURT_BACK_M - up * SPURT_DOWN_M) * near
			desired_fov += SPURT_FOV * near
		CameraMode.PASSING:
			var beside := (target_car.lateral_offset_m + other_car.lateral_offset_m) * 0.5
			var ahead_at := track_query.point_at(target_car.track_progress_m + 6.8, clampf(beside + 0.5 * signf(target_car.lateral_offset_m - beside), -2.6, 2.6)) if track_query != null else target_at + fwd * 6.8
			desired_pos = ahead_at + up * 1.05
			look_target = target_at.lerp(other_at, 0.42) + up * 0.75
			desired_fov = 50.0
		CameraMode.HELICOPTER:
			# Align helicopter vertically along track tangent so mountain corners climb up the 9:20 portrait frame
			var mid_p := target_at.lerp(other_at, 0.45 if target_at.distance_to(other_at) < 42.0 else 0.0)
			desired_pos = mid_p - sample_tan * 15.5 + road_right * 7.5 + up * 22.0
			look_target = mid_p + sample_tan * 10.5
			desired_fov = 46.0
		CameraMode.TRACKSIDE:
			desired_pos = track_builder.trackside_cameras[_beside_road]["position"]
			look_target = target_at.lerp(other_at, 0.35 if target_at.distance_to(other_at) < 32.0 else 0.0) + up * 0.8
			desired_fov = clampf(40.0 + desired_pos.distance_to(target_at) * 0.14, 38.0, 48.0)
		CameraMode.BUMPER_WHEEL:
			if _cut_snap or _followed != target_car:
				_wheel_side = -1.0 if target_car.slip_angle_deg >= 0.0 else 1.0   # one side for the whole shot
				_cut_snap = true
			desired_pos = target_at + right * (2.65 * _wheel_side) - fwd * 1.1 + up * 1.15
			look_target = target_at + fwd * 1.8 + up * 0.55
			desired_fov = 54.0

	var still := shot == CameraMode.TRACKSIDE
	var follow := Vector3.ZERO if still else target_at   # the camera travels with the car; only its place around it is eased
	if follow != Vector3.ZERO and shot != CameraMode.PASSING:
		desired_pos -= target_car.linear_velocity * HANG_BACK_S
	if _cut_snap or _still != still:
		_offset = desired_pos - follow
		_look = look_target - target_at
		active_camera.fov = desired_fov
		_cut_snap = false
	else:
		if _followed != target_car:
			_offset += _followed_at - follow if not still else Vector3.ZERO   # another car: glide over from here
			_look += _followed_at - target_at
		_offset = _offset.lerp(desired_pos - follow, 1.0 - exp(-dt * EASE_PLACE))
		_look = _look.lerp(look_target - target_at, 1.0 - exp(-dt * EASE_LOOK))
		active_camera.fov = lerpf(active_camera.fov, desired_fov, 1.0 - exp(-dt * 4.8))
	_followed = target_car
	_followed_at = target_at
	_still = still
	active_camera.global_position = follow + _offset
	look_target = target_at + _look

	if active_camera.global_position.distance_squared_to(look_target) > 0.05:
		active_camera.look_at(look_target, up)
		_shake_s += dt
		_shake *= exp(-dt * SHAKE_DIES)
		if _shake > 0.01:
			var swing := _shake_s * TAU * SHAKE_HZ
			var most := deg_to_rad(SHAKE_DEG) * _shake
			active_camera.rotate_object_local(Vector3.RIGHT, -sin(swing) * most)
			active_camera.rotate_object_local(Vector3.BACK, sin(swing * 0.73 + 0.5) * most * 0.7)


## Which camera beside the road sees this car? None (-1): then the shot is one from behind.
func _find_camera_beside(car: TougeVehicle) -> int:
	if track_builder == null or track_query == null:
		return -1
	var down_m := car.track_progress_m if track_query.active_direction == RaceRule.Direction.DOWNHILL else track_query.total_length_m - car.track_progress_m
	return track_builder.get_camera_for(down_m, car.global_position, _beside_road)
