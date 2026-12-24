class_name SimcadeTireModel
extends RefCounted

## Simcade tire model tuned for Initial D Arcade / Forza / CarX style feel:
## - Broad, forgiving peak-slip plateau for controllable photogenic drifts
## - Smooth progressive balance under FR/MR/FF/AWD throttle
## - Meaningful tire & brake thermal fade without abrupt spin-outs

# Thermal state (0.0 cold, 0.5 optimal, 1.0 overheated/faded)
var tire_temp: float = 0.34
var brake_temp: float = 0.18

## Wear per axle, 0 = new, 1 = finished. Front rubber decides how fast the car can corner, rubber on
## the driven wheels how well it launches out of a bend. Sliding the tail eats the rear tires;
## steering hard, braking hard and sitting in another car's dirty air eat the front ones.
var front_wear: float = 0.0
var rear_wear: float = 0.0

const WEAR_FRONT_SLIP: float = 0.074
const WEAR_FRONT_BRAKE: float = 0.012
const WEAR_REAR_SLIP: float = 0.066
const WEAR_REAR_POWER: float = 0.0020
const WEAR_ROLLING: float = 0.0015
const WEAR_FRONT_FOLLOWING: float = 0.35  # extra front wear right behind another car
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


## Slip values are sideways slip per axle; following: 0..1, how close behind another car.
func step_wear(front_slip: float, rear_slip: float, brake: float, throttle: float, front_torque_ratio: float, speed_mps: float, following: float, wear_mult: float, dt: float) -> void:
	var pace := clampf(speed_mps / 20.0, 0.0, 1.5)
	var front := front_slip * WEAR_FRONT_SLIP + (brake * WEAR_FRONT_BRAKE + throttle * front_torque_ratio * WEAR_REAR_POWER + WEAR_ROLLING) * pace
	var rear := rear_slip * WEAR_REAR_SLIP + (throttle * (1.0 - front_torque_ratio) * WEAR_REAR_POWER + WEAR_ROLLING) * pace
	front_wear = minf(1.0, front_wear + front * (1.0 + WEAR_FRONT_FOLLOWING * following) * wear_mult * dt)
	rear_wear = minf(1.0, rear_wear + rear * wear_mult * dt)


func get_tire_grip_multiplier() -> float:
	# Optimal window around 0.45..0.72; gently fades when overheated
	if tire_temp < 0.74:
		return 0.98 + 0.06 * clampf(tire_temp / 0.55, 0.0, 1.0)
	return clampf(1.04 - (tire_temp - 0.74) * 0.48, 0.84, 1.04)


func get_brake_fade_multiplier() -> float:
	# Brake fade kicks in noticeably above 0.68 thermal load (dramatic on Downhill!)
	if brake_temp < 0.68:
		return 1.0
	return clampf(1.0 - (brake_temp - 0.68) * 0.68, 0.68, 1.0)


## How well this car suits the corner it is in (hairpin specialist vs high-speed stability).
static func get_corner_multiplier(spec: VehicleSpec, abs_curvature: float) -> float:
	return lerpf(spec.sweeper_grip_mult, spec.hairpin_grip_mult, TrackQueryService.hairpin_factor(abs_curvature))


func step_thermals(spec: VehicleSpec, avg_slip_ratio: float, brake_input: float, speed_mps: float, wear_mult: float, dt: float) -> void:
	var cooling := (0.015 + speed_mps * 0.0010) * dt
	var rolling_heat := clampf(speed_mps / 45.0, 0.0, 1.0) * 0.036 * wear_mult * dt
	var tire_heat_in := avg_slip_ratio * (spec.tire_thermal_gain_rate * 1.9) * wear_mult * dt + rolling_heat
	tire_temp = clampf(tire_temp + tire_heat_in - cooling * 0.80, 0.24, 1.0)

	var brake_heat_in := brake_input * (speed_mps / 32.0) * (1.28 - spec.brake_fade_resistance * 0.68) * 0.30 * wear_mult * dt
	brake_temp = clampf(brake_temp + brake_heat_in - cooling * 1.05, 0.14, 1.0)


func compute_lateral_force(
	normal_load_n: float,
	lateral_speed_mps: float,
	longitudinal_speed_mps: float,
	is_front: bool,
	spec: VehicleSpec,
	surface_mult: float,
	handbrake_active: bool,
	gutter_bonus: float,
	throttle_on_axle: float,
	corner_mult: float = 1.0
) -> float:
	var base_grip := (spec.front_grip_coeff if is_front else spec.rear_grip_coeff)
	var tire_mult := get_tire_grip_multiplier()
	var effective_mu := base_grip * corner_mult * tire_mult * surface_mult * (get_front_wear_grip() if is_front else get_rear_wear_grip()) + gutter_bonus

	# Smooth handbrake rear breakaway (initiates drift without causing snap-spin)
	if handbrake_active and not is_front:
		effective_mu *= 0.58

	# Progressive drivetrain signature balance under throttle:
	# - FR/MR: mild rear slip trim for controllable power oversteer
	# - FF: mild front slip trim for authentic torque understeer
	# - AWD: planted traction out of apexes
	if is_front and spec.drivetrain == VehicleSpec.Drivetrain.FF:
		effective_mu *= lerpf(1.0, 0.90, clampf(throttle_on_axle, 0.0, 1.0))
	elif (not is_front) and (spec.drivetrain == VehicleSpec.Drivetrain.FR or spec.drivetrain == VehicleSpec.Drivetrain.MR):
		effective_mu *= lerpf(1.0, 0.85, clampf(throttle_on_axle, 0.0, 1.0))

	var ref_speed := maxf(absf(longitudinal_speed_mps), 5.0)
	var slip_angle_rad := atan2(lateral_speed_mps, ref_speed)
	var peak_slip_rad := deg_to_rad(10.5 if is_front else maxf(10.0, spec.optimal_drift_slip_deg * 0.52))

	# Broad, progressive Pacejka-lite curve with generous high-slip plateau
	var x := slip_angle_rad / maxf(peak_slip_rad, 0.08)
	var norm_force := sin(1.28 * atan(1.35 * x))
	var max_force := normal_load_n * effective_mu
	return -norm_force * max_force
