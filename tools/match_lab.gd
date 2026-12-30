extends Node

## Races without stage, rules or pictures, as fast as the computer can: the drivers and cars of the game (RaceDriver, RoadDuel) and nothing else.
## godot --headless --path . res://tools/match_lab.tscn -- --track=irohazaka_dh [--solo] [--a=fujiwara --b=nakazato] [--seeds=2] [--from=1] [--part=0/4] [--log] [--sample=14: that many pairs]
## --solo [--fresh: nothing wears] [--effort=0.8]: every driver alone, calm and flawless (does the lap of the school come out? is anything hit?), else everybody against everybody, each once in front.
## One line a race: MATCH road front behind seed winner gap passes, seconds within 10 m, seconds side by side, knocks, hardest, barriers a b, spins a b, us per tick

var _args: Dictionary = {"track": "irohazaka_dh", "seeds": "1", "from": "1", "part": "0/1", "ahead": "8"}
var _stage: RaceStage


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	WorldSim.auto_challenges_enabled = false
	_stage = RaceStage.new()
	add_child(_stage)
	for road: String in _args["track"].split(","):
		_race_on(road)
	get_tree().quit()


func _race_on(road: String) -> void:
	var id := road.left(-3)
	var direction := RaceRule.Direction.DOWNHILL if road.ends_with("dh") else RaceRule.Direction.UPHILL
	_stage.use_track(WorldSim.get_track_by_id(StringName(id)))
	_stage.track_query.set_direction(direction)
	var skill := RaceStage.get_skill(StringName(id), direction)
	var who: Array[DriverProfile] = []
	for each in WorldSim.drivers:
		if skill.cars.has(each.default_vehicle_id):
			who.append(each)
	var part := int(_args["part"].get_slice("/", 0))
	var parts := int(_args["part"].get_slice("/", 1))
	var number := 0
	if _args.has("sample"):                  # so many pairs drawn from all of them: everybody comes about as often in front as behind
		_sample(road, who, skill, part, parts)
		return
	for a in who:
		if _args.has("a") and String(a.driver_id) != _args["a"]:
			continue
		if _args.has("solo"):
			if number % parts == part:
				_alone(road, a, skill)
			number += 1
			continue
		for b in who:
			if a == b or _args.has("b") and String(b.driver_id) != _args["b"]:
				continue
			for seed_value in range(int(_args["from"]), int(_args["from"]) + int(_args["seeds"])):
				if number % parts == part:
					_duel(road, a, b, skill, seed_value)
				number += 1


func _sample(road: String, who: Array[DriverProfile], skill: RoadSkill, part: int, parts: int) -> void:
	var seed_value := int(_args["from"])
	for number in range(int(_args["sample"])):
		var at := number % who.size()
		var turn := (number / who.size() + seed_value * 3 + hash(road) % 11) % (who.size() - 1) + 1
		if number % parts == part:
			_duel(road, who[at], who[(at + turn) % who.size()], skill, seed_value * 100 + number)


func _make(who: DriverProfile, skill: RoadSkill, seed_value: int) -> RaceDriver:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return RaceDriver.new(who, load("res://resources/cars/%s.tres" % who.default_vehicle_id) as CarNumbers, skill, _stage.track_query, rng)


func _alone(road: String, who: DriverProfile, skill: RoadSkill) -> void:
	var driver := _make(who, skill, 1)
	driver.is_flawless = true
	driver.effort = float(_args.get("effort", "1.0"))
	if _args.has("fresh"):
		driver.car._p[47] = 0.0
		driver.car._p[48] = 0.0
	var hits := 0
	var worst := ""
	var from := Time.get_ticks_usec()
	var ticks := 0
	while driver.at_m < driver.finish_m and ticks < 70000:
		driver.tick(RoadDuel.TICK)
		ticks += 1
		if worst == "" and absf(driver.car.get_angle()) > 0.6:
			worst = "first at %.0f m" % driver.at_m
		if driver.wall_mps > 0.3:
			hits += 1
			if worst == "":
				worst = "first at %.0f m" % driver.at_m
		if _args.has("log") and ticks % int(_args.get("every", "60")) == 0:
			print("%.0f m %.0f km/h of %.0f, off %.2f, angle %.0f, gas %.2f brake %.2f, front %.2f rear %.2f, wheel %.0f%s" % [driver.at_m, driver.car.get_speed() * 3.6, driver.planned_mps * 3.6, driver.lat_m - driver._at(driver.at_m, 3), rad_to_deg(driver.car.get_angle()), driver.car.z[RealCar.GAS], driver.car.z[RealCar.BRAKE], (driver.car.rub[0] + driver.car.rub[1]) / 2.0, (driver.car.rub[2] + driver.car.rub[3]) / 2.0, rad_to_deg(driver._steer), " DRAIN" if driver.is_hooked else ""])
	var left := driver.car.get_left()
	print("SOLO %s %s %.1f s (school %.1f), barrier %d ticks %s, spins %d, tires %.2f %.2f brakes %.2f, %d us" % [road, who.driver_id, driver.car.z[RealCar.TIME], skill.laps[who.default_vehicle_id], hits, worst, driver.spins, (driver.car.tire_left(0) + driver.car.tire_left(1)) / 2.0, (driver.car.tire_left(2) + driver.car.tire_left(3)) / 2.0, left.y, (Time.get_ticks_usec() - from) / ticks])


func _duel(road: String, a: DriverProfile, b: DriverProfile, skill: RoadSkill, seed_value: int) -> void:
	var both: Array[RaceDriver] = [_make(a, skill, seed_value * 31 + 1), _make(b, skill, seed_value * 31 + 2)]
	var duel := RoadDuel.new(both[0], both[1])
	both[0].line_up(float(_args["ahead"]), 0)
	both[1].line_up(0.0, 0)
	var front := 0
	var passes := 0
	var close := 0
	var beside := 0
	var knocks := 0
	var hardest := 0.0
	var walls := [0, 0]
	var rests := 0
	var told := [0, 0]
	var cost := PackedInt32Array()
	var ticks := 0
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
		close += 1 if absf(gap) < 14.0 else 0
		beside += 1 if absf(gap) < 4.0 else 0
		rests -= 1
		if both[0].knock_mps > 0.0:
			hardest = maxf(hardest, both[0].knock_mps)
			if rests < 0:
				knocks += 1
			rests = 60
		for i in range(2):
			if both[i].wall_mps > 1.4:
				walls[i] += 1
			if _args.has("log") and both[i].moves != told[i]:
				told[i] = both[i].moves
				print("  %.0f m, gap %.1f: %s %s, side %d" % [both[i].at_m, gap, both[i].who.driver_id, both[i].why, both[i].side])
		if _args.has("log") and ticks % 240 == 0:
			print("%.0f m gap %.1f (%.0f | %.0f km/h) off %.1f %.1f, nerves %.2f %.2f, effort %.2f %.2f" % [both[0].at_m, gap, both[0].car.get_speed() * 3.6, both[1].car.get_speed() * 3.6, both[0].lat_m - both[0]._at(both[0].at_m, 3), both[1].lat_m - both[1]._at(both[1].at_m, 3), both[0].level, both[1].level, both[0].effort, both[1].effort])
	cost.sort()
	print("MATCH %s %s %s %d %s %.1f %d %.0f %.0f %d %.1f %d %d %d %d %d/%d %.1f" % [road, a.driver_id, b.driver_id, seed_value, both[front].who.driver_id, absf(both[0].at_m - both[1].at_m), passes, close / 120.0, beside / 120.0, knocks, hardest, walls[0], walls[1], both[0].spins, both[1].spins, cost[cost.size() / 2], cost[-100], ticks / 120.0])
