extends Node

## Two cars, one chase: how well does the car behind drive when the road ahead is not free?
## Plays every ordered pair on the given roads and prints one JSON line of measurements each.
## See tools/run_duel_lab.sh. Args: --shard=0/4 --tracks=akina,usui --seed=1 [--trace=a,b (driver ids)]

const START_WAIT: int = 5
const MAX_SEC: float = 700.0
const BRAKE_ON: float = 0.25
const BRAKE_REST_S: float = 0.8            # off the brakes this long: the next touch is a new braking point
const PAIR_WINDOW_S: float = 1.6           # both cars braking for the same bend
const FOLLOW_M: float = 14.0
const BESIDE_GAP_M: float = 3.2
const BESIDE_LATERAL_M: float = 1.6

var _stage: RaceStage = null
var _jobs: Array[Dictionary] = []
var _job: Dictionary = {}
var _seed: int = 1
var _shard: int = 0
var _shards: int = 1
var _trace: PackedStringArray = []
var _ticks: int = 0
var _time: float = 0.0
var _m: Dictionary = {}
var _braked_at: Array[Dictionary] = [{}, {}]   # last braking point of each car
var _off_brake_s: PackedFloat32Array = [9.0, 9.0]
var _was_bumping: bool = false
var _in_corner: bool = false
var _steer_dir: PackedFloat32Array = [0.0, 0.0]
var _steer_peak: PackedFloat32Array = [0.0, 0.0]


func _ready() -> void:
	var tracks: PackedStringArray = ["akina", "usui", "myogi"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shard="):
			var parts := arg.trim_prefix("--shard=").split("/")
			_shard = int(parts[0])
			_shards = int(parts[1])
		elif arg.begins_with("--tracks="):
			tracks = arg.trim_prefix("--tracks=").split(",")
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--trace="):
			_trace = arg.trim_prefix("--trace=").split(",")
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	var index := 0
	for track in tracks:
		for a in range(WorldSim.drivers.size()):
			for b in range(WorldSim.drivers.size()):
				if a == b:
					continue
				var wanted := _trace.is_empty() or (String(WorldSim.drivers[a].driver_id) == _trace[0] and String(WorldSim.drivers[b].driver_id) == _trace[1])
				if wanted and index % _shards == _shard:
					_jobs.append({"track": track, "a": a, "b": b, "seed": _seed * 1000 + index})
				index += 1
	EventBus.overtake_occurred.connect(func(_slot: int, _kmh: float) -> void: _add("passes", 1.0))
	EventBus.maneuver_triggered.connect(func(slot: int, id: StringName, _key: String) -> void:
		if id == &"wall_hit":
			var brain := _stage.brain_a if slot == 0 else _stage.brain_b
			var car := brain.vehicle
			print("WALL %s %s m=%.0f gap=%.1f move=%d their_move=%.0f curv=%.3f lat=%.1f line=%.1f shift=%.1f wide=%.1f v=%.1f want=%.1f slip=%.0f phase=%s impact=%.1f all_out=%s" % [
				brain.driver_profile.driver_id, _job["track"], car.track_progress_m, brain.opponent.track_progress_m - car.track_progress_m, int(brain.pass_plan.phase), brain.opponent.attack_side, car.current_curvature,
				car.lateral_offset_m, brain._planned_lat(car.track_progress_m), brain._lat_shift, brain._wide_m, car.speed_mps, brain.last_target_speed_mps, car.slip_angle_deg, car.drift_phase_name, car.last_wall_impact_mps, brain.form.all_out])
		if id in [&"outside_pass", &"inside_pass", &"switchback"]:
			_add("attacks", 1.0)
		elif id in [&"understeer", &"cracked"]:
			_add(String(id), 1.0)
	)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)


func _add(key: String, value: float) -> void:
	_m[key] = float(_m.get(key, 0.0)) + value


func _next() -> void:
	if _jobs.is_empty():
		set_physics_process(false)
		get_tree().quit()
		return
	_job = _jobs.pop_front()
	_m = {}
	_time = 0.0
	_braked_at = [{}, {}]
	_off_brake_s = [9.0, 9.0]
	_was_bumping = false
	_in_corner = false
	var rule: RaceRule = null
	for r in WorldSim.rules:
		if r.rule_id == &"sudden_death_downhill":
			rule = r.on_track(WorldSim.get_track_by_id(StringName(String(_job["track"]))))
	rule.enable_dramatic_slowmo = false
	for key: String in WorldSim.rivalry_matrix:
		WorldSim.rivalry_matrix[key] = 0.7
	_stage.start_race(WorldSim.drivers[int(_job["a"])], WorldSim.drivers[int(_job["b"])], rule, int(_job["seed"]))
	_stage.rule_controller.begin_race_immediately()


func _physics_process(delta: float) -> void:
	_ticks += 1
	if _ticks < START_WAIT:
		return
	Engine.time_scale = 1.0
	if _ticks == START_WAIT:
		_next()
		return
	_time += delta
	var ahead := _stage.vehicle_a if _stage.vehicle_a.track_progress_m >= _stage.vehicle_b.track_progress_m else _stage.vehicle_b
	var chaser := _stage.vehicle_b if ahead == _stage.vehicle_a else _stage.vehicle_a
	var brain := _stage.brain_b if chaser == _stage.vehicle_b else _stage.brain_a
	_measure(delta, ahead, chaser, brain)
	if not _trace.is_empty() and _ticks % 12 == 0:
		print("T %.1f %s m=%.0f gap=%.1f lat=%.2f/%.2f v=%.1f/%.1f want=%.1f br=%.2f/%.2f thr=%.2f shift=%.2f move=%d fs=%.2f curv=%.3f slip=%.0f" % [
			_time, brain.driver_profile.driver_id, chaser.track_progress_m, ahead.track_progress_m - chaser.track_progress_m, chaser.lateral_offset_m, ahead.lateral_offset_m, chaser.speed_mps, ahead.speed_mps,
			brain.last_target_speed_mps, chaser.brake_input, ahead.brake_input, chaser.throttle_input, brain._lat_shift, int(brain.pass_plan.phase), chaser.front_slide, chaser.current_curvature, chaser.slip_angle_deg])
	if _stage.rule_controller.state == RaceRuleController.State.RACE_FINISHED or _time > MAX_SEC:
		_m["time_s"] = _time
		_m["walls"] = float(_stage.vehicle_a.wall_hits + _stage.vehicle_b.wall_hits)
		_m["track"] = _job["track"]
		_m["lead"] = String(WorldSim.drivers[int(_job["a"])].driver_id)
		_m["chase"] = String(WorldSim.drivers[int(_job["b"])].driver_id)
		_m["winner"] = _m["lead"] if _stage.rule_controller.winner_slot == 0 else _m["chase"]
		print("DUEL " + JSON.stringify(_m))
		_next()


func _measure(delta: float, ahead: TougeVehicle, chaser: TougeVehicle, brain: AIDriverBrain) -> void:
	if ahead.track_progress_m > _stage.track_query.total_length_m - TrackQueryService.FINISH_RUN_OFF_M:
		return  # past the line everybody just stops
	var gap := ahead.track_progress_m - chaser.track_progress_m
	var apart := absf(ahead.lateral_offset_m - chaser.lateral_offset_m)
	var attacking := brain.pass_plan.is_active()
	var beside := gap < BESIDE_GAP_M and apart > BESIDE_LATERAL_M
	if beside:
		_add("beside_s", delta)
	var bumping := gap < 4.4 and apart < BESIDE_LATERAL_M
	if bumping:
		_add("bump_s", delta)
		if not _was_bumping:
			_add("bumps", 1.0)
			print("BUMP %s > %s %s m=%.0f %.1f m/s move=%d curv=%.3f lat=%.1f/%.1f shift=%.1f brake=%.1f/%.1f want=%.1f v=%.1f gap=%.1f" % [
				brain.driver_profile.driver_id, ahead.driver_profile.driver_id, _job["track"], chaser.track_progress_m, chaser.speed_mps - ahead.speed_mps, int(brain.pass_plan.phase), chaser.current_curvature,
				chaser.lateral_offset_m, ahead.lateral_offset_m, brain._lat_shift, chaser.brake_input, ahead.brake_input, brain.last_target_speed_mps, chaser.speed_mps, gap])
			_m["bump_mps"] = maxf(float(_m.get("bump_mps", 0.0)), chaser.speed_mps - ahead.speed_mps)
	_was_bumping = bumping
	var corner := absf(_stage.track_query.curvature_at(ahead.track_progress_m + 3.0)) > 0.02
	if corner and not _in_corner and beside:
		_add("beside_corners", 1.0)
	_in_corner = corner
	if gap < FOLLOW_M:
		_add("near_s", delta)
		_add("front_slide_s", delta if chaser.front_slide > 0.35 else 0.0)
	for car: TougeVehicle in [ahead, chaser]:
		var i := car.slot_index
		if car.brake_input > BRAKE_ON:
			if _off_brake_s[i] > BRAKE_REST_S and car.speed_mps > 12.0:
				_braked_at[i] = {"t": _time, "m": car.track_progress_m}
				_pair_up(gap, attacking, apart)
			_off_brake_s[i] = 0.0
		else:
			_off_brake_s[i] += delta
		if gap < FOLLOW_M:
			_count_steering(car)


## Both cars have braked for the same bend: who did it first, and where?
func _pair_up(gap: float, attacking: bool, apart: float) -> void:
	if _braked_at[0].is_empty() or _braked_at[1].is_empty() or gap > FOLLOW_M:
		return
	var lead := 0 if _stage.vehicle_a.track_progress_m >= _stage.vehicle_b.track_progress_m else 1
	var dt := float(_braked_at[1 - lead]["t"]) - float(_braked_at[lead]["t"])
	if absf(dt) > PAIR_WINDOW_S:
		return
	if attacking and apart < BESIDE_LATERAL_M:
		return  # wants to pass but is still stuck behind: says nothing about either
	var key := "pass" if attacking else "follow"
	_add(key + "_pairs", 1.0)
	_add(key + "_brake_dt", dt)
	_add(key + "_brake_abs_dt", absf(dt))
	_add(key + "_later", 1.0 if dt > 0.1 else 0.0)
	_add(key + "_brake_dm", float(_braked_at[1 - lead]["m"]) - float(_braked_at[lead]["m"]))   # < 0: the chaser braked earlier on the road
	_braked_at = [{}, {}]


## Swings of the wheel of more than a tenth, on straights: a car that wags.
func _count_steering(car: TougeVehicle) -> void:
	var i := car.slot_index
	if absf(car.current_curvature) > 0.006:
		_steer_dir[i] = 0.0
		return
	var s := car.steer_input
	if _steer_dir[i] == 0.0:
		_steer_dir[i] = 1.0
		_steer_peak[i] = s
	elif (s - _steer_peak[i]) * _steer_dir[i] > 0.0:
		_steer_peak[i] = s
	elif absf(s - _steer_peak[i]) > 0.1:
		_steer_dir[i] = -_steer_dir[i]
		_steer_peak[i] = s
		_add("wags", 1.0)
