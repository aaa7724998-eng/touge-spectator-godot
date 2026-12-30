class_name SpectatorHUD
extends CanvasLayer

## Portrait-First Live Spectator Broadcast HUD (1080x2400 / 9:20 reference):
## - Top Broadcast Header (~12-14%): Track/Direction, Round, Gap, Progress, FPS pill
## - Middle Battle Viewport (~56-60%): Completely unobstructed (transient 3-2-1 only)
## - Bottom Telemetry & Thumb Zone (~26-28%): Dual-driver cards + >=48dp controls

## Moments worth a panel of their own; everything else gets a line of text.
const CUT_IN_MOMENTS: Array[StringName] = [&"all_out", &"final_gamble", &"cracked"]

const SPURT_FIGHT_M: float = 60.0   # further apart than this and nobody is told to hold their breath
const SPURT_WORD_S: float = 1.3

signal back_to_hub_pressed
signal challenge_watch_requested(challenge: Dictionary)
signal rematch_pressed
signal custom_race_requested(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)

var rule_controller: RaceRuleController = null
var broadcast_director: BroadcastDirector = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
const DOCK_STAYS_S: float = 4.0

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
var _role_tags: Array[PanelContainer] = []
var _map: RoadMap
var _sound: SoundWord
var _rush: ColorRect
var _cut_in: CutIn
var _drain: DrainPanel
var _page: MangaMoment
var _page_leader: int = -1                 # whose strip comes after the drawn page
var _talk: RaceTalk
var _calls: CallPanel
var _strategist: Strategist
var _lbl_song: Label
var _song_s: float = 0.0
var _top_panel: MangaPanel
var _in_spurt: bool = false
var _cost_ms: float = 0.0
var _dock: PanelContainer                  # the buttons: away while nobody touches the screen
var _touched_s: float = 0.0
var _spurt_word_s: float = 0.0
var _rivalry_modal: RivalryAlertModal


func _ready() -> void:
	layer = 10
	_build_hud()
	EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	EventBus.overtake_occurred.connect(_on_overtake)
	EventBus.last_spurt_started.connect(_on_last_spurt)
	EventBus.drain_hooked.connect(_on_drain_hooked)
	EventBus.manga_moment.connect(_on_manga_moment)
	EventBus.round_started.connect(func(_round: int, _lead: int) -> void: _end_spurt())
	EventBus.thermal_warning.connect(_on_thermal_warning)
	EventBus.slowmo_state_changed.connect(_on_slowmo_changed)
	EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	Jukebox.song_started.connect(func(title: String, artist: String) -> void:
		TougeUIStyle.fit(_lbl_song, "BGM  %s" % title + (" / %s" % artist if not artist.is_empty() else ""), 32, 700.0)
		_song_s = 6.0
	)
	SimClock.playback_speed_changed.connect(_on_playback_speed_changed)


func bind_race(
	p_rules: RaceRuleController,
	p_cam: BroadcastDirector,
	va: TougeVehicle,
	vb: TougeVehicle
) -> void:
	rule_controller = p_rules
	broadcast_director = p_cam
	vehicle_a = va
	vehicle_b = vb
	_last_countdown_num = -1
	_cut_in.reset()
	_drain.reset()
	_page.reset()
	_page_leader = -1
	_calls.reset()
	_strategist = va.duel.strategist if va.duel != null else null
	if _strategist != null:
		_strategist.asked.connect(func() -> void: _calls.ask(_strategist, vehicle_a.duel.both[1 - _strategist.car]))
		_strategist.answered.connect(_on_calls_made)
	_talk.begin_race(va.driver_profile, vb.driver_profile)
	_end_spurt()
	(_card_a["face"] as DriverPortrait).show_driver(va.driver_profile)
	(_card_b["face"] as DriverPortrait).show_driver(vb.driver_profile)
	_sync_cam_button_highlights()


## Any touch brings the buttons back
func _input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed():
		_touched_s = 0.0


func set_hud_active(active: bool) -> void:
	_touched_s = 0.0
	visible = active
	if not active:
		SimClock.think(false)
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
	var top_panel := MangaPanel.make(Color(TougeUIStyle.INK, 0.86), TougeUIStyle.PAPER, 5.0)
	_top_panel = top_panel
	top_panel.climb = Vector2(0.0, 26.0)
	top_panel.dots = Color(0.55, 0.05, 0.10, 0.55)
	top_panel.pad = Vector4(24.0, 14.0, 24.0, 40.0)
	main_vb.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_vb)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 12)
	top_vb.add_child(meta_row)
	_lbl_track_dir = TougeUIStyle.make_title("", 27, TougeUIStyle.YELLOW)
	_lbl_track_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_track_dir.clip_text = true
	meta_row.add_child(_lbl_track_dir)
	_lbl_fps_thermal = TougeUIStyle.make_label("", 20, TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	meta_row.add_child(_lbl_fps_thermal)

	# Two names, and the only number that matters between them
	var battle_row := HBoxContainer.new()
	battle_row.add_theme_constant_override("separation", 14)
	top_vb.add_child(battle_row)
	for slot in range(2):
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 2)
		var tag := TougeUIStyle.make_tag("", TougeUIStyle.RED, TougeUIStyle.PAPER, 22)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if slot == 0 else Control.SIZE_SHRINK_END
		side.add_child(tag)
		_role_tags.append(tag)
		var who := TougeUIStyle.make_title("", 44, TougeUIStyle.PAPER, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_LEFT if slot == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
		who.clip_text = true
		side.add_child(who)
		if slot == 0:
			_lbl_name_a = who
			battle_row.add_child(side)
			_lbl_gap = TougeUIStyle.make_title("", 56, TougeUIStyle.YELLOW, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
			_lbl_gap.custom_minimum_size = Vector2(290, 0)
			_lbl_gap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			battle_row.add_child(_lbl_gap)
		else:
			_lbl_name_b = who
			battle_row.add_child(side)

	_progress_bar = ProgressBar.new()
	_progress_bar.max_value = 100.0
	TougeUIStyle.style_slab_bar(_progress_bar, TougeUIStyle.RED, 12)
	top_vb.add_child(_progress_bar)
	_lbl_sector = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_SECONDARY, true, HORIZONTAL_ALIGNMENT_CENTER)
	top_vb.add_child(_lbl_sector)

	# What is happening, right beneath the header
	var toast_box := VBoxContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_theme_constant_override("separation", 8)
	main_vb.add_child(toast_box)

	_lbl_slowmo = TougeUIStyle.make_title("● %s" % LocaleManager.tr_key("HUD_SLOWMO_BADGE"), 26, TougeUIStyle.RED, 5)
	_lbl_slowmo.visible = false
	toast_box.add_child(_lbl_slowmo)

	_callout_panel = PanelContainer.new()
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel.visible = false
	_callout_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast_box.add_child(_callout_panel)
	_lbl_callout = TougeUIStyle.make_title("", 42, TougeUIStyle.INK, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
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

	_rush = TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.45), false, 0.0, 0.62, 170.0)
	add_child(_rush)
	move_child(_rush, 0)
	_rush.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rush.visible = false

	_cut_in = CutIn.new()
	mid_spacer.add_child(_cut_in)
	_cut_in.anchor_right = 1.0
	_cut_in.offset_top = 6.0
	_cut_in.offset_bottom = 356.0

	_drain = DrainPanel.new()
	mid_spacer.add_child(_drain)
	_drain.anchor_right = 1.0
	_drain.offset_top = 6.0
	_drain.offset_bottom = 426.0

	var above := Control.new()             # over the cards, inside the safe area like them
	above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area.add_child(above)
	_calls = CallPanel.new()
	above.add_child(_calls)
	_calls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_calls.offset_top = -CallPanel.TALL_PX
	_calls.called.connect(func(call: int) -> void: vehicle_a.duel.answer(call))

	_page = MangaMoment.new()
	add_child(_page)
	move_child(_page, 0)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_talk = RaceTalk.new()
	mid_spacer.add_child(_talk)
	_talk.anchor_right = 1.0
	_talk.offset_top = 12.0
	_talk.offset_bottom = 12.0 + RaceTalk.TALL_PX

	_sound = SoundWord.new()
	mid_spacer.add_child(_sound)
	_sound.anchor_right = 1.0
	_sound.anchor_top = 0.24
	_sound.anchor_bottom = 0.66

	_map = RoadMap.new()
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.thick = 5.0
	mid_spacer.add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_map.offset_right = 250.0
	_map.offset_top = -250.0

	_lbl_song = TougeUIStyle.make_label("", 32, TougeUIStyle.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	mid_spacer.add_child(_lbl_song)
	_lbl_song.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_lbl_song.offset_left = -760.0
	_lbl_song.offset_right = -10.0
	_lbl_song.offset_top = -56.0
	_lbl_song.visible = false

	_lbl_countdown = TougeUIStyle.make_title("", 330, TougeUIStyle.YELLOW, 26, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	_dock = PanelContainer.new()
	_dock.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(Color(TougeUIStyle.INK, 0.90), Color(TougeUIStyle.PAPER, 0.5), 0, 3, 3, 3, 3, 22, 14))
	bot_vb.add_child(_dock)

	var dock_vb := VBoxContainer.new()
	dock_vb.add_theme_constant_override("separation", 10)
	_dock.add_child(dock_vb)

	# Camera chips row (5 modes, >=48dp tall)
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 14)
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
		TougeUIStyle.style_slab_button(b, false, 104, 28, TougeUIStyle.YELLOW)
		b.pressed.connect(func():
			if broadcast_director != null:
				broadcast_director.set_mode(m_val)
		)
		cam_row.add_child(b)
		_cam_buttons.append({"btn": b, "mode": m_val})

	# Utility action row: Switch Focus | Speed | Hub
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 18)
	dock_vb.add_child(util_row)

	var btn_swap := Button.new()
	btn_swap.text = LocaleManager.tr_key("HUD_SWAP_SHORT")
	btn_swap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(btn_swap, false, 108, 28)
	btn_swap.pressed.connect(func():
		if broadcast_director != null:
			broadcast_director.toggle_focus_car()
	)
	util_row.add_child(btn_swap)

	_btn_speed = Button.new()
	_btn_speed.text = LocaleManager.tr_key("HUD_SPEED_CTRL_FMT") % SimClock.user_speed_scale
	_btn_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(_btn_speed, false, 108, 28)
	_btn_speed.pressed.connect(func():
		SimClock.cycle_user_speed_scale()
	)
	util_row.add_child(_btn_speed)

	var btn_hub := Button.new()
	btn_hub.text = LocaleManager.tr_key("HUD_BACK_HUB")
	btn_hub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_slab_button(btn_hub, false, 108, 28)
	btn_hub.pressed.connect(func(): back_to_hub_pressed.emit())
	util_row.add_child(btn_hub)


func _on_calls_made() -> void:
	var us := vehicle_a if _strategist.car == 0 else vehicle_b
	var him := vehicle_b if _strategist.car == 0 else vehicle_a
	WorldSim.note_call(him.driver_profile.driver_id, not _strategist.attacks, int(_strategist.last["theirs"]))
	_calls.show_calls(_strategist, us.driver_profile, him.driver_profile)


func _show_calls(real_dt: float) -> void:
	var asks := _strategist != null and _strategist.is_asking and rule_controller.state == RaceRuleController.State.RACING
	SimClock.think(asks)
	if _strategist != null:
		_calls.advance(real_dt, _strategist, vehicle_a.duel._m)


func _build_driver_telemetry_card(slot: int, accent: Color) -> Dictionary:
	var pc := MangaPanel.make(Color(TougeUIStyle.INK, 0.84), TougeUIStyle.PAPER, 4.0)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.pad = Vector4(20.0, 12.0, 20.0, 14.0)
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
	var lbl_code := TougeUIStyle.make_title("", 26, TougeUIStyle.PAPER)
	lbl_code.clip_text = true
	lbl_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lbl_code)
	var lbl_style := TougeUIStyle.make_label("", 24, TougeUIStyle.ACCENT_GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(lbl_style)

	var spd_row := HBoxContainer.new()
	spd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_row.add_theme_constant_override("separation", 8)
	vb.add_child(spd_row)
	var lbl_speed := TougeUIStyle.make_title("0", 64, TougeUIStyle.PAPER)
	lbl_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(lbl_speed)
	var frame := Control.new()        # the face, cut off by the row
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2(150.0, 92.0)
	spd_row.add_child(frame)
	var face := DriverPortrait.make(6.0)
	frame.add_child(face)
	face.stand(190.0, 0.5, 0.0, -14.0)
	var lbl_gear := TougeUIStyle.make_title("1", 64, TougeUIStyle.YELLOW, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_gear.size_flags_vertical = Control.SIZE_SHRINK_END
	spd_row.add_child(lbl_gear)

	var bar_rpm := ProgressBar.new()
	bar_rpm.max_value = 100.0
	TougeUIStyle.style_slab_bar(bar_rpm, accent, 14)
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
	stress_row.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("HUD_PRESSURE_SHORT"), 25, TougeUIStyle.TEXT_SECONDARY, true))
	var bar_pressure := ProgressBar.new()
	bar_pressure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_pressure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_pressure.max_value = 100.0
	TougeUIStyle.style_slab_bar(bar_pressure, TougeUIStyle.YELLOW, 20)
	stress_row.add_child(bar_pressure)

	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(foot)
	var lbl_slip := TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_SECONDARY, false)
	lbl_slip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(lbl_slip)
	var lbl_lights := TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	foot.add_child(lbl_lights)

	return {
		"root": pc,
		"hue": accent,
		"face": face,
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
	row.add_child(TougeUIStyle.make_label(LocaleManager.tr_key(label_key), 22, TougeUIStyle.TEXT_MUTED, true))
	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 100.0
	TougeUIStyle.style_slab_bar(bar, color, 12)
	row.add_child(bar)
	return bar


## The bar shows the rubber that is left: it shrinks, then turns red.
func _show_tire_left(bar: ProgressBar, wear: float) -> void:
	bar.value = (1.0 - wear) * 100.0
	bar.modulate = Color(5.0, 0.3, 0.45) if wear > TougeVehicle.WORN_WARNING else Color.WHITE


func _update_driver_card(card: Dictionary, v: TougeVehicle, is_focused: bool) -> void:
	if v == null or v.vehicle_spec == null or v.driver_profile == null:
		return
	var hue := v.driver_profile.accent_color
	var panel := card["root"] as MangaPanel
	panel.dots = Color(hue, 0.20)
	panel.recolor(Color(TougeUIStyle.INK, 0.84), TougeUIStyle.YELLOW if is_focused else Color(TougeUIStyle.PAPER, 0.7))
	if card["hue"] != hue:
		card["hue"] = hue
		TougeUIStyle.style_slab_bar(card["rpm"], hue.lightened(0.15), 14)

	var t := v.get_telemetry()
	(card["code"] as Label).text = "%s · %s" % [LocaleManager.tr_key(v.driver_profile.name_key), v.vehicle_spec.chassis_code]
	var tag := LocaleManager.tr_key(v.get_style_key())
	if v.is_gutter_hooked:
		tag = LocaleManager.tr_key("TAG_GUTTER")
	elif v.is_gamble_active:
		tag = LocaleManager.tr_key("TAG_GAMBLE")
	(card["style"] as Label).text = tag
	(card["speed"] as Label).text = "%d" % int(roundf(float(t["speed_kmh"])))
	(card["gear"] as Label).text = "%d" % int(t["gear"])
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

	if rule_controller != null and rule_controller.state == RaceRuleController.State.RACING:
		_touched_s += real_dt
	_dock.modulate.a = move_toward(_dock.modulate.a, 0.0 if _touched_s > DOCK_STAYS_S else 1.0, real_dt * 5.0)
	_dock.visible = _dock.modulate.a > 0.0

	_song_s -= real_dt
	_lbl_song.visible = _song_s > 0.0
	_lbl_song.modulate.a = clampf(_song_s, 0.0, 1.0)

	_lbl_fps_thermal.text = "%d FPS · %s" % [
		Engine.get_frames_per_second(),
		LocaleManager.tr_key(ThermalGovernor.get_tier_label_key()),
	]

	if rule_controller == null or vehicle_a == null or vehicle_b == null:
		return
	if vehicle_a.duel != null:         # can the phone keep up? Milliseconds a tick, 8.3 is all there is
		_lbl_fps_thermal.text = LocaleManager.tr_key("HUD_REAL_FMT") % [Engine.get_frames_per_second(), _show_cost(real_dt), vehicle_a.duel.worst_usec / 1000.0]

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

	for slot in range(2):
		var driver := (vehicle_a if slot == 0 else vehicle_b).driver_profile
		TougeUIStyle.fit(_lbl_name_a if slot == 0 else _lbl_name_b, LocaleManager.tr_key(driver.name_key), 44, 320.0)
		var role := role_a if slot == 0 else role_b
		TougeUIStyle.get_tag_label(_role_tags[slot]).text = LocaleManager.tr_key(role)
		(_role_tags[slot].get_theme_stylebox("panel") as StyleBoxFlat).bg_color = driver.get_page_color()
	_show_calls(real_dt)
	_show_page(real_dt)
	_show_spurt(real_dt)
	_show_talk(real_dt, snap)
	_show_map(r)
	_show_rush(focus_car)
	_lbl_gap.text = LocaleManager.format_gap_meters(float(snap["gap_m"]))
	_progress_bar.value = float(snap["progress_ratio"]) * 100.0

	# Transient 3-2-1 countdown inside central battle viewport
	var st := int(snap["state"])
	if st == RaceRuleController.State.COUNTDOWN:
		var ct := float(snap["countdown_timer"])
		var num := maxi(1, int(ceilf(ct)))
		TougeUIStyle.fit(_lbl_countdown, str(num), 420, 1000.0)
		_lbl_countdown.modulate = Color.WHITE if num > 1 else Color(1.0, 0.35, 0.3)
		_lbl_countdown.visible = true
		_last_countdown_num = num
	elif st == RaceRuleController.State.RACING and _last_countdown_num > 0:
		TougeUIStyle.fit(_lbl_countdown, LocaleManager.tr_key("HUD_COUNTDOWN_GO"), 300, 1000.0)
		_lbl_countdown.modulate = Color.WHITE
		_sound.shout(&"start", TougeUIStyle.PAPER, true)
		_lbl_countdown.visible = true
		_last_countdown_num = -1
		get_tree().create_timer(0.65).timeout.connect(func():
			if is_instance_valid(_lbl_countdown) and rule_controller != null and rule_controller.state == RaceRuleController.State.RACING:
				_lbl_countdown.visible = false
		)
	elif st != RaceRuleController.State.RACING:
		_lbl_countdown.visible = false

	var focus_slot := broadcast_director.focus_slot if broadcast_director != null else 0
	_update_driver_card(_card_a, vehicle_a, focus_slot == 0)
	_update_driver_card(_card_b, vehicle_b, focus_slot == 1)


func _show_cost(real_dt: float) -> float:
	_cost_ms = lerpf(_cost_ms, vehicle_a.duel.spent_usec / 1000.0, clampf(real_dt * 2.0, 0.0, 1.0))
	return _cost_ms


func _sync_cam_button_highlights() -> void:
	var cur_mode := broadcast_director.mode if broadcast_director != null else BroadcastDirector.CameraMode.AUTO
	for item in _cam_buttons:
		var b: Button = item["btn"]
		var m: BroadcastDirector.CameraMode = item["mode"]
		TougeUIStyle.style_slab_button(b, m == cur_mode, 104, 28, TougeUIStyle.YELLOW)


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
	if not (maneuver_id in CUT_IN_MOMENTS and _cut_in.play(vehicle_a if slot == 0 else vehicle_b, LocaleManager.tr_key(label_key), slot == 0)):
		_show_callout("%s　%s" % [_driver_name(slot), LocaleManager.tr_key(label_key)], col, 2.0)
	if maneuver_id in [&"mistake", &"cracked", &"understeer", &"wall_hit"]:
		_talk.hear_slip(slot)
	elif maneuver_id == &"finish":
		_talk.hush()
	_sound.shout(maneuver_id, TougeUIStyle.PAPER if col == TougeUIStyle.ACCENT_GOLD else TougeUIStyle.RED, slot == 0)


func _on_overtake(new_leader: int, _speed_kmh: float) -> void:
	_talk.hear_pass(new_leader)
	_cut_in.play(vehicle_a if new_leader == 0 else vehicle_b, LocaleManager.tr_key("MOVE_PASSED"), new_leader == 0, true)
	_sound.shout(&"overtake", TougeUIStyle.PAPER, new_leader == 0)


func _on_drain_hooked(slot: int) -> void:
	if visible and not _cut_in.visible and not _page.visible and _drain.play(vehicle_a if slot == 0 else vehicle_b):
		_sound.shout(&"drain", TougeUIStyle.YELLOW, slot == 0)


## The pass as a drawn page. Who it was comes afterwards, or the strip would cover the picture.
func _on_manga_moment(new_leader: int) -> void:
	if not visible:
		return
	SimClock.hold(MangaMoment.STANDS_S)
	_cut_in.reset()
	_page_leader = new_leader
	_page.play()


func _show_page(real_dt: float) -> void:
	if not _page.visible:
		return
	var camera := get_viewport().get_camera_3d()
	var middle := (vehicle_a.global_position + vehicle_b.global_position) * 0.5 + Vector3.UP * 0.4
	var centre := Vector2(0.5, 0.45)
	if camera != null and not camera.is_position_behind(middle):
		centre = camera.unproject_position(middle) / get_viewport().get_visible_rect().size
	_page.advance(real_dt, centre.clamp(Vector2(0.2, 0.2), Vector2(0.8, 0.8)))
	if not _page.visible and _page_leader >= 0:
		_cut_in.play(vehicle_a if _page_leader == 0 else vehicle_b, LocaleManager.tr_key("MOVE_PASSED"), _page_leader == 0, true)
		_page_leader = -1


## The end is near: the header turns red and counts the metres. The big word is only for a fight.
func _on_last_spurt(leader_slot: int, gap_m: float) -> void:
	_in_spurt = true
	_top_panel.dots = Color(1.0, 0.75, 0.1, 0.50)
	_top_panel.recolor(Color(0.46, 0.02, 0.05, 0.92), TougeUIStyle.YELLOW)
	TougeUIStyle.style_slab_bar(_progress_bar, TougeUIStyle.YELLOW, 12)
	if gap_m > SPURT_FIGHT_M:
		return
	_spurt_word_s = SPURT_WORD_S
	TougeUIStyle.fit(_lbl_countdown, LocaleManager.tr_key("HUD_LAST_SPURT"), 300, 1000.0)
	_lbl_countdown.modulate = Color.WHITE
	_lbl_countdown.visible = true
	_sound.shout(&"last_spurt", TougeUIStyle.RED, true)
	_talk.hear_last_spurt(leader_slot)


func _end_spurt() -> void:
	_in_spurt = false
	_spurt_word_s = 0.0
	_top_panel.dots = Color(0.55, 0.05, 0.10, 0.55)
	_top_panel.recolor(Color(TougeUIStyle.INK, 0.86), TougeUIStyle.PAPER)
	TougeUIStyle.style_slab_bar(_progress_bar, TougeUIStyle.RED, 12)
	_talk.hush()


func _show_spurt(real_dt: float) -> void:
	if not _in_spurt:
		return
	_lbl_sector.text = LocaleManager.tr_key("HUD_METRES_LEFT_FMT") % int(rule_controller.get_metres_left())
	_lbl_sector.add_theme_color_override("font_color", TougeUIStyle.YELLOW)
	if _spurt_word_s > 0.0:
		_spurt_word_s -= real_dt
		if _spurt_word_s <= 0.0:
			_lbl_countdown.visible = false


func _show_talk(real_dt: float, snap: Dictionary) -> void:
	if int(snap["state"]) == RaceRuleController.State.RACING and not rule_controller.line_crossed:
		var leader := int(snap["front_slot"])
		_talk.watch(real_dt, leader, absf(float(snap["gap_m"])), (vehicle_a if leader == 0 else vehicle_b).pressure)
	_talk.advance(real_dt, _cut_in.visible or _drain.visible or _page.visible or _spurt_word_s > 0.0)


## Where both cars are on the mountain.
func _show_map(rule: RaceRule) -> void:
	if WorldSim.track_data == null or vehicle_a.track_query == null:
		return
	_map.show_track(WorldSim.track_data)
	var total := maxf(vehicle_a.track_query.total_length_m, 1.0)
	var spots := []
	for car: TougeVehicle in [vehicle_b, vehicle_a]:
		var share := car.track_progress_m / total
		if rule != null and rule.direction == RaceRule.Direction.UPHILL:
			share = 1.0 - share
		spots.append([share, car.driver_profile.accent_color, 11.0])
	_map.show_spots(spots)


## Lines rush in when it gets fast or when somebody is about to crack.
func _show_rush(car: TougeVehicle) -> void:
	var fast := smoothstep(105.0, 165.0, car.speed_kmh) * 0.7
	var strain := smoothstep(0.7, 1.0, maxf(vehicle_a.pressure, vehicle_b.pressure)) * 0.8
	var strength := maxf(maxf(fast, strain), 0.42 if _in_spurt else 0.0)
	_rush.visible = strength > 0.02
	(_rush.material as ShaderMaterial).set_shader_parameter("strength", strength)


func _on_thermal_warning(slot: int, warning_key: String) -> void:
	_show_callout("⚠ %s　%s" % [_driver_name(slot), LocaleManager.tr_key(warning_key)], TougeUIStyle.ACCENT_ORANGE, 1.7)


func _on_slowmo_changed(active: bool) -> void:
	_lbl_slowmo.visible = active


func _show_callout(text: String, color: Color, dur: float) -> void:
	TougeUIStyle.fit(_lbl_callout, text, 42, 930.0)
	var alarm := color != TougeUIStyle.ACCENT_GOLD
	_lbl_callout.add_theme_color_override("font_color", TougeUIStyle.PAPER if alarm else TougeUIStyle.INK)
	_callout_panel.add_theme_stylebox_override("panel", TougeUIStyle.make_slab(TougeUIStyle.RED if alarm else TougeUIStyle.YELLOW, TougeUIStyle.INK, 6, 0.14, 34, 8))
	_callout_panel.visible = true
	_callout_timer = dur
