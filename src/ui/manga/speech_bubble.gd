class_name SpeechBubble
extends MarginContainer

## Paper bubble with a tail towards whoever speaks.

var _label: Label
var _tail_right: bool = false
var _tail_down: bool = false


static func make(font_size: int, tail_right: bool, tail_down: bool) -> SpeechBubble:
	var bubble := SpeechBubble.new()
	bubble._tail_right = tail_right
	bubble._tail_down = tail_down
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: Array in [["margin_left", 34], ["margin_right", 34], ["margin_top", 20 if tail_down else 48], ["margin_bottom", 48 if tail_down else 20]]:
		bubble.add_theme_constant_override(side[0], side[1])
	bubble._label = TougeUIStyle.make_label("", font_size, TougeUIStyle.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	bubble._label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	bubble._label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble._label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bubble.add_child(bubble._label)
	bubble.resized.connect(bubble.queue_redraw)
	return bubble


## Towards a speaker on the right or on the left.
func point(right: bool) -> void:
	_tail_right = right
	queue_redraw()


func say(text: String) -> void:
	_label.text = text


func _draw() -> void:
	var top := 0.0 if _tail_down else 30.0
	var low := size.y - (30.0 if _tail_down else 0.0)
	var box := StyleBoxFlat.new()
	box.bg_color = TougeUIStyle.PAPER
	box.border_color = TougeUIStyle.INK
	box.set_border_width_all(6)
	box.set_corner_radius_all(int(minf(56.0, (low - top) * 0.5)))
	box.draw(get_canvas_item(), Rect2(0.0, top, size.x, low - top))
	var x := size.x * (0.74 if _tail_right else 0.26)
	var tip := Vector2(x + (52.0 if _tail_right else -52.0), size.y if _tail_down else 0.0)
	var base := low - 6.0 if _tail_down else top + 6.0
	draw_colored_polygon(PackedVector2Array([Vector2(x - 24.0, base), Vector2(x + 24.0, base), tip]), TougeUIStyle.PAPER)
	draw_polyline(PackedVector2Array([Vector2(x - 24.0, base), tip, Vector2(x + 24.0, base)]), TougeUIStyle.INK, 6.0, true)
