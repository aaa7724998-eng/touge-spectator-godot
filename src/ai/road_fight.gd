class_name RoadFight
extends RefCounted

## Two of them on one road who fight: link 5, the same as tools/fight.py; change it there first.
##
## There is room for two cars only when each keeps to a half of the road, so every driver has practised the whole road three times: for themselves, on the right
## half and on the left one. _weave() goes over from one to the other; the speed comes from the line that is really driven. Nobody gets faster by a fight.
## Behind: stay a car length and a little behind. Before every bend they reckon: with my speed on that half and his, where is my nose when he turns in? At his rear
## wheel is enough for the inside, for the outside it has to be level. If neither, wait for the next bend. Once beside him stay beside him: outside of this bend is
## the inside of the next. In front: one block per bend, over once the other one's nose is at the rear wheel. Then he gets his half.
## Everybody sees with a delay: a door can be shut too late, and what a knock does then is up to the two cars (RealCar.meet_car).

const SEES_S: float = 0.25         # until they notice what the other one does
const CROSS: float = 3.5           # going over to another line: m/s2 sideways at most on a straight, and at least so many metres
const CROSS_M: float = 24.0
const EASY: float = 7.0            # m/s2 sideways they allow themselves on the way over, or what the lines themselves ask
const ALL: float = 8.0             # and for everything together: whoever brakes hard cannot also cross
const BRAKES: float = 9.0          # m/s2 with the foot all the way down
const ROWS: int = 170              # of 2 m, woven ahead
const WEAVES_EVERY_M: float = 40.0
const NOSE_M: float = 1.2          # behind somebody on the same line: metres between nose and tail, and so many seconds more
const NOSE_S: float = 0.10
const LIFTS: float = 8.0
const MOST_HOLD_MPS: float = 6.0
const HARD: float = 5.0            # m/s2: when it takes more than that not to run into him, everything else is forgotten
const TRIES_S: float = 0.9         # closer than this to the car in front they think of passing
const HUNTS_S: float = 2.5         # somebody that close in front: they use nearly all of the grip
const HUNTS: float = 0.99
const INSIDE_M: float = 3.2        # so much of him (centre to centre) may still be in front when he turns in
const OUTSIDE_M: float = 0.8
const SURE_M: float = 1.5          # on the way there they give it up when it will be so much more after all
const RECKONS_S: float = 0.1       # between two looks
const REAR_WHEEL_M: float = 0.8    # his nose this far past the tail: at the rear wheel, the door stays open
const CLEAR_M: float = 1.5         # in front by so much more than a car: back to the own line
const SEES_BEND_M: float = 110.0
const PLANS_M: float = 200.0       # so far ahead they reckon
const LEAVES_M: float = 1.85       # sideways between the middles of two cars that pass each other
const RESTS: int = 25              # rows in which they creep up to the edge of the road, and how much of it: nobody arrives there to the centimetre
const LEAVES: float = 0.45
const EVERY_M: float = 10.0        # PractisedWays.crossings
const TOUCH_M: float = 6.0
const ROW: int = RoadNotes.ROW
const ANSWERS: int = RoadNotes.ANSWERS
const PULLS: Dictionary = {&"ae86_fr": 95.0, &"r32_awd": 170.0}      # what the engine gives, m/s2 at 1 m/s
const GUARDS: Dictionary = {&"fujiwara": 0.55, &"nakazato": 0.85}    # how often they shut the door before a bend, when somebody is close

var side: int = 0                  # the half they keep to: 1 right, -1 left, 0 the own line
var near: bool = false
var knock_mps: float = 0.0         # what this car got from the other one in this tick
var always_guards: bool = false    # for the test: no dice
var moves: int = 0                 # how often they changed sides, and why the last time (TougeVehicle tells the spectators)
var why: String = ""
var took: PackedStringArray = PackedStringArray()      # for the test: every change of sides, "metre:side:why"

var _driver: NoteDriver
var _known: PractisedWays
var _rng: RandomNumberGenerator
var _who: StringName
var _guards: float
var _weights: PackedFloat64Array   # how much of the right and of the left half, row by row
var _count: int
var _first_m: float
var _starts: PackedInt32Array      # row by row: where the next bend begins (this row, if it is in one), and the first row after it
var _ends: PackedInt32Array
var _woven_m: float = -INF
var _settled: int = 0
var _blocked: int = -1
var _rests: int = -1               # rows: until there no new attack, no other change of sides
var _crossed: int = -1
var _looked_s: float = -1.0
var _seen: PackedFloat64Array = PackedFloat64Array()      # what the other one did: place, side, when
var _pulls: float


func _init(driver: NoteDriver, who: StringName, rng: RandomNumberGenerator) -> void:
	_driver = driver
	_who = who
	_rng = rng
	_known = driver.person.known
	_first_m = _known.notes[0].first_m
	_count = mini(_known.notes[0].rows.size(), mini(_known.right.rows.size(), _known.left.rows.size())) / ROW
	_pulls = PULLS[_known.notes[0].vehicle_id]
	_guards = GUARDS[who]
	_weights.resize(_count * 2)
	_starts.resize(_count)
	_ends.resize(_count)
	var start := _count
	var end := _count
	for i in range(_count - 1, -1, -1):
		if _known.bend_sides[i] != 0:
			if i == _count - 1 or _known.bend_sides[i + 1] == 0:
				end = i + 1
			start = i
		_starts[i] = start
		_ends[i] = end


## Can they fight at all: have the two halves been practised with this car?
static func knows_how(known: PractisedWays) -> bool:
	return known.right != null and known.left != null and not known.crossings.is_empty()


## On the grid on this half of the road, for a start side by side.
func begin_on(p_side: int) -> void:
	side = p_side
	for i in range(_count):
		_weights[i * 2] = 1.0 if side == 1 else 0.0
		_weights[i * 2 + 1] = 1.0 if side == -1 else 0.0
	forget_line()


## Do they go for the inside of the next bend?
func is_inside() -> bool:
	var at := _starts[_here()]
	return at < _count and side == _known.bend_sides[at]


func forget_line() -> void:
	_woven_m = -INF


func _here() -> int:
	return clampi(int((_driver.at_m - _first_m) / RoadNotes.STEP_M), 0, _count - 5)


## A new bend has been decided. No slide with somebody beside: there is room for one car only.
func check_bend(k: int) -> void:
	if side != 0 or near:
		_grip_there(k)
	forget_line()


func _grip_there(k: int) -> void:
	if _driver.person.plan[k].way != 0:
		_driver.person.make_grip(k, _driver.at_m)
		forget_line()


## Before the driver's tick, every tick: the notes for the line they have chosen.
func prepare() -> void:
	if _driver.at_m > _woven_m + WEAVES_EVERY_M:
		_weave(maxi(_here() - 1, 0))
		_woven_m = _driver.at_m


## What to do about the other one. -> m/s to hold back
func look(other: RoadNerves, now_s: float) -> float:
	var there := other._driver
	_seen.append_array([there.lat_m, other.fight.side, now_s])
	while now_s - _seen[2] > SEES_S - 0.004:
		_seen = _seen.slice(3)
	if there._stands_s > 0.0:
		return 0.0
	var his_side := int(_seen[1]) if absf(_seen[0]) > 0.3 else 0
	var v := _driver.car.get_speed()
	var u := there.car.get_speed()
	var ds := there.at_m - _driver.at_m
	var right := there.lat_m - _driver.lat_m
	var away := 1 if right <= 0.0 else -1
	var row := _here()
	near = absf(ds) < TRIES_S * maxf(v, 8.0) + 4.0
	if ds > 0.0:
		var gap := ds - _driver.car.nose_m - there.car.tail_m       # between my nose and his tail
		var is_apart := absf(right) > LEAVES_M
		var was := other.was_fast(int(_driver.at_m))
		if was <= 0.0:
			was = u
		var looks := now_s >= _looked_s + RECKONS_S and gap < TRIES_S * v and _driver.at_m > _known.bends[0]
		if looks:
			_looked_s = now_s
		if gap < 0.0:                                                    # beside him: my half is the one he is not on
			if side == 0 or not is_apart and side * right > 0.0:
				go(away, "beside", true)
		elif side != 0:
			if gap > TRIES_S * v:
				go(0, "out of touch")
			elif looks and _starts[row] != row:
				var to := _reckon(other, his_side if gap > 0.5 else 0)
				if to != 0 and to != side and _crossed < row:             # shut: over to the other side, once
					_crossed = _after_bend()
					go(to, "the other side")
				elif to != side:
					_rests = _after_bend()
					go(0, "no use")
		elif looks and row > _rests and _starts[row] != row:
			var to := _reckon(other, his_side)
			if to != 0:
				go(to, "attacks")
		if is_apart and (side != 0 or his_side != 0):
			return 0.0
		var keep := NOSE_M + NOSE_S * v
		var back := maxf((keep - gap) / maxf(v, 5.0) * LIFTS + v - was, 0.0) if gap < 2.5 * keep else 0.0
		if v > u and (v - u) * (v - u) / 2.0 / maxf(gap - 0.3, 0.1) > HARD:
			back = MOST_HOLD_MPS
		return minf(back, MOST_HOLD_MPS)
	var gap := -ds - _driver.car.tail_m - there.car.nose_m           # between his nose and my tail
	if gap < -REAR_WHEEL_M:                                            # he is there: he gets his half
		if side == 0 or side * right > 0.0:
			go(away, "leaves room", true)
	elif gap < CLEAR_M:
		pass
	elif gap < TRIES_S * v:
		var at := _starts[row]
		var metres := (at - row) * RoadNotes.STEP_M
		if at < _count and metres < SEES_BEND_M and metres > 20.0 and at > _blocked and not (his_side == _known.bend_sides[at] and gap < 4.0):
			_blocked = at + 15
			if (always_guards or _rng.randf() < _guards) and side != _known.bend_sides[at]:
				go(_known.bend_sides[at], "shuts the door")
		elif side != 0 and row > _blocked and at != row:
			go(0, "opens again")
	elif side != 0:
		go(0, "clear")
	return 0.0


## For the people who watch: what is this one doing about the other one? "" nothing special
func get_words(other: RoadNerves) -> String:
	if near and absf(other._driver.at_m - _driver.at_m) < 4.0:
		return "TEST_DRIVE_BESIDE"
	if side == 0:
		return ""
	return "TEST_DRIVE_ATTACKS" if other._driver.at_m > _driver.at_m else "TEST_DRIVE_GUARDS"


## Over to that half (0: the own line), if they have practised it from here. Those who must, or have time, go as soon as it can be done. -> do they go?
func go(to_side: int, p_why: String, must: bool = false) -> bool:
	if to_side == side:
		return true
	var now := _here()
	var i := maxi(now + 1, _settled)
	var person := _driver.person
	var slides := PackedInt32Array()
	for k in range(person.plan.size()):       # a slide that has begun is finished first, one that has not is left out
		var z := _known.cuts[k + 1] if k + 1 < _known.cuts.size() else 1e9
		if person.plan[k].way != 0 and _driver.at_m < z:
			if _driver.at_m < _known.cuts[k] - 10.0:
				slides.append(k)
			else:
				i = maxi(i, ceili((minf(z, _known.bends[k] + 60.0) - _first_m) / RoadNotes.STEP_M))
	while i < mini(now + 160, _count - 40):
		var noted := person.rows[i * ROW]
		var v := maxf(sqrt(minf(noted * noted, pow(_driver.car.get_speed(), 2.0) + 16.0 * (i - now))), 5.0)
		var longer := _get_length(to_side, i)
		var n := 40
		var far := 0.0
		if longer > 0.0:
			var from := _line_at(_weights[i * 2], _weights[i * 2 + 1], i)
			for _turn in range(3):              # how far over, and so how long
				far = absf(_line_at(1.0 if to_side == 1 else 0.0, 1.0 if to_side == -1 else 0.0, i + n) - from)
				n = int(maxf(sqrt(5.8 * far / CROSS) * v, CROSS_M) / 2.0 * longer)
			if _starts[i] >= i + n:
				for k in slides:
					_grip_there(k)
				_cross(i, n, to_side, minf(LEAVES / maxf(far, 1.0), 0.4) if to_side != 0 else 0.0)
				side = to_side
				forget_line()
				_settled = i + n + RESTS / 2
				took.append("%d:%d:%s" % [int(_driver.at_m), side, p_why])
				moves += 1
				why = p_why
				return true
		if not must and to_side != 0:
			return false
		if _starts[i] < i + n:               # after the last bend that is in the way
			var last := i
			while last < _count and _starts[last] < i + n:
				last = _ends[last]
			i = mini(last, i + n) + 1
		else:
			i += 4
	return false


## How long do they take for that change there (tenths of the shortest way over)? 0: it cannot be done
func _get_length(to_side: int, i: int) -> float:
	var r := _weights[i * 2]
	var l := _weights[i * 2 + 1]
	var from := 0 if 1.0 - r - l >= maxf(r, l) else (1 if r >= l else 2)
	var cells := _known.crossings.size() / 9
	var at := (from * 3 + (2 if to_side < 0 else to_side)) * cells + int((RoadNotes.STEP_M * i + _first_m) / EVERY_M)
	var a := _known.crossings[at]
	var b := _known.crossings[at + 1]
	return a / 10.0 if a == b else 0.0


func _line_at(r: float, l: float, i: int) -> float:
	var at := mini(i, _count - 1) * ROW + 3
	return (1.0 - r - l) * _driver.person.rows[at] + r * _known.right.rows[at] + l * _known.left.rows[at]


func _after_bend() -> int:
	var row := _here()
	return row + 20 if (_starts[row] - row) * RoadNotes.STEP_M >= PLANS_M else _ends[row]


## Which half gets them beside him before the bend, 0: neither
func _reckon(other: RoadNerves, his_side: int) -> int:
	var row := _here()
	var at := _starts[row]
	if (at - row) * RoadNotes.STEP_M >= PLANS_M or at >= _count:
		return 0
	var inside := _known.bend_sides[at]
	if inside != his_side and _comes_to(other, inside, at) < INSIDE_M + (SURE_M if inside == side else 0.0):
		return inside
	if -inside != his_side and _comes_to(other, -inside, at) < OUTSIDE_M + (SURE_M if -inside == side else 0.0):
		return -inside
	return 0


## He turns into the next bend: how far is he then ahead of me (m), if I take that half now?
func _comes_to(other: RoadNerves, to_side: int, at: int) -> float:
	var there := other._driver
	var i := _here()
	if (at - i) * RoadNotes.STEP_M < there.at_m - _driver.at_m + 8.0:
		return INF
	var end := _first_m + RoadNotes.STEP_M * at
	var lane := _known.right.rows if to_side > 0 else _known.left.rows
	var j := other.fight._here()
	var t := (_first_m + RoadNotes.STEP_M * j - there.at_m) / maxf(there.car.get_speed(), 3.0)
	while j < at:                                  # when is he there
		t += RoadNotes.STEP_M / maxf(there.get_planned_mps(j), 3.0)
		j += 1
	var left := minf(_driver.tires_against_notes, 1.0)
	var v2 := pow(_driver.car.get_speed(), 2.0)
	var s := _driver.at_m
	while t > 0.0 and i < _count - 2:              # and how far do I get until then
		var next := (i + 1) * ROW
		var cap := lane[next] * lane[next] * (left if absf(lane[next + 2]) * lane[next] > NoteDriver.BENDS_AT else 1.0)
		var a := _driver.get_planned_mps(i)
		var b := _driver.get_planned_mps(i + 1)
		v2 = minf(cap, v2 + maxf(b * b - a * a, 0.0) + (1.0 if v2 < a * a else 0.0))
		t -= RoadNotes.STEP_M / maxf(sqrt(v2), 3.0)
		s += RoadNotes.STEP_M
		i += 1
	return end - s - t * sqrt(v2)


## The weights from what they are at row i to that side in n rows, without a kink. rest: this share of it they leave for the RESTS rows after that
func _cross(i: int, n: int, to_side: int, rest: float) -> void:
	n = mini(n, _count - i - 1)
	var m := mini(n + RESTS, _count - i - 1)
	var began := _weights.slice(i * 2 - 4, i * 2 + 2)       # two rows before
	for c in range(2):
		var to := 1.0 if (c == 0 and to_side == 1) or (c == 1 and to_side == -1) else 0.0
		var p := began[4 + c]
		var speed := (p - began[2 + c]) * n
		var a := (p - 2.0 * began[2 + c] + began[c]) * n * n
		var far := (to - p) * rest
		for k in range(m + 1):
			var t := minf(float(k) / maxi(n, 1), 1.0)
			var late := clampf((k - n / 2.0) / maxf(m - n / 2.0, 1.0), 0.0, 1.0)
			_weights[(i + k) * 2 + c] = clampf(_ease(p, speed, a, to - far, t) + far * _ease(0.0, 0.0, 0.0, 1.0, late), 0.0, 1.0)
		for k in range(i + m + 1, _count):
			_weights[k * 2 + c] = to
	for k in range(i, i + m + 1):
		var sum := _weights[k * 2] + _weights[k * 2 + 1]
		if sum > 1.0:
			_weights[k * 2] /= sum
			_weights[k * 2 + 1] /= sum


## The smoothest way from place p, speed v, acceleration a to rest at q, t from 0 to 1
static func _ease(p: float, v: float, a: float, q: float, t: float) -> float:
	var d := q - p
	var t2 := t * t
	return clampf(p + v * t + a / 2.0 * t2 + t2 * t * ((10.0 * d - 6.0 * v - 1.5 * a) + t * ((-15.0 * d + 8.0 * v + 1.5 * a) + t * (6.0 * d - 3.0 * v - 0.5 * a))), 0.0, 1.0)


## The notes for a line between the three, for the next ROWS rows
func _weave(from: int) -> void:
	var n := mini(ROWS, _count - from)
	if n < 4:
		return
	var person := _driver.person
	var rows := person.rows.slice(from * ROW, (from + n) * ROW)
	var answers := person.answers.slice(from * ANSWERS, (from + n) * ANSWERS)
	var used := person.used.slice(from * 2, (from + n) * 2)
	var free := person.rows
	var right := _known.right
	var left := _known.left
	var less := PackedFloat64Array()
	var v2 := PackedFloat64Array()
	var bent := PackedFloat64Array()
	var way := PackedFloat64Array()
	var asks := PackedFloat64Array()
	for each: PackedFloat64Array in [less, v2, bent, way, asks]:
		each.resize(n)
	for k in range(n):
		var i := from + k
		var r := _weights[i * 2]
		var l := _weights[i * 2 + 1]
		var f := 1.0 - r - l
		var at := k * ROW
		var there := i * ROW
		asks[k] = maxf(f * absf(free[there] * free[there + 2]) + r * absf(right.rows[there] * right.rows[there + 2]) + l * absf(left.rows[there] * left.rows[there + 2]), EASY)
		if r + l > 0.0:
			for j in range(ROW):
				rows[at + j] = f * free[there + j] + r * right.rows[there + j] + l * left.rows[there + j]
			rows[at + 9] = right.rows[there + 9] if r > 0.5 else (left.rows[there + 9] if l > 0.5 else free[there + 9])
			for j in range(ANSWERS):
				answers[k * ANSWERS + j] = f * person.answers[i * ANSWERS + j] + r * right.answers[i * ANSWERS + j] + l * left.answers[i * ANSWERS + j]
			for j in range(2):
				used[k * 2 + j] = f * person.used[i * 2 + j] + r * right.used[i * 2 + j] + l * left.used[i * 2 + j]
	var is_mixed := PackedByteArray()
	is_mixed.resize(n)
	for k in range(n):              # how much further it points, and bends, than the three lines do
		var i := from + k
		var at := k * ROW
		var a := maxi(k - 1, 0)
		var b := mini(k + 1, n - 1)
		var r := _weights[i * 2]
		var l := _weights[i * 2 + 1]
		if r + l > 0.0:
			var here := rows[at + 3]
			var lean := (rows[b * ROW + 3] - rows[a * ROW + 3]) / (2.0 * (b - a))
			var bow := (rows[b * ROW + 3] - 2.0 * here + rows[a * ROW + 3]) / 4.0
			for line in range(3):
				var w := 1.0 - r - l if line == 0 else (r if line == 1 else l)
				if w > 0.0:
					var all := free if line == 0 else (right.rows if line == 1 else left.rows)
					var a2 := maxi(i - 1, 0) * ROW + 3
					var b2 := mini(i + 1, _count - 1) * ROW + 3
					lean -= w * (all[b2] - all[a2]) / ((b2 - a2) / ROW * 2.0)
					bow -= w * (all[b2] - 2.0 * all[i * ROW + 3] + all[a2]) / 4.0
			rows[at + 4] += lean
			if k > 0 and k < n - 1:
				bent[k] = bow
		way[k] = rows[at + 2] / rows[at] + bent[k]
		less[k] = rows[at] * rows[at]
		v2[k] = minf(less[k], asks[k] / maxf(absf(way[k]), 1e-4)) if r + l > 0.0 and absf(bent[k]) > 1e-5 else less[k]
		rows[at + 5] += _driver.car.wheelbase_m * bent[k]
	v2[0] = minf(v2[0], pow(maxf(_driver.car.get_speed(), 3.0), 2.0))
	for k in range(1, n):
		var before := v2[k - 1]
		if before < less[k - 1] - 0.5:          # slower than the three lines are: up again, not at once
			v2[k] = minf(v2[k], before + maxf(less[k] - less[k - 1], 3.2 * minf(_pulls / sqrt(before), 4.0)))
		if absf(bent[k]) > 1e-4:
			v2[k] = minf(v2[k], before + 4.0 * sqrt(maxf(ALL * ALL - pow(before * way[k], 2.0), 1.0)))
	for k in range(n - 2, -1, -1):
		var most := maxf(less[k] - less[k + 1], 24.0)
		if absf(bent[k]) > 1e-4:
			most = 4.0 * sqrt(maxf(ALL * ALL - pow(v2[k + 1] * way[k], 2.0), 1.0))
		v2[k] = minf(v2[k], v2[k + 1] + most)
	for k in range(n):
		var at := k * ROW
		var v := sqrt(v2[k])
		if k < n - 1:                            # the feet for what is different: first off the gas, then the brake
			var d := ((v2[k + 1] - v2[k]) - (less[k + 1] - less[k])) / 4.0
			var engine := minf(_pulls / v, 5.0)
			if d < 0.0:
				var off := minf(-d, rows[at + 6] * engine)
				rows[at + 6] -= off / engine
				rows[at + 7] = minf(rows[at + 7] + (-d - off) / BRAKES, 1.0)
			elif d > 0.0:
				var off := minf(d, rows[at + 7] * BRAKES)
				rows[at + 7] -= off / BRAKES
				rows[at + 6] = minf(rows[at + 6] + (d - off) / engine, 1.0)
		rows[at + 2] = way[k] * v
		rows[at] = v
	_driver.take_rows(from, rows, answers, used)


## After both have driven: do they touch?
static func touch(a: RoadNerves, b: RoadNerves) -> void:
	a.fight.knock_mps = 0.0
	b.fight.knock_mps = 0.0
	if a._driver.is_over() or b._driver.is_over() or absf(a._driver.at_m - b._driver.at_m) >= TOUCH_M:
		return
	var hit := a._driver.car.meet_car(b._driver.car)
	if hit > 0.0:
		a.fight.knock_mps = hit
		b.fight.knock_mps = hit * a._driver.car.get_mass() / b._driver.car.get_mass()
