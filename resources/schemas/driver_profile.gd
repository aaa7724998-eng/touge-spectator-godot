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
## Paper behind their car in the comic panels. Transparent = a darker shade of the accent colour.
@export var page_color: Color = Color(0.0, 0.0, 0.0, 0.0)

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
## The four-wheel drift: front and rear tires on their peak at the same time, understeer and oversteer
## in balance, neither axle with anything left over. The quickest way round a bend there is.
@export var four_wheel_drift: bool = false
## Stabs at the throttle through the bend instead of lifting: the turbo never gets to slow down.
@export var throttle_blip: bool = false
## Drops the inside wheels into the drain covers of Akina and lets them pull the car round. 0 = never:
## only Takumi, and only downhill.
@export_range(0.0, 1.0) var gutter_hook_affinity: float = 0.0
## How soon they feel at home on a road that is not their own. On their own (home_pass_id) nobody knows more than they do.
@export_range(0.0, 1.0) var learns_roads: float = 0.4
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
	uphill.gutter_hook_affinity = 0.0
	return uphill


func get_style_key() -> String:
	match preferred_style:
		DrivingStyle.DRIFT:
			return "STYLE_DRIFT"
		DrivingStyle.GRIP:
			return "STYLE_THROTTLE" if throttle_blip else "STYLE_GRIP"
		_:
			return "STYLE_FOUR_WHEEL" if four_wheel_drift else "STYLE_HYBRID"


## The one thing about speed that is personal: how much of the car's real limit they dare to use.
func get_limit_share() -> float:
	return lerpf(0.84, 0.95, car_feel)


func get_page_color() -> Color:
	return page_color if page_color.a > 0.0 else accent_color.darkened(0.28)
