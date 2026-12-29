class_name GameFlowController
extends CanvasLayer

## Orchestrates the portrait-first spectator game flow state machine:
## HUB_FEED -> VS_CUTIN -> TALE_OF_TAPE -> GRID_INTRO -> LIVE_SPECTATE -> POST_RACE_RESULTS

enum FlowState {
	HUB_FEED,
	VS_CUTIN,
	TALE_OF_TAPE,
	GRID_INTRO,
	LIVE_SPECTATE,
	POST_RACE_RESULTS,
	TEST_DRIVE,
}

signal state_changed(new_state: FlowState)
signal matchup_staged(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)
signal start_live_race_requested(driver_a: DriverProfile, driver_b: DriverProfile, rule: RaceRule)
signal rematch_requested
signal back_to_hub_requested
signal test_drive_requested

var state: FlowState = FlowState.HUB_FEED
var _real_races: int = 0

var hub_screen: HubFeedScreen
var vs_screen: VSCutInScreen
var tape_screen: TaleOfTapeScreen
var post_screen: PostRaceScreen

var selected_driver_a: DriverProfile = null
var selected_driver_b: DriverProfile = null
var selected_rule: RaceRule = null
var selected_reason_key: String = "RIVALRY_REASON_TURF"


func _ready() -> void:
	layer = 20
	_build_screens()


func _build_screens() -> void:
	hub_screen = HubFeedScreen.new()
	hub_screen.name = "HubFeedScreen"
	hub_screen.challenge_selected.connect(open_vs_cutin)
	hub_screen.test_drive_pressed.connect(test_drive_requested.emit)
	hub_screen.real_race_pressed.connect(_open_real_race)
	add_child(hub_screen)

	vs_screen = VSCutInScreen.new()
	vs_screen.name = "VSCutInScreen"
	vs_screen.proceed_pressed.connect(open_tale_of_tape)
	add_child(vs_screen)

	tape_screen = TaleOfTapeScreen.new()
	tape_screen.name = "TaleOfTapeScreen"
	tape_screen.start_spectate_pressed.connect(_on_start_spectate)
	tape_screen.back_pressed.connect(open_hub)
	add_child(tape_screen)

	post_screen = PostRaceScreen.new()
	post_screen.name = "PostRaceScreen"
	post_screen.rematch_pressed.connect(func():
		post_screen.hide_screen()
		rematch_requested.emit()
	)
	post_screen.next_challenge_pressed.connect(_on_next_challenge)
	post_screen.back_to_hub_pressed.connect(func():
		open_hub()
		back_to_hub_requested.emit()
	)
	add_child(post_screen)


func _hide_all() -> void:
	hub_screen.visible = false
	vs_screen.hide_screen()
	tape_screen.hide_screen()
	post_screen.hide_screen()


func open_hub() -> void:
	_hide_all()
	hub_screen.refresh_feed()
	hub_screen.visible = true
	state = FlowState.HUB_FEED
	state_changed.emit(state)


func open_vs_cutin(da: DriverProfile, db: DriverProfile, rule: RaceRule, reason_key: String = "RIVALRY_REASON_REVENGE") -> void:
	selected_driver_a = da
	selected_driver_b = db
	selected_rule = rule
	selected_reason_key = reason_key
	matchup_staged.emit(da, db, rule)
	_hide_all()
	vs_screen.show_matchup(da, db, rule, reason_key)
	state = FlowState.VS_CUTIN
	state_changed.emit(state)


## The first race with the new physics. Each time another kind of race, and the other one in front.
func _open_real_race() -> void:
	var rules := WorldSim.get_rules_for(WorldSim.get_track_by_id(&"irohazaka"))
	rules = rules.filter(func(r: RaceRule) -> bool: return r.direction == RaceRule.Direction.DOWNHILL)
	var a := WorldSim.get_driver_by_id(&"fujiwara")
	var b := WorldSim.get_driver_by_id(&"nakazato")
	var turn := _real_races
	_real_races += 1
	open_vs_cutin(a if turn % 2 == 0 else b, b if turn % 2 == 0 else a, rules[turn % rules.size()], "RIVALRY_REASON_REVENGE")


func open_tale_of_tape(auto_countdown: bool = true) -> void:
	if selected_driver_a == null or selected_driver_b == null or selected_rule == null:
		open_hub()
		return
	_hide_all()
	tape_screen.show_tape(selected_driver_a, selected_driver_b, selected_rule, auto_countdown)
	state = FlowState.TALE_OF_TAPE
	state_changed.emit(state)


func enter_grid_intro() -> void:
	_hide_all()
	state = FlowState.GRID_INTRO
	state_changed.emit(state)


func enter_test_drive() -> void:
	_hide_all()
	state = FlowState.TEST_DRIVE
	state_changed.emit(state)


func enter_live_spectate() -> void:
	_hide_all()
	state = FlowState.LIVE_SPECTATE
	state_changed.emit(state)


func show_post_race(da: DriverProfile, db: DriverProfile, stats: Dictionary) -> void:
	_hide_all()
	selected_driver_a = da
	selected_driver_b = db
	post_screen.show_results(da, db, stats)
	state = FlowState.POST_RACE_RESULTS
	state_changed.emit(state)


func _on_start_spectate() -> void:
	if selected_driver_a != null and selected_driver_b != null and selected_rule != null:
		enter_grid_intro()
		start_live_race_requested.emit(selected_driver_a, selected_driver_b, selected_rule)


func _on_next_challenge() -> void:
	var ch := WorldSim.create_challenge()
	if not ch.is_empty():
		open_vs_cutin(ch["driver_a"], ch["driver_b"], ch["rule"], str(ch["reason_key"]))
	else:
		open_hub()
