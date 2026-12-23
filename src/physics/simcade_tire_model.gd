class_name SimcadeTireModel
extends RefCounted

# Thermal state (0.0 cold, 0.5 optimal, 1.0 overheated/faded)
var tire_temp: float = 0.32
var brake_temp: float = 0.18


func reset() -> void:
	tire_temp = 0.32
	brake_temp = 0.18


func get_tire_grip_multiplier() -> float:
	# Optimal window around 0.45..0.68; gently fades when overheated
	if tire_temp < 0.72:
		return 0.96 + 0.08 * clampf(tire_temp / 0.55, 0.0, 1.0)
	return clampf(1.04 - (tire_temp - 0.72) * 0.62, 0.78, 1.04)


func get_brake_fade_multiplier() -> float:
	# Brake fade kicks in noticeably above 0.68 thermal load (dramatic on Downhill!)
	if brake_temp < 0.65:
		return 1.0
	return clampf(1.0 - (brake_temp - 0.65) * 0.95, 0.56, 1.0)


func step_thermals(spec: VehicleSpec, avg_slip_ratio: float, brake_input: float, speed_mps: float, wear_mult: float, dt: float) -> void:
	var cooling := (0.012 + speed_mps * 0.0009) * dt
	var rolling_heat := clampf(speed_mps / 45.0, 0.0, 1.0) * 0.042 * wear_mult * dt
	var tire_heat_in := avg_slip_ratio * (spec.tire_thermal_gain_rate * 2.2) * wear_mult * dt + rolling_heat
	tire_temp = clampf(tire_temp + tire_heat_in - cooling * 0.72, 0.24, 1.0)

	var brake_heat_in := brake_input * (speed_mps / 30.0) * (1.35 - spec.brake_fade_resistance * 0.70) * 0.36 * wear_mult * dt
	brake_temp = clampf(brake_temp + brake_heat_in - cooling * 0.95, 0.14, 1.0)


func compute_lateral_force(
	normal_load_n: float,
	lateral_speed_mps: float,
	longitudinal_speed_mps: float,
	is_front: bool,
	spec: VehicleSpec,
	surface_mult: float,
	handbrake_active: bool,
	gutter_bonus: float,
	throttle_on_axle: float
) -> float:
	var base_grip := (spec.front_grip_coeff if is_front else spec.rear_grip_coeff)
	var tire_mult := get_tire_grip_multiplier()
	var effective_mu := base_grip * tire_mult * surface_mult + gutter_bonus

	# Handbrake dramatically breaks rear traction for crisp drift initiation
	if handbrake_active and not is_front:
		effective_mu *= 0.42

	# Drivetrain signature balance under throttle:
	# - FR/MR: throttle on rear trims rear lateral grip -> juicy power oversteer
	# - FF: heavy throttle on front trims front grip -> unmistakable torque understeer
	# - AWD: balanced traction surge out of apexes
	if is_front and spec.drivetrain == VehicleSpec.Drivetrain.FF:
		effective_mu *= lerpf(1.0, 0.82, clampf(throttle_on_axle, 0.0, 1.0))
	elif (not is_front) and (spec.drivetrain == VehicleSpec.Drivetrain.FR or spec.drivetrain == VehicleSpec.Drivetrain.MR):
		effective_mu *= lerpf(1.0, 0.76, clampf(throttle_on_axle, 0.0, 1.0))

	var ref_speed := maxf(absf(longitudinal_speed_mps), 4.5)
	var slip_angle_rad := atan2(lateral_speed_mps, ref_speed)
	var peak_slip_rad := deg_to_rad(11.0 if is_front else maxf(10.0, spec.optimal_drift_slip_deg * 0.55))

	# Simplified Pacejka-lite curve with generous high-slip plateau for readable drifts
	var x := slip_angle_rad / maxf(peak_slip_rad, 0.08)
	var norm_force := sin(1.38 * atan(1.25 * x))
	var max_force := normal_load_n * effective_mu
	return -norm_force * max_force
