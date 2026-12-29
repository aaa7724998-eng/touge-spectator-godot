extends Node

## Does the car in the game do what the approved car in Python does? Same hands, same feet, state for state.
## godot --headless --path . res://tests/real_car_test.tscn

const TICK: float = 1.0 / 120.0
const SUBSTEPS: int = 8


func _ready() -> void:
	var only := ""                 # --way=eye: of the ways only those with this in their name; --trace: where it leaves Python
	var part := ""                 # -- --part=car|ways|people|sure|pair|fight|picture: only that, so that they can run side by side
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
		if arg.begins_with("--way="):
			only = arg.trim_prefix("--way=")
	var failed := 0
	if part in ["", "car"]:
		failed += _same_as_python("res://tests/real_car_case.json") + _same_as_python("res://tests/real_car_case_r32.json") + _same_as_python("res://tests/real_car_case_worn.json")
		failed += 0 if _two_cars_touch() else 1
	if part in ["", "ways"]:
		for way in RaceStage.TEST_DRIVES:
			if way.size() < 4 and (only == "" or way[0].contains(only)):
				failed += 0 if (_shows_the_limit(way[0]) if way[0].contains("_shown") else _drive_down(way[0])) else 1
	if part in ["", "people"]:
		for car: String in ["ae86", "r32"]:
			failed += 0 if _person_drives(car) else 1
		failed += 0 if _spins_and_goes_on() else 1
		failed += 0 if _everybody_is_different() else 1
	if part in ["", "sure"]:
		for who: String in ["fujiwara", "nakazato"]:
			failed += 0 if _sure_without_mistakes(who) else 1
	if part in ["", "pair"]:
		failed += 0 if _two_on_one_road() else 1
	if part in ["", "fight"]:
		failed += 0 if _two_who_fight() else 1
	if part in ["", "picture"]:
		failed += 0 if await _look_at_the_picture() else 1
	get_tree().quit(1 if failed > 0 else 0)


func _same_as_python(path: String) -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var failed := 0
	var ticks := 0
	var spent := 0
	for number in range((data["cases"] as Array).size()):
		var case: Dictionary = data["cases"][number]
		var car := RealCar.new(PackedFloat64Array(data["p"]), PackedFloat64Array(data["gears"]), PackedFloat64Array(data["curve"][0]), PackedFloat64Array(data["curve"][1]))
		car.z[RealCar.AHEAD] = float(case["kmh"]) / 3.6
		for i in range(4):
			car.z[RealCar.WHEEL + i] = car.z[RealCar.AHEAD]
		car.z[RealCar.REVS] = 0.0
		car.z[RealCar.GEAR] = 0.0 if float(case["kmh"]) < 5.0 else 2.0
		if car.wears():                # discs that are already hot, each differently
			for i in range(4):
				car.z[RealCar.DISC + i] = [190.0, 270.0, 340.0, 440.0][i]
		var worst := 0.0
		var where := ""
		var states: Array = case["states"]
		for tick in range(states.size() * int(data["keep"])):
			var do := _hands(case["plan"], tick * TICK)
			var from := Time.get_ticks_usec()
			car.step(SUBSTEPS, TICK / SUBSTEPS, do[0], maxf(do[1], 0.0), maxf(-do[1], 0.0), do[2], do[3], -0.06, 0.1)
			spent += Time.get_ticks_usec() - from
			ticks += 1
			if (tick + 1) % int(data["keep"]) != 0:
				continue
			var want: Array = states[(tick + 1) / int(data["keep"]) - 1]
			for i in range(63):
				var got := car.z[i] if i < 48 else (car.load_n[i - 48] if i < 52 else (car.rub[i - 52] if i < 56 else (car.rpm if i == 56 else car.z[i - 9])))
				if i == 34 or i == 35 or (i == 31 and car.z[RealCar.SLIPS] == 0.0):   # not used by hands that hold
					continue
				var off := absf(got - float(want[i])) / maxf(1.0, absf(float(want[i])))
				if off > worst:
					worst = off
					where = "place %d of the state after %.1f s: %.6f, Python %.6f" % [i, (tick + 1) * TICK, got, float(want[i])]
		var good := worst < 1e-5
		failed += 0 if good else 1
		print("%s case %d: at most %s apart (%s)" % ["PASS" if good else "FAIL", number, String.num_scientific(worst), where])
	print("%s: %.0f microseconds a tick for one car" % [path.get_file(), float(spent) / ticks])
	return failed


## A knock pushes both cars exactly as in Python (tools/real_bump_case.py).
func _two_cars_touch() -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/real_bump_case.json"))
	var worst := 0.0
	for case: Dictionary in data["cases"]:
		var cars: Array[RealCar] = []
		for i in range(2):
			var of: Dictionary = data["cars"][i]
			cars.append(RealCar.new(PackedFloat64Array(of["p"]), PackedFloat64Array(of["gears"]), PackedFloat64Array(of["curve"][0]), PackedFloat64Array(of["curve"][1])))
			for j in range(6):
				cars[i].z[j] = case["before"][i][j]
		worst = maxf(worst, absf(cars[0].meet_car(cars[1]) - float(case["hit"])))
		for i in range(2):
			for j in range(6):
				worst = maxf(worst, absf(cars[i].z[j] - float(case["after"][i][j])))
	var good := worst < 1e-3
	print("%s %d knocks between two cars: at most %s apart" % ["PASS" if good else "FAIL", (data["cases"] as Array).size(), String.num_scientific(worst)])
	return good


func _hands(plan: Array, at: float) -> PackedFloat64Array:
	for i in range(1, plan.size()):
		if at <= float(plan[i][0]):
			var t := (at - float(plan[i - 1][0])) / (float(plan[i][0]) - float(plan[i - 1][0]))
			var out := PackedFloat64Array()
			for j in range(1, 5):
				out.append(float(plan[i - 1][j]) + t * (float(plan[i][j]) - float(plan[i - 1][j])))
			return out
	return PackedFloat64Array([0.0, 0.0, 0.0, 0.0])


## The whole drive, notes, road and barriers together: does it go the same way as in Python (tools/export_notes.py wrote it down)?
func _drive_down(path: String) -> bool:
	var notes := load(path) as RoadNotes
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(notes.track_id))
	builder.query_service.set_direction(notes.direction as RaceRule.Direction)
	var driver := NoteDriver.new(notes, builder.query_service) if notes.slides.is_empty() else EyeDriver.new(notes, builder.query_service)
	var file := FileAccess.open("res://tests/real_drive%s.txt" % path.get_file().get_basename().trim_prefix("irohazaka_dh").trim_prefix("_ae86"), FileAccess.READ)
	file.get_csv_line()
	var worst := 0.0
	var worst_side := 0.0
	var hits := 0
	var longest := 0               # the same, most of them in one go
	var in_one_go := 0
	var line_s := -1.0
	var tick := 0
	var gear := 0
	var shifted_s := -9.0
	var regrets := 0               # shifts taken back within a second: the gearbox and the notes pulling at the same lever
	var screams := 0               # ticks at the end of the revs with the foot down
	var from := Time.get_ticks_usec()
	while driver.car.z[RealCar.TIME] < 900.0:
		driver.tick(TICK)
		tick += 1
		hits += 1 if driver.wall_mps > 0.0 else 0
		var is_in := int(driver.car.z[RealCar.GEAR])
		if is_in != gear:
			regrets += 1 if is_in < gear and driver.car.z[RealCar.TIME] - shifted_s < 1.0 else 0
			shifted_s = driver.car.z[RealCar.TIME]
			gear = is_in
		var is_screaming := driver.launched and driver.car.rpm > driver.car.up_at_rpm - 150.0 and driver.car.z[RealCar.GAS] > 0.9
		screams += 1 if is_screaming else 0
		in_one_go = in_one_go + 1 if is_screaming else 0
		longest = maxi(longest, in_one_go)
		if line_s < 0.0 and driver.at_m >= driver.finish_m:
			line_s = driver.car.z[RealCar.TIME]
		if driver.is_over():
			break
		if tick % 60 == 0 and not file.eof_reached():
			var row := file.get_csv_line()
			if row.size() >= 7:
				worst = maxf(worst, absf(driver.at_m - float(row[1])))
				if OS.get_cmdline_user_args().has("--trace") and tick % 300 == 0:
					print("  %.0f m: %.4f along, %.4f across, tail %.2f" % [driver.at_m, driver.at_m - float(row[1]), driver.lat_m - float(row[5]), rad_to_deg(driver.car.get_angle())])
				worst_side = maxf(worst_side, absf(driver.lat_m - float(row[5])))
	var each := float(Time.get_ticks_usec() - from) / tick
	var arrived := line_s > 0.0
	# a slide is moved a little by the last digit of the reckoning: 1 m is .05 s; front and rear past the limit at once a little more
	var room := 3.0 if path.ends_with("_four.tres") else 2.0 if path.contains("_way_") or path.contains("_limit_") else 1.0
	# by eye second gear is pulled out on every straight, so the sum says nothing: stuck there is what must not happen. And nobody follows notes: they look
	# and correct, a slide may end a little beside the one in Python as long as it does not grow
	var by_eye := not notes.slides.is_empty()
	var side_room := 0.5 if by_eye else 0.1 * room
	var good := worst < 0.5 * room and worst_side < side_room and arrived and hits == 0 and regrets == 0 and (longest * TICK < 3.0 if by_eye else screams * TICK < 5.0)
	builder.queue_free()
	print("%s the whole road %s: line after %.2f s (notes %.2f), ends at %.0f of %.0f m, %d ticks at the barrier, %d shifts taken back, %.1f s at the end of the revs (%.1f in one go), at most %.3f m along and %.3f m across from Python, %.0f microseconds a tick" % ["PASS" if good else "FAIL", path.get_file(), line_s, notes.planned_s, driver.at_m, driver.road.length_m, hits, regrets, screams * TICK, longest * TICK, worst, worst_side, each])
	return good


## The lap that was only reckoned out is shown as it is: on time at the line, on the road, never jumping.
func _shows_the_limit(path: String) -> bool:
	var notes := load(path) as RoadNotes
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(notes.track_id))
	builder.query_service.set_direction(notes.direction as RaceRule.Direction)
	var driver := ReplayDriver.new(notes, builder.query_service)
	var line_s := -1.0
	var jump := 0.0
	var beside := -INF
	while not driver.is_over() and driver.car.z[RealCar.TIME] < 900.0:
		var was := Vector2(driver.car.z[RealCar.X], driver.car.z[RealCar.Y])
		driver.tick(TICK)
		var went := was.distance_to(Vector2(driver.car.z[RealCar.X], driver.car.z[RealCar.Y]))
		jump = maxf(jump, absf(went - driver.car.get_speed() * TICK))
		beside = maxf(beside, absf(driver.lat_m) + 0.8 - driver.road.width_at(driver.at_m) / 2.0)
		if line_s < 0.0 and driver.at_m >= driver.finish_m:
			line_s = driver.car.z[RealCar.TIME]
	builder.queue_free()
	var good := absf(line_s - notes.planned_s) < 0.05 and jump < 0.05 and beside < 0.0
	print("%s the limit as it was reckoned out: line after %.2f s (reckoned %.2f), jumps at most %.3f m, %.2f m of room" % ["PASS" if good else "FAIL", line_s, notes.planned_s, jump, -beside])
	return good


## Somebody who chooses, misjudges and saves the car: one plan of tools/export_person.py, does it go the same way here?
func _person_drives(car: String) -> bool:
	var known := load("res://resources/notes/irohazaka_dh_%s_ways.tres" % car) as PractisedWays
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(known.notes[0].track_id))
	builder.query_service.set_direction(known.notes[0].direction as RaceRule.Direction)
	var person := RoadPerson.new(known)
	var file := FileAccess.open("res://tests/real_person_%s.txt" % car, FileAccess.READ)
	for k in range(known.cuts.size()):
		person.plan.append(_read_bend(file))
	person.lay_out()
	var driver := NoteDriver.new(known.notes[0], builder.query_service, person)
	var worst := 0.0
	var worst_side := 0.0
	var alone := 0
	var alone_python := 0
	var from := Time.get_ticks_usec()
	var tick := 0
	var line_s := -1.0
	while driver.car.z[RealCar.TIME] < 900.0 and not driver.is_over():
		driver.tick(TICK)
		tick += 1
		alone += 1 if driver.is_on_their_own else 0
		if line_s < 0.0 and driver.at_m >= driver.finish_m:
			line_s = driver.car.z[RealCar.TIME]
		if tick % 60 == 0 and not file.eof_reached():
			var row := file.get_csv_line()
			if row.size() >= 5:
				worst = maxf(worst, absf(driver.at_m - float(row[1])))
				worst_side = maxf(worst_side, absf(driver.lat_m - float(row[3])))
				alone_python += 60 * int(row[4])
	var each := float(Time.get_ticks_usec() - from) / tick
	builder.queue_free()
	var good := line_s > 0.0 and worst < 4.0 and absf(alone - alone_python) < 120 and alone > 0
	print("%s somebody drives the %s: line after %.2f s, at most %.2f m along and %.2f m across from Python, %.1f s without the notes (Python %.1f), %.0f microseconds a tick" % ["PASS" if good else "FAIL", car, line_s, worst, worst_side, alone * TICK, alone_python * TICK, each])
	return good


## Two of them on one road (tools/export_pair.py): the same distances, the same nerves as in Python? Compared for 20 s: the car behind brakes at the
## limit into the first hairpin, there the smallest difference grows. After that only: do both arrive, does it weigh on the one in front?
func _two_on_one_road() -> bool:
	var file := FileAccess.open("res://tests/real_pair.txt", FileAccess.READ)
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	var both: Array[RoadNerves] = []
	var drivers: Array[NoteDriver] = []
	for each: Array in [[&"fujiwara", "ae86"], [&"nakazato", "r32"]]:
		var known := load("res://resources/notes/irohazaka_dh_%s_ways.tres" % each[1]) as PractisedWays
		if drivers.is_empty():
			builder.build_track(WorldSim.get_track_by_id(known.notes[0].track_id))
			builder.query_service.set_direction(known.notes[0].direction as RaceRule.Direction)
		var person := RoadPerson.new(known)
		person.begin()
		drivers.append(NoteDriver.new(known.notes[0], builder.query_service, person))
		both.append(RoadNerves.new(drivers.back(), each[0], RandomNumberGenerator.new()))
		for k in range(known.cuts.size()):
			both.back().foreseen.append(_read_bend(file))
	var planned := file.get_csv_line()        # when they were at the line in Python
	both[0].stand(RoadNerves.AHEAD_M)
	both[1].stand(0.0)
	both[0].fight = null       # here they only follow; the fight has its own test
	both[1].fight = null
	var worst := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var line := PackedFloat64Array([-1.0, -1.0])
	var most := 0.0
	var tick := 0
	var spent := 0
	while drivers[0].car.z[RealCar.TIME] < 400.0 and not (drivers[0].is_over() and drivers[1].is_over()):
		tick += 1
		var from := Time.get_ticks_usec()
		for i in range(2):
			if not drivers[i].is_over():
				var was := drivers[i].at_m
				both[i].think(both[1 - i], TICK)
				drivers[i].tick(TICK)
				both[i].remember(was)
				if line[i] < 0.0 and drivers[i].at_m >= drivers[i].finish_m:
					line[i] = drivers[i].car.z[RealCar.TIME]
		spent += Time.get_ticks_usec() - from
		most = maxf(most, both[0].level)
		if tick % 60 == 0 and tick <= 20 * 120:
			var row := file.get_csv_line()
			if row.size() >= 8:
				for i in range(2):
					var now: Array[float] = [drivers[i].at_m, drivers[i].lat_m, both[i].level, drivers[i].effort]
					for j in range(4):
						worst[j] = maxf(worst[j], absf(now[j] - float(row[i * 4 + j])))
	builder.queue_free()
	var good := line[0] > 0.0 and line[1] > 0.0 and absf(line[0] - float(planned[0])) < 0.5 and absf(line[1] - float(planned[1])) < 0.5 and worst[0] < 0.6 and worst[1] < 0.1 and worst[2] < 0.002 and worst[3] < 0.03 and most > 0.2
	print("%s two on one road: line after %.2f and %.2f s, at most %.2f m along, %.2f m across, %.3f of the nerves and %.3f of the effort from Python in 20 s, most tense %.2f, %.0f microseconds a tick for both" % ["PASS" if good else "FAIL", line[0], line[1], worst[0], worst[1], worst[2], worst[3], most, float(spent) / tick])
	return good


## One fight against tools/export_fight.py. After the first knock the two are no longer the same: up to there state for state, after it only that it is a fight.
func _two_who_fight() -> bool:
	var file := FileAccess.open("res://tests/real_fight.txt", FileAccess.READ)
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	var both: Array[RoadNerves] = []
	var drivers: Array[NoteDriver] = []
	for each: Array in [[&"fujiwara", "ae86"], [&"nakazato", "r32"]]:
		var known := load("res://resources/notes/irohazaka_dh_%s_ways.tres" % each[1]) as PractisedWays
		if drivers.is_empty():
			builder.build_track(WorldSim.get_track_by_id(known.notes[0].track_id))
			builder.query_service.set_direction(known.notes[0].direction as RaceRule.Direction)
		var person := RoadPerson.new(known)
		person.begin()
		drivers.append(NoteDriver.new(known.notes[0], builder.query_service, person))
		both.append(RoadNerves.new(drivers.back(), each[0], RandomNumberGenerator.new()))
		for k in range(known.cuts.size()):
			both.back().foreseen.append(_read_bend(file))
	var did: Array[String] = [file.get_line(), file.get_line()]        # what each did about the other one in Python
	var knock_s := float(file.get_line())
	both[0].stand(RoadNerves.AHEAD_M)
	both[1].stand(0.0)
	both[0].fight.always_guards = true
	both[1].fight.always_guards = true
	var worst := PackedFloat64Array([0.0, 0.0, 0.0])
	var tick := 0
	var spent := 0
	var longest := 0
	var knocks := 0
	var first_s := INF
	while drivers[0].car.z[RealCar.TIME] < 400.0 and not (drivers[0].is_over() and drivers[1].is_over()):
		tick += 1
		var from := Time.get_ticks_usec()
		for i in range(2):
			if not drivers[i].is_over():
				var was := drivers[i].at_m
				both[i].think(both[1 - i], TICK)
				drivers[i].tick(TICK)
				both[i].remember(was)
		RoadFight.touch(both[0], both[1])
		var took := Time.get_ticks_usec() - from
		spent += took
		longest = maxi(longest, took)
		if both[0].fight.knock_mps > 0.0:
			knocks += 1
			first_s = minf(first_s, drivers[0].car.z[RealCar.TIME])
		if tick % 60 == 0 and tick / 120.0 < knock_s:
			var row := file.get_csv_line()
			if row.size() >= 8:
				for i in range(2):
					var now: Array[float] = [drivers[i].at_m, drivers[i].lat_m, float(both[i].fight.side)]
					var then: Array[float] = [float(row[i * 4]), float(row[i * 4 + 1]), float(row[i * 4 + 3])]
					for j in range(3):
						if absf(now[j] - then[j]) > worst[j]:
							worst[j] = absf(now[j] - then[j])
	builder.queue_free()
	var good := drivers[0].is_over() and drivers[1].is_over() and worst[0] < 1.0 and worst[1] < 0.2 and worst[2] == 0.0 and absf(first_s - knock_s) < 0.3
	print("%s two who fight: %.2f m along and %.2f m across from Python until the first knock (%.2f s, there %.2f), %d ticks touching, %.0f microseconds a tick for both, at most %d" % ["PASS" if good else "FAIL", worst[0], worst[1], first_s, knock_s, knocks, float(spent) / tick, longest])
	for i in range(2):
		print("  %s: %s\n  Python: %s" % [both[i]._who, ";".join(both[i].fight.took), did[i]])
	return good


func _read_bend(file: FileAccess) -> RoadPerson.Bend:
	var row := file.get_csv_line()
	var bend := RoadPerson.Bend.new()
	bend.way = int(row[0])
	bend.late_m = float(row[1])
	bend.fast_mps = float(row[2])
	bend.right_m = float(row[3])
	return bend


## Mixes the ways as a person does, but misjudges nothing: then no bend may be lost and no barrier be hit. What goes wrong here is badly practised, not a slip.
func _sure_without_mistakes(who: String) -> bool:
	var known := load("res://resources/notes/irohazaka_dh_%s_ways.tres" % {"fujiwara": "ae86", "nakazato": "r32"}[who]) as PractisedWays
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(known.notes[0].track_id))
	builder.query_service.set_direction(known.notes[0].direction as RaceRule.Direction)
	var where := ""
	for turn in range(8):
		var person := RoadPerson.new(known)
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + turn
		person.make_plan(StringName(who), rng)
		for bend in person.plan:
			bend.late_m = 0.0
			bend.fast_mps = 0.0
			bend.right_m = 0.0
		person.lay_out()
		var driver := NoteDriver.new(known.notes[0], builder.query_service, person)
		driver.effort = 1.0 if turn % 2 == 0 else 0.96
		var was_own := false
		var last_hit_m := -100.0
		while driver.car.z[RealCar.TIME] < 400.0 and not driver.is_over():
			driver.tick(TICK)
			var bend := person.get_bend_at(driver.at_m)
			if driver.is_on_their_own and not was_own:
				where += " lost at %d (%s)" % [int(driver.at_m), known.names[bend.way] if bend != null else "-"]
			was_own = driver.is_on_their_own
			if driver.wall_mps > 0.2 and driver.at_m > last_hit_m + 20.0:
				last_hit_m = driver.at_m
				where += " barrier at %d (%s)" % [int(driver.at_m), known.names[bend.way] if bend != null else "-"]
	builder.queue_free()
	print("%s %s drives eight times and misjudges nothing:%s" % ["PASS" if where == "" else "FAIL", who, where if where != "" else " nothing lost, no barrier hit"])
	return where == ""


## Brakes far too late, into the barrier, nose the wrong way: does the car stand, turn and go on to the end?
func _spins_and_goes_on() -> bool:
	var known := load("res://resources/notes/irohazaka_dh_ae86_ways.tres") as PractisedWays
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(known.notes[0].track_id))
	builder.query_service.set_direction(known.notes[0].direction as RaceRule.Direction)
	var person := RoadPerson.new(known)
	for k in range(known.cuts.size()):
		person.plan.append(RoadPerson.Bend.new())
	person.plan[1].late_m = 11.0
	person.lay_out()
	var driver := NoteDriver.new(known.notes[0], builder.query_service, person)
	var stood := 0
	var furthest := 0.0            # metres it jumps in one tick while it is turned round
	var was := driver.road.point_at(driver.at_m, driver.lat_m)
	while driver.car.z[RealCar.TIME] < 400.0 and not driver.is_over():
		driver.tick(TICK)
		stood += 1 if driver._stands_s > 0.0 else 0
		var now := driver.road.point_at(driver.at_m, driver.lat_m)
		if stood > 0 and driver._stands_s > 0.0:
			furthest = maxf(furthest, now.distance_to(was))
		was = now
	builder.queue_free()
	var good := stood > 0 and driver.at_m > driver.finish_m and driver.car.z[RealCar.TIME] < 280.0 and furthest < 0.1
	print("%s a car that has spun goes on: stood %.1f s, at the end after %.1f s, moved at most %.3f m in a tick meanwhile" % ["PASS" if good else "FAIL", stood * TICK, driver.car.z[RealCar.TIME], furthest])
	return good


## Two drivers, a hundred plans each: habits show (Takumi slides in more than half of the bends, Nakazato grips), no plan has two ways that do not go together, and none is like the one before.
func _everybody_is_different() -> bool:
	var all := true
	for each: Array in [[&"fujiwara", "ae86", true], [&"nakazato", "r32", false]]:
		var good := true
		var known := load("res://resources/notes/irohazaka_dh_%s_ways.tres" % each[1]) as PractisedWays
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var person := RoadPerson.new(known)
		var often := PackedInt32Array()
		often.resize(known.names.size())
		var wrong := 0
		var before := ""
		for turn in range(100):
			person.make_plan(each[0], rng)
			var now := ""
			var last := 0
			for k in range(person.plan.size()):
				var way := person.plan[k].way
				often[way] += 1
				now += str(way)
				wrong += 1 if person.plan[k].is_wrong else 0
				for i in range(0, known.unfit.size(), 3):
					good = good and not (known.unfit[i] == k and known.unfit[i + 1] == last and known.unfit[i + 2] == way)
				last = way
			good = good and now != before
			before = now
		for way in range(often.size()):
			good = good and often[way] > 0
		good = good and (often[0] < 1250) == each[2] and wrong > 10
		print("%s %s chooses %s %s in 2500 bends, %d of them wrong" % ["PASS" if good else "FAIL", each[0], known.names, often, wrong])
		all = all and good
	return all


## The app itself, from the button on: does the car that is drawn go as fast, and hang out as far, as the one that is worked out?
## And is everything as before when the viewer goes back?
func _look_at_the_picture() -> bool:
	WorldSim.auto_challenges_enabled = false
	var stage := (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(stage)
	await get_tree().physics_frame
	stage.game_flow.hub_screen.test_drive_pressed.emit()
	var car := stage.vehicle_a
	var off_speed := 0.0
	var off_angle := 0.0
	var off_place := 0.0
	var was := Vector3.INF
	var wall_was := 0
	for tick in range(60 * 120):
		await get_tree().physics_frame      # comes before the cars of this tick: they are where the last one left them
		var at := car.global_position
		if was != Vector3.INF and car.speed_mps > 8.0 and not car.is_touching_wall and wall_was == car.wall_hits:
			var moved := (at - was) / TICK
			var angle := atan2(moved.dot(car.global_transform.basis.x), -moved.dot(car.global_transform.basis.z))
			off_speed = maxf(off_speed, absf(moved.length() - car.speed_mps) / car.speed_mps)
			off_angle = maxf(off_angle, absf(angle_difference(angle, car.note_driver.car.get_angle())))
			off_place = maxf(off_place, at.distance_to(car._get_real_place().origin))
		was = at
		wall_was = car.wall_hits
	var seen := car.track_progress_m
	# the other ways to drive, one after the other on the same screen
	var ways := true
	for way: int in [1, 2, 3, 4, 8, 5, 6, 9, 10, 7, 0]:
		stage.test_hud.way_pressed.emit(way)
		for tick in range(240):
			await get_tree().physics_frame
		ways = ways and (car.note_driver.person.known if car.note_driver.person != null else car.note_driver.notes).resource_path == RaceStage.TEST_DRIVES[way][0] and car.note_driver.launched and car.track_progress_m < 80.0 and stage.test_hud.visible
		var pair := RaceStage.TEST_DRIVES[way].size() > 4
		ways = ways and stage.vehicle_b.visible == pair and (car.nerves != null) == pair and (not pair or (stage.vehicle_b.note_driver.launched and stage.vehicle_b.track_progress_m < car.track_progress_m))
	stage.test_hud.back_pressed.emit()
	await get_tree().physics_frame
	var back := car.note_driver == null and car.wheel_rub.is_empty() and stage.vehicle_b.visible and stage.vehicle_b.can_process() and not stage.test_hud.visible and stage.game_flow.state == GameFlowController.FlowState.HUB_FEED
	# 8 %: the samples of the road are 1.96 to 2.03 m apart, not 2, and on the inside of a hairpin that counts more
	var good := seen > 600.0 and off_speed < 0.08 and rad_to_deg(off_angle) < 3.0 and off_place < 0.02 and back and ways
	print("%s the picture: %.0f m in a minute, speed at most %.1f %% off, angle %.1f degrees, place %.3f m; all ways to choose from: %s; back in the menu everything as before: %s" % ["PASS" if good else "FAIL", seen, off_speed * 100.0, rad_to_deg(off_angle), off_place, ways, back])
	return good
