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

@export_group("Start & Victory Thresholds")
@export var stagger_gap_m: float = 14.0
@export var pull_away_win_gap_m: float = 55.0
@export var overtake_hold_seconds: float = 1.2
@export var allow_overtime: bool = true
@export var max_overtime_rounds: int = 4

@export_group("Simulation & Broadcast Modifiers")
@export var tire_and_brake_wear_mult: float = 1.0
@export var enable_dramatic_slowmo: bool = true
@export var slowmo_min_cooldown_sec: float = 8.0


func get_direction_key() -> String:
	return "DIR_DOWNHILL" if direction == Direction.DOWNHILL else "DIR_UPHILL"
