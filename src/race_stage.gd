class_name RaceStage
extends Node3D

## One car on the same road, driven in different ways: notes, name of the button, car. The owner keeps them all.
const TEST_DRIVES: Array[Array] = [
	["res://resources/notes/irohazaka_dh_ae86.tres", "TEST_DRIVE_WAY_GRIP", "AE86"],
	["res://resources/notes/irohazaka_dh_ae86_way_fast.tres", "TEST_DRIVE_WAY_DRIFT", "AE86"],
	["res://resources/notes/irohazaka_dh_ae86_way_hold.tres", "TEST_DRIVE_WAY_HOLD", "AE86"],
	["res://resources/notes/irohazaka_dh_ae86_way_four.tres", "TEST_DRIVE_WAY_FOUR", "AE86"],
	["res://resources/notes/irohazaka_dh_ae86_ways.tres", "TEST_DRIVE_WAY_FUJIWARA", "AE86", &"fujiwara"],
	["res://resources/notes/irohazaka_dh_r32.tres", "TEST_DRIVE_WAY_GRIP", "GT-R"],
	["res://resources/notes/irohazaka_dh_r32_way_power.tres", "TEST_DRIVE_WAY_POWER", "GT-R"],
	["res://resources/notes/irohazaka_dh_r32_ways.tres", "TEST_DRIVE_WAY_NAKAZATO", "GT-R", &"nakazato"],
	# two of them: who is in front, and behind them
	["res://resources/notes/irohazaka_dh_ae86_ways.tres", "TEST_DRIVE_WAY_N_CHASES_F", "TEST_DRIVE_BOTH", &"fujiwara", "res://resources/notes/irohazaka_dh_r32_ways.tres", &"nakazato"],
	["res://resources/notes/irohazaka_dh_r32_ways.tres", "TEST_DRIVE_WAY_F_CHASES_N", "TEST_DRIVE_BOTH", &"nakazato", "res://resources/notes/irohazaka_dh_ae86_ways.tres", &"fujiwara"],
	# no notes: a line and a way to drive (EyeDriver)
	["res://resources/notes/irohazaka_dh_ae86_eye_four.tres", "TEST_DRIVE_WAY_EYE_FOUR", "TEST_DRIVE_BY_EYE"],
	# the fastest four-wheel drift there is, by mathematics: as it was reckoned out, and really driven
	["res://resources/notes/irohazaka_dh_ae86_limit_shown.tres", "TEST_DRIVE_WAY_LIMIT_SHOWN", "TEST_DRIVE_LIMIT"],
	["res://resources/notes/irohazaka_dh_ae86_limit_real.tres", "TEST_DRIVE_WAY_LIMIT_DRIVEN", "TEST_DRIVE_LIMIT"],
]

## Races with the new physics: road, direction, who against whom with which notes. Everything else still has the old one.
const REAL_RACES: Dictionary = {
	[&"irohazaka", RaceRule.Direction.DOWNHILL]: {
		&"fujiwara": "res://resources/notes/irohazaka_dh_ae86_ways.tres",
		&"nakazato": "res://resources/notes/irohazaka_dh_r32_ways.tres",
	},
}

var track_builder: TougeTrackBuilder = null
var track_query: TrackQueryService = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var brain_a: AIDriverBrain = null
var brain_b: AIDriverBrain = null
var rule_controller: RaceRuleController = null
var stats_tracker: RaceStatsTracker = null
var broadcast_director: BroadcastDirector = null
var effects: RaceEffects = null
var hud: SpectatorHUD = null
var test_hud: TestDriveHud = null
var game_flow: GameFlowController = null
var _test_way: int = 0
var active_camera: Camera3D = null
var moon_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var _sky_mat: ShaderMaterial = null

var _current_driver_a: DriverProfile
var _current_driver_b: DriverProfile
var _current_rule: RaceRule
var _built_tracks: Dictionary = {}  # track_id -> TougeTrackBuilder


func _ready() -> void:
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_PORTRAIT)
	_setup_environment()
	_setup_track()
	_setup_entities()
	_stage_default_showcase()


func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/night_sky.gdshader")
	env.sky.sky_material = _sky_mat
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED   # the paint mirrors a sky of its own
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.29, 0.48)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 1.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.075, 0.105, 0.21)
	env.fog_density = 0.0030
	env.fog_sky_affect = 0.0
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
	_sky_mat.set_shader_parameter("moon_dir", moon_light.basis.z)


func _setup_track() -> void:
	use_track(WorldSim.track_data)


## Swaps the mountain. Roads already built are kept, so coming back to one is instant.
func use_track(track: TougeTrackData) -> void:
	if track == null or (track_builder != null and track_builder.track_data == track):
		return
	if track_builder != null:
		remove_child(track_builder)
	WorldSim.track_data = track
	MountainScenery.dress_sky(_sky_mat, track.track_id)
	track_builder = _built_tracks.get(track.track_id)
	if track_builder == null:
		track_builder = TougeTrackBuilder.new()
		track_builder.name = "TrackRoot"
		add_child(track_builder)
		track_builder.build_track(track)
		_built_tracks[track.track_id] = track_builder
	else:
		add_child(track_builder)
	track_query = track_builder.query_service
	if rule_controller != null:
		rule_controller.track_query = track_query


func _exit_tree() -> void:
	for builder: TougeTrackBuilder in _built_tracks.values():
		if not builder.is_inside_tree():
			builder.queue_free()


func _setup_entities() -> void:
	active_camera = Camera3D.new()
	active_camera.name = "ActiveCamera"
	active_camera.far = 1500.0
	active_camera.keep_aspect = Camera3D.KEEP_WIDTH
	active_camera.fov = 52.0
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

	stats_tracker = RaceStatsTracker.new()
	stats_tracker.name = "RaceStatsTracker"
	add_child(stats_tracker)

	broadcast_director = BroadcastDirector.new()
	broadcast_director.name = "BroadcastDirector"
	add_child(broadcast_director)

	effects = RaceEffects.new()
	add_child(effects)

	hud = SpectatorHUD.new()
	hud.name = "SpectatorHUD"
	hud.back_to_hub_pressed.connect(_on_back_to_hub)
	hud.challenge_watch_requested.connect(func(ch):
		open_matchup_flow(ch["driver_a"], ch["driver_b"], ch["rule"], str(ch.get("reason_key", "RIVALRY_REASON_REVENGE")))
	)
	hud.rematch_pressed.connect(_on_rematch)
	hud.custom_race_requested.connect(start_race)
	add_child(hud)

	game_flow = GameFlowController.new()
	game_flow.name = "GameFlowController"
	game_flow.matchup_staged.connect(stage_matchup_preview)
	game_flow.start_live_race_requested.connect(start_race)
	game_flow.rematch_requested.connect(_on_rematch)
	game_flow.back_to_hub_requested.connect(_on_back_to_hub)
	add_child(game_flow)

	game_flow.test_drive_requested.connect(func() -> void: _drive_way(_test_way))

	test_hud = TestDriveHud.new()
	test_hud.name = "TestDriveHud"
	test_hud.again_pressed.connect(func() -> void: _drive_way(_test_way))
	test_hud.way_pressed.connect(_drive_way)
	test_hud.back_pressed.connect(_on_back_to_hub)
	add_child(test_hud)

	EventBus.race_finished.connect(_on_race_finished)


func _stage_default_showcase() -> void:
	if WorldSim.drivers.size() >= 2 and not WorldSim.rules.is_empty():
		stage_matchup_preview(WorldSim.drivers[0], WorldSim.drivers[1], WorldSim.rules[0])
	hud.set_hud_active(false)
	Jukebox.play(Jukebox.MENU)
	game_flow.open_hub()


func stage_matchup_preview(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule) -> void:
	# A match left mid-way must not keep running (and scoring) behind the menus.
	rule_controller.abort_match()
	_leave_test_drive()
	SimClock.reset_immediate()
	_current_driver_a = driver_a
	_current_driver_b = driver_b
	_current_rule = rule
	use_track(rule.track)

	var spec_a := WorldSim.get_vehicle_by_id(driver_a.default_vehicle_id).for_road(WorldSim.track_data.track_id, rule.direction)
	var spec_b := WorldSim.get_vehicle_by_id(driver_b.default_vehicle_id).for_road(WorldSim.track_data.track_id, rule.direction)
	track_query.set_direction(rule.direction)

	vehicle_a.setup(0, driver_a, spec_a, track_query, rule.tire_and_brake_wear_mult * WorldSim.track_data.tire_wear_mult)
	vehicle_b.setup(1, driver_b, spec_b, track_query, rule.tire_and_brake_wear_mult * WorldSim.track_data.tire_wear_mult)
	vehicle_a.place_on_track(28.0, -1.95)
	vehicle_b.place_on_track(28.0, 1.95)
	vehicle_a.race_frozen = true
	vehicle_b.race_frozen = true

	var all_smoke: Array[GPUParticles3D] = []
	all_smoke.append_array(vehicle_a.get_smoke_particles())
	all_smoke.append_array(vehicle_b.get_smoke_particles())
	ThermalGovernor.register_stage_targets(moon_light, world_env, all_smoke)

	broadcast_director.setup(active_camera, vehicle_a, vehicle_b, track_builder, track_query)
	broadcast_director.set_showcase_mode(true)
	effects.setup(vehicle_a, vehicle_b, active_camera, WorldSim.track_data.track_id)
	effects.set_running(false)


func open_matchup_flow(
	driver_a: DriverProfile,
	driver_b: DriverProfile,
	rule: RaceRule,
	reason_key: String = "RIVALRY_REASON_REVENGE"
) -> void:
	hud.set_hud_active(false)
	game_flow.open_vs_cutin(driver_a, driver_b, rule, reason_key)


func start_race(
	driver_a: DriverProfile,
	driver_b: DriverProfile,
	rule: RaceRule,
	seed_value: int = -1,
	allow_final_gamble: bool = true
) -> void:
	_leave_test_drive()
	SimClock.reset_immediate()
	_current_driver_a = driver_a
	_current_driver_b = driver_b
	_current_rule = rule
	use_track(rule.track)

	var spec_a := WorldSim.get_vehicle_by_id(driver_a.default_vehicle_id).for_road(WorldSim.track_data.track_id, rule.direction)
	var spec_b := WorldSim.get_vehicle_by_id(driver_b.default_vehicle_id).for_road(WorldSim.track_data.track_id, rule.direction)
	track_query.set_direction(rule.direction)  # before the brains: drivers adapt their style to it
	track_query.clear_own_lines()

	vehicle_a.setup(0, driver_a, spec_a, track_query, rule.tire_and_brake_wear_mult * WorldSim.track_data.tire_wear_mult)
	vehicle_b.setup(1, driver_b, spec_b, track_query, rule.tire_and_brake_wear_mult * WorldSim.track_data.tire_wear_mult)

	var seed_a := (seed_value * 31 + 1) if seed_value >= 0 else -1
	var seed_b := (seed_value * 31 + 2) if seed_value >= 0 else -1
	brain_a.setup(vehicle_a, vehicle_b, driver_a, track_query, seed_a, allow_final_gamble)
	brain_b.setup(vehicle_b, vehicle_a, driver_b, track_query, seed_b, allow_final_gamble)
	var tension := WorldSim.get_rivalry(driver_a.driver_id, driver_b.driver_id)
	var can_stalk := rule.format_type != RaceRule.FormatType.SIDE_BY_SIDE_STANDING
	brain_a.set_match_context(tension, can_stalk)
	brain_b.set_match_context(tension, can_stalk)

	var real := is_real_race(driver_a, driver_b, rule)
	if real:
		var notes: Dictionary = REAL_RACES[[rule.track.track_id, rule.direction]]
		vehicle_a.race_really(vehicle_b, load(notes[driver_a.driver_id]) as PractisedWays, load(notes[driver_b.driver_id]) as PractisedWays, seed_value)
	for brain: AIDriverBrain in [brain_a, brain_b]:
		brain.process_mode = Node.PROCESS_MODE_DISABLED if real else Node.PROCESS_MODE_INHERIT

	var all_smoke: Array[GPUParticles3D] = []
	all_smoke.append_array(vehicle_a.get_smoke_particles())
	all_smoke.append_array(vehicle_b.get_smoke_particles())
	ThermalGovernor.register_stage_targets(moon_light, world_env, all_smoke)

	broadcast_director.setup(active_camera, vehicle_a, vehicle_b, track_builder, track_query)
	broadcast_director.set_grid_intro_mode(true)
	rule_controller.start_match(rule, track_query, vehicle_a, vehicle_b)
	effects.setup(vehicle_a, vehicle_b, active_camera, WorldSim.track_data.track_id)
	effects.set_running(true)
	stats_tracker.reset_and_bind(rule_controller, vehicle_a, vehicle_b)
	hud.bind_race(rule_controller, broadcast_director, vehicle_a, vehicle_b, brain_a, brain_b)
	hud.set_hud_active(true)
	game_flow.enter_grid_intro()
	Jukebox.play(WorldSim.track_data.track_id)
	EventBus.race_started.emit(rule, WorldSim.track_data, driver_a, driver_b)


static func is_real_race(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule) -> bool:
	var notes: Dictionary = REAL_RACES.get([rule.track.track_id if rule.track != null else &"", rule.direction], {})
	return driver_a != driver_b and notes.has(driver_a.driver_id) and notes.has(driver_b.driver_id)


## The new physics, one car alone: Takumi's AE86 by the notes of this road. No race, no rules, nothing is remembered.
func start_test_drive(notes_path: String, person_id: StringName = &"", behind_path: String = "", behind_id: StringName = &"") -> void:
	var ways := load(notes_path) as PractisedWays       # a person who chooses among them, or the notes of one way
	var notes := ways.notes[0] if ways != null else load(notes_path) as RoadNotes
	var driver := _get_owner_of(notes.vehicle_id)
	rule_controller.abort_match()
	SimClock.reset_immediate()
	use_track(WorldSim.get_track_by_id(notes.track_id))
	track_query.set_direction(notes.direction as RaceRule.Direction)
	var spec := WorldSim.get_vehicle_by_id(notes.vehicle_id)
	vehicle_a.setup(0, driver, spec, track_query)
	vehicle_b.setup(1, driver, spec, track_query)
	vehicle_a.become_real(notes, ways, person_id)
	vehicle_a.race_frozen = false
	vehicle_b.race_frozen = false
	var is_pair := behind_path != ""
	vehicle_b.visible = is_pair
	vehicle_b.freeze = not is_pair
	vehicle_b.process_mode = Node.PROCESS_MODE_INHERIT if is_pair else Node.PROCESS_MODE_DISABLED
	if is_pair:
		var theirs := load(behind_path) as PractisedWays
		vehicle_b.setup(1, _get_owner_of(theirs.notes[0].vehicle_id), WorldSim.get_vehicle_by_id(theirs.notes[0].vehicle_id), track_query)
		vehicle_b.become_real(theirs.notes[0], theirs, behind_id)
		vehicle_b.race_frozen = false
		vehicle_a.become_rival_of(vehicle_b, RoadNerves.AHEAD_M)
		vehicle_b.become_rival_of(vehicle_a, 0.0)
	else:      # needed by nobody here: out of sight and hearing, asleep
		vehicle_b.global_position = Vector3(0.0, -3000.0, 0.0)
	ThermalGovernor.register_stage_targets(moon_light, world_env, vehicle_a.get_smoke_particles())
	broadcast_director.setup(active_camera, vehicle_a, vehicle_b if is_pair else vehicle_a, track_builder, track_query)
	broadcast_director.set_mode(BroadcastDirector.CameraMode.AUTO)
	broadcast_director.current_shot = BroadcastDirector.CameraMode.CHASE
	effects.setup(vehicle_a, vehicle_b, active_camera, notes.track_id)
	effects.set_running(true)
	hud.set_hud_active(false)
	game_flow.enter_test_drive()
	test_hud.watch(vehicle_a, broadcast_director)
	Jukebox.play(notes.track_id)


func _get_owner_of(vehicle_id: StringName) -> DriverProfile:
	for each in WorldSim.drivers:
		if each.default_vehicle_id == vehicle_id:
			return each
	return WorldSim.drivers[0]


func _drive_way(way: int) -> void:
	_test_way = way
	var drive := TEST_DRIVES[way]
	if drive.size() > 4:
		start_test_drive(drive[0], drive[3], drive[4], drive[5])
	else:
		start_test_drive(drive[0], drive[3] if drive.size() > 3 else &"")
	test_hud.show_way(way)


func _leave_test_drive() -> void:
	if test_hud == null or not test_hud.visible:
		return
	test_hud.visible = false
	vehicle_b.visible = true
	vehicle_b.freeze = false
	vehicle_b.process_mode = Node.PROCESS_MODE_INHERIT


func _process(_delta: float) -> void:
	if game_flow != null and rule_controller != null:
		if game_flow.state == GameFlowController.FlowState.GRID_INTRO and rule_controller.state == RaceRuleController.State.RACING:
			broadcast_director.set_grid_intro_mode(false)
			game_flow.enter_live_spectate()


func _on_race_finished(_winner_slot: int, _winner_name_key: String, _reason_key: String) -> void:
	if game_flow != null and (game_flow.state == GameFlowController.FlowState.LIVE_SPECTATE or game_flow.state == GameFlowController.FlowState.GRID_INTRO):
		hud.set_hud_active(false)
		effects.set_running(false)
		Jukebox.play(Jukebox.RESULT)
		game_flow.show_post_race(_current_driver_a, _current_driver_b, stats_tracker.get_summary())


func _on_rematch() -> void:
	if _current_driver_a != null and _current_driver_b != null and _current_rule != null:
		start_race(_current_driver_a, _current_driver_b, _current_rule)


func _on_back_to_hub() -> void:
	hud.set_hud_active(false)
	if _current_driver_a != null and _current_driver_b != null and _current_rule != null:
		stage_matchup_preview(_current_driver_a, _current_driver_b, _current_rule)
	Jukebox.play(Jukebox.MENU)
	game_flow.open_hub()
