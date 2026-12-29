class_name RoadDuel
extends RefCounted

## Two cars on one road. They are driven here together, in turns, so that both are always at the same moment: a phone that runs the race at double
## speed or in slow motion changes the length of a tick, and the physics must never take longer steps than those the drivers learned with.

const TICK: float = 1.0 / 120.0
const LEADS_BY_M: float = 2.0          # beside each other nobody has passed yet

var both: Array[RaceDriver] = []
var spent_usec: int = 0                # for the phone: how long the last tick took to work out, and the longest one
var worst_usec: int = 0
var knock_mps: Array[float] = [0.0, 0.0]        # the hardest one got from the other since the last tick of the game
var _frame: int = -1


func _init(a: RaceDriver, b: RaceDriver) -> void:
	both = [a, b]
	a.other = b
	b.other = a


## Whoever comes first in this tick of the game drives both.
func advance(delta: float, frame: int) -> void:
	if frame == _frame:
		return
	_frame = frame
	var from := Time.get_ticks_usec()
	knock_mps = [0.0, 0.0]
	var steps := maxi(ceili(delta / TICK - 0.01), 1)
	for _step in range(steps):
		step(delta / steps)
	spent_usec = Time.get_ticks_usec() - from
	worst_usec = maxi(worst_usec, spent_usec)


func step(dt: float) -> void:
	for driver in both:
		if driver.is_over():           # at the end of the road each waits where it is
			continue
		var from_m := driver.at_m
		driver.think(driver.car.z[RealCar.TIME] + dt, dt)
		driver.tick(dt)
		driver.remember(from_m)
	RaceDriver.touch(both[0], both[1])
	for i in range(2):
		knock_mps[i] = maxf(knock_mps[i], both[i].knock_mps)
