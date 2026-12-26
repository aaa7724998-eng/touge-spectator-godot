class_name TougeUIStyle
extends RefCounted

## The look of the app: a comic about night racing. Ink, paper, one red and one yellow; slanted panels, dots, speed
## lines, very heavy titles. Made for tall phones (1080x2400).

const FONT_REGULAR: FontFile = preload("res://assets/fonts/NotoSansTC-Regular.otf")
const FONT_BOLD: FontFile = preload("res://assets/fonts/NotoSansTC-Bold.otf")
const FONT_DELA: FontFile = preload("res://assets/fonts/DelaGothicOne-Subset.ttf")
const FONT_BLACK: FontFile = preload("res://assets/fonts/NotoSansTC-Black-Subset.ttf")   # what Dela Gothic lacks
const FONT_EXTRA: FontFile = preload("res://assets/fonts/NotoSansTC-Extra.ttf")   # characters added since, for both

const INK := Color(0.030, 0.030, 0.040, 1.0)
const PAPER := Color(0.955, 0.935, 0.885, 1.0)
const RED := Color(0.88, 0.09, 0.12, 1.0)
const YELLOW := Color(1.0, 0.81, 0.08, 1.0)

const BG_PANEL := Color(0.05, 0.07, 0.13, 0.88)

const ACCENT_RED := Color(0.94, 0.16, 0.18, 1.0)
const ACCENT_GOLD := Color(1.0, 0.80, 0.22, 1.0)
const ACCENT_CYAN := Color(0.22, 0.86, 1.0, 1.0)
const ACCENT_GREEN := Color(0.22, 0.90, 0.56, 1.0)
const ACCENT_ORANGE := Color(1.0, 0.54, 0.18, 1.0)

const HEAVY_FROM_PX: int = 36     # smaller than this the heavy letters clog up

const TEXT_PRIMARY := Color(0.96, 0.97, 1.0, 1.0)
const TEXT_SECONDARY := Color(0.76, 0.82, 0.92, 1.0)
const TEXT_MUTED := Color(0.56, 0.63, 0.76, 1.0)
const BORDER_SUBTLE := Color(0.32, 0.40, 0.56, 0.55)

# Minimum 48dp touch target scaled for 1080x2400 (~2.6x density)
const MIN_TOUCH_HEIGHT_PX: int = 128

static var _title_font: FontVariation = null


static func _static_init() -> void:
	for font: FontFile in [FONT_REGULAR, FONT_BOLD]:
		font.fallbacks = [FONT_EXTRA]


static func make_panel_style(
	bg: Color = BG_PANEL,
	border: Color = BORDER_SUBTLE,
	radius: int = 14,
	b_left: int = 2,
	b_top: int = 2,
	b_right: int = 2,
	b_bottom: int = 2,
	pad_x: int = 22,
	pad_y: int = 16
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = b_left
	sb.border_width_top = b_top
	sb.border_width_right = b_right
	sb.border_width_bottom = b_bottom
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_bottom = float(pad_y)
	return sb


static func make_label(text: String, font_size: int = 26, color: Color = TEXT_PRIMARY, bold: bool = false, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", FONT_BOLD if bold else FONT_REGULAR)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.horizontal_alignment = align
	return lbl


static func get_title_font() -> Font:
	if _title_font == null:
		_title_font = FontVariation.new()
		_title_font.base_font = FONT_DELA
		var black := FontVariation.new()      # thickened, or these characters look pale beside the others
		black.base_font = FONT_BLACK
		black.variation_embolden = 0.75
		_title_font.fallbacks = [black, FONT_BOLD]
	return _title_font


## A heading in heavy letters. outline_px draws ink (or paper) around them, as on a cover.
static func make_title(text: String, font_size: int, color: Color = PAPER, outline_px: int = 0, outline: Color = INK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := make_label(text, font_size, color, true, align)
	if font_size >= HEAVY_FROM_PX:
		lbl.add_theme_font_override("font", get_title_font())
	lbl.add_theme_constant_override("outline_size", outline_px * 2)
	lbl.add_theme_color_override("font_outline_color", outline)
	lbl.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return lbl


## Makes a line of text as large as fits. Names are short in Chinese and long in English.
static func fit(lbl: Label, text: String, largest: int, width: float) -> void:
	lbl.text = text
	var font := lbl.get_theme_font("font")
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, largest).x + lbl.get_theme_constant("outline_size")
	lbl.add_theme_font_size_override("font_size", int(largest * minf(1.0, width / maxf(wide, 1.0))))


static func make_slab(bg: Color, line: Color, line_px: int = 4, skew: float = 0.12, pad_x: int = 26, pad_y: int = 12) -> StyleBoxFlat:
	var sb := make_panel_style(bg, line, 0, line_px, line_px, line_px, line_px, pad_x, pad_y)
	sb.skew = Vector2(skew, 0.0)
	return sb


## A slanted button. Loud ones are red with yellow edges, quiet ones ink with paper edges.
static func style_slab_button(btn: Button, loud: bool, min_height: int = MIN_TOUCH_HEIGHT_PX, font_size: int = 32, tint: Color = RED) -> void:
	btn.custom_minimum_size.y = float(min_height)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", get_title_font() if font_size >= HEAVY_FROM_PX else FONT_BOLD)
	btn.add_theme_font_size_override("font_size", font_size)
	var bg := tint if loud else Color(INK, 0.92)
	var ink := PAPER if tint != YELLOW or not loud else INK
	btn.add_theme_stylebox_override("normal", make_slab(bg, PAPER if loud else Color(PAPER, 0.55), 5 if loud else 3, 0.10))
	btn.add_theme_stylebox_override("hover", make_slab(bg.lightened(0.10), PAPER, 5, 0.10))
	btn.add_theme_stylebox_override("pressed", make_slab(PAPER, tint, 6, 0.10))
	for state: String in ["font_color", "font_hover_color"]:
		btn.add_theme_color_override(state, ink)
	btn.add_theme_color_override("font_pressed_color", INK)


## A small slanted tag.
static func make_tag(text: String, bg: Color, ink: Color = INK, font_size: int = 24) -> PanelContainer:
	var tag := PanelContainer.new()
	var box := make_slab(bg, bg, 0, 0.16, 16, 3)
	tag.add_theme_stylebox_override("panel", box)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := make_label(text, font_size, ink, true, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	tag.add_child(lbl)
	return tag


static func get_tag_label(tag: PanelContainer) -> Label:
	return tag.get_child(0) as Label


static func make_lines(ink: Color, sideways: bool, strength: float = 1.0, clear_part: float = 0.35, count: float = 150.0) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/speed_lines.gdshader")
	mat.set_shader_parameter("ink", ink)
	mat.set_shader_parameter("sideways", sideways)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("clear_part", clear_part)
	mat.set_shader_parameter("lines", count)
	rect.material = mat
	rect.resized.connect(func(): mat.set_shader_parameter("aspect", rect.size.x / maxf(rect.size.y, 1.0)))
	return rect


static func style_slab_bar(bar: ProgressBar, fill_color: Color, height_px: int = 14) -> void:
	bar.show_percentage = false
	bar.custom_minimum_size.y = float(height_px)
	var back := make_slab(Color(1.0, 1.0, 1.0, 0.14), Color.TRANSPARENT, 0, 0.35, 0, 0)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", make_slab(fill_color, Color.TRANSPARENT, 0, 0.35, 0, 0))
