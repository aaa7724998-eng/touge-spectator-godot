class_name RaceRuleController
extends Node

enum State { IDLE, COUNTDOWN, RACING, ROUND_COMPLETE, RACE_FINISHED }

const LAST_SPURT_M: float = 700.0    # half a minute: long enough to feel, short enough to hold the breath
const LINE_WAIT_MAX_S: float = 3.0   # longest wait for the second car
const LINE_LINGER_S: float = 0.7     # ... and how long to watch once both are over

var rule: RaceRule = null
var track_query: TrackQueryService = null
var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null

var state: State = State.IDLE
var round_index: int = 1
var chase_gap_m: Array[float] = [0.0, 0.0]  # average distance behind in each driver's last run as chaser
var lead_slot: int = 0          # 0 = vehicle_a leads, 1 = vehicle_b leads
var scores: Array[int] = [0, 0]
var winner_slot: int = -1
var finish_reason_key: String = ""

var _countdown_timer: float = 0.0
var line_crossed: bool = false  # somebody has finished; waiting for the other car
var in_last_spurt: bool = false
var _line_timer: float = 0.0
var _line_winner: int = -1
var _line_reason: String = ""
var _current_leader_slot: int = 0
var _somebody_led: bool = true      # false: just off a start side by side, being the first ahead is no pass
var _round_elapsed: float = 0.0
var _chase_gap_sum: float = 0.0  # metres x seconds, this run
var _auto_next_round_timer: float = 0.0


func start_match(p_rule: RaceRule, p_query: TrackQueryService, va: TougeVehicle, vb: TougeVehicle) -> void:
	rule = p_rule
	track_query = p_query
	vehicle_a = va
	vehicle_b = vb
	round_index = 1
	chase_gap_m = [0.0, 0.0]
	lead_slot = 0
	scores = [0, 0]
	winner_slot = -1
	finish_reason_key = ""
	SimClock.min_cooldown_sec = rule.slowmo_min_cooldown_sec
	SimClock.set_enabled(rule.enable_dramatic_slowmo)
	track_query.set_direction(rule.direction)
	_setup_round_positions()


func _setup_round_positions() -> void:
	if rule == null or track_query == null or vehicle_a == null or vehicle_b == null:
		return
	var start_d := 28.0
	_somebody_led = true
	if is_real():         # the new physics puts its cars on the grid itself
		var side_by_side := rule.format_type == RaceRule.FormatType.SIDE_BY_SIDE_STANDING
		for car: TougeVehicle in [vehicle_a, vehicle_b]:
			var leads := car.slot_index == lead_slot
			if side_by_side:
				car.line_up_real(0.0, -1 if car.slot_index == 0 else 1)
			else:
				car.line_up_real(rule.stagger_gap_m if leads else 0.0)
		_somebody_led = not side_by_side
		_current_leader_slot = 0 if side_by_side else lead_slot
	elif rule.format_type == RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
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
	line_crossed = false
	in_last_spurt = false
	_round_elapsed = 0.0
	_chase_gap_sum = 0.0
	state = State.COUNTDOWN
	EventBus.round_started.emit(round_index, lead_slot)


func begin_race_immediately() -> void:
	if state == State.COUNTDOWN:
		_countdown_timer = 0.0
		vehicle_a.race_frozen = false
		vehicle_b.race_frozen = false
		state = State.RACING


## Do both have the new physics?
func is_real() -> bool:
	return vehicle_a.duel != null and vehicle_b.duel != null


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
			if line_crossed:
				_wait_for_second_car(delta)
			else:
				_track_chase_gap(delta)
				_evaluate_race_progress()
		State.ROUND_COMPLETE:
			_auto_next_round_timer -= delta
			if _auto_next_round_timer <= 0.0:
				advance_to_next_round()
		_:
			pass


## How closely the chaser follows, averaged over the run. Being past the leader counts as zero.
func _track_chase_gap(delta: float) -> void:
	var lead := vehicle_a if lead_slot == 0 else vehicle_b
	var chase := vehicle_b if lead_slot == 0 else vehicle_a
	_chase_gap_sum += maxf(0.0, lead.track_progress_m - chase.track_progress_m) * delta
	chase_gap_m[1 - lead_slot] = _chase_gap_sum / _round_elapsed


func _evaluate_race_progress() -> void:
	var prog_a := vehicle_a.track_progress_m
	var prog_b := vehicle_b.track_progress_m
	var lead_now := 0 if prog_a >= prog_b else 1
	var abs_gap := absf(prog_a - prog_b)

	if lead_now != _current_leader_slot and _round_elapsed > 1.5 and (abs_gap > RoadDuel.LEADS_BY_M or not is_real()):
		_current_leader_slot = lead_now
		if _somebody_led:
			EventBus.overtake_occurred.emit(lead_now, (vehicle_a if lead_now == 0 else vehicle_b).speed_kmh)
	_somebody_led = _somebody_led or abs_gap > RoadDuel.LEADS_BY_M

	if not in_last_spurt and get_metres_left() <= LAST_SPURT_M:
		in_last_spurt = true
		EventBus.last_spurt_started.emit(lead_now, abs_gap)

	# Only the finish line decides. A pass or a big gap on the way down can still be undone.
	if maxf(prog_a, prog_b) >= finish_line_m():
		_cross_line(lead_now, abs_gap)


## For the car in front.
func get_metres_left() -> float:
	return maxf(0.0, finish_line_m() - maxf(vehicle_a.track_progress_m, vehicle_b.track_progress_m))


func finish_line_m() -> float:
	return track_query.total_length_m - TrackQueryService.FINISH_RUN_OFF_M


## The first car over the line settles the run; the result waits a moment for the other one.
func _cross_line(first_slot: int, gap_m: float) -> void:
	line_crossed = true
	_line_timer = LINE_WAIT_MAX_S
	_line_winner = first_slot
	if rule.format_type == RaceRule.FormatType.SIDE_BY_SIDE_STANDING:
		_line_reason = "HUD_WIN_BY_FINISH"
	elif first_slot != lead_slot:
		_line_reason = "HUD_WIN_BY_OVERTAKE"
	elif gap_m > rule.stagger_gap_m + 6.0:
		_line_reason = "HUD_WIN_BY_PULLAWAY"
	elif rule.format_type == RaceRule.FormatType.SUDDEN_DEATH_CAT_MOUSE:
		_line_reason = "HUD_WIN_BY_HOLD"
	else:
		# Lead-chase: a chaser who hangs on until the line has earned a draw.
		_line_winner = -1
		_line_reason = "HUD_DRAW_HELD_ON"
	EventBus.maneuver_triggered.emit(_line_winner if _line_winner >= 0 else 1 - lead_slot, &"finish", _line_reason)


func _wait_for_second_car(delta: float) -> void:
	_line_timer -= delta
	if _line_timer > LINE_LINGER_S and minf(vehicle_a.track_progress_m, vehicle_b.track_progress_m) >= finish_line_m():
		_line_timer = LINE_LINGER_S
	if _line_timer > 0.0:
		return
	if rule.format_type == RaceRule.FormatType.ALTERNATING_LEAD_CHASE:
		_resolve_round(_line_winner, _line_reason)
	else:
		_finish_match(_line_winner, _line_reason)


func _resolve_round(round_winner: int, reason_key: String) -> void:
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
	else:
		# Level on points: whoever stuck closer to the other as chaser wins.
		_finish_match(0 if chase_gap_m[0] <= chase_gap_m[1] else 1, "HUD_WIN_BY_CLOSER")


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
		"lead_slot": lead_slot,
		"front_slot": _current_leader_slot,
		"scores": scores,
		"gap_m": gap_m,
		"progress_ratio": progress_ratio,
		"countdown_timer": maxf(0.0, _countdown_timer),
		"winner_slot": winner_slot,
		"finish_reason_key": finish_reason_key,
	}
