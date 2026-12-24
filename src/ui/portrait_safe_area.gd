class_name PortraitSafeArea
extends MarginContainer

## Applies Android / mobile safe area insets (punch-hole cameras, rounded corners,
## gesture navigation bars) in canvas coordinates for portrait 1080x2400 layouts.

@export var min_top_px: int = 48
@export var min_bottom_px: int = 40
@export var min_side_px: int = 24
@export var extra_top_px: int = 0
@export var extra_bottom_px: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_insets()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_insets):
		vp.size_changed.connect(_apply_insets)


func _apply_insets() -> void:
	var insets := get_insets_canvas(get_viewport(), min_top_px, min_bottom_px, min_side_px)
	add_theme_constant_override("margin_top", int(insets["top"]) + extra_top_px)
	add_theme_constant_override("margin_bottom", int(insets["bottom"]) + extra_bottom_px)
	add_theme_constant_override("margin_left", int(insets["left"]))
	add_theme_constant_override("margin_right", int(insets["right"]))


static func get_insets_canvas(
	vp: Viewport,
	p_min_top: int = 48,
	p_min_bottom: int = 40,
	p_min_side: int = 24
) -> Dictionary:
	var top := p_min_top
	var bottom := p_min_bottom
	var left := p_min_side
	var right := p_min_side

	if vp != null and DisplayServer.get_name() != "headless":
		var win_size := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		var vp_rect := vp.get_visible_rect()
		if win_size.x > 0 and win_size.y > 0 and safe.size.x > 0 and safe.size.y > 0:
			var sx := vp_rect.size.x / float(win_size.x)
			var sy := vp_rect.size.y / float(win_size.y)
			var safe_left := maxi(0, safe.position.x)
			var safe_top := maxi(0, safe.position.y)
			var safe_right := maxi(0, win_size.x - (safe.position.x + safe.size.x))
			var safe_bottom := maxi(0, win_size.y - (safe.position.y + safe.size.y))
			left = maxi(p_min_side, int(ceilf(float(safe_left) * sx)))
			top = maxi(p_min_top, int(ceilf(float(safe_top) * sy)))
			right = maxi(p_min_side, int(ceilf(float(safe_right) * sx)))
			bottom = maxi(p_min_bottom, int(ceilf(float(safe_bottom) * sy)))

	return {
		"top": top,
		"bottom": bottom,
		"left": left,
		"right": right,
	}
