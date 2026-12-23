class_name RaceSetupMenu
extends PanelContainer

signal race_requested(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)

var _opt_driver_a: OptionButton
var _opt_driver_b: OptionButton
var _opt_rule: OptionButton
var _opt_fps: OptionButton
var _fps_values: Array[int] = [60, 90, 120]


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(540, 0)
	_build_ui()


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var title := Label.new()
	title.text = LocaleManager.tr_key("SETUP_TITLE")
	title.add_theme_font_size_override("font_size", 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	_opt_driver_a = _add_row(vb, LocaleManager.tr_key("SETUP_CHALLENGER_A"))
	_opt_driver_b = _add_row(vb, LocaleManager.tr_key("SETUP_CHALLENGER_B"))
	_opt_rule = _add_row(vb, LocaleManager.tr_key("SETUP_RULE"))
	_opt_fps = _add_row(vb, LocaleManager.tr_key("SETUP_FPS_CAP"))

	for d in WorldSim.drivers:
		var v := WorldSim.get_vehicle_by_id(d.default_vehicle_id)
		var label := "%s · %s" % [LocaleManager.tr_key(d.name_key), v.chassis_code if v != null else ""]
		_opt_driver_a.add_item(label)
		_opt_driver_b.add_item(label)
	if WorldSim.drivers.size() >= 2:
		_opt_driver_a.select(0)
		_opt_driver_b.select(1)

	for r in WorldSim.rules:
		_opt_rule.add_item("%s (%s)" % [LocaleManager.tr_key(r.name_key), LocaleManager.tr_key(r.get_direction_key())])
	if not WorldSim.rules.is_empty():
		_opt_rule.select(0)

	for fps in _fps_values:
		_opt_fps.add_item("%d FPS" % fps)
	_opt_fps.select(0)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)

	var btn_start := Button.new()
	btn_start.text = LocaleManager.tr_key("BTN_START_RACE")
	btn_start.custom_minimum_size = Vector2(150, 40)
	btn_start.pressed.connect(_on_start_pressed)
	btn_row.add_child(btn_start)

	var btn_close := Button.new()
	btn_close.text = LocaleManager.tr_key("BTN_CLOSE")
	btn_close.custom_minimum_size = Vector2(110, 40)
	btn_close.pressed.connect(func(): visible = false)
	btn_row.add_child(btn_close)


func _add_row(parent: VBoxContainer, label_text: String) -> OptionButton:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	parent.add_child(hb)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(205, 0)
	hb.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(opt)
	return opt


func _on_start_pressed() -> void:
	var ia := _opt_driver_a.selected
	var ib := _opt_driver_b.selected
	if ia == ib and WorldSim.drivers.size() >= 2:
		ib = (ia + 1) % WorldSim.drivers.size()
	var da := WorldSim.drivers[clampi(ia, 0, WorldSim.drivers.size() - 1)]
	var db := WorldSim.drivers[clampi(ib, 0, WorldSim.drivers.size() - 1)]
	var r := WorldSim.rules[clampi(_opt_rule.selected, 0, WorldSim.rules.size() - 1)]
	ThermalGovernor.set_preferred_fps_cap(_fps_values[clampi(_opt_fps.selected, 0, _fps_values.size() - 1)])
	visible = false
	race_requested.emit(da, db, r)
