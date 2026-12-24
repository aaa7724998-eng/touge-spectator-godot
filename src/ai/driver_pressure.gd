class_name DriverPressure
extends RefCounted

## Pressure makes a driver faster and more fragile at the same time. The leader feels it from a car
## in the mirrors, the chaser from seeing the leader disappear, so it pulls the two together until
## one of them cracks. Any mistake lets some of it out; a big one empties it.
## Calm drivers last longer, but nobody lasts forever.

const CLOSE_M: float = 4.0
const FELT_M: float = 15.0
const CLEAR_M: float = 20.0
const LOSING_M: float = 14.0              # chaser: the leader is starting to get away...
const LOST_M: float = 32.0                # ... and is nearly gone
const RISE_PER_S: float = 0.072
const DRAIN_PER_S: float = 0.035
const AFTER_BIG_MISTAKE: float = 0.10
const SMALL_MISTAKE_RELIEF: float = 0.30
const PACE_BONUS: float = 0.025           # extra speed at full pressure

var level: float = 0.0                    # 0..1


func reset() -> void:
	level = 0.0


## behind_m: how far back the other car is (negative = it is in front of us).
func update(delta: float, behind_m: float, composure: float, tension: float, intensity: float) -> void:
	var strain := 0.0
	var at_ease := false
	if behind_m > 0.0:
		strain = 1.0 - smoothstep(CLOSE_M, FELT_M, behind_m)
		at_ease = behind_m > CLEAR_M
	else:
		strain = smoothstep(LOSING_M, LOST_M, -behind_m)
		at_ease = strain <= 0.0
	if at_ease:
		level = maxf(0.0, level - DRAIN_PER_S * delta)
	else:
		var nerves := lerpf(1.5, 0.7, clampf(composure, 0.0, 1.0)) * lerpf(0.85, 1.15, tension)
		level = minf(1.0, level + RISE_PER_S * strain * nerves * intensity * delta)


func get_pace_bonus() -> float:
	return PACE_BONUS * level


func is_breaking() -> bool:
	return level >= 1.0


func release_after_small_mistake() -> void:
	level = maxf(0.0, level - SMALL_MISTAKE_RELIEF)


func release_after_big_mistake() -> void:
	level = minf(level, AFTER_BIG_MISTAKE)
