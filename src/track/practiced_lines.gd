class_name PracticedLines
extends Resource

## The fastest line each driver found for their own car, one lateral offset (+ = right) every STEP_M
## of the way they drive it. Made by tools/run_practice.sh; practise again after changing the road
## or a car. A road of another length makes them worthless, so they are only used where they fit.

const STEP_M: float = 4.0

@export var road_length_m: float = 0.0
@export var lines: Dictionary = {}


static func get_key(driver_id: StringName, direction: RaceRule.Direction) -> String:
	return "%s_%s" % [driver_id, "dh" if direction == RaceRule.Direction.DOWNHILL else "uh"]


func get_line(driver_id: StringName, direction: RaceRule.Direction, length_m: float) -> PackedFloat32Array:
	if absf(length_m - road_length_m) > 0.5:
		return PackedFloat32Array()
	return lines.get(get_key(driver_id, direction), PackedFloat32Array())
