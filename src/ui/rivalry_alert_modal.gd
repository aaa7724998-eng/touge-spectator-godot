class_name RivalryAlertModal
extends PanelContainer

signal challenge_accepted(challenge: Dictionary)

var _lbl_reason: Label
var _lbl_desc: Label
var _pending_challenge: Dictionary = {}


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(420, 0)
	_build_ui()
	EventBus.rivalry_challenge_spawned.connect(_on_challenge_spawned)


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)

	var title := Label.new()
	title.text = "⚡ %s" % LocaleManager.tr_key("RIVALRY_CHALLENGE_TITLE")
	title.add_theme_font_size_override("font_size", 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = Color(1.0, 0.82, 0.25)
	vb.add_child(title)

	_lbl_reason = Label.new()
	_lbl_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_reason.modulate = Color(0.96, 0.36, 0.36)
	vb.add_child(_lbl_reason)

	_lbl_desc = Label.new()
	_lbl_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_desc)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)

	var btn_watch := Button.new()
	btn_watch.text = LocaleManager.tr_key("BTN_WATCH_LIVE")
	btn_watch.pressed.connect(_on_accept)
	row.add_child(btn_watch)

	var btn_dismiss := Button.new()
	btn_dismiss.text = LocaleManager.tr_key("BTN_DISMISS")
	btn_dismiss.pressed.connect(func(): visible = false)
	row.add_child(btn_dismiss)


func _on_challenge_spawned(challenge: Dictionary) -> void:
	if challenge.is_empty():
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
