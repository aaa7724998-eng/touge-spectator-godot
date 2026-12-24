class_name VSCutInScreen
extends Control

## Dramatic vertical Initial D manga-panel VS Cut-In screen (直屏對戰過場與挑釁台詞)
## Top challenger vs Bottom defender split with central VS emblem, rivalry context,
## rule summary, auto-advance bar, and thumb-accessible skip/continue CTA.

signal proceed_pressed

const AUTO_ADVANCE_SEC: float = 4.6

var _lbl_reason: Label
var _lbl_track_rule: Label
var _lbl_top_nick: Label
var _lbl_top_name: Label
var _lbl_top_car: Label
var _lbl_top_quote: Label
var _lbl_top_style: Label
var _lbl_bot_nick: Label
var _lbl_bot_name: Label
var _lbl_bot_car: Label
var _lbl_bot_quote: Label
var _lbl_bot_style: Label
var _lbl_tension: Label
var _lbl_auto: Label
var _bar_auto: ProgressBar
var _top_card: PanelContainer
var _bot_card: PanelContainer

var _auto_timer: float = AUTO_ADVANCE_SEC
var _active: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.07, 0.90)
	add_child(bg)

	# Bold manga-panel diagonal stripe accent behind the VS emblem
	var slash := ColorRect.new()
	slash.anchor_left = -0.15
	slash.anchor_right = 1.15
	slash.anchor_top = 0.435
	slash.anchor_bottom = 0.505
	slash.pivot_offset = Vector2(540, 80)
	slash.rotation_degrees = -5.5
	slash.color = Color(0.92, 0.16, 0.20, 0.92)
	add_child(slash)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 48
	safe.min_side_px = 32
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	safe.add_child(vb)

	# --- CONTEXT HEADER ---
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(Color(0.06, 0.08, 0.15, 0.94), TougeUIStyle.ACCENT_GOLD, 14, 3, 3, 3, 3, 24, 16))
	vb.add_child(top_bar)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	top_bar.add_child(tvb)
	_lbl_reason = TougeUIStyle.make_label("", 32, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_CENTER)
	tvb.add_child(_lbl_reason)
	_lbl_track_rule = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_CENTER)
	tvb.add_child(_lbl_track_rule)

	# --- TOP PANEL (CHALLENGER) ---
	_top_card = PanelContainer.new()
	_top_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_top_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_RED, Color(0.08, 0.10, 0.18, 0.94), 20, 30, 28))
	vb.add_child(_top_card)

	var c1 := VBoxContainer.new()
	c1.alignment = BoxContainer.ALIGNMENT_CENTER
	c1.add_theme_constant_override("separation", 14)
	_top_card.add_child(c1)
	c1.add_child(TougeUIStyle.make_badge(LocaleManager.tr_key("VS_CHALLENGER"), TougeUIStyle.ACCENT_RED, 0.32, 24))
	_lbl_top_nick = TougeUIStyle.make_label("", 27, TougeUIStyle.TEXT_SECONDARY, true)
	c1.add_child(_lbl_top_nick)
	_lbl_top_name = TougeUIStyle.make_label("", 50, TougeUIStyle.TEXT_PRIMARY, true)
	c1.add_child(_lbl_top_name)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 16)
	c1.add_child(r1)
	_lbl_top_car = TougeUIStyle.make_label("", 28, TougeUIStyle.ACCENT_CYAN, true)
	r1.add_child(_lbl_top_car)
	_lbl_top_style = TougeUIStyle.make_label("", 26, TougeUIStyle.ACCENT_GOLD, true)
	r1.add_child(_lbl_top_style)
	c1.add_child(TougeUIStyle.make_divider(TougeUIStyle.ACCENT_RED, 4))
	_lbl_top_quote = TougeUIStyle.make_label("", 32, TougeUIStyle.TEXT_PRIMARY, true)
	_lbl_top_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c1.add_child(_lbl_top_quote)

	# --- CENTRAL VS EMBLEM ---
	var vs_box := VBoxContainer.new()
	vs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_box.add_theme_constant_override("separation", 4)
	vb.add_child(vs_box)
	var vs_lbl := TougeUIStyle.make_label("VS", 92, Color(1.0, 0.94, 0.72), true, HORIZONTAL_ALIGNMENT_CENTER)
	vs_lbl.add_theme_constant_override("outline_size", 10)
	vs_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02, 1.0))
	vs_box.add_child(vs_lbl)
	_lbl_tension = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_CENTER)
	vs_box.add_child(_lbl_tension)

	# --- BOTTOM PANEL (DEFENDER) ---
	_bot_card = PanelContainer.new()
	_bot_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bot_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_CYAN, Color(0.06, 0.11, 0.19, 0.94), 20, 30, 28))
	vb.add_child(_bot_card)

	var c2 := VBoxContainer.new()
	c2.alignment = BoxContainer.ALIGNMENT_CENTER
	c2.add_theme_constant_override("separation", 14)
	_bot_card.add_child(c2)
	c2.add_child(TougeUIStyle.make_badge(LocaleManager.tr_key("VS_DEFENDER"), TougeUIStyle.ACCENT_CYAN, 0.30, 24))
	_lbl_bot_nick = TougeUIStyle.make_label("", 27, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_RIGHT)
	c2.add_child(_lbl_bot_nick)
	_lbl_bot_name = TougeUIStyle.make_label("", 50, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_RIGHT)
	c2.add_child(_lbl_bot_name)
	var r2 := HBoxContainer.new()
	r2.alignment = BoxContainer.ALIGNMENT_END
	r2.add_theme_constant_override("separation", 16)
	c2.add_child(r2)
	_lbl_bot_style = TougeUIStyle.make_label("", 26, TougeUIStyle.ACCENT_GOLD, true)
	r2.add_child(_lbl_bot_style)
	_lbl_bot_car = TougeUIStyle.make_label("", 28, TougeUIStyle.ACCENT_CYAN, true)
	r2.add_child(_lbl_bot_car)
	c2.add_child(TougeUIStyle.make_divider(TougeUIStyle.ACCENT_CYAN, 4))
	_lbl_bot_quote = TougeUIStyle.make_label("", 32, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_lbl_bot_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c2.add_child(_lbl_bot_quote)

	# --- AUTO-ADVANCE & THUMB-ZONE CTA ---
	var foot_vb := VBoxContainer.new()
	foot_vb.add_theme_constant_override("separation", 12)
	vb.add_child(foot_vb)
	_lbl_auto = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
	foot_vb.add_child(_lbl_auto)
	_bar_auto = ProgressBar.new()
	_bar_auto.min_value = 0.0
	_bar_auto.max_value = 100.0
	TougeUIStyle.style_progress_bar(_bar_auto, TougeUIStyle.ACCENT_GOLD, 12, 6)
	foot_vb.add_child(_bar_auto)

	var btn_next := Button.new()
	btn_next.text = LocaleManager.tr_key("VS_NEXT_TAPE")
	TougeUIStyle.style_button(btn_next, TougeUIStyle.ACCENT_RED, true, 144, 34)
	btn_next.pressed.connect(func():
		if _active:
			_active = false
			proceed_pressed.emit()
	)
	foot_vb.add_child(btn_next)


func show_matchup(da: DriverProfile, db: DriverProfile, rule: RaceRule, reason_key: String) -> void:
	var va := WorldSim.get_vehicle_by_id(da.default_vehicle_id)
	var vb := WorldSim.get_vehicle_by_id(db.default_vehicle_id)
	var trk_name := LocaleManager.tr_key(WorldSim.track_data.name_key) if WorldSim.track_data != null else ""

	_top_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(da.accent_color, Color(0.08, 0.10, 0.18, 0.94), 20, 30, 28))
	_bot_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(db.accent_color, Color(0.06, 0.11, 0.19, 0.94), 20, 30, 28))

	_lbl_reason.text = "⚡ %s" % LocaleManager.tr_key(reason_key)
	_lbl_track_rule.text = "%s · %s · %s" % [trk_name, LocaleManager.tr_key(rule.get_direction_key()), LocaleManager.tr_key(rule.name_key)]

	_lbl_top_nick.text = _format_identity(da)
	_lbl_top_name.text = LocaleManager.tr_key(da.name_key)
	_lbl_top_car.text = LocaleManager.tr_key(va.display_name_key) if va != null else ""
	_lbl_top_style.text = "[%s]" % LocaleManager.tr_key(da.get_style_key())
	_lbl_top_quote.text = "「%s」" % LocaleManager.tr_key("QUOTE_%s_ATK" % String(da.driver_id).to_upper())

	_lbl_bot_nick.text = _format_identity(db)
	_lbl_bot_name.text = LocaleManager.tr_key(db.name_key)
	_lbl_bot_car.text = LocaleManager.tr_key(vb.display_name_key) if vb != null else ""
	_lbl_bot_style.text = "[%s]" % LocaleManager.tr_key(db.get_style_key())
	_lbl_bot_quote.text = "「%s」" % LocaleManager.tr_key("QUOTE_%s_DEF" % String(db.driver_id).to_upper())

	var tension := int(roundf(WorldSim.get_rivalry(da.driver_id, db.driver_id) * 100.0))
	_lbl_tension.text = "%s  %d%%  ·  %s" % [LocaleManager.tr_key("HUB_TENSION_LABEL"), tension, WorldSim.format_head_to_head(da.driver_id, db.driver_id)]

	_auto_timer = AUTO_ADVANCE_SEC
	_active = true
	visible = true


func _format_identity(d: DriverProfile) -> String:
	return "%s · %s" % [LocaleManager.tr_key(d.team_key), LocaleManager.tr_key(d.nickname_key)]


func hide_screen() -> void:
	_active = false
	visible = false


func _process(delta: float) -> void:
	if not _active:
		return
	var safe_scale := maxf(Engine.time_scale, 0.05)
	_auto_timer -= minf(delta / safe_scale, 0.1)
	_bar_auto.value = clampf((1.0 - _auto_timer / AUTO_ADVANCE_SEC) * 100.0, 0.0, 100.0)
	_lbl_auto.text = LocaleManager.tr_key("VS_AUTO_NEXT_FMT") % maxi(0, int(ceilf(_auto_timer)))
	if _auto_timer <= 0.0:
		_active = false
		proceed_pressed.emit()
