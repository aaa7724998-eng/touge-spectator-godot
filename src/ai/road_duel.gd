class_name RoadDuel
extends RefCounted

## Two cars with one rhythm. The road has a speed for every metre (the pace); each of the two is only some tenths of a second before or behind it. So who
## follows brakes where the other braked and never runs into him; closing in, going beside and passing is that time changing slowly, and the half of the
## road each one keeps to.
##
## Who comes closer where is what their cars and their knowledge of the road are worth on these metres (RaceDriver.get_slowness, learned with the real
## physics). A move is a scene for two, played by both together: a list of cues (metre of the road, what it is there), smooth in between.
## Which scene it is comes out of a sum: before every bend and on every straight, how many m/s is the one behind really faster here (_edge)? Enough: he goes
## past. Enough on the way in but not on the way out: they cross over. Not enough, but he cannot wait any longer: the door is shut.

const TICK: float = 1.0 / 120.0
const LEADS_BY_M: float = 2.0             # beside each other nobody has passed yet

# the pace
const PACE_G: float = 1.30                # how fast bends are taken, for the eye: a third above what the tires would hold
const PULLS: float = 4.6                  # m/s2 out of a bend, at most
const SLOWS: float = 7.5                  # and into it
const STOPS: float = 10.0                 # after the finish line
const SEES_S: float = 3.6                 # so long before a slow bend the one behind leaves room again
const FASTEST_MPS: float = 58.0
const STEP: float = 0.05                  # s between two entries of the pace

# the time between the two
const LOOSER_S: float = 0.25              # so much further back than he likes to follow he can still try something
const SQUEEZES_MPS: float = 15.0         # faster than this the same distance is less time: up to so much of it is taken off
const SQUEEZES_TO: float = 0.58
const STRETCHES_TO: float = 1.3          # and in the slowest hairpins it is more
const NEEDS_M: float = 7.0               # from the middle of one car to the other in a slow bend, however good the one behind is
const BUMPER_M: float = 1.0               # between the nose of the one behind and the tail in front of him in a bend, as they are drawn
const NEED_EVERY_M: float = 4.0           # that is worked out for every so many metres of road, a moment before they come there
const AIR_M: float = 0.72                  # between the doors of two that are beside each other
const EASE_FROM_S: float = 0.75           # a leader without lights in the mirror takes it easier: from here on, and fully from there
const EASE_TO_S: float = 1.35
const EASES: float = 0.24
const WORTH: float = 1.0                   # differences between two cars as large as they are; more, and the same ones win everywhere
const SHIES: float = 5.0                  # 1/s: how quickly they give each other room when it gets too tight
const SOFT: float = 2.6                   # 1/s: how smoothly the time follows what it should be
const ITCHES_S: float = 7.0              # behind somebody, until they want to try

# the sum: m/s the one behind is faster than the other one
const PASSES_MPS: float = 1.5             # on the way in and through: he is past
const FAKES_MPS: float = 0.6              # less will do if the other one covers the wrong side
const CROSSES_MPS: float = 0.7            # so much faster out of the bend the one who was passed comes back underneath
const SWITCHES_MPS: float = 0.9           # the leader has shut the inside but comes in too fast: so much faster out of the bend is enough to cut in behind his tail
const SWITCH_FROM_M: float = 38.0        # a shorter bend has no room for it
const SWITCH_S: float = 1.5              # nor one so fast that crossing over takes less than this
const CROSSING_M: float = 0.6              # between the bumpers while the nose goes past the other one's tail
const CUTS_MPS: float = 6.5               # the inside is also the shorter way round: there he may gain faster than anywhere else
const AHEAD_AT_EXIT_M: float = 4.0        # and at the end of the bend he is past
const DIVES_COST_MPS: float = 1.0         # who dives in on the inside comes out slower
const CLOSES_MPS: float = 4.5              # nobody draws up faster than this, whatever the scene asks for
const OPENS_MPS: float = 8.0
const LAUNCH_M: float = 14.0              # further back nobody tries anything at a bend, middle to middle
const TOW_MPS: float = 2.1                # in the slipstream
const TOW_FROM_M: float = 24.0
const TOW_TO_M: float = 1.0               # so close he has to be before he pulls out: metres of air between the bumpers
const TOW_KEEPS_M: float = 0.75           # and never closer than that
const PULLS_OUT_MPS: float = 2.2          # and so much faster
const STRAIGHT_MPS: float = 4.2           # nobody flies past: 15 km/h at the very most
const GETS_OUT_S: float = 1.7             # from behind him to beside his line
const STRAIGHT_M: float = 170.0           # that much road before the next bend, once both are out of the last one, makes it a straight

const HOOKS: float = 0.6                  # at so many of the hairpins with drains

# with a strategist (Strategist, Calls)
const ASKS_EVERY_M: float = 330.0         # not at every bend: a question has to be worth it
const ASKS_WITHIN_S: float = 0.6          # the one behind is so close, or within LAUNCH_M
const ASKS_TO_M: float = 96.0             # before the bend: by then the answer has to be there
const THINKS_S: float = 0.7               # on the road; the picture nearly stands still (SimClock.think), so that is seven seconds
const FOOLED: float = 0.25                # to be seen through gets on anybody's nerves: more mistakes, and only the old habits are left
const HOPELESS_MPS: float = -2.4          # read right, but so much slower here: not even then

# corners
const CORNER: float = 0.012               # 1/m
const CORNER_M: float = 14.0

# nerves
const FELT_S: float = 1.6                 # somebody behind: from there on they feel it, and where it is worst
const CLOSE_S: float = 0.6
const LOSING_S: float = 1.5               # somebody getting away: the chaser starts to worry, and is nearly beaten
const LOST_S: float = 3.5
const CRACKS_AT: float = 0.8              # so full of it, a mistake is a big one
const SHADOWS_S: float = 0.06             # who sits on somebody's tail on purpose sits closer, and is felt more
const SHADOWS: float = 1.7
const GONE_S: float = 6.0
const CALMS_S: float = 45.0
const DARK_S: float = 3.5

var both: Array[RaceDriver] = []
var spent_usec: int = 0                # for the phone: how long the last tick took to work out, and the longest one
var worst_usec: int = 0
var closest_m: float = INF             # between the two bodies, so far (tools)
var needs_m: float = NEEDS_M
var _needs: PackedFloat32Array = PackedFloat32Array()    # from middle to middle, every NEED_EVERY_M, 0: not worked out yet
var _needs_front: int = -1               # who was in front then
var _need_m: float = NEEDS_M
var _gives: Array[float] = [0.5, 0.5]     # whose driving makes the gap: half of it each
var log_moves: bool = false
var tried: Dictionary = {}             # what they did, for tools: move -> [tried, worked]

var strategist: Strategist = null      # somebody in front of the screen has a say in what one of the two does at a bend

var _asked_m: float = -INF
var _asked_bend: int = -1
var _frame: int = -1
var _rng: RandomNumberGenerator
var _pace: PackedFloat64Array = PackedFloat64Array()
var _slowest: PackedFloat64Array = PackedFloat64Array()
var _corners: Array[Vector3] = []      # from, to, +1 a bend to the right
var _now: float = 0.0
var _m: float = 0.0                    # where the pace is
var _fast: float = 1.0                 # the slowest the pace gets in the next seconds, m/s, evened out
var _aim_s: float = 0.0                # how far car 1 should be behind car 0, seconds; below 0 it is in front
var _gap_s: float = 0.0
var _closes: float = 0.0
var _shies_m: float = 0.0              # what they give each other when it gets too tight after all
var _shies: float = 0.0
var _beside_m: float = 0.0             # sideways between the two
var _apart: Array[float] = [0.0, 0.0]  # metres each one stands off the pace on the grid, gone after the start
var _itch: float = 0.0
var _quiet_till_m: float = 0.0         # after a move both catch their breath
var _gambled: bool = false
var _pressed_m: float = 0.0            # where somebody was last told that he sits on the other one's tail
var _hooked_m: float = -INF
var _links_m: float = 0.0
var _dark: Array[int] = [0, 0]
var _dark_till_s: Array[float] = [-1.0, -1.0]
var _weighed_m: float = -1.0           # the bend, and the straight, for which the sum is done
var _tow_m: float = -1.0
var _tow_mps: float = 0.0
var _decided_m: float = -1.0           # the corner somebody has thought about whether he gets it right

# the move that is on
var _ends_m: float = -INF
var _times: Array = []                 # cues: [metre, value]
var _in_metres: bool = false           # the values are metres between the two, not seconds
var _to_the_metre: bool = false        # and they are meant for exactly there: no lag
var _owns: Array[Array] = [[], []]
var _rights: Array[Array] = [[], []]
var _calms: Array[Array] = [[], []]
var _words: Array[Array] = []          # [metre, car, id, key, half of the road afterwards, or NAN]


func _init(a: RaceDriver, b: RaceDriver) -> void:
	both = [a, b]
	a.other = b
	b.other = a
	_rng = a._rng
	_find_corners()


## The one engine for everybody, and the other one for the master (MasterDriver, MasterDuel)
static func make(a: RaceDriver, b: RaceDriver) -> RoadDuel:
	return MasterDuel.new(a, b) if a is MasterDriver or b is MasterDriver else RoadDuel.new(a, b)


static func make_driver(who: DriverProfile, spec: VehicleSpec, skill: RoadSkill, query: TrackQueryService, rng: RandomNumberGenerator) -> RaceDriver:
	var numbers := load("res://resources/cars/%s.tres" % spec.get_numbers_id()) as CarNumbers
	var driver := MasterDriver.new(who, numbers, skill, query, rng) if who.is_master else RaceDriver.new(who, numbers, skill, query, rng)
	driver.measure(CarBodyShapes.of(spec.silhouette_type))
	driver.leans = deg_to_rad(spec.leans_deg)
	return driver


## Whoever comes first in this tick of the game drives both.
func advance(delta: float, frame: int) -> void:
	if frame == _frame:
		return
	_frame = frame
	var from := Time.get_ticks_usec()
	var steps := maxi(ceili(delta / TICK - 0.01), 1)
	for _step in range(steps):
		step(delta / steps)
	spent_usec = Time.get_ticks_usec() - from
	worst_usec = maxi(worst_usec, spent_usec)


# The road ----------------------------------------------------------------------------------------------------------------------------------------

func _find_corners() -> void:
	var curv := both[0]._curv
	var i := 0
	while i < curv.size():
		if absf(curv[i]) < CORNER:
			i += 1
			continue
		var a := i
		var way := signf(curv[i])
		while i < curv.size() and curv[i] * way >= CORNER:
			i += 1
		if not _corners.is_empty() and _corners[-1].z == way and a * 2.0 - _corners[-1].y < 24.0:
			_corners[-1].y = i * 2.0
		elif (i - a) * 2.0 >= CORNER_M:
			_corners.append(Vector3(a * 2.0, i * 2.0, way))


func _reckon_pace(from_m: float) -> void:
	var a := both[0]
	var b := both[1]
	var road := a.road
	var holds := PACE_G * RealCar.G * a.skill.holds
	var power := (a._numbers.pulls[0] + b._numbers.pulls[0]) / 2.0 * 1.15
	var air := (a._numbers.pulls[2] + b._numbers.pulls[2]) / 2.0
	var count := road.headings.size()
	var finish := int(a.finish_m / 2.0)
	var first := int(from_m / 2.0)
	var speeds := PackedFloat64Array()
	speeds.resize(count)
	for i in range(count):
		var bend := 0.0
		for driver in both:
			bend += absf(driver._bend_of(driver._own, i)) / 2.0
		speeds[i] = minf(sqrt(holds / maxf(bend, 1e-3)), FASTEST_MPS)
	for _turn in range(3):                    # no jerks
		var before := speeds.duplicate()
		for i in range(4, count - 4):
			var sum := 0.0
			for j in range(-4, 5):
				sum += before[i + j]
			speeds[i] = sum / 9.0
	speeds[first] = 1.0
	for i in range(first + 1, count):
		var v := speeds[i - 1]
		var pull := maxf(minf(PULLS * a.skill.holds, power / v) - air * v * v - RealCar.G * road.slopes[i], 0.2)
		speeds[i] = minf(speeds[i], sqrt(v * v + 4.0 * pull))
	speeds[count - 4] = 1.0
	for i in range(count - 5, first, -1):
		speeds[i] = minf(speeds[i], sqrt(speeds[i + 1] * speeds[i + 1] + 4.0 * (STOPS if i > finish else SLOWS * a.skill.holds)))
	_lay_out(speeds, from_m, road.length_m)


## Speeds every 2 m -> where the pace is at every moment
func _lay_out(speeds: PackedFloat64Array, from_m: float, length_m: float) -> void:
	var count := speeds.size()
	_pace.clear()
	var s := from_m
	while s < length_m - 7.0 and _pace.size() < 20000:
		_pace.append(s)
		var at := s / 2.0
		s += maxf(lerpf(speeds[int(at)], speeds[mini(int(at) + 1, count - 1)], at - int(at)), 1.0) * STEP
	# from the end: the slowest of what comes
	_slowest.resize(_pace.size())
	var reach := int(SEES_S / STEP)
	for i in range(_pace.size()):
		var least := INF
		for j in range(maxi(i - 12, 0), mini(i + reach, _pace.size() - 1), 4):
			least = minf(least, (_pace[j + 1] - _pace[j]) / STEP)
		_slowest[i] = minf(least, FASTEST_MPS)


## Where the pace is at this moment
func pace_at(time_s: float) -> float:
	var f := clampf(time_s / STEP, 1.0, _pace.size() - 3.001)
	var i := int(f)
	return cubic_interpolate(_pace[i], _pace[i + 1], _pace[i - 1], _pace[i + 2], f - i)


# The start ---------------------------------------------------------------------------------------------------------------------------------------

## As soon as both stand there: the pace takes a moment to work out, and nobody should see that at the start
func prepare() -> void:
	var middle := (both[0].grid_m + both[1].grid_m) / 2.0
	if both[0].is_on_grid and both[1].is_on_grid and (_pace.is_empty() or absf(_pace[0] - middle) > 0.1):
		_reckon_pace(middle)


func _begin() -> void:
	prepare()
	both[0].is_on_grid = false
	both[1].is_on_grid = false
	var middle := (both[0].grid_m + both[1].grid_m) / 2.0
	_now = STEP
	_m = middle
	_fast = 1.0
	_gap_s = 0.0
	_aim_s = 0.0
	_closes = 0.0
	_shies_m = 0.0
	_shies = 0.0
	_itch = _rng.randf_range(-0.9, 0.3)
	_gambled = false
	_pressed_m = _m + 500.0
	_hooked_m = -INF
	_links_m = 0.0
	_dark = [0, 0]
	_dark_till_s = [-1.0, -1.0]
	_decided_m = -1.0
	_weighed_m = -1.0
	_tow_m = -1.0
	_tow_mps = 0.0
	_asked_m = -INF
	if strategist != null:
		strategist.is_asking = false
	closest_m = INF
	_apart = [both[0].grid_m - middle, both[1].grid_m - middle]
	_clear()
	var lanes: Array[int] = [both[0].side, both[1].side]
	if lanes[0] == 0:                         # one behind the other
		var front := 0 if _apart[0] > 0.0 else 1
		_times = [[_m, 0.0], [_m + 130.0, _signed(front, both[1 - front].follows_s + 0.15)]]
		_ends_m = _m + 130.0
		_quiet_till_m = _m + 300.0
		return
	# side by side: the better launch, a little luck
	var better := (both[0]._numbers.pulls[0] - both[1]._numbers.pulls[0]) / 40.0 + (both[0]._numbers.pulls[1] - both[1]._numbers.pulls[1]) / 5.0
	var front := _who_launches(better)
	var way := 1.0 if front == 0 else -1.0
	_times = [[_m, 0.0], [_m + 90.0, 0.06 * way], [_m + 260.0, (both[1 - front].follows_s + 0.08) * way]]
	for i in range(2):
		_owns[i] = [[_m + 200.0, 0.0], [_m + 280.0, 1.0]]
		_rights[i] = [[_m + 200.0, 1.0 if lanes[i] == 1 else 0.0], [_m + 280.0, 0.0]]
		_words.append([_m + 280.0, i, &"", "", 0.0])
	_ends_m = _m + 285.0
	_quiet_till_m = _m + 330.0


func _who_launches(better: float) -> int:
	return 0 if _rng.randf() < _chance(0.7 * better + 0.8 * (both[0].who.focus - both[1].who.focus)) else 1


func _clear() -> void:
	_times = []
	_in_metres = false
	_to_the_metre = false
	_owns = [[], []]
	_rights = [[], []]
	_calms = [[], []]
	_words = []
	_ends_m = -INF


static func _chance(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))


static func _read(list: Array, s: float, otherwise: float, evenly: bool = false) -> float:
	if list.is_empty():
		return otherwise
	if s <= float(list[0][0]):
		return float(list[0][1])
	for i in range(1, list.size()):
		if s < float(list[i][0]):
			var t := (s - float(list[i - 1][0])) / (float(list[i][0]) - float(list[i - 1][0]))
			if evenly:
				return lerpf(float(list[i - 1][1]), float(list[i][1]), t)
			return lerpf(float(list[i - 1][1]), float(list[i][1]), t * t * t * (t * (t * 6.0 - 15.0) + 10.0))
	return float(list[-1][1])


# Every tick --------------------------------------------------------------------------------------------------------------------------------------

func step(dt: float) -> void:
	if both[0].is_on_grid or both[1].is_on_grid:
		_begin()
	_now += dt
	var was := _m
	_m = pace_at(_now)
	_stay_apart(_m - was)
	_fast = lerpf(_fast, _slowest[mini(int(_now / STEP), _slowest.size() - 1)], 1.0 - exp(-dt * 1.2))
	var finish := both[0].finish_m
	if _times.is_empty():
		if _m < finish - 20.0:
			_drift(dt)
			_think(dt)
	else:
		if not _in_metres:
			_aim_s = _read(_times, _m, _aim_s)
		if _m > _ends_m:
			_clear()
	# critically damped: no kinks, whatever the aim does
	var squeeze := clampf(SQUEEZES_MPS / maxf(_fast, 1.0), SQUEEZES_TO, STRETCHES_TO)
	var to := _aim_s * squeeze
	_need_m = lerpf(_need_m, _get_need(), 1.0 - exp(-dt * 4.0))
	var wide := both[0].half_m + both[1].half_m
	var needs := _need_m / maxf(_fast, 8.0)   # on the same line, not beside each other
	if _times.is_empty() and _tow_mps > 0.0:
		needs = (_get_length_m() + TOW_KEEPS_M) / get_speed()
	elif not _times.is_empty():
		needs *= maxf(smoothstep(0.18, 0.38, absf(_aim_s)), 1.0 - smoothstep(wide + 0.1, wide + 0.45, _beside_m))      # only who is out from behind him may draw level
	to = signf(_aim_s) * maxf(absf(to), needs)
	if _in_metres and not _times.is_empty():
		var soon := get_speed() / SOFT if _to_the_metre else 0.0      # what it follows now is there that much later, when the speed is another one
		to = _read(_times, _m + soon, 0.0, true) / (_speed_at(_m + soon) if _to_the_metre else get_speed())        # evenly: just as much faster all the way
		_aim_s = to / squeeze
	var wants := to - _gap_s
	if wants * _gap_s < 0.0:                  # drawing up to somebody: at a speed that can be believed
		var most := (CUTS_MPS if _to_the_metre else CLOSES_MPS) / (get_speed() * SOFT)
		wants = clampf(wants, -most, most)
	elif _beside_m > wide + 0.1 and get_gap_m() < 7.0 and not _times.is_empty():      # nor does anybody shoot away from beside him
		var most := OPENS_MPS / (get_speed() * SOFT)
		wants = clampf(wants, -most, most)
	_closes += (SOFT * SOFT * 4.0 * wants - 4.0 * SOFT * _closes) * dt
	_gap_s += _closes * dt
	var gone := smoothstep(_pace[0] + 15.0, _pace[0] + 130.0, _m)
	var stops := smoothstep(finish + 4.0, _pace[-1], _m) * 9.0      # both stop, one behind the other
	var places: Array[float] = [0.0, 0.0]
	var lanes: Array[float] = [0.0, 0.0]
	for i in range(2):
		var late := _gap_s * _gives[i] * (1.0 if i == 1 else -1.0)
		places[i] = pace_at(_now - late) + _apart[i] * (1.0 - gone) - (stops if late > 0.0 else 0.0)
		lanes[i] = both[i].lane_at(places[i], _read(_owns[i], _m, 1.0), _read(_rights[i], _m, 0.0))
	# each on a half, but leaning on each other: the lines of the two halves are more than four metres apart
	var halves := (1.0 - _read(_owns[0], _m, 1.0)) * (1.0 - _read(_owns[1], _m, 1.0)) * absf(_read(_rights[0], _m, 0.0) - _read(_rights[1], _m, 0.0))
	if _to_the_metre:                         # changing sides: nobody is pushed while they cross
		halves = halves * halves * halves
	if halves > 0.0:
		var way := 1.0 if _read(_rights[0], _m, 0.0) > _read(_rights[1], _m, 0.0) else -1.0
		var push := (_get_apart(places, way) - (lanes[0] - lanes[1]) * way) / 2.0 * halves * gone * way
		lanes[0] += push
		lanes[1] -= push
		var shift := 0.0                      # one of them at the barrier: both move over, softly
		for i in range(2):
			var over := both[i].get_over(places[i], lanes[i], _read(_calms[i], _m, 0.0))
			shift -= signf(lanes[i]) * (over + sqrt(over * over + 0.03)) / 2.0
		shift *= halves * gone
		lanes[0] += shift
		lanes[1] += shift
	_beside_m = absf(lanes[0] - lanes[1])
	for i in range(2):
		var driver := both[i]
		if driver.is_dark and _now > _dark_till_s[i]:
			driver.is_dark = false
		driver.show_at(places[i], lanes[i], _read(_calms[i], _m, 0.0), dt)
	for i in range(2):
		_tell_of_links(both[i])
	for i in range(2):
		var gap := both[1 - i].at_m - both[i].at_m
		var seconds := absf(_gap_s)
		both[i].ahead_s = seconds if gap > 0.0 else INF
		both[i].behind_s = seconds if gap <= 0.0 else INF
		both[i].near = absf(gap) < 12.0
	while not _words.is_empty() and _m >= float(_words[0][0]):
		var word: Array = _words.pop_front()
		var driver := both[int(word[1])]
		if not is_nan(float(word[4])):
			driver.side = int(word[4])
		if StringName(word[2]) != &"":
			driver.told.append([word[2], word[3]])
	var room := get_room()
	closest_m = minf(closest_m, room)
	_shies += (SHIES * SHIES * (maxf(AIR_M * 0.7 - room, 0.0) * 5.0 - _shies_m) - 2.0 * SHIES * _shies) * dt      # softly, nobody twitches
	_shies_m += _shies * dt


## Still beside each other when both should go back to their own lines (he had further to come than usual): then they stay where they are until one is past
func _stay_apart(moved: float) -> void:
	if _owns[0].size() < 2 or _owns[1].size() < 2 or get_gap_m() > _get_length_m() + 0.3:
		return
	var home := minf(float(_owns[0][-2][0]), float(_owns[1][-2][0]))
	if _m < home or _m - moved > home + 0.01 or float(_owns[0][-1][1]) != 1.0 or float(_owns[1][-1][1]) != 1.0:
		return
	for i in range(2):
		for list: Array in [_owns[i], _rights[i]]:
			for k: int in [-2, -1]:
				list[k][0] = float(list[k][0]) + moved
	for word in _words:
		word[0] = float(word[0]) + moved
	_ends_m += moved
	_quiet_till_m += moved


## Between the two lines when they are beside each other: a car's width, more the further they are sideways, more again if one is further round than the other
func _get_apart(places: Array[float], way: float) -> float:
	var angles: Array[float] = [0.0, 0.0]
	for i in range(2):
		angles[i] = both[i].angle_at(places[i]) * (1.0 - _read(_calms[i], _m, 0.0))
	var bend := 0.0
	for off: float in [-9.0, -4.5, 0.0, 4.5, 9.0]:
		bend += both[0].curve_at((places[0] + places[1]) / 2.0 + off) / 5.0
	var turned := angles[0] - angles[1] + bend * clampf(places[0] - places[1], -6.0, 6.0)      # the road turns between them as well
	var wide := both[0].half_m + both[1].half_m
	var bodies := wide / cos((angles[0] + angles[1]) / 2.0) + _get_length_m() / 2.0 * (sqrt(turned * turned + 0.004) - 0.03)
	var slides := smoothstep(-0.05, 0.42, maxf(absf(angles[0]), absf(angles[1])))
	bodies += _shies_m + 0.9 * slides * smoothstep(0.5, 4.0, absf(places[0] - places[1]))      # nose beside door, both turning in: that needs some more
	return AIR_M + bodies + (both[0].pivots_m * sin(angles[0]) - both[1].pivots_m * sin(angles[1])) * way


## Three bends or more in one slide: that is worth a word
func _tell_of_links(driver: RaceDriver) -> void:
	if driver.links.size() < 2 or _m < _links_m:
		return
	var i := driver.links.bsearch(driver.at_m)
	if i + 1 < driver.links.size() and driver.links[i] - driver.at_m < 4.0 and driver.links[i + 1] - driver.links[i] < 170.0:
		_links_m = _m + 1300.0
		_note(&"linked", true)
		driver.told.append([&"commit", "MOVE_LINKED"])


func _leader() -> int:
	return 0 if _gap_s >= 0.0 else 1


## Nobody tries anything: the time between them grows and shrinks with what each is worth on this bit of road
func _drift(dt: float) -> void:
	var front := _leader()
	var behind := 1 - front
	var x := absf(_aim_s)
	var slow_front := both[front].get_slowness(both[front].at_m)
	var slow_behind := both[behind].get_slowness(both[behind].at_m)
	var rate := (slow_behind / slow_front - 1.0) * WORTH
	var spurt := both[0].finish_m - _m < RaceRuleController.LAST_SPURT_M
	if not spurt:                             # no lights in the mirror: eight tenths will do
		rate -= EASES * smoothstep(EASE_FROM_S, EASE_TO_S, x)
	var follows := both[behind].follows_s - (SHADOWS_S if both[behind].who.own_moves.has(&"shadow") else 0.0)
	x = maxf(x + clampf(rate, -0.12, 0.12) * dt, minf(x, follows))
	if _tow_mps > 0.0:                        # a straight, and he is faster: the slipstream draws him in, as fast as that and no faster
		x = move_toward(x, 0.05, _tow_mps / get_speed() * dt)
	else:
		x = maxf(x, move_toward(x, follows, (0.05 if x > follows * 0.85 else 0.2) * dt))
	_aim_s = x if front == 0 else -x
	for i in range(2):
		_feel(both[i], dt)
	if x < follows + LOOSER_S and _m > _quiet_till_m:
		_itch += dt / ITCHES_S * lerpf(0.5, 1.4, both[behind].who.overtaking_appetite) * clampf(1.0 - rate * 9.0, 0.45, 2.2) * (1.6 if spurt else 1.0)


func _feel(driver: RaceDriver, dt: float) -> void:
	var worry := clampf((FELT_S - driver.behind_s) / (FELT_S - CLOSE_S), 0.0, 1.0)
	if driver.ahead_s < GONE_S:
		worry = maxf(worry, clampf((driver.ahead_s - LOSING_S) / (LOST_S - LOSING_S), 0.0, 1.0))
	if worry > 0.0 and driver.other.who.own_moves.has(&"shadow") and driver.behind_s < FELT_S:
		worry *= SHADOWS
	driver.level = minf(driver.level + worry * dt / driver._holds_out_s(), 1.0) if worry > 0.0 else maxf(driver.level - dt / CALMS_S, 0.0)


# What they do ------------------------------------------------------------------------------------------------------------------------------------

func _think(dt: float) -> void:
	var front := _leader()
	var behind := 1 - front
	var chaser := both[behind]
	var next := _get_corner(_m)
	var corner := _corners[next] if next >= 0 else Vector3(both[0].finish_m + 90.0, both[0].finish_m + 130.0, 1.0)      # no bend any more: the finish
	if corner.x - _m < 60.0:
		_tow_mps = 0.0
	var left := chaser.finish_m - _m
	if not _gambled and left < 650.0:         # close to the end somebody who is behind may put everything on one card
		_gambled = true
		if absf(_aim_s) < 1.3 and _rng.randf() < 0.7 * chaser.who.risk_tolerance:
			chaser.is_gambling = true
			_note(&"gamble", true)
			_itch = maxf(_itch, 0.0) + 1.0
	if next >= 0 and corner.x != _decided_m and corner.x - _m < 90.0 and corner.x - _m > 78.0:
		_decided_m = corner.x
		for i in range(2):
			if _slips(i, corner):
				return
		if _hooks_in(front, corner) or _hooks_in(behind, corner):
			return
	if left < 130.0:
		return
	if strategist != null and strategist.is_asking:
		if _m > strategist.till_m:
			answer(-1)
		return
	_press(behind)
	var about := _find_question(next) if strategist != null and _tow_mps <= 0.0 else -1
	if about >= 0:
		_ask(front, behind, about)
		return
	if (corner.x - _m > STRAIGHT_M and _is_straight()) or _tow_mps > 0.0:
		_think_of_the_straight(front, behind, corner)
	elif strategist == null and corner.x != _weighed_m and corner.x - _m < 125.0 and corner.x - _m > 96.0 and _m > _quiet_till_m:
		_weighed_m = corner.x
		if get_gap_m() < LAUNCH_M:
			_think_of_the_bend(front, behind, next)


## The bend to ask about now, or -1. Not always the next one: where bend follows bend they are already in one when the question comes
func _find_question(next: int) -> int:
	if next < 0 or _m < _quiet_till_m or _m < _asked_m + ASKS_EVERY_M or get_gap_m() > maxf(LAUNCH_M, get_speed() * ASKS_WITHIN_S):
		return -1
	var from := _m + ASKS_TO_M + THINKS_S * get_speed()
	for i in range(next, _corners.size()):
		var one := _corners[i]
		if one.x > from + 45.0:
			return -1
		if one.x > from:
			return i if one.y + 110.0 < both[0].finish_m and (i == 0 or one.x - _corners[i - 1].y > 10.0) else -1
	return -1


func _ask(front: int, behind: int, next: int) -> void:
	var bend := _corners[next]
	_asked_m = _m
	_asked_bend = next
	var attacks := strategist.car == behind
	var way := 1.0 if attacks else -1.0
	var rival := both[1 - strategist.car]
	var theirs := Calls.choose(rival.who, not attacks, rival.level, strategist.heard[strategist.car][attacks], _rng)
	strategist.ask(attacks, theirs, bend, _worth(both[behind], both[front], bend.x - 80.0, bend.y + 60.0) * way, _m, bend.x - ASKS_TO_M)


## The call of the strategist (Calls), or -1: the driver decides alone
func answer(call: int) -> void:
	if strategist == null or not strategist.is_asking:
		return
	var car := strategist.car
	var attacks := strategist.attacks
	var theirs := strategist.theirs
	var alone := call < 0
	if alone:
		call = Calls.choose(both[car].who, attacks, both[car].level, strategist.heard[1 - car][not attacks], _rng)
	strategist.settle(call, alone)
	_play_out(call if attacks else theirs, theirs if attacks else call, _asked_bend)


## Two calls meet: the scene that comes of it. Read right, it works unless he is hopelessly slower here; read wrong, never; else the sum decides as always
func _play_out(attack: int, defence: int, next: int) -> void:
	var front := _leader()
	var behind := 1 - front
	var one := _corners[next]
	var verdict := Calls.judge(attack, defence)
	var works := verdict >= 0 and _edge(front, behind, one.x - 80.0, one.y + 60.0) > (HOPELESS_MPS if verdict > 0 else PASSES_MPS)
	if verdict != 0:
		var fooled := both[front if verdict > 0 else behind]
		fooled.level = minf(fooled.level + FOOLED, 1.0)
	var free := one.y - one.x > SWITCH_FROM_M and _cuts_over(one) >= _speed_at(one.x) * SWITCH_S and (next + 1 >= _corners.size() or _corners[next + 1].x - one.y > 14.0)
	match attack:
		Calls.Attack.INSIDE:
			if verdict < 0:
				_feint(front, behind, one)
			elif not works and defence == Calls.Defence.LATE and free and _is_past_in_time(one):
				_cross(front, behind, one)
			else:
				_inside(front, behind, one, works)
		Calls.Attack.CUT:
			if not works:
				_finds_no_gap(front, behind, one)
			elif free:
				_switch(front, behind, one)
			else:                             # too short a bend to change sides in it: the other one runs wide, and he goes through
				_inside(front, behind, one, true)
				_words.insert(1, [one.x - 18.0, front, &"understeer", "MOVE_UNDERSTEER", NAN])
		Calls.Attack.OUTSIDE:
			var two := _corners[next + 1] if next + 1 < _corners.size() else Vector3(INF, INF, 0.0)
			if two.z != -one.z or two.x - one.y > 170.0 or two.y + 125.0 > both[0].finish_m:
				two = Vector3(one.y + 26.0, one.y + 60.0, -one.z)      # no bend the other way: he has to be past on the way out
			_outside(front, behind, one, two, works)
	if works and absf(_aim_s) > 0.7 and not _in_metres:        # further back than usual: he closes up on the way to the bend already
		var soon := maxf(one.x - 62.0, _m + 34.0)
		if soon < float(_times[1][0]) - 10.0:
			_times.insert(1, [soon, _signed(front, 0.55)])
	if verdict < 0:                           # and it costs him some metres
		_times[-1][1] = _signed(front, both[behind].follows_s + 0.25)


## The next corner that begins after s
func _get_corner(s: float) -> int:
	for i in range(_corners.size()):
		if _corners[i].x > s:
			return i
	return -1


## Under pressure somebody brakes too late and runs wide. Whoever is behind may go through there
func _slips(i: int, corner: Vector3) -> bool:
	var driver := both[i]
	var who := driver.who
	var shaky := 1.0 + lerpf(1.3, 0.4, who.composure_under_pressure) * driver.level
	if _rng.randf() > who.base_mistake_probability * 0.42 * shaky * shaky * (2.6 if driver.level >= CRACKS_AT else 1.0) * (1.8 if driver.is_gambling else 1.0):
		return false
	var broke := driver.level >= CRACKS_AT
	driver.level *= 0.2 if broke else 0.6
	if broke:
		_note(&"crack", true)
	var front := _leader()
	var x := absf(_aim_s)
	var outside := -corner.z
	var word: Array = [corner.x + 4.0, i, &"cracked" if broke else &"understeer", "MOVE_CRACKED" if broke else "MOVE_UNDERSTEER", NAN]
	if i == front and x < both[1 - front].follows_s + LOOSER_S and get_gap_m() < CLOSES_MPS * 0.8 * (corner.y + 20.0 - _m) / get_speed():            # the door is open
		_note(&"slip", true)
		_inside(front, 1 - front, corner, true)
		_words.append(word)
		_words.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		return true
	_note(&"slip", false)
	x = maxf(x, both[1 - front].follows_s)    # out of the slipstream first: there is no room to slide about
	var costs := 0.35 if i != front else -minf(0.35, x - both[1 - front].follows_s)
	_times = [[_m, _signed(front, x)], [corner.y + 30.0, _signed(front, x + costs)]]
	_lane(i, outside, corner.x - 10.0, corner.x + 25.0, corner.y + 20.0, corner.y + 70.0)
	_words = [word]
	_ends_m = corner.y + 75.0
	return true


## x seconds behind the car that is in front now; below 0: past it
func _signed(front: int, x: float) -> float:
	return x if front == 0 else -x


## Over to one half between two metres, and home between two others
func _lane(i: int, half: float, from_m: float, there_m: float, back_m: float, home_m: float) -> void:
	from_m = maxf(from_m, _m)
	there_m = maxf(there_m, from_m + 36.0)
	back_m = maxf(back_m, there_m)
	var right := 1.0 if half > 0.0 else 0.0
	_owns[i] = [[from_m, 1.0], [there_m, 0.0], [back_m, 0.0], [home_m, 1.0]]
	_rights[i] = [[from_m, 0.0], [there_m, right], [back_m, right], [home_m, 0.0]]


func _note(id: StringName, worked: bool) -> void:
	var had: Array = tried.get(id, [0, 0])
	tried[id] = [int(had[0]) + 1, int(had[1]) + (1 if worked else 0)]
	if log_moves:
		print("MOVE %.0f m %.0f s gap %.2f %s %s" % [_m, _now, _gap_s, id, "works" if worked else "fails"])


## The sum everything comes from: m/s the one behind is faster between these two metres. What car and driver are worth there, how well each of them gets it right
## this time, nerves, everything on one card, and a leader who cannot see him or knows how to make himself wide
func _edge(front: int, behind: int, from_m: float, to_m: float) -> float:
	var a := both[behind]
	var b := both[front]
	var edge := _worth(a, b, from_m, to_m)
	edge += _rng.randfn(0.0, lerpf(1.9, 0.9, a.who.focus)) - _rng.randfn(0.0, lerpf(1.9, 0.9, b.who.focus))
	edge += 1.0 * (b.level - a.level) + 1.0 * (a.who.overtaking_appetite - 0.75) - 1.6 * (b.who.defensive_block_affinity - 0.6)
	return edge + (1.2 if a.is_gambling else 0.0) + (0.8 if a.is_dark else 0.0)


## The part of it that can be known beforehand
static func _worth(a: RaceDriver, b: RaceDriver, from_m: float, to_m: float) -> float:
	var far := to_m - from_m
	var edge := (far / maxf(a.get_time_between(from_m, to_m), 0.1) - far / maxf(b.get_time_between(from_m, to_m), 0.1)) * WORTH
	return clampf(edge * 0.6, -1.6, 1.6)      # the better car is not past at every bend


## He does not want past yet: he sits there and waits until the other one breaks
func _press(behind: int) -> void:
	var driver := both[behind]
	if driver.who.own_moves.has(&"shadow") and _m > _pressed_m and get_gap_m() < 14.0 and both[1 - behind].level > 0.3 and _m > _quiet_till_m:
		_pressed_m = _m + 1600.0
		_note(&"shadow", true)
		driver.told.append([&"commit", "MOVE_SHADOW"])


## Akina, the lower hairpins, Takumi, downhill: the inside wheels in the drain, whether he hunts or is hunted. It brings him a tenth or two
func _hooks_in(i: int, corner: Vector3) -> bool:
	var driver := both[i]
	if not driver._drains.slice(int(corner.x / 2.0), int(corner.y / 2.0)).has(1) or get_gap_m() > 30.0 or _m < _quiet_till_m or _m - _hooked_m < 300.0 or _rng.randf() > HOOKS:
		return false
	_hooked_m = _m
	_note(&"hook", true)
	var front := _leader()
	var x := absf(_aim_s)
	var then := maxf(x - 0.16, minf(x, 0.38)) if i != front else x + 0.16
	_times = [[_m, _signed(front, x)], [corner.x, _signed(front, x)], [corner.y + 40.0, _signed(front, then)]]
	driver.hooks_from_m = corner.x - 6.0
	driver.hooks_to_m = corner.y - 4.0
	_ends_m = corner.y + 42.0
	return true


## Before a bend: which scene do these two play here?
func _think_of_the_bend(front: int, behind: int, next: int) -> void:
	var one := _corners[next]
	var two := _corners[next + 1] if next + 1 < _corners.size() else Vector3(INF, INF, 0.0)
	var limit := both[0].finish_m
	var swings := two.z == -one.z and two.x - one.y < 170.0 and two.x - one.y > 24.0 and one.y - one.x < 130.0 and two.y + 125.0 < limit
	var ends := one.y + 110.0 < limit
	if _itch < 0.0 or not (swings or ends):
		return
	if _itch > 0.6:
		_go_dark(behind)
	var middle := (one.x + one.y) / 2.0
	var leader := both[front].who
	var free := ends and one.y - one.x > SWITCH_FROM_M and _cuts_over(one) >= _speed_at(one.x) * SWITCH_S and two.x - one.y > 14.0
	if free:                                  # the door inside is shut, but he is too fast for that line and runs wide
		var after := _edge(front, behind, middle, one.y + 90.0)
		if after > SWITCHES_MPS - (0.8 if both[behind].who.own_moves.has(&"cross") else 0.0) and _rng.randf() < 0.65 + 0.35 * leader.defensive_block_affinity:
			_switch(front, behind, one)
			return
	if swings:                                # the outside here is the inside there
		var through := _edge(front, behind, one.x - 60.0, two.y)
		if through > PASSES_MPS:
			_outside(front, behind, one, two, true)
			return
		if through > FAKES_MPS and _rng.randf() < leader.defensive_block_affinity:
			_fake(front, behind, one, two)
			return
	if ends:
		var enters := _edge(front, behind, one.x - 80.0, middle)
		if enters > PASSES_MPS:
			var knows := both[front].who.own_moves.has(&"cross")
			var leaves := _edge(behind, front, middle, one.y + 90.0) + DIVES_COST_MPS       # the other way round: the one who was passed
			if free and _is_past_in_time(one) and leaves > (CROSSES_MPS - 1.5 if knows else CROSSES_MPS + 1.0):
				_cross(front, behind, one)
			else:
				_inside(front, behind, one, true)
			return
	if _itch < 1.0:                           # he is not faster here, and can wait
		return
	if both[behind].who.own_moves.has(&"shadow") and _rng.randf() < 0.6:
		_itch = 0.3
		return
	if _rng.randf() < 0.3 + 0.6 * leader.defensive_block_affinity:
		_feint(front, behind, one)
	elif swings:
		_outside(front, behind, one, two, false)
	elif ends:
		_inside(front, behind, one, false)


func _speed_at(s: float) -> float:
	var i := clampi(_pace.bsearch(s), 1, _pace.size() - 1)
	return maxf((_pace[i] - _pace[i - 1]) / STEP, 5.0)


## On a straight: how much faster is he in the slipstream, does it bring him close enough, and is there enough road left?
func _think_of_the_straight(front: int, behind: int, corner: Vector3) -> void:
	if corner.x != _tow_m:
		_tow_m = corner.x
		_tow_mps = 0.0
		if get_gap_m() < TOW_FROM_M and _m > _quiet_till_m and corner.x < both[0].finish_m + 200.0:
			if _itch > 0.6:
				_go_dark(behind)
			_tow_mps = clampf(TOW_MPS + _edge(front, behind, _m, corner.x - 40.0) * 0.6, 0.0, STRAIGHT_MPS)
			if _tow_mps < 0.8:
				_tow_mps = 0.0
			else:                             # from where he really is, no jump
				_aim_s = _gap_s / clampf(SQUEEZES_MPS / maxf(_fast, 1.0), SQUEEZES_TO, STRETCHES_TO)
		return
	if _tow_mps <= 0.0 or get_gap_m() > _get_length_m() + TOW_TO_M:
		return
	var mps := _tow_mps
	_tow_mps = 0.0
	var left := minf(corner.x, both[0].finish_m) - _m
	var speed := _speed_at(_m + 110.0)
	var beside_m := speed * GETS_OUT_S + 5.4 / mps * speed
	var past_m := beside_m + 9.0 / mps * speed
	if mps >= PULLS_OUT_MPS and (past_m < left - 40.0 or (beside_m < left - 25.0 and corner.y + 125.0 < both[0].finish_m)):
		_straight(front, behind, corner, mps, true)
	elif _itch >= 1.0 and left > 200.0:
		_straight(front, behind, corner, mps, false)


## Out of the last bend, both of them, and pointing down the road again
func _is_straight() -> bool:
	var next := _get_corner(_m)
	var last := next - 1 if next >= 0 else _corners.size() - 1
	return last < 0 or minf(both[0].at_m, both[1].at_m) > _corners[last].y + 22.0


## m/s of the pace
func get_speed() -> float:
	return maxf((pace_at(_now + STEP) - pace_at(_now)) / STEP, 5.0)


func get_gap_m() -> float:
	return absf(both[0].at_m - both[1].at_m)


## From the middle of one car to the middle of the other when the bumpers meet
func _get_length_m() -> float:
	return (both[0].front_m + both[0].back_m + both[1].front_m + both[1].back_m) / 2.0


## Lights off for a pass nobody sees coming
func _go_dark(i: int) -> void:
	var driver := both[i]
	if _dark[i] < 2 and _rng.randf() < 0.45 * driver.who.blind_attack_affinity:
		_dark[i] += 1
		_dark_till_s[i] = _now + DARK_S
		driver.is_dark = true


func _finish_plan(ends_m: float, worked: bool, chaser: int) -> void:
	_ends_m = ends_m
	_itch = _rng.randf_range(-0.9, 0.3) + (0.35 if worked else 0.0)      # who was passed wants it back; now sooner, now later
	_quiet_till_m = ends_m + 40.0
	both[chaser].level *= 0.5 if worked else 1.0


## He looks at the inside, the door is shut, he drops back behind
func _feint(front: int, behind: int, corner: Vector3) -> void:
	var x := absf(_aim_s)
	var a := corner.x
	_note(&"feint", false)
	_times = [[_m, _signed(front, x)], [a - 20.0, _signed(front, both[behind].follows_s - 0.02)], [corner.y, _signed(front, both[behind].follows_s)]]
	_lane(behind, corner.z, a - 74.0, a - 44.0, a - 36.0, a - 2.0)
	_lane(front, corner.z, a - 58.0, a - 22.0, corner.y, corner.y + 45.0)
	_words = [[a - 60.0, behind, &"inside_pass", "MOVE_INSIDE_PASS", corner.z], [a - 34.0, front, &"blocking", "MOVE_BLOCKING", corner.z],
		[a, behind, &"", "", 0.0], [corner.y + 30.0, front, &"", "", 0.0]]
	_finish_plan(corner.y + 50.0, false, behind)


## He waits on the outside for the other one to run wide, and the other one does not
func _finds_no_gap(front: int, behind: int, corner: Vector3) -> void:
	var a := corner.x
	_note(&"no_gap", false)
	_times = [[_m, _aim_s], [a, _signed(front, both[behind].follows_s)], [corner.y + 40.0, _signed(front, both[behind].follows_s + 0.04)]]
	_lane(behind, -corner.z, a - 78.0, a - 44.0, a - 30.0, a + 6.0)
	_words = [[a - 60.0, behind, &"", "", -corner.z], [a + 4.0, behind, &"commit", "MOVE_NO_GAP", 0.0]]
	_finish_plan(corner.y + 50.0, false, behind)


## Beside him on the outside of one bend: that is the inside of the next one
func _outside(front: int, behind: int, one: Vector3, two: Vector3, works: bool, id: StringName = &"outside") -> void:
	var x := absf(_aim_s)
	_note(id, works)
	var middle := (one.x + one.y) / 2.0
	var between := (one.y + two.x) / 2.0
	_times = [[_m, _signed(front, x)], [one.x, _signed(front, 0.25)], [middle, _signed(front, 0.20)]]
	if works:
		_times.append_array([[between, _signed(front, 0.02)], [two.x, _signed(front, -0.02)], [two.y + 35.0, _signed(front, -0.40)], [two.y + 120.0, _signed(front, -0.62)]])
	else:
		_times.append_array([[between, _signed(front, 0.10)], [maxf(two.x, between + 6.0), _signed(front, 0.24)], [two.y + 60.0, _signed(front, both[behind].follows_s + 0.06)]])
	var home := two.y + (28.0 if works else 40.0)
	_lane(behind, -one.z, one.x - 80.0, one.x - 40.0, home, home + 60.0)
	_lane(front, one.z, one.x - 70.0, one.x - 14.0, home + 14.0, home + 70.0)
	_calms[behind] = [[one.x - 24.0, 0.0], [one.x, 0.35], [two.y - 20.0, 0.35], [two.y + 20.0, 0.0]]
	_calms[front] = _calms[behind].duplicate()
	_words = [[one.x - 50.0, behind, &"outside_pass", "MOVE_OUTSIDE_PASS", -one.z], [one.x - 20.0, front, &"", "", one.z],
		[home + 50.0, behind, &"", "", 0.0], [home + 60.0, front, &"", "", 0.0]]
	if works and both[behind]._drains.slice(int(two.x / 2.0), int(two.y / 2.0)).has(1):       # the inside there, with the drain
		both[behind].hooks_from_m = two.x - 6.0
		both[behind].hooks_to_m = two.y - 4.0
	_finish_plan(maxf(home + 72.0, two.y + 122.0), works, behind)


## Later on the brakes and in on the inside
func _inside(front: int, behind: int, corner: Vector3, works: bool) -> void:
	var x := absf(_aim_s)
	_note(&"inside", works)
	var middle := (corner.x + corner.y) / 2.0
	_times = [[_m, _signed(front, x)], [corner.x - 8.0, _signed(front, 0.16)], [middle, _signed(front, 0.03)]]
	if works:
		_times.append_array([[corner.y + 40.0, _signed(front, -0.34)], [corner.y + 115.0, _signed(front, -0.60)]])
	else:                                     # too fast in, wide on the way out: the other one cuts back under him
		_times.append_array([[corner.y + 6.0, _signed(front, 0.05)], [corner.y + 90.0, _signed(front, both[behind].follows_s + 0.08)]])
	var home := corner.y + (36.0 if works else 62.0)
	var driver := both[behind]
	var hooks := works and driver._drains.slice(int(corner.x / 2.0), int(corner.y / 2.0)).has(1)
	_lane(behind, corner.z, corner.x - 78.0, corner.x - 32.0, home, home + 55.0)
	_lane(front, -corner.z, corner.x - 70.0, corner.x - 14.0, home + 8.0, home + 65.0)
	_calms[behind] = [[corner.x - 24.0, 0.0], [corner.x, 0.75 if hooks else 0.35], [corner.y - 20.0, 0.75 if hooks else 0.35], [corner.y + 20.0, 0.0]]
	_calms[front] = [[corner.x - 24.0, 0.0], [corner.x, 0.35], [corner.y - 20.0, 0.35], [corner.y + 20.0, 0.0]]
	var late := driver.who.own_moves.has(&"late_brake")
	if late:                                  # the other one's lamps are lit, his are not: all of it is made up on the brakes
		_times[1] = [corner.x - 46.0, _signed(front, minf(x, 0.42))]
		_times.insert(2, [corner.x + 6.0, _signed(front, 0.10)])
		_note(&"late_brake", works)
	_words = [[corner.x - 46.0, behind, &"inside_pass", "MOVE_LATE_BRAKE" if late else "MOVE_INSIDE_PASS", corner.z], [corner.x - 20.0, front, &"", "", -corner.z],
		[home + 45.0, behind, &"", "", 0.0], [home + 55.0, front, &"", "", 0.0]]
	if hooks:
		driver.hooks_from_m = corner.x - 6.0
		driver.hooks_to_m = corner.y - 4.0
	_finish_plan(maxf(home + 70.0, corner.y + 118.0), works, behind)


## He shows himself on the inside, the other one covers it, and he is gone round the outside
func _fake(front: int, behind: int, one: Vector3, two: Vector3) -> void:
	_outside(front, behind, one, two, true, &"fake")
	var a := one.x
	var x := absf(float(_times[0][1]))
	_times[1] = [a - 8.0, _signed(front, minf(x, 0.36))]
	_times[2] = [(one.x + one.y) / 2.0 + 4.0, _signed(front, 0.20)]
	var shows := 1.0 if one.z > 0.0 else 0.0
	_owns[behind][0] = [maxf(a - 96.0, _m), 1.0]
	_owns[behind][1] = [maxf(a - 62.0, _m + 34.0), 0.0]
	_rights[behind] = [[maxf(a - 96.0, _m), 0.0], [maxf(a - 62.0, _m + 34.0), shows], [a - 58.0, shows], [a + 2.0, 1.0 - shows], _rights[behind][2], _rights[behind][3]]
	_words[0] = [a - 74.0, behind, &"inside_pass", "MOVE_INSIDE_PASS", one.z]
	_words.insert(1, [a - 40.0, front, &"blocking", "MOVE_BLOCKING", one.z])
	_words[2] = [a - 16.0, behind, &"outside_pass", "MOVE_FAKE", -one.z]


## The switch: the leader holds the inside but came in too fast and runs wide. The one outside throws the car in at that very moment, his nose goes past the
## other one's tail, in the middle of the bend they have changed sides, and at the end of it he is past
func _switch(front: int, behind: int, corner: Vector3) -> void:
	_note(&"switch", true)
	var way := 1.0 if front == 0 else -1.0
	_times = [[_m, get_gap_m() * way]]
	_cuts_in(front, behind, corner, corner.x - 26.0)
	_words.push_front([corner.x - 40.0, front, &"blocking", "MOVE_BLOCKING", corner.z])
	_finish_plan(_ends_m, true, behind)


## The same after a dive: on the brakes past him on the inside, too fast for it, and the one who was passed cuts back in behind his tail
func _cross(front: int, behind: int, corner: Vector3) -> void:
	_note(&"cross", true)
	var way := 1.0 if behind == 0 else -1.0
	var gap := get_gap_m()
	_times = [[_m, -gap * way], [maxf(corner.x - 66.0, _m + 26.0), -minf(gap, 7.0) * way]]
	_cuts_in(behind, front, corner, corner.x - 60.0)
	_words.push_front([corner.x - 62.0, behind, &"inside_pass", "MOVE_INSIDE_PASS", corner.z])
	_finish_plan(_ends_m, false, behind)


## For a dive that is answered he has to be past, all of him, before they turn in
func _is_past_in_time(corner: Vector3) -> bool:
	return ((corner.x - 4.0 - _m) / get_speed() - 0.5) * CUTS_MPS * 0.9 > get_gap_m() + 7.0


## Over how many metres they change sides
func _cuts_over(corner: Vector3) -> float:
	var far := corner.y - corner.x
	return clampf(maxf(far * 0.6, _speed_at(corner.x) * SWITCH_S), 22.0, far * 0.7)


func _cuts_in(wide: int, under: int, corner: Vector3, stands: float) -> void:
	_in_metres = true
	_to_the_metre = true
	var way := 1.0 if wide == 0 else -1.0
	var over := _cuts_over(corner)
	var from := corner.x - 4.0
	var out := corner.y
	_times.append_array([[from, (_get_length_m() + CROSSING_M + 0.3) * way], [from + over * 0.8, (_get_length_m() + CROSSING_M) * way], [out, -AHEAD_AT_EXIT_M * way], [out + 45.0, -9.0 * way], [out + 130.0, -13.0 * way]])
	var inner := 1.0 if corner.z > 0.0 else 0.0
	var begins := maxf(minf(corner.x - 78.0, stands - 36.0), _m)
	stands = maxf(stands, begins + 34.0)
	var home := out + 45.0
	var goes := home + 58.0
	_owns[wide] = [[begins, 1.0], [stands, 0.0], [home + 6.0, 0.0], [goes + 8.0, 1.0]]
	_rights[wide] = [[begins, 0.0], [stands, inner], [from - 3.0, inner], [from - 3.0 + over, 1.0 - inner], [home + 6.0, 1.0 - inner], [goes + 8.0, 0.0]]
	_owns[under] = [[begins, 1.0], [stands, 0.0], [home, 0.0], [goes, 1.0]]
	_rights[under] = [[begins, 0.0], [stands, 1.0 - inner], [from + 2.0, 1.0 - inner], [from + 2.0 + over, inner], [home, inner], [goes, 0.0]]
	_calms[wide] = [[corner.x - 24.0, 0.0], [corner.x, 0.35], [out - 20.0, 0.35], [out + 20.0, 0.0]]
	_calms[under] = [[corner.x - 24.0, 0.0], [corner.x, 0.2], [out - 20.0, 0.2], [out + 20.0, 0.0]]
	_words = [[corner.x - 30.0, under, &"", "", -corner.z], [from + 3.0, under, &"switchback", "MOVE_CROSS", corner.z], [from + over * 0.5, wide, &"", "", -corner.z],
		[goes - 8.0, under, &"", "", 0.0], [goes, wide, &"", "", 0.0]]
	_ends_m = out + 132.0


## Out of the slipstream: from right behind him, slowly past, just as much faster as the sum says. If the bend comes first he has the inside there
func _straight(front: int, behind: int, corner: Vector3, mps: float, works: bool) -> void:
	_note(&"straight", works)
	var speed := _speed_at(_m + 110.0)
	var half := corner.z
	var way := 1.0 if front == 0 else -1.0
	var gap := get_gap_m()
	var over := _m + maxf(speed * GETS_OUT_S, 56.0)  # until there he is only getting out from behind him
	var past := over + (gap + 9.0) / mps * speed
	var home := past + 10.0
	_in_metres = true
	if works:
		if past < corner.x - 40.0 or corner.x > both[0].finish_m:
			_times = [[_m, gap * way], [over, gap * way], [past, -9.0 * way], [past + 180.0, -14.0 * way]]
		else:                                 # beside each other into the bend
			home = corner.y + 36.0
			_times = [[_m, gap * way], [over, gap * way], [maxf(corner.x - 10.0, over + 60.0), 0.8 * way], [(corner.x + corner.y) / 2.0 + 10.0, -0.5 * way],
				[corner.y + 45.0, -8.0 * way], [corner.y + 115.0, -13.0 * way]]
	else:                                     # his nose is beside the other one's door, and that is all there is
		var there := over + 2.2 / mps * speed
		home = maxf(there + 60.0, _m + 110.0)
		_times = [[_m, gap * way], [over, gap * way], [there, 3.6 * way], [there + 60.0, 6.8 * way], [there + 220.0, 13.0 * way]]
	var goes := home + 58.0
	_lane(behind, half, _m, over - 2.0, home, goes)
	_lane(front, -half, _m, over - 6.0, home + 6.0, goes + 8.0)
	if home > corner.x:
		for i in range(2):
			_calms[i] = [[corner.x - 24.0, 0.0], [corner.x, 0.35], [corner.y - 20.0, 0.35], [corner.y + 20.0, 0.0]]
	_words = [[_m + 30.0, behind, &"outside_pass" if half < 0.0 else &"inside_pass", "MOVE_SLIPSTREAM", half], [_m + 34.0, front, &"", "", -half],
		[goes - 8.0, behind, &"", "", 0.0], [goes, front, &"", "", 0.0]]
	_finish_plan(maxf(goes + 10.0, float(_times[-1][0])), works, behind)


## How far apart they have to be on the same line around here: the tail in front is out, the inside is the shorter way, so in a hairpin it is more
func _get_need() -> float:
	var front := _leader()
	if front != _needs_front or _needs.is_empty():
		_needs_front = front
		_needs.resize(int(both[0].road.length_m / NEED_EVERY_M) + 1)
		_needs.fill(0.0)
	var from := maxi(int((_m - 5.0) / NEED_EVERY_M), 0)
	var to := mini(int((_m + get_speed() + 5.0) / NEED_EVERY_M) + 1, _needs.size() - 1)
	var most := needs_m
	for i in range(from, to):
		if _needs[i] == 0.0:
			_needs[i] = _reckon_need(i * NEED_EVERY_M, both[front], both[1 - front])
		most = maxf(most, _needs[i])
	return most


func _reckon_need(s: float, leader: RaceDriver, chaser: RaceDriver) -> float:
	var gap := _get_length_m() + BUMPER_M
	if absf(leader.curve_at(s)) < CORNER and absf(leader.curve_at(s + 8.0)) < CORNER and absf(leader.curve_at(s - 8.0)) < CORNER:
		return gap
	for _try in range(6):
		var room := _measure(leader, leader.pose_at(s + gap / 2.0), chaser, chaser.pose_at(s - gap / 2.0))
		if room > BUMPER_M - 0.05:
			break
		gap += BUMPER_M - room
	return minf(gap, 11.0)


## Metres between the two bodies as they are drawn, seen from above; below 0 they would touch
func get_room() -> float:
	if absf(both[0].at_m - both[1].at_m) > 9.0:
		return INF
	var a := both[0].car.z
	var b := both[1].car.z
	return _measure(both[0], Vector3(a[RealCar.X], a[RealCar.Y], a[RealCar.HEADING]), both[1], Vector3(b[RealCar.X], b[RealCar.Y], b[RealCar.HEADING]))


static func _measure(one: RaceDriver, a: Vector3, two: RaceDriver, b: Vector3) -> float:
	var nose_a := Vector2.from_angle(a.z)
	var nose_b := Vector2.from_angle(b.z)
	var long_a := (one.front_m + one.back_m) / 2.0
	var long_b := (two.front_m + two.back_m) / 2.0
	var between := Vector2(b.x - a.x, b.y - a.y) + nose_b * (two.front_m - long_b) - nose_a * (one.front_m - long_a)
	var best := -INF
	for axis: Vector2 in [nose_a, nose_a.orthogonal(), nose_b, nose_b.orthogonal()]:
		best = maxf(best, absf(between.dot(axis)) - absf(nose_a.dot(axis)) * long_a - absf(nose_a.orthogonal().dot(axis)) * one.half_m
			- absf(nose_b.dot(axis)) * long_b - absf(nose_b.orthogonal().dot(axis)) * two.half_m)
	return best
