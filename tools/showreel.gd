extends Node

## Films a piece of the app as numbered pictures (needs a display, e.g. xvfb; ffmpeg makes the film).
## Args: --out=DIR --pair=fujiwara,nakazato --track=akina --seconds=12
##   --screens: hub, versus, tape. Otherwise a race: --from=1500 waits (drawing nothing) until the leader is there.
##     --rule=1: which of the road's rules. --log: where both are, every two seconds
##   --drive: the test drive of the new car, from the hub's button on. --mode=2 one camera (BroadcastDirector.CameraMode).
##     --way=1: the way to drive (RaceStage.TEST_DRIVES). --notes=irohazaka_dh_ae86_drift: other notes than the buttons'. --seed=12: which drive
##   --cut_in: shows the panel for a pass at once, passed or not (to look at the panel).
## Run with --fixed-fps 30.

var _args: Dictionary = {}
var _frame: int = 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	ThermalGovernor.process_mode = Node.PROCESS_MODE_DISABLED   # a slow computer is not a hot phone
	var stage := RaceStage.new()
	add_child(stage)
	var ids := String(_args.get("pair", "fujiwara,nakazato")).split(",")
	var a := WorldSim.get_driver_by_id(StringName(ids[0]))
	var b := WorldSim.get_driver_by_id(StringName(ids[1]))
	var rules := WorldSim.get_rules_for(WorldSim.get_track_by_id(StringName(_args.get("track", "akina"))))
	var rule := rules[int(_args.get("rule", "0")) % rules.size()]
	WorldSim.auto_challenges_enabled = false
	if _args.has("screens"):
		await _film(2.5)
		stage.game_flow.open_vs_cutin(a, b, rule, "RIVALRY_REASON_REVENGE")
		await _film(4.2)
		stage.game_flow.open_tale_of_tape(true)
		await _film(2.5)
	elif _args.has("drive"):
		if _args.has("hub"):
			await _film(1.0)
		stage.game_flow.hub_screen.test_drive_pressed.emit()
		if _args.has("notes"):
			stage.start_test_drive("res://resources/notes/%s.tres" % _args["notes"])
		if _args.has("seed"):                    # which drive of somebody who chooses
			stage.vehicle_a._person_rng = RandomNumberGenerator.new()
			stage.vehicle_a._person_rng.seed = int(_args["seed"])
			stage.vehicle_b._person_rng = RandomNumberGenerator.new()
			stage.vehicle_b._person_rng.seed = int(_args["seed"]) + 1000
		if _args.has("way"):
			stage.test_hud.way_pressed.emit(int(_args["way"]))
		if _args.has("mode"):
			stage.broadcast_director.set_mode(int(_args["mode"]) as BroadcastDirector.CameraMode)
		if _args.has("log"):
			EventBus.car_knocked.connect(func(slot: int, strength: float) -> void: print("LOG knock %d %.2f at %.0f m" % [slot, strength, stage.vehicle_a.track_progress_m]))
		RenderingServer.render_loop_enabled = false     # nobody looks yet: ten times as fast. Needs --fixed-fps
		while stage.vehicle_a.track_progress_m < float(_args.get("from", "0")):
			await get_tree().process_frame
			if _args.has("log") and stage.vehicle_a.nerves != null and Engine.get_process_frames() % 60 == 0:      # where is something worth filming?
				var car_a := stage.vehicle_a
				var car_b := stage.vehicle_b
				print("LOG %.0f s: front %.0f m tense %.2f%s | behind %.0f m tense %.2f%s | gap %.2f" % [car_a.note_driver.car.z[RealCar.TIME], car_a.track_progress_m, car_a.nerves.level, " SAVES" if car_a.note_driver.is_on_their_own else "", car_b.track_progress_m, car_b.nerves.level, " SAVES" if car_b.note_driver.is_on_their_own else "", minf(car_b.nerves.ahead_s, car_a.nerves.ahead_s) * (1.0 if car_b.nerves.ahead_s < INF else -1.0)])
		RenderingServer.render_loop_enabled = true
		await _film(float(_args.get("seconds", "12")))
	else:
		stage.start_race(a, b, rule, int(_args.get("seed", "3")), false)
		stage.rule_controller.start_match(rule, stage.track_query, stage.vehicle_a, stage.vehicle_b)
		if _args.has("log"):
			EventBus.maneuver_triggered.connect(func(slot: int, id: StringName, _key: String) -> void:
				print("LOG told %d %s at %d, gap %.1f" % [slot, id, stage.vehicle_a.track_progress_m, stage.vehicle_a.track_progress_m - stage.vehicle_b.track_progress_m]))
		get_viewport().disable_3d = true
		stage.hud.visible = false
		var from := float(_args.get("from", "0"))
		while maxf(stage.vehicle_a.track_progress_m, stage.vehicle_b.track_progress_m) < from:
			await get_tree().process_frame
			if _args.has("log") and Engine.get_process_frames() % 60 == 0:
				print("LOG %d %d" % [stage.vehicle_a.track_progress_m, stage.vehicle_b.track_progress_m])
			elif Engine.get_process_frames() % 300 == 0:
				print("SHOWREEL at %.0f m, state %d, %d s" % [stage.vehicle_a.track_progress_m, stage.rule_controller.state, Time.get_ticks_msec() / 1000])
		get_viewport().disable_3d = false
		stage.hud.visible = true
		for _i in range(4):
			await get_tree().process_frame
		if _args.has("cut_in"):
			stage.hud._on_overtake(0, 90.0)
		await _film(float(_args.get("seconds", "12")))
	print("SHOWREEL %d pictures" % _frame)
	get_tree().quit()


func _film(seconds: float) -> void:
	for _i in range(int(seconds * 30.0)):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [_args["out"], _frame], 0.92)
		_frame += 1
		await get_tree().process_frame
