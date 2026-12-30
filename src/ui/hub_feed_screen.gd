class_name HubFeedScreen
extends Control

## Portrait-first Hub / Rivalry Feed (主畫面／挑戰動態)
## Shows live AI challenges, current pass turf king, and thumb-friendly custom setup.

signal challenge_selected(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule, reason_key: String)
signal test_drive_pressed

const BOSS_TAPS: int = 7
var _title_taps: int = 0
var _title_tapped_ms: int = 0
var _safe: PortraitSafeArea
var _turf_row: HBoxContainer
var _music_btn: Button
var _sound_btn: Button
var _music_help: Label
const TURF_TILE_PX: float = 158.0
var _custom_stages: Array[MangaPanel] = []
var _custom_cars: Array[CarPortrait] = []
var _custom_busts: Array[DriverPortrait] = []
var _tab_feed_btn: Button
var _tab_custom_btn: Button
var _feed_view: Control
var _custom_view: Control
var _feed_list: VBoxContainer
var _primary_cta: Button

var _opt_driver_a: OptionButton
var _opt_driver_b: OptionButton
var _opt_track: OptionButton
var _opt_rule: OptionButton
var _opt_fps: OptionButton
var _fps_values: Array[int] = [60, 90, 120]

var _showing_custom: bool = false
var _feed_items: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	refresh_feed()


## No songs yet: look again and say where they belong. With songs: on and off.
func _on_music_pressed() -> void:
	if Jukebox.count_songs() == 0:
		Jukebox.ask_and_rescan()
		_music_help.visible = Jukebox.count_songs() == 0
	else:
		Jukebox.set_enabled(not Jukebox.enabled)
	_show_music()


func _show_sound() -> void:
	_sound_btn.text = LocaleManager.tr_key("SOUND_OFF" if CarVoice.is_muted() else "SOUND_ON")
	TougeUIStyle.style_slab_button(_sound_btn, not CarVoice.is_muted(), 88, 28, TougeUIStyle.YELLOW)


func _show_music() -> void:
	var count := Jukebox.count_songs()
	_music_btn.text = LocaleManager.tr_key("MUSIC_NONE") if count == 0 else LocaleManager.tr_key("MUSIC_ON_FMT" if Jukebox.enabled else "MUSIC_OFF_FMT") % count
	TougeUIStyle.style_slab_button(_music_btn, count > 0 and Jukebox.enabled, 88, 28, TougeUIStyle.YELLOW)
	_music_help.text = LocaleManager.tr_key("MUSIC_HELP")
	if count > 0:
		_music_help.visible = false


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.02, 0.05, 0.55)
	add_child(scrim)

	_safe = PortraitSafeArea.new()
	_safe.min_top_px = 56
	_safe.min_bottom_px = 40
	_safe.min_side_px = 28
	add_child(_safe)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 20)
	_safe.add_child(main_vb)

	# --- COVER ---
	var cover := MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 7.0)
	cover.climb = Vector2(0.0, 34.0)
	cover.dots = Color(0.35, 0.0, 0.03, 0.75)
	cover.pad = Vector4(34.0, 22.0, 34.0, 44.0)
	cover.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.30), true, 1.0, 0.0, 90.0))
	main_vb.add_child(cover)
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 0)
	cover.add_child(hvb)
	var title := TougeUIStyle.make_title("", 176, TougeUIStyle.PAPER, 14)
	TougeUIStyle.fit(title, LocaleManager.tr_key("HUB_TITLE"), 176, 900.0)
	hvb.add_child(title)
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_on_title_input)
	var under := HBoxContainer.new()
	hvb.add_child(under)
	var subtitle := TougeUIStyle.make_title(LocaleManager.tr_key("HUB_SUBTITLE"), 34, TougeUIStyle.YELLOW, 6)
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	under.add_child(subtitle)
	_music_btn = Button.new()
	_music_btn.custom_minimum_size.x = 290.0
	_music_btn.pressed.connect(_on_music_pressed)
	under.add_child(_music_btn)
	_sound_btn = Button.new()
	_sound_btn.custom_minimum_size.x = 170.0
	_sound_btn.pressed.connect(func() -> void:
		CarVoice.set_muted(not CarVoice.is_muted())
		_show_sound()
	)
	under.add_child(_sound_btn)
	_show_sound()
	_music_help = TougeUIStyle.make_label("", 28, TougeUIStyle.PAPER, true)
	_music_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_music_help.visible = false
	hvb.add_child(_music_help)
	Jukebox.library_changed.connect(_show_music)
	_show_music()

	# --- WHO RULES WHICH PASS ---
	_turf_row = HBoxContainer.new()
	_turf_row.add_theme_constant_override("separation", 10)
	var turf_scroll := ScrollContainer.new()      # more passes than fit side by side: swipe
	turf_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	turf_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	turf_scroll.custom_minimum_size.y = 184.0
	turf_scroll.add_child(_turf_row)
	main_vb.add_child(turf_scroll)

	# --- TABS ---
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 22)
	main_vb.add_child(tab_row)

	_tab_feed_btn = Button.new()
	_tab_feed_btn.text = LocaleManager.tr_key("HUB_TAB_FEED")
	_tab_feed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_feed_btn.pressed.connect(func(): _set_tab(false))
	tab_row.add_child(_tab_feed_btn)

	_tab_custom_btn = Button.new()
	_tab_custom_btn.text = LocaleManager.tr_key("HUB_TAB_CUSTOM")
	_tab_custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_custom_btn.pressed.connect(func(): _set_tab(true))
	tab_row.add_child(_tab_custom_btn)

	# --- BODY STACK (EXPANDING) ---
	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vb.add_child(body)

	# Feed view (scrollable vertical rivalry feed)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_feed_view = scroll

	var feed_vb := VBoxContainer.new()
	feed_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_vb.add_theme_constant_override("separation", 20)
	scroll.add_child(feed_vb)

	_feed_list = VBoxContainer.new()
	_feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_list.add_theme_constant_override("separation", 22)
	feed_vb.add_child(_feed_list)

	var btn_refresh := Button.new()
	btn_refresh.text = LocaleManager.tr_key("HUB_REFRESH_FEED")
	TougeUIStyle.style_slab_button(btn_refresh, false, 104, 30)
	btn_refresh.pressed.connect(refresh_feed)
	feed_vb.add_child(btn_refresh)

	# Custom matchup view
	var cust_panel := MangaPanel.make(Color(TougeUIStyle.INK, 0.94), TougeUIStyle.PAPER, 6.0)
	cust_panel.dots = Color(0.45, 0.05, 0.10, 0.55)
	cust_panel.pad = Vector4(36.0, 30.0, 36.0, 30.0)
	cust_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cust_panel.visible = false
	body.add_child(cust_panel)
	_custom_view = cust_panel

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 20)
	cust_panel.add_child(cvb)

	var pair := HBoxContainer.new()
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pair.add_theme_constant_override("separation", 14)
	cvb.add_child(pair)
	for slot in range(2):
		var stage := MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 5.0)
		stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stage.lean = Vector2(0.0, 40.0) if slot == 0 else Vector2(40.0, 0.0)
		stage.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.35), false, 1.0, 0.30, 90.0))
		var bust := DriverPortrait.make(8.0)
		stage.add_art(bust)
		bust.stand(470.0, 0.5, -60.0 if slot == 0 else 60.0, 14.0)
		_custom_busts.append(bust)
		var picture := CarPortrait.make(38.0 if slot == 0 else -38.0, Vector2i(640, 400), 5.0)
		stage.add_art(picture)
		picture.offset_top = 220.0
		pair.add_child(stage)
		_custom_stages.append(stage)
		_custom_cars.append(picture)

	_opt_driver_a = _add_picker(cvb, LocaleManager.tr_key("SETUP_CHALLENGER_A"))
	_opt_driver_b = _add_picker(cvb, LocaleManager.tr_key("SETUP_CHALLENGER_B"))
	_opt_track = _add_picker(cvb, LocaleManager.tr_key("SETUP_TRACK"))
	_opt_rule = _add_picker(cvb, LocaleManager.tr_key("SETUP_RULE"))
	_opt_fps = _add_picker(cvb, LocaleManager.tr_key("SETUP_FPS_CAP"))

	_fill_drivers()
	_opt_driver_a.select(0)
	_opt_driver_b.select(1)

	for t in WorldSim.tracks:
		_opt_track.add_item(LocaleManager.tr_key(t.name_key))
	_opt_track.select(0)
	_opt_track.item_selected.connect(_fill_rules)
	for opt: OptionButton in [_opt_driver_a, _opt_driver_b]:
		opt.item_selected.connect(func(_index: int): _show_custom_cars())
	_fill_rules(0)

	for fps in _fps_values:
		_opt_fps.add_item("%d FPS" % fps)
	var cur_idx := _fps_values.find(ThermalGovernor.preferred_fps_cap)
	_opt_fps.select(cur_idx if cur_idx >= 0 else 0)

	var test_btn := Button.new()
	test_btn.text = LocaleManager.tr_key("TEST_DRIVE_BTN")
	TougeUIStyle.style_slab_button(test_btn, false, 100, 34, TougeUIStyle.YELLOW)
	test_btn.pressed.connect(test_drive_pressed.emit)
	main_vb.add_child(test_btn)

	# --- THUMB-ZONE PRIMARY CTA ---
	_primary_cta = Button.new()
	_primary_cta.custom_minimum_size = Vector2(0, 148)
	TougeUIStyle.style_slab_button(_primary_cta, true, 148, 50)
	_primary_cta.pressed.connect(_on_primary_cta)
	main_vb.add_child(_primary_cta)

	_set_tab(false)


func _add_picker(parent: VBoxContainer, label_text: String) -> OptionButton:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	parent.add_child(vb)
	vb.add_child(TougeUIStyle.make_label(label_text, 26, TougeUIStyle.TEXT_SECONDARY, true))
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(0, 104)
	for state: String in ["normal", "hover", "pressed"]:
		opt.add_theme_stylebox_override(state, TougeUIStyle.make_slab(Color(0.14, 0.14, 0.18), Color(TougeUIStyle.PAPER, 0.6), 3, 0.10))
	opt.get_popup().add_theme_font_override("font", TougeUIStyle.FONT_BOLD)
	opt.get_popup().add_theme_font_size_override("font_size", 38)
	opt.get_popup().add_theme_constant_override("v_separation", 34)
	opt.add_theme_font_override("font", TougeUIStyle.FONT_BOLD)
	opt.add_theme_font_size_override("font_size", 32)
	opt.focus_mode = Control.FOCUS_NONE
	vb.add_child(opt)
	return opt


## Again whenever the hub opens: somebody may have turned up
func _fill_drivers() -> void:
	var roster := WorldSim.get_roster()
	if _opt_driver_a.item_count == roster.size():
		return
	for opt: OptionButton in [_opt_driver_a, _opt_driver_b]:
		var before := maxi(opt.selected, 0)
		opt.clear()
		for d in roster:
			var v := WorldSim.get_vehicle_by_id(d.default_vehicle_id)
			opt.add_item("%s · %s (%s)" % [LocaleManager.tr_key(d.name_key), v.chassis_code if v != null else "", LocaleManager.tr_key(d.style_key)])
		opt.select(before)


## The title, tapped often enough: he comes for whoever is on top just now
func _on_title_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.is_pressed()):
		return
	var now := Time.get_ticks_msec()
	_title_taps = _title_taps + 1 if now - _title_tapped_ms < 900 else 1
	_title_tapped_ms = now
	if _title_taps < BOSS_TAPS:
		return
	_title_taps = 0
	var best := WorldSim.drivers[0]
	for d in WorldSim.drivers:
		if int(WorldSim.win_streaks.get(d.driver_id, 0)) > int(WorldSim.win_streaks.get(best.driver_id, 0)):
			best = d
	var ch := WorldSim.make_boss_challenge(best)
	challenge_selected.emit(ch["driver_a"], ch["driver_b"], ch["rule"], str(ch["reason_key"]))


## Which races a road offers depends on the road: nobody goes down Akagi here, or up Irohazaka.
func _fill_rules(track_index: int) -> void:
	_opt_rule.clear()
	for r in WorldSim.get_rules_for(WorldSim.tracks[track_index]):
		_opt_rule.add_item("%s（%s）" % [LocaleManager.tr_key(r.name_key), LocaleManager.tr_key(r.get_direction_key())])
	_opt_rule.select(0)


func _set_tab(show_custom: bool) -> void:
	_showing_custom = show_custom
	_feed_view.visible = not show_custom
	_custom_view.visible = show_custom
	TougeUIStyle.style_slab_button(_tab_feed_btn, not show_custom, 108, 34, TougeUIStyle.YELLOW)
	TougeUIStyle.style_slab_button(_tab_custom_btn, show_custom, 108, 34, TougeUIStyle.YELLOW)
	if show_custom:
		_show_custom_cars()
	_primary_cta.text = LocaleManager.tr_key("HUB_START_CUSTOM" if show_custom else "HUB_ACCEPT_CHALLENGE")


func refresh_feed() -> void:
	_show_turf()
	if _feed_list == null:
		return
	_fill_drivers()
	for ch in _feed_list.get_children():
		ch.queue_free()
	_feed_items.clear()

	var generated := WorldSim.generate_challenge_feed(3)
	for item in generated:
		_feed_items.append(item)
		_feed_list.add_child(_build_challenge_card(item))


func _show_custom_cars() -> void:
	for slot in range(2):
		var opt := _opt_driver_a if slot == 0 else _opt_driver_b
		var roster := WorldSim.get_roster()
		var driver := roster[clampi(opt.selected, 0, roster.size() - 1)]
		_custom_stages[slot].recolor(driver.get_page_color(), TougeUIStyle.PAPER)
		_custom_busts[slot].show_driver(driver)
		_custom_cars[slot].show_car(WorldSim.get_vehicle_by_id(driver.default_vehicle_id))


## One small map per pass, with the name of whoever rules it.
func _show_turf() -> void:
	for old in _turf_row.get_children():
		old.queue_free()
	for track in WorldSim.tracks:
		var ruler := WorldSim.get_driver_by_id(WorldSim.get_turf_owner_id(track)) if WorldSim.get_turf_owner_id(track) != &"" else null
		var panel := MangaPanel.make(Color(TougeUIStyle.INK, 0.90), Color(TougeUIStyle.PAPER, 0.85), 4.0)
		panel.custom_minimum_size.x = TURF_TILE_PX
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.pad = Vector4(8.0, 8.0, 8.0, 10.0)
		_turf_row.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		panel.add_child(box)
		var map := RoadMap.new()
		map.custom_minimum_size = Vector2(0.0, 92.0)
		map.thick = 4.0
		map.show_track(track)
		box.add_child(map)
		var room := TURF_TILE_PX - 20.0
		var place := TougeUIStyle.make_title("", 26, TougeUIStyle.PAPER, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
		TougeUIStyle.fit(place, LocaleManager.tr_key(track.name_key), 26, room)
		box.add_child(place)
		var who := TougeUIStyle.make_label("", 24, ruler.accent_color.lightened(0.35) if ruler != null else TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
		TougeUIStyle.fit(who, LocaleManager.tr_key(ruler.name_key if ruler != null else "HUB_TURF_NOBODY"), 24, room)
		box.add_child(who)


func _build_challenge_card(item: Dictionary) -> Control:
	var da: DriverProfile = item["driver_a"]
	var db: DriverProfile = item["driver_b"]
	var r: RaceRule = item["rule"]
	var reason_key := str(item["reason_key"])
	var tension := float(item.get("tension", 0.7))

	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 10)

	# Two cars nose to nose, a slanted gutter between them.
	var scene := Control.new()
	scene.custom_minimum_size = Vector2(0.0, 372.0)
	card.add_child(scene)
	for slot in range(2):
		var driver := da if slot == 0 else db
		var half := MangaPanel.make(driver.get_page_color(), TougeUIStyle.PAPER, 6.0)
		half.lean = Vector2(0.0, 90.0) if slot == 0 else Vector2(90.0, 0.0)
		half.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.28), true, 1.0, 0.0, 80.0))
		scene.add_child(half)
		half.anchor_left = 0.0 if slot == 0 else 0.5
		half.anchor_right = 0.5 if slot == 0 else 1.0
		half.anchor_bottom = 1.0
		half.offset_left = 0.0 if slot == 0 else -38.0
		half.offset_right = 38.0 if slot == 0 else 0.0
		half.dots = Color(0.0, 0.0, 0.0, 0.5)
		var bust := DriverPortrait.make(9.0)
		half.add_art(bust)
		bust.stand(390.0, 0.0 if slot == 0 else 1.0, 150.0 if slot == 0 else -150.0, 34.0)
		bust.show_driver(driver)
		var picture := CarPortrait.make(42.0 if slot == 0 else -42.0, Vector2i(640, 400), 5.0)
		half.add_art(picture)
		picture.offset_top = 130.0
		picture.offset_bottom = -52.0
		picture.offset_left = 60.0 if slot == 0 else -60.0
		picture.offset_right = picture.offset_left
		picture.show_car(WorldSim.get_vehicle_by_id(driver.default_vehicle_id))
		var align := HORIZONTAL_ALIGNMENT_LEFT if slot == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var who := TougeUIStyle.make_title("", 54, TougeUIStyle.PAPER, 9, TougeUIStyle.INK, align)
		TougeUIStyle.fit(who, LocaleManager.tr_key(driver.name_key), 54, 390.0)
		scene.add_child(who)
		who.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		who.offset_left = 26.0
		who.offset_right = -26.0
		who.offset_top = -86.0
		who.offset_bottom = -10.0
	var star := Burst.new()
	star.fill = TougeUIStyle.YELLOW
	star.line_px = 5.0
	scene.add_child(star)
	star.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	star.offset_left = -92.0
	star.offset_right = 92.0
	star.offset_top = -84.0
	star.offset_bottom = 84.0
	var versus := TougeUIStyle.make_title("VS", 62, TougeUIStyle.RED, 6, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	versus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	star.add_child(versus)
	versus.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var reason := TougeUIStyle.make_tag(LocaleManager.tr_key(reason_key), TougeUIStyle.YELLOW, TougeUIStyle.INK, 28)
	reason.position = Vector2(18.0, 14.0)
	scene.add_child(reason)
	var heat := TougeUIStyle.make_tag("%s %d%%" % [LocaleManager.tr_key("HUB_TENSION_LABEL"), int(roundf(tension * 100.0))], TougeUIStyle.RED, TougeUIStyle.PAPER, 26)
	scene.add_child(heat)
	heat.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	heat.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	heat.offset_top = 14.0
	heat.offset_right = -18.0

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 22)
	card.add_child(foot)
	var note := MangaPanel.make(Color(TougeUIStyle.INK, 0.92), Color(TougeUIStyle.PAPER, 0.6), 4.0)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.pad = Vector4(22.0, 10.0, 22.0, 12.0)
	foot.add_child(note)
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 2)
	note.add_child(lines)
	var where := TougeUIStyle.make_title("", 32, TougeUIStyle.YELLOW)
	TougeUIStyle.fit(where, "%s · %s" % [LocaleManager.tr_key((item["track"] as TougeTrackData).name_key), LocaleManager.tr_key(r.get_direction_key())], 32, 600.0)
	lines.add_child(where)
	var how := TougeUIStyle.make_label("", 25, TougeUIStyle.TEXT_SECONDARY, false)
	TougeUIStyle.fit(how, LocaleManager.tr_key(r.name_key), 25, 600.0)
	lines.add_child(how)

	var btn := Button.new()
	btn.text = LocaleManager.tr_key("HUB_ACCEPT_CHALLENGE")
	btn.custom_minimum_size = Vector2(300, 116)
	TougeUIStyle.style_slab_button(btn, true, 116, 34)
	btn.pressed.connect(func(): challenge_selected.emit(da, db, r, reason_key))
	foot.add_child(btn)
	return card


func _on_primary_cta() -> void:
	if _showing_custom:
		var ia := _opt_driver_a.selected
		var ib := _opt_driver_b.selected
		var roster := WorldSim.get_roster()
		if ia == ib:
			ib = (ia + 1) % roster.size()
		var da := roster[clampi(ia, 0, roster.size() - 1)]
		var db := roster[clampi(ib, 0, roster.size() - 1)]
		if da.is_master:                          # he always lets the other one go first
			var he := da
			da = db
			db = he
		var road_rules := WorldSim.get_rules_for(WorldSim.tracks[maxi(_opt_track.selected, 0)])
		var r := road_rules[clampi(_opt_rule.selected, 0, road_rules.size() - 1)]
		ThermalGovernor.set_preferred_fps_cap(_fps_values[clampi(_opt_fps.selected, 0, _fps_values.size() - 1)])
		WorldSim.save_state()
		challenge_selected.emit(da, db, r, "RIVALRY_REASON_REVENGE")
	elif not _feed_items.is_empty():
		var item: Dictionary = _feed_items[0]
		challenge_selected.emit(item["driver_a"], item["driver_b"], item["rule"], str(item["reason_key"]))
