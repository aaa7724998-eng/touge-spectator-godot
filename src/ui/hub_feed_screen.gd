class_name HubFeedScreen
extends Control

## Portrait-first Hub / Rivalry Feed (主畫面／挑戰動態)
## Shows live AI challenges, current pass turf king, and thumb-friendly custom setup.

signal challenge_selected(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule, reason_key: String)

var _safe: PortraitSafeArea
var _lbl_turf: Label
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


func _build_ui() -> void:
	# Subtle dark gradient-style scrim so 3D night touge still breathes behind the feed
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.03, 0.07, 0.62)
	add_child(scrim)

	_safe = PortraitSafeArea.new()
	_safe.min_top_px = 56
	_safe.min_bottom_px = 48
	_safe.min_side_px = 32
	add_child(_safe)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 24)
	_safe.add_child(main_vb)

	# --- BRAND HEADER ---
	var header_card := PanelContainer.new()
	header_card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_RED, Color(0.04, 0.05, 0.11, 0.90), 18, 28, 24))
	main_vb.add_child(header_card)

	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 8)
	header_card.add_child(hvb)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	hvb.add_child(title_row)

	var title := TougeUIStyle.make_label(LocaleManager.tr_key("HUB_TITLE"), 54, TougeUIStyle.TEXT_PRIMARY, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)

	var live_badge := TougeUIStyle.make_badge("LIVE · 9:20", TougeUIStyle.ACCENT_RED, 0.30, 22)
	live_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(live_badge)

	var sub := TougeUIStyle.make_label(LocaleManager.tr_key("HUB_SUBTITLE"), 26, TougeUIStyle.ACCENT_GOLD, true)
	hvb.add_child(sub)

	_lbl_turf = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_SECONDARY, false)
	_lbl_turf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hvb.add_child(_lbl_turf)

	# --- SEGMENTED TABS ---
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 16)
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

	var feed_head_row := HBoxContainer.new()
	feed_vb.add_child(feed_head_row)
	var fh := TougeUIStyle.make_label(LocaleManager.tr_key("HUB_FEED_HEADER"), 28, TougeUIStyle.ACCENT_CYAN, true)
	fh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_head_row.add_child(fh)

	var btn_refresh := Button.new()
	btn_refresh.text = LocaleManager.tr_key("HUB_REFRESH_FEED")
	TougeUIStyle.style_chip_button(btn_refresh, false, TougeUIStyle.ACCENT_CYAN, 24)
	btn_refresh.custom_minimum_size = Vector2(210, 96)
	btn_refresh.pressed.connect(refresh_feed)
	feed_head_row.add_child(btn_refresh)

	_feed_list = VBoxContainer.new()
	_feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_list.add_theme_constant_override("separation", 20)
	feed_vb.add_child(_feed_list)

	# Custom matchup view
	var cust_panel := PanelContainer.new()
	cust_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cust_panel.add_theme_stylebox_override("panel", TougeUIStyle.make_panel_style(TougeUIStyle.BG_CARD, TougeUIStyle.BORDER_SUBTLE, 18, 3, 3, 3, 3, 28, 28))
	cust_panel.visible = false
	body.add_child(cust_panel)
	_custom_view = cust_panel

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 26)
	cust_panel.add_child(cvb)

	cvb.add_child(TougeUIStyle.make_label(LocaleManager.tr_key("HUB_CUSTOM_HEADER"), 34, TougeUIStyle.ACCENT_GOLD, true))
	cvb.add_child(TougeUIStyle.make_divider(TougeUIStyle.ACCENT_GOLD, 3))

	_opt_driver_a = _add_picker(cvb, LocaleManager.tr_key("SETUP_CHALLENGER_A"))
	_opt_driver_b = _add_picker(cvb, LocaleManager.tr_key("SETUP_CHALLENGER_B"))
	_opt_track = _add_picker(cvb, LocaleManager.tr_key("SETUP_TRACK"))
	_opt_rule = _add_picker(cvb, LocaleManager.tr_key("SETUP_RULE"))
	_opt_fps = _add_picker(cvb, LocaleManager.tr_key("SETUP_FPS_CAP"))

	for d in WorldSim.drivers:
		var v := WorldSim.get_vehicle_by_id(d.default_vehicle_id)
		var txt := "%s · %s (%s)" % [
			LocaleManager.tr_key(d.name_key),
			v.chassis_code if v != null else "",
			LocaleManager.tr_key(d.get_style_key()),
		]
		_opt_driver_a.add_item(txt)
		_opt_driver_b.add_item(txt)
	if WorldSim.drivers.size() >= 2:
		_opt_driver_a.select(0)
		_opt_driver_b.select(1)

	for t in WorldSim.tracks:
		_opt_track.add_item(LocaleManager.tr_key(t.name_key))
	_opt_track.select(0)
	_opt_track.item_selected.connect(_fill_rules)
	_fill_rules(0)

	for fps in _fps_values:
		_opt_fps.add_item("%d FPS" % fps)
	var cur_idx := _fps_values.find(ThermalGovernor.preferred_fps_cap)
	_opt_fps.select(cur_idx if cur_idx >= 0 else 0)

	# --- THUMB-ZONE PRIMARY CTA ---
	_primary_cta = Button.new()
	_primary_cta.custom_minimum_size = Vector2(0, 148)
	TougeUIStyle.style_button(_primary_cta, TougeUIStyle.ACCENT_RED, true, 148, 36)
	_primary_cta.pressed.connect(_on_primary_cta)
	main_vb.add_child(_primary_cta)

	_set_tab(false)


func _add_picker(parent: VBoxContainer, label_text: String) -> OptionButton:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	parent.add_child(vb)
	vb.add_child(TougeUIStyle.make_label(label_text, 26, TougeUIStyle.TEXT_SECONDARY, true))
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(0, 120)
	opt.add_theme_font_override("font", TougeUIStyle.FONT_BOLD)
	opt.add_theme_font_size_override("font_size", 28)
	opt.focus_mode = Control.FOCUS_NONE
	vb.add_child(opt)
	return opt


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
	TougeUIStyle.style_chip_button(_tab_feed_btn, not show_custom, TougeUIStyle.ACCENT_RED, 28)
	TougeUIStyle.style_chip_button(_tab_custom_btn, show_custom, TougeUIStyle.ACCENT_GOLD, 28)
	_tab_feed_btn.custom_minimum_size.y = 120.0
	_tab_custom_btn.custom_minimum_size.y = 120.0
	_primary_cta.text = LocaleManager.tr_key("HUB_START_CUSTOM" if show_custom else "HUB_ACCEPT_CHALLENGE")


func refresh_feed() -> void:
	if _lbl_turf != null:
		var parts := PackedStringArray()
		for t in WorldSim.tracks:
			var owner_id := WorldSim.get_turf_owner_id(t)
			var owner_key := WorldSim.get_driver_by_id(owner_id).name_key if owner_id != &"" else "HUB_TURF_NOBODY"
			parts.append(LocaleManager.tr_key("HUB_TURF_ITEM") % [LocaleManager.tr_key(t.name_key), LocaleManager.tr_key(owner_key)])
		_lbl_turf.text = LocaleManager.tr_key("HUB_TURF_BANNER") % "  ".join(parts)

	if _feed_list == null:
		return
	for ch in _feed_list.get_children():
		ch.queue_free()
	_feed_items.clear()

	var generated := WorldSim.generate_challenge_feed(3)
	for item in generated:
		_feed_items.append(item)
		_feed_list.add_child(_build_challenge_card(item))


func _build_challenge_card(item: Dictionary) -> Control:
	var da: DriverProfile = item["driver_a"]
	var db: DriverProfile = item["driver_b"]
	var va := WorldSim.get_vehicle_by_id(da.default_vehicle_id)
	var vb := WorldSim.get_vehicle_by_id(db.default_vehicle_id)
	var r: RaceRule = item["rule"]
	var reason_key := str(item["reason_key"])
	var tension := float(item.get("tension", 0.7))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(da.accent_color, TougeUIStyle.BG_CARD, 18, 24, 22))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)

	# Top metadata row
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 12)
	box.add_child(meta)
	meta.add_child(TougeUIStyle.make_badge(LocaleManager.tr_key(reason_key), TougeUIStyle.ACCENT_GOLD, 0.22, 21))
	meta.add_child(TougeUIStyle.make_badge(LocaleManager.tr_key(r.get_direction_key()), TougeUIStyle.ACCENT_CYAN, 0.20, 21))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_child(spacer)
	meta.add_child(TougeUIStyle.make_label("%s %d%%" % [LocaleManager.tr_key("HUB_TENSION_LABEL"), int(roundf(tension * 100.0))], 22, TougeUIStyle.ACCENT_RED, true))

	# Matchup title
	var matchup := TougeUIStyle.make_label(
		"%s (%s)  VS  %s (%s)" % [
			LocaleManager.tr_key(da.name_key),
			va.chassis_code if va != null else "",
			LocaleManager.tr_key(db.name_key),
			vb.chassis_code if vb != null else "",
		],
		31,
		TougeUIStyle.TEXT_PRIMARY,
		true
	)
	matchup.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(matchup)

	# Rule & teaser quote
	var q_key := "QUOTE_%s_ATK" % String(da.driver_id).to_upper()
	var quote := TougeUIStyle.make_label("「%s」" % LocaleManager.tr_key(q_key), 24, TougeUIStyle.TEXT_SECONDARY, false)
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(quote)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	box.add_child(foot)
	var rule_lbl := TougeUIStyle.make_label("%s · %s" % [LocaleManager.tr_key((item["track"] as TougeTrackData).name_key), LocaleManager.tr_key(r.name_key)], 23, TougeUIStyle.TEXT_MUTED, true)
	rule_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(rule_lbl)

	var btn := Button.new()
	btn.text = LocaleManager.tr_key("HUB_ACCEPT_CHALLENGE")
	btn.custom_minimum_size = Vector2(260, 112)
	TougeUIStyle.style_button(btn, TougeUIStyle.ACCENT_RED, true, 112, 26)
	btn.pressed.connect(func(): challenge_selected.emit(da, db, r, reason_key))
	foot.add_child(btn)

	return card


func _on_primary_cta() -> void:
	if _showing_custom:
		var ia := _opt_driver_a.selected
		var ib := _opt_driver_b.selected
		if ia == ib and WorldSim.drivers.size() >= 2:
			ib = (ia + 1) % WorldSim.drivers.size()
		var da := WorldSim.drivers[clampi(ia, 0, WorldSim.drivers.size() - 1)]
		var db := WorldSim.drivers[clampi(ib, 0, WorldSim.drivers.size() - 1)]
		var road_rules := WorldSim.get_rules_for(WorldSim.tracks[maxi(_opt_track.selected, 0)])
		var r := road_rules[clampi(_opt_rule.selected, 0, road_rules.size() - 1)]
		ThermalGovernor.set_preferred_fps_cap(_fps_values[clampi(_opt_fps.selected, 0, _fps_values.size() - 1)])
		WorldSim.save_state()
		challenge_selected.emit(da, db, r, "RIVALRY_REASON_REVENGE")
	elif not _feed_items.is_empty():
		var item: Dictionary = _feed_items[0]
		challenge_selected.emit(item["driver_a"], item["driver_b"], item["rule"], str(item["reason_key"]))
