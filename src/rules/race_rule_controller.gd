class_name RaceRuleController
extends Node

enum State { IDLE, COUNTDOWN, RACING, ROUND_COMPLETE, RACE_FINISHED }

var rule: RaceRule = null
var track_query: TrackQueryService = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null

var state: State = State.IDLE
var round_index: int = 1
var is_overtime: bool = false
var lead_slot: int = 0          # 0 = vehicle_a leads, 1 = vehicle_b leads
var scores: Array[int] = [0, 0]
var winner_slot: int = -1
var finish_reason_key: String = ""

var _countdown_timer: float = 0.0
var _overtake_hold_timer: float = 0.0
var _current_leader_slot: int = 0
var _round_elapsed: float = 0.0
var _overtime_rounds_played: int = 0
var _auto_next_round_timer: float = 0.0


func start_match(p_rule: RaceRule, p_query: TrackQueryService, va: TougeVehicle, vb: TougeVehicle) -> void:
	rule = p_rule
	track_query = p_query
	vehicle_a = va
	vehicle_b = vb
	round_index = 1
	is_overtime = false
	lead_slot = 0
	scores = [0, 0]
	winner_slot = -1
	finish_reason_key = ""
	_overtime_rounds_played = 0
	SimClock.min_cooldown_sec = rule.slowmo_min_cooldown_sec
	SimClock.set_enabled(rule.enable_dramatic_slowmo)
	track_query.set_direction(rule.direction)
	_setup_round_positions()


func _setup_round_positions() -> void:
	if rule == null or track_query == null or vehicle_a == null or vehicle_b == null:
		return
	var start_d := 28.0
	if rule.format_type == RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
		vehicle_a.place_on_track(start_d, -1.95)
		vehicle_b.place_on_track(start_d, 1.95)
		_current_leader_slot = 0
	else:
		var lead_car := vehicle_a if lead_slot == 0 else vehicle_b
		var chase_car := vehicle_b if lead_slot == 0 else vehicle_a
		lead_car.place_on_track(start_d + rule.stagger_gap_m, -0.5)
		chase_car.place_on_track(start_d, 0.5)
		_current_leader_slot = lead_slot

	vehicle_a.race_frozen = true
	vehicle_b.race_frozen = true
	_countdown_timer = 3.0
	_overtake_hold_timer = 0.0
	_round_elapsed = 0.0
	state = State.COUNTDOWN
	EventBus.round_started.emit(round_index, is_overtime, lead_slot)


func begin_race_immediately() -> void:
	if state == State.COUNTDOWN:
		_countdown_timer = 0.0
		vehicle_a.race_frozen = false
		vehicle_b.race_frozen = false
		state = State.RACING


## Drops the current match without a result (spectator left, or another matchup was staged).
func abort_match() -> void:
	state = State.IDLE


func advance_to_next_round() -> void:
	if state != State.ROUND_COMPLETE:
		return
	round_index += 1
	lead_slot = 1 - lead_slot
	_setup_round_positions()


func _physics_process(delta: float) -> void:
	if rule == null or vehicle_a == null or vehicle_b == null:
		return

	match state:
		State.COUNTDOWN:
			_countdown_timer -= delta
			if _countdown_timer <= 0.0:
				vehicle_a.race_frozen = false
				vehicle_b.race_frozen = false
				state = State.RACING
		State.RACING:
			_round_elapsed += delta
			_evaluate_race_progress(delta)
		State.ROUND_COMPLETE:
			_auto_next_round_timer -= delta
			if _auto_next_round_timer <= 0.0:
				advance_to_next_round()
		_:
			pass


func _evaluate_race_progress(delta: float) -> void:
	var prog_a := vehicle_a.track_progress_m
	var prog_b := vehicle_b.track_progress_m
	var lead_now := 0 if prog_a >= prog_b else 1
	var gap_signed := prog_a - prog_b
	var abs_gap := absf(gap_signed)
	var track_end := track_query.total_length_m - 45.0

	if lead_now != _current_leader_slot and _round_elapsed > 1.5:
		_current_leader_slot = lead_now
		var pass_car := vehicle_a if lead_now == 0 else vehicle_b
		EventBus.overtake_occurred.emit(lead_now, pass_car.speed_kmh)

	if rule.format_type == RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
		if prog_a >= track_end or prog_b >= track_end:
			_finish_match(lead_now, "HUD_WIN_BY_FINISH")
		return

	var initial_lead := vehicle_a if lead_slot == 0 else vehicle_b
	var initial_chase := vehicle_b if lead_slot == 0 else vehicle_a
	var lead_prog := initial_lead.track_progress_m
	var chase_prog := initial_chase.track_progress_m

	# Victory Condition 1: Chase car overtakes and holds the pass
	if chase_prog > lead_prog + 1.4:
		_overtake_hold_timer += delta
		if _overtake_hold_timer >= rule.overtake_hold_seconds:
			_resolve_round(1 - lead_slot, "HUD_WIN_BY_OVERTAKE")
			return
	else:
		_overtake_hold_timer = maxf(0.0, _overtake_hold_timer - delta * 2.0)

	# Victory Condition 2: Lead car pulls away past threshold
	if (lead_prog - chase_prog) >= rule.pull_away_win_gap_m:
		_resolve_round(lead_slot, "HUD_WIN_BY_PULLAWAY")
		return

	# End of mountain pass reached
	if lead_prog >= track_end or chase_prog >= track_end:
		if (lead_prog - chase_prog) > (rule.stagger_gap_m + 6.0):
			_resolve_round(lead_slot, "HUD_WIN_BY_PULLAWAY")
		elif chase_prog > lead_prog - 3.0:
			_resolve_round(1 - lead_slot, "HUD_WIN_BY_OVERTAKE")
		else:
			_resolve_round(-1, "HUD_DRAW_OVERTIME")


func _resolve_round(round_winner: int, reason_key: String) -> void:
	if rule.format_type == RaceRule.FormatType.SUDDEN_DEATH_CAT_MOUSE:
		var final_winner := round_winner if round_winner >= 0 else lead_slot
		_finish_match(final_winner, reason_key if round_winner >= 0 else "HUD_WIN_BY_POINTS")
		return

	# Alternating Lead-Chase format
	if round_winner >= 0:
		scores[round_winner] += 1

	EventBus.round_finished.emit(round_index, round_winner, reason_key)

	var pair_complete := (round_index % 2 == 0)
	if not pair_complete:
		state = State.ROUND_COMPLETE
		_auto_next_round_timer = 2.6
		return

	# Check decisive winner after a round pair
	if scores[0] != scores[1]:
		var w := 0 if scores[0] > scores[1] else 1
		_finish_match(w, "HUD_WIN_BY_POINTS")
	elif rule.allow_overtime and _overtime_rounds_played < rule.max_overtime_rounds:
		is_overtime = true
		_overtime_rounds_played += 1
		state = State.ROUND_COMPLETE
		_auto_next_round_timer = 2.6
	else:
		var tie_winner := 0 if vehicle_a.track_progress_m >= vehicle_b.track_progress_m else 1
		_finish_match(tie_winner, "HUD_WIN_BY_POINTS")


func _finish_match(w_slot: int, reason_key: String) -> void:
	winner_slot = w_slot
	finish_reason_key = reason_key
	state = State.RACE_FINISHED
	var win_car := vehicle_a if w_slot == 0 else vehicle_b
	var lose_car := vehicle_b if w_slot == 0 else vehicle_a
	var w_key := win_car.driver_profile.name_key if win_car.driver_profile != null else "DRIVER_FUJIWARA"
	if win_car.driver_profile != null and lose_car.driver_profile != null:
		WorldSim.record_race_result(win_car.driver_profile.driver_id, lose_car.driver_profile.driver_id)
	EventBus.race_finished.emit(w_slot, w_key, reason_key)


func get_hud_snapshot() -> Dictionary:
	var gap_m := 0.0
	var progress_ratio := 0.0
	if vehicle_a != null and vehicle_b != null and track_query != null:
		gap_m = vehicle_a.track_progress_m - vehicle_b.track_progress_m
		progress_ratio = clampf(maxf(vehicle_a.track_progress_m, vehicle_b.track_progress_m) / maxf(track_query.total_length_m, 1.0), 0.0, 1.0)
	return {
		"state": state,
		"round_index": round_index,
		"is_overtime": is_overtime,
		"lead_slot": lead_slot,
		"scores": scores,
		"gap_m": gap_m,
		"progress_ratio": progress_ratio,
		"countdown_timer": maxf(0.0, _countdown_timer),
		"winner_slot": winner_slot,
		"finish_reason_key": finish_reason_key,
	}
