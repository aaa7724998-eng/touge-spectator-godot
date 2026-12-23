class_name TougeVehicle
extends RigidBody3D

# Control inputs (written by AIDriverBrain)
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0          # -1.0 left .. +1.0 right
var handbrake_input: bool = false
var headlights_on: bool = true
var race_frozen: bool = false

# Assigned configuration
var slot_index: int = 0
var driver_profile: DriverProfile
var vehicle_spec: VehicleSpec
var track_query: TrackQueryService
var wear_multiplier: float = 1.0

# Physics tuning constants
const WHEEL_BASE_HALF: float = 1.25
const TRACK_WIDTH_HALF: float = 0.80
const SUSPENSION_REST_LEN: float = 0.44
const SUSPENSION_MAX_TRAVEL: float = 0.24
const WHEEL_RADIUS: float = 0.31
const MAX_STEER_DEG: float = 34.0
const GRAVITY: float = 9.81

# Sub-solvers
var drivetrain := DrivetrainSolver.new()
var tires := SimcadeTireModel.new()

# Scene nodes
var _visual_chassis: Node3D = null
var _headlight_rig: Node3D = null
var _brake_mat: ShaderMaterial = null
var _tail_mat: StandardMaterial3D = null
var _wheel_pivots: Array[Node3D] = []
var _wheel_spinners: Array[Node3D] = []
var _smoke_particles: Array[GPUParticles3D] = []
var _wheel_rays: Array[RayCast3D] = []
var _prev_compression: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

# Live telemetry state
var speed_mps: float = 0.0
var speed_kmh: float = 0.0
var slip_angle_deg: float = 0.0
var is_drifting: bool = false
var is_gutter_hooked: bool = false
var track_progress_m: float = 0.0
var lateral_offset_m: float = 0.0
var current_curvature: float = 0.0
var current_slope: float = 0.0
var current_sector: TrackSector = null
var _wheel_spin_rad: float = 0.0
var _visual_roll: float = 0.0
var _visual_pitch: float = 0.0
var _last_brake_warn_time: float = -20.0
var _last_tire_warn_time: float = -20.0
var _sim_time: float = 0.0
var _current_trails: Array[Node3D] = []


func setup(slot: int, driver: DriverProfile, spec: VehicleSpec, query: TrackQueryService, wear_mult: float = 1.0) -> void:
	slot_index = slot
	driver_profile = driver
	vehicle_spec = spec
	track_query = query
	wear_multiplier = wear_mult

	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = spec.center_of_mass_offset
	linear_damp = 0.08
	angular_damp = 0.65
	can_sleep = false
	continuous_cd = true

	var pm := PhysicsMaterial.new()
	pm.friction = 0.12
	pm.bounce = 0.1
	physics_material_override = pm

	_build_collider_and_rays()
	_build_visuals()
	drivetrain.reset(spec)
	tires.reset()


func _build_collider_and_rays() -> void:
	# Clean up previous if re-setup
	for child in get_children():
		child.queue_free()
	_wheel_rays.clear()
	_smoke_particles.clear()

	# Low-mounted box collider matching chassis footprint
	var col := CollisionShape3D.new()
	col.name = "ChassisCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(1.66, 0.72, 4.05)
	col.shape = box
	col.position = Vector3(0.0, 0.42, 0.0)
	add_child(col)

	var ray_positions := [
		Vector3(-TRACK_WIDTH_HALF, 0.12, -WHEEL_BASE_HALF),  # FL
		Vector3(TRACK_WIDTH_HALF, 0.12, -WHEEL_BASE_HALF),   # FR
		Vector3(-TRACK_WIDTH_HALF, 0.12, WHEEL_BASE_HALF),   # RL
		Vector3(TRACK_WIDTH_HALF, 0.12, WHEEL_BASE_HALF),    # RR
	]
	for i in range(4):
		var ray := RayCast3D.new()
		ray.name = "WheelRay_%d" % i
		ray.position = ray_positions[i]
		ray.target_position = Vector3(0.0, -(SUSPENSION_REST_LEN + WHEEL_RADIUS), 0.0)
		ray.collision_mask = 1
		ray.enabled = true
		ray.exclude_parent = true
		add_child(ray)
		_wheel_rays.append(ray)


func _build_visuals() -> void:
	_visual_chassis = Node3D.new()
	_visual_chassis.name = "VisualChassis"
	add_child(_visual_chassis)

	var built := ProceduralCarMesh.build_car_visuals(vehicle_spec)
	_visual_chassis.add_child(built["root"])
	_headlight_rig = built["headlight_rig"]
	_brake_mat = built["brake_material"]
	_tail_mat = built["tail_material"]
	_wheel_pivots = built["wheel_pivots"]
	_wheel_spinners = built["wheel_spinners"]
	_current_trails = built["trails"]

	# Rear tire smoke GPU particles (lean budget for POCO X8 Pro Max TBDR)
	for side_x in [-0.76, 0.76]:
		var smoke := GPUParticles3D.new()
		smoke.name = "TireSmoke_%s" % ("L" if side_x < 0.0 else "R")
		smoke.position = Vector3(side_x, -0.18, 1.32)
		smoke.amount = ThermalGovernor.get_particle_amount()
		smoke.lifetime = 0.75
		smoke.emitting = false
		smoke.local_coords = false

		var pmat := ParticleProcessMaterial.new()
		pmat.direction = Vector3(0.0, 0.55, 1.0)
		pmat.spread = 28.0
		pmat.initial_velocity_min = 0.6
		pmat.initial_velocity_max = 1.8
		pmat.gravity = Vector3(0.0, 1.6, 0.0)
		pmat.scale_min = 0.45
		pmat.scale_max = 1.35
		pmat.color = Color(0.88, 0.90, 0.96, 0.46)
		smoke.process_material = pmat

		var quad := QuadMesh.new()
		quad.size = Vector2(0.55, 0.55)
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smat.albedo_color = Color(0.92, 0.94, 0.98, 0.36)
		quad.material = smat
		smoke.draw_pass_1 = quad

		add_child(smoke)
		_smoke_particles.append(smoke)


func get_smoke_particles() -> Array[GPUParticles3D]:
	return _smoke_particles


func place_on_track(dist_m: float, lat_offset_m: float) -> void:
	if track_query == null:
		return
	var xf := track_query.get_spawn_transform(dist_m, lat_offset_m)
	global_transform = xf
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_compression.fill(0.0)
	track_progress_m = dist_m
	lateral_offset_m = lat_offset_m
	drivetrain.reset(vehicle_spec)
	tires.reset()
	_visual_roll = 0.0
	_visual_pitch = 0.0
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if vehicle_spec == null or track_query == null:
		return

	_sim_time += delta

	# Update track projection metadata
	var proj := track_query.project_world_point(global_position, track_progress_m)
	track_progress_m = float(proj["distance_m"])
	lateral_offset_m = float(proj["lateral_offset_m"])
	var sample: Dictionary = proj["sample"]
	current_curvature = float(sample["curvature"])
	current_slope = float(sample["slope"])
	current_sector = sample["sector"]
	var surface_mult := current_sector.surface_friction_mult if current_sector != null else 1.0
	var road_half_w := float(sample["width"]) * 0.5

	if race_frozen:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_update_visuals(delta, 0.0, 0.0)
		return

	var forward_dir := -global_transform.basis.z
	var right_dir := global_transform.basis.x
	var up_dir := global_transform.basis.y

	var forward_speed := linear_velocity.dot(forward_dir)
	var lateral_speed := linear_velocity.dot(right_dir)
	speed_mps = linear_velocity.length()
	speed_kmh = speed_mps * 3.6

	var steer_angle_rad := -steer_input * deg_to_rad(MAX_STEER_DEG)

	# Gutter Hook check: inside wheels near gutter strip during a turn
	is_gutter_hooked = false
	var gutter_bonus_total := 0.0
	var g_side := int(sample["gutter_side"])
	if current_sector != null and g_side != TrackSector.GutterSide.NONE and absf(current_curvature) > 0.015:
		var near_left := (lateral_offset_m < -road_half_w + 1.65) and (g_side == TrackSector.GutterSide.LEFT or g_side == TrackSector.GutterSide.BOTH)
		var near_right := (lateral_offset_m > road_half_w - 1.65) and (g_side == TrackSector.GutterSide.RIGHT or g_side == TrackSector.GutterSide.BOTH)
		if (near_left and current_curvature < 0.0) or (near_right and current_curvature > 0.0):
			is_gutter_hooked = true
			gutter_bonus_total = current_sector.gutter_hook_grip_bonus

	# Drivetrain step
	var dt_out := drivetrain.step(vehicle_spec, forward_speed, throttle_input, delta)
	var total_drive_force: float = float(dt_out["total_drive_force_n"])
	var front_torque_ratio: float = float(dt_out["front_ratio"])

	var spring_k := vehicle_spec.mass_kg * GRAVITY * 4.4
	var damper_c := vehicle_spec.mass_kg * 5.2
	var brake_fade_mult := tires.get_brake_fade_multiplier()

	var grounded_count := 0
	var avg_slip_norm := 0.0
	var compressions := [0.0, 0.0, 0.0, 0.0]

	for i in range(4):
		var ray := _wheel_rays[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			_prev_compression[i] = 0.0
			continue

		grounded_count += 1
		var hit_pos := ray.get_collision_point()
		var hit_normal := ray.get_collision_normal()
		var dist := ray.global_position.distance_to(hit_pos)
		var compression := clampf((SUSPENSION_REST_LEN + WHEEL_RADIUS) - dist, 0.0, SUSPENSION_MAX_TRAVEL)
		compressions[i] = compression
		var comp_vel := (compression - _prev_compression[i]) / maxf(delta, 0.001)
		_prev_compression[i] = compression

		var normal_force := maxf(0.0, compression * spring_k + comp_vel * damper_c)
		var force_offset := hit_pos - global_position
		apply_force(hit_normal * normal_force, force_offset)

		var is_front := (i < 2)
		var wheel_fwd := forward_dir.rotated(up_dir, steer_angle_rad) if is_front else forward_dir
		var wheel_right := right_dir.rotated(up_dir, steer_angle_rad) if is_front else right_dir

		var patch_vel := linear_velocity + angular_velocity.cross(force_offset)
		var v_long := patch_vel.dot(wheel_fwd)
		var v_lat := patch_vel.dot(wheel_right)

		var axle_drive := total_drive_force * (front_torque_ratio if is_front else (1.0 - front_torque_ratio)) * 0.5
		var axle_brake_share := (vehicle_spec.brake_bias_front if is_front else (1.0 - vehicle_spec.brake_bias_front)) * 0.5
		var brake_force := 0.0
		if brake_input > 0.01 and absf(v_long) > 0.4:
			brake_force = -signf(v_long) * vehicle_spec.max_brake_force_n * brake_input * axle_brake_share * brake_fade_mult
		elif handbrake_input and (not is_front) and absf(v_long) > 0.4:
			brake_force = -signf(v_long) * vehicle_spec.max_brake_force_n * 0.48

		var throttle_on_axle := throttle_input * (front_torque_ratio if is_front else (1.0 - front_torque_ratio))
		var wheel_gutter_bonus := gutter_bonus_total if is_gutter_hooked else 0.0
		var lat_force := tires.compute_lateral_force(
			maxf(normal_force, vehicle_spec.mass_kg * GRAVITY * 0.22),
			v_lat,
			v_long,
			is_front,
			vehicle_spec,
			surface_mult,
			handbrake_input,
			wheel_gutter_bonus,
			throttle_on_axle
		)

		var combined := wheel_fwd * (axle_drive + brake_force) + wheel_right * lat_force
		apply_force(combined, force_offset)

		avg_slip_norm += clampf(absf(v_lat) / maxf(absf(v_long) + 4.0, 4.0), 0.0, 1.5)

		# Position visual wheel pivot inside suspension travel
		if i < _wheel_pivots.size():
			_wheel_pivots[i].position.y = -(dist - WHEEL_RADIUS) + 0.12

	# Aerodynamic drag & mild downforce for planted high-speed sweepers
	var drag_force := -linear_velocity * speed_mps * 0.42
	apply_central_force(drag_force)
	if grounded_count > 0:
		apply_central_force(-up_dir * (speed_mps * speed_mps * 0.65))
		avg_slip_norm /= float(grounded_count)

	# Gutter Hook centripetal rail boost (iconic Initial D cornering speed!)
	if is_gutter_hooked and speed_mps > 8.0:
		var inward_dir: Vector3 = (sample["right"] as Vector3) * signf(current_curvature)
		apply_central_force(inward_dir * (vehicle_spec.mass_kg * 5.2))

	# Anti-roll / upright stabilization + Drift Assist Envelope (keeps slip angles thrilling, never spins out)
	if grounded_count > 0:
		var tilt_axis := up_dir.cross(Vector3.UP)
		apply_torque(tilt_axis * (vehicle_spec.mass_kg * 4.5))

		slip_angle_deg = rad_to_deg(atan2(lateral_speed, maxf(absf(forward_speed), 3.0)))
		is_drifting = (absf(slip_angle_deg) > 10.5 and speed_kmh > 32.0)

		# Gentle yaw damping when exceeding optimal drift slip envelope
		var excess_slip := absf(slip_angle_deg) - vehicle_spec.optimal_drift_slip_deg
		if excess_slip > 0.0:
			var restore_torque := signf(slip_angle_deg) * minf(excess_slip * 0.12, 3.2) * vehicle_spec.drift_assist_damping
			apply_torque(-up_dir * (restore_torque * vehicle_spec.mass_kg * 0.45))

		# Anti-spin angular clamp
		var yaw_rate := angular_velocity.dot(up_dir)
		if absf(yaw_rate) > 2.35:
			angular_velocity -= up_dir * (yaw_rate - signf(yaw_rate) * 2.35) * 0.4

	# Update tire & brake thermal model + emit HUD warnings
	tires.step_thermals(vehicle_spec, avg_slip_norm, brake_input, speed_mps, wear_multiplier, delta)
	if tires.brake_temp > 0.72 and _sim_time - _last_brake_warn_time > 7.5:
		_last_brake_warn_time = _sim_time
		EventBus.thermal_warning.emit(slot_index, "WARN_BRAKE_FADE")
	if tires.tire_temp > 0.76 and _sim_time - _last_tire_warn_time > 8.5:
		_last_tire_warn_time = _sim_time
		EventBus.thermal_warning.emit(slot_index, "WARN_TIRE_OVERHEAT")

	# Guardrail safety clamp if vehicle somehow hits steep side wall hard
	if absf(lateral_offset_m) > road_half_w + 0.6:
		var push_in: Vector3 = -sample["right"] * signf(lateral_offset_m)
		apply_central_force(push_in * vehicle_spec.mass_kg * 12.0)

	_update_visuals(delta, forward_speed, lateral_speed)


func _update_visuals(delta: float, forward_speed: float, lateral_speed: float) -> void:
	if _visual_chassis == null or vehicle_spec == null:
		return

	# Exaggerated anime weight transfer (body roll in corners, dive on brake, squat on throttle)
	var target_roll := clampf(-lateral_speed * 0.016, -0.14, 0.14) * vehicle_spec.visual_roll_multiplier
	var target_pitch := (throttle_input * 0.045 - brake_input * 0.078) * vehicle_spec.visual_pitch_multiplier
	_visual_roll = lerpf(_visual_roll, target_roll, clampf(delta * 10.0, 0.0, 1.0))
	_visual_pitch = lerpf(_visual_pitch, target_pitch, clampf(delta * 11.0, 0.0, 1.0))
	_visual_chassis.rotation.z = _visual_roll
	_visual_chassis.rotation.x = _visual_pitch

	# Wheel steering & spin animation
	var steer_vis := -steer_input * deg_to_rad(MAX_STEER_DEG)
	_wheel_spin_rad += (forward_speed / WHEEL_RADIUS) * delta
	for i in range(_wheel_pivots.size()):
		if i < 2:
			_wheel_pivots[i].rotation.y = steer_vis
		_wheel_spinners[i].rotation.x = -_wheel_spin_rad

	# Glowing brake discs driven by rotor thermal load
	if _brake_mat != null:
		_brake_mat.set_shader_parameter("heat", tires.brake_temp)

	# Brighten taillights under braking
	if _tail_mat != null:
		var brightness := 4.4 if (brake_input > 0.12 or handbrake_input) else 2.2
		_tail_mat.albedo_color = Color(brightness, 0.14, 0.14)

	# Headlight toggle (Blind Attack!)
	if _headlight_rig != null:
		_headlight_rig.visible = headlights_on

	# Rear tire smoke particles during drifts or hard launches
	var emit_smoke := (is_drifting or (handbrake_input and speed_kmh > 22.0) or is_gutter_hooked)
	for p in _smoke_particles:
		if is_instance_valid(p):
			p.emitting = emit_smoke


func get_telemetry() -> Dictionary:
	return {
		"slot": slot_index,
		"speed_kmh": speed_kmh,
		"rpm": drivetrain.current_rpm,
		"redline_rpm": vehicle_spec.redline_rpm if vehicle_spec != null else 8000.0,
		"gear": drivetrain.current_gear,
		"turbo_boost": drivetrain.turbo_boost,
		"slip_angle_deg": slip_angle_deg,
		"tire_temp": tires.tire_temp,
		"brake_temp": tires.brake_temp,
		"is_drifting": is_drifting,
		"is_gutter_hooked": is_gutter_hooked,
		"headlights_on": headlights_on,
		"track_progress_m": track_progress_m,
		"lateral_offset_m": lateral_offset_m,
		"sector": current_sector,
	}
