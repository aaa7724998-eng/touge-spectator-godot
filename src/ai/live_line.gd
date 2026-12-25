class_name LiveLine
extends RefCounted

## The line driven when the road is not free: worked out on the spot, several times a second, inside
## whatever room the other car leaves.
##
## Kept as a detour from the driver's own practised line: control points every STEP_M of a cubic
## B-spline, so the path never has a kink. Each solve finds the detour with the gentlest bends that
## respects the room, starting from where the car already is; only the part ahead can change.
## Its real curvature tells the driver how fast every metre can be taken, and so where to brake.

const STEP_M: float = 4.0
const COUNT: int = 28                      # control points ahead: 112 m
const FIRM_AHEAD: float = 0.01              # well ahead the room is respected to the centimetre
const PASSES: int = 4
const STAY_PUT: float = 2.0                # how much a driver sticks to what they had in mind
const NOTHING: float = 0.01

var _points: PackedFloat32Array = []       # detour in metres (+ = right), whole road
var _active: bool = false
var _blend: float = 0.0
# Working memory of the solver, kept to avoid garbage.
var _x: PackedFloat32Array = []
var _d: PackedFloat32Array = []
var _e: PackedFloat32Array = []
var _f: PackedFloat32Array = []
var _push: PackedFloat32Array = []


func setup(road_length_m: float) -> void:
	_points.resize(int(road_length_m / STEP_M) + COUNT + 8)
	_x.resize(COUNT)
	_d.resize(COUNT)
	_e.resize(COUNT)
	_f.resize(COUNT)
	_push.resize(COUNT)
	reset()


func reset() -> void:
	_points.fill(0.0)
	_active = false
	_blend = 0.0


func is_active() -> bool:
	return _active


## First control point a new solve may move.
static func get_first(progress_m: float) -> int:
	return int(progress_m / STEP_M) + 2


func shift_at(at_m: float) -> float:
	return sample(at_m).x


## What the detour adds to the curvature of the line (+ = right).
func bend_at(at_m: float) -> float:
	return sample(at_m).y


## Sideways metres per metre of road.
func slope_at(at_m: float) -> float:
	return (sample(at_m + 1.0).x - sample(at_m - 1.0).x) * 0.5


## x: metres beside the own line, y: curvature added to it.
func sample(at_m: float) -> Vector2:
	var i := int(at_m / STEP_M)
	if not _active or i < 1 or i + 2 >= _points.size():
		return Vector2.ZERO
	var t := at_m / STEP_M - i
	var u := 1.0 - t
	var a := _points[i - 1]
	var b := _points[i]
	var c := _points[i + 1]
	var d := _points[i + 2]
	var turn_in := a - 2.0 * b + c
	var turn_out := b - 2.0 * c + d
	# A cubic B-spline: the chord between b and c, plus what its two bends add.
	return Vector2(
		b * u + c * t + (u * u * u * turn_in + t * t * t * turn_out) / 6.0,
		(turn_in * u + turn_out * t) / (STEP_M * STEP_M)
	)


## low/high: how far left and right of the own line each control point from get_first() on may be.
## edges: the same for the barriers alone, as (left, right): they are known long before, so they
## count at once, while there is no obeying the other car instantly.
## bends: curvature of the own line there. settle_m: how much road a lane change takes: at
## speed it has to be long, or it costs all the grip there is.
func solve(first: int, low: PackedFloat32Array, high: PackedFloat32Array, edges: PackedVector2Array, bends: PackedFloat32Array, settle_m: float) -> void:
	var squeezed := 0.0
	var moved := 0.0
	for i in range(COUNT):
		squeezed = maxf(squeezed, maxf(low[i], -high[i]))
		moved = maxf(moved, absf(_points[first + i]))
	if squeezed <= 0.0 and moved < NOTHING and absf(_points[first - 1]) < NOTHING and absf(_points[first - 2]) < NOTHING:
		for i in range(first - 2, first + COUNT):
			_points[i] = 0.0
		_active = false
		_blend = 0.0
		return
	_active = true
	# With a free road the practised line is the best there is; the less of it is left, the more the
	# driver has to find the smoothest way through what remains.
	_blend = lerpf(_blend, smoothstep(0.1, 1.2, squeezed), 0.25)

	var stiff := 1.0 / pow(STEP_M, 4.0)
	var home := 4.0 / pow(settle_m, 4.0)
	var stay := home * STAY_PUT
	var before2 := _points[first - 2]
	var before1 := _points[first - 1]
	var bend_scale := _blend / (STEP_M * STEP_M)
	_push.fill(0.0)
	for pass_index in range(PASSES):
		# Normal equations of sum((bend + detour'')^2) + home * (detour - aim)^2 + stay * (detour - last)^2,
		# aim being the spot nearest to the own line that is free. Five-diagonal, solved from one end to the other and back.
		for i in range(COUNT):
			var last := i == COUNT - 1
			var almost := i == COUNT - 2
			var diag := stiff * (1.0 if last else (5.0 if almost else 6.0)) + home + stay
			var rhs := stay * _points[first + i] + home * clampf(0.0, low[i], high[i])
			var bend_here := bends[i]
			var bend_prev := bends[i - 1] if i > 0 else bends[0]
			var bend_next := bends[i + 1] if not last else 0.0
			rhs -= bend_scale * (bend_prev + (0.0 if last else -2.0 * bend_here) + (0.0 if last or almost else bend_next))
			if i == 0:
				rhs -= stiff * (before2 - 4.0 * before1)
			elif i == 1:
				rhs -= stiff * before1
			if _push[i] != 0.0:
				# Close to the car there is no time to obey at once.
				var lane := low[i] if _push[i] > 0.0 else high[i]
				var edge := edges[i].x if _push[i] > 0.0 else edges[i].y
				var lane_firm := FIRM_AHEAD * smoothstep(settle_m, settle_m * 2.5, i * STEP_M)
				var edge_firm := maxf(0.0, FIRM_AHEAD * smoothstep(-1.0, 3.0, float(i)) - lane_firm) if (_x[i] - edge) * _push[i] < 0.0 or absf(_push[i]) > 1.5 else 0.0
				if edge_firm > 0.0:
					_push[i] = signf(_push[i]) * 2.0  # held off the barrier
				diag += lane_firm + edge_firm
				rhs += lane_firm * lane + edge_firm * edge
			# Band Cholesky (LDL'): _e first and _f second subdiagonal of L.
			var off1 := stiff * (-2.0 if last else -4.0)
			var l2 := 0.0
			var l1 := 0.0
			if i >= 2:
				l2 = stiff / _d[i - 2]
			if i >= 1:
				l1 = (off1 - (l2 * _e[i - 1] * _d[i - 2] if i >= 2 else 0.0)) / _d[i - 1]
			if i >= 1:
				diag -= l1 * l1 * _d[i - 1]
				rhs -= l1 * _x[i - 1]
			if i >= 2:
				diag -= l2 * l2 * _d[i - 2]
				rhs -= l2 * _x[i - 2]
			_d[i] = diag
			_e[i] = l1
			_f[i] = l2
			_x[i] = rhs
		for i in range(COUNT - 1, -1, -1):
			var value := _x[i] / _d[i]
			if i + 1 < COUNT:
				value -= _e[i + 1] * _x[i + 1]
			if i + 2 < COUNT:
				value -= _f[i + 2] * _x[i + 2]
			_x[i] = value
		if pass_index == PASSES - 1:
			break
		var changed := false
		for i in range(COUNT):
			var push := _push[i]
			if _x[i] < low[i] - 0.001:
				push = maxf(push, 1.0)
			elif _x[i] > high[i] + 0.001:
				push = minf(push, -1.0)
			changed = changed or push != _push[i]
			_push[i] = push
		if not changed:
			break
	for i in range(COUNT):
		_points[first + i] = _x[i]
