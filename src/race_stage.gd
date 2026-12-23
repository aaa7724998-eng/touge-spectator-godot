class_name RaceStage
extends Node3D

var track_builder: TougeTrackBuilder = null
var track_query: TrackQueryService = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var brain_a: AIDriverBrain = null
var brain_b: AIDriverBrain = null
var rule_controller: RaceRuleController = null
var broadcast_director: BroadcastDirector = null
var hud: SpectatorHUD = null
var active_camera: Camera3D = null
var moon_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null

var _current_driver_a: DriverProfile
var _current_driver_b: DriverProfile
var _current_rule: RaceRule


func _ready() -> void:
	_setup_environment()
	_setup_track()
	_setup_entities()
	_start_default_match()


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.035, 0.085)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.24, 0.40)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 1.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.14)
	env.fog_density = 0.0042
	world_env.environment = env
	add_child(world_env)

	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	moon_light.light_color = Color(0.68, 0.78, 1.0)
	moon_light.light_energy = 1.35
	moon_light.shadow_enabled = true
	moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon_light.directional_shadow_max_distance = 120.0
	add_child(moon_light)


func _setup_track() -> void:
	track_builder = TougeTrackBuilder.new()
	track_builder.name = "TrackRoot"
	add_child(track_builder)
	track_query = track_builder.build_track(WorldSim.track_data)


func _setup_entities() -> void:
	active_camera = Camera3D.new()
	active_camera.name = "ActiveCamera"
	active_camera.far = 650.0
	active_camera.fov = 64.0
	active_camera.current = true
	add_child(active_camera)

	vehicle_a = TougeVehicle.new()
	vehicle_a.name = "TougeVehicle_A"
	add_child(vehicle_a)

	vehicle_b = TougeVehicle.new()
	vehicle_b.name = "TougeVehicle_B"
	add_child(vehicle_b)

	brain_a = AIDriverBrain.new()
	brain_a.name = "AIDriverBrain_A"
	add_child(brain_a)

	brain_b = AIDriverBrain.new()
	brain_b.name = "AIDriverBrain_B"
	add_child(brain_b)

	rule_controller = RaceRuleController.new()
	rule_controller.name = "RaceRuleController"
	add_child(rule_controller)

	broadcast_director = BroadcastDirector.new()
	broadcast_director.name = "BroadcastDirector"
	add_child(broadcast_director)

	hud = SpectatorHUD.new()
	hud.name = "SpectatorHUD"
	hud.rematch_pressed.connect(_on_rematch)
	hud.custom_race_requested.connect(start_race)
	add_child(hud)


func _start_default_match() -> void:
	if WorldSim.drivers.size() >= 2 and not WorldSim.rules.is_empty():
		start_race(WorldSim.drivers[0], WorldSim.drivers[1], WorldSim.rules[0])


func start_race(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule) -> void:
	SimClock.reset_immediate()
	_current_driver_a = driver_a
	_current_driver_b = driver_b
	_current_rule = rule

	var spec_a := WorldSim.get_vehicle_by_id(driver_a.default_vehicle_id)
	var spec_b := WorldSim.get_vehicle_by_id(driver_b.default_vehicle_id)

	vehicle_a.setup(0, driver_a, spec_a, track_query, rule.tire_and_brake_wear_mult)
	vehicle_b.setup(1, driver_b, spec_b, track_query, rule.tire_and_brake_wear_mult)

	brain_a.setup(vehicle_a, vehicle_b, driver_a, track_query)
	brain_b.setup(vehicle_b, vehicle_a, driver_b, track_query)

	var all_smoke: Array[GPUParticles3D] = []
	all_smoke.append_array(vehicle_a.get_smoke_particles())
	all_smoke.append_array(vehicle_b.get_smoke_particles())
	ThermalGovernor.register_stage_targets(moon_light, world_env, all_smoke)

	broadcast_director.setup(active_camera, vehicle_a, vehicle_b, track_builder, track_query)
	rule_controller.start_match(rule, track_query, vehicle_a, vehicle_b)
	hud.bind_race(rule_controller, broadcast_director, vehicle_a, vehicle_b, brain_a, brain_b)
	EventBus.race_started.emit(rule, WorldSim.track_data, driver_a, driver_b)


func _on_rematch() -> void:
	if _current_driver_a != null and _current_driver_b != null and _current_rule != null:
		start_race(_current_driver_a, _current_driver_b, _current_rule)
