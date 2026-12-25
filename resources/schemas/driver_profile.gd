class_name DriverProfile
extends Resource

enum DrivingStyle { DRIFT, GRIP, HYBRID }

@export_group("Identity (Localization Keys)")
@export var driver_id: StringName = &""
@export var name_key: String = "DRIVER_FUJIWARA"
@export var nickname_key: String = "DRIVER_FUJIWARA_NICK"
@export var team_key: String = "TEAM_AKINA_STARS"
@export var home_pass_id: StringName = &"akina"
@export var default_vehicle_id: StringName = &"ae86_fr"
@export var accent_color: Color = Color(0.95, 0.25, 0.2)

@export_group("Persona & Psychology")
@export_range(0.0, 1.0) var aggression: float = 0.6
@export_range(0.0, 1.0) var focus: float = 0.75
@export_range(0.0, 1.0) var composure_under_pressure: float = 0.7
@export_range(0.0, 1.0) var overtaking_appetite: float = 0.65
@export_range(0.0, 1.0) var risk_tolerance: float = 0.55
@export_range(0.0, 0.25) var base_mistake_probability: float = 0.03

@export_group("Driving Style & Signature Affinities")
@export var preferred_style: DrivingStyle = DrivingStyle.DRIFT
@export_range(0.0, 1.0) var drift_bias: float = 0.75
## Drifts downhill only: there gravity hides the missing power. Uphill this driver grips.
@export var drifts_downhill_only: bool = false
## Starts slides with the left foot on the brake and the right one still on the throttle: the weight
## goes forward, the tail goes light, the revs stay up. Everyone else needs the handbrake.
@export var left_foot_braking: bool = false
## Extra cornering grip while holding a slide: the skill is the driver's, not the car's.
@export_range(0.0, 0.8) var slide_cornering: float = 0.0
## Share of the speed a slide normally scrubs off that this driver keeps.
@export_range(0.0, 1.0) var slide_speed_keep: float = 0.0
## How often they hook the drain, and how much grip they find in it.
@export_range(0.0, 1.0) var gutter_hook_affinity: float = 0.8
## How well they know what this car can do at any speed in any bend. On the practised line everyone
## is sure; on a line made up on the spot this decides who brakes at the right metre.
@export_range(0.0, 1.0) var car_feel: float = 0.8
@export_range(0.0, 1.0) var blind_attack_affinity: float = 0.5
@export_range(0.0, 1.0) var late_brake_affinity: float = 0.7
@export_range(0.0, 1.0) var defensive_block_affinity: float = 0.5


## The driver as they drive in this direction. Same person and skills, maybe another style.
func for_direction(downhill: bool) -> DriverProfile:
	if downhill or not drifts_downhill_only:
		return self
	var uphill := duplicate() as DriverProfile
	uphill.preferred_style = DrivingStyle.GRIP
	return uphill


func get_style_key() -> String:
	match preferred_style:
		DrivingStyle.DRIFT:
			return "STYLE_DRIFT"
		DrivingStyle.GRIP:
			return "STYLE_GRIP"
		_:
			return "STYLE_HYBRID"


func get_gutter_skill() -> float:
	return lerpf(0.7, 2.8, gutter_hook_affinity)
