extends Node

## Pictures of what headless runs cannot see. Needs a display (xvfb-run will do):
##   godot --path . --resolution 1080x2400 res://tools/look.tscn -- --out=build/look --what=cars|ui|road
##   cars: every car from three sides (--cars=ae86,r32 for some). ui: every screen (--pair=fujiwara,nakazato).
##   road: --track=akina --at=300,900 from behind a car standing there.

const VIEWS: Dictionary = {"front": Vector3(-3.4, 1.15, -4.6), "back": Vector3(3.3, 1.5, 4.7), "side": Vector3(-6.4, 0.75, 0.0)}

var _args: Dictionary = {}
var _out: String = "build/look"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	_out = String(_args.get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	WorldSim.persistence_enabled = false
	WorldSim.auto_challenges_enabled = false
	match String(_args.get("what", "cars")):
		"cars": await _show_cars()
		"ui": await _show_screens()
		"road": await _show_road()
	get_tree().quit()


func _shoot(picture: String, frames: int = 6) -> void:
	var drawing := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = true
	for _i in range(frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = drawing
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, picture])
	print("LOOK ", picture)


func _show_cars() -> void:
	var room := Node3D.new()
	add_child(room)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.36, 0.52)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.1
	world.environment = env
	room.add_child(world)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	moon.light_energy = 1.35
	moon.light_color = Color(0.78, 0.85, 1.0)
	moon.shadow_enabled = true
	room.add_child(moon)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mesh.mesh = plane
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.10, 0.11, 0.14)
	floor_mesh.material_override = grey
	floor_mesh.position.y = -0.31
	room.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.fov = 34.0
	room.add_child(camera)
	camera.current = true
	var wanted := String(_args.get("cars", "")).split(",", false)
	for spec in WorldSim.vehicles:
		if not wanted.is_empty() and not wanted.has(String(spec.silhouette_type)):
			continue
		var built := ProceduralCarMesh.build_car_visuals(spec)
		var car: Node3D = built["root"]
		room.add_child(car)
		(built["headlight_rig"] as Node3D).visible = _args.has("lights")
		for view: String in VIEWS:
			camera.position = VIEWS[view]
			camera.look_at(Vector3(0.0, 0.28, 0.0))
			await _shoot("car_%s_%s" % [spec.silhouette_type, view])
		car.queue_free()


func _make_stage() -> RaceStage:
	var stage := RaceStage.new()
	add_child(stage)
	return stage


func _show_screens() -> void:
	var stage := _make_stage()
	var ids := String(_args.get("pair", "fujiwara,nakazato")).split(",")
	var a := WorldSim.get_driver_by_id(StringName(ids[0]))
	var b := WorldSim.get_driver_by_id(StringName(ids[1]))
	var track := WorldSim.tracks[0]
	for t in WorldSim.tracks:
		if String(t.track_id) == String(_args.get("track", "akina")):
			track = t
	var rule := WorldSim.get_rules_for(track)[0]
	await _shoot("ui_1_hub", 30)
	stage.game_flow.hub_screen._set_tab(true)
	await _shoot("ui_2_custom")
	stage.game_flow.open_vs_cutin(a, b, rule, "RIVALRY_REASON_REVENGE")
	await _shoot("ui_3_versus", 60)
	stage.game_flow.open_tale_of_tape(true)
	stage.game_flow.tape_screen._on_advise(0)
	await _shoot("ui_4_tape", 40)
	stage.start_race(a, b, rule, 1)
	stage.rule_controller.start_match(rule, stage.track_query, stage.vehicle_a, stage.vehicle_b)
	var from := Time.get_ticks_msec()
	await _shoot("ui_5_grid", 20)
	for _i in range(int(_args.get("race_frames", "500"))):
		await get_tree().process_frame
	await _shoot("ui_6_race", 1)
	stage.hud._cut_in.play(stage.vehicle_a, LocaleManager.tr_key("MOVE_PASSED"), true, true)
	stage.hud._cut_in._age_s = 0.5
	await _shoot("ui_6b_cutin", 2)
	stage.hud._cut_in.reset()
	var duel := stage.vehicle_a.duel
	var next := duel._get_corner(duel._m)
	duel._ask(duel._leader(), 1 - duel._leader(), next)
	duel.strategist.till_m = duel._m + 60.0
	await _shoot("ui_6f_question", 24)
	duel.answer(Calls.get_answer_to(duel.strategist.theirs, not duel.strategist.attacks))
	await _shoot("ui_6g_calls", 12)
	stage.hud._calls.reset()
	SimClock.reset_immediate()
	stage.hud._talk.begin_race(a, b)
	stage.hud._talk.hear_pass(0)
	Jukebox.song_started.emit("Grand Prix", "Mega NRG Man")
	await _shoot("ui_6c_talk", 14)
	EventBus.last_spurt_started.emit(1, 9.0)
	await _shoot("ui_6d_spurt", 12)
	await _shoot("ui_6e_last_words", 58)
	print("LOOK race frames took ", Time.get_ticks_msec() - from, " ms")
	stage.hud.set_hud_active(false)
	var summary := stage.stats_tracker.get_summary()
	summary["advice"] = {"driver": a, "calls": 7, "right": 4, "wrong": 1}
	WorldSim.note_advised_race(a.driver_id, true, 7, 4)
	stage.game_flow.show_post_race(a, b, summary)
	await _shoot("ui_7_result", 60)


func _show_road() -> void:
	var stage := _make_stage()
	RenderingServer.render_loop_enabled = false    # needs --fixed-fps; _shoot turns it on for its frames
	for t in WorldSim.tracks:
		if String(t.track_id) == String(_args.get("track", "akina")):
			stage.stage_matchup_preview(WorldSim.drivers[0], WorldSim.drivers[1], WorldSim.get_rules_for(t)[0])
	stage.game_flow._hide_all()
	stage.set_process(false)
	stage.broadcast_director.set_process(false)
	stage.broadcast_director.set_physics_process(false)
	if _args.has("mark"):      # --mark=House|Torii|Bridge: that landmark, from the road
		var stands := stage.track_builder.find_child(String(_args["mark"]), true, false) as Node3D
		if stands == null:
			print("LOOK no ", _args["mark"])
			return
		var there := float(stage.track_query.project_world_point(stands.global_position)["distance_m"])
		var eye := stage.active_camera
		eye.global_position = stage.track_query.point_at(there - 17.0, 0.0) + Vector3.UP * 3.0
		eye.look_at(stands.global_position + Vector3.UP * 2.0)
		eye.reset_physics_interpolation()
		print("LOOK %s at %d m" % [_args["mark"], int(there)])
		await _shoot("road_%s_%s" % [_args.get("track", "akina"), _args["mark"]], 8)
		return
	for text in String(_args.get("at", "300,900")).split(","):
		var at := float(text)
		stage.vehicle_a.place_on_track(at, -1.2)
		stage.vehicle_b.place_on_track(at + 9.0, 1.2)
		for _i in range(10):
			await get_tree().physics_frame
		var way := stage.track_query.tangent_at(at)
		var beside := way.cross(Vector3.UP).normalized()
		var camera := stage.active_camera
		camera.global_position = stage.track_query.point_at(at, 0.0) - way * 7.5 + Vector3.UP * 2.6 + beside * 1.0
		camera.look_at(stage.track_query.point_at(at + 14.0, 0.0) + Vector3.UP * 0.8)
		camera.reset_physics_interpolation()
		await _shoot("road_%s_%d" % [_args.get("track", "akina"), int(at)], 8)
		print("LOOK draws %d, triangles %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
