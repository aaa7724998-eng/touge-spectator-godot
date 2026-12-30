class_name CallPanel
extends Control

## The strategist's panel (Strategist): who is over there and what he usually does, three calls to choose from, the road running out; then both calls,
## face to face. It covers the cards at the bottom, where the thumb is.

signal called(call: int)

const TALL_PX: float = 660.0
const SHOWS_S: float = 2.1                # both calls
const NERVOUS: float = 0.6

var _ask_box: MangaPanel
var _face: DriverPortrait
var _title: Label
var _book: Label
var _hint: Label
var _left: ProgressBar
var _buttons: Array[Button] = []
var _lines: Array[Array] = []
var _show_box: MangaPanel
var _mine: Label
var _theirs: Label
var _verdict: Label
var _shows_s: float = 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask_box = MangaPanel.make(Color(TougeUIStyle.INK, 0.95), TougeUIStyle.YELLOW, 6.0)
	_ask_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_ask_box.climb = Vector2(0.0, -22.0)
	_ask_box.dots = Color(0.55, 0.05, 0.10, 0.5)
	_ask_box.pad = Vector4(24.0, 34.0, 24.0, 24.0)
	add_child(_ask_box)
	_ask_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_ask_box.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	box.add_child(top)
	var frame := Control.new()
	frame.clip_contents = true
	frame.custom_minimum_size = Vector2(170.0, 180.0)
	top.add_child(frame)
	_face = DriverPortrait.make(6.0)
	frame.add_child(_face)
	_face.stand(300.0, 0.5, 0.0, 0.0)
	var says := VBoxContainer.new()
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	says.add_theme_constant_override("separation", 8)
	top.add_child(says)
	_title = TougeUIStyle.make_title("", 52, TougeUIStyle.YELLOW)
	says.add_child(_title)
	_book = TougeUIStyle.make_label("", 32, TougeUIStyle.PAPER, true)
	says.add_child(_book)
	_hint = TougeUIStyle.make_label("", 32, TougeUIStyle.ACCENT_CYAN, true)
	says.add_child(_hint)
	_left = ProgressBar.new()
	_left.max_value = 1.0
	TougeUIStyle.style_slab_bar(_left, TougeUIStyle.YELLOW, 16)
	box.add_child(_left)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	for i in range(3):
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		TougeUIStyle.style_slab_button(button, true, 300, 60)
		button.pressed.connect(func() -> void: called.emit(i))
		row.add_child(button)
		var inside := VBoxContainer.new()
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(inside)
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		var name_label := TougeUIStyle.make_title("", 74, TougeUIStyle.PAPER, 7, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
		var how := TougeUIStyle.make_label("", 27, TougeUIStyle.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
		var beats := TougeUIStyle.make_label("", 32, TougeUIStyle.YELLOW, true, HORIZONTAL_ALIGNMENT_CENTER)
		var fears := TougeUIStyle.make_label("", 32, TougeUIStyle.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
		for label: Label in [name_label, how, beats, fears]:
			inside.add_child(label)
		_buttons.append(button)
		_lines.append([name_label, how, beats, fears])

	_show_box = MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 6.0)
	_show_box.climb = Vector2(0.0, -22.0)
	_show_box.dots = Color(0.0, 0.0, 0.0, 0.4)
	_show_box.pad = Vector4(30.0, 34.0, 30.0, 24.0)
	_show_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_show_box)
	_show_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_show_box.offset_top = TALL_PX - 340.0
	var show := VBoxContainer.new()
	show.alignment = BoxContainer.ALIGNMENT_CENTER
	show.add_theme_constant_override("separation", 6)
	_show_box.add_child(show)
	_verdict = TougeUIStyle.make_title("", 84, TougeUIStyle.YELLOW, 10, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	show.add_child(_verdict)
	var calls := HBoxContainer.new()
	show.add_child(calls)
	_mine = TougeUIStyle.make_title("", 50, TougeUIStyle.PAPER, 7, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_theirs = TougeUIStyle.make_title("", 50, TougeUIStyle.PAPER, 7, TougeUIStyle.INK, HORIZONTAL_ALIGNMENT_CENTER)
	for label: Label in [_mine, _theirs]:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		calls.add_child(label)


func reset() -> void:
	visible = false
	_shows_s = 0.0


## him: the one on the other side
func ask(who: Strategist, him: RaceDriver) -> void:
	var attacks := who.attacks
	_shows_s = 0.0
	visible = true
	_ask_box.visible = true
	_show_box.visible = false
	_face.show_driver(him.who)
	var name_of_him := LocaleManager.tr_key(him.who.name_key)
	TougeUIStyle.fit(_title, LocaleManager.tr_key("CALL_ASK_ATTACK_FMT" if attacks else "CALL_ASK_DEFEND_FMT") % [LocaleManager.tr_key("CALL_BEND_RIGHT" if who.bend.z > 0.0 else "CALL_BEND_LEFT"), name_of_him], 52, 780.0)
	TougeUIStyle.fit(_book, get_book_line(him.who, not attacks), 32, 780.0)
	var hint := "CALL_HINT_EVEN"
	if him.level > NERVOUS:
		hint = "CALL_HINT_NERVOUS"
	elif who.worth_mps > Strategist.WORTH_MPS:
		hint = "CALL_HINT_FASTER"
	elif who.worth_mps < -Strategist.WORTH_MPS:
		hint = "CALL_HINT_SLOWER"
	TougeUIStyle.fit(_hint, LocaleManager.tr_key(hint), 32, 780.0)
	for i in range(3):
		var key := Calls.get_key(i, attacks)
		var theirs: Array = [(i + 1) % 3, i] if attacks else [i, (i + 2) % 3]        # what it beats, what beats it
		var lines := _lines[i]
		TougeUIStyle.fit(lines[0], LocaleManager.tr_key(key), 74, 290.0)
		TougeUIStyle.fit(lines[1], LocaleManager.tr_key(key + "_HOW"), 27, 290.0)
		TougeUIStyle.fit(lines[2], LocaleManager.tr_key("CALL_BEATS_FMT") % LocaleManager.tr_key(Calls.get_key(theirs[0], not attacks)), 32, 290.0)
		TougeUIStyle.fit(lines[3], LocaleManager.tr_key("CALL_FEARS_FMT") % LocaleManager.tr_key(Calls.get_key(theirs[1], not attacks)), 32, 290.0)


## What is written down about them from all the races so far
static func get_book_line(him: DriverProfile, attacks: bool) -> String:
	var counts := WorldSim.get_book(him.driver_id, attacks)
	if counts[0] + counts[1] + counts[2] == 0:
		return LocaleManager.tr_key("CALL_BOOK_EMPTY")
	var parts := PackedStringArray()
	for call in range(3):
		parts.append("%s %d" % [LocaleManager.tr_key(Calls.get_key(call, attacks)), counts[call]])
	return LocaleManager.tr_key("CALL_BOOK_FMT") % "・".join(parts)


func show_calls(who: Strategist, us: DriverProfile, him: DriverProfile) -> void:
	visible = true
	_ask_box.visible = false
	_show_box.visible = true
	_shows_s = SHOWS_S
	var verdict := int(who.last["verdict"])
	var key := "CALL_READ_RIGHT" if verdict > 0 else ("CALL_READ_WRONG" if verdict < 0 else "CALL_READ_NONE")
	TougeUIStyle.fit(_verdict, LocaleManager.tr_key(key), 84, 940.0)
	_show_box.recolor(TougeUIStyle.RED if verdict > 0 else (Color(0.10, 0.13, 0.30) if verdict < 0 else Color(0.20, 0.20, 0.24)), TougeUIStyle.PAPER)
	var attacks := bool(who.last["attacks"])
	TougeUIStyle.fit(_mine, "%s：%s" % [LocaleManager.tr_key(us.name_key), LocaleManager.tr_key(Calls.get_key(who.last["mine"], attacks))], 50, 470.0)
	TougeUIStyle.fit(_theirs, "%s：%s" % [LocaleManager.tr_key(him.name_key), LocaleManager.tr_key(Calls.get_key(who.last["theirs"], not attacks))], 50, 470.0)


func advance(real_dt: float, who: Strategist, at_m: float) -> void:
	if who.is_asking:
		_left.value = 1.0 - inverse_lerp(who.from_m, who.till_m, at_m)
	elif _shows_s > 0.0:
		_shows_s -= real_dt
		visible = _shows_s > 0.0
