class_name MangaMoment
extends ColorRect

## A pass worth remembering: the race stands still, turns into a drawn page and tears away again.
## Rare on purpose. `RaceEffects` asks `is_worth_it` first.

const STANDS_S: float = 0.80
const TEARS_S: float = 0.22
const MOST: int = 2                        # per race
const APART_S: float = 60.0

var _age_s: float = 0.0
var _mat: ShaderMaterial


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/manga_moment.gdshader")
	material = _mat
	visible = false


## The first pass, and one more: later, or in the last few hundred metres.
static func is_worth_it(shown: int, since_s: float, last_spurt: bool) -> bool:
	return shown == 0 or (shown < MOST and (since_s >= APART_S or last_spurt))


func play() -> void:
	_age_s = 0.0
	visible = true
	_show(Vector2(0.5, 0.45))


func reset() -> void:
	visible = false


func advance(real_s: float, centre: Vector2) -> void:
	if not visible:
		return
	_age_s += real_s
	if _age_s >= STANDS_S + TEARS_S:
		visible = false
	_show(centre)


func _show(centre: Vector2) -> void:
	_mat.set_shader_parameter("centre", centre)
	_mat.set_shader_parameter("flash", clampf(1.0 - _age_s / 0.10, 0.0, 1.0))
	_mat.set_shader_parameter("gone", clampf((_age_s - STANDS_S) / TEARS_S, 0.0, 1.0))
