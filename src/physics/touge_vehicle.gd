class_name TougeVehicle
extends RigidBody3D

## A car as the game sees it. How it drives is worked out by a NoteDriver / EyeDriver / RaceDriver and its RealCar in a flat world of their own; this lays the
## result on the mountain, shows it, and tells cameras, sound, rules and HUD about it. Without a driver it is parked.

# What hands and feet do right now
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0          # -1.0 left .. +1.0 right
var handbrake_input: bool = false
var headlights_on: bool = true
var race_frozen: bool = false
var is_gamble_active: bool = false
var pressure: float = 0.0                  # 0..1, nerves (for the HUD)

# Assigned configuration
var slot_index: int = 0
var driver_profile: DriverProfile
var vehicle_spec: VehicleSpec
var track_query: TrackQueryService

const WHEEL_BASE_HALF: float = 1.25
const TRACK_WIDTH_HALF: float = 0.80
const WHEEL_RADIUS: float = 0.31
const MAX_STEER_DEG: float = 32.0
const WORN_WARNING: float = 0.75
const HOT_DISC: float = 600.0          # degrees: full bar
const TELLS_EVERY_S: float = 5.0       # of one driver the spectators hear about a move no more often than this
const BODY_HALF_WIDTH: float = 0.82
const REAL_RIDE_M: float = 0.515       # from the road to the origin of the body
const REAL_SMOKE_RUB: float = 1.6      # 1 = all static friction is used
const WALL_RUB_SPEED_MPS: float = 1.4  # outward speed up to which it is only a scrape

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

# Live telemetry state
var speed_mps: float = 0.0
var speed_kmh: float = 0.0
var slip_angle_deg: float = 0.0
var heading_error_deg: float = 0.0
var is_drifting: bool = false
var is_gutter_hooked: bool = false
var gear: int = 1
var rpm: float = 1000.0
var boost: float = 0.0              # 0..1, how awake the turbo is
var is_shifting: bool = false
var front_wear: float = 0.0         # 0 = new rubber, 1 = gone
var rear_wear: float = 0.0
var brake_temp: float = 0.0         # 0..1
var track_progress_m: float = 0.0
var lateral_offset_m: float = 0.0
var current_curvature: float = 0.0
var current_slope: float = 0.0
var current_sector: TrackSector = null
var _current_trails: Array[Node3D] = []
var _flame: MeshInstance3D = null
var brake_lamps_on: bool = false
var _worn_warned: Array[bool] = [false, false]
var wall_hits: int = 0
var last_wall_impact_mps: float = 0.0
var is_touching_wall: bool = false
var _wall_cooldown: float = 0.0
var _sim_time: float = 0.0
var _spark_particles: GPUParticles3D = null
var racer: RaceDriver = null               # in a race: note_driver, with everything about the other car
var rival: TougeVehicle = null
var duel: RoadDuel = null                  # both of them, driven together
var _tells: bool = false                   # in a race the spectators are told what happens
var _told_s: float = -9.0
var _told_moves: int = 0
var _was_on_their_own: bool = false
var _was_broken: int = 0
var _was_dark: bool = false
var _faded: bool = false
var note_driver: NoteDriver = null          # who drives; null = parked
var _real_spin: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_rub: PackedFloat32Array = PackedFloat32Array()   # for CarSenses: how hard every contact patch works


func setup(slot: int, driver: DriverProfile, spec: VehicleSpec, query: TrackQueryService) -> void:
	slot_index = slot
	driver_profile = driver
	vehicle_spec = spec
	track_query = query

	note_driver = null
	racer = null
	rival = null
	duel = null
	_tells = false
	wheel_rub = PackedFloat32Array()
	gravity_scale = 0.0
	collision_layer = 0          # barriers and the other car are RealCar's and RoadDuel's
	collision_mask = 0
	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE  # or the engine quietly adds its own 0.1
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false
	_build_collider_and_rays()
	_build_visuals()
	is_gamble_active = false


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
		ray.target_position = Vector3(0.0, -0.87, 0.0)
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
	var ahead := track_query.tangent_at(dist_m)
	var right := ahead.cross(Vector3.UP).normalized()
	var up := right.cross(ahead)
	global_transform = Transform3D(Basis(right, up, -ahead), track_query.smooth_point_at(dist_m, lat_offset_m) + up * REAL_RIDE_M)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	track_progress_m = dist_m
	lateral_offset_m = lat_offset_m
	gear = 1
	rpm = vehicle_spec.idle_rpm
	boost = 0.0
	is_shifting = false
	front_wear = 0.0
	rear_wear = 0.0
	brake_temp = 0.0
	_worn_warned = [false, false]
	slip_angle_deg = 0.0
	heading_error_deg = 0.0
	speed_mps = 0.0
	speed_kmh = 0.0
	is_drifting = false
	is_gutter_hooked = false
	is_gamble_active = false
	pressure = 0.0
	wall_hits = 0
	last_wall_impact_mps = 0.0
	is_touching_wall = false
	_wall_cooldown = 0.0
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake_input = false
	for i in range(_wheel_pivots.size()):
		_wheel_pivots[i].position.y = WHEEL_RADIUS - REAL_RIDE_M
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if vehicle_spec == null or track_query == null:
		return
	_sim_time += delta
	if note_driver != null:
		_follow_real_car(delta)
	else:
		_update_visuals()


## The test drive: from now on this car is driven by these notes. Until setup() is called again.
func become_real(notes: RoadNotes) -> void:
	if not notes.shown.is_empty():
		_take_wheel(ReplayDriver.new(notes, track_query))
	elif not notes.slides.is_empty():
		_take_wheel(EyeDriver.new(notes, track_query))
	else:
		_take_wheel(NoteDriver.new(notes, track_query))


func _take_wheel(driver: NoteDriver) -> void:
	note_driver = driver
	place_on_track(note_driver.at_m, note_driver.lat_m)
	wheel_rub.resize(4)
	restart_real()


## A race: each of the two drives by what they have learned about this road. Everything in it follows from the seed (< 0: another race every time).
func race_really(others: TougeVehicle, skill: RoadSkill, seed_value: int) -> void:
	var cars: Array[TougeVehicle] = [self, others]
	for i in range(2):
		var rng := RandomNumberGenerator.new()
		if seed_value >= 0:
			rng.seed = seed_value * 31 + 1 + i
		else:
			rng.randomize()
		var car := cars[i]
		car.racer = RaceDriver.new(car.driver_profile, load("res://resources/cars/%s.tres" % car.vehicle_spec.vehicle_id) as CarNumbers, skill, car.track_query, rng)
		car._take_wheel(car.racer)
		car.rival = cars[1 - i]
		car._tells = true
	duel = RoadDuel.new(racer, others.racer)
	others.duel = duel


## On the grid. side: which half of the road when they stand side by side, else 0
func line_up_real(ahead_m: float, side: int = 0) -> void:
	racer.line_up(ahead_m, side)
	_told_s = -9.0
	_told_moves = 0
	_was_on_their_own = false
	_was_broken = 0
	_was_dark = false
	headlights_on = true
	_faded = false
	place_on_track(note_driver.at_m, note_driver.lat_m)
	global_transform = _get_real_place()
	reset_physics_interpolation()


func restart_real() -> void:
	note_driver.stand()
	place_on_track(note_driver.at_m, note_driver.lat_m)
	global_transform = _get_real_place()
	reset_physics_interpolation()


## Where the flat world of the driver lies on the mountain.
func _get_real_place() -> Transform3D:
	var z := note_driver.car.z
	var place := note_driver.road.find_smooth(z[RealCar.X], z[RealCar.Y], z[RealCar.HEADING], note_driver.at_m)
	var ahead := track_query.tangent_at(place.x)
	var right := ahead.cross(Vector3.UP).normalized()
	var up := right.cross(ahead)
	var turned := Basis(right, up, -ahead).rotated(up, -place.z)
	return Transform3D(turned, track_query.smooth_point_at(place.x, place.y) + up * REAL_RIDE_M)


## The driver has worked out where it is at the end of this tick; the body gets the speed that takes it there.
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
	current_sector = sample["sector"]
	heading_error_deg = absf(rad_to_deg(note_driver.direction_rad))
	speed_mps = car.get_speed() if not race_frozen else 0.0
	speed_kmh = speed_mps * 3.6
	slip_angle_deg = rad_to_deg(car.get_angle())
	is_drifting = absf(slip_angle_deg) > 11.0 and speed_kmh > 30.0
	throttle_input = car.z[RealCar.GAS]
	brake_input = car.z[RealCar.BRAKE]
	handbrake_input = car.z[RealCar.HAND_BRAKE] > 0.1
	steer_input = car.z[RealCar.STEER] / deg_to_rad(MAX_STEER_DEG)
	gear = int(car.z[RealCar.GEAR]) + 1
	rpm = car.rpm
	boost = car.z[RealCar.BOOST]
	is_shifting = car.z[RealCar.NO_DRIVE] > 0.10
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
	if racer != null:
		_tell_race()
	_update_visuals()
	_show_real_body(delta)


## What the race around it wants to know: tires, brakes, nerves, and what is worth telling.
func _tell_race() -> void:
	var car := note_driver.car
	pressure = racer.level
	headlights_on = not racer.is_dark
	if racer.is_hooked and not is_gutter_hooked and _tells:
		_say(&"gutter_hook", "MOVE_GUTTER_HOOK", car.z[RealCar.TIME], TELLS_EVERY_S)
	is_gutter_hooked = racer.is_hooked
	if racer.is_dark and not _was_dark:
		_say(&"blind_attack", "MOVE_BLIND_ATTACK", car.z[RealCar.TIME], 0.0)
	_was_dark = racer.is_dark
	if racer.is_gambling and not is_gamble_active:
		_say(&"final_gamble", "MOVE_FINAL_GAMBLE", car.z[RealCar.TIME], 0.0)
	is_gamble_active = racer.is_gambling
	if car.wears():
		front_wear = clampf((1.0 - (car.tire_left(0) + car.tire_left(1)) / 2.0) / RealCar.WEARS_MOST, 0.0, 1.0)
		rear_wear = clampf((1.0 - (car.tire_left(2) + car.tire_left(3)) / 2.0) / RealCar.WEARS_MOST, 0.0, 1.0)
		brake_temp = clampf((car.z[RealCar.DISC] + car.z[RealCar.DISC + 1]) / 2.0 / HOT_DISC, 0.0, 1.0)
	if not _tells or race_frozen or note_driver.at_m >= note_driver.finish_m:
		return
	if brake_temp > 0.74 and not _faded:
		_faded = true
		EventBus.thermal_warning.emit(slot_index, "WARN_BRAKE_FADE")
	_warn_worn(0, front_wear, "WARN_FRONT_WORN")
	_warn_worn(1, rear_wear, "WARN_REAR_WORN")
	var now := car.z[RealCar.TIME]
	var lost := note_driver.is_on_their_own and not _was_on_their_own
	_was_on_their_own = note_driver.is_on_their_own
	if racer.broken > _was_broken and lost:
		_was_broken = racer.broken
		_say(&"cracked", "MOVE_CRACKED", now, 0.0)
	elif lost and racer.late_m > 1.5:
		_say(&"understeer", "MOVE_UNDERSTEER", now, 2.0)
	if racer.moves == _told_moves:
		return
	_told_moves = racer.moves
	match racer.why:
		"attacks", "the other side", "beside":
			if racer.is_inside():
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
	if racer == null:
		return "STYLE_GRIP"
	var words := racer.get_words()
	if words != "":
		return words
	return "STYLE_FOUR_WHEEL" if racer.is_sliding() else "STYLE_GRIP"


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
	var shown := racer as ShowDriver
	for i in range(_smoke_particles.size()):      # rubber that slides for good smokes, each side for itself
		_smoke_particles[i].emitting = speed_mps > 2.0 and note_driver.car.rub[2 + i] > (REAL_SMOKE_RUB if shown == null else ShowDriver.SMOKES_FROM)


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


func _update_visuals() -> void:
	if _visual_chassis == null:
		return
	if _flame != null:
		_flame.visible = throttle_input < 0.15 and speed_mps > 8.0 and fmod(_sim_time, 0.13) < 0.045  # bang, bang, bang

	for i in range(mini(_wheel_pivots.size(), 2)):
		_wheel_pivots[i].rotation.y = -steer_input * deg_to_rad(MAX_STEER_DEG)

	if _brake_mat != null:
		_brake_mat.set_shader_parameter("heat", brake_temp)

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


func get_telemetry() -> Dictionary:
	return {
		"slot": slot_index,
		"speed_kmh": speed_kmh,
		"rpm": rpm,
		"redline_rpm": vehicle_spec.redline_rpm if vehicle_spec != null else 8000.0,
		"gear": gear,
		"slip_angle_deg": slip_angle_deg,
		"brake_temp": brake_temp,
		"front_wear": front_wear,
		"rear_wear": rear_wear,
		"headlights_on": headlights_on,
	}
