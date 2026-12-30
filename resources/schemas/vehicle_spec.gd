class_name VehicleSpec
extends Resource

## A car as people talk about it: name, looks, and what the magazine would print. How it drives stands in resources/cars (tools/cars.py, SOURCES.md).

enum Drivetrain { FR, FF, AWD, MR }

@export_group("Identity")
@export var vehicle_id: StringName = &""
@export var display_name_key: String = "CAR_AE86"
## The same car as another one here (resources/cars, resources/skill); empty: it has numbers of its own.
@export var drives_as: StringName = &""
@export var chassis_code: String = "AE86"
@export var body_color: Color = Color(0.95, 0.96, 0.98)
@export var accent_livery_color: Color = Color(0.09, 0.1, 0.13)
@export var silhouette_type: StringName = &"ae86"
@export var drivetrain: Drivetrain = Drivetrain.FR

@export_group("Looks")
## How far the body leans for every g of side force, degrees: low and stiff 1.8, a soft roadster 3. Estimated for tuned cars, for the eye only
@export var leans_deg: float = 2.6

@export_group("Engine")
@export var mass_kg: float = 1010.0        # with the driver
@export var power_ps: float = 150.0
@export var idle_rpm: float = 950.0
@export var redline_rpm: float = 8200.0
@export var has_turbo: bool = false
## Misfiring system: fuel burns in the exhaust while the throttle is shut and keeps the turbo spinning.
@export var anti_lag: bool = false

@export_group("Measured, for the screens only")
@export var circle_g: float = 0.85         # round a circle of 60 m (tools/fight_school/cars_check.py)
@export var tires_last: float = 0.90       # of the grip that is left at the top of Akina (tools/run_match_gate.sh solo akina_uh)


func get_numbers_id() -> StringName:
	return drives_as if drives_as != &"" else vehicle_id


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
