class_name TestDriveHud
extends CanvasLayer

## One car alone on the road, driven by the new physics: what hands and feet do and how hard every tire works, so that it can be
## judged by eye. Above it the time.

signal again_pressed
signal back_pressed
signal way_pressed(way: int)

const WAY_KEYS: Dictionary = {"grip": "TEST_DRIVE_WAY_GRIP", "fast": "TEST_DRIVE_WAY_DRIFT", "hold": "TEST_DRIVE_WAY_HOLD", "four": "TEST_DRIVE_WAY_FOUR", "power": "TEST_DRIVE_WAY_POWER"}
const CAMERAS: Array[BroadcastDirector.CameraMode] = [
	BroadcastDirector.CameraMode.AUTO, BroadcastDirector.CameraMode.CHASE, BroadcastDirector.CameraMode.HELICOPTER,
	BroadcastDirector.CameraMode.TRACKSIDE, BroadcastDirector.CameraMode.BUMPER_WHEEL,
]

var _car: TougeVehicle = null
var _director: BroadcastDirector = null
var _time: Label
var _where: Label
var _speed: Label
var _gear: Label
var _tail: Label
var _does: Label                 # somebody who chooses: what they do in this bend
var _wrong_till_s: float = -1.0
var _hands: TestDriveGauges
var _cup: WaterCup
var _nerves: NervesPanel          # only with two on the road
var _camera_btn: Button
var _at_line_s: float = -1.0
var _last: Label
var _ways: Array[Button] = []
var _all_ways: VBoxContainer
var _way: int = 0
var _times: Dictionary = {}  # way -> seconds of the last run, to compare


func _ready() -> void:
	layer = 15
	visible = false
	var safe := PortraitSafeArea.new()
	safe.min_top_px = 56
	add_child(safe)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_box)
	name_box.add_child(TougeUIStyle.make_title(LocaleManager.tr_key("TEST_DRIVE_TITLE"), 52, TougeUIStyle.YELLOW, 10))
	_where = TougeUIStyle.make_label("", 30, TougeUIStyle.PAPER, true)
	name_box.add_child(_where)
	_last = TougeUIStyle.make_label("", 30, TougeUIStyle.YELLOW, true)
	_last.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_box.add_child(_last)
	_time = TougeUIStyle.make_title("0.0", 84, TougeUIStyle.PAPER, 12)
	top.add_child(_time)

	var numbers := HBoxContainer.new()
	numbers.add_theme_constant_override("separation", 30)
	column.add_child(numbers)
	_speed = TougeUIStyle.make_title("0", 120, TougeUIStyle.PAPER, 14)
	_speed.custom_minimum_size.x = 240.0
	numbers.add_child(_speed)
	var beside := VBoxContainer.new()
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	numbers.add_child(beside)
	_gear = TougeUIStyle.make_label("", 38, TougeUIStyle.PAPER, true)
	beside.add_child(_gear)
	_tail = TougeUIStyle.make_label("", 38, TougeUIStyle.YELLOW, true)
	beside.add_child(_tail)
	_cup = WaterCup.new()
	_cup.custom_minimum_size = Vector2(170.0, 170.0)
	_cup.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	numbers.add_child(_cup)

	_does = TougeUIStyle.make_label("", 38, TougeUIStyle.PAPER, true)
	column.add_child(_does)

	_nerves = NervesPanel.new()
	_nerves.custom_minimum_size = Vector2(0.0, 178.0)
	column.add_child(_nerves)

	_hands = TestDriveGauges.new()
	_hands.custom_minimum_size = Vector2(0.0, 230.0)
	column.add_child(_hands)
	var air := Control.new()
	air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(air)


	_all_ways = VBoxContainer.new()        # put away while driving: they would hide the car
	_all_ways.add_theme_constant_override("separation", 14)
	_all_ways.visible = false
	column.add_child(_all_ways)
	var ways: HBoxContainer = null
	for i in RaceStage.TEST_DRIVES.size():
		if i == 0 or RaceStage.TEST_DRIVES[i][2] != RaceStage.TEST_DRIVES[i - 1][2]:      # a row for every car
			ways = HBoxContainer.new()
			ways.add_theme_constant_override("separation", 16)
			_all_ways.add_child(ways)
			var car_name := TougeUIStyle.make_label(LocaleManager.tr_key(RaceStage.TEST_DRIVES[i][2]), 30, TougeUIStyle.YELLOW, true)
			car_name.custom_minimum_size.x = 100.0
			car_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ways.add_child(car_name)
		_ways.append(_add_button(ways, RaceStage.TEST_DRIVES[i][1], way_pressed.emit.bind(i)))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	_add_button(buttons, "TEST_DRIVE_WAYS", func() -> void: _all_ways.visible = not _all_ways.visible)
	_camera_btn = _add_button(buttons, "", _on_camera)
	_add_button(buttons, "TEST_DRIVE_AGAIN", again_pressed.emit)
	_add_button(buttons, "TEST_DRIVE_BACK", back_pressed.emit)


func _add_button(row: HBoxContainer, key: String, what: Callable) -> Button:
	var btn := Button.new()
	btn.text = LocaleManager.tr_key(key) if key != "" else ""
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_stretch_ratio = 1.0
	TougeUIStyle.style_slab_button(btn, false, TougeUIStyle.MIN_TOUCH_HEIGHT_PX, 32)
	btn.pressed.connect(what)
	row.add_child(btn)
	return btn


func watch(car: TougeVehicle, director: BroadcastDirector) -> void:
	_nerves.cars.assign([car, car.rival] if car.rival != null else [])
	_nerves.visible = car.rival != null
	_hands.visible = car.rival == null      # two cars: they need the room
	_car = car
	_director = director
	_at_line_s = -1.0
	_cup.empty()
	_show_times()
	_show_camera()
	visible = true


func show_way(way: int) -> void:
	_all_ways.visible = false
	_way = way
	for i in _ways.size():
		TougeUIStyle.style_slab_button(_ways[i], i == way, TougeUIStyle.MIN_TOUCH_HEIGHT_PX, 32)


func _show_times() -> void:
	var parts: PackedStringArray = []
	for i in RaceStage.TEST_DRIVES.size():
		if _times.has(i):
			parts.append("%s %s %.2f" % [LocaleManager.tr_key(RaceStage.TEST_DRIVES[i][2]), LocaleManager.tr_key(RaceStage.TEST_DRIVES[i][1]), _times[i]])
	_last.text = "\n".join(parts)


func _on_camera() -> void:
	_director.set_mode(CAMERAS[(CAMERAS.find(_director.mode) + 1) % CAMERAS.size()])
	_show_camera()


func _show_camera() -> void:
	var keys: Array[String] = ["CAM_AUTO", "CAM_CHASE", "CAM_HELI", "CAM_TRACKSIDE", "CAM_BUMPER"]
	_camera_btn.text = LocaleManager.tr_key(keys[maxi(CAMERAS.find(_director.mode), 0)])


func _show_person(driver: NoteDriver, now_s: float) -> void:
	var by_eye := driver as EyeDriver
	_does.visible = driver.person != null or by_eye != null
	if by_eye != null:
		_does.text = LocaleManager.tr_key("TEST_DRIVE_FOOT_STEERS" if by_eye.foot_steers > 0.5 and absf(_car.slip_angle_deg) > 3.0 else "TEST_DRIVE_HANDS_STEER")
		_does.add_theme_color_override("font_color", TougeUIStyle.YELLOW if by_eye.foot_steers > 0.5 else TougeUIStyle.PAPER)
	if driver.person == null:
		return
	var bend := driver.person.get_bend_at(driver.at_m)
	if now_s < 1.0:
		_wrong_till_s = -1.0
	var color := TougeUIStyle.PAPER
	var key := "TEST_DRIVE_CHOOSES"
	if driver.is_on_their_own:
		key = "TEST_DRIVE_SAVES"
		_wrong_till_s = now_s + 1.0
	elif bend != null:
		key = WAY_KEYS[driver.person.known.names[bend.way]]
		if bend.is_wrong and driver.brake_is_late():
			key = "TEST_DRIVE_TOO_LATE"
			_wrong_till_s = now_s + 1.0
	if now_s < _wrong_till_s:
		color = TougeUIStyle.YELLOW
	_does.text = LocaleManager.tr_key(key)
	_does.add_theme_color_override("font_color", color)


func _process(_delta: float) -> void:
	if not visible or _car == null or _car.note_driver == null:
		return
	if _car.rival != null:         # watch from behind the one who is behind: both can be seen
		if _car.rival.track_progress_m < _car.track_progress_m:
			_car = _car.rival
		_director.focus_slot = _car.slot_index
		_nerves.queue_redraw()
	var driver := _car.note_driver
	var took := driver.car.z[RealCar.TIME]
	if _at_line_s < 0.0 and driver.at_m >= driver.finish_m:
		_at_line_s = took
		if _car.rival == null:
			_times[_way] = took
			_show_times()
	elif driver.at_m < driver.finish_m:
		_at_line_s = -1.0
	_time.text = "%.1f" % took if _at_line_s < 0.0 else "%.2f" % _at_line_s
	_where.text = LocaleManager.tr_key("TEST_DRIVE_WHERE_FMT") % [LocaleManager.tr_key(_car.current_sector.name_key) if _car.current_sector != null else "", int(maxf(driver.finish_m - driver.at_m, 0.0))]
	_speed.text = "%d" % roundi(_car.speed_kmh)
	_gear.text = LocaleManager.tr_key("TEST_DRIVE_GEAR_FMT") % [_car.drivetrain.current_gear, roundi(_car.drivetrain.current_rpm / 100.0) * 100]
	_tail.text = LocaleManager.tr_key("TEST_DRIVE_TAIL_FMT") % roundi(absf(_car.slip_angle_deg))
	_show_person(driver, took)
	_cup.note_driver = driver
	_hands.car = _car
	_hands.queue_redraw()
