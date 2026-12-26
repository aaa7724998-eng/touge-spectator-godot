class_name CarSenses
extends RefCounted

## Everything sound and pictures want to know about a car, asked in one place. When the physics of the car changes, this
## is the only file of `src/effects` that has to follow.
##
## The coming physics (tools/test_car.py) knows every wheel by itself. If the vehicle gets
##   var wheel_rub: PackedFloat32Array      front left, front right, rear left, rear right; the "rub" of test_car.py:
##                                          how hard the contact patch works, 1.0 = all static friction is used
## then marks and squeal follow it, and a wheel that locks or spins straight on is seen and heard as well.
## Until then it is worked out from how far the wheel points away from where it goes.

const PAINTS_FROM: float = 0.72            # rub: here a tire begins to leave rubber ...
const PAINTS_FULL: float = 1.65            # ... and here it slides for good
const CREEPS_MPS: float = 4.0              # slower than this nothing is painted


static func count_wheels(car: TougeVehicle) -> int:
	return mini(car._wheel_rays.size(), 4)


## Where this wheel touches the road, under the wheel that is drawn (every car has its own wheelbase and width).
## Vector3.INF while it is in the air.
static func get_touch(car: TougeVehicle, wheel: int) -> Vector3:
	var ray := car._wheel_rays[wheel]
	if not ray.is_colliding():
		return Vector3.INF
	var at := ray.get_collision_point()
	if wheel < car._wheel_pivots.size():
		var drawn := car._wheel_pivots[wheel].position
		var off := Vector3(drawn.x - ray.position.x, 0.0, drawn.z - ray.position.z)
		at += (car.global_transform.basis * off).slide(ray.get_collision_normal())
	return at


static func get_road_up(car: TougeVehicle, wheel: int) -> Vector3:
	return car._wheel_rays[wheel].get_collision_normal()


## How hard the tire works: 1.0 = as much as it can hold, more = it slides.
static func get_rub(car: TougeVehicle, wheel: int) -> float:
	var own: Variant = car.get(&"wheel_rub")
	if own is PackedFloat32Array and (own as PackedFloat32Array).size() > wheel:
		return (own as PackedFloat32Array)[wheel]
	var turned := car.global_transform.basis
	if wheel < 2:
		turned = turned.rotated(turned.y.normalized(), -car.steer_input * deg_to_rad(TougeVehicle.MAX_STEER_DEG))
	elif car.handbrake_input:
		return PAINTS_FULL
	var moves := car.linear_velocity + car.angular_velocity.cross(car._wheel_rays[wheel].global_position - car.global_position)
	return absf(atan2(moves.dot(turned.x), maxf(absf(moves.dot(turned.z)), 3.0))) / SimcadeTireModel.PEAK_SLIP_RAD


## 0..1: how much rubber stays on the road, and how loud it is.
static func get_black(rub: float, speed_mps: float) -> float:
	return smoothstep(PAINTS_FROM, PAINTS_FULL, rub) if speed_mps >= CREEPS_MPS else 0.0


## The wheel that slides most.
static func get_loudest(car: TougeVehicle) -> float:
	var most := 0.0
	for wheel in range(count_wheels(car)):
		most = maxf(most, get_black(get_rub(car, wheel), car.speed_mps))
	return most


## Which way the inside of the bend is, + = right.
static func get_inside(car: TougeVehicle) -> float:
	return 1.0 if car.current_curvature >= 0.0 else -1.0


static func get_revs(car: TougeVehicle) -> float:
	return car.drivetrain.current_rpm


static func is_shifting(car: TougeVehicle) -> bool:
	return car.drivetrain._shift_cooldown > 0.10


static func get_boost(car: TougeVehicle) -> float:
	return car.drivetrain.turbo_boost if car.vehicle_spec.has_turbo else 0.0


static func is_spitting_fire(car: TougeVehicle) -> bool:
	return car._flame != null and car._flame.visible


## How far the nose points away from where the car goes, radians, + = it goes to the right of the nose. Up to PI:
## a car that has spun travels backwards.
static func get_slide_angle(car: TougeVehicle) -> float:
	if car.speed_mps < CREEPS_MPS:
		return 0.0
	var basis := car.global_transform.basis
	return atan2(car.linear_velocity.dot(basis.x), -car.linear_velocity.dot(basis.z))
