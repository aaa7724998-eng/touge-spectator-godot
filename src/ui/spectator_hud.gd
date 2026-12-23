class_name SpectatorHUD
extends CanvasLayer

signal rematch_pressed
signal custom_race_requested(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)

var rule_controller: RaceRuleController = null
var broadcast_director: BroadcastDirector = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var brain_a: AIDriverBrain = null
var brain_b: AIDriverBrain = null

var _lbl_driver_a: Label
var _lbl_driver_b: Label
var _lbl_gap: Label
var _lbl_round_dir: Label
var _progress_bar: ProgressBar

var _lbl_speed: Label
var _lbl_gear: Label
var _bar_rpm: ProgressBar
var _lbl_style: Label
var _lbl_focus_name: Label
var _bar_tire: ProgressBar
var _bar_brake: ProgressBar
var _lbl_slip: Label
var _lbl_lights: Label
var _lbl_fps_thermal: Label
var _lbl_slowmo: Label
var _lbl_callout: Label
var _callout_timer: float = 0.0

var _finish_panel: PanelContainer
var _lbl_finish_title: Label
var _lbl_finish_sub: Label

var _setup_menu: RaceSetupMenu
var _rivalry_modal: RivalryAlertModal
var _cam_buttons: Array[Button] = []


func _ready() -> void:
	_build_hud()
	EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	EventBus.thermal_warning.connect(_on_thermal_warning)
	EventBus.slowmo_state_changed.connect(_on_slowmo_changed)
	EventBus.race_finished.connect(_on_race_finished)
	EventBus.round_started.connect(func(_r, _ot, _ls): _finish_panel.visible = false)


func bind_race(
	p_rules: RaceRuleController,
	p_cam: BroadcastDirector,
	va: TougeVehicle,
	vb: TougeVehicle,
	ba: AIDriverBrain,
	bb: AIDriverBrain
) -> void:
	rule_controller = p_rules
	broadcast_director = p_cam
	vehicle_a = va
	vehicle_b = vb
	brain_a = ba
	brain_b = bb
	_finish_panel.visible = false


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP BATTLE BAR ---
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 18
	top_panel.offset_top = 12
	top_panel.offset_right = -18
	top_panel.offset_bottom = 86
	root.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_vb.add_child(top_row)

	_lbl_driver_a = Label.new()
	_lbl_driver_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_driver_a.add_theme_font_size_override("font_size", 18)
	top_row.add_child(_lbl_driver_a)

	var center_vb := VBoxContainer.new()
	center_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_child(center_vb)

	_lbl_round_dir = Label.new()
	_lbl_round_dir.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_round_dir.modulate = Color(1.0, 0.84, 0.30)
	_lbl_round_dir.add_theme_font_size_override("font_size", 13)
	center_vb.add_child(_lbl_round_dir)

	_lbl_gap = Label.new()
	_lbl_gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_gap.add_theme_font_size_override("font_size", 20)
	center_vb.add_child(_lbl_gap)

	_lbl_driver_b = Label.new()
	_lbl_driver_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_driver_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_driver_b.add_theme_font_size_override("font_size", 18)
	top_row.add_child(_lbl_driver_b)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 6)
	top_vb.add_child(_progress_bar)

	# --- FPS / THERMAL PILL (top-right below bar) ---
	_lbl_fps_thermal = Label.new()
	_lbl_fps_thermal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_lbl_fps_thermal.offset_left = -280
	_lbl_fps_thermal.offset_top = 92
	_lbl_fps_thermal.offset_right = -22
	_lbl_fps_thermal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_fps_thermal.modulate = Color(0.75, 0.90, 0.98)
	_lbl_fps_thermal.add_theme_font_size_override("font_size", 12)
	root.add_child(_lbl_fps_thermal)

	# --- SLOW-MO BADGE ---
	_lbl_slowmo = Label.new()
	_lbl_slowmo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_lbl_slowmo.offset_left = 24
	_lbl_slowmo.offset_top = 92
	_lbl_slowmo.text = "● %s" % LocaleManager.tr_key("HUD_SLOWMO_BADGE")
	_lbl_slowmo.modulate = Color(1.0, 0.35, 0.25)
	_lbl_slowmo.add_theme_font_size_override("font_size", 15)
	_lbl_slowmo.visible = false
	root.add_child(_lbl_slowmo)

	# --- DRAMATIC MANEUVER CALLOUT ---
	_lbl_callout = Label.new()
	_lbl_callout.set_anchors_preset(Control.PRESET_CENTER)
	_lbl_callout.offset_left = -260
	_lbl_callout.offset_right = 260
	_lbl_callout.offset_top = -110
	_lbl_callout.offset_bottom = -40
	_lbl_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_callout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_callout.add_theme_font_size_override("font_size", 36)
	_lbl_callout.modulate = Color(1.0, 0.88, 0.22)
	_lbl_callout.visible = false
	root.add_child(_lbl_callout)

	# --- BOTTOM-LEFT TELEMETRY PANEL ---
	var tele_panel := PanelContainer.new()
	tele_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tele_panel.offset_left = 18
	tele_panel.offset_top = -152
	tele_panel.offset_right = 352
	tele_panel.offset_bottom = -16
	root.add_child(tele_panel)

	var tele_vb := VBoxContainer.new()
	tele_vb.add_theme_constant_override("separation", 4)
	tele_panel.add_child(tele_vb)

	var name_row := HBoxContainer.new()
	tele_vb.add_child(name_row)
	_lbl_focus_name = Label.new()
	_lbl_focus_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_focus_name.add_theme_font_size_override("font_size", 15)
	name_row.add_child(_lbl_focus_name)

	_lbl_style = Label.new()
	_lbl_style.modulate = Color(0.35, 0.92, 1.0)
	_lbl_style.add_theme_font_size_override("font_size", 14)
	name_row.add_child(_lbl_style)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 12)
	tele_vb.add_child(spd_row)

	_lbl_speed = Label.new()
	_lbl_speed.add_theme_font_size_override("font_size", 30)
	_lbl_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(_lbl_speed)

	_lbl_gear = Label.new()
	_lbl_gear.add_theme_font_size_override("font_size", 28)
	_lbl_gear.modulate = Color(1.0, 0.72, 0.25)
	spd_row.add_child(_lbl_gear)

	_bar_rpm = ProgressBar.new()
	_bar_rpm.min_value = 0.0
	_bar_rpm.max_value = 100.0
	_bar_rpm.show_percentage = false
	_bar_rpm.custom_minimum_size = Vector2(0, 8)
	tele_vb.add_child(_bar_rpm)

	var therm_row := HBoxContainer.new()
	therm_row.add_theme_constant_override("separation", 10)
	tele_vb.add_child(therm_row)

	var tire_lbl := Label.new()
	tire_lbl.text = LocaleManager.tr_key("HUD_THERMAL_TIRE")
	tire_lbl.add_theme_font_size_override("font_size", 12)
	therm_row.add_child(tire_lbl)
	_bar_tire = ProgressBar.new()
	_bar_tire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_tire.show_percentage = false
	_bar_tire.custom_minimum_size = Vector2(0, 10)
	therm_row.add_child(_bar_tire)

	var brake_lbl := Label.new()
	brake_lbl.text = LocaleManager.tr_key("HUD_THERMAL_BRAKE")
	brake_lbl.add_theme_font_size_override("font_size", 12)
	therm_row.add_child(brake_lbl)
	_bar_brake = ProgressBar.new()
	_bar_brake.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_brake.show_percentage = false
	_bar_brake.custom_minimum_size = Vector2(0, 10)
	therm_row.add_child(_bar_brake)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 14)
	tele_vb.add_child(meta_row)
	_lbl_slip = Label.new()
	_lbl_slip.add_theme_font_size_override("font_size", 12)
	meta_row.add_child(_lbl_slip)
	_lbl_lights = Label.new()
	_lbl_lights.add_theme_font_size_override("font_size", 12)
	meta_row.add_child(_lbl_lights)

	# --- BOTTOM-RIGHT CAMERA & SETUP BAR ---
	var ctrl_panel := PanelContainer.new()
	ctrl_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ctrl_panel.offset_left = -580
	ctrl_panel.offset_top = -66
	ctrl_panel.offset_right = -18
	ctrl_panel.offset_bottom = -16
	root.add_child(ctrl_panel)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	ctrl_panel.add_child(btn_row)

	var cam_defs := [
		["CAM_AUTO", BroadcastDirector.CameraMode.AUTO],
		["CAM_CHASE", BroadcastDirector.CameraMode.CHASE],
		["CAM_HELI", BroadcastDirector.CameraMode.HELICOPTER],
		["CAM_TRACKSIDE", BroadcastDirector.CameraMode.TRACKSIDE],
		["CAM_BUMPER", BroadcastDirector.CameraMode.BUMPER_WHEEL],
	]
	for cd in cam_defs:
		var b := Button.new()
		b.text = LocaleManager.tr_key(str(cd[0]))
		b.add_theme_font_size_override("font_size", 13)
		var m_val: BroadcastDirector.CameraMode = cd[1]
		b.pressed.connect(func(): if broadcast_director != null: broadcast_director.set_mode(m_val))
		btn_row.add_child(b)
		_cam_buttons.append(b)

	var btn_swap := Button.new()
	btn_swap.text = LocaleManager.tr_key("BTN_SWAP_FOCUS")
	btn_swap.add_theme_font_size_override("font_size", 13)
	btn_swap.pressed.connect(func(): if broadcast_director != null: broadcast_director.toggle_focus_car())
	btn_row.add_child(btn_swap)

	var btn_setup := Button.new()
	btn_setup.text = LocaleManager.tr_key("BTN_SETUP")
	btn_setup.add_theme_font_size_override("font_size", 13)
	btn_setup.pressed.connect(func(): _setup_menu.visible = not _setup_menu.visible)
	btn_row.add_child(btn_setup)

	# --- FINISH BANNER ---
	_finish_panel = PanelContainer.new()
	_finish_panel.set_anchors_preset(Control.PRESET_CENTER)
	_finish_panel.offset_left = -220
	_finish_panel.offset_right = 220
	_finish_panel.offset_top = -90
	_finish_panel.offset_bottom = 90
	_finish_panel.visible = false
	root.add_child(_finish_panel)

	var fvb := VBoxContainer.new()
	fvb.alignment = BoxContainer.ALIGNMENT_CENTER
	fvb.add_theme_constant_override("separation", 8)
	_finish_panel.add_child(fvb)

	_lbl_finish_title = Label.new()
	_lbl_finish_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_finish_title.add_theme_font_size_override("font_size", 26)
	_lbl_finish_title.modulate = Color(1.0, 0.85, 0.25)
	fvb.add_child(_lbl_finish_title)

	_lbl_finish_sub = Label.new()
	_lbl_finish_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_finish_sub.add_theme_font_size_override("font_size", 18)
	fvb.add_child(_lbl_finish_sub)

	var btn_rematch := Button.new()
	btn_rematch.text = LocaleManager.tr_key("BTN_REMATCH")
	btn_rematch.custom_minimum_size = Vector2(160, 40)
	btn_rematch.pressed.connect(func():
		_finish_panel.visible = false
		rematch_pressed.emit()
	)
	fvb.add_child(btn_rematch)

	# --- SETUP MENU ---
	_setup_menu = RaceSetupMenu.new()
	_setup_menu.set_anchors_preset(Control.PRESET_CENTER)
	_setup_menu.offset_left = -270
	_setup_menu.offset_right = 270
	_setup_menu.offset_top = -140
	_setup_menu.offset_bottom = 140
	_setup_menu.race_requested.connect(func(da, db, r): custom_race_requested.emit(da, db, r))
	root.add_child(_setup_menu)

	# --- RIVALRY ALERT MODAL ---
	_rivalry_modal = RivalryAlertModal.new()
	_rivalry_modal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rivalry_modal.offset_left = -438
	_rivalry_modal.offset_top = 120
	_rivalry_modal.offset_right = -18
	_rivalry_modal.challenge_accepted.connect(func(ch):
		custom_race_requested.emit(ch["driver_a"], ch["driver_b"], ch["rule"])
	)
	root.add_child(_rivalry_modal)


func _process(delta: float) -> void:
	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)

	if _callout_timer > 0.0:
		_callout_timer -= real_dt
		if _callout_timer <= 0.0:
			_lbl_callout.visible = false

	_lbl_fps_thermal.text = "%d FPS · %s" % [
		Engine.get_frames_per_second(),
		LocaleManager.tr_key(ThermalGovernor.get_tier_label_key())
	]

	if rule_controller == null or vehicle_a == null or vehicle_b == null:
		return

	var snap := rule_controller.get_hud_snapshot()
	var da := vehicle_a.driver_profile
	var db := vehicle_b.driver_profile
	var va_code := vehicle_a.vehicle_spec.chassis_code if vehicle_a.vehicle_spec != null else ""
	var vb_code := vehicle_b.vehicle_spec.chassis_code if vehicle_b.vehicle_spec != null else ""

	var role_a := "HUD_ROLE_SIDE"
	var role_b := "HUD_ROLE_SIDE"
	if rule_controller.rule != null and rule_controller.rule.format_type != RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
		role_a = "HUD_ROLE_LEAD" if int(snap["lead_slot"]) == 0 else "HUD_ROLE_CHASE"
		role_b = "HUD_ROLE_LEAD" if int(snap["lead_slot"]) == 1 else "HUD_ROLE_CHASE"

	_lbl_driver_a.text = "[%s] %s (%s)" % [LocaleManager.tr_key(role_a), LocaleManager.tr_key(da.name_key), va_code]
	_lbl_driver_b.text = "(%s) %s [%s]" % [vb_code, LocaleManager.tr_key(db.name_key), LocaleManager.tr_key(role_b)]

	var r := rule_controller.rule
	var rule_title := LocaleManager.tr_key(r.name_key) if r != null else ""
	var dir_title := LocaleManager.tr_key(r.get_direction_key()) if r != null else ""
	_lbl_round_dir.text = "%s · %s · %s" % [rule_title, dir_title, LocaleManager.format_round(int(snap["round_index"]), bool(snap["is_overtime"]))]
	_lbl_gap.text = "%s %s" % [LocaleManager.tr_key("HUD_GAP_LABEL"), LocaleManager.format_gap_meters(float(snap["gap_m"]))]
	_progress_bar.value = float(snap["progress_ratio"]) * 100.0

	var focus_car := broadcast_director.get_focus_vehicle() if broadcast_director != null else vehicle_a
	var focus_brain := brain_a if focus_car == vehicle_a else brain_b
	var t := focus_car.get_telemetry()

	_lbl_focus_name.text = "%s · %s" % [
		LocaleManager.tr_key(focus_car.driver_profile.name_key),
		focus_car.vehicle_spec.chassis_code,
	]
	_lbl_style.text = LocaleManager.tr_key(focus_brain.active_style_key if focus_brain != null else "STYLE_GRIP")
	_lbl_speed.text = LocaleManager.format_speed(float(t["speed_kmh"]))
	_lbl_gear.text = "%s %d" % [LocaleManager.tr_key("HUD_GEAR_LABEL"), int(t["gear"])]
	_bar_rpm.value = clampf((float(t["rpm"]) / maxf(float(t["redline_rpm"]), 1.0)) * 100.0, 0.0, 100.0)
	_bar_tire.value = float(t["tire_temp"]) * 100.0
	_bar_brake.value = float(t["brake_temp"]) * 100.0
	_lbl_slip.text = "%s %.0f°" % [LocaleManager.tr_key("HUD_SLIP_LABEL"), absf(float(t["slip_angle_deg"]))]
	_lbl_lights.text = LocaleManager.tr_key("HUD_HEADLIGHTS_ON" if bool(t["headlights_on"]) else "HUD_HEADLIGHTS_OFF")


func _on_maneuver_triggered(_slot: int, _maneuver_id: StringName, label_key: String) -> void:
	_show_callout(LocaleManager.tr_key(label_key), Color(1.0, 0.88, 0.24), 1.9)


func _on_thermal_warning(_slot: int, warning_key: String) -> void:
	_show_callout("⚠ %s" % LocaleManager.tr_key(warning_key), Color(1.0, 0.36, 0.24), 1.6)


func _on_slowmo_changed(active: bool) -> void:
	_lbl_slowmo.visible = active


func _on_race_finished(_winner_slot: int, winner_name_key: String, reason_key: String) -> void:
	_lbl_finish_title.text = LocaleManager.tr_key("HUD_WINNER_TITLE")
	_lbl_finish_sub.text = "%s\n%s" % [LocaleManager.tr_key(winner_name_key), LocaleManager.tr_key(reason_key)]
	_finish_panel.visible = true


func _show_callout(text: String, color: Color, dur: float) -> void:
	_lbl_callout.text = text
	_lbl_callout.modulate = color
	_lbl_callout.visible = true
	_callout_timer = dur
