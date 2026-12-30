extends Node

## Races without stage, rules or pictures, as fast as the computer can: the drivers of the game (RaceDriver, RoadDuel) and nothing else.
## godot --headless --path . res://tools/match_lab.tscn -- --track=irohazaka_dh [--a=fujiwara --b=nakazato] [--seeds=2] [--from=1] [--part=0/4] [--log] [--sample=14: that many pairs] [--boss: Bunta against everybody] [--solo: who is how fast alone] [--start=2: side by side]
## [--advises=random|book|same|knows|alone: a strategist for the first car. Calls any, what beats the habits of the other one, always the first, what beats their call, nothing]
## One line a race: MATCH road front behind seed winner gap passes, seconds within 14 m, seconds side by side, room left between the two (m),
## hardest change of turning (rad/s2), how far a body got over the edge (cm), seconds, us per tick, metres behind while following (front, behind; 0: never did), moves tried/worked

var _args: Dictionary = {"track": "irohazaka_dh", "a": "", "b": "", "seeds": "1", "from": "1", "ahead": "14", "part": "0/1"}
var _stage: RaceStage


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	_stage = RaceStage.new()
	_stage.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_stage)
	var part := int(String(_args["part"]).get_slice("/", 0))
	var parts := int(String(_args["part"]).get_slice("/", 1))
	for id: String in String(_args["track"]).split(","):
		var track := WorldSim.get_track_by_id(StringName(id.left(-3)))
		var direction := RaceRule.Direction.DOWNHILL if id.ends_with("dh") else RaceRule.Direction.UPHILL
		_stage.use_track(track)
		_stage.track_query.set_direction(direction)
		var skill := RaceStage.get_skill(track.track_id, direction)
		if _args.has("solo"):
			_solo(id, skill)
			continue
		var number := 0
		for pair: Array in _pairs():
			for seed_value in range(int(_args["from"]), int(_args["from"]) + int(_args["seeds"])):
				if number % parts == part:
					_duel(id, pair[0], pair[1], skill, seed_value)
				number += 1
	get_tree().quit()


## The two that were asked for, or everybody against everybody (--sample=14: everybody twice, drawn with --from).
func _pairs() -> Array:
	if String(_args["a"]) != "":
		return [[WorldSim.get_driver_by_id(StringName(_args["a"])), WorldSim.get_driver_by_id(StringName(_args["b"]))]]
	var pairs: Array = []
	if _args.has("sample"):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(_args["track"])) + int(_args["from"])
		while pairs.size() < int(_args["sample"]):
			var order := WorldSim.drivers.duplicate()
			for i in range(order.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var held: DriverProfile = order[i]
				order[i] = order[j]
				order[j] = held
			for i in range(0, order.size() - 1, 2):
				if pairs.size() < int(_args["sample"]):
					pairs.append([order[i], order[i + 1]])
		return pairs
	if _args.has("boss"):                      # him against everybody
		for who in WorldSim.drivers:
			pairs.append([who, WorldSim.boss])
		return pairs
	for a in WorldSim.drivers:
		for b in WorldSim.drivers:
			if a != b:
				pairs.append([a, b])
	return pairs


func _make(who: DriverProfile, skill: RoadSkill, seed_value: int) -> RaceDriver:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return RoadDuel.make_driver(who, WorldSim.get_vehicle_by_id(who.default_vehicle_id), skill, _stage.track_query, rng)


func _solo(road: String, skill: RoadSkill) -> void:
	var times: Array[Array] = []
	for who in WorldSim.drivers:
		var driver := _make(who, skill, 1)
		times.append([driver.get_time_between(0.0, driver.finish_m), who.driver_id])
	times.sort()
	print("SOLO %s %s" % [road, "  ".join(times.map(func(t: Array) -> String: return "%s %.1f" % [t[1], t[0]]))])


func _advise(duel: RoadDuel, how: String, rival: DriverProfile, seed_value: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value * 7 + 3
	var he := Strategist.new(0)
	duel.strategist = he
	he.asked.connect(func() -> void:
		var call := -1
		match how:
			"random": call = dice.randi_range(0, 2)
			"same": call = 0
			"knows": call = Calls.get_answer_to(he.theirs, not he.attacks)
			"book":
				var habit := Calls.get_habit(rival, not he.attacks)
				call = Calls.get_answer_to(Array(habit).find(Array(habit).max()), not he.attacks)
		if call >= 0:
			duel.answer(call)
	)
	he.answered.connect(func() -> void:
		if _args.has("log"):
			print("  CALL %.0f m: %s %s against %s: %d" % [duel._m, Calls.get_key(he.last["mine"], he.attacks), "attacks" if he.attacks else "defends", Calls.get_key(he.last["theirs"], not he.attacks), he.last["verdict"]])
		duel.tried[&"asked"] = [he.calls, he.right]
	)


func _duel(road: String, a: DriverProfile, b: DriverProfile, skill: RoadSkill, seed_value: int) -> void:
	var both: Array[RaceDriver] = [_make(a, skill, seed_value * 31 + 1), _make(b, skill, seed_value * 31 + 2)]
	var duel := RoadDuel.make(both[0], both[1])
	duel.log_moves = _args.has("log")
	if _args.has("advises"):
		_advise(duel, String(_args["advises"]), b, seed_value)
	var abreast := String(_args.get("start", "0")) == "2"
	both[0].line_up(0.0 if abreast else float(_args["ahead"]), -1 if abreast else 0)
	both[1].line_up(0.0, 1 if abreast else 0)
	var front := 0
	var passes := 0
	var close := 0
	var beside := 0
	var over := 0.0
	var turns := 0.0
	var headings: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
	var cost := PackedInt32Array()
	var ticks := 0
	var behind_m: Array[float] = [0.0, 0.0]
	var behind_for: Array[int] = [0, 0]
	while maxf(both[0].at_m, both[1].at_m) < both[0].finish_m and ticks < 80000:
		var t0 := Time.get_ticks_usec()
		duel.step(RoadDuel.TICK)
		cost.append(Time.get_ticks_usec() - t0)
		ticks += 1
		var gap := both[0].at_m - both[1].at_m
		if absf(gap) > RoadDuel.LEADS_BY_M and (0 if gap > 0.0 else 1) != front:
			front = 1 - front
			passes += 1
			if _args.has("log"):
				print("  %.0f m: %s passes" % [both[front].at_m, both[front].who.driver_id])
		if _args.has("log") and duel.get_room() < 0.4 and ticks % 12 == 0:
			print("  ROOM %.2f at %.0f m, gap %.1f m %.2f s, lat %.2f %.2f" % [duel.get_room(), duel._m, gap, duel._gap_s, both[0].lat_m, both[1].lat_m])
		if absf(gap) > 4.5 and absf(gap) < 25.0:
			behind_m[0 if gap < 0.0 else 1] += absf(gap)
			behind_for[0 if gap < 0.0 else 1] += 1
		close += 1 if absf(gap) < 14.0 else 0
		beside += 1 if absf(gap) < 4.0 else 0
		for i in range(2):
			var driver := both[i]
			var round_by := absf(driver.car.get_angle())
			over = maxf(over, absf(driver.lat_m) + driver.car.half_width * cos(round_by) + driver.car.tail_m * sin(round_by) - driver.road.width_at(driver.at_m) / 2.0)
			var h := headings[i]
			h.append(driver.car.z[RealCar.HEADING])
			if ticks > 600 and h.size() > 24:
				var now := absf(h[-1] - 2.0 * h[-13] + h[-25]) * 100.0
				if now > turns and _args.has("log") and now > 7.0:
					print("  turns %.1f: %s at %.0f m, lat %.2f" % [now, driver.who.driver_id, driver.at_m, driver.lat_m])
				turns = maxf(turns, now)
			while not driver.told.is_empty():
				var word: Array = driver.told.pop_front()
				if _args.has("log"):
					print("  %.0f m, gap %.1f: %s %s" % [driver.at_m, gap, driver.who.driver_id, word[0]])
		if _args.has("log") and ticks % 600 == 0:
			print("%.0f m %.0f s gap %.1f m %.2f s (%.0f | %.0f km/h), nerves %.2f %.2f, room %.2f" % [both[0].at_m, ticks / 120.0, gap, duel._gap_s, both[0].car.get_speed() * 3.6, both[1].car.get_speed() * 3.6, both[0].level, both[1].level, duel.closest_m])
	cost.sort()
	print("MATCH %s %s %s %d %s %.1f %d %.0f %.0f %.2f %.1f %.0f %.0f %d %.1f %.1f %s" % [road, a.driver_id, b.driver_id, seed_value, both[front].who.driver_id, absf(both[0].at_m - both[1].at_m), passes, close / 120.0, beside / 120.0, duel.closest_m, turns, over * 100.0, ticks / 120.0, cost[cost.size() / 2], behind_m[0] / maxi(behind_for[0], 1), behind_m[1] / maxi(behind_for[1], 1),
		",".join(duel.tried.keys().map(func(k: StringName) -> String: return "%s:%d/%d" % [k, duel.tried[k][0], duel.tried[k][1]]))])
