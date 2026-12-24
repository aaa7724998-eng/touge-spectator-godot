class_name PostRaceScreen
extends Control

## Portrait Post-Race Results & Match Highlights Summary (賽後戰報與精彩回顧)

signal rematch_pressed
signal next_challenge_pressed
signal back_to_hub_pressed

const AUTO_NEXT_SEC: float = 12.0

var _auto_timer: float = AUTO_NEXT_SEC
var _btn_next: Button
var _btn_auto: Button
var _lbl_winner: Label
var _lbl_reason: Label
var _lbl_rivalry: Label
var _lbl_spd_val: Label
var _lbl_slip_val: Label
var _lbl_ot_val: Label
var _lbl_time_val: Label
var _highlights_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.03, 0.07, 0.86)
	add_child(scrim)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 48
	safe.min_side_px = 32
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	safe.add_child(vb)

	# Winner banner
	var win_card := PanelContainer.new()
	win_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_GOLD, Color(0.08, 0.08, 0.14, 0.96), 20, 28, 28))
	vb.add_child(win_card)
	var wvb := VBoxContainer.new()
	wvb.add_theme_constant_override("separation", 10)
	win_card.add_child(wvb)
	wvb.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("POST_TITLE"), 26, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_CENTER))
	_lbl_winner = TougeUIStyle.make_label("", 52, TougeUIStyle.TEXT_PRIMARY, true, HORIZONTAL_ALIGNMENT_CENTER)
	wvb.add_child(_lbl_winner)
	_lbl_reason = TougeUIStyle.make_label("", 28, TougeUIStyle.ACCENT_RED, true, HORIZONTAL_ALIGNMENT_CENTER)
	wvb.add_child(_lbl_reason)
	_lbl_rivalry = TougeUIStyle.make_label("", 23, TougeUIStyle.TEXT_SECONDARY, false, HORIZONTAL_ALIGNMENT_CENTER)
	wvb.add_child(_lbl_rivalry)

	# 2x2 metrics grid
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	vb.add_child(grid)

	_lbl_spd_val = _add_metric_card(grid, LocaleManager.tr_key("POST_PEAK_SPEED"), TougeUIStyle.ACCENT_RED)
	_lbl_slip_val = _add_metric_card(grid, LocaleManager.tr_key("POST_PEAK_SLIP"), TougeUIStyle.ACCENT_CYAN)
	_lbl_ot_val = _add_metric_card(grid, LocaleManager.tr_key("POST_OVERTAKES"), TougeUIStyle.ACCENT_GOLD)
	_lbl_time_val = _add_metric_card(grid, LocaleManager.tr_key("POST_ELAPSED"), TougeUIStyle.ACCENT_GREEN)

	# Highlights list
	var hl_card := PanelContainer.new()
	hl_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hl_card.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(TougeUIStyle.BG_CARD, TougeUIStyle.BORDER_SUBTLE, 18, 2, 2, 2, 2, 24, 22))
	vb.add_child(hl_card)
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 14)
	hl_card.add_child(hvb)
	hvb.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("POST_HIGHLIGHTS_HEADER"), 28, TougeUIStyle.ACCENT_CYAN, true))
	hvb.add_child(TougeUIStyle.make_divider(TougeUIStyle.ACCENT_CYAN, 2))
	_highlights_box = VBoxContainer.new()
	_highlights_box.add_theme_constant_override("separation", 12)
	hvb.add_child(_highlights_box)

	# Thumb-zone CTAs
	var btn_rematch := Button.new()
	btn_rematch.text = LocaleManager.tr_key("BTN_REMATCH")
	TougeUIStyle.style_button(btn_rematch, TougeUIStyle.ACCENT_RED, true, 138, 34)
	btn_rematch.pressed.connect(func(): rematch_pressed.emit())
	vb.add_child(btn_rematch)

	_btn_auto = Button.new()
	_btn_auto.pressed.connect(_toggle_autoplay)
	vb.add_child(_btn_auto)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 16)
	vb.add_child(sub_row)

	_btn_next = Button.new()
	_btn_next.text = LocaleManager.tr_key("POST_NEXT_CHALLENGE")
	_btn_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(_btn_next, TougeUIStyle.ACCENT_GOLD, false, 128, 28)
	_btn_next.pressed.connect(func(): next_challenge_pressed.emit())
	sub_row.add_child(_btn_next)

	var btn_hub := Button.new()
	btn_hub.text = LocaleManager.tr_key("POST_BACK_HUB")
	btn_hub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(btn_hub, TougeUIStyle.BORDER_SUBTLE, false, 128, 28)
	btn_hub.pressed.connect(func(): back_to_hub_pressed.emit())
	sub_row.add_child(btn_hub)


func _add_metric_card(grid: GridContainer, title: String, accent: Color) -> Label:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(accent, TougeUIStyle.BG_CARD, 14, 20, 16))
	grid.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	vb.add_child(TougeUIStyle.make_label(title, 22, TougeUIStyle.TEXT_MUTED, true))
	var val := TougeUIStyle.make_label("—", 32, accent, true)
	vb.add_child(val)
	return val


func show_results(da: DriverProfile, db: DriverProfile, stats: Dictionary) -> void:
	var w_slot := int(stats.get("winner_slot", 0))
	var winner := da if w_slot == 0 else db
	var reason_key := str(stats.get("finish_reason_key", "HUD_WIN_BY_FINISH"))

	_lbl_winner.text = LocaleManager.tr_key(winner.name_key)
	_lbl_reason.text = LocaleManager.tr_key(reason_key)
	if reason_key == "HUD_WIN_BY_CLOSER":
		var gaps: Array = stats["chase_gap_m"]
		_lbl_reason.text += "\n" + LocaleManager.tr_key("POST_CHASE_GAP_FMT") % [gaps[w_slot], gaps[1 - w_slot]]
	var streak := int(WorldSim.win_streaks.get(winner.driver_id, 1))
	var tension := int(roundf(WorldSim.get_rivalry(da.driver_id, db.driver_id) * 100.0))
	_lbl_rivalry.text = "%s  ·  %s" % [
		LocaleManager.tr_key("POST_STREAK_UPDATE") % streak,
		LocaleManager.tr_key("POST_TENSION_UPDATE") % tension,
	]
	_lbl_rivalry.text += "  ·  " + WorldSim.format_head_to_head(winner.driver_id, (db if w_slot == 0 else da).driver_id)

	var pk_spd: Array = stats.get("peak_speed_kmh", [0.0, 0.0])
	var pk_slip: Array = stats.get("peak_slip_deg", [0.0, 0.0])
	var best_spd := maxf(float(pk_spd[0]), float(pk_spd[1]))
	var best_slip := maxf(float(pk_slip[0]), float(pk_slip[1]))
	_lbl_spd_val.text = "%d km/h" % int(roundf(best_spd))
	_lbl_slip_val.text = "%.0f°" % best_slip
	_lbl_ot_val.text = "%d" % int(stats.get("overtake_count", 0))
	_lbl_time_val.text = "%.1f s" % float(stats.get("elapsed_s", 0.0))

	for ch in _highlights_box.get_children():
		ch.queue_free()
	var hls: Array = stats.get("highlights", [])
	if hls.is_empty():
		_highlights_box.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("POST_NO_HIGHLIGHTS"), 25, TougeUIStyle.TEXT_SECONDARY, false))
	else:
		for line in hls:
			var l := TougeUIStyle.make_label("▸ %s" % str(line), 25, TougeUIStyle.TEXT_PRIMARY, false)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_highlights_box.add_child(l)
	if int(stats.get("gamble_count", 0)) > 0:
		_highlights_box.add_child(TougeUIStyle.make_label("★ %s" % LocaleManager.tr_key("POST_GAMBLE_NOTE"), 24, TougeUIStyle.ACCENT_GOLD, true))

	_auto_timer = AUTO_NEXT_SEC
	_refresh_autoplay_ui()
	visible = true


func hide_screen() -> void:
	visible = false


func _toggle_autoplay() -> void:
	WorldSim.set_autoplay_enabled(not WorldSim.autoplay_enabled)
	_auto_timer = AUTO_NEXT_SEC
	_refresh_autoplay_ui()


func _refresh_autoplay_ui() -> void:
	var on := WorldSim.autoplay_enabled
	_btn_auto.text = LocaleManager.tr_key("POST_AUTOPLAY_ON" if on else "POST_AUTOPLAY_OFF")
	TougeUIStyle.style_chip_button(_btn_auto, on, TougeUIStyle.ACCENT_GREEN, 26)
	_btn_next.text = LocaleManager.tr_key("POST_NEXT_CHALLENGE")


## Autoplay keeps the broadcast rolling: next challenge starts by itself unless the viewer acts.
func _process(delta: float) -> void:
	if not visible or not WorldSim.autoplay_enabled:
		return
	_auto_timer -= minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	_btn_next.text = LocaleManager.tr_key("POST_NEXT_AUTO_FMT") % maxi(0, int(ceilf(_auto_timer)))
	if _auto_timer <= 0.0:
		visible = false
		next_challenge_pressed.emit()
