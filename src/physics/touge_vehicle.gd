class_name TougeVehicle
extends RigidBody3D

# Control inputs (written by AIDriverBrain)
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0          # -1.0 left .. +1.0 right
var handbrake_input: bool = false
var reversing: bool = false       # backing out after ending up across the road
var headlights_on: bool = true
var race_frozen: bool = false

# Active simcade stability & drift envelope parameters (written by AIDriverBrain)
var target_slip_angle_deg: float = 0.0     # signed: + = tail right / nose left (left drift)
var target_slip_rate_deg: float = 0.0      # deg/s the wanted angle is changing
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
const DOWNFORCE: float = 0.72          # N per (m/s)²
const HANDBRAKE_N: float = 9000.0
const SPIN_GUARD_DEG: float = 48.0
const ROLLING_LOSS: float = 0.06      # share of the speed lost per second to everything that rolls
const MAX_STEER_DEG: float = 32.0
const GRAVITY: float = 9.81
const SLIPSTREAM_ACCEL: float = 1.6
const SLIDE_WHEELSPIN: float = 0.28        # spinning wheels keep the revs up
const WORN_WARNING: float = 0.75
const HOT_DISC: float = 600.0          # degrees, the new car: full bar
const TELLS_EVERY_S: float = 5.0       # of one driver the spectators hear about a move no more often than this
const STYLE_OF_WAY: Dictionary = {"grip": "STYLE_GRIP", "fast": "STYLE_DRIFT", "hold": "STYLE_DRIFT", "four": "STYLE_FOUR_WHEEL", "power": "STYLE_THROTTLE"}
const LOAD_TRANSFER_LAG: float = 9.0        # the body takes a moment to lean
const YAW_INERTIA_PER_KG: float = 1.55      # solid box, m*(w²+l²)/12
const BODY_HALF_WIDTH: float = 0.82
const BODY_HALF_LENGTH: float = 2.01
const REAL_RIDE_M: float = 0.515            # from the road to the origin of the body: where the old springs hold it
const REAL_SMOKE_RUB: float = 1.6           # 1 = all static friction is used

# Barriers: a rub costs a little, a real hit costs the corner.
const WALL_RUB_SPEED_MPS: float = 1.4       # outward speed up to which it is only a scrape
const WALL_RUB_DECEL: float = 1.6
const WALL_LOSS_PER_MPS: float = 0.13       # share of speed lost per m/s of impact above a rub
const WALL_LOSS_MAX: float = 0.60

# Gutter hook: the inside wheels drop into the drain. In a hairpin it holds the car like a rail;
# in a fast bend the wheels bounce over the grates and the car loses grip and speed.
const GUTTER_FAST_GRIP_LOSS: float = 0.24
const GUTTER_FAST_DRAG: float = 2.6
const GUTTER_RAIL_SPRING: float = 18.0
const GUTTER_RAIL_ACCEL: float = 26.0       # most the drain's lip can pull the car round, m/s²
const GUTTER_CARRIES: float = 0.8           # of the cornering, the tires do the rest
const GUTTER_CATCH_M: float = 2.6           # from the road edge to the middle of the car
const GUTTER_LET_GO_M: float = 3.2         # hooked wheels climb out this far from the road edge

# Sub-solvers
var drivetrain := DrivetrainSolver.new()
var tires := SimcadeTireModel.new()

# Scene nodes
var _visual_chassis: Node3D = null
var _headlight_rig: Node3D = null
var _paints: Array[ShaderMaterial] = []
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
var on_four_wheels: bool = false   # four-wheel drift: every tire on its limit
var is_gutter_hooked: bool = false
var hooks_drain: bool = false      # the driver is going for the drain covers (Takumi, at Akina)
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
var _flame: MeshInstance3D = null
var brake_lamps_on: bool = false
var _gutter_blend: float = 0.0
var front_slide: float = 0.0        # 0 = front tires roll, 1 = they slide: understeer
var rear_slide: float = 0.0         # the same at the back: oversteer
var road_slope: float = 0.0         # grade in the driving direction, + = climbing
var rail_accel: float = 0.0         # m/s² the drain pulls the car round with, + = right
var drive_accel: float = 0.0        # m/s² the driven wheels push with right now, along the car
var front_grip_n: float = 1.0       # what each axle could hold right now, all directions together
var rear_grip_n: float = 1.0
var rear_side_n: float = 0.0        # what the rear axle pushes sideways with, + = right
var rear_side_most_n: float = 0.0   # ... and could at this slip angle, with neither power nor brakes
var side_accel: float = 0.0         # m/s² across the direction of travel, + = right
var full_drive_n: float = 1000.0    # push at the wheels with the pedal to the floor
var _tire_push_g: float = 0.0       # smoothed, moves weight between the axles
var _tire_side_g: float = 0.0       # smoothed, moves weight to the outer wheels
var drive_room: float = 1.0         # throttle the driven tires can take on top of the cornering
var grip_use: float = 0.0           # 0..1+, how much of the tires is spoken for (busiest axle)
var _worn_warned: Array[bool] = [false, false]
var wall_recovery_s: float = 0.0     # > 0 while the driver gathers the car up after a hit
var wall_hits: int = 0
var last_wall_impact_mps: float = 0.0
var is_touching_wall: bool = false
var _wall_cooldown: float = 0.0
var _spark_particles: GPUParticles3D = null
var _person_rng: RandomNumberGenerator = null
var _person_id: StringName = &""
var nerves: RoadNerves = null              # new physics, with somebody else on the road
var rival: TougeVehicle = null
var duel: RoadDuel = null                  # both of them, driven together
var _tells: bool = false                   # in a race the spectators are told what happens
var _told_s: float = -9.0
var _told_moves: int = 0
var _was_on_their_own: bool = false
var _was_broken: int = 0
var _faded: bool = false
var note_driver: NoteDriver = null          # set: this car is the new one (RealCar), and everything below that pushes it is asleep
var _real_spin: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_rub: PackedFloat32Array = PackedFloat32Array()   # for CarSenses, only the new car knows it


func setup(slot: int, driver: DriverProfile, spec: VehicleSpec, query: TrackQueryService, wear_mult: float = 1.0) -> void:
	slot_index = slot
	driver_profile = driver
	vehicle_spec = spec
	drivetrain.blips = driver != null and driver.throttle_blip
	track_query = query
	wear_multiplier = wear_mult

	note_driver = null
	nerves = null
	rival = null
	duel = null
	_tells = false
	wheel_rub = PackedFloat32Array()
	gravity_scale = 1.0
	collision_layer = 1
	collision_mask = 1
	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.32, 0.0)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE  # or the engine quietly adds its own 0.1
	linear_damp = ROLLING_LOSS
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0  # the tires do that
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
	_paints.assign(built["paints"])
	_brake_mat = built["brake_material"]
	_tail_mat = built["tail_material"]
	_wheel_pivots = built["wheel_pivots"]
	_wheel_spinners = built["wheel_spinners"]
	_current_trails = built["trails"]
	_flame = built["flame"]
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
	reversing = false
	speed_mps = 0.0
	speed_kmh = 0.0
	is_drifting = false
	on_four_wheels = false
	is_gutter_hooked = false
	hooks_drain = false
	is_gamble_active = false
	target_slip_angle_deg = 0.0
	drift_phase_name = &"NONE"
	desired_yaw_rate = 0.0
	slipstream = 0.0
	attack_side = 0.0
	pressure = 0.0
	following = 0.0
	_tire_push_g = 0.0
	_tire_side_g = 0.0
	rear_side_n = 0.0
	grip_use = 0.0
	drive_room = 1.0
	drive_accel = 0.0
	target_slip_rate_deg = 0.0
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
	if note_driver != null:
		_follow_real_car(delta)
		return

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
			# Whoever aims for it is caught as soon as the wheels are near: from there the lip of the drain
			# is a rail. It carries most of the cornering, pulls the car in and turns it along.
			if hooks_drain and corner_tightness > 0.4 and from_edge < (GUTTER_LET_GO_M if is_gutter_hooked else GUTTER_CATCH_M):
				target_gutter = 1.0
				var outward_mps := -linear_velocity.dot(road_right) * inside
				var bend := current_curvature / maxf(1.0 - current_curvature * lateral_offset_m, 0.4)
				var pull := absf(bend) * speed_mps * speed_mps * GUTTER_CARRIES + (from_edge - TrackQueryService.GUTTER_LINE_MARGIN_M) * GUTTER_RAIL_SPRING + outward_mps * 6.0
				rail_goal = inside * clampf(pull, 0.0, GUTTER_RAIL_ACCEL) * _gutter_blend * smoothstep(0.3, 0.7, corner_tightness)
				var yaw_right := -angular_velocity.dot(up_dir)
				var along := bend * speed_mps + atan2(lateral_speed, maxf(forward_speed, 3.0)) * 4.0
				angular_velocity -= up_dir * ((along - yaw_right) * minf(delta * 6.0, 1.0) * _gutter_blend * smoothstep(0.3, 0.7, corner_tightness))
	rail_accel = lerpf(rail_accel, rail_goal, clampf(delta * 8.0, 0.0, 1.0))
	apply_central_force(road_right * (rail_accel * vehicle_spec.mass_kg))
	_gutter_blend = lerpf(_gutter_blend, target_gutter, clampf(delta * 9.0, 0.0, 1.0))
	is_gutter_hooked = hooks_drain and _gutter_blend > 0.35 and corner_tightness > 0.4
	# Grates under the wheels of a fast car take grip away; in a hairpin the lip of the drain does the work.
	surface_mult *= 1.0 - GUTTER_FAST_GRIP_LOSS * _gutter_blend * (1.0 - corner_tightness)

	road_slope = track_query.sample_slope_at(track_progress_m) if track_query != null else 0.0

	# Drivetrain step
	var dt_out := drivetrain.step(vehicle_spec, forward_speed, throttle_input, delta, SLIDE_WHEELSPIN * rear_slide * throttle_input * (1.0 - vehicle_spec.front_torque_ratio))
	var front_torque_ratio: float = float(dt_out["front_ratio"])
	var total_drive_force: float = float(dt_out["total_drive_force_n"]) * tires.get_drive_wear_mult(front_torque_ratio)
	if reversing:
		total_drive_force *= -0.5
	elif throttle_input > 0.05:
		full_drive_n = lerpf(full_drive_n, total_drive_force / throttle_input, clampf(delta * 15.0, 0.0, 1.0))

	# Tuned compliant suspension so all 4 wheels stay planted across trimesh seams
	var spring_k := vehicle_spec.mass_kg * GRAVITY * 1.85
	var damper_c := sqrt(spring_k * vehicle_spec.mass_kg) * 0.42
	var brake_fade_mult := tires.get_brake_fade_multiplier()
	var com_world := global_position + global_transform.basis * center_of_mass

	var brake_capacity_n := vehicle_spec.max_brake_force_n * brake_fade_mult

	# How much weight sits on each axle, and how it leans on the outer tires.
	var weight_n := vehicle_spec.mass_kg * GRAVITY + speed_mps * speed_mps * DOWNFORCE
	var rubber := tires.get_tire_grip_multiplier() * surface_mult
	var front_load := weight_n * SimcadeTireModel.get_axle_share(vehicle_spec, true, _tire_push_g)
	var rear_load := weight_n - front_load
	var front_rolled := SimcadeTireModel._get_rolled(vehicle_spec, true, front_load, _tire_side_g) * signf(_tire_side_g)
	var rear_rolled := SimcadeTireModel._get_rolled(vehicle_spec, false, rear_load, _tire_side_g) * signf(_tire_side_g)
	var to_front := vehicle_spec.wheelbase_m * (1.0 - vehicle_spec.front_weight)  # from the centre of mass
	var to_rear := vehicle_spec.wheelbase_m * vehicle_spec.front_weight

	var grounded_count := 0
	var avg_slip_norm := 0.0
	var front_slip := 0.0
	var rear_slip := 0.0
	var peak_use := 0.0
	var room := 1.0
	var pushed_n := 0.0
	var front_sliding := 0.0
	var rear_sliding := 0.0
	var grips := Vector2.ZERO
	var side_total := 0.0
	var braked_n := 0.0
	var front_work_n := 0.0
	var rear_work_n := 0.0
	var push_total := 0.0
	rear_side_n = 0.0
	rear_side_most_n = 0.0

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
		var wheel_local_pos := Vector3(-TRACK_WIDTH_HALF if (i % 2 == 0) else TRACK_WIDTH_HALF, 0.0, -to_front if is_front else to_rear)
		var planar_offset := global_transform.basis * wheel_local_pos
		var patch_vel := linear_velocity + angular_velocity.cross(planar_offset)
		var v_long := patch_vel.dot(wheel_fwd)
		var v_lat := patch_vel.dot(wheel_right)

		# Cornering to the right (side > 0) leans the car on its left wheels.
		var lean := (front_rolled if is_front else rear_rolled) * (1.0 if i % 2 == 0 else -1.0)
		var load_n := maxf((front_load if is_front else rear_load) * 0.5 + lean, 0.0)
		var grip_n := load_n * SimcadeTireModel.get_mu(load_n, vehicle_spec.front_tire_load_n if is_front else vehicle_spec.rear_tire_load_n)
		# Limited slip and a feeling foot on the brake: the wheel that carries more gets more of the force. (Shared out
		# evenly, the light inside wheel spins or locks and takes the axle's cornering grip with it.)
		var other_n := maxf((front_load if is_front else rear_load) * 0.5 - lean, 0.0)
		var other_grip := other_n * SimcadeTireModel.get_mu(other_n, vehicle_spec.front_tire_load_n if is_front else vehicle_spec.rear_tire_load_n)
		var wheel_share := grip_n / maxf(grip_n + other_grip, 1.0)
		grip_n = maxf(grip_n * rubber * (tires.get_front_wear_grip() if is_front else tires.get_rear_wear_grip()), 1.0)
		var axle_drive := total_drive_force * (front_torque_ratio if is_front else (1.0 - front_torque_ratio)) * wheel_share
		var axle_brake_share := (vehicle_spec.brake_bias_front if is_front else (1.0 - vehicle_spec.brake_bias_front)) * wheel_share
		var brake_force := 0.0
		if brake_input > 0.01 and absf(v_long) > 0.35:
			brake_force = -signf(v_long) * brake_capacity_n * brake_input * axle_brake_share
		if handbrake_input and not is_front and absf(v_long) > 0.5:
			brake_force = -signf(v_long) * HANDBRAKE_N * wheel_share  # locks them: nothing left to hold the tail

		var slip := atan2(v_lat, maxf(absf(v_long), 3.0)) / SimcadeTireModel.PEAK_SLIP_RAD
		var asked := axle_drive + brake_force
		var force := SimcadeTireModel.get_force(grip_n, asked, slip)
		var long_force := force.x
		var lat_force := force.y
		if is_front:
			grips.x += grip_n
			front_sliding += SimcadeTireModel.get_slide_amount(slip) * 0.5
		else:
			grips.y += grip_n
			rear_sliding += SimcadeTireModel.get_slide_amount(slip) * 0.5
			rear_side_n += lat_force
			rear_side_most_n += grip_n * absf(SimcadeTireModel.get_side_share(slip))
		if axle_drive > 0.0 and throttle_input > 0.05:
			# How far the pedal may go before the driven wheels lose the corner.
			var free := 1.0 - pow(minf(absf(SimcadeTireModel.get_side_share(slip)), 0.98), 2.0)
			room = minf(room, grip_n * sqrt(free) * throttle_input / maxf(axle_drive, 1.0))
		pushed_n += maxf(long_force, 0.0)
		braked_n += minf(absf(brake_force), grip_n)
		if is_front:
			front_work_n += force.length()
		else:
			rear_work_n += force.length()
		side_total += (wheel_right * lat_force + wheel_fwd * long_force).dot(right_dir)
		push_total += (wheel_right * lat_force + wheel_fwd * long_force).dot(forward_dir)
		peak_use = maxf(peak_use, force.length() / grip_n)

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

	front_grip_n = maxf(grips.x, 1.0)
	rear_grip_n = maxf(grips.y, 1.0)
	var travel_angle := atan2(lateral_speed, maxf(forward_speed, 3.0))
	side_accel = lerpf(side_accel, (side_total * cos(travel_angle) - push_total * sin(travel_angle)) / vehicle_spec.mass_kg + rail_accel, clampf(delta * 20.0, 0.0, 1.0))
	var settle := clampf(delta * LOAD_TRANSFER_LAG, 0.0, 1.0)
	_tire_push_g = lerpf(_tire_push_g, push_total / weight_n, settle)
	_tire_side_g = lerpf(_tire_side_g, side_total / weight_n, settle)

	# Aerodynamic drag & mild downforce
	var drag_force := -linear_velocity * speed_mps * 0.42
	apply_central_force(drag_force)
	if slipstream > 0.0 and forward_speed > 12.0:
		apply_central_force(forward_dir * (vehicle_spec.mass_kg * SLIPSTREAM_ACCEL * slipstream * throttle_input))
	if grounded_count > 0:
		apply_central_force(-road_up * (speed_mps * speed_mps * DOWNFORCE))
		avg_slip_norm /= float(grounded_count)
	front_slide = lerpf(front_slide, front_sliding, clampf(delta * 14.0, 0.0, 1.0))  # what the driver feels
	rear_slide = lerpf(rear_slide, rear_sliding, clampf(delta * 14.0, 0.0, 1.0))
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

		# Nothing else turns the car: only its tires. Last resort against a full spin on the phone screen.
		if absf(slip_angle_deg) > SPIN_GUARD_DEG and yaw_rate * slip_angle_deg > 0.0:
			angular_velocity -= up_dir * (yaw_rate * 0.3)

	# Update tire & brake thermal model + emit HUD warnings
	tires.step_thermals(vehicle_spec, avg_slip_norm, braked_n * speed_mps, speed_mps, delta)
	tires.step_wear(front_slip, rear_slip, brake_input, throttle_input, front_torque_ratio, speed_mps, following, wear_multiplier, delta, front_work_n / (2.0 * vehicle_spec.front_tire_load_n), rear_work_n / (2.0 * vehicle_spec.rear_tire_load_n))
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


## From now on the new physics drives this car, by these notes. Until setup() is called again.
## With `ways` it is somebody who chooses among them, bend by bend, and never drives twice the same.
func become_real(notes: RoadNotes, ways: PractisedWays = null, person_id: StringName = &"") -> void:
	var person: RoadPerson = null
	if ways != null:
		person = RoadPerson.new(ways)
		person.make_plan(person_id, _get_person_rng())
	_person_id = person_id
	if not notes.shown.is_empty():
		note_driver = ReplayDriver.new(notes, track_query)
	elif not notes.slides.is_empty():
		note_driver = EyeDriver.new(notes, track_query)
	else:
		note_driver = NoteDriver.new(notes, track_query, person)
	place_on_track(note_driver.at_m, note_driver.lat_m)
	gravity_scale = 0.0
	collision_layer = 0          # its barrier is NoteDriver's, and there is nobody else on the road
	collision_mask = 0
	linear_damp = 0.0
	center_of_mass = Vector3.ZERO
	wheel_rub.resize(4)
	restart_real()


## Somebody else is on the road: from now on that weighs on them. ahead_m: how far in front on the grid.
func become_rival_of(other: TougeVehicle, ahead_m: float) -> void:
	rival = other
	nerves = RoadNerves.new(note_driver, _person_id, _get_person_rng())
	line_up_real(ahead_m)
	if other.nerves != null:
		duel = RoadDuel.new(nerves, other.nerves)
		other.duel = duel


## A race with the new physics. Everything in it follows from the seed (< 0: another race every time).
func race_really(other: TougeVehicle, mine: PractisedWays, theirs: PractisedWays, seed_value: int) -> void:
	var cars: Array[TougeVehicle] = [self, other]
	for i in range(2):
		cars[i]._person_rng = RandomNumberGenerator.new()
		if seed_value >= 0:
			cars[i]._person_rng.seed = seed_value * 31 + 1 + i
		else:
			cars[i]._person_rng.randomize()
		var ways := mine if i == 0 else theirs
		cars[i].become_real(ways.notes[0], ways, cars[i].driver_profile.driver_id)
		cars[i]._tells = true
	become_rival_of(other, RoadNerves.AHEAD_M)
	other.become_rival_of(self, 0.0)


## On the grid. side: which half of the road when they stand side by side, else 0
func line_up_real(ahead_m: float, side: int = 0) -> void:
	nerves.stand(ahead_m, side)
	_told_s = -9.0
	_told_moves = 0
	_was_on_their_own = false
	_was_broken = 0
	_faded = false
	place_on_track(note_driver.at_m, note_driver.lat_m)
	global_transform = _get_real_place()
	reset_physics_interpolation()


func _get_person_rng() -> RandomNumberGenerator:
	if _person_rng == null:
		_person_rng = RandomNumberGenerator.new()
		if WorldSim.persistence_enabled:       # tests and films always see the same drive
			_person_rng.randomize()
		else:
			_person_rng.seed = 11
	return _person_rng


func restart_real() -> void:
	if note_driver.person != null and note_driver.launched:     # another drive, other choices
		note_driver.person.make_plan(_person_id, _get_person_rng())
	note_driver.stand()
	place_on_track(note_driver.at_m, note_driver.lat_m)
	global_transform = _get_real_place()
	reset_physics_interpolation()


## Where the flat world of the new physics lies on the mountain.
func _get_real_place() -> Transform3D:
	var z := note_driver.car.z
	var place := note_driver.road.find_smooth(z[RealCar.X], z[RealCar.Y], z[RealCar.HEADING], note_driver.at_m)
	var ahead := track_query.tangent_at(place.x)
	var right := ahead.cross(Vector3.UP).normalized()
	var up := right.cross(ahead)
	var turned := Basis(right, up, -ahead).rotated(up, -place.z)
	return Transform3D(turned, track_query.smooth_point_at(place.x, place.y) + up * REAL_RIDE_M)


## The new car has worked out where it is at the end of this tick; the body gets the speed that takes it there.
func _follow_real_car(delta: float) -> void:
	var car := note_driver.car
	if not race_frozen:
		if duel != null:
			duel.advance(delta, Engine.get_physics_frames())
		elif note_driver.is_over():      # the road ends here: once more from the grid
			restart_real()
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			return
		else:
			var steps := maxi(ceili(delta / RoadDuel.TICK - 0.01), 1)       # shown at double speed
			for _step in range(steps):
				note_driver.tick(delta / steps)
	var place := _get_real_place()
	linear_velocity = (place.origin - global_position) / delta
	var turn := (place.basis * global_transform.basis.inverse()).orthonormalized().get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn
	angular_velocity = turn.get_axis() * turn.get_angle() / delta if turn.get_angle() > 1e-6 else Vector3.ZERO

	track_progress_m = note_driver.at_m
	lateral_offset_m = note_driver.lat_m
	var sample := track_query.sample_at(track_progress_m)
	current_curvature = track_query.curvature_at(track_progress_m)
	current_slope = float(sample["slope"])
	road_slope = current_slope
	current_sector = sample["sector"]
	heading_error_deg = absf(rad_to_deg(note_driver.direction_rad))
	speed_mps = car.get_speed() if not race_frozen else 0.0
	speed_kmh = speed_mps * 3.6
	forward_speed_mps = car.z[RealCar.AHEAD]
	slip_angle_deg = rad_to_deg(car.get_angle())
	is_drifting = absf(slip_angle_deg) > 11.0 and speed_kmh > 30.0
	throttle_input = car.z[RealCar.GAS]
	brake_input = car.z[RealCar.BRAKE]
	handbrake_input = car.z[RealCar.HAND_BRAKE] > 0.1
	steer_input = car.z[RealCar.STEER] / deg_to_rad(MAX_STEER_DEG)
	drivetrain.current_gear = int(car.z[RealCar.GEAR]) + 1
	drivetrain.current_rpm = car.rpm
	drivetrain._shift_cooldown = maxf(car.z[RealCar.NO_DRIVE], 0.0)
	for wheel in range(4):
		wheel_rub[wheel] = car.rub[wheel]
		_wheel_rays[wheel].force_raycast_update()

	_wall_cooldown = maxf(0.0, _wall_cooldown - delta)
	is_touching_wall = note_driver.wall_mps > 0.0
	if note_driver.wall_mps > WALL_RUB_SPEED_MPS and _wall_cooldown <= 0.0:
		wall_hits += 1
		last_wall_impact_mps = note_driver.wall_mps
		_wall_cooldown = 0.8
		if _tells and note_driver.wall_mps > 2.0:
			_say(&"wall_hit", "MOVE_WALL_HIT", car.z[RealCar.TIME], 1.0)
	if nerves != null:
		_tell_race()
	_update_visuals(delta, forward_speed_mps, 0.0)
	_show_real_body(delta)


## What the race around it wants to know about the new car: tires, brakes, nerves, and what is worth telling.
func _tell_race() -> void:
	var car := note_driver.car
	pressure = nerves.level
	if car.wears():
		tires.front_wear = clampf((1.0 - (car.tire_left(0) + car.tire_left(1)) / 2.0) / RealCar.WEARS_MOST, 0.0, 1.0)
		tires.rear_wear = clampf((1.0 - (car.tire_left(2) + car.tire_left(3)) / 2.0) / RealCar.WEARS_MOST, 0.0, 1.0)
		tires.brake_temp = clampf((car.z[RealCar.DISC] + car.z[RealCar.DISC + 1]) / 2.0 / HOT_DISC, 0.0, 1.0)
	if not _tells or race_frozen or note_driver.at_m >= note_driver.finish_m:
		return
	if tires.brake_temp > 0.74 and not _faded:
		_faded = true
		EventBus.thermal_warning.emit(slot_index, "WARN_BRAKE_FADE")
	var now := car.z[RealCar.TIME]
	var bend := note_driver.person.get_bend_at(note_driver.at_m)
	var lost := note_driver.is_on_their_own and not _was_on_their_own
	_was_on_their_own = note_driver.is_on_their_own
	if nerves.breaks_at.size() > _was_broken and lost:
		_was_broken = nerves.breaks_at.size()
		_say(&"cracked", "MOVE_CRACKED", now, 0.0)
	elif lost and bend != null and bend.late_m > 1.5:
		_say(&"understeer", "MOVE_UNDERSTEER", now, 2.0)
	if nerves.fight == null or nerves.fight.moves == _told_moves:
		return
	_told_moves = nerves.fight.moves
	match nerves.fight.why:
		"attacks", "the other side", "beside":
			if nerves.fight.is_inside():
				_say(&"inside_pass", "MOVE_INSIDE_PASS", now, TELLS_EVERY_S)
			else:
				_say(&"outside_pass", "MOVE_OUTSIDE_PASS", now, TELLS_EVERY_S)
		"shuts the door":
			_say(&"blocking", "MOVE_BLOCKING", now, TELLS_EVERY_S)


func _say(id: StringName, key: String, now: float, every_s: float) -> void:
	if now >= _told_s + every_s:
		_told_s = now
		EventBus.maneuver_triggered.emit(slot_index, id, key)


## How this one drives right now, for the card in the race.
func get_style_key() -> String:
	var words := nerves.fight.get_words(rival.nerves) if nerves != null and nerves.fight != null and rival.nerves != null else ""
	if words != "":
		return words
	var bend := note_driver.person.get_bend_at(note_driver.at_m) if note_driver.person != null else null
	return STYLE_OF_WAY[note_driver.person.known.names[bend.way]] if bend != null else "STYLE_GRIP"


## Every wheel turns as fast as it really does and stays on the road while the body nods and leans above it.
func _show_real_body(delta: float) -> void:
	var z := note_driver.car.z
	var nod := -z[RealCar.NOSE]
	var lean := z[RealCar.LEAN]
	_visual_chassis.rotation = Vector3(nod, 0.0, lean)
	for i in range(_wheel_pivots.size()):
		var pivot := _wheel_pivots[i]
		pivot.position.y = WHEEL_RADIUS - REAL_RIDE_M - pivot.position.x * lean + pivot.position.z * nod
		_real_spin[i] = fposmod(_real_spin[i] + z[RealCar.WHEEL + i] / WHEEL_RADIUS * delta, TAU)
		_wheel_spinners[i].rotation.x = -_real_spin[i]
	for i in range(_smoke_particles.size()):      # rubber that slides for good smokes, each side for itself
		_smoke_particles[i].emitting = speed_mps > 2.0 and note_driver.car.rub[2 + i] > REAL_SMOKE_RUB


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

	if _flame != null:
		_flame.visible = throttle_input < 0.15 and speed_mps > 8.0 and fmod(_sim_time, 0.13) < 0.045  # bang, bang, bang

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

	var lamp := MountainScenery.get_lamp_light(track_query, track_progress_m, lateral_offset_m)
	for paint in _paints:
		paint.set_shader_parameter("lamp", lamp)

	if _headlight_rig != null:
		_headlight_rig.visible = headlights_on

	if _spark_particles != null:
		_spark_particles.emitting = is_touching_wall and speed_kmh > 20.0
		if is_touching_wall:
			_spark_particles.position = Vector3(BODY_HALF_WIDTH * signf(lateral_offset_m), 0.35, 1.2)

	var emit_smoke := (is_drifting or on_four_wheels or (handbrake_input and speed_kmh > 22.0) or is_gutter_hooked)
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
