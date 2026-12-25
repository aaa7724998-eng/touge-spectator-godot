class_name MangaPanel
extends Container

## A panel of a comic page: ink border, slanted sides, dots that fade into the paper. Children added with add_art()
## fill the panel up to its slanted border; all others sit inside the padding, on top.

const DOT_PX: int = 18

@export var fill: Color = TougeUIStyle.INK
@export var border: Color = TougeUIStyle.PAPER
@export var border_px: float = 5.0
## How far the left and right side lean (top to the right), and how much top and bottom climb to the right.
@export var lean: Vector2 = Vector2(0.0, 0.0)
@export var climb: Vector2 = Vector2(0.0, 0.0)
@export var dots: Color = Color(1.0, 1.0, 1.0, 0.0)
@export var dots_from_below: bool = true
@export var drop: Vector2 = Vector2(0.0, 0.0)     # hard shadow
@export var pad: Vector4 = Vector4(24.0, 18.0, 24.0, 18.0)

static var _dot_tile: ImageTexture = null

var _mask: Control = null
var _frame: Control = null


static func make(p_fill: Color, p_border: Color, p_px: float = 5.0) -> MangaPanel:
	var panel := MangaPanel.new()
	panel.fill = p_fill
	panel.border = p_border
	panel.border_px = p_px
	return panel


func _init() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mouse_filter = Control.MOUSE_FILTER_PASS


func add_art(art: Control) -> void:
	if _mask == null:
		_mask = Control.new()
		_mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mask.draw.connect(func():
			if _is_drawable():
				_mask.draw_colored_polygon(get_outline(), fill)
		)
		_mask.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		add_child(_mask, false, Node.INTERNAL_MODE_FRONT)
		_frame = Control.new()
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.draw.connect(func(): _draw_border(_frame))
		add_child(_frame, false, Node.INTERNAL_MODE_FRONT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func recolor(p_fill: Color, p_border: Color) -> void:
	fill = p_fill
	border = p_border
	_repaint()


## Before the first layout a panel has no size, and a slanted one would be inside out.
func _is_drawable() -> bool:
	return size.x > absf(lean.x) + absf(lean.y) + border_px * 2.0 and size.y > absf(climb.x) + absf(climb.y) + border_px * 2.0


func get_outline() -> PackedVector2Array:
	var inset := border_px * 0.5
	var right := size.x - inset
	var low := size.y - inset
	return PackedVector2Array([
		Vector2(inset + maxf(lean.x, 0.0), inset + maxf(climb.x, 0.0)),
		Vector2(right - maxf(-lean.y, 0.0), inset + maxf(-climb.x, 0.0)),
		Vector2(right - maxf(lean.y, 0.0), low - maxf(climb.y, 0.0)),
		Vector2(inset + maxf(-lean.x, 0.0), low - maxf(-climb.y, 0.0)),
	])


func _get_minimum_size() -> Vector2:
	var need := Vector2.ZERO
	for child in get_children():
		if child is Control and (child as Control).visible:
			need = need.max((child as Control).get_combined_minimum_size())
	return need + Vector2(pad.x + pad.z, pad.y + pad.w)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		var inner := Rect2(Vector2(pad.x, pad.y), (size - Vector2(pad.x + pad.z, pad.y + pad.w)).max(Vector2.ZERO))
		for child in get_children():
			if child is Control:
				fit_child_in_rect(child, inner)
		for full: Control in [_mask, _frame]:
			if full != null:
				fit_child_in_rect(full, Rect2(Vector2.ZERO, size))
		_repaint()


func _repaint() -> void:
	queue_redraw()
	for full: Control in [_mask, _frame]:
		if full != null:
			full.queue_redraw()


func _draw() -> void:
	if not _is_drawable():
		return
	var points := get_outline()
	if drop != Vector2.ZERO:
		var below := PackedVector2Array()
		for p in points:
			below.append(p + drop)
		draw_colored_polygon(below, Color(0.0, 0.0, 0.0, 0.75))
	if _mask == null:
		draw_colored_polygon(points, fill)
	if dots.a > 0.0:
		var uvs := PackedVector2Array()
		var tones := PackedColorArray()
		for i in range(4):
			uvs.append(points[i] / DOT_PX)
			var solid := (i >= 2) == dots_from_below
			tones.append(dots if solid else Color(dots, 0.0))
		draw_polygon(points, tones, uvs, get_dot_tile())
	if _mask == null:
		_draw_border(self)


func _draw_border(canvas: Control) -> void:
	if border_px <= 0.0 or not _is_drawable():
		return
	var line := get_outline()
	line.append(line[0])
	line.append(line[1])
	canvas.draw_polyline(line, border, border_px, true)


static func get_dot_tile() -> ImageTexture:
	if _dot_tile == null:
		var n := 36
		var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in range(n):
			for x in range(n):
				var best := INF
				for c: Vector2 in [Vector2(0.25, 0.25), Vector2(0.75, 0.75), Vector2(-0.25, 0.75), Vector2(1.25, 0.25), Vector2(0.75, -0.25), Vector2(0.25, 1.25)]:
					best = minf(best, Vector2((x + 0.5) / n, (y + 0.5) / n).distance_to(c))
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf((0.19 - best) * n * 0.7, 0.0, 1.0)))
		_dot_tile = ImageTexture.create_from_image(image)
	return _dot_tile
