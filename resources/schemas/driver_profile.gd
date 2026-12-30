class_name DriverProfile
extends Resource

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
@export_range(0.0, 1.0) var focus: float = 0.75
@export_range(0.0, 1.0) var composure_under_pressure: float = 0.7
@export_range(0.0, 1.0) var overtaking_appetite: float = 0.65
@export_range(0.0, 1.0) var risk_tolerance: float = 0.55
@export_range(0.0, 0.25) var base_mistake_probability: float = 0.03

## Makes no mistakes at all and is driven by an engine of his own: MasterDriver, MasterDuel. Only the hidden boss.
@export var is_master: bool = false

@export_group("Style & Signature")
## What the screens say about how they drive. Whether somebody slides is decided by what they have learned (RoadSkill.slides).
@export var style_key: String = "STYLE_GRIP"
## How far the tail is out in a hairpin, degrees, downhill (uphill six tenths of it).
@export_range(0.0, 34.0) var slide_deg: float = 12.0
## Drops the inside wheels into the drain covers of Akina and lets them pull the car round. 0 = never:
## only Takumi, and only downhill.
@export_range(0.0, 1.0) var gutter_hook_affinity: float = 0.0
## How soon they feel at home on a road that is not their own. On their own (home_pass_id) nobody knows more than they do.
@export_range(0.0, 1.0) var learns_roads: float = 0.4
## How close to the limit of the car they dare to go (RaceDriver._dares()).
@export_range(0.0, 1.0) var car_feel: float = 0.8
@export_range(0.0, 1.0) var blind_attack_affinity: float = 0.5
@export_range(0.0, 1.0) var defensive_block_affinity: float = 0.5
## Moves of their own (RoadDuel): late_brake, cross, shadow (sits on somebody's tail until they crack), linked (one slide flows into the next)
@export var own_moves: Array[StringName] = []


func get_page_color() -> Color:
	return page_color if page_color.a > 0.0 else accent_color.darkened(0.28)
