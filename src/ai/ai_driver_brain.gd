class_name AIDriverBrain
extends Node

## Reference-grade Simcade Touge AI Controller:
## - Steers the direction of travel, not the nose: pure pursuit on the baked line plus the tire slip
##   that turn needs, so opposite lock in a drift comes out by itself
## - Drifts only where it pays (hairpins): initiated before turn-in, angle follows the corner
## - Bounded, believable mistake model (minor execution loss only; rare explicit final-stretch gamble)


enum DriftPhase { NONE, ENTRY, SUSTAIN, EXIT }

const SETTLE_FAST_S: float = 0.50
## Close fights: a drift driver keeps the car on the edge between grip and slide with small weight
## shifts (rally style). The wheel never rests, the car stays on its path and can change lanes at
## any moment. A grip driver has no such freedom: planted, quick, but slower to change lanes.
const SLIDE_WORTH_DEG: float = 3.0
const RALLY_GAP_M: float = 12.0
const RALLY_SLIP_DEG: float = 5.0           # weight thrown about, tires still rolling
## Time a driver takes to change lanes: planted cars cannot dart about.
const LANE_CHANGE_S: float = 0.85
const LANE_CHANGE_RALLY_S: float = 0.72
const LANE_CHANGE_GRIP_S: float = 1.05
const SLIDE_CLEAR_M: float = 0.45          # a sliding car is wide: this much air to the barrier
const LINE_EVERY_TICKS: int = 8
const CLOSING_DECEL: float = 3.0           # closing in, plan to lose the extra speed this gently
const CLOSING_VIEW_M: float = 35.0
const CLOSING_LAG_S: float = 0.25
## More engine than the car in front: sitting behind them on part throttle for this long, a driver
## pulls out and drives past on the straight instead of waiting for a corner.
const SPARE_POWER_S: float = 0.7
const STRAIGHT_VIEW_M: float = 420.0
const CAR_LENGTH_M: float = 4.3
const FEEL_CAUTION: float = 0.08           # not sure of the limit: leave a margin...
const FEEL_ERROR: float = 0.16             # ... and still be wrong now and then
const GUTTER_BLOCKED_SHIFT_M: float = 0.9
const LANE_WIDTH_M: float = 2.15       # car width plus a little daylight
const ALONGSIDE_GAP_M: float = 6.0
const CLEAR_LATERAL_M: float = 1.7       # far enough apart sideways to drive past
const WASHED_FROM_M: float = 0.6
const WASHED_FULL_M: float = 1.8
const LOOSE_TAIL_DEG: float = 7.0
const ACROSS_DEG: float = 40.0           # stopped this far across the road: back out
const BACKING_S: float = 1.4
const PRESSURE_ROAD_M: float = 2000.0    # on a longer pass drivers pace their nerves
const PASS_EFFORT: float = 0.055         # how much of what is held back goes into a pass
## A chaser whose nose has reached the leader's rear wheel has earned a lane; until then the leader
## may shut the door, but only once per corner: every move sideways costs speed.
const NOSE_AT_REAR_WHEEL_M: float = 3.3
const BLOCK_RANGE_M: float = 11.0
const BLOCK_SHIFT_M: float = 1.5
const BLOCK_KEEP_M: float = 0.9            # never blocks closer to the edge than this
## FF cure for understeer: a short pull on the handbrake swings the tail out and the nose in, and
## the throttle, on the front wheels, pulls the car straight again.
const SET_SLIDING_S: float = 0.7
const SET_SLIDING_SHARE: float = 0.55     # of the angle: from there the tail comes round by itself
const SLIDE_COST_MPS: float = 3.0        # speed they give away at most to get the tail moving
const SLIDE_FOLLOWS: float = 0.6
const SLIDE_SETTLE: float = 1.0          # sliding, the path answers later: correct it more gently
const FF_HANDBRAKE_S: float = 0.25
const FF_PULL_S: float = 0.7
const FF_HANDBRAKE_MAX_SLOPE: float = 0.03  # climbing, the loaded rear will not let go: just slow down
const FF_HANDBRAKE_REST_S: float = 9.0
const UNDERSTEER_FELT: float = 0.35
const LEADER_READ_S: float = 1.0          # how far ahead an attacker reads where the leader is going
const DRIFT_BLOCK_ANGLE_DEG: float = 2.0   # drift drivers put the whole car across the inside
const PULL_OUT_GAP_M: float = 15.0
const STEER_PREVIEW_S: float = 0.18      # covers steering and tire lag
const NATURAL_SLIP_RAD: float = 0.10      # a gripping car points this far off its path without anybody worrying
const MOST_OFF_RAD: float = 0.16
const SLIP_SPRING: float = 36.0           # 1/s², gathering up or holding an angle
const YAW_DAMPING: float = 12.0           # 1/s
## A four-wheel drift is neither grip nor slide: the angle is set on the way in, so that the tires hang on the
## edge where they half stick and half slide. Then the nose already points through the bend, the front wheels
## have little left to do, and the right foot decides how much the car turns.
const EDGE_WORTH_FROM: float = 0.80
const EDGE_WORTH_FULL: float = 0.92
const FRONT_MOST: float = 1.05            # peaks of slip, the front tires' edge
## The nose goes where it is needed first; the place on the road is put right in passing.
const HANDS_LAG_S: float = 0.05            # the same as in four_wheel.py
const FEET_LAG_S: float = 0.09
const OFF_SPEED: float = 2.0
const OFF_PLACE_M: float = 1.0
const NOSE_PLACE: float = 5.0              # m/s² per metre beside the line
const NOSE_TURN: float = 6.0               # m/s² per m/s of leaving it
const EYES_AHEAD_M: float = 1.5          # of the front axle
const NOSE_BITE: float = 95.0              # m/s² per radian of front slip
const FOOT_SPEED: float = 0.35
const FOOT_TOO_FAST: float = 0.9
const FOOT_ANGLE: float = 2.0              # pedal per radian of missing angle
const FOOT_CATCH: float = 6.0              # and per radian too much
const BRAKE_CATCH: float = 7.0
const FOOT_AHEAD_S: float = 0.25
const MISSING_COUNTS: float = 0.02         # radians of missing angle that excuse a fast swing
const FOOT_LIFT: float = 1.0               # pedal per peak of slip the nose is short of
const TRUST: float = 1.0
const PEDAL_LAG_S: float = 0.07
const EDGE_LOOSE_DEG: float = 6.0          # this much more than planned: foot off
const FOUR_WHEEL_SURE: float = 0.995
const SURE_SHARE: float = 0.93            # of the front grip: what everybody can use without thinking
const RUN_OFF_M: float = TrackQueryService.FINISH_RUN_OFF_M          # past the finish line: brake, then park before the road ends

var vehicle: TougeVehicle = null
var opponent: TougeVehicle = null
var driver_profile: DriverProfile = null
var track_query: TrackQueryService = null

var evaluator := ManeuverEvaluator.new()
var form := RaceForm.new()
var drift_plan := DriftPlan.new()
const PLAN_EVERY_TICKS: int = 4
var _plan: Dictionary = {}
var _plan_age: int = 0
var _plan_style: StringName = &""
const WALL_FORESIGHT_S: float = 0.42
const WALL_EASE_M: float = 0.5
var _line: int = TrackQueryService.Line.GRIP   # this driver's own line
var _drain_line: int = TrackQueryService.Line.GUTTER
var pass_plan := OvertakePlan.new()
var pressure := DriverPressure.new()
var rivalry_tension: float = 0.5
var _can_stalk: bool = false
var _opponent_was_dark: bool = false
var _rng := RandomNumberGenerator.new()
var _allow_final_gamble: bool = true

var drift_phase: DriftPhase = DriftPhase.NONE
var _drift_entry_timer: float = 0.0
var _drift_exit_timer: float = 0.0
var _max_lat: float = 2.8       # room for a car where we are now
var _mistake_timer: float = 0.0
var _mistake_cooldown: float = 9.0
var _mistake_side: float = 1.0
var _gutter_weight: float = 0.0
var _gutter_blocked: bool = false
var _brake_feed: float = 0.0
var _wanted_curvature: float = 0.0
var _edge_worth: float = 0.0
var _slide_worth: float = 1.0     # 0..1, does this speed need everything a slide gives?
var _side_wanted_n: float = 0.0   # what turns the car once the tail is where it should be
var _slide_in_gutter: bool = false
var live_line := LiveLine.new()
var _line_age: int = 0
var _room_at: PackedFloat32Array = []      # how far from the middle this car can be, per control point
var _tight_at: PackedFloat32Array = []
var _their_line: PackedFloat32Array = []   # what the other driver is expected to follow
var _spare_power_s: float = 0.0  # held up on a straight with the throttle half open
var _feel: float = 1.0          # what they believe about the limit in this corner, 1 = right
var _feel_corner: float = 0.0
var _lat_shift: float = 0.0
var _lane_side: float = 0.0
var _block_side: float = 0.0    # side the door is shut on, 0 = open
var _block_spent: bool = false  # one block per corner
var _block_corner: float = 0.0  # which way that corner goes
var _drift_blocking: bool = false
var _rally: float = 0.0         # 0..1, how much of the rally style is in use
var _rally_lean: float = 0.0    # -1..1, which way the weight is thrown
var _answered_attack: bool = false
var _wide_timer: float = 0.0    # braked too late, washing out of the corner
var _wide_side: float = 0.0
var _wide_crash: bool = false
var _wide_m: float = 0.0
var _shift_rate: float = 0.0  # m/s the car moves sideways off its line
var _path_yaw_rate: float = 0.0
var _stuck_timer: float = 0.0
var _backing_s: float = 0.0
var _handbrake_s: float = 0.0       # > 0: FF driver has the handbrake up to turn the nose in
var _pull_straight_s: float = 0.0   # then the driven front wheels drag the car straight
var _handbrake_rest_s: float = 0.0
var _understeer_s: float = 0.0
var _unwind: float = 0.0       # 0..1, how far the wheel is being opened to let the front bite
var _understeer_rest_s: float = 0.0

var last_target_speed_mps: float = 0.0   # telemetry for tuning probes
var active_style_key: String = "STYLE_DRIFT"
var active_maneuver_id: StringName = &""
var active_maneuver_key: String = ""


func setup(
	v: TougeVehicle,
	opp: TougeVehicle,
	driver: DriverProfile,
	query: TrackQueryService,
	seed_value: int = -1,
	allow_final_gamble: bool = true
) -> void:
	vehicle = v
	opponent = opp
	driver_profile = driver.for_direction(query.active_direction == RaceRule.Direction.DOWNHILL) if driver != null and query != null else driver
	track_query = query
	_allow_final_gamble = allow_final_gamble
	active_style_key = driver_profile.get_style_key() if driver != null else "STYLE_DRIFT"
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	if driver_profile != null and query != null and v != null:
		_line = RacingLinePlanner.get_style_line(driver_profile.preferred_style)
		_drain_line = TrackQueryService.Line.GUTTER
		var id := driver_profile.driver_id
		var practiced := query.track_data.practiced if query.track_data != null else null
		var own := practiced.get_line(id, query.active_direction, query.total_length_m) if practiced != null else PackedFloat32Array()
		if not own.is_empty():
			_line = query.add_line(own, PracticedLines.STEP_M)
			var in_drain := practiced.get_line(id, query.active_direction, query.total_length_m, true)
			if not in_drain.is_empty():
				_drain_line = query.add_line(in_drain, PracticedLines.STEP_M)
		drift_plan = DriftPlan.for_driver(query, driver_profile, v.vehicle_spec, _line)
		_survey_road()
	evaluator.reset()
	pass_plan.commit_s = OvertakePlan.COMMIT_GRIP_S if driver_profile != null and driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP else OvertakePlan.COMMIT_S
	drift_phase = DriftPhase.NONE
	_drift_entry_timer = 0.0
	_drift_exit_timer = 0.0
	_mistake_timer = 0.0
	_mistake_cooldown = 9.0
	_gutter_weight = 0.0
	_lat_shift = 0.0
	_plan = {}
	_shift_rate = 0.0
	_path_yaw_rate = 0.0
	_backing_s = 0.0
	_stuck_timer = 0.0
	_handbrake_s = 0.0
	_pull_straight_s = 0.0
	_handbrake_rest_s = 0.0
	_unwind = 0.0


func _ready() -> void:
	EventBus.round_started.connect(_on_round_started)


## Call after setup(): what is at stake, and whether this format has a lead/chase phase.
func set_match_context(tension: float, can_stalk: bool) -> void:
	rivalry_tension = tension
	_can_stalk = can_stalk
	form.begin_match(_rng)


func _on_round_started(_round_index: int, _lead_slot: int) -> void:
	if driver_profile == null:
		return
	evaluator.begin_round()
	form.begin_round(_rng, driver_profile, rivalry_tension, _can_stalk)
	_mistake_timer = 0.0
	_mistake_cooldown = 9.0
	_opponent_was_dark = false
	_reset_battle()


func _reset_battle() -> void:
	pass_plan.reset()
	pressure.reset()
	_rally = 0.0
	_rally_lean = 0.0
	_handbrake_s = 0.0
	_pull_straight_s = 0.0
	_handbrake_rest_s = 0.0
	live_line.reset()
	_spare_power_s = 0.0
	_lat_shift = 0.0
	_block_side = 0.0
	_block_spent = false
	_drift_blocking = false
	_lane_side = 0.0
	_answered_attack = false
	_wide_timer = 0.0
	_wide_m = 0.0
	if vehicle != null:
		vehicle.attack_side = 0.0
		vehicle.pressure = 0.0


## Before the race: how much room this car has at every control point of the live line.
func _survey_road() -> void:
	live_line.setup(track_query.total_length_m)
	var count := int(track_query.total_length_m / LiveLine.STEP_M) + LiveLine.COUNT + 8
	_room_at.resize(count)
	_tight_at.resize(count)
	_their_line.resize(count)
	var inner := TrackQueryService.LINE_MARGIN_M if driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP else TrackQueryService.DRIFT_INNER_MARGIN_M - 0.25
	for i in range(count):
		var at := minf(i * LiveLine.STEP_M, track_query.total_length_m)
		var tight := TrackQueryService.hairpin_factor(absf(track_query.curvature_at(at)))
		_tight_at[i] = tight
		_room_at[i] = float(track_query.sample_at(at)["width"]) * 0.5 - maxf(lerpf(TrackQueryService.LINE_MARGIN_M, inner, tight), _get_reach(drift_plan.angle_at(at)) + SLIDE_CLEAR_M)
		_their_line[i] = track_query.line_lat_at(at, TrackQueryService.Line.GRIP)


## Works out the line for the room that is left: an attacker goes for the empty side of the road,
## cars side by side leave each other a lane, a leader may cover the inside. Without any of that the
## detour melts away and the practised line is back.
func _update_live_line(opponent_gap_m: float, opponent_lat: float, door: float) -> void:
	_line_age += 1
	if _line_age < LINE_EVERY_TICKS:
		return
	_line_age = 0
	var is_grip := driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP
	var beside := vehicle.lateral_offset_m - opponent_lat
	var abs_gap := absf(opponent_gap_m)
	var side := 0.0           # keep to this side of them...
	var weight := 0.0         # ... this strictly
	if pass_plan.is_active() and opponent_gap_m > ALONGSIDE_GAP_M * 0.5:
		side = pass_plan.side
		weight = 1.0 - smoothstep(PULL_OUT_GAP_M * 0.7, PULL_OUT_GAP_M, opponent_gap_m)
	if abs_gap < ALONGSIDE_GAP_M:
		# Both cars use the side the attacker took, so they never argue about who goes where.
		if pass_plan.is_active():
			_lane_side = pass_plan.side
		elif opponent != null and opponent.attack_side != 0.0:
			_lane_side = -opponent.attack_side
		elif _lane_side == 0.0 or beside * _lane_side < -1.4:
			_lane_side = signf(beside) if beside != 0.0 else (1.0 if vehicle.slot_index == 1 else -1.0)
		side = _lane_side
		# The chaser keeps clear of the leader; the leader only yields room to a car really beside them.
		# (If both corrected for each other from further away they would sway in turn.)
		var from_gap := ALONGSIDE_GAP_M * 0.7 if opponent_gap_m > 0.0 else NOSE_AT_REAR_WHEEL_M
		weight = maxf(weight, 1.0 - smoothstep(from_gap, from_gap + (1.8 if opponent_gap_m > 0.0 else 0.8), abs_gap))
	elif abs_gap > ALONGSIDE_GAP_M * 1.4:
		_lane_side = 0.0

	var first := LiveLine.get_first(vehicle.track_progress_m)
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var bends := PackedFloat32Array()
	var edges := PackedVector2Array()
	edges.resize(LiveLine.COUNT)
	low.resize(LiveLine.COUNT)
	high.resize(LiveLine.COUNT)
	bends.resize(LiveLine.COUNT)
	var near := 1.0 - smoothstep(12.0, 18.0, abs_gap)
	var lean_room := 0.45 if is_grip else 0.75 * _rally   # slow hands, or a car across the road: more room
	var their_now := opponent_lat - track_query.line_lat_at(opponent.track_progress_m, TrackQueryService.Line.GRIP) if opponent != null and abs_gap < 100.0 else 0.0
	for i in range(LiveLine.COUNT):
		var k := mini(first + i, _room_at.size() - 1)
		var at := k * LiveLine.STEP_M
		var own := _planned_lat(at)
		var room := maxf(1.0, _room_at[k] - (lean_room + 0.5 * _tight_at[k]) * near)
		var left := minf(-room, own)
		var right := maxf(room, own)
		edges[i] = Vector2(left - own, right - own)
		if weight > 0.0:
			var theirs := clampf(_their_line[k] + their_now, -room, room)
			if side > 0.0:
				left = maxf(left, lerpf(left, minf(theirs + LANE_WIDTH_M, room), weight))
			else:
				right = minf(right, lerpf(right, maxf(theirs - LANE_WIDTH_M, -room), weight))
		elif door != 0.0:
			var covered := minf(own * door + BLOCK_SHIFT_M, maxf(room - BLOCK_KEEP_M, own * door))
			if door > 0.0:
				left = maxf(left, covered)
			else:
				right = minf(right, -covered)
		low[i] = left - own
		high[i] = maxf(right, left) - own
		bends[i] = track_query.line_curvature_at(at, _line)
	var hands_s := LANE_CHANGE_GRIP_S if is_grip else lerpf(LANE_CHANGE_S, LANE_CHANGE_RALLY_S, _rally)
	live_line.solve(first, low, high, edges, bends, maxf(9.0, vehicle.speed_mps * hands_s))


## A new corner, a new guess at what the car will do off the practised line.
func _judge_corner(signed_curvature: float) -> void:
	var corner := signf(signed_curvature) if absf(signed_curvature) > 0.012 else 0.0
	if corner == _feel_corner or opponent == null:
		return
	_feel_corner = corner
	if corner != 0.0:
		var unsure := 1.0 - driver_profile.car_feel
		_feel = 1.0 - unsure * FEEL_CAUTION + clampf(_rng.randfn(), -1.8, 1.8) * unsure * FEEL_ERROR


## Where the leader will be across the road in a moment: they follow their line, and a gap that is
## about to close is no gap.
func _leader_heading_lat(opponent_lat: float) -> float:
	var at := opponent.track_progress_m
	var line := TrackQueryService.Line.GRIP
	return opponent_lat + track_query.line_lat_at(at + opponent.speed_mps * LEADER_READ_S, line) - track_query.line_lat_at(at, line)


## Returns the side the leader is covering, 0 = none. Chosen once on the way to a corner and kept
## until the corner is over or the chaser gets a wheel in.
func _shut_the_door(opponent_gap_m: float) -> float:
	var ahead := track_query.get_max_abs_curvature_ahead(vehicle.track_progress_m, 0.0, 45.0)
	var inside := signf(float(ahead["signed_curvature"]))
	if float(ahead["abs_curvature"]) < 0.012 or inside != _block_corner:
		_block_spent = false
		_block_corner = inside
	var behind := -opponent_gap_m
	if _block_side != 0.0:
		if behind < NOSE_AT_REAR_WHEEL_M or behind > BLOCK_RANGE_M * 1.4 or float(ahead["abs_curvature"]) < 0.012 or inside != _block_side:
			_block_side = 0.0
			_drift_blocking = false
		return _block_side
	if _block_spent or opponent == null or opponent.attack_side == 0.0 or behind < NOSE_AT_REAR_WHEEL_M or behind > BLOCK_RANGE_M:
		return 0.0
	var beyond := track_query.get_max_abs_curvature_ahead(vehicle.track_progress_m, 0.0, 75.0)
	var hairpin := TrackQueryService.hairpin_factor(float(beyond["abs_curvature"])) > 0.4 and signf(float(beyond["signed_curvature"])) == inside
	# A drifter shuts a hairpin before anyone asks: sideways, the car covers the inside by itself.
	var drifter := hairpin and driver_profile.preferred_style == DriverProfile.DrivingStyle.DRIFT
	if float(ahead["abs_curvature"]) < 0.02 or (opponent.attack_side != inside and not drifter):
		return 0.0
	_block_spent = true
	if not drifter and _rng.randf() > 0.25 + driver_profile.aggression * 0.6:
		return 0.0
	_block_side = inside
	_drift_blocking = drifter
	if _drift_blocking:
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"drift_block", "MOVE_DRIFT_BLOCK")
	return _block_side


## The leader's answer to an attack into a corner. With a car up the inside they have to brake.
## A stressed one may brake too late instead, wash wide and open the door. Once the pressure is
## full that is certain, and worse. Only drivers going all out ever take it into the barrier.
func _react_to_attack(delta: float, opponent_gap_m: float, corner_curvature: float, corner_dist_m: float) -> float:
	_wide_timer = maxf(0.0, _wide_timer - delta)
	var inside := signf(corner_curvature)
	var entering := absf(corner_curvature) > 0.02 and corner_dist_m <= 30.0
	if entering and pressure.is_breaking() and _wide_timer <= 0.0:
		_wash_wide(-inside, true)
		return INF
	if opponent == null or opponent.attack_side == 0.0 or opponent_gap_m > 1.5 or opponent_gap_m < -9.0:
		_answered_attack = false
		return INF
	if not entering:
		if corner_dist_m > 45.0:
			_answered_attack = false
		return INF
	if not _answered_attack:
		_answered_attack = true
		if opponent_gap_m < -2.5 and _rng.randf() < pressure.level * pressure.level * 0.6:
			_wash_wide(-inside, false)
	if opponent.attack_side == inside and opponent_gap_m > -4.6 and _wide_timer <= 0.0:
		return maxf(6.0, opponent.speed_mps - 1.2)
	return INF


func _wash_wide(side: float, cracked: bool) -> void:
	_wide_timer = _rng.randf_range(2.6, 3.1) if cracked else _rng.randf_range(1.8, 2.2)
	_wide_side = side
	var nerves := 1.0 - driver_profile.composure_under_pressure
	_wide_crash = form.all_out and _rng.randf() < (0.35 if cracked else 0.12) + nerves * 0.4
	if cracked:
		pressure.release_after_big_mistake()
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"cracked", "MOVE_CRACKED")
	else:
		pressure.release_after_small_mistake()
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"understeer", "MOVE_UNDERSTEER")


## Right behind and in the same tracks: match their speed instead of running into the bumper.
## An attacker closes right up, because they are about to be out of those tracks.
func _get_follow_speed_cap(opponent_gap_m: float, opponent_lat: float) -> float:
	if opponent_gap_m < 2.0 or opponent_gap_m > CLOSING_VIEW_M:
		return INF
	# An attacker sits closer, but nobody noses into the space of a car they have not cleared yet.
	# Judged by where both will be once the brakes bite.
	var side_speed := vehicle.linear_velocity.dot(track_query.sample_at(vehicle.track_progress_m)["right"] as Vector3)
	var apart := absf(vehicle.lateral_offset_m - opponent_lat + side_speed * CLOSING_LAG_S)
	var room := lerpf(5.1 if pass_plan.is_active() else 5.6, 1.0, smoothstep(CLEAR_LATERAL_M - 0.3, CLEAR_LATERAL_M + 0.1, minf(apart, absf(vehicle.lateral_offset_m - opponent_lat) + 0.3)))
	var spare := opponent_gap_m - (vehicle.speed_mps - opponent.speed_mps) * CLOSING_LAG_S - room
	return maxf(5.0, opponent.speed_mps + (sqrt(2.0 * CLOSING_DECEL * spare) if spare > 0.4 else spare * 3.0))


## The tow, and the sling shot out of it when an attacker pulls out.
func _get_slipstream(opponent_gap_m: float, opponent_lat: float) -> float:
	if opponent_gap_m < (0.0 if pass_plan.is_active() else 3.0) or opponent_gap_m > 30.0:
		return 0.0
	var behind := 1.0 - smoothstep(12.0, 30.0, opponent_gap_m)
	var apart := absf(opponent_lat - vehicle.lateral_offset_m)
	return behind * (1.0 - (smoothstep(2.2, 4.0, apart) if pass_plan.is_active() else smoothstep(1.2, 3.2, apart)))


func _plan_overtake(delta: float, possible_mps: float, opponent_gap_m: float, opponent_lat: float) -> void:
	var at := vehicle.track_progress_m
	var held_up := opponent_gap_m < 11.0 and absf(opponent_lat - vehicle.lateral_offset_m) < 1.75
	pass_plan.observe(delta, at, vehicle.speed_mps, possible_mps, held_up, opponent.track_progress_m, opponent.speed_mps)
	var here := track_query.curvature_at(opponent.track_progress_m)
	var in_corner := absf(here) > 0.02
	var corner := here
	if not in_corner:
		corner = float(track_query.get_max_abs_curvature_ahead(at, 10.0, 130.0)["signed_curvature"])
		var stuck := held_up and opponent_gap_m > 0.0 and vehicle.throttle_input < 0.85 and opponent.throttle_input > 0.9 and opponent.brake_input < 0.05
		_spare_power_s = clampf(_spare_power_s + (delta if stuck else -delta), 0.0, SPARE_POWER_S * 1.5)
		if absf(corner) < OvertakePlan.CORNER_MIN_CURVATURE and _spare_power_s > SPARE_POWER_S:
			# The side that will be the inside of the next bend, however far away it is.
			corner = float(track_query.get_max_abs_curvature_ahead(at, 100.0, STRAIGHT_VIEW_M)["signed_curvature"])
			if absf(corner) < OvertakePlan.CORNER_MIN_CURVATURE:
				corner = OvertakePlan.CORNER_MIN_CURVATURE * (-1.1 if opponent_lat > 0.0 else 1.1)
	else:
		_spare_power_s = 0.0
	var leader_line := track_query.line_lat_at(opponent.track_progress_m, TrackQueryService.Line.GRIP)
	var leader_wide := (leader_line - opponent_lat) * signf(here)
	if pass_plan.decide(delta, true, opponent_gap_m, clampf(_leader_heading_lat(opponent_lat), -_max_lat, _max_lat), corner, in_corner, leader_wide, _max_lat):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, pass_plan.get_event_id(), pass_plan.get_event_key())
	vehicle.attack_side = pass_plan.side


func _start_mistake() -> void:
	_mistake_timer = _rng.randf_range(0.8, 1.3)
	_mistake_cooldown = 12.0
	pressure.release_after_small_mistake()
	_mistake_side = -signf(vehicle.current_curvature) if absf(vehicle.current_curvature) > 0.005 else 1.0
	EventBus.maneuver_triggered.emit(vehicle.slot_index, &"mistake", "MOVE_MISTAKE")


func _physics_process(delta: float) -> void:
	if vehicle == null or driver_profile == null or track_query == null:
		return
	if vehicle.race_frozen:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.0
		vehicle.steer_input = 0.0
		vehicle.handbrake_input = false
		vehicle.target_slip_angle_deg = 0.0
		vehicle.target_slip_rate_deg = 0.0
		vehicle.is_gamble_active = false
		drift_phase = DriftPhase.NONE
		vehicle.drift_phase_name = &"NONE"
		_gutter_weight = 0.0
		_lat_shift = 0.0
		_shift_rate = 0.0
		_path_yaw_rate = 0.0
		vehicle.desired_yaw_rate = 0.0
		return

	var opponent_gap_m := 999.0
	var opponent_lat := 0.0
	var opponent_dark := false
	if opponent != null and is_instance_valid(opponent):
		opponent_gap_m = opponent.track_progress_m - vehicle.track_progress_m
		opponent_lat = opponent.lateral_offset_m
		# Lights off behind us: the mirrors go black and we no longer know where they are.
		opponent_dark = opponent_gap_m < 0.0 and not opponent.headlights_on

	var progress_ratio := clampf(vehicle.track_progress_m / maxf(track_query.total_length_m, 1.0), 0.0, 1.0)
	form.enter_sector(_rng, driver_profile, vehicle.current_sector)
	if form.try_commit(progress_ratio, opponent_gap_m, vehicle.current_sector):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"commit", "MOVE_COMMIT")
	if form.try_all_out(progress_ratio, opponent_gap_m):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"all_out", "MOVE_ALL_OUT")
	var intensity := (1.3 if form.all_out else 1.0) * (1.25 if opponent_dark else 1.0) * lerpf(1.0, 0.85, _rally)
	intensity *= sqrt(PRESSURE_ROAD_M / maxf(track_query.total_length_m, PRESSURE_ROAD_M))
	if absf(opponent_gap_m) < 900.0:
		pressure.update(delta, -opponent_gap_m, driver_profile.composure_under_pressure, rivalry_tension, intensity)
	vehicle.pressure = pressure.level
	var curv_ahead := track_query.get_max_abs_curvature_ahead(vehicle.track_progress_m, 8.0, 90.0)
	var man := evaluator.evaluate(
		delta,
		vehicle,
		driver_profile,
		opponent_gap_m,
		curv_ahead,
		vehicle.current_sector,
		_rng,
		progress_ratio,
		_allow_final_gamble,
		form.committed and pass_plan.advantage_mps > 0.0,
		opponent_dark
	)

	active_maneuver_id = man["maneuver_id"]
	active_maneuver_key = man["label_key"]
	vehicle.headlights_on = bool(man["headlights_on"])
	vehicle.is_gamble_active = (active_maneuver_id == &"final_gamble")

	if bool(man["newly_triggered"]):
		EventBus.maneuver_triggered.emit(vehicle.slot_index, active_maneuver_id, active_maneuver_key)

	var is_drift_driver := (driver_profile.preferred_style == DriverProfile.DrivingStyle.DRIFT)
	var is_grip_driver := (driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP)

	# Plan multi-sample speed & C1-smooth racing line
	var gutter_goal := 1.0 if active_maneuver_id == &"gutter_hook" else 0.0
	# With a rival on the inside there is no drain to drop into: drive the corner that is left.
	# Once given up it stays given up for this corner.
	if gutter_goal == 0.0:
		_gutter_blocked = false
	elif maxf(absf(_lat_shift), absf(live_line.shift_at(vehicle.track_progress_m + 14.0))) > GUTTER_BLOCKED_SHIFT_M and not vehicle.is_gutter_hooked:
		_gutter_blocked = true
	if _gutter_blocked:
		gutter_goal = 0.0
	if vehicle.is_gutter_hooked and not _gutter_blocked and TrackQueryService.hairpin_factor(absf(track_query.curvature_at(vehicle.track_progress_m + 6.0))) > 0.5:
		gutter_goal = 1.0  # never climbs out in the middle of the bend
	_gutter_weight = move_toward(_gutter_weight, gutter_goal, delta * (1.1 if gutter_goal > 0.0 else (3.0 if _gutter_blocked else 1.0)))
	vehicle.hooks_drain = _gutter_weight > 0.5
	# Getting past means braking later than they do.
	var speed_style := active_maneuver_id
	if speed_style == &"" and pass_plan.is_active():
		speed_style = &"late_brake"
	var plan := _get_plan(delta, speed_style, opponent_lat, opponent_gap_m, progress_ratio)

	var target_speed_mps := float(plan["target_speed_mps"])
	var abs_curv_now := absf(vehicle.current_curvature)

	if opponent != null and is_instance_valid(opponent):
		_plan_overtake(delta, target_speed_mps, opponent_gap_m, opponent_lat)
		target_speed_mps = minf(target_speed_mps, _react_to_attack(delta, opponent_gap_m, float(curv_ahead["signed_curvature"]), float(curv_ahead["distance_ahead"])))
	var lamps_ahead := 0.0
	# Too fast for the corner: the nose pushes out, then the speed is gone.
	var wide_goal := 0.0
	if _wide_timer > 0.0:
		wide_goal = _wide_side * (3.4 if _wide_crash else 1.35)
		target_speed_mps *= 1.10 if _wide_timer > 1.3 else 0.72
	elif _mistake_timer > 0.0:
		wide_goal = _mistake_side * 0.9
	_wide_m = move_toward(_wide_m, wide_goal, delta * (2.6 if _wide_timer > 0.0 else 1.4))

	# Study the leader first; the pass comes once the driver commits.
	if opponent != null and is_instance_valid(opponent):
		var follow_mps := _get_follow_speed_cap(opponent_gap_m, opponent_lat)
		if follow_mps < target_speed_mps + 1.0 and opponent_gap_m < 9.0:
			lamps_ahead = opponent.brake_input  # stuck behind them: brake when they do, not when it is too late
		target_speed_mps = minf(target_speed_mps, follow_mps)
		vehicle.slipstream = _get_slipstream(opponent_gap_m, opponent_lat)
		vehicle.following = 1.0 - smoothstep(6.0, 16.0, opponent_gap_m) if opponent_gap_m > 0.0 else 0.0
	else:
		vehicle.slipstream = 0.0
		vehicle.following = 0.0

	# Bounded, believable Minor Execution Loss (NO sinusoidal steering wobble, NO unforced spins)
	_mistake_cooldown = maxf(0.0, _mistake_cooldown - delta)
	if _mistake_timer > 0.0:
		_mistake_timer -= delta
	elif _mistake_cooldown <= 0.0 and (absf(opponent_gap_m) < 16.0 or pressure.level > 0.4) and abs_curv_now > 0.012:
		var nerves := 1.0 - driver_profile.composure_under_pressure
		var mistake_prob := driver_profile.base_mistake_probability * (0.25 + nerves * 1.4) * (0.4 + pressure.level * pressure.level * 3.6) * (0.6 + rivalry_tension * 0.8) * delta
		if _rng.randf() < mistake_prob:
			_start_mistake()

	# The blind attacker reappears right on our bumper: nervous drivers flinch.
	if _opponent_was_dark and not opponent_dark and opponent_gap_m > -14.0 and _mistake_timer <= 0.0:
		if _rng.randf() < 0.10 + (1.0 - driver_profile.composure_under_pressure) * 0.75:
			_start_mistake()
	_opponent_was_dark = opponent_dark

	if _mistake_timer > 0.0:
		target_speed_mps *= lerpf(0.86, 0.78, 1.0 - driver_profile.composure_under_pressure)

	var close_fight := 1.0 - smoothstep(RALLY_GAP_M * 0.7, RALLY_GAP_M, absf(opponent_gap_m))
	_rally = move_toward(_rally, 0.0 if is_grip_driver else close_fight, delta * 1.5)
	_judge_corner(float(curv_ahead["signed_curvature"]))
	_update_live_line(opponent_gap_m, opponent_lat, _shut_the_door(opponent_gap_m))
	_lat_shift = live_line.shift_at(vehicle.track_progress_m)
	_shift_rate = live_line.slope_at(vehicle.track_progress_m) * vehicle.speed_mps
	_max_lat = _room_at[mini(int(vehicle.track_progress_m / LiveLine.STEP_M), _room_at.size() - 1)]

	# --- DRIFT: follow the slide worked out for this bend (DriftPlan)
	var curv_next := track_query.curvature_at(vehicle.track_progress_m + 2.0 + vehicle.speed_mps * 0.42)
	var want_handbrake := false
	var target_slip_deg := 0.0
	var target_slip_rate := 0.0
	var drift_throttle_floor := 0.0
	var plan_at := vehicle.track_progress_m
	var slide_deg := 0.0 if is_grip_driver or vehicle.wall_recovery_s > 0.0 else drift_plan.angle_at(plan_at)
	if drift_phase == DriftPhase.NONE:
		_slide_in_gutter = gutter_goal > 0.0 or _gutter_weight > 0.5  # settled before the bend starts
	if _slide_in_gutter:
		slide_deg = 0.0  # the drain turns the car: nobody slides against a rail
	# The angle belongs to the speed it was practised at: slower, the car only takes what the tires need.
	var on_the_edge := drift_plan.has_edge() and not _slide_in_gutter and vehicle.wall_recovery_s <= 0.0 and vehicle.speed_kmh > 24.0
	_edge_worth = move_toward(_edge_worth, smoothstep(EDGE_WORTH_FROM, EDGE_WORTH_FULL, vehicle.speed_mps / drift_plan.speed_at(plan_at)) if on_the_edge else 0.0, delta * 3.0)
	on_the_edge = _edge_worth > 0.01 and drift_plan.has_edge()   # a new plan may have none
	if on_the_edge:
		target_slip_deg = drift_plan.edge_at(plan_at) * _edge_worth
		target_slip_rate = (drift_plan.edge_at(plan_at + 2.0) - drift_plan.edge_at(plan_at - 2.0)) * 0.25 * vehicle.speed_mps * _edge_worth
	if absf(slide_deg) > SLIDE_WORTH_DEG and vehicle.speed_kmh > 24.0:
		# A sliding car always turns with all the grip it has. Too slow for this bend, that is more than
		# the path needs and it would cut inside: then there is less to throw around.
		var spec := vehicle.vehicle_spec
		var due_at := plan_at + vehicle.speed_mps * (0.45 if drift_plan.change_at(plan_at) * slide_deg > 0.0 else 0.1)
		var due := track_query.line_curvature_at(due_at, _line)
		if drift_phase != DriftPhase.ENTRY and drift_phase != DriftPhase.NONE:
			due += clampf(_wanted_curvature - due, -0.03, 0.03) * SLIDE_FOLLOWS
		var used := -due * signf(slide_deg) * vehicle.speed_mps * vehicle.speed_mps / (spec.get_corner_limit(vehicle.road_slope, true) * TougeVehicle.GRAVITY)
		_slide_worth = lerpf(_slide_worth, smoothstep(0.45, 0.8, used), clampf(delta * 8.0, 0.0, 1.0))
		var share := _slide_worth
		if slide_deg * vehicle.lateral_offset_m > 0.0:
			share *= 1.0 - 0.45 * smoothstep(2.6, 3.8, absf(vehicle.lateral_offset_m))  # tail near the barrier
			share *= lerpf(0.6, 1.0, _get_wall_ease())
		target_slip_deg = slide_deg * share
		if _drift_blocking:
			target_slip_deg += signf(slide_deg) * DRIFT_BLOCK_ANGLE_DEG
		target_slip_rate = drift_plan.change_at(plan_at) * share * vehicle.speed_mps
		var growing := target_slip_rate * slide_deg > 0.0
		if drift_phase == DriftPhase.NONE or (drift_phase == DriftPhase.EXIT and growing):
			drift_phase = DriftPhase.ENTRY
			_drift_entry_timer = 0.0
		if drift_phase == DriftPhase.ENTRY:
			_drift_entry_timer += delta
			# The rear has to let go first. It is let go of again as soon as the tail is on its way.
			want_handbrake = _drift_entry_timer < SET_SLIDING_S and growing and vehicle.speed_mps > target_speed_mps - SLIDE_COST_MPS and absf(vehicle.slip_angle_deg) < absf(slide_deg) * SET_SLIDING_SHARE and absf(target_slip_deg) > 5.0
			if not growing or (absf(vehicle.slip_angle_deg) > absf(target_slip_deg) * 0.6 and _drift_entry_timer > 0.3):
				drift_phase = DriftPhase.SUSTAIN
		else:
			drift_throttle_floor = 0.35
			drift_phase = DriftPhase.EXIT if absf(target_slip_rate) > 8.0 and not growing else DriftPhase.SUSTAIN
	elif drift_phase != DriftPhase.NONE:
		drift_phase = DriftPhase.EXIT if absf(vehicle.slip_angle_deg) > 6.0 else DriftPhase.NONE

	var rallying := not on_the_edge and _rally > 0.3 and drift_phase == DriftPhase.NONE and vehicle.speed_kmh > 45.0 and vehicle.wall_recovery_s <= 0.0
	if rallying:
		# Lean towards the next bend, or towards the lane being taken on a straight.
		var lean := clampf(curv_next / 0.012 + _shift_rate / 3.0, -1.0, 1.0)
		_rally_lean = lerpf(_rally_lean, lean, clampf(delta * 3.0, 0.0, 1.0))
		target_slip_deg = -_rally_lean * RALLY_SLIP_DEG * _rally
		if target_slip_deg * vehicle.lateral_offset_m > 0.0:
			# The tail points at the barrier: less angle the closer it is.
			target_slip_deg *= 1.0 - 0.95 * smoothstep(1.0, 2.1, absf(vehicle.lateral_offset_m))
	else:
		_rally_lean = 0.0
	vehicle.target_slip_angle_deg = target_slip_deg
	vehicle.target_slip_rate_deg = target_slip_rate
	vehicle.drift_phase_name = [&"NONE", &"ENTRY", &"SUSTAIN", &"EXIT"][int(drift_phase)]
	if rallying:
		vehicle.drift_phase_name = &"RALLY"

	# Dynamic style badge
	vehicle.on_four_wheels = drift_plan.four_wheel_at(vehicle.track_progress_m) and abs_curv_now > 0.02 and vehicle.grip_use > 0.9
	if vehicle.on_four_wheels:
		active_style_key = "STYLE_THROTTLE" if driver_profile.throttle_blip else "STYLE_FOUR_WHEEL"
	elif vehicle.is_drifting or drift_phase == DriftPhase.SUSTAIN:
		active_style_key = "STYLE_DRIFT"
	elif rallying:
		active_style_key = "STYLE_RALLY"
	else:
		active_style_key = "STYLE_GRIP"

	# --- STEERING: bend the path of travel onto the line, then add the slip the tires need for it
	var steer := _compute_steer()

	# --- THROTTLE & BRAKE CONTROLLER ---
	var remaining_m := track_query.total_length_m - vehicle.track_progress_m
	if remaining_m < 5.0:
		vehicle.race_frozen = true
		return
	if remaining_m < RUN_OFF_M:
		target_speed_mps = minf(target_speed_mps, sqrt(2.0 * 8.0 * remaining_m))
	last_target_speed_mps = target_speed_mps
	var speed_err := target_speed_mps - vehicle.speed_mps
	# Practised pedals only fit the practised speed: held up by somebody, or beside the line, they drive by eye.
	var edge_alone := (1.0 - smoothstep(0.3, 1.2, absf(_lat_shift))) * (1.0 - smoothstep(0.5, 2.0, float(plan["target_speed_mps"]) - target_speed_mps))
	var throttle := 0.0
	var brake := 0.0
	var by_heart := Vector2.ZERO
	# One foot movement from full brake to full throttle, so the pedals never chatter.
	_brake_feed = lerpf(_brake_feed, float(plan["brake_feed"]) if target_speed_mps >= float(plan["target_speed_mps"]) - 0.01 else lamps_ahead * 0.9, clampf(delta * 14.0, 0.0, 1.0))
	var brake_feed := _brake_feed * (1.0 - smoothstep(0.6, 2.2, speed_err))  # not there yet: stay on the throttle
	var pedal := 0.42 * (1.0 - smoothstep(0.0, 0.2, brake_feed)) - brake_feed + speed_err * 0.26
	if on_the_edge:
		by_heart = _drive_by_heart()
		pedal = lerpf(pedal, minf(by_heart.y, pedal + 0.6 if speed_err < 0.0 else 1.0), _edge_worth * edge_alone)
		steer = lerpf(steer, by_heart.x, _edge_worth * edge_alone)
	if pedal >= 0.0:
		throttle = minf(pedal, 1.0)
	else:
		brake = minf(-pedal, 1.0)
		throttle = drift_throttle_floor if (drift_phase == DriftPhase.SUSTAIN and speed_err > -2.5) else 0.0

	if _use_ff_handbrake(delta, abs_curv_now):
		want_handbrake = _handbrake_s > 0.0
		brake = minf(brake, 0.2)
		throttle = 0.0 if want_handbrake else maxf(throttle, 0.75)
	else:
		steer = _save_slide(delta, steer)
	if _handbrake_s > 0.0 or _pull_straight_s > 0.0:
		pass
	elif vehicle.front_slide > UNDERSTEER_FELT:
		# The nose has let go: only losing speed brings it back.
		throttle = 0.0
		brake = clampf(brake, 0.10, 0.35)
	elif vehicle.rear_slide > 0.12 and is_grip_driver:
		if vehicle.vehicle_spec.drivetrain == VehicleSpec.Drivetrain.FF:
			throttle = maxf(throttle, 0.7)  # power on the front wheels pulls the tail back in line
			brake = minf(brake, 0.15)
		else:
			throttle = minf(throttle, 0.2)  # not drifting: lift until the tail is back in line

	if not on_the_edge and absf(target_slip_deg) > 6.0 and absf(vehicle.slip_angle_deg) > 5.0 and brake < 0.05 and vehicle.vehicle_spec.front_torque_ratio < 0.5:
		# Sideways, the right foot balances the car; too fast for the line, it only gives less.
		throttle = _get_slide_throttle() * clampf(1.0 + speed_err * 0.08, 0.6, 1.1)
		vehicle.drive_room = maxf(vehicle.drive_room, throttle)
	if on_the_edge:
		# On the edge the angle tells how much power the car takes, not the grip that is left.
		var extra := (vehicle.slip_angle_deg - target_slip_deg) * (signf(target_slip_deg) if absf(target_slip_deg) > 1.0 else signf(vehicle.slip_angle_deg))
		vehicle.drive_room = maxf(vehicle.drive_room, 1.0 - smoothstep(0.0, EDGE_LOOSE_DEG, extra))
	# Out of a bend a good driver feeds in only the power the tires have left over from cornering.
	throttle = minf(throttle, maxf(vehicle.drive_room, 0.4 if _pull_straight_s > 0.0 else 0.15))

	# Being carried towards the barrier: lift, and the car tucks back in.
	# (Not towards the inside of a slide: there, lifting only gives the tail more grip to cut in with.)
	if absf(vehicle.slip_angle_deg) < 9.0 or vehicle.slip_angle_deg * vehicle.lateral_offset_m > 0.0:
		throttle = minf(throttle, lerpf(0.1, 1.0, _get_wall_ease()))

	# Wide of the line with nothing left in the tires: more power only pushes the car further out.
	if drift_phase == DriftPhase.NONE and absf(vehicle.current_curvature) > 0.012:
		var washed := (_planned_lat(vehicle.track_progress_m) + _lat_shift - vehicle.lateral_offset_m) * signf(vehicle.current_curvature)
		throttle *= 1.0 - smoothstep(WASHED_FROM_M, WASHED_FULL_M, washed) * smoothstep(0.85, 0.97, vehicle.grip_use)

	if vehicle.wall_recovery_s > 0.0:
		throttle = minf(throttle, lerpf(0.25, 1.0, vehicle.vehicle_spec.knock_resistance))

	# The tail is going somewhere nobody sent it, after a knock or on the brakes: off the brakes first,
	# the rear tires need their weight and their grip back.
	var loose := absf(vehicle.slip_angle_deg) - absf(target_slip_deg)
	if loose > LOOSE_TAIL_DEG and vehicle.speed_mps > 5.0 and not want_handbrake:
		brake *= 1.0 - 0.85 * smoothstep(LOOSE_TAIL_DEG, LOOSE_TAIL_DEG * 2.0, loose)

	_backing_s = maxf(0.0, _backing_s - delta)
	if vehicle.speed_mps < 2.2 or _backing_s > 0.0:
		_stuck_timer += delta
		if _stuck_timer > 0.8 and _backing_s <= 0.0 and vehicle.heading_error_deg > ACROSS_DEG:
			_backing_s = BACKING_S
			_stuck_timer = -1.0
		if _stuck_timer > 1.5 or _backing_s > 0.0 or vehicle.heading_error_deg > ACROSS_DEG:
			var road: Vector3 = track_query.sample_at(vehicle.track_progress_m)["tangent"]
			var towards_road := signf(road.dot(vehicle.global_transform.basis.x))
			throttle = 1.0
			brake = 0.0
			want_handbrake = false
			steer = towards_road * (-1.0 if _backing_s > 0.0 else 1.0) if vehicle.heading_error_deg > 15.0 else clampf(-vehicle.lateral_offset_m * 0.20, -0.5, 0.5)
	else:
		_stuck_timer = 0.0
	vehicle.reversing = _backing_s > 0.0

	if on_the_edge and TRUST > 0.0:
		# Everything above keeps a gripping car from sliding. Here the slide is the point: the foot does what it practised.
		var trust := _edge_worth * edge_alone * TRUST
		throttle = lerpf(throttle, clampf(by_heart.y, 0.0, 1.0), trust)
		brake = lerpf(brake, clampf(-by_heart.y, 0.0, 1.0), trust)

	# Hands move faster in corners than on the straights
	var steer_rate := lerpf(1.6, 5.5, clampf(maxf(abs_curv_now, absf(float(plan["line_curvature"]))) / 0.03, 0.0, 1.0))
	if drift_phase != DriftPhase.NONE or on_the_edge:
		steer_rate = 6.5
	var filtered_steer := lerpf(vehicle.steer_input, steer, clampf(delta * (20.0 if drift_phase != DriftPhase.NONE or on_the_edge else 12.0), 0.0, 1.0))
	vehicle.steer_input = clampf(filtered_steer, vehicle.steer_input - steer_rate * delta, vehicle.steer_input + steer_rate * delta)
	vehicle.throttle_input = lerpf(vehicle.throttle_input, throttle, clampf(delta * 10.0, 0.0, 1.0))
	vehicle.brake_input = lerpf(vehicle.brake_input, brake, clampf(delta * 12.0, 0.0, 1.0))
	vehicle.handbrake_input = want_handbrake


## The speed plan looks 130 m ahead, which is by far the dearest thing a driver does, and the road
## ahead hardly changes in a few hundredths of a second: worked out anew every few ticks, and
## followed along its own braking curve in between.
func _get_plan(delta: float, speed_style: StringName, opponent_lat: float, opponent_gap_m: float, progress_ratio: float) -> Dictionary:
	_plan_age += 1
	if _plan.is_empty() or _plan_age >= PLAN_EVERY_TICKS or speed_style != _plan_style:
		_plan_age = vehicle.slot_index % 2 * 2 if _plan.is_empty() else 0  # the two drivers take turns
		_plan_style = speed_style
		_plan = RacingLinePlanner.compute_target_state(
			track_query,
			vehicle.track_progress_m,
			vehicle.speed_mps,
			driver_profile,
			vehicle.vehicle_spec,
			speed_style,
			opponent_lat,
			opponent_gap_m,
			vehicle.tires,
			_gutter_weight,
			live_line,
			_get_effort(opponent_gap_m, progress_ratio),
			_line,
			_drain_line,
			_feel,
			_get_early_m(opponent_gap_m, opponent_lat),
			null if _slide_in_gutter else drift_plan
		)
	else:
		_plan["target_speed_mps"] = float(_plan["target_speed_mps"]) + float(_plan["planned_accel"]) * delta
	return _plan


## How much of what they can do the driver uses. Pressure and a pass eat into what is held back; nothing
## makes a car faster than its driver at full effort.
func _get_effort(opponent_gap_m: float, progress_ratio: float) -> float:
	var effort := form.get_pace_multiplier(opponent_gap_m, progress_ratio)
	var extra := pressure.get_pace_bonus()
	if pass_plan.is_active() and opponent_gap_m < 10.0:
		extra += PASS_EFFORT
	return maxf(effort, minf(effort + extra, RaceForm.ALL_OUT_EFFORT + form.match_form))


## Right behind somebody and not trying to pass: they will brake at their point, so ours has to come
## a car length sooner. Going for a pass, or with a lane of our own, the braking point is our own.
func _get_early_m(opponent_gap_m: float, opponent_lat: float) -> float:
	if opponent_gap_m < 0.0 or pass_plan.is_active() or absf(vehicle.lateral_offset_m - opponent_lat) > CLEAR_LATERAL_M:
		return 0.0
	return CAR_LENGTH_M * (1.0 - smoothstep(9.0, 15.0, opponent_gap_m))


## Half the width of road a car takes at this slide angle.
static func _get_reach(slip_deg: float) -> float:
	var slip := deg_to_rad(absf(slip_deg))
	return TougeVehicle.BODY_HALF_WIDTH * cos(slip) + TougeVehicle.BODY_HALF_LENGTH * sin(slip)


## 1 = plenty of room, 0 = the car's corner is about to touch the barrier it is moving towards.
func _get_wall_ease() -> float:
	var sample := track_query.sample_at(vehicle.track_progress_m)
	var road_right := (sample["right"] as Vector3)
	var outward := vehicle.linear_velocity.dot(road_right) * signf(vehicle.lateral_offset_m)
	if outward <= 0.0:
		return 1.0
	var reach := _get_reach(vehicle.slip_angle_deg)
	var spare := float(sample["width"]) * 0.5 - absf(vehicle.lateral_offset_m) - outward * WALL_FORESIGHT_S - reach
	# Alone on their own practised line they know it fits; on worn tires the car drifts wide of it.
	var wide := (vehicle.lateral_offset_m - _planned_lat(vehicle.track_progress_m)) * signf(vehicle.lateral_offset_m)
	var disturbed := maxf(maxf(smoothstep(0.0, 0.8, absf(_lat_shift)), _rally), smoothstep(0.25, 0.55, wide))
	return lerpf(1.0, smoothstep(0.0, WALL_EASE_M, spare), disturbed)


## Returns true while the trick is on, from the pull on the handbrake to the car being straight.
func _use_ff_handbrake(delta: float, abs_curvature: float) -> bool:
	_handbrake_rest_s = maxf(0.0, _handbrake_rest_s - delta)
	if _handbrake_s > 0.0:
		_handbrake_s -= delta
		if _handbrake_s <= 0.0 or absf(vehicle.slip_angle_deg) > 10.0:
			_handbrake_s = 0.0
			_pull_straight_s = FF_PULL_S
		return true
	if _pull_straight_s > 0.0:
		_pull_straight_s -= delta
		return true
	if vehicle.vehicle_spec.drivetrain != VehicleSpec.Drivetrain.FF or _handbrake_rest_s > 0.0 or _wide_timer > 0.0:
		return false
	if vehicle.road_slope > FF_HANDBRAKE_MAX_SLOPE or vehicle.front_slide < UNDERSTEER_FELT or abs_curvature < 0.02 or vehicle.speed_kmh < 30.0:
		return false
	_handbrake_s = FF_HANDBRAKE_S
	_handbrake_rest_s = FF_HANDBRAKE_REST_S
	EventBus.maneuver_triggered.emit(vehicle.slot_index, &"handbrake_turn", "MOVE_HANDBRAKE_TURN")
	return true


## Understeer: turning the wheel further only makes a sliding front slide more, so unwind it.
func _save_slide(delta: float, steer: float) -> float:
	_understeer_rest_s = maxf(0.0, _understeer_rest_s - delta)
	# Opened at once, wound back on slowly: snapping it back would only start the next slide.
	_unwind = move_toward(_unwind, smoothstep(UNDERSTEER_FELT, 1.0, vehicle.front_slide), delta * (3.0 if vehicle.front_slide > UNDERSTEER_FELT else 0.8))
	steer *= lerpf(1.0, 0.72, _unwind)
	if vehicle.front_slide < UNDERSTEER_FELT:
		_understeer_s = 0.0
		return steer
	_understeer_s += delta
	if _understeer_s > 0.35 and _understeer_rest_s <= 0.0 and _wide_timer <= 0.0:
		_understeer_rest_s = 10.0
		pressure.release_after_small_mistake()
		EventBus.maneuver_triggered.emit(vehicle.slot_index, &"understeer", "MOVE_UNDERSTEER")
	return steer


## Path tracking: the line's own curvature, plus corrections for being beside it or pointing across
## it. (Aiming at a point ahead cuts every hairpin into the inside barrier.)
func _compute_steer() -> float:
	var speed := maxf(vehicle.speed_mps, 3.0)
	var fwd := -vehicle.global_transform.basis.z
	var right := vehicle.global_transform.basis.x

	var at := vehicle.track_progress_m + speed * STEER_PREVIEW_S
	var ref := _line_point(at)
	var ahead := _line_point(at + 2.0) - _line_point(at - 2.0)
	var beyond := _line_point(at + 5.0) - _line_point(at + 1.0)
	var behind := _line_point(at - 1.0) - _line_point(at - 5.0)
	var tangent := Vector2(ahead.x, ahead.z).normalized()
	var line_curvature := Vector2(behind.x, behind.z).angle_to(Vector2(beyond.x, beyond.z)) / 6.0
	var travel := Vector2(vehicle.linear_velocity.x, vehicle.linear_velocity.z)
	if travel.length() < 3.0:
		travel = Vector2(fwd.x, fwd.z)
	travel = travel.normalized()
	var predicted := vehicle.global_position + vehicle.linear_velocity * STEER_PREVIEW_S
	var side_error := tangent.cross(Vector2(ref.x - predicted.x, ref.z - predicted.z))  # + = line is to the right
	# In a hairpin, be careful on the inside: ease towards a line that is still further in, and open
	# the steering early when already inside it. Both barriers are close.
	var hairpin := TrackQueryService.hairpin_factor(absf(line_curvature))
	side_error *= lerpf(1.0, lerpf(0.5, 0.8, _gutter_weight) if side_error * line_curvature > 0.0 else 1.6, hairpin)
	# Compare with where we will be pointing at the preview point, not where we point now
	var angle_error := wrapf(travel.angle_to(tangent) - _path_yaw_rate * STEER_PREVIEW_S, -PI, PI)
	# Gentle corrections at speed: the car needs time to answer the wheel, and rushing it wags the tail.
	var settle_m := maxf(speed * lerpf(0.44 if driver_profile.preferred_style == DriverProfile.DrivingStyle.GRIP else 0.38, SETTLE_FAST_S, smoothstep(15.0, 27.0, speed) * (1.0 - _gutter_weight)), 4.5)
	settle_m *= lerpf(1.0, SLIDE_SETTLE, smoothstep(5.0, 10.0, absf(vehicle.slip_angle_deg)))
	var curvature := line_curvature + clampf(side_error, -2.5, 2.5) / (settle_m * settle_m) + 2.0 * angle_error / settle_m
	curvature = clampf(curvature, -0.16, 0.16)
	_wanted_curvature = curvature
	vehicle.desired_yaw_rate = speed * curvature
	_path_yaw_rate = vehicle.desired_yaw_rate

	# The tires turn the car, so think in axles. The nose has to follow the path (and hold the angle of
	# a slide); what the rear is doing right now is felt, the front supplies the difference. When the
	# tail steps out that difference points the other way: opposite lock, without a rule for it.
	var spec := vehicle.vehicle_spec
	var to_front := spec.wheelbase_m * (1.0 - spec.front_weight)
	var to_rear := spec.wheelbase_m * spec.front_weight
	var yaw_right := -vehicle.angular_velocity.dot(vehicle.global_transform.basis.y)
	var v_right := vehicle.linear_velocity.dot(right)
	var v_fwd := maxf(vehicle.linear_velocity.dot(fwd), 3.0)
	var body_slip := atan2(v_right, v_fwd)
	# Gripping, the nose asks for the path. Sliding, it goes along with the path the car really takes:
	# there the right foot decides how much of it turns (_get_slide_throttle).
	var turn := curvature * speed
	var spin_up := 0.0
	var slide := smoothstep(1.0, 6.0, absf(vehicle.target_slip_angle_deg))
	# A slide ends in cornering, not in driving straight: the tires still need some angle to hold the
	# bend with. Catching the tail further than that would throw the car to the outside.
	var hold_deg := vehicle.target_slip_angle_deg
	var hold_rate := vehicle.target_slip_rate_deg
	var gripping := -rad_to_deg(SimcadeTireModel.PEAK_SLIP_RAD * SimcadeTireModel.get_slip_for(clampf(curvature * speed * speed / (spec.get_corner_limit(vehicle.road_slope, false) * TougeVehicle.GRAVITY), -SURE_SHARE, SURE_SHARE)) - to_rear * curvature)
	slide = maxf(slide, _edge_worth)
	if _edge_worth > 0.01:
		hold_deg += gripping * (1.0 - _edge_worth)
	elif hold_deg * gripping >= 0.0 and absf(gripping) > absf(hold_deg):
		hold_deg = gripping
		hold_rate = 0.0
	var off := clampf(body_slip - lerpf(clampf(body_slip, -NATURAL_SLIP_RAD, NATURAL_SLIP_RAD), deg_to_rad(hold_deg), slide), -MOST_OFF_RAD, MOST_OFF_RAD)
	var sideways := smoothstep(6.0, 11.0, absf(vehicle.slip_angle_deg)) * slide * (1.0 - _edge_worth)
	turn = lerpf(turn, vehicle.side_accel / speed, sideways) - deg_to_rad(hold_rate) * slide
	spin_up = off * SLIP_SPRING + (turn - yaw_right) * YAW_DAMPING
	var inertia := spec.mass_kg * TougeVehicle.YAW_INERTIA_PER_KG
	var front_n := (vehicle.rear_side_n * to_rear + inertia * spin_up) / to_front
	var share := front_n / vehicle.front_grip_n
	var sure := FOUR_WHEEL_SURE if drift_plan.four_wheel_at(vehicle.track_progress_m) else SURE_SHARE
	var slip_needed := SimcadeTireModel.get_slip_for(clampf(share, -sure, sure))
	# Asking for more than the front has: who knows the car stops there, who does not keeps winding
	# on lock, and the tires let go. That is understeer.
	slip_needed += signf(share) * minf(maxf(absf(share) - sure, 0.0) * 2.0, lerpf(1.2, 0.1, driver_profile.car_feel))
	# The rest of the slide is the right foot's: see _get_slide_throttle().
	_side_wanted_n = spec.mass_kg * (curvature * speed * speed - vehicle.rail_accel) - cos(body_slip) * inertia * spin_up / to_front

	# Direction the front axle travels in, plus that slip
	var front_dir := atan2(v_right + yaw_right * to_front, v_fwd)
	return clampf((front_dir + slip_needed * SimcadeTireModel.PEAK_SLIP_RAD) / deg_to_rad(TougeVehicle.MAX_STEER_DEG), -1.0, 1.0)


## A drift on a road they know. The tail stays where it is and slips; it is the nose that grabs for the inside.
## So the hands only take care of where the front axle goes: opposite lock comes out by itself, whatever the
## tail does. How far the car hangs out is the right foot's business.
func _drive_by_heart() -> Vector2:
	var spec := vehicle.vehicle_spec
	var at := vehicle.track_progress_m
	var basis := vehicle.global_transform.basis
	var fwd := -basis.z
	var tangent: Vector3 = track_query.sample_at(at)["tangent"]
	var heading := Vector2(tangent.x, tangent.z).angle_to(Vector2(fwd.x, fwd.z))
	var yaw_right := -vehicle.angular_velocity.dot(basis.y)
	var to_front := spec.wheelbase_m * (1.0 - spec.front_weight)
	var speed := vehicle.speed_mps
	var angle := deg_to_rad(vehicle.slip_angle_deg)
	var known_speed := drift_plan._read(at, DriftPlan.Field.SPEED)
	var known_angle := drift_plan._read(at, DriftPlan.Field.ANGLE)
	var known_heading := drift_plan._read(at, DriftPlan.Field.HEADING)

	# The front axle: how far beside its line, and drifting away from it how fast?
	var eyes := to_front + EYES_AHEAD_M
	var beside := vehicle.lateral_offset_m - _lat_shift + eyes * sin(heading) - drift_plan._read(at, DriftPlan.Field.PLACE) - eyes * sin(known_heading)
	var bend := track_query.curvature_at(at)
	var leaving := speed * sin(heading + angle) + eyes * yaw_right - speed * sin(known_heading + known_angle) - eyes * drift_plan._read(at, DriftPlan.Field.YAW)
	leaving -= eyes * bend * (speed - known_speed)
	var pull := -clampf(beside, -1.5, 1.5) * NOSE_PLACE - leaving * NOSE_TURN
	pull += (speed * speed - known_speed * known_speed) * bend   # faster or slower than practised, the bend asks for more or less
	var most := SimcadeTireModel.PEAK_SLIP_RAD * FRONT_MOST
	var wanted := drift_plan._read(at + speed * PEDAL_LAG_S, DriftPlan.Field.FRONT_SLIP) + pull / NOSE_BITE
	var slip := clampf(wanted, -most, most)
	var front_travel := atan2(vehicle.linear_velocity.dot(basis.x) + yaw_right * to_front, maxf(vehicle.linear_velocity.dot(fwd), 3.0))

	if not drift_plan.hands.is_empty():
		# How the car is off, and what hands and feet do about it together.
		var off := PackedFloat32Array([
			clampf(speed - known_speed, -OFF_SPEED, OFF_SPEED), angle - known_angle, yaw_right - drift_plan._read(at, DriftPlan.Field.YAW),
			clampf(vehicle.lateral_offset_m - _lat_shift - drift_plan._read(at, DriftPlan.Field.PLACE), -OFF_PLACE_M, OFF_PLACE_M), heading - known_heading,
			vehicle.steer_input * deg_to_rad(TougeVehicle.MAX_STEER_DEG) - drift_plan.read_hands(at, 0),
			vehicle.throttle_input - vehicle.brake_input - drift_plan.read_hands(at, 1),
		])
		var wheel := drift_plan.read_hands(at + speed * HANDS_LAG_S, 0)
		var foot := drift_plan.read_hands(at + speed * FEET_LAG_S, 1)
		for i in range(7):
			wheel -= drift_plan.read_hands(at, 2 + i) * off[i]
			foot -= drift_plan.read_hands(at, 9 + i) * off[i]
		wheel = clampf(wheel, front_travel - most, front_travel + most)
		return Vector2(clampf(wheel / deg_to_rad(TougeVehicle.MAX_STEER_DEG), -1.0, 1.0), clampf(foot, -1.0, 1.0))

	var pedal := drift_plan._read(at + speed * PEDAL_LAG_S, DriftPlan.Field.PEDAL) + (known_speed - speed) * (FOOT_SPEED if speed < known_speed else FOOT_TOO_FAST)
	# The right foot holds the angle. Tail further out than practised, or on its way there: less gas, or less brake, so the
	# rear tires get their sideways grip back. Not far enough: more gas.
	var tail := signf(angle) if absf(angle) > absf(known_angle) else signf(known_angle)
	# A tail that is late but already swinging too fast is not late: what it swings with counts in full.
	var too_far := maxf((angle - known_angle) * tail, -MISSING_COUNTS) - (yaw_right - drift_plan._read(at, DriftPlan.Field.YAW)) * tail * FOOT_AHEAD_S
	if pedal > 0.0:
		pedal = clampf(pedal - too_far * (FOOT_CATCH if too_far > 0.0 else FOOT_ANGLE), 0.0, 1.0)
	else:
		pedal = minf(pedal + maxf(too_far, 0.0) * BRAKE_CATCH, 0.0)
	# The nose cannot grab what it takes. Pushing on is understeer; lifting puts the weight on the nose, the tail comes
	# round and the slide scrubs the speed off.
	pedal -= minf(maxf(absf(wanted) - most, 0.0) / SimcadeTireModel.PEAK_SLIP_RAD * FOOT_LIFT, 1.3) * smoothstep(-0.8, 0.4, speed - known_speed)
	return Vector2(clampf((front_travel + slip) / deg_to_rad(TougeVehicle.MAX_STEER_DEG), -1.0, 1.0), clampf(pedal, -1.0, 1.0))


## A slide is held with the right foot: a sliding rear always holds as much as it can, the throttle
## only decides which way that force points. More power: less of it holds the tail and turns the car,
## more of it drives. The front has to balance the tail, so both axles turn the car less together.
## Solved for the pedal that leaves just the cornering this path needs.
func _get_slide_throttle() -> float:
	var spec := vehicle.vehicle_spec
	var inside := signf(vehicle.rear_side_n)
	var slip := absf(deg_to_rad(vehicle.slip_angle_deg))
	var holds := vehicle.rear_grip_n * SimcadeTireModel.KINETIC
	var by_tail := cos(slip) / (1.0 - spec.front_weight)
	var by_power := sin(slip)
	var most := sqrt(by_tail * by_tail + by_power * by_power)
	var share := clampf(_side_wanted_n * inside / (holds * most), 0.0, 1.0)
	var direction := minf(atan2(by_power, by_tail) + acos(share), 1.2)
	return clampf(vehicle.rear_grip_n * sin(direction) / maxf(vehicle.full_drive_n, 1.0), 0.0, 1.0)


func _line_point(dist_m: float) -> Vector3:
	var held := _planned_lat(dist_m) + live_line.shift_at(dist_m)
	if _wide_m != 0.0:
		held += _wide_m
		if not _wide_crash:
			var road_edge := float(track_query.sample_at(dist_m)["width"]) * 0.5 - 1.5
			held = clampf(held, -road_edge, road_edge)
	return track_query.point_at(dist_m, held)


func _planned_lat(dist_m: float) -> float:
	var lat := track_query.line_lat_at(dist_m, _line)
	if _gutter_weight > 0.0:
		lat = lerpf(lat, track_query.line_lat_at(dist_m, _drain_line), _gutter_weight)
	return lat
