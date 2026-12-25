extends SceneTree

## Headless Touge Race Quality Gate Verifier
## Usage:
##   godot --headless --path . --fixed-fps 120 --script res://tools/qa_race_verifier.gd -- --json-out=build/qa_race_report.json [--seeds=2] [--shard=0/4]

const FINISH_MARGIN_M: float = 60.0
const MAX_SIM_SECONDS: float = 155.0
const MAX_HEIGHT_ERR_M: float = 4.0
const STUCK_SPEED_MPS: float = 2.5
const STUCK_TIMEOUT_S: float = 3.0
const STUCK_GRACE_S: float = 2.5

const SPIN_HEADING_ERR_DEG: float = 72.0
const SPIN_SLIP_DEG: float = 62.0
const SPIN_SLIP_SUSTAIN_S: float = 0.35
const SPIN_REV_SPEED_MPS: float = -1.0

const WALL_DEBOUNCE_S: float = 1.2
const WALL_CRAWL_KMH: float = 40.0        # after a crash the car scrapes along until it is free:
const WALL_CRAWL_S: float = 3.0           # one crash, not three brushes
const WALL_HARD_LAT_VEL_MPS: float = 4.5
const WALL_HARD_SPEED_DROP_KMH: float = 18.0
const WALL_MINOR_BUDGET: int = 2

const STRAIGHT_CURV_MAX: float = 0.008
const STRAIGHT_SPEED_MIN_KMH: float = 60.0
const STEER_REV_DELTA_MIN: float = 0.08
const STEER_REV_WINDOW_S: float = 3.0
# Five corrections in 3 s is pulling out to pass on a 60 m leg between hairpins; six is snaking.
const STEER_REV_RATE_MAX: float = 1.8
# Drift drivers balance the car on the wheel in a close fight (rally style): busy hands are the point.
const STEER_REV_RATE_MAX_RALLY: float = 3.0
const STEER_MEAN_RATE_MAX: float = 1.8

const CORNER_CURV_MIN: float = 0.016
const CORNER_SPEED_MIN_KMH: float = 35.0
const DRIFT_P90_MIN_DEG: float = 14.0
const DRIFT_P90_MAX_DEG: float = 38.0
const DRIFT_MAX_MIN_DEG: float = 16.0
const DRIFT_MAX_MAX_DEG: float = 45.0
const GRIP_MEDIAN_MAX_DEG: float = 8.0
const GRIP_P90_MAX_DEG: float = 12.5
const DRIFT_VS_GRIP_MEAN_GAP_DEG: float = 6.0

const MIN_AVG_SPEED_DH_KMH: float = 65.0
const MIN_AVG_SPEED_UH_KMH: float = 58.0
const MIN_AVG_SPEED_HAIRPINS_KMH: float = 60.0  # Irohazaka: eleven hairpins
const MAX_FIGHT_BRUSHES: int = 4               # leaning on each other near the barrier is part of it
const FIGHT_GAP_M: float = 8.0
const MAX_FINISH_TIME_RATIO: float = 1.28

const MATCHUPS: Array = [
	["fujiwara", "nakazato"],
	["fujiwara", "shingo"],
	["fujiwara", "kogashiwa"],
	["nakazato", "kogashiwa"],
	["shingo", "nakazato"],
]

var _event_bus: Node = null
var _sim_clock: Node = null
var _locale_manager: Node = null
var _thermal_governor: Node = null
var _world_sim: Node = null

var _stage: Node = null
var _json_out_path: String = "build/qa_race_report.json"
var _seed_list: Array[int] = [101, 202]
var _scenarios: Array[Dictionary] = []
var _shard: int = 0
var _shard_count: int = 1
var _current_idx: int = -1
var _results: Array[Dictionary] = []

enum Phase { BOOT, INIT_STAGE, WAIT_STAGE, RUN_SCENARIO, FINALIZE, DONE }
var _phase: Phase = Phase.BOOT
var _wait_frames: int = 0

# Active scenario tracking
var _active_scenario: Dictionary = {}
var _sim_time: float = 0.0
var _car_stats: Array[Dictionary] = []
var _start_race_supports_seed: bool = false
var _start_race_supports_gamble: bool = false
var _rule_finished_seen: bool = false
var _target_time_scale: float = 1.0


func _initialize() -> void:
	_parse_args()
	_bootstrap_autoloads()
	var has_fixed_fps := false
	for arg in OS.get_cmdline_args():
		if arg == "--fixed-fps" or arg.begins_with("--fixed-fps="):
			has_fixed_fps = true
			break
	if not has_fixed_fps:
		Engine.physics_ticks_per_second = 720
		Engine.max_physics_steps_per_frame = 64
		_target_time_scale = 6.0
	if _sim_clock != null:
		_sim_clock.call("set_enabled", false)
		_sim_clock.set_process(false)
	Engine.time_scale = _target_time_scale
	Engine.max_fps = 0
	if _world_sim != null:
		_world_sim.set("auto_challenges_enabled", false)
		_world_sim.set_process(false)
	_build_scenarios()
	print("=== Touge Headless Race Quality Gate ===")
	print("Seeds: %s | Scenarios: %d | TimeScale: %.1fx | JSON: %s" % [str(_seed_list), _scenarios.size(), _target_time_scale, _json_out_path])


func _parse_args() -> void:
	var user_args := OS.get_cmdline_user_args()
	var seed_count := 2
	for arg in user_args:
		if arg.begins_with("--json-out="):
			_json_out_path = arg.substr("--json-out=".length()).strip_edges()
		elif arg.begins_with("--shard="):
			var parts := arg.trim_prefix("--shard=").split("/")
			_shard = int(parts[0])
			_shard_count = maxi(1, int(parts[1]))
		elif arg.begins_with("--seeds="):
			var n := int(arg.substr("--seeds=".length()).strip_edges())
			if n >= 1:
				seed_count = mini(n, 20)
	_seed_list.clear()
	for i in range(seed_count):
		_seed_list.append((i + 1) * 101)


func _bootstrap_autoloads() -> void:
	var defs := [
		["EventBus", "res://src/autoload/event_bus.gd"],
		["SimClock", "res://src/autoload/sim_clock.gd"],
		["LocaleManager", "res://src/autoload/locale_manager.gd"],
		["ThermalGovernor", "res://src/autoload/thermal_governor.gd"],
		["WorldSim", "res://src/autoload/world_sim.gd"],
	]
	for d in defs:
		var node_name: String = d[0]
		var script_path: String = d[1]
		var existing := root.get_node_or_null(node_name)
		if existing == null:
			var scr := load(script_path) as Script
			var inst := Node.new()
			inst.name = node_name
			inst.set_script(scr)
			root.add_child(inst)
			existing = inst
		match node_name:
			"EventBus":
				_event_bus = existing
			"SimClock":
				_sim_clock = existing
			"LocaleManager":
				_locale_manager = existing
			"ThermalGovernor":
				_thermal_governor = existing
			"WorldSim":
				_world_sim = existing


func _build_scenarios() -> void:
	_scenarios.clear()
	for seed_val in _seed_list:
		for pair in MATCHUPS:
			for dir_val in [0, 1]:  # 0=DOWNHILL, 1=UPHILL
				_scenarios.append({
					"id": "%s_vs_%s_%s_s%d" % [pair[0], pair[1], ("DH" if dir_val == 0 else "UH"), seed_val],
					"driver_a_id": StringName(pair[0]),
					"driver_b_id": StringName(pair[1]),
					"direction": dir_val,
					"rule_path": "res://resources/rules/standing_start.tres",
					"is_full_course": true,
					"seed": seed_val,
				})
	# Every other road, one way each
	# (from the paths: the catalogue itself is only loaded once the tree runs)
	var roads: Array = (_world_sim.get_script() as Script).get_script_constant_map()["TRACK_PATHS"]
	for t in range(1, roads.size()):
		for pair in MATCHUPS:
			_scenarios.append({
				"id": "%s_vs_%s_%s" % [pair[0], pair[1], String(roads[t]).get_file().get_basename()],
				"driver_a_id": StringName(pair[0]),
				"driver_b_id": StringName(pair[1]),
				"direction": 0,
				"track": t,
				"rule_path": "res://resources/rules/standing_start.tres",
				"is_full_course": true,
				"seed": _seed_list[0],
			})
	# Staggered Cat-and-Mouse rule verification runs
	for dir_val in [0, 1]:
		var rp := "res://resources/rules/sudden_death_downhill.tres" if dir_val == 0 else "res://resources/rules/sudden_death_uphill.tres"
		_scenarios.append({
			"id": "sudden_death_fujiwara_vs_nakazato_%s_s101" % ("DH" if dir_val == 0 else "UH"),
			"driver_a_id": &"fujiwara",
			"driver_b_id": &"nakazato",
			"direction": dir_val,
			"rule_path": rp,
			"is_full_course": false,
			"seed": 101,
		})
	if _shard_count > 1:
		var mine: Array[Dictionary] = []
		for i in range(_shard, _scenarios.size(), _shard_count):
			mine.append(_scenarios[i])
		_scenarios = mine


func _physics_process(delta: float) -> bool:
	match _phase:
		Phase.BOOT:
			# Wait 1 physics frame so bootstrapped autoload _ready() runs
			_phase = Phase.INIT_STAGE
		Phase.INIT_STAGE:
			var main_scene := load("res://scenes/main.tscn") as PackedScene
			if main_scene == null:
				push_error("QA: Failed to load res://scenes/main.tscn")
				quit(2)
				return true
			_stage = main_scene.instantiate()
			root.add_child(_stage)
			_wait_frames = 3
			_phase = Phase.WAIT_STAGE
		Phase.WAIT_STAGE:
			_wait_frames -= 1
			if _wait_frames <= 0:
				_prepare_stage_for_qa()
				_start_next_scenario()
		Phase.RUN_SCENARIO:
			_step_scenario(delta)
		Phase.FINALIZE:
			_write_and_print_report()
			_phase = Phase.DONE
		Phase.DONE:
			return true
	return false


func _prepare_stage_for_qa() -> void:
	# Disable visual-only nodes to maximize deterministic headless throughput
	var hud := _stage.get("hud") as Node
	if hud != null:
		hud.set_process(false)
		hud.set_physics_process(false)
		if hud is CanvasLayer:
			(hud as CanvasLayer).visible = false
	var bd := _stage.get("broadcast_director") as Node
	if bd != null:
		bd.set_process(false)
		bd.set_physics_process(false)
	var fc := _stage.get("game_flow") as Node
	if fc != null:
		fc.set_process(false)
		fc.set_physics_process(false)
		if fc is CanvasLayer:
			(fc as CanvasLayer).visible = false
	if _sim_clock != null:
		_sim_clock.call("set_enabled", false)
		_sim_clock.set_process(false)
	Engine.time_scale = _target_time_scale
	Engine.max_fps = 0

	# Inspect start_race signature for compatibility with both pre- and post-refactor code
	for m in _stage.get_method_list():
		if str(m["name"]) == "start_race":
			var argc: int = (m["args"] as Array).size()
			_start_race_supports_seed = (argc >= 4)
			_start_race_supports_gamble = (argc >= 5)
			break


func _start_next_scenario() -> void:
	_current_idx += 1
	if _current_idx >= _scenarios.size():
		_phase = Phase.FINALIZE
		return

	_active_scenario = _scenarios[_current_idx]
	var da = _world_sim.call("get_driver_by_id", _active_scenario["driver_a_id"])
	var db = _world_sim.call("get_driver_by_id", _active_scenario["driver_b_id"])
	var base_rule := load(str(_active_scenario["rule_path"])) as Resource
	var rule := base_rule.duplicate() as Resource
	rule.set("direction", int(_active_scenario["direction"]))
	rule = rule.call("on_track", (_world_sim.get("tracks") as Array)[int(_active_scenario.get("track", 0))])
	_active_scenario["direction"] = int(rule.get("direction"))  # some roads are raced one way only
	rule.set("enable_dramatic_slowmo", false)

	var seed_val := int(_active_scenario["seed"])
	if _start_race_supports_gamble:
		_stage.call("start_race", da, db, rule, seed_val, false)
	elif _start_race_supports_seed:
		_stage.call("start_race", da, db, rule, seed_val)
	else:
		_stage.call("start_race", da, db, rule)

	# Ensure deterministic RNG seeds on brains even on older start_race signatures
	var ba := _stage.get("brain_a") as Node
	var bb := _stage.get("brain_b") as Node
	if ba != null and ba.get("_rng") is RandomNumberGenerator:
		(ba.get("_rng") as RandomNumberGenerator).seed = seed_val * 31 + 1
	if bb != null and bb.get("_rng") is RandomNumberGenerator:
		(bb.get("_rng") as RandomNumberGenerator).seed = seed_val * 31 + 2

	# Disable slow-mo again in case start_race re-enabled SimClock
	if _sim_clock != null:
		_sim_clock.call("set_enabled", false)
		_sim_clock.set_process(false)
	Engine.time_scale = _target_time_scale

	var rc := _stage.get("rule_controller") as Node
	if rc != null and rc.has_method("begin_race_immediately"):
		rc.call("begin_race_immediately")

	_sim_time = 0.0
	_rule_finished_seen = false
	_car_stats = [_make_car_stat(da), _make_car_stat(db)]
	_phase = Phase.RUN_SCENARIO


func _make_car_stat(driver: Resource) -> Dictionary:
	return {
		"driver_id": String(driver.get("driver_id")),
		"preferred_style": int(driver.get("preferred_style")),
		"drifts_downhill_only": bool(driver.get("drifts_downhill_only")),
		"finished": false,
		"finish_time_s": -1.0,
		"final_progress_m": 0.0,
		"nan_detected": false,
		"off_track_fall": false,
		"stuck_timeout": false,
		"stuck_timer_s": 0.0,
		"unforced_spins": 0,
		"gamble_spins": 0,
		"spin_slip_timer_s": 0.0,
		"in_spin_cooldown_s": 0.0,
		"wall_hard_impacts": 0,
		"wall_minor_brushes": 0,
		"wall_fight_brushes": 0,
		"wall_debounce_s": 0.0,
		"speed_history": [],  # Array of [t, kmh] over last 0.2s
		"straight_steer_samples": 0,
		"straight_steer_rate_sum": 0.0,
		"prev_steer_tick": 0.0,
		"prev_steer": 0.0,
		"prev_steer_dir": 0,
		"steer_rev_times": [],  # timestamps of reversals on straights
		"peak_steer_rev_rate": 0.0,
		"peak_steer_rev_at": "",
		"peak_steer_rev_fight": 0.0,
		"last_fight_s": -99.0,
		"corner_slips": [],
		"max_slip_deg": 0.0,
		"speed_sum_kmh": 0.0,
		"speed_samples": 0,
		"violations": [],
	}


func _step_scenario(delta: float) -> void:
	_sim_time += delta
	var query := _stage.get("track_query") as Node
	var total_len := float(query.get("total_length_m"))
	var target_finish_m := total_len - FINISH_MARGIN_M
	var rc := _stage.get("rule_controller") as Node
	if rc != null and int(rc.get("state")) == 4:  # RaceRuleController.State.RACE_FINISHED
		_rule_finished_seen = true

	var vehicles: Array[RigidBody3D] = [_stage.get("vehicle_a") as RigidBody3D, _stage.get("vehicle_b") as RigidBody3D]
	var both_finished := true
	var any_fatal := false

	for i in range(2):
		var v: RigidBody3D = vehicles[i]
		var st: Dictionary = _car_stats[i]
		if v == null:
			continue

		if bool(st["finished"]) and bool(_active_scenario["is_full_course"]):
			continue

		var pos: Vector3 = v.global_position
		if is_nan(pos.x) or is_nan(pos.y) or is_nan(pos.z) or is_inf(pos.x) or is_inf(pos.y) or is_inf(pos.z):
			st["nan_detected"] = true
			_record_violation(st, "NAN_POSITION", 0.0, "N/A", 0.0, 0.0, 0.0)
			any_fatal = true
			continue

		var prog := float(v.get("track_progress_m"))
		var lat := float(v.get("lateral_offset_m"))
		var spd_mps := float(v.get("speed_mps"))
		var spd_kmh := float(v.get("speed_kmh"))
		var slip_deg := float(v.get("slip_angle_deg"))
		var abs_slip := absf(slip_deg)
		var steer := float(v.get("steer_input"))
		var gamble_val = v.get("is_gamble_active")
		var is_gamble := bool(gamble_val) if gamble_val != null else false

		var proj: Dictionary = query.call("project_world_point", pos, prog)
		var sample: Dictionary = proj["sample"]
		var h_err := float(proj["height_error_m"])
		var curv := absf(float(sample["curvature"]))
		var sec_res = sample["sector"]
		var sec_name := String(sec_res.get("name_key")) if sec_res != null else "UNKNOWN"
		var pct := (prog / maxf(total_len, 1.0)) * 100.0

		var fwd: Vector3 = -v.global_transform.basis.z
		var fwd_h := Vector3(fwd.x, 0.0, fwd.z)
		var tan_v: Vector3 = sample["tangent"]
		var tan_h := Vector3(tan_v.x, 0.0, tan_v.z)
		var heading_err_deg := 0.0
		if fwd_h.length_squared() > 0.0001 and tan_h.length_squared() > 0.0001:
			heading_err_deg = rad_to_deg(acos(clampf(fwd_h.normalized().dot(tan_h.normalized()), -1.0, 1.0)))
		var fwd_speed: float = v.linear_velocity.dot(fwd)

		st["final_progress_m"] = maxf(float(st["final_progress_m"]), prog)
		st["speed_sum_kmh"] = float(st["speed_sum_kmh"]) + spd_kmh
		st["speed_samples"] = int(st["speed_samples"]) + 1
		st["max_slip_deg"] = maxf(float(st["max_slip_deg"]), abs_slip)

		# Off-track fall check
		if absf(h_err) > MAX_HEIGHT_ERR_M:
			st["off_track_fall"] = true
			_record_violation(st, "OFF_TRACK_FALL", pct, sec_name, spd_kmh, abs_slip, heading_err_deg)
			any_fatal = true
			continue

		# Stuck check
		if _sim_time > STUCK_GRACE_S and spd_mps < STUCK_SPEED_MPS:
			st["stuck_timer_s"] = float(st["stuck_timer_s"]) + delta
			if float(st["stuck_timer_s"]) > STUCK_TIMEOUT_S and not bool(st["stuck_timeout"]):
				st["stuck_timeout"] = true
				_record_violation(st, "STUCK_TIMEOUT", pct, sec_name, spd_kmh, abs_slip, heading_err_deg)
				any_fatal = true
		else:
			st["stuck_timer_s"] = 0.0

		# Spin-out detection (with cooldown so one spin counts once)
		st["in_spin_cooldown_s"] = maxf(0.0, float(st["in_spin_cooldown_s"]) - delta)
		if abs_slip > SPIN_SLIP_DEG and _sim_time > 1.5:
			st["spin_slip_timer_s"] = float(st["spin_slip_timer_s"]) + delta
		else:
			st["spin_slip_timer_s"] = 0.0

		var spun: bool = (
			heading_err_deg > SPIN_HEADING_ERR_DEG
			or float(st["spin_slip_timer_s"]) > SPIN_SLIP_SUSTAIN_S
			or (fwd_speed < SPIN_REV_SPEED_MPS and _sim_time > 1.5)
		)
		if spun and float(st["in_spin_cooldown_s"]) <= 0.0:
			st["in_spin_cooldown_s"] = 2.0
			if is_gamble:
				st["gamble_spins"] = int(st["gamble_spins"]) + 1
			else:
				st["unforced_spins"] = int(st["unforced_spins"]) + 1
				var cause := "SPIN_HEADING"
				if fwd_speed < SPIN_REV_SPEED_MPS:
					cause = "SPIN_REVERSE"
				elif float(st["spin_slip_timer_s"]) > SPIN_SLIP_SUSTAIN_S:
					cause = "SPIN_SUSTAINED_SLIP"
				_record_violation(st, cause, pct, sec_name, spd_kmh, abs_slip, heading_err_deg)

		# Speed history for 0.15s drop check
		var hist: Array = st["speed_history"]
		hist.append([_sim_time, spd_kmh])
		while hist.size() > 1 and (_sim_time - float(hist[0][0])) > 0.18:
			hist.remove_at(0)

		# Wall impact check
		st["wall_debounce_s"] = maxf(0.0, float(st["wall_debounce_s"]) - delta)
		if bool(v.get("is_touching_wall")) and float(st["wall_debounce_s"]) <= 0.0 and _sim_time > 1.0:
			var right_v: Vector3 = sample["right"]
			var outward_v: float = v.linear_velocity.dot(right_v) * signf(lat)
			var spd_drop := 0.0
			if hist.size() > 0:
				spd_drop = float(hist[0][1]) - spd_kmh
			st["wall_debounce_s"] = WALL_DEBOUNCE_S if spd_kmh > WALL_CRAWL_KMH else WALL_CRAWL_S
			if outward_v > WALL_HARD_LAT_VEL_MPS or spd_drop > WALL_HARD_SPEED_DROP_KMH:
				st["wall_hard_impacts"] = int(st["wall_hard_impacts"]) + 1
				_record_violation(st, "WALL_HARD_IMPACT(out=%.1f,drop=%.1f)" % [outward_v, spd_drop], pct, sec_name, spd_kmh, abs_slip, heading_err_deg)
			else:
				var gap := absf(prog - float(vehicles[1 - i].get("track_progress_m")))
				var kind := "wall_fight_brushes" if gap < FIGHT_GAP_M else "wall_minor_brushes"
				st[kind] = int(st[kind]) + 1

		# Straight-line steering smoothness (anti-snaking)
		if absf(prog - float(vehicles[1 - i].get("track_progress_m"))) < FIGHT_GAP_M:
			st["last_fight_s"] = _sim_time
		var d_steer_tick := steer - float(st["prev_steer_tick"])
		st["prev_steer_tick"] = steer
		if curv < STRAIGHT_CURV_MAX and spd_kmh > STRAIGHT_SPEED_MIN_KMH and _sim_time > 1.5:
			var d_steer := steer - float(st["prev_steer"])
			st["straight_steer_samples"] = int(st["straight_steer_samples"]) + 1
			st["straight_steer_rate_sum"] = float(st["straight_steer_rate_sum"]) + absf(d_steer_tick) / maxf(delta, 0.001)
			if absf(d_steer) >= STEER_REV_DELTA_MIN:
				var cur_dir := 1 if d_steer > 0.0 else -1
				var prev_dir := int(st["prev_steer_dir"])
				if prev_dir != 0 and cur_dir != prev_dir:
					var rtimes: Array = st["steer_rev_times"]
					rtimes.append(_sim_time)
					while rtimes.size() > 0 and (_sim_time - float(rtimes[0])) > STEER_REV_WINDOW_S:
						rtimes.remove_at(0)
					var rate := float(rtimes.size()) / STEER_REV_WINDOW_S
					if _sim_time - float(st["last_fight_s"]) < STEER_REV_WINDOW_S:
						# Placing the car beside another one takes small corrections; alone it would be wagging.
						st["peak_steer_rev_fight"] = maxf(float(st["peak_steer_rev_fight"]), rate)
					elif rate > float(st["peak_steer_rev_rate"]):
						st["peak_steer_rev_rate"] = rate
						st["peak_steer_rev_at"] = "%.1fs %.0fm" % [_sim_time, prog]
				st["prev_steer_dir"] = cur_dir
				st["prev_steer"] = steer
		else:
			st["prev_steer"] = steer
			st["prev_steer_dir"] = 0

		# Corner slip telemetry for style differentiation
		if curv > CORNER_CURV_MIN and spd_kmh > CORNER_SPEED_MIN_KMH:
			(st["corner_slips"] as Array).append(abs_slip)

		if prog >= target_finish_m:
			if not bool(st["finished"]):
				st["finished"] = true
				st["finish_time_s"] = _sim_time
		else:
			both_finished = false

	var done_full := bool(_active_scenario["is_full_course"]) and both_finished
	var done_sd := (not bool(_active_scenario["is_full_course"])) and _rule_finished_seen
	if done_full or done_sd or any_fatal or _sim_time >= MAX_SIM_SECONDS:
		_finalize_active_scenario(total_len)
		_start_next_scenario()


func _record_violation(st: Dictionary, cause: String, pct: float, sector: String, spd_kmh: float, slip_deg: float, heading_deg: float) -> void:
	var arr: Array = st["violations"]
	if arr.size() < 12:
		arr.append({
			"cause": cause,
			"t_s": snappedf(_sim_time, 0.01),
			"progress_pct": snappedf(pct, 0.1),
			"sector": sector,
			"speed_kmh": snappedf(spd_kmh, 0.1),
			"slip_deg": snappedf(slip_deg, 0.1),
			"heading_err_deg": snappedf(heading_deg, 0.1),
		})


func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := clampi(int(roundf((sorted.size() - 1) * p)), 0, sorted.size() - 1)
	return float(sorted[idx])


func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var s := 0.0
	for v in values:
		s += float(v)
	return s / float(values.size())


func _finalize_active_scenario(total_len: float) -> void:
	var is_full := bool(_active_scenario["is_full_course"])
	var is_uh := int(_active_scenario["direction"]) == 1
	var min_avg_spd := MIN_AVG_SPEED_UH_KMH if is_uh else MIN_AVG_SPEED_DH_KMH
	if String(_active_scenario["id"]).ends_with("irohazaka"):
		min_avg_spd = MIN_AVG_SPEED_HAIRPINS_KMH
	var fail_reasons: Array[String] = []
	var car_reports: Array[Dictionary] = []

	for st in _car_stats:
		var slips: Array = st["corner_slips"]
		var med_slip := _percentile(slips, 0.50)
		var p90_slip := _percentile(slips, 0.90)
		var mean_slip := _mean(slips)
		var max_slip := float(st["max_slip_deg"])
		var avg_spd := float(st["speed_sum_kmh"]) / maxf(float(st["speed_samples"]), 1.0)
		var straight_samples := int(st["straight_steer_samples"])
		var mean_steer_rate := float(st["straight_steer_rate_sum"]) / maxf(float(straight_samples), 1.0) if straight_samples > 0 else 0.0
		var peak_rev_rate := float(st["peak_steer_rev_rate"])
		var style := int(st["preferred_style"])
		if is_uh and bool(st["drifts_downhill_only"]):
			style = 1  # drives uphill on grip, and is judged as such
		var did := String(st["driver_id"])

		if is_full and not bool(st["finished"]):
			fail_reasons.append("%s did not finish (%.1f/%.1fm)" % [did, float(st["final_progress_m"]), total_len])
		if bool(st["nan_detected"]):
			fail_reasons.append("%s NaN position" % did)
		if bool(st["off_track_fall"]):
			fail_reasons.append("%s off-track fall" % did)
		if bool(st["stuck_timeout"]):
			fail_reasons.append("%s stuck timeout" % did)
		if int(st["unforced_spins"]) > 0:
			fail_reasons.append("%s unforced spins=%d" % [did, int(st["unforced_spins"])])
		if int(st["wall_hard_impacts"]) > 0:
			fail_reasons.append("%s hard wall impacts=%d" % [did, int(st["wall_hard_impacts"])])
		if int(st["wall_minor_brushes"]) > WALL_MINOR_BUDGET:
			fail_reasons.append("%s wall brushes=%d > %d" % [did, int(st["wall_minor_brushes"]), WALL_MINOR_BUDGET])
		if int(st["wall_fight_brushes"]) > MAX_FIGHT_BRUSHES:
			fail_reasons.append("%s wall brushes in the fight=%d > %d" % [did, int(st["wall_fight_brushes"]), MAX_FIGHT_BRUSHES])
		var rev_max := STEER_REV_RATE_MAX if style == DriverProfile.DrivingStyle.GRIP else STEER_REV_RATE_MAX_RALLY
		if is_full and peak_rev_rate > rev_max:
			fail_reasons.append("%s steer rev rate=%.2f/s > %.2f at %s" % [did, peak_rev_rate, rev_max, st["peak_steer_rev_at"]])
		if is_full and float(st["peak_steer_rev_fight"]) > STEER_REV_RATE_MAX_RALLY:
			fail_reasons.append("%s steer rev rate in the fight=%.2f/s > %.2f" % [did, float(st["peak_steer_rev_fight"]), STEER_REV_RATE_MAX_RALLY])
		if is_full and mean_steer_rate > STEER_MEAN_RATE_MAX:
			fail_reasons.append("%s mean steer rate=%.2f/s > %.2f" % [did, mean_steer_rate, STEER_MEAN_RATE_MAX])
		if is_full and avg_spd < min_avg_spd:
			fail_reasons.append("%s avg speed=%.1f < %.1f km/h" % [did, avg_spd, min_avg_spd])
		if is_full and slips.size() >= 10:
			if style == 0:  # DRIFT
				if p90_slip < DRIFT_P90_MIN_DEG or p90_slip > DRIFT_P90_MAX_DEG:
					fail_reasons.append("%s DRIFT p90 slip=%.1f° outside [%.0f,%.0f]" % [did, p90_slip, DRIFT_P90_MIN_DEG, DRIFT_P90_MAX_DEG])
				if max_slip < DRIFT_MAX_MIN_DEG or max_slip > DRIFT_MAX_MAX_DEG:
					fail_reasons.append("%s DRIFT max slip=%.1f° outside [%.0f,%.0f]" % [did, max_slip, DRIFT_MAX_MIN_DEG, DRIFT_MAX_MAX_DEG])
			elif style == 1:  # GRIP
				if med_slip >= GRIP_MEDIAN_MAX_DEG:
					fail_reasons.append("%s GRIP median slip=%.1f° >= %.1f°" % [did, med_slip, GRIP_MEDIAN_MAX_DEG])
				if p90_slip >= GRIP_P90_MAX_DEG:
					fail_reasons.append("%s GRIP p90 slip=%.1f° >= %.1f°" % [did, p90_slip, GRIP_P90_MAX_DEG])

		car_reports.append({
			"driver_id": did,
			"preferred_style": style,
			"finished": bool(st["finished"]),
			"finish_time_s": snappedf(float(st["finish_time_s"]), 0.01),
			"progress_pct": snappedf((float(st["final_progress_m"]) / maxf(total_len, 1.0)) * 100.0, 0.1),
			"avg_speed_kmh": snappedf(avg_spd, 0.1),
			"unforced_spins": int(st["unforced_spins"]),
			"gamble_spins": int(st["gamble_spins"]),
			"wall_hard_impacts": int(st["wall_hard_impacts"]),
			"wall_minor_brushes": int(st["wall_minor_brushes"]) + int(st["wall_fight_brushes"]),
			"peak_steer_rev_rate": snappedf(peak_rev_rate, 0.01),
			"mean_steer_rate": snappedf(mean_steer_rate, 0.01),
			"corner_slip_median_deg": snappedf(med_slip, 0.1),
			"corner_slip_mean_deg": snappedf(mean_slip, 0.1),
			"corner_slip_p90_deg": snappedf(p90_slip, 0.1),
			"max_slip_deg": snappedf(max_slip, 0.1),
			"violations": st["violations"],
		})

	if not is_full and not _rule_finished_seen:
		fail_reasons.append("Sudden Death rule did not finish within %.0fs" % MAX_SIM_SECONDS)

	if is_full:
		var t0 := float(car_reports[0]["finish_time_s"])
		var t1 := float(car_reports[1]["finish_time_s"])
		if t0 > 0.0 and t1 > 0.0:
			var ratio := maxf(t0, t1) / maxf(minf(t0, t1), 0.1)
			if ratio > MAX_FINISH_TIME_RATIO:
				fail_reasons.append("finish time ratio=%.2f > %.2f" % [ratio, MAX_FINISH_TIME_RATIO])
		var s0 := int(car_reports[0]["preferred_style"])
		var s1 := int(car_reports[1]["preferred_style"])
		if (s0 == 0 and s1 == 1) or (s0 == 1 and s1 == 0):
			var drift_mean := float(car_reports[0]["corner_slip_mean_deg"]) if s0 == 0 else float(car_reports[1]["corner_slip_mean_deg"])
			var grip_mean := float(car_reports[1]["corner_slip_mean_deg"]) if s0 == 0 else float(car_reports[0]["corner_slip_mean_deg"])
			if (drift_mean - grip_mean) < DRIFT_VS_GRIP_MEAN_GAP_DEG:
				fail_reasons.append("style gap=%.1f° < %.1f° (drift=%.1f, grip=%.1f)" % [drift_mean - grip_mean, DRIFT_VS_GRIP_MEAN_GAP_DEG, drift_mean, grip_mean])

	var passed := fail_reasons.is_empty()
	var status := "PASS" if passed else "FAIL"
	print("[%s] %-42s | sim=%.1fs | A:%s(%.1fkm/h,p90=%.1f°,spin=%d,wh=%d,wb=%d) B:%s(%.1fkm/h,p90=%.1f°,spin=%d,wh=%d,wb=%d)" % [
		status,
		str(_active_scenario["id"]),
		_sim_time,
		car_reports[0]["driver_id"], float(car_reports[0]["avg_speed_kmh"]), float(car_reports[0]["corner_slip_p90_deg"]),
		int(car_reports[0]["unforced_spins"]), int(car_reports[0]["wall_hard_impacts"]), int(car_reports[0]["wall_minor_brushes"]),
		car_reports[1]["driver_id"], float(car_reports[1]["avg_speed_kmh"]), float(car_reports[1]["corner_slip_p90_deg"]),
		int(car_reports[1]["unforced_spins"]), int(car_reports[1]["wall_hard_impacts"]), int(car_reports[1]["wall_minor_brushes"]),
	])
	# No class names here: this script is compiled before the autoloads those classes need.
	var tires_a = _stage.vehicle_a.tires
	var tires_b = _stage.vehicle_b.tires
	print("       tire wear front/rear  A:%.2f/%.2f  B:%.2f/%.2f" % [tires_a.front_wear, tires_a.rear_wear, tires_b.front_wear, tires_b.rear_wear])
	if not passed:
		for fr in fail_reasons:
			print("       -> " + fr)
		for cr in car_reports:
			for vio in cr["violations"]:
				print("          [%s] %s @ t=%.2fs prog=%.1f%% sec=%s spd=%.1f slip=%.1f° hdg=%.1f°" % [
					cr["driver_id"], vio["cause"], float(vio["t_s"]), float(vio["progress_pct"]),
					vio["sector"], float(vio["speed_kmh"]), float(vio["slip_deg"]), float(vio["heading_err_deg"]),
				])

	_results.append({
		"scenario_id": str(_active_scenario["id"]),
		"is_full_course": is_full,
		"direction": "UPHILL" if is_uh else "DOWNHILL",
		"seed": int(_active_scenario["seed"]),
		"sim_time_s": snappedf(_sim_time, 0.01),
		"passed": passed,
		"fail_reasons": fail_reasons,
		"cars": car_reports,
	})


func _write_and_print_report() -> void:
	var pass_count := 0
	var total_spins := 0
	var total_hard_hits := 0
	var total_brushes := 0
	var full_total := 0
	var full_completed := 0
	for r in _results:
		if bool(r["passed"]):
			pass_count += 1
		if bool(r["is_full_course"]):
			full_total += 1
			var both_done := bool(r["cars"][0]["finished"]) and bool(r["cars"][1]["finished"])
			if both_done:
				full_completed += 1
		for c in r["cars"]:
			total_spins += int(c["unforced_spins"])
			total_hard_hits += int(c["wall_hard_impacts"])
			total_brushes += int(c["wall_minor_brushes"])

	var summary := {
		"total_scenarios": _results.size(),
		"passed_scenarios": pass_count,
		"failed_scenarios": _results.size() - pass_count,
		"full_course_completion_rate": snappedf(float(full_completed) / maxf(float(full_total), 1.0), 0.001),
		"total_unforced_spins": total_spins,
		"total_wall_hard_impacts": total_hard_hits,
		"total_wall_minor_brushes": total_brushes,
		"all_passed": pass_count == _scenarios.size(),  # a scenario that never ran is a failure
		"scenarios": _results,
	}

	var dir_path := _json_out_path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f := FileAccess.open(_json_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "\t"))
		f.close()
		print("Saved QA report to: " + _json_out_path)
	else:
		push_error("QA: Could not open output file: " + _json_out_path)

	print("=========================================================================")
	print("QA SUMMARY: %d/%d passed | Full Completion: %.1f%% | Unforced Spins: %d | Hard Wall Hits: %d | Minor Brushes: %d" % [
		pass_count, _scenarios.size(),
		float(summary["full_course_completion_rate"]) * 100.0,
		total_spins, total_hard_hits, total_brushes,
	])
	print("=========================================================================")
	quit(0 if bool(summary["all_passed"]) else 1)
