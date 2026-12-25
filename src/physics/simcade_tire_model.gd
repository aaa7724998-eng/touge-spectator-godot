class_name SimcadeTireModel
extends RefCounted

## Rubber: one friction budget per tire, static while it rolls, kinetic once it slides, plus heat and
## wear. Understeer and oversteer are not written down anywhere: they are what happens when the front
## or the rear axle is asked for more than its weight and its tires can give.

# Thermal state (0.0 cold, 0.5 optimal, 1.0 overheated/faded)
var tire_temp: float = 0.34
var brake_temp: float = 0.18

## Wear per axle, 0 = new, 1 = finished. Front rubber decides how fast the car can corner, rubber on
## the driven wheels how well it launches out of a bend. Sliding the tail eats the rear tires;
## steering hard, braking hard and sitting in another car's dirty air eat the front ones.
var front_wear: float = 0.0
var rear_wear: float = 0.0

const WEAR_FRONT_SLIP: float = 0.15
const WEAR_FRONT_BRAKE: float = 0.012
const WEAR_REAR_SLIP: float = 0.10
const WEAR_REAR_POWER: float = 0.0020
const WEAR_ROLLING: float = 0.0015
const WEAR_FRONT_FOLLOWING: float = 0.35  # extra front wear right behind another car
const TIRE_HEATING: float = 0.16
const TIRE_COOLING: float = 0.02
const TIRE_COOLING_AIR: float = 0.0008
const BRAKE_HOT_K: float = 650.0          # brake_temp 1 = this much hotter than the night air
const BRAKE_COOLING: float = 0.003
const BRAKE_COOLING_AIR: float = 0.0005
const BRAKE_FADE_MOST: float = 0.35
const WORN_CORNER_LOSS: float = 0.07      # cornering grip lost on finished front tires
const WORN_REAR_LATERAL_LOSS: float = 0.04
const WORN_DRIVE_LOSS: float = 0.18       # drive lost to wheelspin on finished driven tires


func reset() -> void:
	tire_temp = 0.34
	brake_temp = 0.18
	front_wear = 0.0
	rear_wear = 0.0


## Nothing much happens on half-worn tires; the last third of their life is what hurts.
static func _worn(wear: float) -> float:
	return smoothstep(0.25, 1.0, wear)


func get_front_wear_grip() -> float:
	return 1.0 - WORN_CORNER_LOSS * _worn(front_wear)


func get_rear_wear_grip() -> float:
	return 1.0 - WORN_REAR_LATERAL_LOSS * _worn(rear_wear)


## Share of the engine's push that still reaches the road.
func get_drive_wear_mult(front_torque_ratio: float) -> float:
	return 1.0 - WORN_DRIVE_LOSS * lerpf(_worn(rear_wear), _worn(front_wear), front_torque_ratio)


## front_load, rear_load: force the axle's tires carry sideways compared with what they are made for: a heavy
## nose on two tires grinds them down. Slip values are sideways slip per axle; following: 0..1, how close behind another car.
func step_wear(front_slip: float, rear_slip: float, brake: float, throttle: float, front_torque_ratio: float, speed_mps: float, following: float, wear_mult: float, dt: float, front_load: float = 0.8, rear_load: float = 0.8) -> void:
	var pace := clampf(speed_mps / 20.0, 0.0, 1.5)
	var front := front_slip * front_load * WEAR_FRONT_SLIP + (brake * WEAR_FRONT_BRAKE + throttle * front_torque_ratio * WEAR_REAR_POWER + WEAR_ROLLING) * pace
	var rear := rear_slip * rear_load * WEAR_REAR_SLIP + (throttle * (1.0 - front_torque_ratio) * WEAR_REAR_POWER + WEAR_ROLLING) * pace
	front_wear = minf(1.0, front_wear + front * (1.0 + WEAR_FRONT_FOLLOWING * following) * wear_mult * dt)
	rear_wear = minf(1.0, rear_wear + rear * wear_mult * dt)


func get_tire_grip_multiplier() -> float:
	# Optimal window around 0.45..0.72; gently fades when overheated
	if tire_temp < 0.74:
		return 0.98 + 0.06 * clampf(tire_temp / 0.55, 0.0, 1.0)
	return clampf(1.04 - (tire_temp - 0.74) * 0.48, 0.84, 1.04)


func get_brake_fade_multiplier() -> float:
	return 1.0 - BRAKE_FADE_MOST * smoothstep(0.45, 1.0, brake_temp)


func step_thermals(spec: VehicleSpec, avg_slip_ratio: float, braking_power_w: float, speed_mps: float, dt: float) -> void:
	# Working rubber warms up, the night air cools it: a hard driven tire settles in its window, one that
	# is slid all the time goes over it.
	var heat := avg_slip_ratio * TIRE_HEATING + clampf(speed_mps / 45.0, 0.0, 1.0) * 0.012
	tire_temp = clampf(tire_temp + (heat - (tire_temp - 0.15) * (TIRE_COOLING + speed_mps * TIRE_COOLING_AIR)) * dt, 0.15, 1.0)

	# Every bit of speed the brakes take ends up in the discs. A heavy car on a long descent brings more
	# of it than its discs can swallow; air carries it off, the faster the better.
	brake_temp += braking_power_w * dt / (spec.brake_heat_kj_per_k * 1000.0) / BRAKE_HOT_K
	brake_temp = clampf(brake_temp - (brake_temp - 0.10) * (BRAKE_COOLING + speed_mps * BRAKE_COOLING_AIR) * dt, 0.10, 1.0)


## ---- One tire ---------------------------------------------------------------------------------
## The same rubber for every car and every driver. What a car can do follows from its weight, where
## that weight sits, the size of its tires and which wheels are driven: nothing here knows a name.
const MU: float = 1.22                      # friction at the load the tire is made for
const LOAD_SENSITIVITY: float = 0.20        # pressed harder, rubber grips less per newton: heavy cars pay
## Between sticking and sliding there is a third state: part of the rubber under the tire already slides
## while the rest still bites. That is where a tire holds most. It is a narrow place, and it can only be
## reached by letting the tire slip more than a careful driver likes.
const KINETIC: float = 0.86                 # a tire that only slides holds this much of the most
const PEAK_SLIP_RAD: float = 0.1396         # 8 degrees: all of the static friction, 100 %. Until here it is grip. A road tire on a
                                            # mountain; a racing slick would be there at 5, and the worse the tire the later
const EDGE_FROM: float = 1.0                # times that. Beyond it the tire slides, and for a long way (to 15 degrees) it holds
const EDGE_TO: float = 1.9                  # as much as ever: there the angle of the car is free. That is where the four-wheel
                                            # drift lives: the tail slides further than the nose, just enough to need no lock
const FULL_SLIDE: float = 4.0               # only then static turns into kinetic friction, at 32 degrees all of it
const EDGE_RISE: float = 2.0
## The state between sticking and sliding, 98 to 102 %: rubber grips most while it only just creeps, more than when it
## holds still and more than when it slides. The same for every tire of every car, for driving, braking and cornering.
## The size is chosen, not measured. Four tires in it at once is the fastest there is; staying in it is the hard part.
const CREEP_GAIN: float = 0.05
const CREEP_FROM: float = 0.86              # 98 % of the static friction, in peaks of slip
const CREEP_FULL: Vector2 = Vector2(1.0, 1.9)
const CREEP_TO: float = 2.4
const TRACK_M: float = 1.46


static func get_mu(load_n: float, rated_n: float) -> float:
	return MU * clampf(1.0 - LOAD_SENSITIVITY * (load_n / rated_n - 1.0), 0.6, 1.2)


## Share of the grip a slip angle calls up, x = slip / PEAK_SLIP_RAD. Sticking, on the edge, sliding: past the
## edge static friction has become kinetic, and turning the wheel further only makes it worse.
static func get_side_share(x: float) -> float:
	var ax := absf(x)
	if ax >= EDGE_FROM:
		return signf(x) * lerpf(1.0, KINETIC, smoothstep(EDGE_TO, FULL_SLIDE, ax))
	return signf(x) * (1.0 - pow(1.0 - ax / EDGE_FROM, EDGE_RISE))


## The slip (in peaks) that calls up this share of the grip.
static func get_slip_for(share: float) -> float:
	return signf(share) * EDGE_FROM * (1.0 - pow(1.0 - minf(absf(share), 0.999), 1.0 / EDGE_RISE))


static func get_creep(slip: float) -> float:
	var ax := absf(slip)
	return 1.0 + CREEP_GAIN * smoothstep(CREEP_FROM, CREEP_FULL.x, ax) * (1.0 - smoothstep(CREEP_FULL.y, CREEP_TO, ax))


## One budget: what driving and braking take is gone for cornering.
## Returns (along the wheel, sideways). asked_n: drive or brake force, slip in peaks.
static func get_force(grip_n: float, asked_n: float, slip: float) -> Vector2:
	grip_n *= get_creep(slip)
	var along := asked_n
	if absf(asked_n) > grip_n * 0.98:
		along = signf(asked_n) * grip_n * lerpf(0.98, KINETIC, clampf(absf(asked_n) / grip_n - 0.98, 0.0, 0.4) / 0.4)  # spinning or locked
	var side := sqrt(maxf(grip_n * grip_n - along * along, 0.0)) * get_side_share(slip)
	if asked_n < 0.0:
		# A locked wheel no longer steers or holds: it is dragged along the way the car goes.
		side = lerpf(side, grip_n * KINETIC * sin(clampf(slip * PEAK_SLIP_RAD, -PI * 0.5, PI * 0.5)), clampf(-asked_n / grip_n - 0.98, 0.0, 0.4) / 0.4)
	return Vector2(along, -side)


## 0 = the tire holds, 1 = it slides.
static func get_slide_amount(slip: float) -> float:
	return smoothstep(EDGE_FROM, 2.2, absf(slip))


## ---- Four tires under a car ---------------------------------------------------------------------

## Share of the car's weight on an axle. tire_push_g: what the tires push the car along with (+ = driving);
## holding speed on a climb takes push too, so climbing makes the nose light without any extra rule.
static func get_axle_share(spec: VehicleSpec, is_front: bool, tire_push_g: float) -> float:
	var moved := clampf(tire_push_g * spec.cg_height_m / spec.wheelbase_m, -0.3, 0.3)
	return spec.front_weight - moved if is_front else 1.0 - spec.front_weight + moved


## What one axle can hold in all directions together, in newtons. side_g: how hard the car corners,
## which rolls weight onto the outer tire, and two unevenly loaded tires hold less than two even ones.
static func get_axle_grip(spec: VehicleSpec, is_front: bool, axle_load_n: float, side_g: float) -> float:
	var rolled := _get_rolled(spec, is_front, axle_load_n, side_g)
	var rated := spec.front_tire_load_n if is_front else spec.rear_tire_load_n
	var outer := axle_load_n * 0.5 + rolled
	var inner := axle_load_n * 0.5 - rolled
	return outer * get_mu(outer, rated) + inner * get_mu(inner, rated)


static func _get_rolled(spec: VehicleSpec, is_front: bool, axle_load_n: float, side_g: float) -> float:
	var stiff := spec.front_roll_share if is_front else 1.0 - spec.front_roll_share
	return minf(absf(side_g) * spec.mass_kg * 9.81 * spec.cg_height_m / TRACK_M * stiff, axle_load_n * 0.48)


## The most four tires hold together at a steady speed, in g: what a car corners with when neither axle
## has anything left over.
static func get_balanced_limit(spec: VehicleSpec, slope: float) -> float:
	var weight := spec.mass_kg * 9.81
	var grip := 0.0
	for is_front: bool in [true, false]:
		grip += get_axle_grip(spec, is_front, weight * get_axle_share(spec, is_front, slope), 1.05)
	return sqrt(maxf(grip * grip - pow(weight * slope, 2.0), 1.0)) / weight


## How hard this car can corner at a steady speed on this grade, in g: the axle that gives up first
## decides. The front one: understeer. The rear one: oversteer.
static func get_corner_limit(spec: VehicleSpec, slope: float, sliding: bool = false) -> float:
	var weight := spec.mass_kg * 9.81
	var limit := 9.0
	for is_front: bool in [true, false]:
		var load_n := weight * get_axle_share(spec, is_front, slope)
		var grip := get_axle_grip(spec, is_front, load_n, 1.05)
		var share := spec.front_torque_ratio if slope > 0.0 else spec.brake_bias_front
		if sliding and not is_front:
			grip *= KINETIC
		var along := weight * slope * (share if is_front else 1.0 - share)
		var own := spec.front_weight if is_front else 1.0 - spec.front_weight
		limit = minf(limit, sqrt(maxf(grip * grip - along * along, 1.0)) / (weight * own))
	return limit


## Hardest braking before an axle locks, m/s².
static func get_brake_limit(spec: VehicleSpec) -> float:
	var hardest := spec.max_brake_force_n / (spec.mass_kg * 9.81)
	for _i in range(4):  # braking moves weight, which changes what the axles can take
		var g := hardest
		for is_front: bool in [true, false]:
			var bias := spec.brake_bias_front if is_front else 1.0 - spec.brake_bias_front
			var load_n := spec.mass_kg * 9.81 * get_axle_share(spec, is_front, -g)
			hardest = minf(hardest, get_axle_grip(spec, is_front, load_n, 0.0) / (spec.mass_kg * 9.81 * bias))
	return hardest * 9.81


## Hardest push before the driven wheels spin, m/s². Four driven wheels launch, two front ones spin.
static func get_drive_limit(spec: VehicleSpec) -> float:
	var push := 0.6
	for _i in range(5):
		var most := 9.0
		for is_front: bool in [true, false]:
			var part := spec.front_torque_ratio if is_front else 1.0 - spec.front_torque_ratio
			if part > 0.01:
				most = minf(most, get_axle_grip(spec, is_front, spec.mass_kg * 9.81 * get_axle_share(spec, is_front, push), 0.0) / (spec.mass_kg * 9.81 * part))
		push = lerpf(push, most, 0.7)
	return push * 9.81
