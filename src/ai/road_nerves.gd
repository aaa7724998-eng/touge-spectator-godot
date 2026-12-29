class_name RoadNerves
extends RefCounted

## Two of them on one road, and what that does to their heads. The same as tools/pressure.py; change it there first. What they do
## about each other is in RoadFight, when both know how to fight; otherwise nobody tries to pass.
##
## Alone and calm they keep something in hand (RoadPerson.PEOPLE, cruise). A leader with lights in the mirror, and a chaser who sees the other one get
## away, begin to use it up: they get faster, never faster than they have practised, and they misjudge more. When it is too much a bend goes wrong:
## the feet some metres late, nothing else; what becomes of that is up to the car. Then the pressure is out.

const FELT_S: float = 1.6          # somebody behind: seconds of distance from which on they feel it, and where it is worst
const CLOSE_S: float = 0.6
const LOSING_S: float = 1.5        # somebody getting away: the chaser starts to worry, and is nearly beaten
const LOST_S: float = 3.5
const GONE_S: float = 6.0          # over in their head: they calm down
const CALMS_S: float = 45.0        # until all of it is gone when nothing worries them
const AFTER: float = 0.15          # left of it after a bend that went wrong
const SAVED: float = 0.4           # and what a small slip takes away
const KEEPS_S: float = 0.5         # the chaser stays this far behind; for every second closer they hold back so many m/s, and what they are
const LIFTS: float = 8.0           # faster than the leader was here
const HOLDS_BACK: float = 0.85     # the least grip a chaser uses who could go faster than the car in front
const MOST_HOLD_MPS: float = 4.0
const AHEAD_M: float = 8.0         # metres between the two on the grid
const SETTLES_S: float = 3.0       # after the start nobody thinks about the other one yet

var level: float = 0.0             # 0: calm, 1: too much
var behind_s: float = INF          # to the car behind; INF: nobody there
var ahead_s: float = INF
var breaks_at: Array[int] = []     # bends that went wrong because it was too much
var foreseen: Array[RoadPerson.Bend] = []    # for the test: choices made elsewhere
var is_flawless: bool = false                 # for the test: misjudges nothing
var fight: RoadFight = null        # null: they only follow
var _driver: NoteDriver
var _who: StringName
var _habits: Dictionary
var _rng: RandomNumberGenerator
var _passed: PackedFloat64Array    # when they were at every metre, and how fast
var _fast: PackedFloat64Array
var _was_on_their_own: bool = false


func _init(driver: NoteDriver, who: StringName, rng: RandomNumberGenerator) -> void:
	_driver = driver
	_who = who
	_habits = RoadPerson.PEOPLE[who]
	_rng = rng


## On the grid, in front (ahead_m > 0) or behind; or side by side, each on a half of the road (side 1 right, -1 left).
func stand(ahead_m: float, side: int = 0) -> void:
	level = 0.0
	behind_s = INF
	ahead_s = INF
	breaks_at.clear()
	_was_on_their_own = false
	_driver.person.plan.clear()
	_driver.person.begin()
	var halves: Array[RoadNotes] = [_driver.person.known.left, null, _driver.person.known.right]
	_driver.stand(ahead_m, halves[side + 1].rows[3] if side != 0 else NAN)
	_driver.take_up_plan()
	_passed.resize(int(_driver.road.length_m) + 4)
	_passed.fill(INF)
	_fast.resize(_passed.size())
	_fast.fill(0.0)
	for m in range(int(_driver.at_m) + 1):
		_passed[m] = 0.0
	fight = null
	if RoadFight.knows_how(_driver.person.known):
		fight = RoadFight.new(_driver, _who, _rng)
		_driver.own_rows()
		if side != 0:
			fight.begin_on(side)


func get_effort() -> float:
	var cruise := float(_habits["cruise"])
	return cruise + (1.0 - cruise) * minf(2.0 * level, 1.0)      # half way to too much they already give all


func was_fast(metre: int) -> float:
	return _fast[mini(metre, _fast.size() - 1)]


func was_at(metre: int) -> float:
	return _passed[mini(metre, _passed.size() - 1)]


## Before the driver's tick.
func think(other: RoadNerves, delta: float) -> void:
	if _driver._stands_s > 0.0:        # has spun, is being turned round
		return
	var person := _driver.person
	while person.plan.size() < person.known.cuts.size() and _driver.at_m > person.known.cuts[person.plan.size()] - RoadPerson.ALL_IN_M:
		_decide()
	var now := _driver.car.z[RealCar.TIME] + delta
	var there := other._driver
	var metre := int(_driver.at_m)
	behind_s = INF
	ahead_s = INF
	if there.at_m > _driver.at_m:
		ahead_s = now - other.was_at(metre)
	else:
		behind_s = now - was_at(int(there.at_m))
	if now > SETTLES_S:
		_feel(delta)
	_driver.effort = get_effort()
	if fight != null and other.fight != null:
		_driver.holds_mps = fight.look(other, now)
		if fight.side != 0 and fight.near:
			_driver.effort = 1.0
		elif ahead_s < RoadFight.HUNTS_S:
			_driver.effort = maxf(_driver.effort, RoadFight.HUNTS)
		fight.prepare()
		return
	_driver.holds_mps = 0.0
	var is_in_trouble := there.is_on_their_own or there.car.get_speed() < 0.75 * there.get_noted_mps()
	if ahead_s < 2.0 * KEEPS_S and now > SETTLES_S and not is_in_trouble:
		_driver.effort = minf(_driver.effort, HOLDS_BACK + (1.0 - HOLDS_BACK) * clampf((ahead_s - KEEPS_S) / (KEEPS_S / 3.0), 0.0, 1.0))
		_driver.holds_mps = clampf((KEEPS_S - ahead_s) * LIFTS + _driver.car.get_speed() - other._fast[metre], 0.0, MOST_HOLD_MPS)


## After it.
func remember(from_m: float) -> void:
	if _driver.is_on_their_own and not _was_on_their_own:
		level *= 1.0 - SAVED
	_was_on_their_own = _driver.is_on_their_own
	for m in range(int(from_m) + 1, mini(int(_driver.at_m) + 1, _passed.size())):
		_passed[m] = _driver.car.z[RealCar.TIME]
		_fast[m] = _driver.car.get_speed()


func _feel(delta: float) -> void:
	var worry := clampf((FELT_S - behind_s) / (FELT_S - CLOSE_S), 0.0, 1.0)
	if ahead_s < GONE_S:
		worry = maxf(worry, clampf((ahead_s - LOSING_S) / (LOST_S - LOSING_S), 0.0, 1.0))
	level = minf(level + worry * delta / float(_habits["nerves"]), 1.0) if worry > 0.0 else maxf(level - delta / CALMS_S, 0.0)


func _decide() -> void:
	var person := _driver.person
	var k := person.plan.size()
	var breaks := level >= 1.0
	person.plan.append(foreseen[k] if k < foreseen.size() else person.choose(_who, _rng, k, level, breaks))
	if is_flawless:
		person.plan[k].late_m = 0.0
		person.plan[k].fast_mps = 0.0
		person.plan[k].right_m = 0.0
	if breaks:
		level = AFTER
		breaks_at.append(k)
	person.lay_bend(k, _driver.at_m)
	if fight != null:
		fight.check_bend(k)
	else:
		_driver.take_up_plan()
