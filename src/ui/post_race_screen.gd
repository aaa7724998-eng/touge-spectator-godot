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
var _win_panel: MangaPanel
var _win_car: CarPortrait
var _win_bust: DriverPortrait
var _lbl_winner: Label
var _lbl_reason: Label
var _lbl_rivalry: Label
var _lbl_spd_val: Label
var _lbl_slip_val: Label
var _lbl_ot_val: Label
var _lbl_time_val: Label
var _highlights_box: VBoxContainer
var _win_bubble: SpeechBubble
var _lose_panel: MangaPanel
var _lose_bust: DriverPortrait
var _lose_bubble: SpeechBubble


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(TougeUIStyle.INK, 0.90)
	add_child(scrim)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 40
	safe.min_side_px = 24
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	safe.add_child(vb)

	# The winner gets the big panel.
	_win_panel = MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 8.0)
	_win_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_win_panel.size_flags_stretch_ratio = 1.7
	_win_panel.climb = Vector2(0.0, 70.0)
	_win_panel.pad = Vector4(34.0, 22.0, 34.0, 88.0)
	_win_panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.60), false, 1.0, 0.24, 170.0))
	vb.add_child(_win_panel)
	_win_bust = DriverPortrait.make(9.0)
	_win_panel.add_art(_win_bust)
	_win_bust.stand(920.0, 1.0, -310.0, 150.0)
	_win_car = CarPortrait.make(36.0, Vector2i(1200, 700), 9.0)
	_win_panel.add_art(_win_car)
	_win_car.offset_left = -180.0
	_win_car.offset_right = -180.0
	_win_car.offset_top = 440.0
	_win_car.offset_bottom = -110.0
	var wvb := VBoxContainer.new()
	wvb.add_theme_constant_override("separation", 0)
	_win_panel.add_child(wvb)
	var tag := TougeUIStyle.make_tag(LocaleManager.tr_key("POST_WINNER"), TougeUIStyle.INK, TougeUIStyle.YELLOW, 34)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	wvb.add_child(tag)
	_lbl_winner = TougeUIStyle.make_title("", 140, TougeUIStyle.PAPER, 14)
	wvb.add_child(_lbl_winner)
	_win_bubble = SpeechBubble.make(32, true, false)
	_win_bubble.custom_minimum_size.x = 500.0
	_win_bubble.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	wvb.add_child(_win_bubble)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wvb.add_child(spacer)
	_lbl_reason = TougeUIStyle.make_title("", 42, TougeUIStyle.YELLOW, 9)
	_lbl_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wvb.add_child(_lbl_reason)
	_lbl_rivalry = TougeUIStyle.make_label("", 27, TougeUIStyle.PAPER, true)
	_lbl_rivalry.add_theme_constant_override("outline_size", 10)
	_lbl_rivalry.add_theme_color_override("font_outline_color", TougeUIStyle.INK)
	wvb.add_child(_lbl_rivalry)

	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", -8)
	vb.add_child(grid)
	_lbl_spd_val = _add_metric_card(grid, LocaleManager.tr_key("POST_PEAK_SPEED"))
	_lbl_slip_val = _add_metric_card(grid, LocaleManager.tr_key("POST_PEAK_SLIP"))
	_lbl_ot_val = _add_metric_card(grid, LocaleManager.tr_key("POST_OVERTAKES"))
	_lbl_time_val = _add_metric_card(grid, LocaleManager.tr_key("POST_ELAPSED"))

	var hl_card := MangaPanel.make(Color(0.075, 0.085, 0.16), Color(TougeUIStyle.PAPER, 0.8), 5.0)
	hl_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hl_card.dots = Color(0.20, 0.28, 0.55, 0.6)
	hl_card.pad = Vector4(30.0, 22.0, 30.0, 22.0)
	vb.add_child(hl_card)
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 12)
	hl_card.add_child(hvb)
	hvb.add_child(TougeUIStyle.make_title(LocaleManager.tr_key("POST_HIGHLIGHTS_HEADER"), 38, TougeUIStyle.YELLOW))
	_highlights_box = VBoxContainer.new()
	_highlights_box.add_theme_constant_override("separation", 10)
	hvb.add_child(_highlights_box)

	# And the one who lost gets the last word.
	_lose_panel = MangaPanel.make(TougeUIStyle.INK, TougeUIStyle.PAPER, 5.0)
	_lose_panel.custom_minimum_size.y = 250.0
	_lose_panel.climb = Vector2(24.0, 0.0)
	_lose_panel.pad = Vector4(330.0, 44.0, 30.0, 16.0)
	_lose_panel.add_art(TougeUIStyle.make_lines(Color(0.0, 0.0, 0.0, 0.45), true, 1.0, 0.0, 90.0))
	vb.add_child(_lose_panel)
	_lose_bust = DriverPortrait.make(8.0)
	_lose_panel.add_art(_lose_bust)
	_lose_bust.stand(470.0, 0.0, 170.0, -38.0)
	_lose_bubble = SpeechBubble.make(30, false, true)
	_lose_bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lose_panel.add_child(_lose_bubble)
	var lost := TougeUIStyle.make_tag(LocaleManager.tr_key("POST_LOSER"), TougeUIStyle.INK, TougeUIStyle.PAPER, 28)
	_lose_panel.add_art(lost)
	lost.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	lost.offset_left = 18.0
	lost.offset_top = -58.0
	lost.offset_bottom = -14.0

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 24)
	vb.add_child(top_row)
	var btn_rematch := Button.new()
	btn_rematch.text = LocaleManager.tr_key("BTN_REMATCH")
	btn_rematch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(btn_rematch, false, 124, 38)
	btn_rematch.pressed.connect(func(): rematch_pressed.emit())
	top_row.add_child(btn_rematch)
	var btn_hub := Button.new()
	btn_hub.text = LocaleManager.tr_key("POST_BACK_HUB")
	btn_hub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(btn_hub, false, 124, 38)
	btn_hub.pressed.connect(func(): back_to_hub_pressed.emit())
	top_row.add_child(btn_hub)

	_btn_next = Button.new()
	_btn_next.text = LocaleManager.tr_key("POST_NEXT_CHALLENGE")
	TougeUIStyle.style_slab_button(_btn_next, true, 144, 50)
	_btn_next.pressed.connect(func(): next_challenge_pressed.emit())
	vb.add_child(_btn_next)

	_btn_auto = Button.new()
	_btn_auto.pressed.connect(_toggle_autoplay)
	vb.add_child(_btn_auto)


func _add_metric_card(row: HBoxContainer, title: String) -> Label:
	var panel := MangaPanel.make(TougeUIStyle.PAPER, TougeUIStyle.INK, 6.0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.lean = Vector2(22.0, 22.0)
	panel.pad = Vector4(18.0, 12.0, 18.0, 12.0)
	row.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	panel.add_child(vb)
	var val := TougeUIStyle.make_title("—", 50, TougeUIStyle.RED, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(val)
	var what := TougeUIStyle.make_label("", 24, TougeUIStyle.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	what.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	TougeUIStyle.fit(what, title, 24, 200.0)
	vb.add_child(what)
	return val


func show_results(da: DriverProfile, db: DriverProfile, stats: Dictionary) -> void:
	var w_slot := int(stats.get("winner_slot", 0))
	var winner := da if w_slot == 0 else db
	var reason_key := str(stats.get("finish_reason_key", "HUD_WIN_BY_FINISH"))

	TougeUIStyle.fit(_lbl_winner, LocaleManager.tr_key(winner.name_key), 140, 930.0)
	_win_panel.recolor(winner.get_page_color(), TougeUIStyle.PAPER)
	_win_bust.show_driver(winner)
	var loser := db if w_slot == 0 else da
	_win_bubble.say(LocaleManager.tr_key("QUOTE_%s_WIN" % String(winner.driver_id).to_upper()))
	_lose_panel.recolor(loser.get_page_color().darkened(0.45), TougeUIStyle.PAPER)
	_lose_bust.show_driver(loser)
	_lose_bubble.say(LocaleManager.tr_key("QUOTE_%s_LOSE" % String(loser.driver_id).to_upper()))
	_win_car.show_car(WorldSim.get_vehicle_by_id(winner.default_vehicle_id))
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
	_lbl_spd_val.text = "%d" % int(roundf(best_spd))
	_lbl_slip_val.text = "%.0f°" % best_slip
	_lbl_ot_val.text = "%d" % int(stats.get("overtake_count", 0))
	_lbl_time_val.text = "%d:%04.1f" % [int(float(stats.get("elapsed_s", 0.0)) / 60.0), fmod(float(stats.get("elapsed_s", 0.0)), 60.0)]

	for ch in _highlights_box.get_children():
		ch.queue_free()
	var said: Dictionary = stats.get("advice", {})
	if not said.is_empty():
		var ours: DriverProfile = said["driver"]
		var had := WorldSim.get_advice(ours.driver_id)
		for text: String in [LocaleManager.tr_key("POST_ADVICE_FMT") % [int(said["calls"]), int(said["right"]), int(said["wrong"])],
				LocaleManager.tr_key("POST_ADVICE_ALL_FMT") % [LocaleManager.tr_key(ours.name_key), int(had[0]), int(had[1]), int(had[3]) * 100 / maxi(int(had[2]), 1)]]:
			_highlights_box.add_child(TougeUIStyle.make_label("★ " + text, 32, TougeUIStyle.YELLOW, true))
	var hls: Array = stats.get("highlights", [])
	if not said.is_empty():
		hls = hls.slice(0, 3)
	if hls.is_empty():
		_highlights_box.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("POST_NO_HIGHLIGHTS"), 30, TougeUIStyle.TEXT_SECONDARY, false))
	else:
		for line in hls:
			var l := TougeUIStyle.make_label("▸ %s" % str(line), 30, TougeUIStyle.TEXT_PRIMARY, false)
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
	TougeUIStyle.style_slab_button(_btn_auto, on, 100, 30, TougeUIStyle.YELLOW)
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
