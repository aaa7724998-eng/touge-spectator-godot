class_name WaterCup
extends Control

## A cup of water seen from above, as in the car of the tofu shop: where the water stands high at the rim. Driven well it goes round along the
## rim, driven badly it slops about. The same reckoning as water() in tools/fight_school/four_eye.py: the first swing of a cup 7 cm wide.

const SWINGS: float = 22.71         # rad/s
const CALMS: float = 0.06
const SPILLS_G: float = 1.2         # so high at the rim it comes over
const TRAIL: int = 100

var note_driver: NoteDriver = null
var _water: Vector2 = Vector2.ZERO  # x: to the right, y: to the front, in g
var _speed: Vector2 = Vector2.ZERO
var _trail: PackedVector2Array = []
var _spilled_s: float = 0.0


func empty() -> void:
	_water = Vector2.ZERO
	_speed = Vector2.ZERO
	_trail.clear()
	_spilled_s = 0.0


func _physics_process(delta: float) -> void:
	if note_driver == null or not is_visible_in_tree():
		return
	var z := note_driver.car.z
	var pushed := Vector2(-z[RealCar.G_SIDE], -z[RealCar.G_AHEAD])      # it goes where the car does not
	var h := delta / 8.0
	for i in range(8):
		_speed += h * (SWINGS * SWINGS * (pushed - _water) - 2.0 * CALMS * SWINGS * _speed)
		_water += h * _speed
	_spilled_s = 0.6 if _water.length() > SPILLS_G else maxf(_spilled_s - delta, 0.0)
	_trail.append(_water)
	if _trail.size() > TRAIL:
		_trail.remove_at(0)
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 6.0
	draw_circle(middle, r + 5.0, TougeUIStyle.INK)
	draw_circle(middle, r, Color(0.45, 0.75, 0.95, 0.55))
	var on := func(g: Vector2) -> Vector2: return middle + Vector2(g.x, -g.y).limit_length(SPILLS_G) / SPILLS_G * (r - 8.0)
	for i in range(1, _trail.size()):
		draw_line(on.call(_trail[i - 1]), on.call(_trail[i]), Color(1.0, 1.0, 1.0, float(i) / _trail.size() * 0.9), 6.0)
	draw_circle(on.call(_water), 11.0, TougeUIStyle.PAPER)
	draw_arc(middle, r, 0.0, TAU, 40, Color.RED if _spilled_s > 0.0 else TougeUIStyle.PAPER, 6.0, true)
