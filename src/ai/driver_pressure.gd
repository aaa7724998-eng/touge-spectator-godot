class_name DriverPressure
extends RefCounted

## What a car in the mirrors does to a driver. It builds while the chaser sits close, faster the
## closer they are, and drains once the leader pulls clear. When it is full the leader is going to
## get a corner badly wrong. Calm drivers last longer, but nobody lasts forever.

const CLOSE_M: float = 4.0
const FELT_M: float = 15.0
const CLEAR_M: float = 20.0
const RISE_PER_S: float = 0.052
const DRAIN_PER_S: float = 0.035
const AHEAD_RELIEF_PER_S: float = 0.06    # nobody behind any more: the pressure is theirs now
const AFTER_MISTAKE: float = 0.30

var level: float = 0.0                    # 0..1


func reset() -> void:
	level = 0.0


## behind_m: how far back the chaser is (negative = they are in front of us).
func update(delta: float, behind_m: float, composure: float, tension: float, intensity: float) -> void:
	if behind_m <= 0.0:
		level = maxf(0.0, level - AHEAD_RELIEF_PER_S * delta)
	elif behind_m < FELT_M:
		var closeness := 1.0 - smoothstep(CLOSE_M, FELT_M, behind_m)
		var nerves := lerpf(1.5, 0.7, clampf(composure, 0.0, 1.0)) * lerpf(0.85, 1.15, tension)
		level = minf(1.0, level + RISE_PER_S * closeness * nerves * intensity * delta)
	elif behind_m > CLEAR_M:
		level = maxf(0.0, level - DRAIN_PER_S * delta)


func is_breaking() -> bool:
	return level >= 1.0


func release() -> void:
	level = AFTER_MISTAKE
