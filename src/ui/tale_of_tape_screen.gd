class_name TaleOfTapeScreen
extends Control

## Portrait-friendly Pre-Race Tale of the Tape (雙方車輛與跑法介紹)
## Clean 2-column identity cards + mirrored stat bars + tactical note + thumb-zone Start CTA.

signal start_spectate_pressed
signal back_pressed

const AUTO_START_SEC: float = 8.0

var _lbl_sub: Label
var _lbl_tactic: Label
var _map: RoadMap
var _cards: Array[Dictionary] = []
var _btn_start: Button
var _stat_rows: Array[Dictionary] = []

var _auto_timer: float = AUTO_START_SEC
var _drivers: Array[DriverProfile] = []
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
	bg.color = Color(TougeUIStyle.INK, 0.95)
	add_child(bg)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 40
	safe.min_side_px = 24
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	safe.add_child(vb)

	var title := TougeUIStyle.make_title("", 58, TougeUIStyle.PAPER, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	TougeUIStyle.fit(title, LocaleManager.tr_key("TAPE_TITLE"), 58, 1000.0)
	vb.add_child(title)

	var id_row := HBoxContainer.new()
	id_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	id_row.size_flags_stretch_ratio = 1.15
	id_row.add_theme_constant_override("separation", -34)
	vb.add_child(id_row)
	for slot in range(2):
		_cards.append(_build_driver_card(id_row, slot))

	var stats_card := MangaPanel.make(TougeUIStyle.PAPER, TougeUIStyle.INK, 0.0)
	stats_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_card.dots = Color(0.45, 0.40, 0.34, 0.45)
	stats_card.pad = Vector4(30.0, 20.0, 30.0, 20.0)
	vb.add_child(stats_card)
	var svb := VBoxContainer.new()
	svb.alignment = BoxContainer.ALIGNMENT_CENTER
	svb.add_theme_constant_override("separation", 30)
	stats_card.add_child(svb)
	for sk: String in ["TAPE_STAT_POWER", "TAPE_STAT_AGILITY", "TAPE_STAT_GRIP", "TAPE_STAT_TIRES", "TAPE_STAT_FOCUS"]:
		svb.add_child(_build_stat_row(LocaleManager.tr_key(sk)))

	# The road they race on, and what decides it.
	var road_card := MangaPanel.make(Color(0.075, 0.085, 0.16), TougeUIStyle.PAPER, 5.0)
	road_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	road_card.size_flags_stretch_ratio = 0.72
	road_card.dots = Color(0.20, 0.28, 0.55, 0.6)
	road_card.pad = Vector4(26.0, 18.0, 26.0, 20.0)
	vb.add_child(road_card)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	road_card.add_child(rvb)
	_lbl_sub = TougeUIStyle.make_title("", 36, TougeUIStyle.YELLOW)
	rvb.add_child(_lbl_sub)
	_map = RoadMap.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.thick = 6.0
	rvb.add_child(_map)
	_lbl_tactic = TougeUIStyle.make_label("", 27, TougeUIStyle.PAPER, true)
	_lbl_tactic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rvb.add_child(_lbl_tactic)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 26)
	vb.add_child(btn_row)
	var btn_back := Button.new()
	btn_back.text = LocaleManager.tr_key("TAPE_BACK")
	btn_back.custom_minimum_size = Vector2(290, 144)
	TougeUIStyle.style_slab_button(btn_back, false, 144, 34)
	btn_back.pressed.connect(func():
		_active = false
		back_pressed.emit()
	)
	btn_row.add_child(btn_back)
	_btn_start = Button.new()
	_btn_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(_btn_start, true, 144, 48)
	_btn_start.pressed.connect(func():
		_active = false
		start_spectate_pressed.emit()
	)
	btn_row.add_child(_btn_start)


func _build_driver_card(row: HBoxContainer, slot: int) -> Dictionary:
	var left := slot == 0
	var panel := MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 6.0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.lean = Vector2(0.0, 74.0) if left else Vector2(74.0, 0.0)
	panel.dots = Color(0.0, 0.0, 0.0, 0.55)
	panel.pad = Vector4(24.0, 16.0, 24.0, 18.0)
	panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.22), true, 1.0, 0.0, 120.0))
	row.add_child(panel)
	var bust := DriverPortrait.make(8.0)
	panel.add_art(bust)
	bust.stand(600.0, 0.5, 10.0 if left else -10.0, 74.0)
	var car := CarPortrait.make(48.0 if left else -48.0, Vector2i(760, 480), 6.0)
	panel.add_art(car)
	car.offset_top = 430.0
	car.offset_bottom = -110.0
	car.offset_left = -20.0
	car.offset_right = 20.0
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var who := TougeUIStyle.make_title("", 60, TougeUIStyle.PAPER, 9, TougeUIStyle.INK, align)
	box.add_child(who)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 230.0
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var ride := TougeUIStyle.make_title("", 38, TougeUIStyle.YELLOW, 7, TougeUIStyle.INK, align)
	box.add_child(ride)
	var style := TougeUIStyle.make_title("", 27, TougeUIStyle.PAPER, 6, TougeUIStyle.INK, align)
	box.add_child(style)
	var moves := TougeUIStyle.make_label("", 24, TougeUIStyle.PAPER, true, align)
	moves.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	moves.add_theme_constant_override("outline_size", 10)
	moves.add_theme_color_override("font_outline_color", TougeUIStyle.INK)
	box.add_child(moves)
	var advise := Button.new()
	advise.pressed.connect(func() -> void: _on_advise(slot))
	box.add_child(advise)
	return {"advise": advise, "panel": panel, "car": car, "bust": bust, "name": who, "ride": ride, "style": style, "moves": moves}


## Whose strategist: tapped again, nobody's. Then there is time to read the rest
func _on_advise(slot: int) -> void:
	var id := _drivers[slot].driver_id
	WorldSim.set_advised(&"" if WorldSim.advised_id == id else id)
	_auto_timer = AUTO_START_SEC
	_show_advised()


func _show_advised() -> void:
	for slot in range(2):
		var button: Button = _cards[slot]["advise"]
		var id := _drivers[slot].driver_id
		var ours := WorldSim.advised_id == id
		button.visible = not (_drivers[0].is_master or _drivers[1].is_master)
		button.text = LocaleManager.tr_key("ADVISE_ON" if ours else "ADVISE_OFF")
		TougeUIStyle.style_slab_button(button, ours, 100, 32, TougeUIStyle.YELLOW)


func _build_stat_row(title: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var parts := {}
	for slot in range(2):
		var value := TougeUIStyle.make_title("0", 44, TougeUIStyle.INK, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_RIGHT if slot == 0 else HORIZONTAL_ALIGNMENT_LEFT)
		value.custom_minimum_size = Vector2(78, 0)
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 100.0
		if slot == 0:
			bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN
		parts["value_%d" % slot] = value
		parts["bar_%d" % slot] = bar
	var middle := TougeUIStyle.make_title("", 27, TougeUIStyle.INK, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	middle.custom_minimum_size = Vector2(156, 0)
	TougeUIStyle.fit(middle, title, 27, 156.0)
	for part: Control in [parts["value_0"], parts["bar_0"], middle, parts["bar_1"], parts["value_1"]]:
		row.add_child(part)
	_stat_rows.append(parts)
	return row


func _compute_stats(d: DriverProfile, v: VehicleSpec) -> Array[float]:
	if d.is_master:
		return [99.0, 99.0, 99.0, 99.0, 99.0]
	var pwr := clampf(v.power_ps / v.mass_kg * 300.0 + 15.0, 35.0, 99.0)
	var agi := clampf((1550.0 - v.mass_kg) / 550.0 * 48.0 + 48.0, 35.0, 99.0)
	var grp := clampf((v.circle_g - 0.80) / 0.07 * 50.0 + 45.0, 35.0, 99.0)
	var lasts := clampf((v.tires_last - 0.85) / 0.10 * 50.0 + 45.0, 35.0, 99.0)
	var foc := clampf((d.focus * 0.55 + d.composure_under_pressure * 0.45) * 100.0, 40.0, 99.0)
	return [pwr, agi, grp, lasts, foc]


func show_tape(da: DriverProfile, db: DriverProfile, rule: RaceRule, auto_countdown: bool = true) -> void:
	var va := WorldSim.get_vehicle_by_id(da.default_vehicle_id)
	var vb := WorldSim.get_vehicle_by_id(db.default_vehicle_id)
	var trk := LocaleManager.tr_key(WorldSim.track_data.name_key) if WorldSim.track_data != null else ""

	TougeUIStyle.fit(_lbl_sub, "%s · %s · %s" % [trk, LocaleManager.tr_key(rule.get_direction_key()), LocaleManager.tr_key(rule.name_key)], 36, 950.0)
	_map.show_track(WorldSim.track_data)
	for slot in range(2):
		var driver := da if slot == 0 else db
		var spec := va if slot == 0 else vb
		var card := _cards[slot]
		(card["panel"] as MangaPanel).recolor(driver.get_page_color(), TougeUIStyle.PAPER)
		(card["car"] as CarPortrait).show_car(spec)
		(card["bust"] as DriverPortrait).show_driver(driver)
		TougeUIStyle.fit(card["name"], LocaleManager.tr_key(driver.name_key), 60, 400.0)
		if spec != null:
			TougeUIStyle.fit(card["ride"], "%s %s" % [spec.chassis_code, LocaleManager.tr_key(spec.get_drivetrain_key())], 38, 430.0)
		TougeUIStyle.fit(card["style"], "%s：%s" % [LocaleManager.tr_key("TAPE_STYLE_LABEL"), LocaleManager.tr_key(driver.style_key)], 27, 430.0)
		(card["moves"] as Label).text = LocaleManager.tr_key("SIG_%s" % String(driver.driver_id).to_upper())

	if va != null and vb != null:
		var stats := [_compute_stats(da, va), _compute_stats(db, vb)]
		for i in range(_stat_rows.size()):
			for slot in range(2):
				var bar: ProgressBar = _stat_rows[i]["bar_%d" % slot]
				var ahead: bool = stats[slot][i] >= stats[1 - slot][i]
				bar.value = stats[slot][i]
				TougeUIStyle.style_slab_bar(bar, (da if slot == 0 else db).get_page_color() if ahead else Color(0.50, 0.47, 0.43), 30)
				(bar.get_theme_stylebox("background") as StyleBoxFlat).bg_color = Color(TougeUIStyle.INK, 0.16)
				(_stat_rows[i]["value_%d" % slot] as Label).text = "%d" % int(roundf(stats[slot][i]))

	var tac_key := "TAPE_TACTIC_UH" if rule.direction == RaceRule.Direction.UPHILL and WorldSim.track_data.supports_downhill else WorldSim.track_data.tactic_key
	_lbl_tactic.text = LocaleManager.tr_key(tac_key)

	_drivers = [da, db]
	_show_advised()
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
