extends Node

var _stage: RaceStage = null
var _phase: int = 0
var _ticks: int = 0
var _failures: Array[String] = []
var _fr_max_slip: float = 0.0
var _awd_max_slip: float = 0.0
var _dh_start_y: float = 0.0
var _dh_end_y: float = 0.0
var _uh_start_y: float = 0.0
var _uh_end_y: float = 0.0
var _dh_prog_a: float = 0.0
var _dh_prog_b: float = 0.0
var _uh_prog_a: float = 0.0
var _uh_prog_b: float = 0.0


func _ready() -> void:
	print("=== Touge Spectator MVP & Portrait Flow Verification ===")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _process(_delta: float) -> void:
	_ticks += 1
	if _phase == 0:
		_run_static_checks()
		var scene := load("res://scenes/main.tscn") as PackedScene
		_assert(scene != null, "Main scene loads cleanly")
		_stage = scene.instantiate() as RaceStage
		if _stage == null:
			_assert(false, "Main scene failed to cast to RaceStage")
			get_tree().quit(1)
			return
		get_tree().root.add_child(_stage)
		_phase = 1
		_ticks = 0
		return

	if _phase == 1:
		if _ticks >= 3:
			_assert(_stage.track_query != null, "TrackQueryService initialized")
			_assert(_stage.track_query.total_length_m > 1800.0, "Akina Pass length > 1800m (got %.1fm)" % _stage.track_query.total_length_m)
			_assert(_stage.track_builder.trackside_cameras.size() >= 6, "Trackside apex cameras >= 6 (got %d)" % _stage.track_builder.trackside_cameras.size())
			_assert(_stage.active_camera.keep_aspect == Camera3D.KEEP_WIDTH, "Camera3D uses KEEP_WIDTH for portrait 9:20")
			_assert(_stage.game_flow != null and _stage.game_flow.state == GameFlowController.FlowState.HUB_FEED, "Boot lands in HUB_FEED (not live race)")
			_assert(_stage.vehicle_a.race_frozen and _stage.vehicle_b.race_frozen, "Showcase cars start frozen on grid")
			_assert(not _stage.hud.visible, "SpectatorHUD hidden during HUB_FEED")

			# Exercise Portrait Game Flow state transitions
			var da: DriverProfile = WorldSim.drivers[0]
			var db: DriverProfile = WorldSim.drivers[1]
			var dh_rule := load("res://resources/rules/sudden_death_downhill.tres") as RaceRule
			_stage.open_matchup_flow(da, db, dh_rule, "RIVALRY_REASON_TURF")
			_assert(_stage.game_flow.state == GameFlowController.FlowState.VS_CUTIN, "Flow transitions to VS_CUTIN")
			_stage.game_flow.open_tale_of_tape(false)
			_assert(_stage.game_flow.state == GameFlowController.FlowState.TALE_OF_TAPE, "Flow transitions to TALE_OF_TAPE")

			# Start Downhill live race (enters GRID_INTRO then skip to RACING)
			_stage.start_race(da, db, dh_rule, 101, false)
			_assert(_stage.game_flow.state == GameFlowController.FlowState.GRID_INTRO, "start_race enters GRID_INTRO")
			_assert(_stage.hud.visible, "SpectatorHUD visible during GRID_INTRO/LIVE")
			_dh_start_y = _stage.track_query.sample_at(20.0)["pos"].y
			_dh_end_y = _stage.track_query.sample_at(_stage.track_query.total_length_m - 20.0)["pos"].y
			_assert(_dh_start_y > _dh_end_y + 100.0, "Downhill elevation drops > 100m (%.1f -> %.1f)" % [_dh_start_y, _dh_end_y])
			_stage.rule_controller.begin_race_immediately()
			_phase = 2
			_ticks = 0
		return

	if _phase == 2:
		var va := _stage.vehicle_a
		var vb := _stage.vehicle_b
		_assert_no_nan(va, "DH Car A")
		_assert_no_nan(vb, "DH Car B")
		_fr_max_slip = maxf(_fr_max_slip, absf(va.slip_angle_deg))
		_awd_max_slip = maxf(_awd_max_slip, absf(vb.slip_angle_deg))
		if _ticks >= 780:
			_assert(_stage.game_flow.state == GameFlowController.FlowState.LIVE_SPECTATE or _stage.game_flow.state == GameFlowController.FlowState.POST_RACE_RESULTS, "Flow entered LIVE_SPECTATE/POST_RACE_RESULTS")
			_dh_prog_a = va.track_progress_m
			_dh_prog_b = vb.track_progress_m
			var road_y_a: float = _stage.track_query.sample_at(_dh_prog_a)["pos"].y
			var road_y_b: float = _stage.track_query.sample_at(_dh_prog_b)["pos"].y
			_assert(absf(va.global_position.y - road_y_a) < 3.0, "Downhill AE86 grounded on road (car_y=%.2f, road_y=%.2f)" % [va.global_position.y, road_y_a])
			_assert(absf(vb.global_position.y - road_y_b) < 3.0, "Downhill R32 grounded on road (car_y=%.2f, road_y=%.2f)" % [vb.global_position.y, road_y_b])
			_assert(_dh_prog_a > 70.0, "Downhill AE86 (FR) progressed > 70m (got %.1fm, %.1f km/h)" % [_dh_prog_a, va.speed_kmh])
			_assert(_dh_prog_b > 70.0, "Downhill R32 (AWD) progressed > 70m (got %.1fm, %.1f km/h)" % [_dh_prog_b, vb.speed_kmh])
			_assert(absf(va.lateral_offset_m) < 9.5, "Downhill AE86 stayed inside road bounds (lat=%.2fm)" % va.lateral_offset_m)
			_assert(absf(vb.lateral_offset_m) < 9.5, "Downhill R32 stayed inside road bounds (lat=%.2fm)" % vb.lateral_offset_m)
			_assert(va.tires.tire_temp > 0.25 and vb.tires.tire_temp > 0.25, "Tire thermals active (A=%.2f, B=%.2f)" % [va.tires.tire_temp, vb.tires.tire_temp])
			print("INFO: Downhill peak slip -> FR=%.1f deg, AWD=%.1f deg | brake_temp A=%.2f B=%.2f" % [_fr_max_slip, _awd_max_slip, va.tires.brake_temp, vb.tires.brake_temp])

			var up_rule := load("res://resources/rules/sudden_death_uphill.tres") as RaceRule
			var da: DriverProfile = WorldSim.drivers[0]
			var db: DriverProfile = WorldSim.drivers[1]
			_stage.start_race(da, db, up_rule, 101, false)
			_uh_start_y = _stage.track_query.sample_at(20.0)["pos"].y
			_uh_end_y = _stage.track_query.sample_at(_stage.track_query.total_length_m - 20.0)["pos"].y
			_assert(_uh_end_y > _uh_start_y + 100.0, "Uphill elevation climbs > 100m (%.1f -> %.1f)" % [_uh_start_y, _uh_end_y])
			_stage.rule_controller.begin_race_immediately()
			_phase = 3
			_ticks = 0
		return

	if _phase == 3:
		var va := _stage.vehicle_a
		var vb := _stage.vehicle_b
		_assert_no_nan(va, "UH Car A")
		_assert_no_nan(vb, "UH Car B")
		if _ticks >= 420:
			_uh_prog_a = va.track_progress_m
			_uh_prog_b = vb.track_progress_m
			_assert(_uh_prog_a > 50.0, "Uphill AE86 (FR) climbed > 50m (got %.1fm, %.1f km/h)" % [_uh_prog_a, va.speed_kmh])
			_assert(_uh_prog_b > 50.0, "Uphill R32 (AWD) climbed > 50m (got %.1fm, %.1f km/h)" % [_uh_prog_b, vb.speed_kmh])
			_phase = 4
			_ticks = 0
		return

	if _phase == 4:
		_run_rule_and_system_checks()
		print("=================================================")
		if _failures.is_empty():
			print("ALL MVP & PORTRAIT FLOW CHECKS PASSED (0 failures)")
			get_tree().quit(0)
		else:
			print("MVP VERIFICATION FAILED (%d failures)" % _failures.size())
			for f in _failures:
				print("  - " + f)
			get_tree().quit(1)
		_phase = 5
		return


func _assert_no_nan(v: TougeVehicle, tag: String) -> void:
	if is_nan(v.global_position.x) or is_nan(v.global_position.y) or is_nan(v.global_position.z):
		_assert(false, tag + " position became NaN")


func _run_static_checks() -> void:
	_assert(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1080, "Viewport width locked to 1080 portrait")
	_assert(int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 2400, "Viewport height locked to 2400 (9:20 portrait)")
	_assert(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == DisplayServer.SCREEN_SENSOR_PORTRAIT, "Handheld orientation locked to SCREEN_SENSOR_PORTRAIT")
	_assert(LocaleManager.get_locale() == "zh_TW", "Locale defaults to zh_TW")
	_assert(WorldSim.drivers.size() == 4, "Loaded 4 DriverProfile resources")
	_assert(WorldSim.vehicles.size() == 4, "Loaded 4 VehicleSpec resources")
	_assert(WorldSim.rules.size() == 4, "Loaded 4 RaceRule resources")
	_assert(WorldSim.track_data != null and WorldSim.track_data.sectors.size() == 7, "Akina Pass has 7 TrackSector entries")

	var keys := [
		"APP_TITLE", "STYLE_DRIFT", "STYLE_GRIP", "RULE_SUDDEN_DEATH",
		"RULE_ALTERNATING", "RULE_STANDING", "HUD_OVERTIME",
		"MOVE_GUTTER_HOOK", "MOVE_BLIND_ATTACK", "MOVE_LATE_BRAKE", "MOVE_BLOCKING", "MOVE_FINAL_GAMBLE",
		"DIR_DOWNHILL", "DIR_UPHILL", "WARN_BRAKE_FADE", "RIVALRY_CHALLENGE_TITLE",
		"HUB_TITLE", "HUB_ACCEPT_CHALLENGE", "VS_CHALLENGER", "VS_DEFENDER",
		"QUOTE_FUJIWARA_ATK", "QUOTE_NAKAZATO_DEF", "TAPE_TITLE", "TAPE_TACTIC_DH",
		"SIG_FUJIWARA", "POST_TITLE", "POST_HIGHLIGHTS_HEADER", "HUD_BACK_HUB",
	]
	for k in keys:
		var val: String = LocaleManager.tr_key(k)
		_assert(val != k and not val.is_empty(), "zh_TW key %s -> %s" % [k, val])

	var ch: Dictionary = WorldSim.spawn_dynamic_challenge()
	_assert(not ch.is_empty() and ch.has("driver_a") and ch.has("driver_b"), "WorldSim spawned rivalry challenge")

	SimClock.set_enabled(true)
	SimClock.min_cooldown_sec = 0.0
	var triggered: bool = SimClock.trigger_slowmo(0.35, 0.5)
	_assert(triggered and SimClock.is_slowmo_active(), "SimClock slow-mo activated")
	SimClock.reset_immediate()
	_assert(not SimClock.is_slowmo_active() and absf(Engine.time_scale - 1.0) < 0.01, "SimClock reset cleanly")
	SimClock.set_user_speed_scale(1.5)
	_assert(absf(SimClock.user_speed_scale - 1.5) < 0.01, "SimClock playback speed updates to 1.5x")
	SimClock.set_user_speed_scale(1.0)

	ThermalGovernor.set_preferred_fps_cap(90)
	_assert(ThermalGovernor.preferred_fps_cap == 90, "ThermalGovernor FPS cap updates to 90")
	ThermalGovernor.set_preferred_fps_cap(60)


func _run_rule_and_system_checks() -> void:
	var alt_rule := load("res://resources/rules/alternating_lead_chase.tres") as RaceRule
	var da: DriverProfile = WorldSim.drivers[0]
	var db: DriverProfile = WorldSim.drivers[1]
	_stage.start_race(da, db, alt_rule, 101, false)
	var rc := _stage.rule_controller
	rc.begin_race_immediately()
	rc._resolve_round(0, "HUD_WIN_BY_PULLAWAY")
	_assert(rc.state == RaceRuleController.State.ROUND_COMPLETE, "Alternating R1 transitions to ROUND_COMPLETE")
	rc.advance_to_next_round()
	_assert(rc.round_index == 2 and rc.lead_slot == 1, "Alternating R2 swaps lead/chase roles")
	rc._resolve_round(1, "HUD_WIN_BY_OVERTAKE")
	_assert(rc.is_overtime and rc.state == RaceRuleController.State.ROUND_COMPLETE, "Alternating tie enters Overtime (延長回合)")

	var stand_rule := load("res://resources/rules/standing_start.tres") as RaceRule
	_stage.start_race(da, db, stand_rule, 101, false)
	_assert(absf(_stage.vehicle_a.track_progress_m - _stage.vehicle_b.track_progress_m) < 0.5, "Standing Start places cars side-by-side")
	_assert(absf(_stage.vehicle_a.lateral_offset_m - _stage.vehicle_b.lateral_offset_m) > 2.5, "Standing Start separates cars laterally")

	# Verify post-race transition fires cleanly
	_stage.rule_controller._finish_match(0, "HUD_WIN_BY_FINISH")
	_assert(_stage.game_flow.state == GameFlowController.FlowState.POST_RACE_RESULTS, "Race finish transitions to POST_RACE_RESULTS")

	var bd := _stage.broadcast_director
	for m in [BroadcastDirector.CameraMode.CHASE, BroadcastDirector.CameraMode.HELICOPTER, BroadcastDirector.CameraMode.TRACKSIDE, BroadcastDirector.CameraMode.BUMPER_WHEEL, BroadcastDirector.CameraMode.AUTO]:
		bd.set_mode(m)
	_assert(bd.mode == BroadcastDirector.CameraMode.AUTO, "BroadcastDirector cycles all camera modes")
