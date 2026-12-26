class_name RaceTalk
extends Control

## What the drivers say while they race: a face and a bubble at the top of the picture, one at a time.
## A pass is answered by the one who was passed. Every line is said once a race at most (TALK_<ID>_<KIND>_<n>),
## and there is quiet in between, or it would talk the race to death. It waits for a cut-in to leave.

const LINES: Dictionary = {&"PASS": 2, &"PASSED": 2, &"PUSHED": 2, &"SLIP": 1, &"LAST": 1}   # how many each driver has
const QUIET_S: float = 11.0          # between two conversations
const QUIET_PASS_S: float = 4.0      # a pass is always news
const PUSHED_GAP_M: float = 11.0     # this close behind ...
const PUSHED_PRESSURE: float = 0.45  # ... and it is getting to the leader ...
const PUSHED_FOR_S: float = 3.5      # ... for this long
const STALE_S: float = 5.0           # nobody comments on old news
const TALL_PX: float = 216.0

var _panel: MangaPanel
var _bust: DriverPortrait
var _bubble: SpeechBubble
var _drivers: Array[DriverProfile] = [null, null]
var _queue: Array[Dictionary] = []   # {slot, text, wait}
var _said: Dictionary = {}           # "slot/kind" -> lines used up
var _first: int = 0                  # which of two lines comes first tonight
var _slot: int = 0
var _age_s: float = 0.0
var _lasts_s: float = 0.0
var _quiet_s: float = 0.0
var _pushed_s: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = MangaPanel.make(TougeUIStyle.RED, TougeUIStyle.PAPER, 6.0)
	_panel.lean = Vector2(14.0, 14.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.45), true, 1.0, 0.0, 60.0))
	_bust = DriverPortrait.make(7.0)
	_panel.add_art(_bust)
	add_child(_panel)
	_bubble = SpeechBubble.make(36, false, true)
	add_child(_bubble)
	_hide()


func begin_race(a: DriverProfile, b: DriverProfile) -> void:
	_drivers = [a, b]
	_said.clear()
	_first = randi() % 2
	_quiet_s = 0.0
	hush()


func hush() -> void:
	_queue.clear()
	_pushed_s = 0.0
	_hide()


func is_talking() -> bool:
	return visible or not _queue.is_empty()


func hear_pass(new_leader: int) -> void:
	if _quiet_s > QUIET_S - QUIET_PASS_S:
		return
	_queue.clear()
	_hide()
	_ask(new_leader, &"PASS", 0.0)
	_ask(1 - new_leader, &"PASSED", 0.0)


func hear_slip(slot: int) -> void:
	if _quiet_s <= 0.0 and not is_talking():
		_ask(slot, &"SLIP", 0.5)


## The leader speaks first, then the one who still wants to get past.
func hear_last_spurt(leader: int) -> void:
	hush()
	_ask(leader, &"LAST", 1.5)
	_ask(1 - leader, &"LAST", 0.0)


## Somebody sits in the leader's mirrors and does not go away.
func watch(real_s: float, leader: int, gap_m: float, leader_pressure: float) -> void:
	_pushed_s = _pushed_s + real_s if gap_m < PUSHED_GAP_M and leader_pressure > PUSHED_PRESSURE else 0.0
	if _pushed_s > PUSHED_FOR_S and _quiet_s <= 0.0 and not is_talking():
		_pushed_s = 0.0
		_ask(leader, &"PUSHED", 0.0)


static func get_key(driver: DriverProfile, kind: StringName, n: int) -> String:
	return "TALK_%s_%s_%d" % [String(driver.driver_id).to_upper(), kind, n]


func _ask(slot: int, kind: StringName, wait_s: float) -> void:
	var driver := _drivers[slot]
	var used := int(_said.get("%d/%s" % [slot, kind], 0))
	if driver == null or used >= int(LINES[kind]):
		return
	_said["%d/%s" % [slot, kind]] = used + 1
	var n := (used + _first) % int(LINES[kind]) + 1
	_queue.append({"slot": slot, "text": LocaleManager.tr_key(get_key(driver, kind, n)), "wait": wait_s, "age": 0.0})


## busy: a cut-in or a big word is on; a face on top of it would be too much.
func advance(real_s: float, busy: bool) -> void:
	if busy:
		if visible:
			_hide()
	elif visible:
		_age_s += real_s
		if _age_s >= _lasts_s:
			_hide()
		else:
			_pose()
	elif _queue.is_empty():
		_quiet_s = maxf(0.0, _quiet_s - real_s)
	if visible or _queue.is_empty():
		return
	var next := _queue[0]
	next["wait"] = float(next["wait"]) - real_s
	next["age"] = float(next["age"]) + real_s
	if float(next["age"]) > STALE_S:
		_queue.pop_front()
	elif not busy and float(next["wait"]) <= 0.0:
		_queue.pop_front()
		for later in _queue:
			later["age"] = 0.0
		_say(int(next["slot"]), String(next["text"]))


func _say(slot: int, text: String) -> void:
	_slot = slot
	_age_s = 0.0
	_lasts_s = clampf(1.3 + text.length() * (0.085 if LocaleManager.get_locale() == "zh_TW" else 0.04), 1.7, 3.0)
	_quiet_s = QUIET_S
	_panel.recolor(_drivers[slot].get_page_color(), TougeUIStyle.PAPER)
	_bust.show_driver(_drivers[slot])
	_bubble.point(slot == 1)
	_bubble.say(text)
	visible = true
	_pose()


func _hide() -> void:
	visible = false


## Driver A speaks from the left, driver B from the right, like their names in the header.
func _pose() -> void:
	var face := Vector2(236.0, TALL_PX)
	var come := pow(1.0 - clampf(_age_s / 0.14, 0.0, 1.0), 3.0) + pow(clampf((_age_s - _lasts_s + 0.14) / 0.14, 0.0, 1.0), 2.0)
	var away := come * (face.x + 60.0)
	_panel.size = face
	_panel.position = Vector2(-away if _slot == 0 else size.x - face.x + away, 0.0)
	_bust.stand(TALL_PX * 1.62, 0.5, 0.0, TALL_PX * 0.54 - TALL_PX * 1.62 * DriverPortrait.EYES_AT)
	var pop := clampf((_age_s - 0.08) / 0.10, 0.0, 1.0)
	var wide := minf(660.0, size.x - face.x - 16.0)
	_bubble.size = Vector2(wide, 0.0)
	_bubble.position = Vector2(face.x + 16.0 if _slot == 0 else size.x - face.x - 16.0 - wide, maxf(0.0, (TALL_PX - _bubble.size.y) * 0.45))
	_bubble.pivot_offset = Vector2(0.0 if _slot == 0 else wide, _bubble.size.y)
	_bubble.scale = Vector2.ONE * lerpf(0.6, 1.0, pop)
	_bubble.modulate.a = pop * (1.0 - clampf(come, 0.0, 1.0) if _age_s > 0.5 else 1.0)
