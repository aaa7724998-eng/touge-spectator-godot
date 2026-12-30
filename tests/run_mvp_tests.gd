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
			_check_layout()

			# Exercise Portrait Game Flow state transitions
			var da: DriverProfile = WorldSim.drivers[0]
			var db: DriverProfile = WorldSim.drivers[1]
			var dh_rule := load("res://resources/rules/sudden_death_downhill.tres") as RaceRule
			_stage.open_matchup_flow(da, db, dh_rule, "RIVALRY_REASON_TURF")
			_assert(_stage.game_flow.state == GameFlowController.FlowState.VS_CUTIN, "Flow transitions to VS_CUTIN")
			_stage.game_flow.open_tale_of_tape(false)
			_assert(_stage.game_flow.state == GameFlowController.FlowState.TALE_OF_TAPE, "Flow transitions to TALE_OF_TAPE")

			# Start Downhill live race (enters GRID_INTRO then skip to RACING)
			_stage.start_race(da, db, dh_rule, 101)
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
			_assert(va.front_wear > 0.0 and vb.front_wear > 0.0, "Tires wear (A=%.2f, B=%.2f)" % [va.front_wear, vb.front_wear])
			print("INFO: Downhill peak slip -> FR=%.1f deg, AWD=%.1f deg | brake_temp A=%.2f B=%.2f" % [_fr_max_slip, _awd_max_slip, va.brake_temp, vb.brake_temp])

			var up_rule := load("res://resources/rules/sudden_death_uphill.tres") as RaceRule
			var da: DriverProfile = WorldSim.drivers[0]
			var db: DriverProfile = WorldSim.drivers[1]
			_stage.start_race(da, db, up_rule, 101)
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
	_assert(WorldSim.drivers.size() == 14, "Loaded 14 DriverProfile resources")
	_assert(WorldSim.vehicles.size() == 15, "Loaded 15 VehicleSpec resources")
	_assert(WorldSim.rules.size() == 4, "Loaded 4 RaceRule resources")
	_assert(WorldSim.track_data != null and WorldSim.track_data.sectors.size() >= 7, "Akina Pass has its sectors")
	_assert(WorldSim.tracks.size() == 9, "Loaded 9 mountain roads")
	for t in WorldSim.tracks:
		for key: String in [t.name_key, t.region_key, t.tactic_key] + t.sectors.map(func(s: TrackSector) -> String: return s.name_key):
			_assert(LocaleManager.tr_key(key) != key, "%s: %s is translated" % [t.track_id, key])
		for r in WorldSim.get_rules_for(t):
			_assert(r.track == t and t.supports(r.direction), "%s only offers races it can hold (%s)" % [t.track_id, r.rule_id])
	_assert(WorldSim.rules.all(func(r: RaceRule) -> bool: return r.track == null), "The rule catalogue itself stays free of roads")

	var keys := [
		"APP_TITLE", "STYLE_GRIP", "RULE_SUDDEN_DEATH",
		"RULE_ALTERNATING", "RULE_STANDING", "HUD_WIN_BY_CLOSER",
		"MOVE_GUTTER_HOOK", "MOVE_BLIND_ATTACK", "MOVE_LATE_BRAKE", "MOVE_BLOCKING", "MOVE_FINAL_GAMBLE",
		"DIR_DOWNHILL", "DIR_UPHILL", "WARN_BRAKE_FADE", "RIVALRY_CHALLENGE_TITLE",
		"HUB_TITLE", "HUB_ACCEPT_CHALLENGE", "VS_CHALLENGER", "VS_DEFENDER",
		"QUOTE_FUJIWARA_ATK", "QUOTE_NAKAZATO_DEF", "TAPE_TITLE", "TRACK_AKINA_TACTIC",
		"MOVE_FAKE", "MOVE_CROSS", "MOVE_SHADOW", "MOVE_LINKED", "TAG_GUTTER", "TAG_GAMBLE", "H2H_FMT", "POST_AUTOPLAY_ON", "POST_NEXT_AUTO_FMT",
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

	_check_thermal_governor()
	_check_world_state()
	_check_race_talk()
	_check_jukebox()
	_check_effects()
	_check_font_coverage()


func _check_thermal_governor() -> void:
	var tg: Node = (load("res://src/autoload/thermal_governor.gd") as GDScript).new()
	var tier: int = tg.evaluate_tier(16.67, 16.67, 5.0)
	_assert(tier == 0, "A capped 60 FPS session is healthy, not overheating")
	tg.current_tier = tg.evaluate_tier(25.0, 16.67, 5.0)
	_assert(tg.current_tier == 2, "Missing the frame budget badly drops to TIER_2")
	for i in range(40):
		tg.current_tier = tg.evaluate_tier(16.67, 16.67, 5.0)
	_assert(tg.current_tier == 0, "Visual quality recovers after a healthy stretch")
	tg.session_seconds = 1300.0
	_assert(tg.evaluate_tier(16.67, 16.67, 5.0) == 1, "Long sessions settle at TIER_1")
	tg.free()


func _check_world_state() -> void:
	_assert(not WorldSim.persistence_enabled, "Headless runs never touch the real save")
	var ws: Node = (load("res://src/autoload/world_sim.gd") as GDScript).new()
	ws.persistence_enabled = true
	ws.save_path = "user://test_world_state.json"
	DirAccess.remove_absolute(ws.save_path)
	ws._load_catalog()
	ws._init_world_state()

	var before: float = ws.get_rivalry(&"shingo", &"nakazato")
	_assert(ws.get_turf_owner_id(ws.get_track_by_id(&"tsubaki")) == &"", "Nobody rules the Tsubaki Line yet")
	ws.track_data = ws.get_track_by_id(&"tsubaki")
	ws.record_race_result(&"shingo", &"nakazato")
	_assert(ws.get_turf_owner_id() == &"", "One win does not make a king")
	ws.record_race_result(&"shingo", &"nakazato")
	_assert(ws.get_turf_owner_id() == &"shingo" and ws.home_turf_owner[&"akina"] == &"fujiwara", "A streak claims a road nobody rules, and only that road")
	ws.track_data = ws.tracks[0]
	before = ws.get_rivalry(&"shingo", &"nakazato")
	ws.record_race_result(&"kogashiwa", &"shingo")
	ws.record_race_result(&"kogashiwa", &"nakazato")
	_assert(ws.get_turf_owner_id() == &"fujiwara", "A streak against others does not take the pass")
	_assert(ws.get_rivalry(&"shingo", &"nakazato") < before, "Rivalries that are not raced cool off")
	ws.record_race_result(&"kogashiwa", &"fujiwara")
	_assert(ws.get_turf_owner_id() == &"kogashiwa", "Beating the owner on a streak takes the pass")
	ws.set_autoplay_enabled(false)

	# The hidden boss: nowhere to be seen until somebody has won three in a row
	_assert(not ws.get_roster().has(ws.boss) and ws.get_driver_by_id(&"bunta") == ws.boss, "Bunta exists, but in no list")
	var called: Dictionary = ws.create_challenge()
	_assert(called["driver_b"] == ws.boss and called["driver_a"].driver_id == &"kogashiwa" and called["rule"].track == ws.tracks[0], "He comes for whoever won three in a row, on Akina")
	_assert(ws.get_roster().size() == 15 and ws.drivers.size() == 14, "From then on he can be chosen")
	var owners: Dictionary = ws.home_turf_owner.duplicate()
	ws.record_race_result(&"bunta", &"kogashiwa")
	_assert(int(ws.win_streaks[&"kogashiwa"]) == 0 and not ws.win_streaks.has(&"bunta") and ws.home_turf_owner == owners, "He ends the streak and takes no pass")
	_assert(ws.create_challenge()["driver_b"] != ws.boss, "And is gone again")

	ws.set_advised(&"mako")
	for i in range(10):
		var asks: Dictionary = ws.generate_challenge_feed(1)[0]
		if not &"mako" in [asks["driver_a"].driver_id, asks["driver_b"].driver_id]:
			_assert(false, "Whoever is advised is in the next race")
	ws.note_call(&"shingo", false, Calls.Defence.LATE)
	ws.note_call(&"shingo", false, Calls.Defence.LATE)
	ws.note_advised_race(&"mako", true, 6, 3)
	ws.win_streaks[&"kogashiwa"] = 3
	ws.save_state()

	var roads_seen := {}
	for i in range(30):
		for ch: Dictionary in ws.generate_challenge_feed(6):
			roads_seen[ch["track"]] = true
			if ch["rule"].track != ch["track"]:
				_assert(false, "A challenge is raced where it says")
			if ch["reason_key"] == "RIVALRY_REASON_TURF" and ch["driver_b"].driver_id != ws.get_turf_owner_id(ch["track"]):
				_assert(false, "Turf defence must feature the turf owner as defender")
			if ch["reason_key"] == "RIVALRY_REASON_STREAK" and int(ws.win_streaks[ch["driver_b"].driver_id]) < 2:
				_assert(false, "Streak challenge needs a real win streak")

	_assert(roads_seen.size() >= 4, "Challenges come from different mountains (%d)" % roads_seen.size())

	var reloaded: Node = (load("res://src/autoload/world_sim.gd") as GDScript).new()
	reloaded.persistence_enabled = true
	reloaded.save_path = ws.save_path
	reloaded._load_catalog()
	reloaded._init_world_state()
	_assert(reloaded.load_state(), "Saved world state loads")
	_assert(
		reloaded.get_turf_owner_id() == &"kogashiwa"
		and reloaded.home_turf_owner[&"tsubaki"] == &"shingo"
		and int(reloaded.win_streaks[&"kogashiwa"]) == 3
		and reloaded.get_head_to_head_wins(&"kogashiwa", &"fujiwara") == 1
		and not reloaded.autoplay_enabled
		and reloaded.boss_met
		and reloaded.advised_id == &"mako"
		and reloaded.get_advice(&"mako") == [1, 1, 6, 3]
		and reloaded.get_book(&"shingo", false) == [0, 0, 2]
		and reloaded.get_book(&"shingo", true) == [0, 0, 0]
		and is_equal_approx(reloaded.get_rivalry(&"kogashiwa", &"fujiwara"), ws.get_rivalry(&"kogashiwa", &"fujiwara")),
		"Turf, streak, record, tension and autoplay survive a restart"
	)
	var f := FileAccess.open(ws.save_path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	_assert(not reloaded.load_state(), "A corrupt save is ignored")
	DirAccess.remove_absolute(ws.save_path)
	ws.free()
	reloaded.free()


## Rock, paper, scissors: every call beats one and fears one, the habits are those of the driver, and the race asks, waits, and goes on by itself
func _check_strategist(da: DriverProfile, db: DriverProfile) -> void:
	var fair := true
	for i in range(3):
		var row := range(3).map(func(j: int) -> int: return Calls.judge(i, j))
		var column := range(3).map(func(j: int) -> int: return Calls.judge(j, i))
		fair = fair and row.count(1) == 1 and row.count(-1) == 1 and column.count(1) == 1 and column.count(-1) == 1
		fair = fair and Calls.judge(Calls.get_answer_to(i, false), i) == 1 and Calls.judge(i, Calls.get_answer_to(i, true)) == -1
		for key: String in [Calls.get_key(i, true), Calls.get_key(i, false)]:
			fair = fair and LocaleManager.tr_key(key) != key and LocaleManager.tr_key(key + "_HOW") != key + "_HOW"
	_assert(fair, "Every call beats one and fears one")
	for d in WorldSim.drivers:
		for attacks: bool in [true, false]:
			var habit := Array(Calls.get_habit(d, attacks))
			if habit.max() < 0.35 or habit.max() > 0.9 or habit.min() < 0.01:
				_assert(false, "%s has habits, but not only one (%s)" % [d.driver_id, habit])

	WorldSim.advised_id = db.driver_id
	_stage.start_race(da, db, WorldSim.rules[0], 5)
	_stage.rule_controller.begin_race_immediately()
	var duel := _stage.vehicle_a.duel
	var he := duel.strategist
	_assert(he != null and he.car == 1, "The strategist sits with the one who was chosen")
	var asked := 0
	var ticks := 0
	while duel._m < duel.both[0].finish_m and ticks < 60000:
		ticks += 1
		var waited := he.is_asking
		duel.step(RoadDuel.TICK)
		if he.is_asking and not waited:
			asked += 1
			_stage.hud._process(0.016)
			if asked == 1:
				_assert(_stage.hud._calls.visible and SimClock._thinks, "A question stops the clock and shows the calls")
				_stage.hud._calls.called.emit(1)
				_assert(not he.is_asking and he.calls == 1 and int(he.last["mine"]) == 1, "A tap is the answer")
				_stage.hud._process(0.016)
				_assert(not SimClock._thinks, "And the race goes on")
	_assert(asked >= 3 and not he.is_asking and he.calls == 1, "Without an answer the driver decides alone (asked %d times)" % asked)
	_stage.hud.back_to_hub_pressed.emit()
	_stage.start_race(da, WorldSim.boss, WorldSim.rules[0], 5)
	WorldSim.advised_id = da.driver_id
	_stage.start_race(da, WorldSim.boss, WorldSim.rules[0], 5)
	_assert(_stage.vehicle_a.duel.strategist == null, "Nobody reads the master")
	_stage.hud.back_to_hub_pressed.emit()
	WorldSim.advised_id = &""
	WorldSim.book.clear()
	SimClock.reset_immediate()


func _check_font_coverage() -> void:
	var missing := {}
	var f := FileAccess.open("res://localization/touge_strings.csv", FileAccess.READ)
	while not f.eof_reached():
		for cell in f.get_csv_line():
			for i in range(cell.length()):
				var code := cell.unicode_at(i)
				if code > 32 and not (TougeUIStyle.FONT_BOLD.has_char(code) and TougeUIStyle.FONT_REGULAR.has_char(code)):
					missing[cell[i]] = true
	_assert(missing.is_empty(), "Bundled fonts cover every localized character (missing: %s)" % "".join(missing.keys()))


## Screens must fill the viewport; a collapsed root still passes every state-machine check.
func _check_layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var flow := _stage.game_flow
	for screen: Control in [flow.hub_screen, flow.vs_screen, flow.tape_screen, flow.post_screen]:
		_assert(screen.size.is_equal_approx(view), "%s fills the viewport (%s of %s)" % [screen.name, screen.size, view])
	_assert(_stage.hud._safe_area.size.is_equal_approx(view), "HUD fills the viewport")
	var cards: Control = flow.hub_screen._feed_view
	_assert(cards.size.y > view.y * 0.4, "Challenge feed is visible (height %.0f)" % cards.size.y)


func _check_leaving_and_next_match() -> void:
	var da: DriverProfile = WorldSim.drivers[0]
	var db: DriverProfile = WorldSim.drivers[1]
	var rule: RaceRule = WorldSim.rules[0]
	_stage.start_race(da, db, rule, 7)
	_stage.hud.back_to_hub_pressed.emit()
	_stage.rule_controller._physics_process(10.0)
	_assert(_stage.rule_controller.state == RaceRuleController.State.IDLE and _stage.vehicle_a.race_frozen, "Leaving during the countdown cancels the match")

	WorldSim.spawn_dynamic_challenge()
	_stage.game_flow._on_next_challenge()
	_stage.game_flow._on_start_spectate()
	_assert(not _stage.hud._rivalry_modal.visible, "No stale challenge banner when a race starts")
	WorldSim.spawn_dynamic_challenge()
	_assert(_stage.hud._rivalry_modal.visible, "Challenges raised during a race do show the banner")

	WorldSim.autoplay_enabled = true
	_stage.rule_controller._finish_match(0, "HUD_WIN_BY_FINISH")
	var post := _stage.game_flow.post_screen
	post._auto_timer = 0.01
	post._process(0.1)
	_assert(_stage.game_flow.state == GameFlowController.FlowState.VS_CUTIN, "Autoplay moves on to the next challenge")


## A chase is settled at the finish line, never by a pass or a gap on the way.
func _check_finish_line_decides(da: DriverProfile, db: DriverProfile) -> void:
	var rc := _stage.rule_controller
	var line := 0.0
	var cases := [
		# [car A at the line, car B, winner, reason]: A started in front
		[1.0, -8.0, 0, "HUD_WIN_BY_HOLD"],
		[1.0, -1.5, 0, "HUD_WIN_BY_HOLD"],
		[1.0, -90.0, 0, "HUD_WIN_BY_PULLAWAY"],
		[-2.0, 1.0, 1, "HUD_WIN_BY_OVERTAKE"],
	]
	for c: Array in cases:
		_stage.start_race(da, db, load("res://resources/rules/sudden_death_downhill.tres") as RaceRule, 101)
		rc.begin_race_immediately()
		line = rc.finish_line_m()
		for gap: float in [-60.0, 120.0]:  # passed and dropped, then the other way round
			_stage.vehicle_a.track_progress_m = 700.0 + gap
			_stage.vehicle_b.track_progress_m = 700.0
			for i in range(40):
				rc._physics_process(0.1)
		_assert(rc.state == RaceRuleController.State.RACING and not rc.line_crossed, "A pass or a big gap mid-course does not end the race")
		_stage.vehicle_a.track_progress_m = line + float(c[0])
		_stage.vehicle_b.track_progress_m = line + float(c[1])
		for i in range(32):
			rc._physics_process(0.1)
		_assert(rc.state == RaceRuleController.State.RACE_FINISHED and rc.winner_slot == int(c[2]) and rc.finish_reason_key == c[3], "First across the line wins (%s)" % c[3])


## Every car has a voice, the loops join, and rubber stays on the road without ever growing beyond its share.
func _check_effects() -> void:
	for spec in WorldSim.vehicles:
		_assert(CarVoice.ENGINES.has(spec.chassis_code), "%s has an engine sound" % spec.chassis_code)
	for engine: String in CarVoice.ENGINES.values():
		for layer: String in CarVoice.LAYER_RPM:
			for foot: String in ["on", "off"]:
				var stream := CarVoice.get_stream("%s_%s_%s" % [engine, layer, foot], true)
				_assert(stream != null and stream.loop_end > 20000, "%s sounds at %s revs, foot %s" % [engine, layer, foot])
	for rpm: float in [900.0, 2400.0, 3300.0, 4400.0, 5600.0, 7000.0, 9000.0]:
		var power := 0.0
		for share: float in CarVoice.get_layer_shares(rpm).values():
			power += share * share
		_assert(is_equal_approx(power, 1.0), "The engine is as loud between two layers (%d rpm)" % rpm)
	var marks := SkidMarks.new()
	_assert(marks.count() == 0, "A new road has no rubber on it")
	marks.free()
	_assert(is_zero_approx(CarSenses.get_black(0.6, 30.0)), "A tire that grips leaves nothing on the road")
	_assert(is_equal_approx(CarSenses.get_black(7.0, 30.0), 1.0), "A locked wheel leaves it all")
	_assert(is_zero_approx(CarSenses.get_black(7.0, 0.5)), "A car that hardly moves paints nothing")
	var coming := CarWithWheels.new()
	_assert(is_equal_approx(CarSenses.get_rub(coming, 1), 6.5), "A car that knows its wheels is believed")
	coming.free()
	_assert(MangaMoment.is_worth_it(0, 0.0, false), "The first pass is worth a page")
	_assert(not MangaMoment.is_worth_it(1, 5.0, false), "The next one straight after is not")
	_assert(MangaMoment.is_worth_it(1, 5.0, true), "Unless it is the last spurt")
	_assert(not MangaMoment.is_worth_it(MangaMoment.MOST, 999.0, true), "Pages stay rare")
	_assert(RoadWake.get_share(0.75, 30.0, 0.45) > RoadWake.get_share(0.75, 30.0, 0.0), "More leaves fly at the edge of the road")
	_assert(is_zero_approx(RoadWake.get_share(1.0, 2.0, 0.45)), "A standing car whirls up nothing")


## Songs are known by their titles, however the file is called.
func _check_jukebox() -> void:
	var wanted := {
		"01 - Rock Me To The Top (Extended Mix)": &"irohazaka", "THE TOP - Ken Blast": &"tsubaki", "running_in_the_90s": &"akagi",
		"Don’t Stop The Music": &"usui", "akina 2": &"akina", "menu": &"menu", "Some Other Song": &"",
	}
	for file: String in wanted:
		var got: StringName = Jukebox.recognise(file).get("slot", &"")
		_assert(got == wanted[file], "\"%s\" belongs to %s (got %s)" % [file, wanted[file], got])
	for track in WorldSim.tracks:
		_assert(Jukebox.SONGS.has(track.track_id), "%s has songs" % track.track_id)


## Everybody has something to say, says it once, and answers a pass.
func _check_race_talk() -> void:
	var mute: Array[String] = []
	for driver: DriverProfile in WorldSim.drivers + [WorldSim.boss]:
		for kind: StringName in RaceTalk.LINES:
			for n in range(int(RaceTalk.LINES[kind])):
				var key := RaceTalk.get_key(driver, kind, n + 1)
				if LocaleManager.tr_key(key) == key:
					mute.append(key)
	_assert(mute.is_empty(), "Every driver has their lines (missing: %s)" % ", ".join(mute))
	var talk := RaceTalk.new()
	add_child(talk)
	talk.begin_race(WorldSim.drivers[0], WorldSim.drivers[1])
	talk.hear_pass(1)
	talk.advance(0.1, true)
	_assert(not talk.visible, "Nobody talks over a cut-in")
	talk.advance(0.1, false)
	_assert(talk.visible and talk._slot == 1, "Whoever got past speaks first")
	for i in range(34):
		talk.advance(0.1, false)
	_assert(talk.visible and talk._slot == 0, "... and the other one answers")
	for i in range(40):
		talk.advance(0.1, false)
	_assert(not talk.is_talking(), "Then they are quiet")
	talk.hear_slip(0)
	_assert(not talk.is_talking(), "A slip right after it is left without a word")
	for round_no in range(6):
		for i in range(150):
			talk.advance(0.1, false)
		talk.hear_pass(1)
	_assert(int(talk._said["1/PASS"]) == int(RaceTalk.LINES[&"PASS"]) and not talk.is_talking(), "Nobody repeats a line in one race")
	talk.queue_free()


## The last few hundred metres are announced once per run, and only a fight gets the big word.
func _check_last_spurt(da: DriverProfile, db: DriverProfile) -> void:
	var rc := _stage.rule_controller
	var hud := _stage.hud
	for behind: float in [8.0, 200.0]:
		_stage.start_race(da, db, load("res://resources/rules/sudden_death_downhill.tres") as RaceRule, 101)
		rc.begin_race_immediately()
		_stage.vehicle_a.track_progress_m = rc.finish_line_m() - RaceRuleController.LAST_SPURT_M - 5.0
		_stage.vehicle_b.track_progress_m = _stage.vehicle_a.track_progress_m - behind
		rc._physics_process(0.01)
		_assert(not rc.in_last_spurt and not hud._in_spurt, "Before the last spurt all is as usual")
		_stage.vehicle_a.track_progress_m += 10.0
		rc._physics_process(0.01)
		_assert(rc.in_last_spurt and hud._in_spurt and _stage.broadcast_director._spurting, "The last spurt reaches the picture")
		_assert((hud._spurt_word_s > 0.0) == (behind < SpectatorHUD.SPURT_FIGHT_M), "The big word is for a fight (%.0f m apart)" % behind)
	_stage.start_race(da, db, load("res://resources/rules/sudden_death_downhill.tres") as RaceRule, 101)
	_assert(not hud._in_spurt and not _stage.broadcast_director._spurting, "A new race starts without it")


func _run_rule_and_system_checks() -> void:
	var alt_rule := load("res://resources/rules/alternating_lead_chase.tres") as RaceRule
	var da: DriverProfile = WorldSim.drivers[0]
	var db: DriverProfile = WorldSim.drivers[1]
	_stage.start_race(da, db, alt_rule, 101)
	var rc := _stage.rule_controller
	rc.begin_race_immediately()
	rc._resolve_round(0, "HUD_WIN_BY_PULLAWAY")
	_assert(rc.state == RaceRuleController.State.ROUND_COMPLETE, "Alternating R1 transitions to ROUND_COMPLETE")
	rc.advance_to_next_round()
	_assert(rc.round_index == 2 and rc.lead_slot == 1, "Alternating R2 swaps lead/chase roles")
	for run: Array in [[1, 0, 5.0], [0, 1, 9.0]]:  # [chaser, leader, metres behind]: B follows closer than A
		rc.lead_slot = int(run[1])
		rc.begin_race_immediately()
		var cars := [_stage.vehicle_a, _stage.vehicle_b]
		cars[run[1]].track_progress_m = 500.0
		cars[run[0]].track_progress_m = 500.0 - float(run[2])
		rc._round_elapsed = 0.0
		rc._chase_gap_sum = 0.0
		for i in range(10):
			rc._physics_process(0.1)
	_assert(absf(rc.chase_gap_m[1] - 5.0) < 0.1 and absf(rc.chase_gap_m[0] - 9.0) < 0.1, "The chaser's average gap is measured")
	rc._resolve_round(1, "HUD_WIN_BY_OVERTAKE")
	_assert(rc.state == RaceRuleController.State.RACE_FINISHED and rc.winner_slot == 1 and rc.finish_reason_key == "HUD_WIN_BY_CLOSER", "Alternating tie goes to the closer chaser")

	_check_finish_line_decides(da, db)
	_check_last_spurt(da, db)
	_check_strategist(da, db)

	var stand_rule := load("res://resources/rules/standing_start.tres") as RaceRule
	_stage.start_race(da, db, stand_rule, 101)
	_assert(absf(_stage.vehicle_a.track_progress_m - _stage.vehicle_b.track_progress_m) < 0.5, "Standing Start places cars side-by-side")
	_assert(absf(_stage.vehicle_a.lateral_offset_m - _stage.vehicle_b.lateral_offset_m) > 2.5, "Standing Start separates cars laterally")

	# Verify post-race transition fires cleanly
	_stage.rule_controller._finish_match(0, "HUD_WIN_BY_FINISH")
	_assert(_stage.game_flow.state == GameFlowController.FlowState.POST_RACE_RESULTS, "Race finish transitions to POST_RACE_RESULTS")

	var bd := _stage.broadcast_director
	for m in [BroadcastDirector.CameraMode.CHASE, BroadcastDirector.CameraMode.HELICOPTER, BroadcastDirector.CameraMode.TRACKSIDE, BroadcastDirector.CameraMode.BUMPER_WHEEL, BroadcastDirector.CameraMode.AUTO]:
		bd.set_mode(m)
	_assert(bd.mode == BroadcastDirector.CameraMode.AUTO, "BroadcastDirector cycles all camera modes")
	_check_leaving_and_next_match()


## A vehicle as the coming physics will have it: every wheel says how hard it works. The front ones are locked.
class CarWithWheels extends TougeVehicle:
	func _init() -> void:
		wheel_rub = PackedFloat32Array([6.0, 6.5, 0.4, 0.4])
