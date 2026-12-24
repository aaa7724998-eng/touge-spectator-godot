class_name RaceRule
extends Resource

enum FormatType {
	SUDDEN_DEATH_CAT_MOUSE,
	ALTERNATING_LEAD_CHASE,
	SIDE_BY_SIDE_STANDING,
}

enum Direction { DOWNHILL, UPHILL }

@export var rule_id: StringName = &"sudden_death_downhill"
@export var name_key: String = "RULE_SUDDEN_DEATH"
@export var description_key: String = "RULE_SUDDEN_DEATH_DESC"
@export var format_type: FormatType = FormatType.SUDDEN_DEATH_CAT_MOUSE
@export var direction: Direction = Direction.DOWNHILL

## Where it is raced. Empty in the catalogue; filled in by on_track().
@export var track: TougeTrackData = null

@export_group("Start")
@export var stagger_gap_m: float = 14.0

@export_group("Simulation & Broadcast Modifiers")
@export var tire_and_brake_wear_mult: float = 1.0
@export var enable_dramatic_slowmo: bool = true
@export var slowmo_min_cooldown_sec: float = 8.0


## This rule on that road. A road raced one way only turns the direction to suit.
func on_track(road: TougeTrackData) -> RaceRule:
	var raced := duplicate() as RaceRule
	raced.track = road
	if not road.supports(direction):
		raced.direction = Direction.UPHILL if direction == Direction.DOWNHILL else Direction.DOWNHILL
	return raced


func get_direction_key() -> String:
	if track != null and track.is_mixed:
		return "DIR_MIXED"
	return "DIR_DOWNHILL" if direction == Direction.DOWNHILL else "DIR_UPHILL"
