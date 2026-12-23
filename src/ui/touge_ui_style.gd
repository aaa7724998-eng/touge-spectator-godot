class_name TougeUIStyle
extends RefCounted

## Unified Japanese Motorsport Broadcast / Initial D Manga-Modern design system
## calibrated for tall portrait Android displays (1080x2400 reference, ~9:20).

const FONT_REGULAR: FontFile = preload("res://assets/fonts/NotoSansTC-Regular.otf")
const FONT_BOLD: FontFile = preload("res://assets/fonts/NotoSansTC-Bold.otf")

const BG_DEEP := Color(0.03, 0.04, 0.08, 0.94)
const BG_PANEL := Color(0.05, 0.07, 0.13, 0.88)
const BG_CARD := Color(0.08, 0.11, 0.19, 0.92)
const BG_CARD_ALT := Color(0.11, 0.13, 0.22, 0.92)
const BG_BAR_TRACK := Color(0.14, 0.17, 0.26, 0.92)

const ACCENT_RED := Color(0.95, 0.22, 0.24, 1.0)
const ACCENT_GOLD := Color(1.0, 0.80, 0.22, 1.0)
const ACCENT_CYAN := Color(0.22, 0.86, 1.0, 1.0)
const ACCENT_GREEN := Color(0.22, 0.90, 0.56, 1.0)
const ACCENT_ORANGE := Color(1.0, 0.54, 0.18, 1.0)

const TEXT_PRIMARY := Color(0.96, 0.97, 1.0, 1.0)
const TEXT_SECONDARY := Color(0.76, 0.82, 0.92, 1.0)
const TEXT_MUTED := Color(0.56, 0.63, 0.76, 1.0)
const BORDER_SUBTLE := Color(0.32, 0.40, 0.56, 0.55)

# Minimum 48dp touch target scaled for 1080x2400 (~2.6x density)
const MIN_TOUCH_HEIGHT_PX: int = 128
const COMPACT_TOUCH_HEIGHT_PX: int = 112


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


static func make_accent_card(accent: Color, bg: Color = BG_CARD, radius: int = 14, pad_x: int = 22, pad_y: int = 18) -> StyleBoxFlat:
	return make_panel_style(bg, accent, radius, 8, 2, 2, 2, pad_x, pad_y)


static func style_button(
	btn: Button,
	accent: Color = ACCENT_RED,
	is_primary: bool = false,
	min_height: int = MIN_TOUCH_HEIGHT_PX,
	font_size: int = 30
) -> void:
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, float(min_height))
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE

	var normal_bg := Color(accent.r * 0.88, accent.g * 0.88, accent.b * 0.88, 0.96) if is_primary else Color(0.11, 0.14, 0.23, 0.94)
	var hover_bg := accent if is_primary else Color(0.18, 0.22, 0.34, 0.96)
	var press_bg := Color(accent.r * 0.68, accent.g * 0.68, accent.b * 0.68, 1.0) if is_primary else accent
	var border_col := Color(1.0, 0.90, 0.58, 0.95) if is_primary else Color(accent.r, accent.g, accent.b, 0.72)

	btn.add_theme_stylebox_override("normal", make_panel_style(normal_bg, border_col, 14, 2, 2, 2, 4, 20, 14))
	btn.add_theme_stylebox_override("hover", make_panel_style(hover_bg, Color(1.0, 1.0, 1.0, 0.85), 14, 2, 2, 2, 4, 20, 14))
	btn.add_theme_stylebox_override("pressed", make_panel_style(press_bg, ACCENT_GOLD, 14, 2, 2, 2, 2, 20, 14))
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)


static func style_chip_button(btn: Button, active: bool, accent: Color = ACCENT_RED, font_size: int = 24) -> void:
	btn.custom_minimum_size.y = float(COMPACT_TOUCH_HEIGHT_PX)
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE
	if active:
		btn.add_theme_stylebox_override("normal", make_panel_style(accent, ACCENT_GOLD, 12, 2, 2, 2, 3, 12, 10))
		btn.add_theme_stylebox_override("hover", make_panel_style(accent, Color.WHITE, 12, 2, 2, 2, 3, 12, 10))
		btn.add_theme_stylebox_override("pressed", make_panel_style(accent, ACCENT_GOLD, 12, 2, 2, 2, 2, 12, 10))
		btn.add_theme_color_override("font_color", Color.WHITE)
	else:
		btn.add_theme_stylebox_override("normal", make_panel_style(Color(0.09, 0.12, 0.20, 0.90), BORDER_SUBTLE, 12, 2, 2, 2, 2, 12, 10))
		btn.add_theme_stylebox_override("hover", make_panel_style(Color(0.16, 0.20, 0.30, 0.95), accent, 12, 2, 2, 2, 2, 12, 10))
		btn.add_theme_stylebox_override("pressed", make_panel_style(accent, ACCENT_GOLD, 12, 2, 2, 2, 2, 12, 10))
		btn.add_theme_color_override("font_color", TEXT_SECONDARY)


static func style_progress_bar(bar: ProgressBar, fill_color: Color, height_px: int = 12, radius: int = 6) -> void:
	bar.show_percentage = false
	bar.custom_minimum_size.y = float(height_px)
	var bg := StyleBoxFlat.new()
	bg.bg_color = BG_BAR_TRACK
	bg.corner_radius_top_left = radius
	bg.corner_radius_top_right = radius
	bg.corner_radius_bottom_right = radius
	bg.corner_radius_bottom_left = radius
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.corner_radius_top_left = radius
	fill.corner_radius_top_right = radius
	fill.corner_radius_bottom_right = radius
	fill.corner_radius_bottom_left = radius
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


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


static func make_badge(text: String, color: Color, bg_alpha: float = 0.24, font_size: int = 21) -> PanelContainer:
	var pc := PanelContainer.new()
	var bg := Color(color.r, color.g, color.b, bg_alpha)
	pc.add_theme_stylebox_override("panel", make_panel_style(bg, color, 8, 2, 2, 2, 2, 12, 4))
	var lbl := make_label(text, font_size, Color(minf(color.r + 0.25, 1.0), minf(color.g + 0.25, 1.0), minf(color.b + 0.25, 1.0), 1.0), true, HORIZONTAL_ALIGNMENT_CENTER)
	pc.add_child(lbl)
	return pc


static func make_divider(color: Color = ACCENT_RED, height_px: int = 3) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.custom_minimum_size = Vector2(0, float(height_px))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
