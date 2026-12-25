class_name TaleOfTapeScreen
extends Control

## Portrait-friendly Pre-Race Tale of the Tape (雙方車輛與跑法介紹)
## Clean 2-column identity cards + mirrored stat bars + tactical note + thumb-zone Start CTA.

signal start_spectate_pressed
signal back_pressed

const AUTO_START_SEC: float = 8.0

var _lbl_sub: Label
var _lbl_name_a: Label
var _lbl_name_b: Label
var _lbl_car_a: Label
var _lbl_car_b: Label
var _lbl_dt_a: Label
var _lbl_dt_b: Label
var _lbl_style_a: Label
var _lbl_style_b: Label
var _lbl_sig_a: Label
var _lbl_sig_b: Label
var _lbl_tactic: Label
var _btn_start: Button
var _stat_rows: Array[Dictionary] = []

var _auto_timer: float = AUTO_START_SEC
var _auto_enabled: bool = true
var _active: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.025, 0.035, 0.075, 0.90)
	add_child(bg)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 48
	safe.min_side_px = 32
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	safe.add_child(vb)

	# Header
	vb.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("TAPE_TITLE"), 40, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_CENTER))
	_lbl_sub = TougeUIStyle.make_label("", 24, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_lbl_sub)
	vb.add_child(TougeUIStyle.make_divider(TougeUIStyle.ACCENT_RED, 4))

	# 2-column driver & vehicle cards
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 18)
	vb.add_child(id_row)

	var card_a := _build_driver_card(TougeUIStyle.ACCENT_RED, true)
	id_row.add_child(card_a["root"])
	_lbl_name_a = card_a["name"]
	_lbl_car_a = card_a["car"]
	_lbl_dt_a = card_a["dt"]
	_lbl_style_a = card_a["style"]
	_lbl_sig_a = card_a["sig"]

	var card_b := _build_driver_card(TougeUIStyle.ACCENT_CYAN, false)
	id_row.add_child(card_b["root"])
	_lbl_name_b = card_b["name"]
	_lbl_car_b = card_b["car"]
	_lbl_dt_b = card_b["dt"]
	_lbl_style_b = card_b["style"]
	_lbl_sig_b = card_b["sig"]

	# Visual stat bars card
	var stats_card := PanelContainer.new()
	stats_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_card.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(TougeUIStyle.BG_CARD, TougeUIStyle.BORDER_SUBTLE, 18, 2, 2, 2, 2, 24, 22))
	vb.add_child(stats_card)

	var svb := VBoxContainer.new()
	svb.alignment = BoxContainer.ALIGNMENT_CENTER
	svb.add_theme_constant_override("separation", 24)
	stats_card.add_child(svb)

	var stat_keys := ["TAPE_STAT_POWER", "TAPE_STAT_AGILITY", "TAPE_STAT_GRIP", "TAPE_STAT_BRAKE", "TAPE_STAT_FOCUS"]
	for sk in stat_keys:
		svb.add_child(_build_stat_row(LocaleManager.tr_key(sk)))

	# Tactical note
	var tac_card := PanelContainer.new()
	tac_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_GOLD, Color(0.08, 0.09, 0.14, 0.94), 14, 22, 16))
	vb.add_child(tac_card)
	_lbl_tactic = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_SECONDARY, false)
	_lbl_tactic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tac_card.add_child(_lbl_tactic)

	# Thumb-zone CTAs
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 18)
	vb.add_child(btn_row)

	var btn_back := Button.new()
	btn_back.text = LocaleManager.tr_key("TAPE_BACK")
	btn_back.custom_minimum_size = Vector2(260, 144)
	TougeUIStyle.style_button(btn_back, TougeUIStyle.BORDER_SUBTLE, false, 144, 28)
	btn_back.pressed.connect(func():
		_active = false
		back_pressed.emit()
	)
	btn_row.add_child(btn_back)

	_btn_start = Button.new()
	_btn_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_start.custom_minimum_size = Vector2(0, 144)
	TougeUIStyle.style_button(_btn_start, TougeUIStyle.ACCENT_RED, true, 144, 34)
	_btn_start.pressed.connect(func():
		_active = false
		start_spectate_pressed.emit()
	)
	btn_row.add_child(_btn_start)


func _build_driver_card(accent: Color, is_left: bool) -> Dictionary:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(accent, TougeUIStyle.BG_CARD, 16, 20, 18))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pc.add_child(box)

	var align := HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	var name_l := TougeUIStyle.make_label("", 32, TougeUIStyle.TEXT_PRIMARY, true, align)
	box.add_child(name_l)
	var car_l := TougeUIStyle.make_label("", 24, accent, true, align)
	car_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(car_l)
	var dt_l := TougeUIStyle.make_label("", 22, TougeUIStyle.ACCENT_GOLD, true, align)
	box.add_child(dt_l)
	var st_l := TougeUIStyle.make_label("", 22, TougeUIStyle.TEXT_SECONDARY, true, align)
	box.add_child(st_l)
	box.add_child(TougeUIStyle.make_divider(accent, 2))
	var sig_l := TougeUIStyle.make_label("", 20, TougeUIStyle.TEXT_MUTED, false, align)
	sig_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sig_l)

	return {
		"root": pc,
		"name": name_l,
		"car": car_l,
		"dt": dt_l,
		"style": st_l,
		"sig": sig_l,
	}


func _build_stat_row(title: String) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(TougeUIStyle.make_label(title, 24, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_CENTER))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	vb.add_child(row)

	var val_a := TougeUIStyle.make_label("0", 24, TougeUIStyle.ACCENT_RED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	val_a.custom_minimum_size = Vector2(56, 0)
	row.add_child(val_a)

	var bar_a := ProgressBar.new()
	bar_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_a.max_value = 100.0
	bar_a.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	TougeUIStyle.style_progress_bar(bar_a, TougeUIStyle.ACCENT_RED, 20, 8)
	row.add_child(bar_a)

	var bar_b := ProgressBar.new()
	bar_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_b.max_value = 100.0
	TougeUIStyle.style_progress_bar(bar_b, TougeUIStyle.ACCENT_CYAN, 20, 8)
	row.add_child(bar_b)

	var val_b := TougeUIStyle.make_label("0", 24, TougeUIStyle.ACCENT_CYAN, true, HORIZONTAL_ALIGNMENT_LEFT)
	val_b.custom_minimum_size = Vector2(56, 0)
	row.add_child(val_b)

	_stat_rows.append({"val_a": val_a, "val_b": val_b, "bar_a": bar_a, "bar_b": bar_b})
	return vb


## Who rebuilds the car for the road gets a line saying how.
func _describe_setup(driver: DriverProfile, car: VehicleSpec, rule: RaceRule) -> String:
	if car == null or car.setups.is_empty():
		return ""
	var parts: PackedStringArray = []
	for part: String in car.get_parts(WorldSim.track_data.track_id, rule.direction):
		parts.append(LocaleManager.tr_key("PART_" + part))
	if parts.is_empty():
		parts.append(LocaleManager.tr_key("PART_NONE"))
	return "\n%s %s：%s" % [LocaleManager.tr_key(driver.name_key), LocaleManager.tr_key("TAPE_SETUP_LABEL"), " + ".join(parts)]


func _compute_stats(d: DriverProfile, v: VehicleSpec) -> Array[float]:
	var boost := v.turbo_max_boost_mult if v.has_turbo else 1.0
	var pwr := clampf((v.peak_torque_nm * boost / maxf(v.mass_kg, 500.0)) * 215.0, 35.0, 99.0)
	var agi := clampf((1550.0 - v.mass_kg) / 700.0 * 48.0 + 48.0, 35.0, 99.0)
	var grp := clampf((v.get_corner_limit(0.0, false) - 0.95) * 250.0 + 45.0, 35.0, 99.0)
	var brk := clampf((v.max_brake_force_n / maxf(v.mass_kg, 500.0)) * 3.8 + v.brake_heat_kj_per_k / maxf(v.mass_kg, 500.0) * 5000.0, 35.0, 99.0)
	var foc := clampf((d.focus * 0.55 + d.composure_under_pressure * 0.45) * 100.0, 40.0, 99.0)
	return [pwr, agi, grp, brk, foc]


func show_tape(da: DriverProfile, db: DriverProfile, rule: RaceRule, auto_countdown: bool = true) -> void:
	var va := WorldSim.get_vehicle_by_id(da.default_vehicle_id)
	var vb := WorldSim.get_vehicle_by_id(db.default_vehicle_id)
	var setup_notes := _describe_setup(da, va, rule) + _describe_setup(db, vb, rule)
	var trk := LocaleManager.tr_key(WorldSim.track_data.name_key) if WorldSim.track_data != null else ""

	_lbl_sub.text = "%s · %s · %s" % [trk, LocaleManager.tr_key(rule.get_direction_key()), LocaleManager.tr_key(rule.name_key)]
	_lbl_name_a.text = LocaleManager.tr_key(da.name_key)
	_lbl_name_b.text = LocaleManager.tr_key(db.name_key)
	_lbl_car_a.text = va.chassis_code if va != null else ""
	_lbl_car_b.text = vb.chassis_code if vb != null else ""
	_lbl_dt_a.text = LocaleManager.tr_key(va.get_drivetrain_key()) if va != null else ""
	_lbl_dt_b.text = LocaleManager.tr_key(vb.get_drivetrain_key()) if vb != null else ""
	_lbl_style_a.text = "%s：%s" % [LocaleManager.tr_key("TAPE_STYLE_LABEL"), LocaleManager.tr_key(da.get_style_key())]
	_lbl_style_b.text = "%s：%s" % [LocaleManager.tr_key("TAPE_STYLE_LABEL"), LocaleManager.tr_key(db.get_style_key())]
	_lbl_sig_a.text = LocaleManager.tr_key("SIG_%s" % String(da.driver_id).to_upper())
	_lbl_sig_b.text = LocaleManager.tr_key("SIG_%s" % String(db.driver_id).to_upper())

	if va != null and vb != null:
		var sa := _compute_stats(da, va)
		var sb := _compute_stats(db, vb)
		for i in range(_stat_rows.size()):
			var row := _stat_rows[i]
			(row["bar_a"] as ProgressBar).value = sa[i]
			(row["bar_b"] as ProgressBar).value = sb[i]
			(row["val_a"] as Label).text = "%d" % int(roundf(sa[i]))
			(row["val_b"] as Label).text = "%d" % int(roundf(sb[i]))

	var tac_key := "TAPE_TACTIC_UH" if rule.direction == RaceRule.Direction.UPHILL and WorldSim.track_data.supports_downhill else WorldSim.track_data.tactic_key
	_lbl_tactic.text = LocaleManager.tr_key(tac_key) + setup_notes

	_auto_enabled = auto_countdown
	_auto_timer = AUTO_START_SEC
	_btn_start.text = LocaleManager.tr_key("BTN_START_RACE")
	_active = true
	visible = true


func hide_screen() -> void:
	_active = false
	visible = false


func _process(delta: float) -> void:
	if not _active or not _auto_enabled:
		return
	var safe_scale := maxf(Engine.time_scale, 0.05)
	_auto_timer -= minf(delta / safe_scale, 0.1)
	_btn_start.text = LocaleManager.tr_key("TAPE_AUTO_START_FMT") % maxi(0, int(ceilf(_auto_timer)))
	if _auto_timer <= 0.0:
		_active = false
		start_spectate_pressed.emit()
