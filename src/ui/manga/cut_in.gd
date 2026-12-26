class_name CutIn
extends Control

## A strip of comic that slams across the race at its turning points: who, in which car, and what just happened.
## One at a time and not twice within COOLDOWN_S, or it would cover the race it is about. A real pass never waits.

const LASTS_S: float = 1.7
const COOLDOWN_S: float = 14.0

var _panel: MangaPanel
var _car: CarPortrait
var _bust: DriverPortrait
var _name: Label
var _line: Label
var _age_s: float = 0.0
var _rest_s: float = 0.0
var _from_left: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	_panel = MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 8.0)
	_panel.climb = Vector2(56.0, 56.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.75), true, 1.0, 0.0, 110.0))
	add_child(_panel)
	_bust = DriverPortrait.make(9.0)
	_panel.add_art(_bust)
	_car = CarPortrait.make(58.0, Vector2i(900, 460), 8.0)
	_car.fov = 15.5
	_panel.add_art(_car)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_END
	words.add_theme_constant_override("separation", -6)
	_panel.pad = Vector4(34.0, 60.0, 34.0, 20.0)
	_panel.add_child(words)
	_name = TougeUIStyle.make_title("", 84, TougeUIStyle.PAPER, 12)
	words.add_child(_name)
	_line = TougeUIStyle.make_title("", 44, TougeUIStyle.YELLOW, 9)
	words.add_child(_line)


func reset() -> void:
	visible = false
	_rest_s = 0.0


## Returns false if one was shown a moment ago.
func play(car: TougeVehicle, text: String, from_left: bool, is_pass: bool = false) -> bool:
	if (_rest_s > 0.0 and not is_pass) or car == null or car.driver_profile == null:
		return false
	_rest_s = COOLDOWN_S
	_age_s = 0.0
	_from_left = from_left
	_panel.recolor(car.driver_profile.get_page_color(), TougeUIStyle.PAPER)
	_car.show_car(car.vehicle_spec)
	_bust.show_driver(car.driver_profile)
	var align := HORIZONTAL_ALIGNMENT_LEFT if from_left else HORIZONTAL_ALIGNMENT_RIGHT
	_name.horizontal_alignment = align
	_line.horizontal_alignment = align
	TougeUIStyle.fit(_name, LocaleManager.tr_key(car.driver_profile.name_key), 84, 560.0)
	TougeUIStyle.fit(_line, text, 44, 900.0)
	visible = true
	_pose()
	return true


func _process(delta: float) -> void:
	var real_s := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	_rest_s -= real_s
	if not visible:
		return
	_age_s += real_s
	if _age_s >= LASTS_S:
		visible = false
	_pose()


func _pose() -> void:
	var side := -1.0 if _from_left else 1.0
	var come := pow(1.0 - clampf(_age_s / 0.16, 0.0, 1.0), 3.0)
	var leave := pow(clampf((_age_s - LASTS_S + 0.18) / 0.18, 0.0, 1.0), 2.0)
	_panel.size = size
	_panel.position.x = (side * come - side * leave) * size.x * 1.05
	# The face fills the strip from top to bottom, the car comes past in front of it.
	var tall := size.y * 2.05
	_bust.stand(tall, 0.5, side * (-230.0 - 14.0 * _age_s), size.y * 0.47 - tall * DriverPortrait.EYES_AT)
	var drift := side * (210.0 + 60.0 * _age_s)
	_car.offset_left = drift
	_car.offset_right = drift
	_car.offset_top = 20.0
	_car.offset_bottom = -70.0
