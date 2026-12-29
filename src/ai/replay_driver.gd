class_name ReplayDriver
extends NoteDriver

## Shows a drive that was reckoned out, as it is (tools/fight_school/limit.py): the car is put where the mathematics has it, nothing is driven.
## Beside it the same drive by NoteDriver shows what the car really makes of it.

const SHOWN: int = 15            # numbers for each row, RoadNotes.shown: seconds | four wheels against the speed of the car | how full the four tires are |
#                                  nose, its speed, lean, its speed | g ahead, g sideways


func tick(delta: float) -> void:
	var z := car.z
	var count := _rows.size() / RoadNotes.ROW
	var now := z[RealCar.TIME] + delta
	var i := clampi(int((at_m - notes.first_m) / RoadNotes.STEP_M), 0, count - 2)
	while i < count - 2 and _shown(i + 1, 0) <= now:
		i += 1
	var t := clampf((now - _shown(i, 0)) / maxf(_shown(i + 1, 0) - _shown(i, 0), 1e-4), 0.0, 1.0)
	at_m = notes.first_m + (i + t) * RoadNotes.STEP_M
	var speed := _row(i, 0, t)
	var angle := _row(i, 1, t)
	lat_m = _row(i, 3, t)
	direction_rad = _row(i, 4, t)
	var at := road.point_at(at_m, lat_m)
	z[RealCar.X] = at.x
	z[RealCar.Y] = at.y
	z[RealCar.HEADING] = road.heading_at(at_m) + direction_rad
	z[RealCar.AHEAD] = speed * cos(angle)
	z[RealCar.ACROSS] = speed * sin(angle)
	z[RealCar.TURNING] = _row(i, 2, t)
	for j in range(4):
		z[RealCar.WHEEL + j] = speed * (1.0 + lerpf(_shown(i, 1 + j), _shown(i + 1, 1 + j), t))
		car.rub[j] = lerpf(_shown(i, 5 + j), _shown(i + 1, 5 + j), t)
		z[RealCar.NOSE + j] = lerpf(_shown(i, 9 + j), _shown(i + 1, 9 + j), t)
		z[RealCar.STEER + j] = _row(i, 5 + j, t)
	z[RealCar.G_AHEAD] = lerpf(_shown(i, 13), _shown(i + 1, 13), t)
	z[RealCar.G_SIDE] = lerpf(_shown(i, 14), _shown(i + 1, 14), t)
	z[RealCar.GEAR] = _rows[i * RoadNotes.ROW + 9]
	z[RealCar.TIME] = now
	z[RealCar.SLIPS] = 0.0
	z[RealCar.CLUTCH] = 0.0
	car.z = z
	car.rpm = (z[RealCar.WHEEL + 2] + z[RealCar.WHEEL + 3]) / 2.0 * car.get_rpm_per_mps() * car.gears[int(z[RealCar.GEAR])]
	planned_mps = speed
	launched = true
	wall_mps = 0.0


func is_over() -> bool:
	return at_m >= notes.first_m + (_rows.size() / RoadNotes.ROW - 2) * RoadNotes.STEP_M


func _shown(row: int, column: int) -> float:
	return notes.shown[row * SHOWN + column]


func _row(i: int, column: int, t: float) -> float:
	return lerpf(_rows[i * RoadNotes.ROW + column], _rows[(i + 1) * RoadNotes.ROW + column], t)
