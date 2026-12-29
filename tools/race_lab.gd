extends Node

## Whole races exactly as the game runs them (stage, rules, HUD), without pictures: who wins, what the spectators are told, how long
## a tick takes. godot --headless --path . --fixed-fps 120 res://tools/race_lab.tscn -- --rule=0 --from=1 --count=2 [--track=akina_uh --a=fujiwara --b=nakazato] [--swap] [--speed=2] [--slowmo] [--log]
## rule: 0 sudden death, 1 alternating (two rounds), 2 standing start. PASS: every race ended by the rules.

var _args: Dictionary = {"rule": "0", "from": "1", "count": "1", "speed": "1", "track": "irohazaka_dh", "a": "fujiwara", "b": "nakazato"}
var _told: Dictionary = {}
var _passes: int = 0
var _finished: String = ""
var _rounds: int = 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	var stage := RaceStage.new()
	add_child(stage)
	WorldSim.auto_challenges_enabled = false
	EventBus.maneuver_triggered.connect(func(slot: int, id: StringName, _key: String) -> void:
		_told[id] = int(_told.get(id, 0)) + 1
		if _args.has("log"):
			print("LOG %.0f m, gap %.1f: %d %s" % [stage.vehicle_a.track_progress_m, stage.vehicle_a.track_progress_m - stage.vehicle_b.track_progress_m, slot, id]))
	EventBus.overtake_occurred.connect(func(_slot: int, _kmh: float) -> void: _passes += 1)
	EventBus.round_started.connect(func(_round: int, _lead: int) -> void: _rounds += 1)
	EventBus.race_finished.connect(func(slot: int, name_key: String, reason: String) -> void: _finished = "%d %s %s" % [slot, name_key, reason])
	var drivers := [WorldSim.get_driver_by_id(StringName(_args["a"])), WorldSim.get_driver_by_id(StringName(_args["b"]))]
	if _args.has("swap"):
		drivers.reverse()
	var road: String = _args["track"]
	var way := RaceRule.Direction.DOWNHILL if road.ends_with("dh") else RaceRule.Direction.UPHILL
	var rules := WorldSim.get_rules_for(WorldSim.get_track_by_id(StringName(road.left(-3)))).filter(func(r: RaceRule) -> bool: return r.direction == way)
	var rule: RaceRule = rules.filter(func(r: RaceRule) -> bool: return int(r.format_type) == int(_args["rule"]))[0]
	var failed := 0
	for number in range(int(_args["from"]), int(_args["from"]) + int(_args["count"])):
		_told.clear()
		_passes = 0
		_finished = ""
		_rounds = 0
		stage.start_race(drivers[0], drivers[1], rule, number, false)
		SimClock.set_enabled(_args.has("slowmo"))
		SimClock.set_user_speed_scale(float(_args["speed"]))
		var ticks := 0
		var costs := PackedInt32Array()
		var beside := 0
		var most := [0.0, 0.0]
		while _finished == "" and ticks < 90000:
			await get_tree().physics_frame
			ticks += 1
			if stage.vehicle_a.duel == null:
				break
			if not stage.vehicle_a.race_frozen:
				costs.append(stage.vehicle_a.duel.spent_usec)
				beside += 1 if absf(stage.vehicle_a.track_progress_m - stage.vehicle_b.track_progress_m) < 4.0 else 0
			most[0] = maxf(most[0], stage.vehicle_a.pressure)
			most[1] = maxf(most[1], stage.vehicle_b.pressure)
		costs.sort()
		var good := _finished != "" and _rounds == (2 if int(_args["rule"]) == RaceRule.FormatType.ALTERNATING_LEAD_CHASE else 1)
		failed += 0 if good else 1
		var stats := stage.stats_tracker.get_summary()
		print("%s RACE %d rule %s: %s, scores %s, %d rounds, %.0f s, gap %.1f m, %d passes, beside %.0f s, tense %.2f %.2f, tires %.2f %.2f, brakes %.2f %.2f, told %s | cost %d us, of 1000 ticks one over %d, longest %d" % ["PASS" if good else "FAIL", number, _args["rule"], _finished, stage.rule_controller.scores, _rounds, float(stats["elapsed_s"]), float(stats["final_gap_m"]), _passes, beside / 120.0, most[0], most[1],
			stage.vehicle_a.tires.front_wear, stage.vehicle_b.tires.front_wear, stage.vehicle_a.tires.brake_temp, stage.vehicle_b.tires.brake_temp, _told, costs[costs.size() / 2] if not costs.is_empty() else 0, costs[int(costs.size() * 0.999)] if not costs.is_empty() else 0, costs[-1] if not costs.is_empty() else 0])
	get_tree().quit(1 if failed > 0 else 0)
