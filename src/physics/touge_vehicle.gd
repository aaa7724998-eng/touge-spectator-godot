class_name TougeVehicle
extends RigidBody3D

# Control inputs (written by AIDriverBrain)
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0          # -1.0 left .. +1.0 right
var handbrake_input: bool = false
var headlights_on: bool = true
var race_frozen: bool = false

# Active simcade stability & drift envelope parameters (written by AIDriverBrain)
var target_slip_angle_deg: float = 0.0     # signed: + = tail right / nose left (left drift)
var target_slip_rate_deg: float = 0.0      # deg/s the wanted angle is changing
var max_slip_envelope_deg: float = 34.0
var is_grip_mode: bool = false
var is_gamble_active: bool = false
var drift_phase_name: StringName = &"NONE"
var attack_side: float = 0.0               # side of the leader this car is passing on, 0 = not attacking
var pressure: float = 0.0                  # 0..1, stress from the car behind (for the HUD)
var following: float = 0.0                 # 0..1, how close behind another car (dirty air)
var slipstream: float = 0.0                # 0..1, tucked in behind the car ahead
var desired_yaw_rate: float = 0.0          # + = turning right, rad/s the driver is asking for

# Assigned configuration
var slot_index: int = 0
var driver_profile: DriverProfile
var vehicle_spec: VehicleSpec
var track_query: TrackQueryService
var wear_multiplier: float = 1.0

# Physics tuning constants
const WHEEL_BASE_HALF: float = 1.25
const TRACK_WIDTH_HALF: float = 0.80
const SUSPENSION_REST_LEN: float = 0.48
const SUSPENSION_MAX_TRAVEL: float = 0.30
const WHEEL_RADIUS: float = 0.31
const ROLLING_LOSS: float = 0.06      # share of the speed lost per second to everything that rolls
const MAX_STEER_DEG: float = 32.0
const GRAVITY: float = 9.81
const SLIPSTREAM_ACCEL: float = 1.6
## A drift driver stays on the throttle through a hairpin: the revs never drop and the car is
## already pushing when a grip driver only starts to accelerate.
const SLIDE_GRIP_BUDGET: float = 1.32       # a tail held at its angle can push and hold at once
const SLIDE_WHEELSPIN: float = 0.28
const SLIDE_GRIP_FROM_DEG: float = 3.0
const SLIDE_GRIP_FULL_DEG: float = 13.0
const WORN_WARNING: float = 0.75
## Weight moves back under power and forward under braking: share of an axle's load per m/s².
const LOAD_TRANSFER: float = 0.014
const LOAD_TRANSFER_LAG: float = 7.0
## Holding a slide: a spring towards the wanted angle AND a damper that stops the car exactly there.
## (A spring alone swings past the angle and back, which looks like a wagging tail.)
const SLIDE_HOLD_SPRING: float = 22.0       # 1/s²
const SLIDE_HOLD_DAMPING: float = 9.4       # 1/s, critical for that spring
const SLIDE_HOLD_MAX: float = 9.0           # rad/s²
const SLIDE_HOLD_ASSIST: float = 3.0        # rad/s² of that which may come from anything but the tires
const SLIDE_REAR_MIN: float = 0.15          # wheels spun up as hard as possible still hold a little
const YAW_INERTIA_PER_KG: float = 1.55      # solid box, m*(w²+l²)/12
const BODY_HALF_WIDTH: float = 0.82
const BODY_HALF_LENGTH: float = 2.01

# Barriers: a rub costs a little, a real hit costs the corner.
const WALL_RUB_SPEED_MPS: float = 1.4       # outward speed up to which it is only a scrape
const WALL_RUB_DECEL: float = 1.6
const WALL_LOSS_PER_MPS: float = 0.13       # share of speed lost per m/s of impact above a rub
const WALL_LOSS_MAX: float = 0.60

# Gutter hook: the inside wheels drop into the drain. In a hairpin it holds the car like a rail;
# in a fast bend the wheels bounce over the grates and the car loses grip and speed.
const GUTTER_FAST_GRIP_LOSS: float = 0.24
const GUTTER_FAST_DRAG: float = 2.6
const GUTTER_RAIL_SPRING: float = 18.0      # lets go before the car is pulled into the inner barrier
const GUTTER_RAIL_ACCEL: float = 7.5        # most the drain's lip can pull the car round, m/s²
const GUTTER_LET_GO_M: float = 2.35         # hooked wheels climb out this far from the road edge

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
var forward_speed_mps: float = 0.0
var slip_angle_deg: float = 0.0
var heading_error_deg: float = 0.0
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
var brake_lamps_on: bool = false
var _gutter_blend: float = 0.0
var _long_accel: float = 0.0        # smoothed, + = speeding up
var _prev_forward_mps: float = 0.0
var front_slide: float = 0.0        # 0 = front tires roll, 1 = they slide: understeer
var rear_slide: float = 0.0         # the same at the back: oversteer
var left_foot_braking: bool = false # brake and throttle together to set the car sliding
var road_slope: float = 0.0         # grade in the driving direction, + = climbing
var corner_grip: float = 1.0        # cornering multiplier in force right now, felt by the driver
var rail_accel: float = 0.0         # m/s² the drain pulls the car round with, + = right
var hold_push_now: float = 0.0      # rad/s² the driver is turning the body with to hold the slide
var hold_assist: float = 0.0        # rad/s² of help holding the slide (telemetry: small is honest)
var drive_accel: float = 0.0        # m/s² the driven wheels push with right now, along the car
var drive_room: float = 1.0         # throttle the driven tires can take on top of the cornering
var grip_use: float = 0.0           # 0..1+, how much of the tires is spoken for (busiest axle)
var _worn_warned: Array[bool] = [false, false]
var wall_recovery_s: float = 0.0     # > 0 while the driver gathers the car up after a hit
var wall_hits: int = 0
var last_wall_impact_mps: float = 0.0
var is_touching_wall: bool = false
var _wall_cooldown: float = 0.0
var _spark_particles: GPUParticles3D = null


func setup(slot: int, driver: DriverProfile, spec: VehicleSpec, query: TrackQueryService, wear_mult: float = 1.0) -> void:
	slot_index = slot
	driver_profile = driver
	vehicle_spec = spec
	track_query = query
	wear_multiplier = wear_mult

	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.32, 0.0)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE  # or the engine quietly adds its own 0.1
	linear_damp = ROLLING_LOSS
	angular_damp = 1.15
	can_sleep = false
	continuous_cd = true

	var pm := PhysicsMaterial.new()
	pm.friction = 0.05
	pm.bounce = 0.02
	physics_material_override = pm

	_build_collider_and_rays()
	_build_visuals()
	drivetrain.reset(spec)
	tires.reset()
	target_slip_angle_deg = 0.0
	max_slip_envelope_deg = spec.optimal_drift_slip_deg + 8.0
	is_grip_mode = (driver != null and driver.preferred_style == DriverProfile.DrivingStyle.GRIP)
	is_gamble_active = false
	drift_phase_name = &"NONE"
	_gutter_blend = 0.0


func _build_collider_and_rays() -> void:
	for child in get_children():
		child.queue_free()
	_wheel_rays.clear()
	_smoke_particles.clear()

	# Low-mounted box collider matching chassis footprint
	var col := CollisionShape3D.new()
	col.name = "ChassisCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(1.64, 0.72, 4.02)
	col.shape = box
	col.position = Vector3(0.0, 0.42, 0.0)
	add_child(col)

	var ray_positions := [
		Vector3(-TRACK_WIDTH_HALF, 0.14, -WHEEL_BASE_HALF),  # FL
		Vector3(TRACK_WIDTH_HALF, 0.14, -WHEEL_BASE_HALF),   # FR
		Vector3(-TRACK_WIDTH_HALF, 0.14, WHEEL_BASE_HALF),   # RL
		Vector3(TRACK_WIDTH_HALF, 0.14, WHEEL_BASE_HALF),    # RR
	]
	for i in range(4):
		var ray := RayCast3D.new()
		ray.name = "WheelRay_%d" % i
		ray.position = ray_positions[i]
		ray.target_position = Vector3(0.0, -(SUSPENSION_REST_LEN + WHEEL_RADIUS + 0.08), 0.0)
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
	brake_lamps_on = false
	_show_brake_lamps()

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
		pmat.color_ramp = _make_smoke_fade()
		smoke.process_material = pmat

		var quad := QuadMesh.new()
		quad.size = Vector2(0.55, 0.55)
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smat.albedo_color = Color(0.92, 0.94, 0.98, 0.55)
		smat.albedo_texture = _make_smoke_puff()
		smat.vertex_color_use_as_albedo = true
		quad.material = smat
		smoke.draw_pass_1 = quad

		add_child(smoke)
		_smoke_particles.append(smoke)

	_spark_particles = _build_sparks()
	add_child(_spark_particles)


func _build_sparks() -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.name = "WallSparks"
	sparks.amount = 24
	sparks.lifetime = 0.35
	sparks.emitting = false
	sparks.local_coords = false
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 0.6, 1.0)
	pmat.spread = 35.0
	pmat.initial_velocity_min = 3.0
	pmat.initial_velocity_max = 8.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	pmat.scale_min = 0.5
	pmat.scale_max = 1.2
	sparks.process_material = pmat
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(3.0, 1.7, 0.5)
	quad.material = smat
	sparks.draw_pass_1 = quad
	return sparks


## Soft round puff, so tire smoke does not render as hard squares.
func _make_smoke_puff() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


func _make_smoke_fade() -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 32
	return tex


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
	slip_angle_deg = 0.0
	heading_error_deg = 0.0
	forward_speed_mps = 0.0
	speed_mps = 0.0
	speed_kmh = 0.0
	is_drifting = false
	is_gutter_hooked = false
	is_gamble_active = false
	target_slip_angle_deg = 0.0
	drift_phase_name = &"NONE"
	desired_yaw_rate = 0.0
	slipstream = 0.0
	attack_side = 0.0
	pressure = 0.0
	following = 0.0
	_long_accel = 0.0
	_prev_forward_mps = 0.0
	grip_use = 0.0
	drive_room = 1.0
	drive_accel = 0.0
	target_slip_rate_deg = 0.0
	left_foot_braking = false
	front_slide = 0.0
	rear_slide = 0.0
	_gutter_blend = 0.0
	wall_recovery_s = 0.0
	wall_hits = 0
	last_wall_impact_mps = 0.0
	is_touching_wall = false
	_wall_cooldown = 0.0
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake_input = false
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
	current_curvature = track_query.curvature_at(track_progress_m)
	current_slope = float(sample["slope"])
	current_sector = sample["sector"]
	var surface_mult := current_sector.surface_friction_mult if current_sector != null else 1.0
	var road_half_w := float(sample["width"]) * 0.5
	var road_up: Vector3 = sample["up"]
	var road_right: Vector3 = sample["right"]
	var road_tan: Vector3 = sample["tangent"]

	var forward_dir := -global_transform.basis.z
	var right_dir := global_transform.basis.x
	var up_dir := global_transform.basis.y

	var fwd_h := Vector3(forward_dir.x, 0.0, forward_dir.z)
	var tan_h := Vector3(road_tan.x, 0.0, road_tan.z)
	if fwd_h.length_squared() > 0.0001 and tan_h.length_squared() > 0.0001:
		heading_error_deg = rad_to_deg(acos(clampf(fwd_h.normalized().dot(tan_h.normalized()), -1.0, 1.0)))

	if race_frozen:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_update_visuals(delta, 0.0, 0.0)
		return

	var forward_speed := linear_velocity.dot(forward_dir)
	var lateral_speed := linear_velocity.dot(right_dir)
	forward_speed_mps = forward_speed
	speed_mps = linear_velocity.length()
	speed_kmh = speed_mps * 3.6

	_long_accel = lerpf(_long_accel, clampf((forward_speed - _prev_forward_mps) / maxf(delta, 0.001), -11.0, 9.0), clampf(delta * LOAD_TRANSFER_LAG, 0.0, 1.0))
	_prev_forward_mps = forward_speed

	var steer_angle_rad := -steer_input * deg_to_rad(MAX_STEER_DEG)

	# Gutter hook: needs the inside wheels on the drain, and only pays off in tight corners
	var corner_tightness := TrackQueryService.hairpin_factor(absf(current_curvature))
	var target_gutter := 0.0
	var rail_goal := 0.0
	var g_side := int(sample["gutter_side"])
	if g_side != TrackSector.GutterSide.NONE and absf(current_curvature) > 0.005:
		var inside := signf(current_curvature)
		var has_drain := (
			g_side == TrackSector.GutterSide.BOTH
			or (g_side == TrackSector.GutterSide.LEFT and inside < 0.0)
			or (g_side == TrackSector.GutterSide.RIGHT and inside > 0.0)
		)
		if has_drain:
			var from_edge := road_half_w - lateral_offset_m * inside
			target_gutter = clampf((1.80 - from_edge) / 0.45, 0.0, 1.0)
			# Once the wheels are in, the lip of the drain holds them against the outward pull.
			if is_gutter_hooked and corner_tightness > 0.5 and from_edge < GUTTER_LET_GO_M:
				target_gutter = 1.0
				var outward_mps := -linear_velocity.dot(road_right) * inside
				# Soft like a tire against a kerb, and gone gradually where the bend opens, so the wheel
				# need not be snatched.
				var pull := GUTTER_RAIL_ACCEL * 0.6 + (from_edge - TrackQueryService.GUTTER_LINE_MARGIN_M) * GUTTER_RAIL_SPRING + outward_mps * 5.0
				rail_goal = inside * clampf(pull, 0.0, GUTTER_RAIL_ACCEL) * _gutter_blend * smoothstep(0.5, 0.95, corner_tightness)
	rail_accel = lerpf(rail_accel, rail_goal, clampf(delta * 8.0, 0.0, 1.0))
	apply_central_force(road_right * (rail_accel * vehicle_spec.mass_kg))
	_gutter_blend = lerpf(_gutter_blend, target_gutter, clampf(delta * 9.0, 0.0, 1.0))
	is_gutter_hooked = _gutter_blend > 0.35 and corner_tightness > 0.5
	var gutter_bonus_total := 0.0
	if current_sector != null:
		gutter_bonus_total = _gutter_blend * lerpf(-GUTTER_FAST_GRIP_LOSS, current_sector.gutter_hook_grip_bonus * (driver_profile.get_gutter_skill() if driver_profile != null else 1.0), corner_tightness)
	var corner_mult := SimcadeTireModel.get_corner_multiplier(vehicle_spec, absf(current_curvature))

	road_slope = track_query.sample_slope_at(track_progress_m) if track_query != null else 0.0

	# Drivetrain step
	var sliding := is_drifting and drift_phase_name == &"SUSTAIN"
	if driver_profile != null:
		if drift_phase_name != &"RALLY" and drift_phase_name != &"NONE":
			# Fades with the slide itself: no sudden loss of grip while the car straightens.
			corner_mult *= 1.0 + driver_profile.slide_cornering * smoothstep(SLIDE_GRIP_FROM_DEG, SLIDE_GRIP_FULL_DEG, absf(slip_angle_deg))
		elif drift_phase_name == &"RALLY":
			corner_mult *= 1.0 + driver_profile.slide_cornering * 0.3
	corner_grip = corner_mult
	var dt_out := drivetrain.step(vehicle_spec, forward_speed, throttle_input, delta, SLIDE_WHEELSPIN if sliding else 0.0)
	var total_drive_force: float = float(dt_out["total_drive_force_n"])
	var front_torque_ratio: float = float(dt_out["front_ratio"])

	# Tuned compliant suspension so all 4 wheels stay planted across trimesh seams
	var spring_k := vehicle_spec.mass_kg * GRAVITY * 1.85
	var damper_c := sqrt(spring_k * vehicle_spec.mass_kg) * 0.42
	var brake_fade_mult := tires.get_brake_fade_multiplier()
	var com_world := global_position + global_transform.basis * center_of_mass

	# Tires can only push or stop the car so hard, whatever the engine and brakes could do.
	var long_grip_n := (vehicle_spec.front_grip_coeff + vehicle_spec.rear_grip_coeff) * 0.5 * surface_mult * vehicle_spec.mass_kg * GRAVITY
	var max_traction_n := long_grip_n * vehicle_spec.get_traction_share()
	max_traction_n *= lerpf(SimcadeTireModel.get_grade_load(road_slope, false), SimcadeTireModel.get_grade_load(road_slope, true), front_torque_ratio)
	total_drive_force = minf(total_drive_force, max_traction_n)
	total_drive_force *= tires.get_drive_wear_mult(front_torque_ratio)
	var brake_capacity_n := minf(vehicle_spec.max_brake_force_n * brake_fade_mult, long_grip_n)

	var grounded_count := 0
	var avg_slip_norm := 0.0
	var front_slip := 0.0
	var rear_slip := 0.0
	var peak_use := 0.0
	var scrub_n := 0.0  # how hard the tires hold the car back by going sideways
	var travel_dir := linear_velocity.normalized() if speed_mps > 3.0 else forward_dir
	var room := 1.0
	var pushed_n := 0.0
	var front_sliding := 0.0
	var rear_sliding := 0.0
	var drift_skill := driver_profile.drift_bias if driver_profile != null else 0.5

	# Holding a slide is throttle work: spinning the driven wheels takes sideways grip away from the
	# tail, so it neither snaps straight nor comes round, and what it gives up pushes the car on.
	var yaw_now := angular_velocity.dot(up_dir)
	var slip_now := rad_to_deg(atan2(lateral_speed, maxf(absf(forward_speed), 4.0)))
	var hold := 0.0 if is_grip_mode or is_gamble_active or speed_mps < 6.0 else smoothstep(1.0, 6.0, absf(target_slip_angle_deg))
	# The body turns as fast as the path does, plus as fast as the angle itself should change.
	var spin_error := yaw_now + desired_yaw_rate - deg_to_rad(target_slip_rate_deg)
	var hold_push := clampf(deg_to_rad(target_slip_angle_deg - slip_now) * SLIDE_HOLD_SPRING - spin_error * SLIDE_HOLD_DAMPING, -SLIDE_HOLD_MAX, SLIDE_HOLD_MAX)
	hold_push_now = hold_push * hold
	var hold_torque := hold_push * vehicle_spec.mass_kg * YAW_INERTIA_PER_KG
	var front_side_n := 0.0
	var rear_side_n := 0.0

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
		var comp_vel := (compression - _prev_compression[i]) / maxf(delta, 0.001)
		_prev_compression[i] = compression

		var normal_force := maxf(0.0, compression * spring_k + comp_vel * damper_c)
		# Apply vertical suspension force along road plane position
		var susp_offset := hit_pos - global_position
		apply_force(hit_normal * normal_force, susp_offset)

		var is_front := (i < 2)
		var wheel_fwd := forward_dir.rotated(up_dir, steer_angle_rad) if is_front else forward_dir
		var wheel_right := right_dir.rotated(up_dir, steer_angle_rad) if is_front else right_dir

		# Evaluate planar patch velocity on CoM horizontal plane to avoid physical body roll wheel-lift
		var wheel_local_pos := Vector3(-TRACK_WIDTH_HALF if (i % 2 == 0) else TRACK_WIDTH_HALF, 0.0, -WHEEL_BASE_HALF if is_front else WHEEL_BASE_HALF)
		var planar_offset := global_transform.basis * wheel_local_pos
		var patch_vel := linear_velocity + angular_velocity.cross(planar_offset)
		var v_long := patch_vel.dot(wheel_fwd)
		var v_lat := patch_vel.dot(wheel_right)

		var axle_drive := total_drive_force * (front_torque_ratio if is_front else (1.0 - front_torque_ratio)) * 0.5
		var axle_brake_share := (vehicle_spec.brake_bias_front if is_front else (1.0 - vehicle_spec.brake_bias_front)) * 0.5
		var brake_force := 0.0
		if brake_input > 0.01 and absf(v_long) > 0.35:
			brake_force = -signf(v_long) * brake_capacity_n * brake_input * axle_brake_share
		elif handbrake_input and (not is_front) and absf(v_long) > 0.5:
			brake_force = -signf(v_long) * vehicle_spec.max_brake_force_n * 0.34

		var effective_load := maxf(normal_force, vehicle_spec.mass_kg * GRAVITY * 0.25)
		effective_load *= 1.0 + LOAD_TRANSFER * _long_accel * (-1.0 if is_front else 1.0)
		effective_load *= SimcadeTireModel.get_grade_load(road_slope, is_front)
		var lat_force := tires.compute_lateral_force(
			effective_load,
			v_lat,
			v_long,
			is_front,
			vehicle_spec,
			surface_mult,
			handbrake_input,
			gutter_bonus_total,
			corner_mult,
			left_foot_braking
		)
		if hold > 0.0 and not is_front:
			var wanted_n := (front_side_n + hold_torque / WHEEL_BASE_HALF) * 0.5
			var held := clampf(wanted_n, minf(lat_force * SLIDE_REAR_MIN, lat_force), maxf(lat_force * SLIDE_REAR_MIN, lat_force))
			lat_force = lerpf(lat_force, held, hold)
		var long_force := axle_drive + brake_force
		var long_limit := long_grip_n * axle_brake_share
		if axle_drive > 0.0:
			long_limit = max_traction_n * (front_torque_ratio if is_front else (1.0 - front_torque_ratio)) * 0.5
		var budget := SLIDE_GRIP_BUDGET if sliding and not is_front else 1.0
		var ask_long := absf(long_force) / maxf(long_limit, 1.0)
		var ask_side := absf(lat_force) / tires.get_cornering_limit(effective_load, is_front, vehicle_spec, surface_mult, corner_mult, gutter_bonus_total)
		var share := SimcadeTireModel.share_grip(ask_long, ask_side, budget)
		if axle_drive > 0.0 and throttle_input > 0.05:
			room = minf(room, sqrt(maxf(budget * budget - ask_side * ask_side, 0.02)) * throttle_input / maxf(ask_long, 0.01))
		var demand := sqrt(ask_long * ask_long + ask_side * ask_side)
		var slip_ratio := absf(atan2(v_lat, maxf(absf(v_long), 5.0))) / tires.get_peak_slip_rad(is_front, vehicle_spec)
		var slide_now := SimcadeTireModel.get_slide_amount(demand / budget * (vehicle_spec.front_push if is_front else 1.0), slip_ratio) if speed_mps > 5.0 else 0.0
		if is_front:
			front_sliding += slide_now * 0.5
		else:
			rear_sliding += slide_now * 0.5
		share *= SimcadeTireModel.get_kinetic_grip(front_slide if is_front else rear_slide, is_front, drift_skill)
		long_force *= share
		lat_force *= share
		pushed_n += maxf(long_force, 0.0)
		if is_front:
			front_side_n += (wheel_right * lat_force).dot(right_dir)
		else:
			rear_side_n += lat_force
		peak_use = maxf(peak_use, demand)
		scrub_n -= minf(0.0, (wheel_right * lat_force).dot(travel_dir))

		# Apply horizontal forces in the CoM vertical plane so yaw moments are accurate
		# while anime body roll/pitch stays purely on _visual_chassis (zero inside-wheel lift!)
		var combined := wheel_fwd * long_force + wheel_right * lat_force
		var yaw_lever := com_world + planar_offset - global_position
		apply_force(combined, yaw_lever)

		var wheel_slip := clampf(absf(v_lat) / maxf(absf(v_long) + 4.0, 4.0), 0.0, 1.5)
		avg_slip_norm += wheel_slip
		if is_front:
			front_slip += wheel_slip * 0.5
		else:
			rear_slip += wheel_slip * 0.5

		if i < _wheel_pivots.size():
			_wheel_pivots[i].position.y = clampf(-(dist - WHEEL_RADIUS) + 0.12, -0.22, 0.26)

	# A master of the drift lets the car slide along its path instead of against it.
	if is_drifting and brake_input < 0.1 and driver_profile != null:
		apply_central_force(travel_dir * (scrub_n * driver_profile.slide_speed_keep))

	# Aerodynamic drag & mild downforce
	var drag_force := -linear_velocity * speed_mps * 0.42
	apply_central_force(drag_force)
	if slipstream > 0.0 and forward_speed > 12.0:
		apply_central_force(forward_dir * (vehicle_spec.mass_kg * SLIPSTREAM_ACCEL * slipstream * throttle_input))
	if grounded_count > 0:
		apply_central_force(-road_up * (speed_mps * speed_mps * 0.72))
		avg_slip_norm /= float(grounded_count)
	front_slide = move_toward(front_slide, front_sliding, delta / (SimcadeTireModel.SLIDE_START_S if front_sliding > front_slide else (SimcadeTireModel.FRONT_BITE_HANDBRAKE_S if handbrake_input else SimcadeTireModel.FRONT_BITE_AGAIN_S)))
	rear_slide = move_toward(rear_slide, rear_sliding, delta / (SimcadeTireModel.SLIDE_START_S if rear_sliding > rear_slide else SimcadeTireModel.REAR_BITE_AGAIN_S))
	drive_accel = lerpf(drive_accel, pushed_n / vehicle_spec.mass_kg, clampf(delta * 12.0, 0.0, 1.0))
	drive_room = lerpf(drive_room, room, clampf(delta * 12.0, 0.0, 1.0))
	grip_use = lerpf(grip_use, peak_use, clampf(delta * 12.0, 0.0, 1.0))

	# Cars must shove each other, not climb each other: anything lifted off the road is pulled down.
	if (global_position - (sample["pos"] as Vector3)).dot(road_up) > 0.85:
		apply_central_force(-road_up * vehicle_spec.mass_kg * 18.0)

	# Grates in a fast bend shake the speed out of the car
	if _gutter_blend > 0.05 and speed_mps > 8.0:
		apply_central_force(-linear_velocity.normalized() * (vehicle_spec.mass_kg * GUTTER_FAST_DRAG * _gutter_blend * (1.0 - corner_tightness)))

	# Upright pitch/roll alignment with road surface normal + Simcade Drift/Grip Stabilizer
	if grounded_count > 0:
		var tilt_axis := up_dir.cross(road_up)
		apply_torque(tilt_axis * (vehicle_spec.mass_kg * 12.0))
		# Damp roll/pitch angular velocity cleanly
		var yaw_rate := angular_velocity.dot(up_dir)
		var roll_pitch_vel := angular_velocity - up_dir * yaw_rate
		apply_torque(-roll_pitch_vel * (vehicle_spec.mass_kg * 3.2))

		slip_angle_deg = rad_to_deg(atan2(lateral_speed, maxf(absf(forward_speed), 4.0)))
		is_drifting = (absf(slip_angle_deg) > 11.0 and speed_kmh > 30.0)

		# Approximate yaw moment of inertia (solid box ~ m*(w^2 + l^2)/12)
		var yaw_inertia := vehicle_spec.mass_kg * YAW_INERTIA_PER_KG

		# 1. Speed-scaled yaw-rate damping to kill wobbling and runaway spin momentum
		var yaw_damp_gain := lerpf(3.2, 4.8, clampf(speed_mps / 35.0, 0.0, 1.0))
		if is_grip_mode:
			yaw_damp_gain *= 0.9 if handbrake_input else 2.2
		elif drift_phase_name == &"NONE" or drift_phase_name == &"EXIT":
			yaw_damp_gain *= 2.6   # softly set-up drift cars would wag their tail on a lane change
		elif drift_phase_name == &"RALLY":
			yaw_damp_gain *= 1.8
		# Suppress yaw damping only slightly if gamble intentionally destabilizes
		if is_gamble_active:
			yaw_damp_gain *= 0.65
		# Damps towards the turn the driver asks for, so it steadies the car without fighting corners.
		apply_torque(-up_dir * ((yaw_rate + desired_yaw_rate) * yaw_inertia * yaw_damp_gain * (1.0 - hold)))
		if hold > 0.0:
			var missing := hold_push - (rear_side_n - front_side_n) * WHEEL_BASE_HALF / yaw_inertia
			hold_assist = clampf(missing, -SLIDE_HOLD_ASSIST, SLIDE_HOLD_ASSIST) * hold
			apply_torque(up_dir * (hold_assist * yaw_inertia))
		else:
			hold_assist = 0.0

		# 2. Active Drift Envelope & Target Slip Stabilizer (verified sign convention!):
		#    slip_angle_deg > 0  => tail out RIGHT, nose LEFT  => restore nose RIGHT via -up_dir torque
		#    slip_angle_deg < 0  => tail out LEFT,  nose RIGHT => restore nose LEFT  via +up_dir torque
		if speed_mps > 6.0 and not is_gamble_active:
			var slip_err_deg := 0.0
			if not is_grip_mode and absf(target_slip_angle_deg) > 2.0:
				# Extra runaway guard when drifting past outer envelope
				if absf(slip_angle_deg) > max_slip_envelope_deg:
					slip_err_deg = slip_angle_deg - signf(slip_angle_deg) * max_slip_envelope_deg
					apply_torque(-up_dir * (slip_err_deg * 2.2 * yaw_inertia))
			else:
				# Straight-line & Grip Mode: strictly keep slip inside tight clean envelope
				var env := 6.5 if is_grip_mode else 10.0
				if absf(slip_angle_deg) > env:
					slip_err_deg = slip_angle_deg - signf(slip_angle_deg) * env
					var k_restore := 1.5 if is_grip_mode else 0.78
					apply_torque(-up_dir * (clampf(slip_err_deg, -35.0, 35.0) * k_restore * yaw_inertia))

			# Smooth lateral velocity alignment if somehow approaching excessive slide
			if absf(slip_angle_deg) > 42.0:
				var excess_yaw := yaw_rate * signf(slip_angle_deg)
				if excess_yaw > 0.0:
					angular_velocity -= up_dir * (yaw_rate * 0.55)

		# Hard anti-spin ceiling for baseline stability
		var max_yaw := 2.4
		if absf(yaw_rate) > max_yaw:
			angular_velocity -= up_dir * (yaw_rate - signf(yaw_rate) * max_yaw) * 0.55

	# Update tire & brake thermal model + emit HUD warnings
	tires.step_thermals(vehicle_spec, avg_slip_norm, brake_input, speed_mps, wear_multiplier, delta)
	tires.step_wear(front_slip, rear_slip, brake_input, throttle_input, front_torque_ratio, speed_mps, following, wear_multiplier, delta)
	_warn_worn(0, tires.front_wear, "WARN_FRONT_WORN")
	_warn_worn(1, tires.rear_wear, "WARN_REAR_WORN")
	if tires.brake_temp > 0.74 and _sim_time - _last_brake_warn_time > 8.5:
		_last_brake_warn_time = _sim_time
		EventBus.thermal_warning.emit(slot_index, "WARN_BRAKE_FADE")
	if tires.tire_temp > 0.78 and _sim_time - _last_tire_warn_time > 9.5:
		_last_tire_warn_time = _sim_time
		EventBus.thermal_warning.emit(slot_index, "WARN_TIRE_OVERHEAT")

	_apply_wall_contact(delta, road_half_w, road_right)

	_update_visuals(delta, forward_speed, lateral_speed)


func _show_brake_lamps() -> void:
	if _tail_mat != null:
		_tail_mat.albedo_color = ProceduralCarMesh.BRAKE_LAMP_ON if brake_lamps_on else ProceduralCarMesh.BRAKE_LAMP_OFF
	for trail in _current_trails:
		trail.set("emitting", brake_lamps_on)


func _warn_worn(axle: int, wear: float, key: String) -> void:
	if wear < WORN_WARNING:
		_worn_warned[axle] = false
	elif not _worn_warned[axle]:
		_worn_warned[axle] = true
		EventBus.thermal_warning.emit(slot_index, key)


## The barrier itself is a solid collider. This adds what hitting it costs: a scrape bleeds a
## little speed, an impact throws away speed and leaves the driver gathering up the car.
func _apply_wall_contact(delta: float, road_half_w: float, road_right: Vector3) -> void:
	_wall_cooldown = maxf(0.0, _wall_cooldown - delta)
	wall_recovery_s = maxf(0.0, wall_recovery_s - delta)
	is_touching_wall = false
	if lateral_offset_m == 0.0:
		return
	var side := signf(lateral_offset_m)
	var out_dir := road_right * side
	# The corner of the body closest to the barrier (a sliding car leads with its tail)
	var side_reach := global_transform.basis.x.dot(out_dir)
	var long_reach := global_transform.basis.z.dot(out_dir)
	var extent := BODY_HALF_WIDTH * absf(side_reach) + BODY_HALF_LENGTH * absf(long_reach)
	if absf(lateral_offset_m) + extent < road_half_w - 0.05:
		return
	is_touching_wall = true
	var corner := global_transform.basis.x * (BODY_HALF_WIDTH * signf(side_reach)) + global_transform.basis.z * (BODY_HALF_LENGTH * signf(long_reach))
	var impact := (linear_velocity + angular_velocity.cross(corner)).dot(out_dir)
	if impact > WALL_RUB_SPEED_MPS and _wall_cooldown <= 0.0:
		var loss := clampf((impact - WALL_RUB_SPEED_MPS) * WALL_LOSS_PER_MPS + 0.06, 0.0, WALL_LOSS_MAX) * (1.0 - vehicle_spec.knock_resistance * 0.6)
		linear_velocity *= 1.0 - loss
		wall_hits += 1
		last_wall_impact_mps = impact
		wall_recovery_s = clampf(0.25 + loss * 2.2, 0.3, 1.5)
		_wall_cooldown = 0.8
		if loss > 0.12:
			EventBus.maneuver_triggered.emit(slot_index, &"wall_hit", "MOVE_WALL_HIT")
	elif speed_mps > 4.0:
		apply_central_force(-linear_velocity.normalized() * (vehicle_spec.mass_kg * WALL_RUB_DECEL))


func _update_visuals(delta: float, forward_speed: float, lateral_speed: float) -> void:
	if _visual_chassis == null or vehicle_spec == null:
		return

	# Exaggerated anime weight transfer (body roll in corners, dive on brake, squat on throttle)
	var target_roll := clampf(-lateral_speed * 0.017, -0.15, 0.15) * vehicle_spec.visual_roll_multiplier
	var target_pitch := (throttle_input * 0.045 - brake_input * 0.078) * vehicle_spec.visual_pitch_multiplier
	_visual_roll = lerpf(_visual_roll, target_roll, clampf(delta * 10.0, 0.0, 1.0))
	_visual_pitch = lerpf(_visual_pitch, target_pitch, clampf(delta * 11.0, 0.0, 1.0))
	_visual_chassis.rotation.z = _visual_roll
	_visual_chassis.rotation.x = _visual_pitch

	var steer_vis := -steer_input * deg_to_rad(MAX_STEER_DEG)
	_wheel_spin_rad += (forward_speed / WHEEL_RADIUS) * delta
	for i in range(_wheel_pivots.size()):
		if i < 2:
			_wheel_pivots[i].rotation.y = steer_vis
		_wheel_spinners[i].rotation.x = -_wheel_spin_rad

	if _brake_mat != null:
		_brake_mat.set_shader_parameter("heat", tires.brake_temp)

	# Brake lamps light up with the foot brake only. Two thresholds, so they never flicker.
	var lamps_on := brake_input > (0.05 if brake_lamps_on else 0.12)
	if lamps_on != brake_lamps_on:
		brake_lamps_on = lamps_on
		_show_brake_lamps()

	if _headlight_rig != null:
		_headlight_rig.visible = headlights_on

	if _spark_particles != null:
		_spark_particles.emitting = is_touching_wall and speed_kmh > 20.0
		if is_touching_wall:
			_spark_particles.position = Vector3(BODY_HALF_WIDTH * signf(lateral_offset_m), 0.35, 1.2)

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
		"heading_error_deg": heading_error_deg,
		"tire_temp": tires.tire_temp,
		"brake_temp": tires.brake_temp,
		"front_wear": tires.front_wear,
		"rear_wear": tires.rear_wear,
		"is_drifting": is_drifting,
		"is_gutter_hooked": is_gutter_hooked,
		"is_gamble_active": is_gamble_active,
		"headlights_on": headlights_on,
		"track_progress_m": track_progress_m,
		"lateral_offset_m": lateral_offset_m,
		"sector": current_sector,
	}
