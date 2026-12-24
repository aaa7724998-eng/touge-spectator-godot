class_name SpectatorHUD
extends CanvasLayer

## Portrait-First Live Spectator Broadcast HUD (1080x2400 / 9:20 reference):
## - Top Broadcast Header (~12-14%): Track/Direction, Round, Gap, Progress, FPS pill
## - Middle Battle Viewport (~56-60%): Completely unobstructed (transient 3-2-1 only)
## - Bottom Telemetry & Thumb Zone (~26-28%): Dual-driver cards + >=48dp controls

signal back_to_hub_pressed
signal challenge_watch_requested(challenge: Dictionary)
signal rematch_pressed
signal custom_race_requested(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)

var rule_controller: RaceRuleController = null
var broadcast_director: BroadcastDirector = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var brain_a: AIDriverBrain = null
var brain_b: AIDriverBrain = null

var _safe_area: PortraitSafeArea
var _lbl_track_dir: Label
var _lbl_fps_thermal: Label
var _lbl_name_a: Label
var _lbl_name_b: Label
var _lbl_sector: Label = null
var _smoothed_grade: float = 0.0
var _lbl_gap: Label
var _progress_bar: ProgressBar

var _lbl_slowmo: Label
var _callout_panel: PanelContainer
var _lbl_callout: Label
var _callout_timer: float = 0.0

var _lbl_countdown: Label
var _last_countdown_num: int = -1

var _card_a: Dictionary = {}
var _card_b: Dictionary = {}
var _cam_buttons: Array[Dictionary] = []
var _btn_speed: Button
var _rivalry_modal: RivalryAlertModal


func _ready() -> void:
	layer = 10
	_build_hud()
	EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	EventBus.thermal_warning.connect(_on_thermal_warning)
	EventBus.slowmo_state_changed.connect(_on_slowmo_changed)
	EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	SimClock.playback_speed_changed.connect(_on_playback_speed_changed)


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
	_last_countdown_num = -1
	_sync_cam_button_highlights()


func set_hud_active(active: bool) -> void:
	visible = active
	if _rivalry_modal != null:
		_rivalry_modal.visible = false
		_rivalry_modal.accepting = active


func _build_hud() -> void:
	_safe_area = PortraitSafeArea.new()
	_safe_area.min_top_px = 48
	_safe_area.min_bottom_px = 36
	_safe_area.min_side_px = 24
	add_child(_safe_area)

	var main_vb := VBoxContainer.new()
	main_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vb.add_theme_constant_override("separation", 12)
	_safe_area.add_child(main_vb)

	# =========================================================
	# BAND 1: TOP BROADCAST HEADER (~12-14%)
	# =========================================================
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(Color(0.03, 0.05, 0.10, 0.88), TougeUIStyle.ACCENT_RED, 16, 2, 2, 2, 4, 22, 14))
	main_vb.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_vb)

	# Row 1: Track · Direction · Round | FPS/Thermal compact pill
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 12)
	top_vb.add_child(meta_row)

	_lbl_track_dir = TougeUIStyle.make_label("", 23, TougeUIStyle.ACCENT_GOLD, true)
	_lbl_track_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_child(_lbl_track_dir)

	_lbl_fps_thermal = TougeUIStyle.make_label("", 20, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_RIGHT)
	meta_row.add_child(_lbl_fps_thermal)

	# Row 2: Driver A | GAP | Driver B
	var battle_row := HBoxContainer.new()
	battle_row.add_theme_constant_override("separation", 12)
	top_vb.add_child(battle_row)

	_lbl_name_a = TougeUIStyle.make_label("", 26, TougeUIStyle.TEXT_PRIMARY, true)
	_lbl_name_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_name_a.clip_text = true
	battle_row.add_child(_lbl_name_a)

	_lbl_gap = TougeUIStyle.make_label("", 32, TougeUIStyle.ACCENT_CYAN, true, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_gap.custom_minimum_size = Vector2(210, 0)
	battle_row.add_child(_lbl_gap)

	_lbl_name_b = TougeUIStyle.make_label("", 26, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_lbl_name_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_name_b.clip_text = true
	battle_row.add_child(_lbl_name_b)

	_lbl_sector = TougeUIStyle.make_label("", 22, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_CENTER)
	top_vb.add_child(_lbl_sector)

	# Row 3: Compact progress strip
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	TougeUIStyle.style_progress_bar(_progress_bar, TougeUIStyle.ACCENT_RED, 10, 5)
	top_vb.add_child(_progress_bar)

	# Non-blocking toast strip docked immediately beneath header
	var toast_box := VBoxContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_constant_override("separation", 8)
	main_vb.add_child(toast_box)

	var badges_row := HBoxContainer.new()
	badges_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badges_row.add_theme_constant_override("separation", 12)
	toast_box.add_child(badges_row)

	_lbl_slowmo = TougeUIStyle.make_label("● %s" % LocaleManager.tr_key("HUD_SLOWMO_BADGE"), 22, TougeUIStyle.ACCENT_RED, true)
	_lbl_slowmo.visible = false
	badges_row.add_child(_lbl_slowmo)

	_callout_panel = PanelContainer.new()
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel.visible = false
	_callout_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_callout_panel.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(Color(0.06, 0.07, 0.12, 0.90), TougeUIStyle.ACCENT_GOLD, 12, 6, 2, 2, 2, 18, 10))
	toast_box.add_child(_callout_panel)
	_lbl_callout = TougeUIStyle.make_label("", 28, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_CENTER)
	_callout_panel.add_child(_lbl_callout)

	_rivalry_modal = RivalryAlertModal.new()
	_rivalry_modal.challenge_accepted.connect(func(ch):
		challenge_watch_requested.emit(ch)
	)
	toast_box.add_child(_rivalry_modal)

	# =========================================================
	# BAND 2: UNOBSTRUCTED CENTRAL BATTLE VIEWPORT (~56-60%)
	# =========================================================
	var mid_spacer := Control.new()
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vb.add_child(mid_spacer)

	_lbl_countdown = TougeUIStyle.make_label("", 172, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lbl_countdown.add_theme_constant_override("outline_size", 16)
	_lbl_countdown.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.95))
	_lbl_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_countdown.visible = false
	mid_spacer.add_child(_lbl_countdown)

	# =========================================================
	# BAND 3: BOTTOM TELEMETRY & THUMB ZONE (~26-28%)
	# =========================================================
	var bot_vb := VBoxContainer.new()
	bot_vb.add_theme_constant_override("separation", 12)
	main_vb.add_child(bot_vb)

	# Dual-driver compact telemetry cards
	var tele_row := HBoxContainer.new()
	tele_row.add_theme_constant_override("separation", 12)
	bot_vb.add_child(tele_row)

	_card_a = _build_driver_telemetry_card(0, TougeUIStyle.ACCENT_RED)
	tele_row.add_child(_card_a["root"])
	_card_b = _build_driver_telemetry_card(1, TougeUIStyle.ACCENT_CYAN)
	tele_row.add_child(_card_b["root"])

	# Thumb-zone control dock
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(Color(0.03, 0.05, 0.10, 0.92), TougeUIStyle.BORDER_SUBTLE, 16, 2, 2, 2, 2, 14, 12))
	bot_vb.add_child(dock)

	var dock_vb := VBoxContainer.new()
	dock_vb.add_theme_constant_override("separation", 10)
	dock.add_child(dock_vb)

	# Camera chips row (5 modes, >=48dp tall)
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 8)
	dock_vb.add_child(cam_row)

	var cam_defs := [
		["CAM_AUTO_SHORT", BroadcastDirector.CameraMode.AUTO],
		["CAM_CHASE_SHORT", BroadcastDirector.CameraMode.CHASE],
		["CAM_HELI_SHORT", BroadcastDirector.CameraMode.HELICOPTER],
		["CAM_APEX_SHORT", BroadcastDirector.CameraMode.TRACKSIDE],
		["CAM_WHEEL_SHORT", BroadcastDirector.CameraMode.BUMPER_WHEEL],
	]
	for cd in cam_defs:
		var b := Button.new()
		b.text = LocaleManager.tr_key(str(cd[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m_val: BroadcastDirector.CameraMode = cd[1]
		TougeUIStyle.style_chip_button(b, false, TougeUIStyle.ACCENT_RED, 23)
		b.pressed.connect(func():
			if broadcast_director != null:
				broadcast_director.set_mode(m_val)
		)
		cam_row.add_child(b)
		_cam_buttons.append({"btn": b, "mode": m_val})

	# Utility action row: Switch Focus | Speed | Hub
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 10)
	dock_vb.add_child(util_row)

	var btn_swap := Button.new()
	btn_swap.text = LocaleManager.tr_key("HUD_SWAP_SHORT")
	btn_swap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(btn_swap, TougeUIStyle.ACCENT_CYAN, false, 120, 26)
	btn_swap.pressed.connect(func():
		if broadcast_director != null:
			broadcast_director.toggle_focus_car()
	)
	util_row.add_child(btn_swap)

	_btn_speed = Button.new()
	_btn_speed.text = LocaleManager.tr_key("HUD_SPEED_CTRL_FMT") % SimClock.user_speed_scale
	_btn_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(_btn_speed, TougeUIStyle.ACCENT_GOLD, false, 120, 26)
	_btn_speed.pressed.connect(func():
		SimClock.cycle_user_speed_scale()
	)
	util_row.add_child(_btn_speed)

	var btn_hub := Button.new()
	btn_hub.text = LocaleManager.tr_key("HUD_BACK_HUB")
	btn_hub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(btn_hub, TougeUIStyle.BORDER_SUBTLE, false, 120, 26)
	btn_hub.pressed.connect(func(): back_to_hub_pressed.emit())
	util_row.add_child(btn_hub)


func _build_driver_telemetry_card(slot: int, accent: Color) -> Dictionary:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(accent, Color(0.04, 0.06, 0.12, 0.90), 14, 16, 12))
	pc.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if broadcast_director != null:
				broadcast_director.set_focus_car(slot)
	)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	var lbl_code := TougeUIStyle.make_label("", 22, accent, true)
	lbl_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lbl_code)
	var lbl_style := TougeUIStyle.make_label("", 20, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(lbl_style)

	var spd_row := HBoxContainer.new()
	spd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_row.add_theme_constant_override("separation", 8)
	vb.add_child(spd_row)
	var lbl_speed := TougeUIStyle.make_label("0", 42, TougeUIStyle.TEXT_PRIMARY, true)
	lbl_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(lbl_speed)
	var lbl_gear := TougeUIStyle.make_label("G1", 28, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_gear.size_flags_vertical = Control.SIZE_SHRINK_END
	spd_row.add_child(lbl_gear)

	var bar_rpm := ProgressBar.new()
	bar_rpm.max_value = 100.0
	TougeUIStyle.style_progress_bar(bar_rpm, accent, 8, 4)
	vb.add_child(bar_rpm)

	var therm_row := HBoxContainer.new()
	therm_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	therm_row.add_theme_constant_override("separation", 8)
	vb.add_child(therm_row)
	var bar_front := _add_small_bar(therm_row, "HUD_FRONT_TIRE_SHORT", TougeUIStyle.ACCENT_GREEN)
	var bar_rear := _add_small_bar(therm_row, "HUD_REAR_TIRE_SHORT", TougeUIStyle.ACCENT_GREEN)
	var bar_brake := _add_small_bar(therm_row, "HUD_BRAKE_SHORT", TougeUIStyle.ACCENT_RED)

	# The pressure is what the fight is about, so it gets the full width of the card.
	var stress_row := HBoxContainer.new()
	stress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stress_row.add_theme_constant_override("separation", 8)
	vb.add_child(stress_row)
	stress_row.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("HUD_PRESSURE_SHORT"), 22, TougeUIStyle.TEXT_SECONDARY, true))
	var bar_pressure := ProgressBar.new()
	bar_pressure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_pressure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_pressure.max_value = 100.0
	TougeUIStyle.style_progress_bar(bar_pressure, TougeUIStyle.ACCENT_GOLD, 16, 6)
	stress_row.add_child(bar_pressure)

	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(foot)
	var lbl_slip := TougeUIStyle.make_label("", 20, TougeUIStyle.TEXT_SECONDARY, false)
	lbl_slip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(lbl_slip)
	var lbl_lights := TougeUIStyle.make_label("", 19, TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	foot.add_child(lbl_lights)

	return {
		"root": pc,
		"accent": accent,
		"code": lbl_code,
		"style": lbl_style,
		"speed": lbl_speed,
		"gear": lbl_gear,
		"rpm": bar_rpm,
		"front_tire": bar_front,
		"rear_tire": bar_rear,
		"brake": bar_brake,
		"pressure": bar_pressure,
		"slip": lbl_slip,
		"lights": lbl_lights,
	}


func _add_small_bar(row: HBoxContainer, label_key: String, color: Color) -> ProgressBar:
	row.add_child(TougeUIStyle.make_label(LocaleManager.tr_key(label_key), 18, TougeUIStyle.TEXT_MUTED, true))
	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 100.0
	TougeUIStyle.style_progress_bar(bar, color, 10, 4)
	row.add_child(bar)
	return bar


## The bar shows the rubber that is left: it shrinks, then turns red.
func _show_tire_left(bar: ProgressBar, wear: float) -> void:
	bar.value = (1.0 - wear) * 100.0
	bar.modulate = Color(5.0, 0.3, 0.45) if wear > TougeVehicle.WORN_WARNING else Color.WHITE


func _update_driver_card(card: Dictionary, v: TougeVehicle, brain: AIDriverBrain, is_focused: bool) -> void:
	if v == null or v.vehicle_spec == null or v.driver_profile == null:
		return
	var accent: Color = card["accent"]
	var border := TougeUIStyle.ACCENT_GOLD if is_focused else accent
	(card["root"] as PanelContainer).add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(border, Color(0.05, 0.07, 0.14, 0.94 if is_focused else 0.84), 14, 16, 12))

	var t := v.get_telemetry()
	(card["code"] as Label).text = "%s · %s" % [LocaleManager.tr_key(v.driver_profile.name_key), v.vehicle_spec.chassis_code]
	var tag := LocaleManager.tr_key(brain.active_style_key if brain != null else "STYLE_GRIP")
	if v.is_gutter_hooked:
		tag = LocaleManager.tr_key("TAG_GUTTER")
	elif v.is_gamble_active:
		tag = LocaleManager.tr_key("TAG_GAMBLE")
	(card["style"] as Label).text = tag
	(card["speed"] as Label).text = "%d km/h" % int(roundf(float(t["speed_kmh"])))
	(card["gear"] as Label).text = "G%d" % int(t["gear"])
	(card["rpm"] as ProgressBar).value = clampf((float(t["rpm"]) / maxf(float(t["redline_rpm"]), 1.0)) * 100.0, 0.0, 100.0)
	_show_tire_left(card["front_tire"], float(t["front_wear"]))
	_show_tire_left(card["rear_tire"], float(t["rear_wear"]))
	(card["brake"] as ProgressBar).value = float(t["brake_temp"]) * 100.0
	var bar_pressure := card["pressure"] as ProgressBar
	bar_pressure.value = v.pressure * 100.0
	bar_pressure.modulate = Color(1.6, 0.45, 0.4) if v.pressure > 0.75 else Color.WHITE
	(card["slip"] as Label).text = "%s %.0f°" % [LocaleManager.tr_key("HUD_SLIP_SHORT"), absf(float(t["slip_angle_deg"]))]
	(card["lights"] as Label).text = LocaleManager.tr_key("HUD_LIGHTS_ON_SHORT" if bool(t["headlights_on"]) else "HUD_LIGHTS_OFF_SHORT")


func _process(delta: float) -> void:
	if not visible:
		return
	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)

	if _callout_timer > 0.0:
		_callout_timer -= real_dt
		if _callout_timer <= 0.0:
			_callout_panel.visible = false

	_lbl_fps_thermal.text = "%d FPS · %s" % [
		Engine.get_frames_per_second(),
		LocaleManager.tr_key(ThermalGovernor.get_tier_label_key()),
	]

	if rule_controller == null or vehicle_a == null or vehicle_b == null:
		return

	var snap := rule_controller.get_hud_snapshot()
	var r := rule_controller.rule
	var trk_name := LocaleManager.tr_key(WorldSim.track_data.name_key) if WorldSim.track_data != null else ""
	var dir_title := LocaleManager.tr_key(r.get_direction_key()) if r != null else ""
	var round_str := LocaleManager.format_round(int(snap["round_index"]))
	_lbl_track_dir.text = "%s · %s · %s" % [trk_name, dir_title, round_str]
	var focus_car := broadcast_director.get_focus_vehicle() if broadcast_director != null else vehicle_a
	_smoothed_grade = lerpf(_smoothed_grade, focus_car.current_slope * 100.0, clampf(real_dt * 4.0, 0.0, 1.0))
	var grade := int(roundf(_smoothed_grade))
	var grade_key := "HUD_GRADE_FLAT" if absi(grade) < 2 else ("HUD_GRADE_UP_FMT" if grade > 0 else "HUD_GRADE_DOWN_FMT")
	var grade_text := LocaleManager.tr_key(grade_key)
	var sector_name := LocaleManager.tr_key(focus_car.current_sector.name_key) if focus_car.current_sector != null else ""
	_lbl_sector.text = "%s　%s" % [sector_name, grade_text % absi(grade) if grade_key != "HUD_GRADE_FLAT" else grade_text]
	_lbl_sector.add_theme_color_override("font_color", TougeUIStyle.TEXT_SECONDARY if absi(grade) < 9 else TougeUIStyle.ACCENT_ORANGE)

	var role_a := "HUD_ROLE_SIDE"
	var role_b := "HUD_ROLE_SIDE"
	if r != null and r.format_type != RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
		role_a = "HUD_ROLE_LEAD" if int(snap["front_slot"]) == 0 else "HUD_ROLE_CHASE"
		role_b = "HUD_ROLE_LEAD" if int(snap["front_slot"]) == 1 else "HUD_ROLE_CHASE"

	_lbl_name_a.text = "[%s] %s" % [LocaleManager.tr_key(role_a), LocaleManager.tr_key(vehicle_a.driver_profile.name_key)]
	_lbl_name_b.text = "%s [%s]" % [LocaleManager.tr_key(vehicle_b.driver_profile.name_key), LocaleManager.tr_key(role_b)]
	_lbl_gap.text = LocaleManager.format_gap_meters(float(snap["gap_m"]))
	_progress_bar.value = float(snap["progress_ratio"]) * 100.0

	# Transient 3-2-1 countdown inside central battle viewport
	var st := int(snap["state"])
	if st == RaceRuleController.State.COUNTDOWN:
		var ct := float(snap["countdown_timer"])
		var num := maxi(1, int(ceilf(ct)))
		_lbl_countdown.text = str(num)
		_lbl_countdown.modulate = TougeUIStyle.ACCENT_GOLD if num > 1 else TougeUIStyle.ACCENT_RED
		_lbl_countdown.visible = true
		_last_countdown_num = num
	elif st == RaceRuleController.State.RACING and _last_countdown_num > 0:
		_lbl_countdown.text = LocaleManager.tr_key("HUD_COUNTDOWN_GO")
		_lbl_countdown.modulate = TougeUIStyle.ACCENT_GREEN
		_lbl_countdown.visible = true
		_last_countdown_num = -1
		get_tree().create_timer(0.65).timeout.connect(func():
			if is_instance_valid(_lbl_countdown) and rule_controller != null and rule_controller.state == RaceRuleController.State.RACING:
				_lbl_countdown.visible = false
		)
	elif st != RaceRuleController.State.RACING:
		_lbl_countdown.visible = false

	var focus_slot := broadcast_director.focus_slot if broadcast_director != null else 0
	_update_driver_card(_card_a, vehicle_a, brain_a, focus_slot == 0)
	_update_driver_card(_card_b, vehicle_b, brain_b, focus_slot == 1)


func _sync_cam_button_highlights() -> void:
	var cur_mode := broadcast_director.mode if broadcast_director != null else BroadcastDirector.CameraMode.AUTO
	for item in _cam_buttons:
		var b: Button = item["btn"]
		var m: BroadcastDirector.CameraMode = item["mode"]
		TougeUIStyle.style_chip_button(b, m == cur_mode, TougeUIStyle.ACCENT_RED, 23)


func _on_camera_mode_changed(_mode_key: String, _is_auto: bool) -> void:
	_sync_cam_button_highlights()


func _on_playback_speed_changed(speed_scale: float) -> void:
	if _btn_speed != null:
		_btn_speed.text = LocaleManager.tr_key("HUD_SPEED_CTRL_FMT") % speed_scale


func _driver_name(slot: int) -> String:
	var car := vehicle_a if slot == 0 else vehicle_b
	return LocaleManager.tr_key(car.driver_profile.name_key) if (car != null and car.driver_profile != null) else ""


func _on_maneuver_triggered(slot: int, maneuver_id: StringName, label_key: String) -> void:
	var col := TougeUIStyle.ACCENT_RED if maneuver_id in [&"final_gamble", &"mistake", &"wall_hit", &"understeer", &"cracked"] else TougeUIStyle.ACCENT_GOLD
	_show_callout("%s　%s" % [_driver_name(slot), LocaleManager.tr_key(label_key)], col, 2.0)


func _on_thermal_warning(slot: int, warning_key: String) -> void:
	_show_callout("⚠ %s　%s" % [_driver_name(slot), LocaleManager.tr_key(warning_key)], TougeUIStyle.ACCENT_ORANGE, 1.7)


func _on_slowmo_changed(active: bool) -> void:
	_lbl_slowmo.visible = active


func _show_callout(text: String, color: Color, dur: float) -> void:
	_lbl_callout.text = text
	_lbl_callout.add_theme_color_override("font_color", color)
	_callout_panel.visible = true
	_callout_timer = dur
