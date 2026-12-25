extends Node

## Headless Spectacle & Balance Gate: plays real matches (a rotating quarter of the pairings on
## every road under every rule, swapping the grid order) and checks that they are worth watching: nobody is unbeatable, fights reach the
## hairpins, and passes happen. qa_race_verifier.gd covers "does the car drive"; this covers "is it a race".
##
## Run through tools/run_balance_gate.sh, which shards the matches over the CPU cores:
##   res://tools/balance_gate.tscn -- --shard=0/4 --seeds=1 --out=build/balance   (play one shard)
##   res://tools/balance_gate.tscn -- --aggregate --out=build/balance             (judge all shards)

const MAX_MATCH_SEC: float = 1500.0
const FULL_SAMPLE: int = 8             # below this a road says nothing about a driver
const SURE_SAMPLE: int = 16            # 9 of 9 happens by luck to a driver who wins 7 in 10: run 2 seeds to judge this
const MIN_ROAD_WIN_RATE: float = 0.05
# Who drifts downhill only owns the winding descent and has no business winning a climb.
const WINDING_ROAD: String = "irohazaka"
const MIN_WINDING_WIN_RATE: float = 0.5
const MAX_CLIMB_WIN_RATE: float = 0.25
## Not everybody is equal: the ceiling of the mountain wins most, who wastes a strong car wins least.
const EXPECTED_WIN_RATES: Dictionary = {
	"ryosuke": [0.55, 0.92], "kyoichi": [0.40, 0.80], "keisuke": [0.40, 0.80], "kiyoji": [0.08, 0.50],
	"fujiwara": [0.20, 0.70], "nakazato": [0.10, 0.60], "shingo": [0.10, 0.60], "kogashiwa": [0.15, 0.65],
}
const PAIRS_PLAYED: int = 4            # every fourth pairing per road and rule, another quarter on the next one
const ROADS: Array[String] = ["akina", "akina_uh", "myogi", "usui", "akagi", "irohazaka"]
const MIN_LEAD_WIN_RATE: float = 0.25
const MAX_LEAD_WIN_RATE: float = 0.75
const MIN_HAIRPIN_RATE: float = 0.90
const MIN_OVERTAKE_RATE: float = 0.20       # the duel is the show, not the number of passes
const MIN_DUEL_RATE: float = 0.35           # share of race time spent within DUEL_GAP_M
const DUEL_GAP_M: float = 12.0
const ATTACKS: Array[StringName] = [&"outside_pass", &"inside_pass", &"switchback"]
const ATTACK_JUDGE_S: float = 8.0
const BESIDE_GAP_M: float = 3.2             # bodies overlap
const BESIDE_LATERAL_M: float = 1.6
const MIN_PRESSURE_RATE: float = 0.50       # matches in which somebody feels real pressure
const PRESSURE_FELT: float = 0.6
const MIN_CLOSE_RATE: float = 0.55
const CLOSE_GAP_M: float = 20.0
const SIGNATURE_MOVES: Array[String] = ["gutter_hook", "blind_attack", "late_brake", "defensive_block"]

var _shard: int = 0
var _shard_count: int = 1
var _seeds: int = 1
var _out_dir: String = "build/balance"
var _aggregate: bool = false
var _rule_filter: String = ""  # substring of "track_id/rule_id", for quick tuning runs
var _expected: int = 0

var _stage: RaceStage = null
var _jobs: Array[Dictionary] = []
var _job: Dictionary = {}
var _results: Array[Dictionary] = []
var _boot_frames: int = 0
var _playing: bool = false

var _elapsed: float = 0.0
var _close_sec: float = 0.0
var _overtakes: int = 0
var _duel_sec: float = 0.0
const MIN_BESIDE_CORNERS: float = 0.2
const MIN_BESIDE_S: float = 2.0
const MAX_BUMP_S: float = 3.0
var _beside_sec: float = 0.0        # really side by side, not just planning to be
var _beside_corners: int = 0        # corners entered side by side
var _in_corner: bool = false
var _bump_sec: float = 0.0          # nose against the other car's tail
var _tries: Array[Dictionary] = []  # attacks still waiting to be judged
var _moves_done: Dictionary = {}    # move -> [tried, got alongside, got past]
var _peak_pressure: float = 0.0
var _hairpin: bool = false
var _moves: Dictionary = {}
var _wall_hits: Array[int] = [0, 0]


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shard="):
			var parts := arg.trim_prefix("--shard=").split("/")
			_shard = int(parts[0])
			_shard_count = maxi(1, int(parts[1]))
		elif arg.begins_with("--seeds="):
			_seeds = maxi(1, int(arg.trim_prefix("--seeds=")))
		elif arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--rules="):
			_rule_filter = arg.trim_prefix("--rules=")
		elif arg == "--aggregate":
			_aggregate = true

	if _aggregate:
		get_tree().quit(0 if _judge() else 1)
		return

	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	_build_jobs()
	EventBus.overtake_occurred.connect(func(_slot: int, _kmh: float) -> void: _overtakes += 1)
	EventBus.maneuver_triggered.connect(func(slot: int, id: StringName, _key: String) -> void:
		if id == &"wall_hit":
			_wall_hits[slot] += 1
		_moves[String(id)] = int(_moves.get(String(id), 0)) + 1
		if id in ATTACKS:
			_tries.append({"id": String(id), "slot": slot, "left_s": ATTACK_JUDGE_S, "beside": false})
	)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)


func _build_jobs() -> void:
	var index := 0
	for s in range(_seeds):
		var race := 0
		for road in WorldSim.tracks:
			for rule in WorldSim.get_rules_for(road):
				race += 1
				if not _rule_filter.is_empty() and not ("%s/%s" % [road.track_id, rule.rule_id]).contains(_rule_filter):
					continue
				var pair := 0
				for a in range(WorldSim.drivers.size()):
					for b in range(a + 1, WorldSim.drivers.size()):
						pair += 1
						if (pair + race + s) % PAIRS_PLAYED != 0:
							continue
						if index % _shard_count == _shard:
							var swap := ((s + race + pair) / PAIRS_PLAYED + race) % 2 == 1
							_jobs.append({"a": b if swap else a, "b": a if swap else b, "rule": rule, "seed": 1000 + index})
						index += 1
	_expected = index


func _physics_process(delta: float) -> void:
	if _stage == null:
		return
	Engine.time_scale = 1.0
	if not _playing:
		_boot_frames += 1
		if _boot_frames > 3:
			_start_next()
		return

	var va := _stage.vehicle_a
	var vb := _stage.vehicle_b
	_elapsed += delta
	if absf(va.track_progress_m - vb.track_progress_m) < CLOSE_GAP_M:
		_close_sec += delta
	if absf(va.track_progress_m - vb.track_progress_m) < DUEL_GAP_M:
		_duel_sec += delta
	_measure_side_by_side(delta, va, vb)
	_peak_pressure = maxf(_peak_pressure, maxf(va.pressure, vb.pressure))
	for v: TougeVehicle in [va, vb]:
		if v.current_sector != null and v.current_sector.curvature_type == TrackSector.CurvatureType.CONSECUTIVE_HAIRPINS:
			_hairpin = true

	var rc := _stage.rule_controller
	var finished := rc.state == RaceRuleController.State.RACE_FINISHED
	if finished or _elapsed > MAX_MATCH_SEC:
		_results.append({
			"a": String(va.driver_profile.driver_id),
			"b": String(vb.driver_profile.driver_id),
			"rule": String(rc.rule.rule_id),
			"road": String(rc.rule.track.track_id),
			"climb": rc.rule.direction == RaceRule.Direction.UPHILL,
			"seed": _job["seed"],
			"finished": finished,
			"winner_slot": rc.winner_slot,
			"reason": rc.finish_reason_key,
			"rounds": rc.round_index,
			"elapsed_s": snappedf(_elapsed, 0.1),
			"close_ratio": snappedf(_close_sec / maxf(_elapsed, 0.1), 0.01),
			"overtakes": _overtakes,
			"hairpin": _hairpin,
			"moves": _moves.duplicate(),
			"wall_hits": _wall_hits.duplicate(),
			"duel_ratio": _duel_sec / maxf(_elapsed, 0.1),
			"peak_pressure": _peak_pressure,
			"beside_s": _beside_sec,
			"beside_corners": _beside_corners,
			"bump_s": _bump_sec,
			"attacks": _moves_done.duplicate(true),
		})
		_start_next()


## Looks at where the cars are, not at what the drivers say they are doing.
func _measure_side_by_side(delta: float, va: TougeVehicle, vb: TougeVehicle) -> void:
	var gap := va.track_progress_m - vb.track_progress_m
	var apart := absf(va.lateral_offset_m - vb.lateral_offset_m)
	var beside := absf(gap) < BESIDE_GAP_M and apart > BESIDE_LATERAL_M
	if beside:
		_beside_sec += delta
	elif absf(gap) < 4.4 and apart < BESIDE_LATERAL_M:
		_bump_sec += delta
	var corner := absf(_stage.track_query.curvature_at(maxf(va.track_progress_m, vb.track_progress_m) + 3.0)) > 0.02
	if corner and not _in_corner and beside:
		_beside_corners += 1
	_in_corner = corner
	for i in range(_tries.size() - 1, -1, -1):
		var t := _tries[i]
		t["left_s"] = float(t["left_s"]) - delta
		t["beside"] = bool(t["beside"]) or beside
		var ahead := gap if int(t["slot"]) == 0 else -gap
		if ahead > 1.0 or float(t["left_s"]) <= 0.0:
			var tally: Array = _moves_done.get_or_add(t["id"], [0, 0, 0])
			tally[0] += 1
			tally[1] += 1 if bool(t["beside"]) else 0
			tally[2] += 1 if ahead > 1.0 else 0
			_tries.remove_at(i)


func _start_next() -> void:
	if _jobs.is_empty():
		_write_shard()
		_stage = null
		get_tree().quit(0)
		return
	_job = _jobs.pop_front()
	_elapsed = 0.0
	_close_sec = 0.0
	_overtakes = 0
	_hairpin = false
	_moves.clear()
	_wall_hits = [0, 0]
	_duel_sec = 0.0
	_beside_sec = 0.0
	_beside_corners = 0
	_in_corner = false
	_bump_sec = 0.0
	_tries.clear()
	_moves_done = {}
	_peak_pressure = 0.0
	var rule := (_job["rule"] as RaceRule).duplicate() as RaceRule
	rule.enable_dramatic_slowmo = false
	# Same stakes for every match, whatever was played before in this shard.
	for key: String in WorldSim.rivalry_matrix:
		WorldSim.rivalry_matrix[key] = 0.7
	WorldSim.home_turf_owner[rule.track.track_id] = rule.track.default_owner_driver_id
	_stage.start_race(WorldSim.drivers[int(_job["a"])], WorldSim.drivers[int(_job["b"])], rule, int(_job["seed"]))
	_stage.rule_controller.begin_race_immediately()
	_playing = true


func _write_shard() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var f := FileAccess.open("%s/shard_%d.json" % [_out_dir, _shard], FileAccess.WRITE)
	f.store_string(JSON.stringify({"expected": _expected, "results": _results}, "\t"))
	f.close()


func _judge() -> bool:
	var all: Array[Dictionary] = []
	var expected := 0
	for file_name in DirAccess.get_files_at(_out_dir):
		if file_name.begins_with("shard_") and file_name.ends_with(".json"):
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [_out_dir, file_name]))
			expected = int(data["expected"])
			for r: Dictionary in data["results"]:
				all.append(r)

	var fails: Array[String] = []
	if all.is_empty() or all.size() != expected:
		print("FAIL: expected %d matches, found %d (a shard crashed?)" % [expected, all.size()])
		return false

	print("=== Spectacle & Balance Gate: %d matches ===" % all.size())
	for d in WorldSim.drivers:
		var id := String(d.driver_id)
		var played := all.filter(func(r: Dictionary) -> bool: return r["a"] == id or r["b"] == id)
		var won := played.filter(func(r: Dictionary) -> bool: return _winner_of(r) == id)
		var line := "%-10s" % id
		for road in ROADS:
			var on_road := played.filter(func(r: Dictionary) -> bool: return _road_of(r) == road)
			if on_road.is_empty():
				continue
			var road_won := won.filter(func(r: Dictionary) -> bool: return _road_of(r) == road)
			var rate := _ratio(road_won, on_road)
			line += " %s %d/%d" % [road, road_won.size(), on_road.size()]
			if on_road.size() < FULL_SAMPLE:
				continue
			if d.drifts_downhill_only and road == WINDING_ROAD:
				_check(fails, "%s owns %s" % [id, road], rate, MIN_WINDING_WIN_RATE, 1.0)
			elif not d.drifts_downhill_only and on_road.size() >= SURE_SAMPLE:
				# Strong and weak roads are character, a foregone conclusion is not worth watching.
				_check(fails, "%s on %s: neither certain nor hopeless" % [id, road], rate, MIN_ROAD_WIN_RATE, 1.0 - MIN_ROAD_WIN_RATE)
		var climbs := played.filter(func(r: Dictionary) -> bool: return bool(r["climb"]))
		if d.drifts_downhill_only and climbs.size() >= FULL_SAMPLE:
			_check(fails, "%s on climbs" % id, _ratio(won.filter(func(r: Dictionary) -> bool: return bool(r["climb"])), climbs), 0.0, MAX_CLIMB_WIN_RATE)
		var hits := 0
		for r in played:
			hits += int(r["wall_hits"][0 if r["a"] == id else 1])
		line += "  barrier hits %.1f/match" % (float(hits) / maxf(played.size(), 1.0))
		_check(fails, "win rate %s" % line, _ratio(won, played), float(EXPECTED_WIN_RATES[id][0]), float(EXPECTED_WIN_RATES[id][1]))

	for rule in WorldSim.rules:
		var of_rule := all.filter(func(r: Dictionary) -> bool: return r["rule"] == String(rule.rule_id))
		if of_rule.is_empty():
			continue
		var lead_won := of_rule.filter(func(r: Dictionary) -> bool: return int(r["winner_slot"]) == 0)
		_check(fails, "%s: grid slot A wins" % rule.rule_id, _ratio(lead_won, of_rule), MIN_LEAD_WIN_RATE, MAX_LEAD_WIN_RATE)
		var times: Array = of_rule.map(func(r: Dictionary) -> float: return float(r["elapsed_s"]))
		times.sort()
		var reasons := {}
		for r in of_rule:
			reasons[r["reason"]] = int(reasons.get(r["reason"], 0)) + 1
		print("       time %.0f / %.0f / %.0f s (min/median/max)  %s" % [times[0], times[times.size() / 2], times[-1], reasons])

	var with_hairpins := all.filter(func(r: Dictionary) -> bool: return r["road"] != "myogi")
	_check(fails, "matches reaching the hairpins", _ratio(with_hairpins.filter(func(r: Dictionary) -> bool: return r["hairpin"]), with_hairpins), MIN_HAIRPIN_RATE, 1.0)
	_check(fails, "matches with an overtake", _ratio(all.filter(func(r: Dictionary) -> bool: return int(r["overtakes"]) > 0), all), MIN_OVERTAKE_RATE, 1.0)
	var close_sum := 0.0
	for r in all:
		close_sum += float(r["close_ratio"])
	_check(fails, "race time within %.0f m" % CLOSE_GAP_M, close_sum / all.size(), MIN_CLOSE_RATE, 1.0)

	var duel_sum := 0.0
	for r in all:
		duel_sum += float(r["duel_ratio"])
	_check(fails, "race time within %.0f m" % DUEL_GAP_M, duel_sum / all.size(), MIN_DUEL_RATE, 1.0)
	_check(fails, "matches with a driver under pressure", _ratio(all.filter(func(r: Dictionary) -> bool: return float(r["peak_pressure"]) >= PRESSURE_FELT), all), MIN_PRESSURE_RATE, 1.0)

	var moves := {}
	for r in all:
		if not bool(r["finished"]):
			fails.append("%s vs %s (%s) never finished" % [r["a"], r["b"], r["rule"]])
		for id: String in r["moves"]:
			moves[id] = int(moves.get(id, 0)) + int(r["moves"][id])
	print("       moves %s" % moves)
	var beside_s := 0.0
	var beside_corners := 0
	var bump_s := 0.0
	var tally := {}
	for r in all:
		beside_s += float(r["beside_s"])
		beside_corners += int(r["beside_corners"])
		bump_s += float(r["bump_s"])
		for id: String in r["attacks"]:
			var sum: Array = tally.get_or_add(id, [0, 0, 0])
			for k in range(3):
				sum[k] += int(r["attacks"][id][k])
	# Measured from where the cars are, never from what the drivers say they are trying.
	var laps := maxf(all.reduce(func(sum: float, r: Dictionary) -> float: return sum + float(r["elapsed_s"]), 0.0) / 90.0, 1.0)  # passes differ a lot in length
	_check(fails, "corners entered side by side per match", float(beside_corners) / all.size(), MIN_BESIDE_CORNERS, 9.0, false)
	_check(fails, "seconds side by side per 90 s of racing", beside_s / laps, MIN_BESIDE_S, 30.0, false)
	_check(fails, "seconds nose to tail per 90 s of racing", bump_s / laps, 0.0, MAX_BUMP_S, false)
	print("       per match: side by side %.1f s, corners entered side by side %.1f, nose to tail contact %.1f s" % [beside_s / all.size(), float(beside_corners) / all.size(), bump_s / all.size()])
	print("       attacks [tried, got alongside, got past] %s" % tally)
	for id in SIGNATURE_MOVES:
		if int(moves.get(id, 0)) * 4 < all.size():
			fails.append("signature move %s is almost never seen (%d)" % [id, int(moves.get(id, 0))])

	for f in fails:
		print("FAIL: " + f)
	print("BALANCE GATE: %s" % ("PASS" if fails.is_empty() else "FAIL"))
	return fails.is_empty()


func _winner_of(r: Dictionary) -> String:
	return str(r["a"] if int(r["winner_slot"]) == 0 else r["b"])


func _ratio(part: Array, whole: Array) -> float:
	return float(part.size()) / maxf(float(whole.size()), 1.0)


func _road_of(r: Dictionary) -> String:
	return "%s_uh" % r["road"] if r["road"] == "akina" and bool(r["climb"]) else str(r["road"])


func _check(fails: Array[String], label: String, value: float, lo: float, hi: float, as_percent: bool = true) -> void:
	var ok := value >= lo and value <= hi
	var number := "%3.0f%%  (allowed %.0f-%.0f%%)" % [value * 100.0, lo * 100.0, hi * 100.0] if as_percent else "%4.1f  (allowed %.1f-%.1f)" % [value, lo, hi]
	print("[%s] %-62s %s" % ["ok" if ok else "!!", label, number])
	if not ok:
		fails.append("%s = %s" % [label.strip_edges(), number])
