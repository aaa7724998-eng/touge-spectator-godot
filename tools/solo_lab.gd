extends Node

## One car alone on the road: is it driven beautifully? Two cars run per process, invisible to each
## other. Writes one CSV row per metre and a corner-by-corner summary. See tools/solo_lab.py.
## --both-ways: the first driver twice, once sliding wherever the car can and once never (tools/learn_slides.py).
## Args: --track=akina --cars=0,1 --direction=0|1 --out=dir [--gutter: hook the drain in every hairpin]

const COLUMNS: String = "m,t,lat,line,v,target,slip,want_slip,steer,yaw,throttle,brake,use,front_slide,rear_slide,curv,line_curv,width,phase,gutter,assist,front_wear,rear_wear,tire_temp,brake_temp"
const START_WAIT: int = 5
const MAX_SEC: float = 700.0

var _stage: RaceStage = null
var _cars: PackedInt32Array = [0, 1]
var _direction: int = 0
var _out: String = "build/solo"
var _track: TougeTrackData = null
var _always_gutter: bool = false
var _both_ways: bool = false
var _laps: PackedStringArray = []
var _parts: Array = []
var _ticks: int = 0
var _time: float = 0.0
var _rows: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray()]
var _last_m: PackedInt32Array = [-1, -1]
var _done_at: PackedFloat32Array = [0.0, 0.0]


func _ready() -> void:
	_track = WorldSim.tracks[0]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cars="):
			var ids := arg.trim_prefix("--cars=").split(",")
			_cars = [int(ids[0]), int(ids[1])]
		elif arg.begins_with("--direction="):
			_direction = int(arg.trim_prefix("--direction="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--track="):
			_track = WorldSim.get_track_by_id(StringName(arg.trim_prefix("--track=")))
		elif arg.begins_with("--parts="):
			_parts = Array(arg.trim_prefix("--parts=").split("/"))   # one set of setup parts per car: A,B/C
		elif arg.begins_with("--laps="):
			_laps = arg.trim_prefix("--laps=").split(",")   # what each of them has practised (merge_four_wheel.py --bins)
		elif arg == "--both-ways":
			_both_ways = true
		elif arg == "--gutter":
			_always_gutter = true
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)


func _start() -> void:
	var rule := WorldSim.rules[3].on_track(_track)
	rule.direction = _direction as RaceRule.Direction
	rule.enable_dramatic_slowmo = false
	if _both_ways:
		_cars[1] = _cars[0]
	if not _parts.is_empty():
		# The same car twice with different parts.
		var car := WorldSim.get_vehicle_by_id(WorldSim.drivers[_cars[0]].default_vehicle_id)
		car.setups = {}
	_stage.start_race(WorldSim.drivers[_cars[0]], WorldSim.drivers[_cars[1]], rule, 5, false)
	for brain: AIDriverBrain in [_stage.brain_a, _stage.brain_b]:
		brain.opponent = null
	for i in range(_parts.size()):
		var car: TougeVehicle = [_stage.vehicle_a, _stage.vehicle_b][i]
		car.vehicle_spec = car.vehicle_spec.with_parts(Array((_parts[i] as String).split(",", false)))
	for i in range(_laps.size()):
		([_stage.brain_a, _stage.brain_b][i] as AIDriverBrain).drift_plan.learn(FileAccess.get_file_as_bytes(_laps[i]))
	if _both_ways:
		var a := _stage.brain_a
		a.drift_plan = DriftPlan.for_driver(_stage.track_query, a.driver_profile, _stage.vehicle_a.vehicle_spec, a._line, true)
		a._survey_road()
		_stage.brain_b.drift_plan = DriftPlan.new()
		_stage.brain_b._survey_road()
	_stage.vehicle_a.collision_layer = 2
	_stage.vehicle_b.collision_layer = 4
	_stage.rule_controller.begin_race_immediately()


func _physics_process(delta: float) -> void:
	_ticks += 1
	if _ticks < START_WAIT:
		return
	if _ticks == START_WAIT:
		_start()
		return
	_time += delta
	var finish := _stage.track_query.total_length_m - TrackQueryService.FINISH_RUN_OFF_M
	for i in range(2):
		var brain := _stage.brain_a if i == 0 else _stage.brain_b
		if _done_at[i] > 0.0:
			continue
		if _always_gutter:
			var ahead := _stage.track_query.get_max_abs_curvature_ahead(brain.vehicle.track_progress_m, 0.0, 60.0)
			brain.evaluator.active_maneuver = &"gutter_hook" if TrackQueryService.hairpin_factor(float(ahead["abs_curvature"])) > 0.5 else &""
			brain.evaluator.maneuver_timer = 1.0
			brain.evaluator.cooldown_timer = 9.0
		var at := int(brain.vehicle.track_progress_m)
		if at > _last_m[i]:
			_last_m[i] = at
			_rows[i].append(_row(brain, at))
		if brain.vehicle.track_progress_m >= finish:
			_done_at[i] = _time
			_stage.rule_controller.process_mode = Node.PROCESS_MODE_DISABLED  # the other one drives on
	if (_done_at[0] > 0.0 and _done_at[1] > 0.0) or _time > MAX_SEC:
		_finish()


func _row(brain: AIDriverBrain, at: int) -> String:
	var car := brain.vehicle
	var query := _stage.track_query
	var line := brain._line
	var yaw := -car.angular_velocity.dot(car.global_transform.basis.y)
	var values: Array = [
		car.track_progress_m, _time, car.lateral_offset_m, brain._planned_lat(car.track_progress_m), car.speed_mps, brain.last_target_speed_mps,
		car.slip_angle_deg, car.target_slip_angle_deg, car.steer_input, yaw, car.throttle_input, car.brake_input, car.grip_use,
		car.front_slide, car.rear_slide, query.curvature_at(at), query.line_curvature_at(at, line), float(query.sample_at(at)["width"]),
		car.drift_phase_name, brain._gutter_weight, 0.0,
		car.tires.front_wear, car.tires.rear_wear, car.tires.tire_temp, car.tires.brake_temp,
	]
	var cells := PackedStringArray()
	for value: Variant in values:
		cells.append("%.4f" % value if value is float else str(value))
	return ",".join(cells)


func _finish() -> void:
	set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out))
	for i in range(2):
		var id := String(WorldSim.drivers[_cars[i]].driver_id)
		if _both_ways:
			id += ["_slide", "_grip"][i]
		var file := FileAccess.open("res://%s/%s_%s_%s.csv" % [_out, id, _track.track_id, "dh" if _direction == 0 else "uh"], FileAccess.WRITE)
		file.store_line(COLUMNS)
		for row in _rows[i]:
			file.store_line(row)
		file.close()
		print("SOLO %s %s %s: %.2f s, wall hits %d" % [id, _track.track_id, "downhill" if _direction == 0 else "uphill", _done_at[i], [_stage.vehicle_a, _stage.vehicle_b][i].wall_hits])
	if _both_ways:
		var bends := PackedStringArray()
		for bend in _stage.brain_a.drift_plan.bends:
			bends.append("%d,%d" % [bend.x, bend.y])
		var list := FileAccess.open("res://%s/%s_%s_%s.bends" % [_out, WorldSim.drivers[_cars[0]].driver_id, _track.track_id, "dh" if _direction == 0 else "uh"], FileAccess.WRITE)
		list.store_string("\n".join(bends))
		list.close()
	get_tree().quit()
