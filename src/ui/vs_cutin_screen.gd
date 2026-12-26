class_name VSCutInScreen
extends Control

## Dramatic vertical Initial D manga-panel VS Cut-In screen (直屏對戰過場與挑釁台詞)
## Top challenger vs Bottom defender split with central VS emblem, rivalry context,
## rule summary, auto-advance bar, and thumb-accessible skip/continue CTA.

signal proceed_pressed

const AUTO_ADVANCE_SEC: float = 4.6
const CAR_SHIFT_X: float = 190.0       # the car makes room for its driver

var _lbl_reason: Label
var _lbl_track_rule: Label
var _lbl_tension: Label
var _lbl_auto: Label
var _bar_auto: ProgressBar
var _sides: Array[Dictionary] = []      # challenger on top, defender below
var _versus: Control

var _auto_timer: float = AUTO_ADVANCE_SEC
var _active: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = TougeUIStyle.INK
	add_child(bg)

	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	safe.min_bottom_px = 40
	safe.min_side_px = 20
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	safe.add_child(vb)

	_lbl_reason = TougeUIStyle.make_title("", 60, TougeUIStyle.YELLOW, 0, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_lbl_reason)
	_lbl_track_rule = TougeUIStyle.make_label("", 28, TougeUIStyle.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_lbl_track_rule)

	var page := Control.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.clip_contents = true
	vb.add_child(page)
	for slot in range(2):
		_sides.append(_build_side(page, slot))

	_versus = Control.new()
	_versus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_versus)
	_versus.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var star := Burst.new()
	star.fill = TougeUIStyle.YELLOW
	_versus.add_child(star)
	star.position = Vector2(-170.0, -130.0)
	star.size = Vector2(340.0, 260.0)
	var letters := TougeUIStyle.make_title("VS", 122, TougeUIStyle.RED, 14, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	letters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_versus.add_child(letters)
	letters.position = Vector2(-220.0, -170.0)
	letters.size = Vector2(440.0, 340.0)

	_lbl_tension = TougeUIStyle.make_label("", 28, TougeUIStyle.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_lbl_tension)
	_bar_auto = ProgressBar.new()
	_bar_auto.max_value = 100.0
	TougeUIStyle.style_slab_bar(_bar_auto, TougeUIStyle.YELLOW, 14)
	vb.add_child(_bar_auto)
	_lbl_auto = TougeUIStyle.make_label("", 24, TougeUIStyle.TEXT_MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_lbl_auto)

	var btn_next := Button.new()
	btn_next.text = LocaleManager.tr_key("VS_NEXT_TAPE")
	TougeUIStyle.style_slab_button(btn_next, true, 140, 42)
	btn_next.pressed.connect(func():
		if _active:
			_active = false
			proceed_pressed.emit()
	)
	vb.add_child(btn_next)


## Half a page: the car rushing out of its panel, the name across it, and what the driver has to say.
func _build_side(page: Control, slot: int) -> Dictionary:
	var on_top := slot == 0
	var panel := MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 9.0)
	panel.climb = Vector2(0.0, 150.0) if on_top else Vector2(150.0, 0.0)
	panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.55), false, 1.0, 0.26, 170.0))
	page.add_child(panel)
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0 if on_top else 0.5
	panel.anchor_bottom = 0.5 if on_top else 1.0
	panel.offset_bottom = 66.0 if on_top else 0.0
	panel.offset_top = 0.0 if on_top else -66.0
	var bust := DriverPortrait.make(8.0)
	panel.add_art(bust)
	bust.stand(860.0, 1.0 if on_top else 0.0, -270.0 if on_top else 280.0, 150.0 if on_top else 110.0)
	var car := CarPortrait.make(34.0 if on_top else -34.0, Vector2i(1200, 700), 9.0)
	panel.add_art(car)
	car.offset_left = CAR_SHIFT_X * (-1.0 if on_top else 1.0)
	car.offset_right = car.offset_left
	car.offset_top = 470.0 if on_top else 140.0
	car.offset_bottom = -40.0 if on_top else -430.0

	var align := HORIZONTAL_ALIGNMENT_LEFT if on_top else HORIZONTAL_ALIGNMENT_RIGHT
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 0)
	page.add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if on_top else Control.PRESET_BOTTOM_WIDE)
	words.grow_vertical = Control.GROW_DIRECTION_END if on_top else Control.GROW_DIRECTION_BEGIN
	words.offset_left = 38.0
	words.offset_right = -38.0
	words.offset_top = 26.0 if on_top else 0.0
	words.offset_bottom = 0.0 if on_top else -26.0
	var tag := TougeUIStyle.make_tag(LocaleManager.tr_key("VS_CHALLENGER" if on_top else "VS_DEFENDER"), TougeUIStyle.INK, TougeUIStyle.YELLOW, 32)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if on_top else Control.SIZE_SHRINK_END
	words.add_child(tag)
	var who := TougeUIStyle.make_title("", 132, TougeUIStyle.PAPER, 14, TougeUIStyle.INK, align)
	words.add_child(who)
	var nick := TougeUIStyle.make_title("", 34, TougeUIStyle.YELLOW, 7, TougeUIStyle.INK, align)
	words.add_child(nick)
	var ride := TougeUIStyle.make_title("", 32, TougeUIStyle.PAPER, 7, TougeUIStyle.INK, align)
	words.add_child(ride)

	var bubble := SpeechBubble.make(34, on_top, not on_top)
	page.add_child(bubble)
	bubble.anchor_left = 0.0 if on_top else 0.42
	bubble.anchor_right = 0.58 if on_top else 1.0
	bubble.anchor_top = 0.5
	bubble.anchor_bottom = 0.5
	bubble.offset_left = 24.0 if on_top else 0.0
	bubble.offset_right = 0.0 if on_top else -24.0
	bubble.offset_top = -480.0 if on_top else 330.0
	bubble.offset_bottom = -320.0 if on_top else 490.0
	bubble.grow_vertical = Control.GROW_DIRECTION_BEGIN if on_top else Control.GROW_DIRECTION_END
	return {"panel": panel, "car": car, "bust": bust, "words": words, "name": who, "nick": nick, "ride": ride, "bubble": bubble}


func _fill_side(slot: int, driver: DriverProfile, quote_kind: String) -> void:
	var side := _sides[slot]
	var spec := WorldSim.get_vehicle_by_id(driver.default_vehicle_id)
	(side["panel"] as MangaPanel).recolor(driver.get_page_color(), TougeUIStyle.PAPER)
	(side["car"] as CarPortrait).show_car(spec)
	(side["bust"] as DriverPortrait).show_driver(driver)
	TougeUIStyle.fit(side["name"], LocaleManager.tr_key(driver.name_key), 132, 940.0)
	TougeUIStyle.fit(side["nick"], "%s · %s" % [LocaleManager.tr_key(driver.team_key), LocaleManager.tr_key(driver.nickname_key)], 34, 940.0)
	TougeUIStyle.fit(side["ride"], "%s · %s" % [LocaleManager.tr_key(spec.display_name_key) if spec != null else "", LocaleManager.tr_key(driver.get_style_key())], 32, 940.0)
	(side["bubble"] as SpeechBubble).say(LocaleManager.tr_key("QUOTE_%s_%s" % [String(driver.driver_id).to_upper(), quote_kind]))


func show_matchup(da: DriverProfile, db: DriverProfile, rule: RaceRule, reason_key: String) -> void:
	var trk_name := LocaleManager.tr_key(WorldSim.track_data.name_key) if WorldSim.track_data != null else ""
	TougeUIStyle.fit(_lbl_reason, LocaleManager.tr_key(reason_key), 60, 1000.0)
	_lbl_track_rule.text = "%s · %s · %s" % [trk_name, LocaleManager.tr_key(rule.get_direction_key()), LocaleManager.tr_key(rule.name_key)]
	_fill_side(0, da, "ATK")
	_fill_side(1, db, "DEF")
	var tension := int(roundf(WorldSim.get_rivalry(da.driver_id, db.driver_id) * 100.0))
	_lbl_tension.text = "%s  %d%%  ·  %s" % [LocaleManager.tr_key("HUB_TENSION_LABEL"), tension, WorldSim.format_head_to_head(da.driver_id, db.driver_id)]

	_auto_timer = AUTO_ADVANCE_SEC
	_active = true
	visible = true
	_pose(0.0)


## The panels slam in from both sides, then the star, then the words.
func _pose(age_s: float) -> void:
	for slot in range(2):
		var side := _sides[slot]
		var from := -1.0 if slot == 0 else 1.0
		var slam := pow(1.0 - clampf(age_s / 0.28, 0.0, 1.0), 3.0)
		var panel: Control = side["panel"]
		panel.position.x = from * slam * 1300.0
		var car: Control = side["car"]
		car.offset_left = CAR_SHIFT_X * from + from * pow(1.0 - clampf((age_s - 0.08) / 0.45, 0.0, 1.0), 3.0) * 900.0 + from * -12.0 * age_s
		car.offset_right = car.offset_left
		var bust: DriverPortrait = side["bust"]
		bust.stand(860.0, 1.0 if slot == 0 else 0.0, from * (270.0 - 10.0 * age_s) - from * pow(1.0 - clampf((age_s - 0.14) / 0.35, 0.0, 1.0), 3.0) * 700.0, 150.0 if slot == 0 else 110.0)
		(side["words"] as Control).modulate.a = clampf((age_s - 0.35) / 0.12, 0.0, 1.0)
		var bubble: Control = side["bubble"]
		bubble.visible = age_s > (0.75 if slot == 0 else 1.25)
	_versus.visible = age_s > 0.30
	_versus.scale = Vector2.ONE * (1.0 + 1.8 * pow(1.0 - clampf((age_s - 0.30) / 0.16, 0.0, 1.0), 2.0))


func hide_screen() -> void:
	_active = false
	visible = false


func _process(delta: float) -> void:
	if not _active:
		return
	var safe_scale := maxf(Engine.time_scale, 0.05)
	_auto_timer -= minf(delta / safe_scale, 0.1)
	_pose(AUTO_ADVANCE_SEC - _auto_timer)
	_bar_auto.value = clampf((1.0 - _auto_timer / AUTO_ADVANCE_SEC) * 100.0, 0.0, 100.0)
	_lbl_auto.text = LocaleManager.tr_key("VS_AUTO_NEXT_FMT") % maxi(0, int(ceilf(_auto_timer)))
	if _auto_timer <= 0.0:
		_active = false
		proceed_pressed.emit()
