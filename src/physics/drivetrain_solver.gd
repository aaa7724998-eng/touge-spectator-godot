class_name DrivetrainSolver
extends RefCounted

const WHEEL_RADIUS_M: float = 0.31
const DRIVETRAIN_EFFICIENCY: float = 0.90
## First gear is for pulling away. Nobody drops into it on the move: out of a hairpin every engine has to
## pull from low revs in second, and there a turbo is still asleep.
const FIRST_GEAR_BELOW_MPS: float = 5.0
const ANTI_LAG_BOOST: float = 0.85   # misfiring keeps this much, whatever the foot and the revs do
const BLIP_THROTTLE: float = 0.75    # what stabbing the pedal is worth to the turbo

var current_gear: int = 1
var current_rpm: float = 1200.0
var turbo_boost: float = 0.0
var blips: bool = false   # the driver keeps stabbing the throttle in bends
var _shift_cooldown: float = 0.0


func reset(spec: VehicleSpec) -> void:
	current_gear = 1
	current_rpm = spec.idle_rpm if spec != null else 1000.0
	turbo_boost = 0.0
	_shift_cooldown = 0.0


## In the gear a driver would be in at this speed, coming down on the brakes.
func settle(spec: VehicleSpec, speed_mps: float) -> void:
	reset(spec)
	var wheel_rpm := speed_mps / (TAU * WHEEL_RADIUS_M) * 60.0 * spec.final_drive_ratio
	current_gear = spec.gear_ratios.size()
	while current_gear > (1 if speed_mps < FIRST_GEAR_BELOW_MPS else 2) and wheel_rpm * spec.gear_ratios[current_gear - 1] <= spec.shift_down_rpm:
		current_gear -= 1
	current_rpm = maxf(spec.idle_rpm, wheel_rpm * spec.gear_ratios[current_gear - 1])


func step(spec: VehicleSpec, speed_mps: float, throttle: float, dt: float, wheelspin: float = 0.0) -> Dictionary:
	if spec == null:
		return {"total_drive_force_n": 0.0, "front_ratio": 0.0, "rpm": 1000.0, "gear": 1, "boost": 0.0}

	_shift_cooldown = maxf(0.0, _shift_cooldown - dt)
	var ratio_count := maxi(spec.gear_ratios.size(), 1)
	var gear_ratio := spec.gear_ratios[clampi(current_gear - 1, 0, ratio_count - 1)]

	var abs_speed := maxf(0.0, speed_mps)
	var wheel_rpm := (abs_speed / (TAU * WHEEL_RADIUS_M)) * 60.0
	var target_rpm := wheel_rpm * gear_ratio * spec.final_drive_ratio * (1.0 + wheelspin)  # sliding wheels keep the revs up
	# Pulling away, the clutch slips and the engine is held where it has power.
	target_rpm = maxf(spec.idle_rpm + throttle * (3400.0 if current_gear == 1 else 1600.0), target_rpm)
	current_rpm = clampf(lerpf(current_rpm, target_rpm, clampf(dt * 14.0, 0.0, 1.0)), spec.idle_rpm, spec.redline_rpm)

	# Automatic racing transmission shift logic
	if _shift_cooldown <= 0.0:
		if current_rpm >= spec.shift_up_rpm and current_gear < ratio_count:
			current_gear += 1
			_shift_cooldown = 0.18
		elif current_rpm <= spec.shift_down_rpm and (current_gear > 2 or (current_gear == 2 and speed_mps < FIRST_GEAR_BELOW_MPS)):
			current_gear -= 1
			_shift_cooldown = 0.22

	gear_ratio = spec.gear_ratios[clampi(current_gear - 1, 0, ratio_count - 1)]

	# Turbo spool & lag simulation
	if spec.has_turbo:
		var boost_target := smoothstep(spec.turbo_full_boost_rpm * 0.4, spec.turbo_full_boost_rpm, current_rpm) * maxf(throttle, BLIP_THROTTLE if blips else 0.0)
		if spec.anti_lag:
			boost_target = maxf(boost_target, ANTI_LAG_BOOST)
		var rate := spec.turbo_spool_rate if boost_target > turbo_boost else 3.8
		turbo_boost = lerpf(turbo_boost, boost_target, clampf(dt * rate, 0.0, 1.0))
	else:
		turbo_boost = 0.0

	var norm_rpm := clampf((current_rpm - spec.idle_rpm) / maxf(spec.redline_rpm - spec.idle_rpm, 100.0), 0.0, 1.0)
	var curve_mult := spec.sample_torque_multiplier(norm_rpm)
	var boost_mult := 1.0 + turbo_boost * (spec.turbo_max_boost_mult - 1.0)
	var engine_torque := spec.peak_torque_nm * curve_mult * boost_mult * throttle

	# Mild rev-limiter taper right at redline
	if current_rpm > spec.redline_rpm * 0.985:
		engine_torque *= 0.35

	var wheel_torque := engine_torque * gear_ratio * spec.final_drive_ratio * DRIVETRAIN_EFFICIENCY
	var total_drive_force := wheel_torque / WHEEL_RADIUS_M

	# Slight shift-cut torque dip for visual squat/pitch drama
	if _shift_cooldown > 0.10:
		total_drive_force *= 0.25

	return {
		"total_drive_force_n": total_drive_force,
		"front_ratio": spec.front_torque_ratio,
		"rpm": current_rpm,
		"gear": current_gear,
		"boost": turbo_boost,
	}
