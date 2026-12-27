class_name PracticedLines
extends Resource

## The fastest line each driver found for their own car on one road, one lateral offset (+ = right)
## every STEP_M of the way they drive it, and another one for hooking the inside wheels in the drain.
## Made with the old physics by tools that are gone (last in commit 202e4c7); the new physics brings its own. A road of another
## length makes them worthless, so they are only used where they fit.

const STEP_M: float = 4.0

@export var road_length_m: float = 0.0
@export var lines: Dictionary = {}
## Drivers on four wheels between grip and slide practise more than a line: every
## DRIFT_STEP_M speed, body angle, turning, place, direction, slip of the front tires and pedal. Half floats.
@export var drifts: Dictionary = {}
const DRIFT_STEP_M: float = 2.0
## Bends, by the metre they start at, that this driver takes faster without sliding.
@export var gripped: Dictionary = {}


static func get_key(driver_id: StringName, direction: RaceRule.Direction, in_drain: bool = false) -> String:
	return "%s_%s%s" % [driver_id, "dh" if direction == RaceRule.Direction.DOWNHILL else "uh", "_drain" if in_drain else ""]


func get_line(driver_id: StringName, direction: RaceRule.Direction, length_m: float, in_drain: bool = false) -> PackedFloat32Array:
	if absf(length_m - road_length_m) > 0.5:
		return PackedFloat32Array()
	return lines.get(get_key(driver_id, direction, in_drain), PackedFloat32Array())


func get_gripped_bends(driver_id: StringName, direction: RaceRule.Direction) -> PackedInt32Array:
	return gripped.get(get_key(driver_id, direction), PackedInt32Array())
