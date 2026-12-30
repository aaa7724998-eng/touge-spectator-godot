class_name RoadDuel
extends RefCounted

## Two cars with one rhythm. The road has a speed for every metre (the pace); each of the two is only some tenths of a second before or behind it. So who
## follows brakes where the other braked and never runs into him; closing in, going beside and passing is that time changing slowly, and the half of the
## road each one keeps to.
##
## Who comes closer where is what their cars and their knowledge of the road are worth on these metres (RaceDriver.get_slowness, learned with the real
## physics). Who sits on somebody's tail long enough tries something at the next bend: a move is a list of cues (metre of the road, what it is there),
## smooth in between. Whether it works is decided when it begins: by that worth, by nerve, by who defends how, and by luck.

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
const APART_M: float = 3.32              # sideways between two that are beside each other
const EASE_FROM_S: float = 0.75           # a leader without lights in the mirror takes it easier: from here on, and fully from there
const EASE_TO_S: float = 1.35
const EASES: float = 0.24
const WORTH: float = 1.25                 # differences between two cars are shown somewhat larger than they are
const SOFT: float = 2.6                   # 1/s: how smoothly the time follows what it should be
const ITCHES_S: float = 7.0              # behind somebody, until they want to try

# corners
const CORNER: float = 0.012               # 1/m
const CORNER_M: float = 14.0

# nerves
const FELT_S: float = 1.6                 # somebody behind: from there on they feel it, and where it is worst
const CLOSE_S: float = 0.6
const LOSING_S: float = 1.5               # somebody getting away: the chaser starts to worry, and is nearly beaten
const LOST_S: float = 3.5
const GONE_S: float = 6.0
const CALMS_S: float = 45.0
const DARK_S: float = 3.5

var both: Array[RaceDriver] = []
var spent_usec: int = 0                # for the phone: how long the last tick took to work out, and the longest one
var worst_usec: int = 0
var closest_m: float = INF             # between the two bodies, so far (tools)
var needs_m: float = NEEDS_M
var _gives: Array[float] = [0.5, 0.5]     # whose driving makes the gap: half of it each
var log_moves: bool = false
var tried: Dictionary = {}             # what they did, for tools: move -> [tried, worked]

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
var _apart: Array[float] = [0.0, 0.0]  # metres each one stands off the pace on the grid, gone after the start
var _itch: float = 0.0
var _quiet_till_m: float = 0.0         # after a move both catch their breath
var _gambled: bool = false
var _dark: Array[int] = [0, 0]
var _dark_till_s: Array[float] = [-1.0, -1.0]
var _decided_m: float = -1.0           # the corner somebody has thought about whether he gets it right

# the move that is on
var _ends_m: float = -INF
var _times: Array = []                 # cues: [metre, value]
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
	return MasterDriver.new(who, numbers, skill, query, rng) if who.is_master else RaceDriver.new(who, numbers, skill, query, rng)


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
	_itch = _rng.randf_range(-0.9, 0.3)
	_gambled = false
	_dark = [0, 0]
	_dark_till_s = [-1.0, -1.0]
	_decided_m = -1.0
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
	_owns = [[], []]
	_rights = [[], []]
	_calms = [[], []]
	_words = []
	_ends_m = -INF


static func _chance(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))


static func _read(list: Array, s: float, otherwise: float) -> float:
	if list.is_empty():
		return otherwise
	if s <= float(list[0][0]):
		return float(list[0][1])
	for i in range(1, list.size()):
		if s < float(list[i][0]):
			var t := (s - float(list[i - 1][0])) / (float(list[i][0]) - float(list[i - 1][0]))
			return lerpf(float(list[i - 1][1]), float(list[i][1]), t * t * t * (t * (t * 6.0 - 15.0) + 10.0))
	return float(list[-1][1])


# Every tick --------------------------------------------------------------------------------------------------------------------------------------

func step(dt: float) -> void:
	if both[0].is_on_grid or both[1].is_on_grid:
		_begin()
	_now += dt
	_m = pace_at(_now)
	_fast = lerpf(_fast, _slowest[mini(int(_now / STEP), _slowest.size() - 1)], 1.0 - exp(-dt * 1.2))
	var finish := both[0].finish_m
	if _times.is_empty():
		if _m < finish - 20.0:
			_drift(dt)
			_think(dt)
	else:
		_aim_s = _read(_times, _m, _aim_s)
		if _m > _ends_m:
			_clear()
	# critically damped: no kinks, whatever the aim does
	var to := _aim_s * clampf(SQUEEZES_MPS / maxf(_fast, 1.0), SQUEEZES_TO, STRETCHES_TO)
	var needs := needs_m / maxf(_fast, 8.0) * smoothstep(0.18, 0.38, absf(_aim_s))      # on the same line, not beside each other
	to = signf(_aim_s) * maxf(absf(to), needs)
	_closes += (SOFT * SOFT * 4.0 * (to - _gap_s) - 4.0 * SOFT * _closes) * dt
	_gap_s += _closes * dt
	var gone := smoothstep(_pace[0] + 15.0, _pace[0] + 130.0, _m)
	var stops := smoothstep(finish + 4.0, _pace[-1], _m) * 9.0      # both stop, one behind the other
	var places: Array[float] = [0.0, 0.0]
	var lanes: Array[float] = [0.0, 0.0]
	for i in range(2):
		var late := _gap_s * _gives[i] * (1.0 if i == 1 else -1.0)
		places[i] = pace_at(_now - late) + _apart[i] * (1.0 - gone) - (stops if late > 0.0 else 0.0)
		lanes[i] = both[i].lane_at(places[i], _read(_owns[i], _m, 1.0), _read(_rights[i], _m, 0.0))
	# each on a half: never closer than two cars need, softly
	var halves := (1.0 - _read(_owns[0], _m, 1.0)) * (1.0 - _read(_owns[1], _m, 1.0)) * absf(_read(_rights[0], _m, 0.0) - _read(_rights[1], _m, 0.0))
	if halves > 0.0:
		var way := 1.0 if _read(_rights[0], _m, 0.0) > _read(_rights[1], _m, 0.0) else -1.0
		var short := APART_M - (lanes[0] - lanes[1]) * way
		var push := (short + sqrt(short * short + 0.2)) / 4.0 * halves * way
		lanes[0] += push
		lanes[1] -= push
	for i in range(2):
		var driver := both[i]
		if driver.is_dark and _now > _dark_till_s[i]:
			driver.is_dark = false
		driver.show_at(places[i], lanes[i], _read(_calms[i], _m, 0.0), dt)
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
	closest_m = minf(closest_m, get_room())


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
	var follows := both[behind].follows_s
	x = maxf(x + clampf(rate, -0.12, 0.12) * dt, minf(x, follows))
	x = maxf(x, move_toward(x, follows, 0.05 * dt))
	_aim_s = x if front == 0 else -x
	for i in range(2):
		_feel(both[i], dt)
	if x < follows + LOOSER_S and _m > _quiet_till_m:
		_itch += dt / ITCHES_S * lerpf(0.5, 1.4, both[behind].who.overtaking_appetite) * clampf(1.0 - rate * 9.0, 0.45, 2.2) * (1.6 if spurt else 1.0)


func _feel(driver: RaceDriver, dt: float) -> void:
	var worry := clampf((FELT_S - driver.behind_s) / (FELT_S - CLOSE_S), 0.0, 1.0)
	if driver.ahead_s < GONE_S:
		worry = maxf(worry, clampf((driver.ahead_s - LOSING_S) / (LOST_S - LOSING_S), 0.0, 1.0))
	driver.level = minf(driver.level + worry * dt / driver._holds_out_s(), 1.0) if worry > 0.0 else maxf(driver.level - dt / CALMS_S, 0.0)


# What they do ------------------------------------------------------------------------------------------------------------------------------------

func _think(dt: float) -> void:
	var front := _leader()
	var behind := 1 - front
	var chaser := both[behind]
	var next := _get_corner(_m)
	if next < 0:
		return
	var corner := _corners[next]
	var left := chaser.finish_m - _m
	if not _gambled and left < 650.0:         # close to the end somebody who is behind may put everything on one card
		_gambled = true
		if absf(_aim_s) < 1.3 and _rng.randf() < 0.7 * chaser.who.risk_tolerance:
			chaser.is_gambling = true
			_itch += 0.7
	if corner.x != _decided_m and corner.x - _m < 90.0 and corner.x - _m > 78.0:
		_decided_m = corner.x
		for i in range(2):
			if _slips(i, corner):
				return
	if _itch < 1.0 or left < 160.0 or absf(_aim_s) > chaser.follows_s + LOOSER_S + 0.05:
		return
	_try(front, behind, next)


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
	if _rng.randf() > who.base_mistake_probability * 0.42 * shaky * shaky * (2.0 if driver.level >= 1.0 else 1.0):
		return false
	var broke := driver.level >= 1.0
	driver.level *= 0.2 if broke else 0.6
	var front := _leader()
	var x := absf(_aim_s)
	var outside := -corner.z
	var word: Array = [corner.x + 4.0, i, &"cracked" if broke else &"understeer", "MOVE_CRACKED" if broke else "MOVE_UNDERSTEER", NAN]
	if i == front and x < both[1 - front].follows_s + LOOSER_S:            # the door is open
		_note(&"slip", true)
		_inside(front, 1 - front, corner, true)
		_words.append(word)
		_words.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		return true
	_note(&"slip", false)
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


## How good are the chances of the one behind over these metres?
func _odds(front: int, behind: int, to_m: float) -> float:
	var a := both[behind]
	var b := both[front]
	var gains := (b.get_time_between(_m, to_m) - a.get_time_between(_m, to_m)) * WORTH
	var odds := -0.35 + 4.0 * gains + 1.0 * (a.who.overtaking_appetite - 0.75) + 0.8 * b.level - 0.8 * a.level - 1.1 * (b.who.defensive_block_affinity - 0.6)
	if a.is_gambling:
		odds += 0.5
	if a.is_dark:
		odds += 0.6
	return odds


func _try(front: int, behind: int, next: int) -> void:
	var corner := _corners[next]
	var chaser := both[behind]
	var leader := both[front]
	var away := corner.x - _m
	var after := _corners[next + 1] if next + 1 < _corners.size() else Vector3(INF, INF, 0.0)
	var limit := chaser.finish_m
	if away > 210.0:                          # a long straight: does the engine do it?
		if corner.x < limit and _rng.randf() < 0.75:
			_go_dark(behind)
			_straight(front, behind, corner, _rng.randf() < _chance(_odds(front, behind, corner.x) * 1.4))
		else:
			_itch = 0.6
		return
	if away < 84.0 or away > 125.0:           # wait for the place to begin
		return
	var swings_back := after.z == -corner.z and after.x - corner.y < 170.0 and after.x - corner.y > 24.0 and corner.y - corner.x < 130.0
	var blocks := _rng.randf() < 0.85 * leader.who.defensive_block_affinity
	if swings_back and after.y + 125.0 < limit and (blocks or _rng.randf() < 0.45):
		if _rng.randf() < 0.28:
			_feint(front, behind, corner)
			return
		_go_dark(behind)
		_outside(front, behind, corner, after, _rng.randf() < _chance(_odds(front, behind, after.y)))
	elif blocks and corner.y + 40.0 < limit:
		_feint(front, behind, corner)
	elif corner.y + 110.0 < limit:
		_go_dark(behind)
		_inside(front, behind, corner, _rng.randf() < _chance(_odds(front, behind, corner.y + 60.0) + 0.1))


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


## Beside him on the outside of one bend: that is the inside of the next one
func _outside(front: int, behind: int, one: Vector3, two: Vector3, works: bool) -> void:
	var x := absf(_aim_s)
	_note(&"outside", works)
	var middle := (one.x + one.y) / 2.0
	var between := (one.y + two.x) / 2.0
	_times = [[_m, _signed(front, x)], [one.x, _signed(front, 0.25)], [middle, _signed(front, 0.20)]]
	if works:
		_times.append_array([[between, _signed(front, 0.02)], [two.x, _signed(front, -0.02)], [two.y + 35.0, _signed(front, -0.40)], [two.y + 120.0, _signed(front, -0.62)]])
	else:
		_times.append_array([[between, _signed(front, 0.06)], [two.x + 4.0, _signed(front, 0.12)], [two.y + 60.0, _signed(front, both[behind].follows_s + 0.06)]])
	var home := two.y + (28.0 if works else 40.0)
	_lane(behind, -one.z, one.x - 80.0, one.x - 40.0, home, home + 60.0)
	_lane(front, one.z, one.x - 70.0, one.x - 14.0, home + 14.0, home + 70.0)
	_calms[behind] = [[one.x - 24.0, 0.0], [one.x, 0.35], [two.y - 20.0, 0.35], [two.y + 20.0, 0.0]]
	_calms[front] = _calms[behind].duplicate()
	_words = [[one.x - 50.0, behind, &"outside_pass", "MOVE_OUTSIDE_PASS", -one.z], [one.x - 20.0, front, &"", "", one.z],
		[home + 50.0, behind, &"", "", 0.0], [home + 60.0, front, &"", "", 0.0]]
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
	_words = [[corner.x - 46.0, behind, &"inside_pass", "MOVE_INSIDE_PASS", corner.z], [corner.x - 20.0, front, &"", "", -corner.z],
		[home + 45.0, behind, &"", "", 0.0], [home + 55.0, front, &"", "", 0.0]]
	if hooks:
		driver.hooks_from_m = corner.x - 6.0
		driver.hooks_to_m = corner.y - 4.0
	_finish_plan(maxf(home + 70.0, corner.y + 118.0), works, behind)


## Out of the slipstream on a long straight
func _straight(front: int, behind: int, corner: Vector3, works: bool) -> void:
	var x := absf(_aim_s)
	_note(&"straight", works)
	var long := minf(corner.x - 30.0 - _m, 430.0)
	var half := corner.z
	_times = [[_m, _signed(front, x)], [_m + long * 0.5, _signed(front, 0.03)]]
	if works:
		_times.append_array([[_m + long, _signed(front, -0.42)], [_m + long + 60.0, _signed(front, -0.55)]])
	else:
		_times.append_array([[_m + long * 0.65, _signed(front, 0.04)], [_m + long, _signed(front, both[behind].follows_s)]])
	_lane(behind, half, _m + 6.0, _m + long * 0.24, _m + long * 0.92, _m + long + 45.0)
	_lane(front, -half, _m + 10.0, _m + long * 0.26, _m + long * 0.95, _m + long + 60.0)
	_words = [[_m + long * 0.15, behind, &"outside_pass" if half < 0.0 else &"inside_pass", "MOVE_SLIPSTREAM", half], [_m + long * 0.2, front, &"", "", -half],
		[_m + long + 40.0, behind, &"", "", 0.0], [_m + long + 50.0, front, &"", "", 0.0]]
	_finish_plan(_m + long + 65.0, works, behind)


## Metres between the two bodies, seen from above; below 0 they would touch
func get_room() -> float:
	if absf(both[0].at_m - both[1].at_m) > 9.0:
		return INF
	var best := -INF
	var a := both[0].car
	var b := both[1].car
	var between := Vector2(b.z[RealCar.X] - a.z[RealCar.X], b.z[RealCar.Y] - a.z[RealCar.Y])
	for heading: float in [a.z[RealCar.HEADING], a.z[RealCar.HEADING] + PI / 2.0, b.z[RealCar.HEADING], b.z[RealCar.HEADING] + PI / 2.0]:
		var axis := Vector2.from_angle(heading)
		var room := absf(between.dot(axis))
		for car: RealCar in [a, b]:
			var nose := Vector2.from_angle(car.z[RealCar.HEADING])
			room -= absf(nose.dot(axis)) * (car.nose_m + car.tail_m) / 2.0 + absf(nose.orthogonal().dot(axis)) * car.half_width
		best = maxf(best, room)
	return best
