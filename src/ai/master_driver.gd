class_name MasterDriver
extends RaceDriver

## Fujiwara Bunta. Not a better RaceDriver but another way to drive: nothing is left to chance and nothing is kept back.
## The middle of his car runs exactly along the best line; all four wheels drift on it at the angle this bend asks for, no more; the brake is pressed once a bend and let go
## so that the last of it is gone where the bend is tightest. Pedals come from the plan (MasterDuel works it out), not from a foot that follows.

const HAIRPIN_DEG: float = 24.0           # four wheels, one angle: less than Takumi throws it
const SWEEP_DEG: float = 9.0
const FROM_BEND: float = 0.007            # 1/m: from here on the car drifts at all
const TO_BEND: float = 0.055
const EARLY_M: float = 6.0                # the angle is there before the bend is: that is what turns the car
const FLOWS_M: float = 11.0               # how softly it comes and goes: water runs round the rim of the cup

var plan_brake: PackedFloat64Array = PackedFloat64Array()      # every 2 m, 0..1
var plan_gas: PackedFloat64Array = PackedFloat64Array()


func _init(p_who: DriverProfile, numbers: CarNumbers, p_skill: RoadSkill, query: TrackQueryService, rng: RandomNumberGenerator) -> void:
	super(p_who, numbers, p_skill, query, rng)
	pivots_m = 0.0
	damps = 1.0


## Every metre at the limit of the tires: the others have practised how much of it they can use
func _learn(query: TrackQueryService) -> void:
	super(query)
	_grip.fill(1.0)
	_grip_sliding.fill(1.0)


func _dares() -> float:
	return 1.0


func _holds_out_s() -> float:
	return INF


## The angle belongs to the bend of the line, metre by metre: it opens and closes with it
func _let_the_tail_out() -> void:
	var raw := PackedFloat64Array()
	raw.resize(_count)
	for i in range(_count):
		var bend := _bend_of(_own, clampi(i + int(EARLY_M / STEP), 1, _count - 2))
		var much := clampf((absf(bend) - FROM_BEND) / (TO_BEND - FROM_BEND), 0.0, 1.0)
		raw[i] = signf(bend) * deg_to_rad(lerpf(SWEEP_DEG, HAIRPIN_DEG, much)) * smoothstep(FROM_BEND, FROM_BEND * 2.0, absf(bend))
	_angles = _smooth(raw, FLOWS_M)
	# where the tail would reach the barrier the line itself keeps the room, so that he never has to leave it
	for i in range(2, _count - 2):
		var angle := absf(_angles[i])
		var room := road.width_at(i * STEP) / 2.0 - WALL_M - 0.05 - car.half_width * cos(angle) - car.tail_m * sin(angle)
		_own[i] = clampf(_own[i], -room, room)
	_own = _smooth(_own, 3.0)


static func _smooth(list: PackedFloat64Array, wide_m: float) -> PackedFloat64Array:
	var out := list.duplicate()
	var reach := int(wide_m * 2.5 / STEP)
	for i in range(list.size()):
		var sum := 0.0
		var weights := 0.0
		for j in range(maxi(i - reach, 0), mini(i + reach + 1, list.size())):
			var w := exp(-0.5 * pow((j - i) * STEP / wide_m, 2.0))
			sum += list[j] * w
			weights += w
		out[i] = sum / weights
	return out


## Exactly as planned, and all four tires work the same
func _move_body(gains: float, angle: float, delta: float) -> void:
	super(gains, angle, delta)
	if plan_brake.is_empty():
		return
	var f := clampf(at_m / STEP, 0.0, plan_brake.size() - 1.001)
	var i := int(f)
	car.z[RealCar.BRAKE] = lerpf(plan_brake[i], plan_brake[i + 1], f - i)
	car.z[RealCar.GAS] = lerpf(plan_gas[i], plan_gas[i + 1], f - i)
	var works := (car.rub[0] + car.rub[2]) / 2.0
	for wheel in range(4):
		car.rub[wheel] = works


## Who brakes once and only as much as it takes has cool discs at the bottom of the mountain
func _rub_off(delta: float) -> void:
	var foot := car.z[RealCar.BRAKE]
	car.z[RealCar.BRAKE] = foot * 0.6
	super(delta)
	car.z[RealCar.BRAKE] = foot


func get_words() -> String:
	return "" if other == null else "TEST_DRIVE_BESIDE" if absf(other.at_m - at_m) < 4.0 and launched else "STYLE_MASTER"
