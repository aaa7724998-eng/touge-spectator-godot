extends Node

## Are the roads what they should be, does everybody know every one of them, and does everybody drive like themselves?
##   godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn
## How they drive a whole road, alone and against each other: tools/run_match_gate.sh

const ROADS: Dictionary = {
	&"akina": [13, -0.07, -0.1], &"myogi": [2, -0.04, 0.04], &"usui": [4, -0.055, 0.09],
	&"akagi": [16, -0.09, -0.1], &"irohazaka": [28, -0.09, -0.1],
	&"shionari": [2, -0.05, 0.02], &"shimonaki": [6, -0.075, 0.075],
	&"shomaru": [7, -0.07, -0.02], &"tsubaki": [5, -0.07, -0.02],
}
const DRIFTERS: Array[StringName] = [&"fujiwara", &"kogashiwa", &"ryosuke", &"kyoichi"]

var _failures: Array[String] = []
var _stage: RaceStage = null
var _query: TrackQueryService = null


func _ready() -> void:
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)
	_run.call_deferred()


func _run() -> void:
	await get_tree().physics_frame
	_check_road()
	_check_home()
	_check_drain()
	_check_master()
	_check_brake_lamps()
	print("HANDLING CHECKS: %s" % ("ALL PASSED" if _failures.is_empty() else "%d FAILED" % _failures.size()))
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check_road() -> void:
	for track in WorldSim.tracks:
		var id := track.track_id
		var began := Time.get_ticks_msec()
		_stage.use_track(track)
		print("INFO: %s built in %d ms" % [id, Time.get_ticks_msec() - began])
		_query = _stage.track_query
		var lengths := track.get_sector_lengths()
		var edge := 0.0
		_assert(lengths.size() == track.sectors.size(), "%s: every sector has its road" % id)
		for i in range(lengths.size()):
			_assert(is_equal_approx(track.sectors[i].start_distance_m, edge), "%s: sector %d data starts where the road does" % [id, i])
			edge += lengths[i]
		_assert(absf(edge - track.total_length_m) < 0.5, "%s: data length matches the road" % id)

		var hairpins := 0
		var in_hairpin := false
		var steepest := 0.0
		var climb := 0.0
		for i in range(_query.get_sample_count()):
			var s := _query.get_downhill_sample(i)
			var tight := absf(float(s["curvature"])) > 1.0 / 20.0
			if tight and not in_hairpin:
				hairpins += 1
			in_hairpin = tight
			steepest = minf(steepest, float(s["slope"]))
			climb = maxf(climb, float(s["slope"]))
		var want: Array = ROADS[id]
		_assert(hairpins == want[0], "%s: %d real hairpins (got %d)" % [id, want[0], hairpins])
		_assert(steepest <= want[1] and climb >= want[2], "%s: falls and climbs (%.0f%% .. %+.0f%%)" % [id, steepest * 100.0, climb * 100.0])
		_check_skill(track)
		_check_apart(id)
		_check_laid_flat(track)
	_stage.use_track(WorldSim.tracks[0])
	_query = _stage.track_query


## The road the cars drive on bends where the one they practised does (tools/roads): once it lay 2 m beside it, uphill only.
func _check_laid_flat(track: TougeTrackData) -> void:
	for way: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
		if not track.supports(way):
			continue
		var road_id := "%s_%s" % [track.track_id, "dh" if way == RaceRule.Direction.DOWNHILL else "uh"]
		_query.set_direction(way)
		var road := NoteRoad.new(_query)
		var bends: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://tools/roads/%s.json" % road_id)) as Dictionary)["curv"]
		var heading := 0.0
		var worst := 0.0
		for i in range(1, mini(bends.size(), road.headings.size())):
			for j in range(-2, 3):                       # smoothed over five points, like tools/drive.py
				heading += (float(bends[clampi(i + j, 0, bends.size() - 1)]) + float(bends[clampi(i - 1 + j, 0, bends.size() - 1)])) / 10.0 * NoteRoad.STEP_M
			worst = maxf(worst, absf(heading - road.headings[i]))
		_assert(worst < 0.002, "%s: the road they drive is the one they practised (%.4f rad)" % [road_id, worst])
	_query.set_direction(RaceRule.Direction.DOWNHILL)


## The road never runs into itself: legs far apart along the way keep their distance.
func _check_apart(id: StringName) -> void:
	var points := _query.get_positions()
	var step := _query.total_length_m / maxf(points.size() - 1, 1)
	var skip := int(45.0 / step)
	var closest := INF
	for i in range(0, points.size(), 4):
		for j in range(i + skip, points.size(), 4):
			closest = minf(closest, Vector2(points[i].x - points[j].x, points[i].z - points[j].z).length())
	_assert(closest > 20.0, "%s: the road keeps clear of itself (%.0f m)" % [id, closest])


## Everybody has learned every road in every direction it is raced, stays on it, and only four slide.
func _check_skill(track: TougeTrackData) -> void:
	for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
		if not track.supports(direction):
			continue
		_query.set_direction(direction)
		var skill := RaceStage.get_skill(track.track_id, direction)
		var word := "%s %s" % [track.track_id, "down" if direction == RaceRule.Direction.DOWNHILL else "up"]
		var known := 0
		var off_road := 0
		var quickest := INF
		var slowest := 0.0
		for driver in WorldSim.drivers:
			if not skill.cars.has(driver.default_vehicle_id):
				continue
			known += 1
			quickest = minf(quickest, skill.laps[driver.default_vehicle_id])
			slowest = maxf(slowest, skill.laps[driver.default_vehicle_id])
			var racer := _make(driver, skill)
			for i in range(20, skill.count - 20, 3):
				off_road += 1 if absf(racer._own[i]) > float(_query.sample_at(i * RoadSkill.STEP_M)["width"]) / 2.0 - 1.0 else 0
		_assert(known == WorldSim.drivers.size(), "%s: everybody knows it (%d)" % [word, known])
		_assert(off_road == 0, "%s: all lines keep off the barrier (%d places)" % [word, off_road])
		_assert(slowest < quickest * 1.12, "%s: %.1f to %.1f s alone" % [word, quickest, slowest])
		var sliding: Array[StringName] = []
		for driver in WorldSim.drivers:
			if skill.slides.has(driver.default_vehicle_id):
				sliding.append(driver.driver_id)
		_assert(sliding.all(func(id: StringName) -> bool: return id in DRIFTERS and (id != &"fujiwara" or direction == RaceRule.Direction.DOWNHILL)), "%s: only who has learned the four-wheel drift slides, Takumi only downhill %s" % [word, sliding])
	_query.set_direction(RaceRule.Direction.DOWNHILL)


func _make(driver: DriverProfile, skill: RoadSkill) -> RaceDriver:
	return RoadDuel.make_driver(driver, WorldSim.get_vehicle_by_id(driver.default_vehicle_id), skill, _query, RandomNumberGenerator.new())


## Nobody gets anything on top of what the car can do; away from home they keep a little more in hand.
func _check_home() -> void:
	_stage.use_track(WorldSim.get_track_by_id(&"akina"))
	_query = _stage.track_query
	_query.set_direction(RaceRule.Direction.DOWNHILL)
	var skill := RaceStage.get_skill(&"akina", RaceRule.Direction.DOWNHILL)
	var good := true
	for driver in WorldSim.drivers:
		var home := driver.duplicate() as DriverProfile
		home.home_pass_id = &"akina"
		var away := driver.duplicate() as DriverProfile
		away.home_pass_id = &"nowhere"
		var most := _make(home, skill)._dares()
		var less := _make(away, skill)._dares()
		good = good and most <= 1.0 and less < most and less > 0.85
	_assert(good, "Nobody goes beyond the car, and everybody is best at home")


## The drain covers: Akina's lower hairpins, downhill, Takumi. Nobody else and nowhere else.
func _check_drain() -> void:
	for driver in WorldSim.drivers:
		for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
			_query.set_direction(direction)
			var hooks := _make(driver, RaceStage.get_skill(&"akina", direction))._drains.count(1)
			var may := driver.driver_id == &"fujiwara" and direction == RaceRule.Direction.DOWNHILL
			if may or hooks > 0:
				_assert(may and hooks > 20, "%s hooks the drain at Akina (%d places)" % [driver.driver_id, hooks])
	_query.set_direction(RaceRule.Direction.DOWNHILL)


## Bunta: on the best line to the centimetre, one press of the brake for a bend, the angle as smooth as the bend, one pass and nobody comes back.
func _check_master() -> void:
	for id: StringName in [&"akina", &"irohazaka", &"tsubaki"]:
		var track := WorldSim.get_track_by_id(id)
		_stage.use_track(track)
		_query = _stage.track_query
		_query.set_direction(RaceRule.Direction.DOWNHILL)
		var skill := RaceStage.get_skill(id, RaceRule.Direction.DOWNHILL)
		var rival := _make(WorldSim.get_driver_by_id(&"fujiwara"), skill)
		var master := _make(WorldSim.boss, skill) as MasterDriver
		var duel := RoadDuel.make(rival, master)
		rival.line_up(14.0, 0)
		master.line_up(0.0, 0)
		var bends := PackedFloat64Array()                # the bends of his line as he sees them (MasterDuel._reckon_pace)
		for i in range(master._count):
			bends.append(absf(master._bend_of(master._own, i)))
		bends = MasterDriver._smooth(bends, 5.0)
		var off := 0.0
		var presses := 0
		var wrong := 0
		var after_m := INF
		var used := 0.0
		var on_brake := false
		var twitch := 0.0
		var angles := PackedFloat64Array()
		var passes := 0
		var ahead := false
		while maxf(rival.at_m, master.at_m) < master.finish_m and angles.size() < 60000:
			duel.step(RoadDuel.TICK)
			if RoadDuel._read(duel._owns[1], duel._m, 1.0) == 1.0:
				off = maxf(off, absf(master.lat_m - master.lane_at(master.at_m, 1.0, 0.0)))
			else:
				after_m = INF                             # passing, on one half: other bends than those of his line
			var foot := master.car.z[RealCar.BRAKE]
			if foot > 0.05 and not on_brake and master.at_m > 60.0:
				presses += 1
				after_m = 1e6
				used = 0.0
			if on_brake and foot <= 0.02 and after_m < INF:               # let go: now the bend has to take all there is
				after_m = master.at_m
			on_brake = foot > (0.02 if on_brake else 0.05)
			if after_m < INF:
				var speed := master.car.get_speed()
				used = maxf(used, speed * speed * bends[mini(int(master.at_m / 2.0), bends.size() - 1)] / (MasterDuel.HOLDS_G * RealCar.G * skill.holds))
				if after_m < 1e6 and (master.car.z[RealCar.GAS] > 0.25 or master.at_m > after_m + 60.0):      # until he is on the gas again
					after_m = INF
					if used < 0.85 or used > 1.12:
						wrong += 1
						print("  braked before %.0f m, there %.2f of the grip" % [master.at_m, used])
			angles.append(master.car.get_angle())
			if angles.size() > 700:
				twitch = maxf(twitch, absf(angles[-1] - 2.0 * angles[-13] + angles[-25]) * 100.0)
			if master.at_m - rival.at_m > RoadDuel.LEADS_BY_M and not ahead:
				ahead = true
				passes += 1
			elif rival.at_m - master.at_m > RoadDuel.LEADS_BY_M and ahead:
				ahead = false
				passes += 1
		_assert(off < 0.02, "Bunta, %s: at most %.1f cm off the best line" % [id, off * 100.0])
		_assert(wrong == 0, "Bunta, %s: braked %d times, %d of them too much or too little" % [id, presses, wrong])
		_assert(twitch < 4.5, "Bunta, %s: the angle flows (%.1f rad/s2)" % [id, twitch])
		_assert(ahead and passes == 1, "Bunta, %s: one pass, and that is that (%d)" % [id, passes])
	_query.set_direction(RaceRule.Direction.DOWNHILL)


func _check_brake_lamps() -> void:
	var car := _stage.vehicle_a
	car.brake_input = 0.0
	car._update_visuals()
	var dark := not car.brake_lamps_on
	car.brake_input = 0.6
	car._update_visuals()
	_assert(dark and car.brake_lamps_on, "Brake lamps are lit while braking and only then")
	car.brake_input = 0.0


func _assert(ok: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failures.append(label)
