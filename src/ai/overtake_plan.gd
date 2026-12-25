class_name OvertakePlan
extends RefCounted

## How a chaser gets past, decided the way a driver would:
## - The leader's speed decides whether to try at all: compare what they did at this very spot.
## - Leader covering the inside: go round the outside and carry the fight to the next corner,
##   where that outside becomes the inside.
## - Leader on the outside: put the car on the inside, so they have to brake.
## - Leader brakes too late and washes wide: switch back from the outside to the inside.

enum Phase { NONE, OUTSIDE, INSIDE, SWITCHBACK }

const ALONGSIDE_M: float = 6.0
const START_GAP_M: float = 14.0
const LOST_GAP_M: float = 20.0
const PASSED_GAP_M: float = -5.5
const FASTER_MPS: float = 0.5             # this much quicker at the same spot: worth a try
const SLOWER_MPS: float = -0.6            # the leader is quicker after all: back in line
const COVERS_INSIDE_M: float = 0.3
const CAR_ROOM_M: float = 1.75            # a lane narrower than this has no room for a car
const DOOR_SHUT_S: float = 0.3            # shut for this long: try the other side
const BESIDE_M: float = 4.6              # closer than this the nose is past their tail: no crossing over
const COMMIT_S: float = 2.4               # a chosen side gets this long to work
const COMMIT_GRIP_S: float = 5.0          # a planted car cannot dart about: choose once, stick to it
const WASHED_WIDE_M: float = 0.7
const CORNER_MIN_CURVATURE: float = 0.012
const TRACE_STEP_M: float = 4.0
const TRACE_SMOOTHING_S: float = 1.6

var phase: Phase = Phase.NONE
var commit_s: float = COMMIT_S
var side: float = 0.0                     # which side of the leader we are taking (+ = right)
var advantage_mps: float = 0.0            # smoothed: how much faster we are at the same spot

var _leader_trace: Dictionary = {}        # road position (steps) -> speed the leader had there
var _rest_s: float = 0.0
var _shut_s: float = 0.0
var _on_side_s: float = 0.0


func reset() -> void:
	phase = Phase.NONE
	side = 0.0
	advantage_mps = 0.0
	_leader_trace.clear()
	_rest_s = 0.0
	_shut_s = 0.0


func is_active() -> bool:
	return phase != Phase.NONE


## Every tick: remember the leader's pace and compare ours with it.
## possible_mps is what we could do here with a free road.
func observe(delta: float, my_progress_m: float, my_speed_mps: float, possible_mps: float, held_up: bool, leader_progress_m: float, leader_speed_mps: float) -> void:
	if leader_progress_m <= my_progress_m:
		_leader_trace.clear()
		return
	_leader_trace[int(leader_progress_m / TRACE_STEP_M)] = leader_speed_mps
	var here := int(my_progress_m / TRACE_STEP_M)
	if not _leader_trace.has(here):
		return
	var mine := my_speed_mps
	if held_up:
		# Stuck behind them our own speed says nothing: judge by what the corner would allow.
		mine = clampf(possible_mps, my_speed_mps, my_speed_mps + 2.5)
	var ahead_by := clampf(mine - float(_leader_trace[here]), -6.0, 6.0)
	advantage_mps = lerpf(advantage_mps, ahead_by, clampf(delta / TRACE_SMOOTHING_S, 0.0, 1.0))
	_leader_trace.erase(here - 2)


## Returns true when a new move starts. leader_wide_m: how far the leader is outside their line.
## lane_limit_m: how far from the middle of the road a car can be.
func decide(delta: float, allowed: bool, gap_m: float, leader_lat: float, corner_curvature: float, in_corner: bool, leader_wide_m: float, lane_limit_m: float = 3.0) -> bool:
	_rest_s = maxf(0.0, _rest_s - delta)
	_on_side_s += delta
	if phase != Phase.NONE:
		var given_up := gap_m > ALONGSIDE_M and advantage_mps < SLOWER_MPS
		if gap_m > LOST_GAP_M or gap_m < PASSED_GAP_M or given_up:
			phase = Phase.NONE
			side = 0.0
			_rest_s = 1.5
			return false

	var inside := signf(corner_curvature) if absf(corner_curvature) > CORNER_MIN_CURVATURE else 0.0
	if phase != Phase.NONE and gap_m > BESIDE_M:
		# Not alongside yet and the leader sits where we want to go: take the side they left open.
		_shut_s = _shut_s + delta if lane_limit_m - leader_lat * side < CAR_ROOM_M else 0.0
		if _shut_s > DOOR_SHUT_S and _on_side_s > commit_s and lane_limit_m + leader_lat * side > CAR_ROOM_M:
			_shut_s = 0.0
			_on_side_s = 0.0
			side = -side
			phase = Phase.INSIDE if side == inside else Phase.OUTSIDE
			return true
	match phase:
		Phase.NONE:
			if not allowed or _rest_s > 0.0 or gap_m < 2.0 or gap_m > START_GAP_M or advantage_mps < FASTER_MPS:
				return false
			if in_corner or inside == 0.0:
				return false  # moves are set up on the way to a corner
			_shut_s = 0.0
			_on_side_s = 0.0
			if leader_lat * inside > COVERS_INSIDE_M or lane_limit_m - leader_lat * inside < CAR_ROOM_M:
				phase = Phase.OUTSIDE
				side = -inside
			else:
				phase = Phase.INSIDE
				side = inside
			return true
		Phase.OUTSIDE:
			if in_corner and leader_wide_m > WASHED_WIDE_M and gap_m > BESIDE_M and side == -inside and lane_limit_m - leader_lat * inside > CAR_ROOM_M + 0.4:
				_on_side_s = 0.0
				phase = Phase.SWITCHBACK
				side = inside
				return true
			if not in_corner and inside != 0.0 and side == inside and gap_m < ALONGSIDE_M:
				phase = Phase.INSIDE  # the outside of the last corner is the inside of this one
				return true
	return false



func get_event_id() -> StringName:
	return [&"", &"outside_pass", &"inside_pass", &"switchback"][int(phase)]


func get_event_key() -> String:
	return ["", "MOVE_OUTSIDE_PASS", "MOVE_INSIDE_PASS", "MOVE_SWITCHBACK"][int(phase)]
