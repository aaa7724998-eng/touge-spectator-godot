class_name MasterDuel
extends RoadDuel

## A race against Fujiwara Bunta. RoadDuel asks what somebody dares and rolls the dice; here one of the two already knows how it ends.
## He sets the pace: his own lap, worked out from the line and the grip, with the brake at the last metre that is early enough. He lets the other one go first and stays on
## his bumper like a shadow. Before the start he has looked at the whole road and chosen the one place where he goes past, and there it happens: once, without touching,
## without hurry. In front he drives just far enough ahead that nobody can try anything, and in the last bends he is gone.
## Whoever races him drives as always: feels him, gets nervous, runs wide.

const SHADOW_S: float = 0.34              # so close behind, whatever the road does (ROOM_M still holds)
const ROOM_M: float = 7.9                 # like NEEDS_M: his car is out at an angle all the way through
const AHEAD_S: float = 0.30               # in front: so much more than the other one likes to follow at
const LEAVES_S: float = 0.030             # seconds a second he gains when he stops waiting
const LEAVES_FROM_M: float = 900.0        # before the finish
const NOT_BEFORE: float = 0.45            # of the road: until there he only watches
const AT_LEAST_LEFT_M: float = 420.0
const HOLDS_G: float = 1.62                # for the eye like PACE_G, and more than anybody else: he is the fastest there is
const PULLS_ALL: float = 6.4              # m/s2 out of a bend
const SLOWS_ALL: float = 10.0             # everything the brakes have

var _boss: int = 0
var _place: int = -1                      # the corner he has chosen
var _round_outside: bool = false          # outside there, inside at the next one
var _looked: bool = false


func _init(a: RaceDriver, b: RaceDriver) -> void:
	super(a, b)
	needs_m = ROOM_M
	_gives[_boss] = 0.0                    # he drives his lap to the second; whatever happens between them the other one does
	_gives[1 - _boss] = 1.0
	_boss = 0 if a is MasterDriver else 1


# How he drives the road --------------------------------------------------------------------------------------------------------------------------

## His lap, not the middle of two. Brakes and side force share one circle: the brake goes away exactly as the bend comes
func _reckon_pace(from_m: float) -> void:
	var driver := both[_boss] as MasterDriver
	var road := driver.road
	var count := road.headings.size()
	var holds := HOLDS_G * RealCar.G * driver.skill.holds
	var power := driver._numbers.pulls[0] * 1.15
	var air := driver._numbers.pulls[2]
	var finish := int(driver.finish_m / 2.0)
	var first := int(from_m / 2.0)
	var bends := PackedFloat64Array()
	var ways := PackedFloat64Array()          # metres he drives for one metre of road: short on the inside of a hairpin
	for j in range(count):
		var i := clampi(j, 1, driver._count - 2)
		bends.append(absf(driver._bend_of(driver._own, i)))
		ways.append(Vector2(maxf(1.0 - driver._curv[i] * driver._own[i], 0.3), (driver._own[i + 1] - driver._own[i - 1]) / 4.0).length())
	bends = MasterDriver._smooth(bends, 5.0)
	var speeds := PackedFloat64Array()
	for i in range(count):
		speeds.append(minf(sqrt(holds / maxf(bends[i], 1e-3)), FASTEST_MPS))
	speeds[first] = 1.0
	for i in range(first + 1, count):
		var v := speeds[i - 1]
		var left := sqrt(maxf(1.0 - pow(v * v * bends[i - 1] / holds, 2.0), 0.0))
		var pull := maxf(minf(PULLS_ALL * driver.skill.holds * maxf(left, 0.12), power / v) - air * v * v - RealCar.G * road.slopes[i], 0.1)
		speeds[i] = minf(speeds[i], sqrt(v * v + 4.0 * ways[i] * pull))
	speeds[count - 4] = 1.0
	for i in range(count - 5, first, -1):
		var v := speeds[i + 1]
		var left := sqrt(maxf(1.0 - pow(v * v * bends[i + 1] / holds, 2.0), 0.0))
		speeds[i] = minf(speeds[i], sqrt(v * v + 4.0 * ways[i] * (STOPS if i > finish else SLOWS_ALL * driver.skill.holds * maxf(left, 0.10))))
	speeds = MasterDriver._smooth(speeds, 3.0)
	speeds[first] = 1.0
	_plan_pedals(driver, speeds, ways)
	for i in range(count):
		speeds[i] /= ways[i]                  # and the pace is told in metres of road
	_lay_out(speeds, from_m, road.length_m)


## What the feet do for these speeds
func _plan_pedals(driver: MasterDriver, speeds: PackedFloat64Array, ways: PackedFloat64Array) -> void:
	var brake := PackedFloat64Array()
	var gas := PackedFloat64Array()
	for i in range(speeds.size()):
		var next := speeds[mini(i + 1, speeds.size() - 1)]
		var gains := (next * next - speeds[i] * speeds[i]) / (4.0 * ways[i])
		var needs := gains + driver._numbers.pulls[2] * speeds[i] * speeds[i] + RealCar.G * driver.road.slopes[i]
		brake.append(clampf((-needs - 0.6) / (SLOWS_ALL * driver.skill.holds), 0.0, 1.0))
		gas.append(clampf(needs / (PULLS_ALL * driver.skill.holds), 0.0, 1.0))
	driver.plan_brake = MasterDriver._smooth(_press_once(brake), 2.0)
	driver.plan_gas = MasterDriver._smooth(gas, 3.0)


## No dabs: what is less than a real press is not worth lifting for
static func _press_once(brake: PackedFloat64Array) -> PackedFloat64Array:
	var i := 0
	while i < brake.size():
		if brake[i] <= 0.0:
			i += 1
			continue
		var from := i
		var most := 0.0
		while i < brake.size() and brake[i] > 0.0:
			most = maxf(most, brake[i])
			i += 1
		if most < 0.12:
			for j in range(from, i):
				brake[j] = 0.0
	return brake


# What he does about the other one ----------------------------------------------------------------------------------------------------------------

func _begin() -> void:
	super()
	_looked = false
	_place = -1


## His one pass is worked out to the end: nothing to wait for
func _stay_apart(_moved: float) -> void:
	pass


## After you
func _who_launches(_better: float) -> int:
	return 1 - _boss


func _drift(dt: float) -> void:
	var front := _leader()
	var x := absf(_aim_s)
	var left := both[0].finish_m - _m
	if front == _boss:
		var follows := both[1 - _boss].follows_s
		if left < LEAVES_FROM_M:
			x += LEAVES_S * dt
		else:
			x = move_toward(x, follows + AHEAD_S, 0.05 * dt)
		if x < follows + LOOSER_S + 0.1 and _m > _quiet_till_m:
			_itch += dt / ITCHES_S * both[1 - _boss].who.overtaking_appetite
	else:
		x = move_toward(x, SHADOW_S, 0.06 * dt)
	_aim_s = x if front == 0 else -x
	both[_boss].level = 0.0
	_feel(both[1 - _boss], dt)


func _think(_dt: float) -> void:
	var next := _get_corner(_m)
	if next < 0:
		return
	var corner := _corners[next]
	var away := corner.x - _m
	var front := _leader()
	if corner.x != _decided_m and away < 90.0 and away > 78.0:       # only one of them can make a mistake
		_decided_m = corner.x
		if next != _place and _m > 0.2 * both[0].finish_m and _slips(1 - _boss, corner):
			return
	if front == _boss:
		if _itch >= 1.0 and away > 84.0 and away < 125.0 and corner.y + 40.0 < both[0].finish_m:
			_feint(front, 1 - _boss, corner)                               # he looks, and there is no gap
		return
	if not _looked or (_place >= 0 and _corners[_place].x <= _m):
		_look_at_the_road()
	if next == _place and away > 84.0 and away < 125.0:
		if _round_outside:
			_outside(front, _boss, corner, _corners[next + 1], true)
		else:
			_inside(front, _boss, corner, true)
		for word in _words:
			if int(word[1]) == _boss and String(word[3]) != "":
				word[3] = "MOVE_MASTER_PASS"


## Every place on the road from the middle on: the tightest pair of bends that swing over from one side to the other is the most beautiful one.
## Which of the best three it is tonight nobody knows
func _look_at_the_road() -> void:
	_looked = true
	_place = -1
	var finish := both[0].finish_m
	var from := maxf(finish * NOT_BEFORE, _m + 84.0)
	var places: Array[Array] = []
	for i in range(_corners.size()):
		var one := _corners[i]
		if one.x < from or one.y + 160.0 > finish:
			continue
		if i > 0 and one.x - _corners[i - 1].y < 12.0:                    # no room to get over in front of it
			continue
		var tight := _get_tightest(one)
		var late := 0.6 if finish - one.y < AT_LEAST_LEFT_M else 0.0      # nobody is there to see it any more
		if i + 1 < _corners.size():
			var two := _corners[i + 1]
			if two.z == -one.z and two.x - one.y < 170.0 and two.x - one.y > 24.0 and one.y - one.x < 130.0 and two.y + 125.0 < finish:
				places.append([1.0 + (tight + _get_tightest(two)) * 12.0 - late, i, true])
		places.append([tight * 12.0 - late, i, false])
	if places.is_empty():
		return
	places.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var chosen: Array = places[_rng.randi_range(0, mini(places.size(), 3) - 1)]
	_place = int(chosen[1])
	_round_outside = bool(chosen[2])


func _get_tightest(corner: Vector3) -> float:
	var most := 0.0
	for i in range(int(corner.x / 2.0), int(corner.y / 2.0)):
		most = maxf(most, absf(both[0]._curv[i]))
	return most
