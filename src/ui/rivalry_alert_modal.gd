class_name RivalryAlertModal
extends PanelContainer

## Non-intrusive portrait notification banner docked below the top broadcast header.

signal challenge_accepted(challenge: Dictionary)

var _lbl_reason: Label
var _lbl_desc: Label
var _pending_challenge: Dictionary = {}

## Only true while a race is on screen; challenges raised behind menus must not pop up later.
var accepting: bool = false


func _ready() -> void:
	visible = false
	_build_ui()
	EventBus.rivalry_challenge_spawned.connect(_on_challenge_spawned)


func _build_ui() -> void:
	add_theme_stylebox_override("panel", TougeUIStyle.make_accent_card(TougeUIStyle.ACCENT_GOLD, Color(0.05, 0.07, 0.14, 0.96), 16, 22, 18))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	vb.add_child(top_row)
	top_row.add_child(TougeUIStyle.make_label("⚡ %s" % LocaleManager.tr_key("RIVALRY_CHALLENGE_TITLE"), 26, TougeUIStyle.ACCENT_GOLD, true))
	_lbl_reason = TougeUIStyle.make_label("", 22, TougeUIStyle.ACCENT_RED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_lbl_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_lbl_reason)

	_lbl_desc = TougeUIStyle.make_label("", 23, TougeUIStyle.TEXT_PRIMARY, false)
	_lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	vb.add_child(row)

	var btn_watch := Button.new()
	btn_watch.text = LocaleManager.tr_key("BTN_WATCH_LIVE")
	btn_watch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TougeUIStyle.style_button(btn_watch, TougeUIStyle.ACCENT_RED, true, 112, 26)
	btn_watch.pressed.connect(_on_accept)
	row.add_child(btn_watch)

	var btn_dismiss := Button.new()
	btn_dismiss.text = LocaleManager.tr_key("BTN_DISMISS")
	btn_dismiss.custom_minimum_size = Vector2(200, 112)
	TougeUIStyle.style_button(btn_dismiss, TougeUIStyle.BORDER_SUBTLE, false, 112, 26)
	btn_dismiss.pressed.connect(func(): visible = false)
	row.add_child(btn_dismiss)


func _on_challenge_spawned(challenge: Dictionary) -> void:
	if challenge.is_empty() or not accepting:
		return
	_pending_challenge = challenge
	var da: DriverProfile = challenge["driver_a"]
	var db: DriverProfile = challenge["driver_b"]
	var trk: TougeTrackData = challenge["track"]
	var r: RaceRule = challenge["rule"]
	_lbl_reason.text = LocaleManager.tr_key(str(challenge["reason_key"]))
	_lbl_desc.text = LocaleManager.tr_key("RIVALRY_CHALLENGE_DESC") % [
		LocaleManager.tr_key(da.name_key),
		LocaleManager.tr_key(db.name_key),
		LocaleManager.tr_key(trk.name_key),
		LocaleManager.tr_key(r.get_direction_key()),
		LocaleManager.tr_key(r.name_key),
	]
	visible = true


func _on_accept() -> void:
	visible = false
	if not _pending_challenge.is_empty():
		EventBus.rivalry_challenge_accepted.emit(_pending_challenge)
		challenge_accepted.emit(_pending_challenge)
