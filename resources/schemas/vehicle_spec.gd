class_name VehicleSpec
extends Resource

enum Drivetrain { FR, FF, AWD, MR }

@export_group("Identity")
@export var vehicle_id: StringName = &""
@export var display_name_key: String = "CAR_AE86"
@export var chassis_code: String = "AE86"
@export var body_color: Color = Color(0.95, 0.96, 0.98)
@export var accent_livery_color: Color = Color(0.09, 0.1, 0.13)
@export var silhouette_type: StringName = &"ae86"

@export_group("Chassis & Drivetrain")
@export var drivetrain: Drivetrain = Drivetrain.FR
@export var mass_kg: float = 940.0
@export var center_of_mass_offset: Vector3 = Vector3(0.0, -0.34, 0.04)
@export_range(0.0, 1.0) var front_torque_ratio: float = 0.0
@export_range(0.0, 1.0) var lsd_lock_factor: float = 0.65

@export_group("Powertrain & Turbo")
@export var peak_torque_nm: float = 165.0
@export var idle_rpm: float = 950.0
@export var redline_rpm: float = 8200.0
@export var shift_up_rpm: float = 7900.0
@export var shift_down_rpm: float = 4400.0
@export var torque_curve: Curve
@export var gear_ratios: PackedFloat32Array = PackedFloat32Array([3.58, 2.02, 1.38, 1.0, 0.86])
@export var final_drive_ratio: float = 4.30
@export var has_turbo: bool = false
@export var turbo_max_boost_mult: float = 1.35
@export var turbo_spool_rate: float = 2.2

@export_group("Simcade Tire, Drift & Brakes")
@export var front_grip_coeff: float = 1.12
@export var rear_grip_coeff: float = 1.04
## Cornering character: grip multiplier in tight hairpins and in fast bends.
@export_range(0.6, 1.5) var hairpin_grip_mult: float = 1.0
@export_range(0.7, 1.3) var sweeper_grip_mult: float = 1.0
## Above 1 the nose washes out sooner: the car must be slowed down more before a bend.
@export_range(0.8, 1.5) var front_push: float = 1.0
## How little a knock upsets the car. FF cars pull themselves straight and drive on.
@export_range(0.0, 1.0) var knock_resistance: float = 0.0
@export var optimal_drift_slip_deg: float = 24.0
@export var drift_assist_damping: float = 0.72
@export var tire_thermal_gain_rate: float = 0.14
@export var max_brake_force_n: float = 11500.0
@export var brake_bias_front: float = 0.64
@export var brake_fade_resistance: float = 0.75

@export_group("Visual Spectacle Multipliers")
@export_range(0.8, 2.0) var visual_roll_multiplier: float = 1.45
@export_range(0.8, 2.0) var visual_pitch_multiplier: float = 1.35


## Share of the car's weight that can push it forward: 4WD launches, FF spins its wheels.
func get_traction_share() -> float:
	match drivetrain:
		Drivetrain.AWD:
			return 0.88
		Drivetrain.MR:
			return 0.66
		Drivetrain.FR:
			return 0.58
		_:
			return 0.52


func get_drivetrain_key() -> String:
	match drivetrain:
		Drivetrain.FR:
			return "DRIVETRAIN_FR"
		Drivetrain.FF:
			return "DRIVETRAIN_FF"
		Drivetrain.AWD:
			return "DRIVETRAIN_AWD"
		_:
			return "DRIVETRAIN_MR"


func sample_torque_multiplier(normalized_rpm: float) -> float:
	var x := clampf(normalized_rpm, 0.0, 1.0)
	if torque_curve != null:
		return maxf(0.25, torque_curve.sample_baked(x))
	return 0.65 + 0.35 * sin(x * PI)
