extends Node

## Many chases of two people with the new physics, without pictures: who gets there first, how often each has to save it, how tense they get.
## godot --headless --path . --fixed-fps 120 res://tools/pair_lab.tscn -- --front=fujiwara --rear=nakazato --from=1 --count=6     (10 s a chase)
## --flawless: neither misjudges anything (tools/fight_school/sure.py ... behind): then nobody may lose a bend.
## Compare with tools/pressure.py: a single drive differs after the first slip, the averages must not.

const TICK: float = 1.0 / 120.0
const CARS: Dictionary = {"fujiwara": "ae86", "nakazato": "r32"}


func _ready() -> void:
	var args := {"front": "fujiwara", "rear": "nakazato", "from": "1", "count": "6"}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	var known: Array[PractisedWays] = []
	for who: String in [args["front"], args["rear"]]:
		known.append(load("res://resources/notes/irohazaka_dh_%s_ways.tres" % CARS[who]) as PractisedWays)
	var builder := TougeTrackBuilder.new()
	add_child(builder)
	builder.build_track(WorldSim.get_track_by_id(known[0].notes[0].track_id))
	builder.query_service.set_direction(known[0].notes[0].direction as RaceRule.Direction)
	if args.has("alone"):        # one of them, one way in every bend (or "choice"): how often do they lose the notes?
		_alone(known[0], StringName(args["front"]), String(args["alone"]), float(args.get("effort", "1")), builder.query_service, int(args["from"]), int(args["count"]))
		get_tree().quit()
		return
	for turn in range(int(args["from"]), int(args["from"]) + int(args["count"])):
		var drivers: Array[NoteDriver] = []
		var both: Array[RoadNerves] = []
		for i in range(2):
			var person := RoadPerson.new(known[i])
			person.begin()
			var rng := RandomNumberGenerator.new()
			rng.seed = turn * 10 + i
			drivers.append(NoteDriver.new(known[i].notes[0], builder.query_service, person))
			both.append(RoadNerves.new(drivers[i], StringName(args["front"] if i == 0 else args["rear"]), rng))
			both[i].is_flawless = args.has("flawless")
			if args.has("choices"):          # DIR/decN.txt, one line for each of them: way,late,fast,right;...
				var said := FileAccess.get_file_as_string("%s/dec%d.txt" % [args["choices"], turn]).split("\n")[i]
				for each in said.split(";"):
					var x := each.split_floats(",")
					var bend := RoadPerson.Bend.new()
					bend.way = int(x[0])
					bend.late_m = x[1]
					bend.fast_mps = x[2]
					bend.right_m = x[3]
					both[i].foreseen.append(bend)
			both[i].stand(RoadNerves.AHEAD_M if i == 0 else 0.0)
		var line: Array[float] = [NAN, NAN]
		var saves: Array[int] = [0, 0]
		var most: Array[float] = [0.0, 0.0]
		var hits: Array[int] = [0, 0]
		var where: Array[String] = ["", ""]
		while drivers[0].car.z[RealCar.TIME] < 400.0 and not (is_finite(line[0]) and is_finite(line[1])):
			for i in range(2):
				if drivers[i].is_over():
					continue
				var from_m := drivers[i].at_m
				var was_own := drivers[i].is_on_their_own
				both[i].think(both[1 - i], TICK)
				drivers[i].tick(TICK)
				both[i].remember(from_m)
				if drivers[i].is_on_their_own and not was_own:
					saves[i] += 1
					var bend := drivers[i].person.get_bend_at(from_m)
					where[i] += " %d:%s%+.1f" % [int(from_m), known[i].names[bend.way] if bend != null else "-", bend.late_m if bend != null else 0.0]
				most[i] = maxf(most[i], both[i].level)
				hits[i] += 1 if drivers[i].wall_mps > 0.0 else 0
				if is_nan(line[i]) and drivers[i].at_m >= drivers[i].finish_m:
					line[i] = drivers[i].car.z[RealCar.TIME]
		print("PAIR %d gap %+.2f | %s %.1f s saves %d barrier %d most tense %.2f broke %d%s | %s %.1f s saves %d barrier %d most tense %.2f broke %d%s" % [turn, line[1] - line[0], args["front"], line[0], saves[0], hits[0], most[0], both[0].breaks_at.size(), where[0], args["rear"], line[1], saves[1], hits[1], most[1], both[1].breaks_at.size(), where[1]])
		if args.has("write"):            # what they chose, as --choices reads it
			var out := FileAccess.open("%s/dec%d.txt" % [args["write"], turn], FileAccess.WRITE)
			for each in drivers:
				var said := PackedStringArray()
				for bend in each.person.plan:
					said.append("%d,%f,%f,%f" % [bend.way, bend.late_m, bend.fast_mps, bend.right_m])
				out.store_line(";".join(said))
	get_tree().quit()


func _alone(known: PractisedWays, who: StringName, way: String, effort: float, query: TrackQueryService, from: int, count: int) -> void:
	for turn in range(from, from + count):
		var person := RoadPerson.new(known)
		var rng := RandomNumberGenerator.new()
		rng.seed = turn
		person.make_plan(who, rng)
		if way != "choice":
			for bend in person.plan:
				bend.way = known.names.find(way)
				bend.late_m = 0.0
				bend.fast_mps = 0.0
				bend.right_m = 0.0
		person.lay_out()
		var driver := NoteDriver.new(known.notes[0], query, person)
		driver.effort = effort
		var line := NAN
		var where := ""
		var was_own := false
		while driver.car.z[RealCar.TIME] < 400.0 and not driver.is_over():
			driver.tick(TICK)
			if driver.is_on_their_own and not was_own:
				where += " %d" % int(driver.at_m)
			was_own = driver.is_on_their_own
			if is_nan(line) and driver.at_m >= driver.finish_m:
				line = driver.car.z[RealCar.TIME]
		print("ALONE %d %s %.2f s, lost the notes at%s" % [turn, way, line, where])
