class_name TrackQueryService
extends Node

const SAMPLE_STEP_M: float = 2.0

## Racing lines baked once per track. Out-in-out for everyone, but a drifting car needs room for
## its tail on the outside, and the gutter line hugs the inside of tight corners.
enum Line { GRIP, DRIFT, GUTTER }
const FINISH_RUN_OFF_M: float = 45.0      # road left after the finish line
const HAIRPIN_EXTRA_WIDTH_M: float = 1.9
const LINE_MARGIN_M: float = 1.35          # car centre to barrier: half a car plus half a metre
const DRIFT_OUTER_MARGIN_M: float = 2.45   # a car at 30 degrees sticks out 1.7 m
const GRIP_HAIRPIN_MARGIN_M: float = 1.55  # a turned body is wider than a straight one
const DRIFT_INNER_MARGIN_M: float = 2.25   # ... and its nose points at the inside barrier
const KEEP_OFF_GUTTER_M: float = 1.85      # inside wheels stay out of the drain in fast bends
const GUTTER_LINE_MARGIN_M: float = 1.53

var track_data: TougeTrackData = null
var total_length_m: float = 0.0
var active_direction: RaceRule.Direction = RaceRule.Direction.DOWNHILL

# Pre-baked downhill lookup arrays (index * SAMPLE_STEP_M = downhill distance)
var _positions: PackedVector3Array = PackedVector3Array()
var _tangents: PackedVector3Array = PackedVector3Array()
var _rights: PackedVector3Array = PackedVector3Array()
var _ups: PackedVector3Array = PackedVector3Array()
var _curvatures: PackedFloat32Array = PackedFloat32Array()  # signed rad/m (+ = right turn in downhill)
var _slopes: PackedFloat32Array = PackedFloat32Array()      # vertical dy/ds (+ = uphill, - = downhill)
var _widths: PackedFloat32Array = PackedFloat32Array()
var _gutters: PackedInt32Array = PackedInt32Array()
var _line_lats: Array[PackedFloat32Array] = []
var _line_curvs: Array[PackedFloat32Array] = []


func bake_from_curve(curve: Curve3D, data: TougeTrackData) -> void:
	track_data = data
	total_length_m = maxf(curve.get_baked_length(), 100.0)
	var count := int(floorf(total_length_m / SAMPLE_STEP_M)) + 1

	_positions.resize(count)
	_tangents.resize(count)
	_rights.resize(count)
	_ups.resize(count)
	_curvatures.resize(count)
	_slopes.resize(count)
	_widths.resize(count)
	_gutters.resize(count)

	for i in range(count):
		var d := minf(float(i) * SAMPLE_STEP_M, total_length_m)
		_positions[i] = curve.sample_baked(d, true)

	for i in range(count):
		var p_prev := _positions[maxi(i - 1, 0)]
		var p_next := _positions[mini(i + 1, count - 1)]
		var delta_vec := p_next - p_prev
		var tan_vec := delta_vec.normalized() if delta_vec.length_squared() > 0.0001 else Vector3.FORWARD
		_tangents[i] = tan_vec
		var right_vec := tan_vec.cross(Vector3.UP).normalized()
		if right_vec.length_squared() < 0.001:
			right_vec = Vector3.RIGHT
		_rights[i] = right_vec
		_ups[i] = right_vec.cross(tan_vec).normalized()
		_slopes[i] = tan_vec.y

		var d_m := minf(float(i) * SAMPLE_STEP_M, total_length_m)
		var sector := _find_sector_downhill(d_m)
		_widths[i] = sector.road_width_m if sector != null else 8.4
		_gutters[i] = int(sector.gutter_side) if sector != null else 0

	# Compute smoothed signed horizontal curvature (+ = turns RIGHT, - = turns LEFT)
	for i in range(count):
		var i0 := maxi(i - 3, 0)
		var i1 := mini(i + 3, count - 1)
		var t0 := Vector2(_tangents[i0].x, _tangents[i0].z).normalized()
		var t1 := Vector2(_tangents[i1].x, _tangents[i1].z).normalized()
		var span := maxf(float(i1 - i0) * SAMPLE_STEP_M, SAMPLE_STEP_M)
		var cross_y := t0.x * t1.y - t0.y * t1.x
		var dot_v := clampf(t0.dot(t1), -1.0, 1.0)
		# Note: in Godot +X right, -Z forward, t0->t1 turning right yields positive cross_y = x0*z1 - z0*x1
		_curvatures[i] = atan2(cross_y, dot_v) / span

	_smooth_widths()
	_line_lats.clear()
	_line_curvs.clear()
	for line: Line in [Line.GRIP, Line.DRIFT, Line.GUTTER]:
		var lats := _solve_line(line)
		_line_lats.append(lats)
		_line_curvs.append(_measure_line_curvature(lats))


## 0 for fast bends, 1 for hairpins. Shared by the road, the tires and the drivers.
static func hairpin_factor(abs_curvature: float) -> float:
	return smoothstep(1.0 / 45.0, 1.0 / 20.0, abs_curvature)


## Hairpins are built wider, and width never changes in a step (cars really hit the barriers).
func _smooth_widths() -> void:
	var raw := _widths.duplicate()
	for i in range(raw.size()):
		raw[i] += HAIRPIN_EXTRA_WIDTH_M * hairpin_factor(absf(_curvatures[i]))
	for i in range(raw.size()):
		var sum := 0.0
		for k in range(-9, 10):
			sum += raw[clampi(i + k, 0, raw.size() - 1)]
		_widths[i] = sum / 19.0


## Minimum-curvature line inside the road, solved coarse to fine.
func _solve_line(line: Line) -> PackedFloat32Array:
	var n := _positions.size()
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	lo.resize(n)
	hi.resize(n)
	for i in range(n):
		var half := _widths[i] * 0.5
		lo[i] = -(half - LINE_MARGIN_M)
		hi[i] = half - LINE_MARGIN_M
		# Tightest corner within 14 m decides, so entry and exit already leave the room.
		var peak := 0.0
		for k in range(-7, 8):
			var c := _curvatures[clampi(i + k, 0, n - 1)]
			if absf(c) > absf(peak):
				peak = c
		var tight := hairpin_factor(absf(peak))
		if _gutters[i] != TrackSector.GutterSide.NONE and absf(peak) > 0.004:
			var clear := half - lerpf(KEEP_OFF_GUTTER_M, LINE_MARGIN_M, tight)
			if peak > 0.0:
				hi[i] = clear
			else:
				lo[i] = -clear
		if line == Line.GRIP:
			var room := half - lerpf(LINE_MARGIN_M, GRIP_HAIRPIN_MARGIN_M, tight)
			lo[i] = maxf(lo[i], -room)
			hi[i] = minf(hi[i], room)
			continue
		if line == Line.DRIFT:
			var outer := half - lerpf(LINE_MARGIN_M, DRIFT_OUTER_MARGIN_M, tight)
			var inner := half - lerpf(LINE_MARGIN_M, DRIFT_INNER_MARGIN_M, tight)
			lo[i] = maxf(lo[i], -outer if peak > 0.0 else -inner)
			hi[i] = minf(hi[i], inner if peak > 0.0 else outer)
		else:
			var here := hairpin_factor(absf(_curvatures[i]))
			var inside := half - GUTTER_LINE_MARGIN_M
			if _curvatures[i] > 0.0:
				hi[i] = lerpf(hi[i], inside, here)
				lo[i] = lerpf(lo[i], inside - 0.1, here)
			else:
				lo[i] = lerpf(lo[i], -inside, here)
				hi[i] = lerpf(hi[i], -inside + 0.1, here)

	var lats := PackedFloat32Array()
	lats.resize(n)
	for i in range(n):
		lats[i] = (lo[i] + hi[i]) * 0.5
	for step: int in [16, 8, 4, 2, 1]:
		_relax_line(lats, lo, hi, step, 12 + 14 * step)
	return lats


## Each knot moves sideways until its curvature is the average of its neighbours', which spreads
## the turn over the whole road width (out-in-out) instead of taking the shortest way round.
func _relax_line(lats: PackedFloat32Array, lo: PackedFloat32Array, hi: PackedFloat32Array, step: int, sweeps: int) -> void:
	var n := lats.size()
	var knots := PackedInt32Array()
	for i in range(0, n, step):
		knots.append(i)
	if knots[-1] != n - 1:
		knots.append(n - 1)
	var m := knots.size()
	var pts := PackedVector2Array()
	pts.resize(m)
	for k in range(m):
		pts[k] = _line_point(knots[k], lats[knots[k]])
	for _sweep in range(sweeps):
		for k in range(2, m - 2):
			var i := knots[k]
			var prev := pts[k - 1]
			var next := pts[k + 1]
			var centre := Vector2(_positions[i].x, _positions[i].z)
			var right := Vector2(_rights[i].x, _rights[i].z)
			var before := _three_point_curvature(pts[k - 2], prev, pts[k])
			var after := _three_point_curvature(pts[k], next, pts[k + 2])
			var len_a := pts[k].distance_to(prev)
			var len_b := pts[k].distance_to(next)
			var want := (len_b * before + len_a * after) / maxf(len_a + len_b, 0.01)
			# Offset where prev-knot-next is straight, then sideways until it bends as wanted.
			var chord := next - prev
			var denom := right.cross(chord)
			if absf(denom) < 0.001:
				continue
			var straight := (prev - centre).cross(chord) / denom
			var slope := _three_point_curvature(prev, centre + right * (straight + 0.01), next) / 0.01
			if absf(slope) < 0.000001:
				continue
			var lat := clampf(straight + want / slope, lo[i], hi[i])
			lats[i] = lat
			pts[k] = centre + right * lat
	for k in range(m - 1):
		for i in range(knots[k] + 1, knots[k + 1]):
			var t := float(i - knots[k]) / float(knots[k + 1] - knots[k])
			lats[i] = clampf(lerpf(lats[knots[k]], lats[knots[k + 1]], t), lo[i], hi[i])


static func _three_point_curvature(a: Vector2, b: Vector2, c: Vector2) -> float:
	var ab := b - a
	var bc := c - b
	return 2.0 * ab.cross(bc) / maxf(ab.length() * bc.length() * (c - a).length(), 0.0001)


## Registers a line of someone's own (lateral offsets in the active direction, one every step_m) and
## returns the number the line functions know it by.
func add_line(lats: PackedFloat32Array, step_m: float) -> int:
	var n := _positions.size()
	var is_up := active_direction == RaceRule.Direction.UPHILL
	var own := PackedFloat32Array()
	own.resize(n)
	for i in range(n):
		var at := i * SAMPLE_STEP_M
		var f := clampf((total_length_m - at if is_up else at) / step_m, 0.0, lats.size() - 1.0)
		var k := int(f)
		var last := lats.size() - 1
		var lat := cubic_interpolate(lats[k], lats[mini(k + 1, last)], lats[maxi(k - 1, 0)], lats[mini(k + 2, last)], f - k)
		own[i] = -lat if is_up else lat
	_line_lats.append(own)
	_line_curvs.append(_measure_line_curvature(own))
	return _line_lats.size() - 1


## Forget the lines of earlier races.
func clear_own_lines() -> void:
	_line_lats.resize(Line.size())
	_line_curvs.resize(Line.size())


## Furthest left (x) and right (y) any part of a car may go here if it keeps clear_m from the
## barriers and its wheels out of the drain (using that is a decision, not a habit). Active direction.
func get_room(active_dist_m: float, clear_m: float) -> Vector2:
	var s := sample_at(active_dist_m)
	var half := float(s["width"]) * 0.5
	var room := Vector2(-(half - clear_m), half - clear_m)
	if int(s["gutter_side"]) == TrackSector.GutterSide.NONE:
		return room
	var peak := 0.0
	for k in range(-7, 8):
		var c := curvature_at(active_dist_m + k * SAMPLE_STEP_M)
		if absf(c) > absf(peak):
			peak = c
	if absf(peak) > 0.004:
		var dry := half - maxf(clear_m, KEEP_OFF_GUTTER_M - TougeVehicle.BODY_HALF_WIDTH - 0.06)
		if peak > 0.0:
			room.y = minf(room.y, dry)
		else:
			room.x = maxf(room.x, -dry)
	return room


func _line_point(i: int, lat: float) -> Vector2:
	return Vector2(_positions[i].x + _rights[i].x * lat, _positions[i].z + _rights[i].z * lat)


func _measure_line_curvature(lats: PackedFloat32Array) -> PackedFloat32Array:
	var n := lats.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var a := _line_point(maxi(i - 3, 0), lats[maxi(i - 3, 0)])
		var b := _line_point(i, lats[i])
		var c := _line_point(mini(i + 3, n - 1), lats[mini(i + 3, n - 1)])
		var ab := b - a
		var bc := c - b
		var len_sum := ab.length() + bc.length()
		out[i] = 0.0 if len_sum < 0.1 or ab.is_zero_approx() or bc.is_zero_approx() else ab.angle_to(bc) / (len_sum * 0.5)
	return out


## Lateral offset (+ = right in the active direction) of a racing line, interpolated.
func line_lat_at(active_dist_m: float, line: int) -> float:
	return _sample_line(_line_lats[line], active_dist_m)


## Signed curvature actually driven on that line (+ = right turn in the active direction).
func line_curvature_at(active_dist_m: float, line: int) -> float:
	return _sample_line(_line_curvs[line], active_dist_m)


## World position on the road surface, interpolated (sample_at snaps to 2 m samples).
func point_at(active_dist_m: float, lat_m: float) -> Vector3:
	var is_up := active_direction == RaceRule.Direction.UPHILL
	var d := clampf(active_dist_m, 0.0, total_length_m)
	var f := (total_length_m - d if is_up else d) / SAMPLE_STEP_M
	var i := clampi(int(f), 0, _positions.size() - 1)
	var j := mini(i + 1, _positions.size() - 1)
	var t := clampf(f - float(i), 0.0, 1.0)
	var lat := -lat_m if is_up else lat_m
	return _positions[i].lerp(_positions[j], t) + _rights[i].lerp(_rights[j], t) * lat


## The same on a curve through the samples instead of straight pieces of 2 m, for a car that is laid on the road: in a hairpin
## the pieces meet at 8 degrees, and its nose would seem to twitch.
func smooth_point_at(active_dist_m: float, lat_m: float) -> Vector3:
	var is_up := active_direction == RaceRule.Direction.UPHILL
	var d := clampf(active_dist_m, 0.0, total_length_m)
	var f := (total_length_m - d if is_up else d) / SAMPLE_STEP_M
	var i := clampi(int(f), 0, _positions.size() - 2)
	var t := clampf(f - float(i), 0.0, 1.0)
	var third := SAMPLE_STEP_M / 3.0
	var on_middle := _positions[i].bezier_interpolate(_positions[i] + _tangents[i] * third, _positions[i + 1] - _tangents[i + 1] * third, _positions[i + 1], t)
	var way := _tangents[i].lerp(_tangents[i + 1], t)
	return on_middle + way.cross(Vector3.UP).normalized() * (-lat_m if is_up else lat_m)


## The way the road goes, interpolated (sample_at snaps to 2 m samples: whatever follows it moves in steps).
func tangent_at(active_dist_m: float) -> Vector3:
	var is_up := active_direction == RaceRule.Direction.UPHILL
	var d := clampf(active_dist_m, 0.0, total_length_m)
	var f := (total_length_m - d if is_up else d) / SAMPLE_STEP_M
	var i := clampi(int(f), 0, _tangents.size() - 1)
	var way := _tangents[i].lerp(_tangents[mini(i + 1, _tangents.size() - 1)], clampf(f - float(i), 0.0, 1.0)).normalized()
	return -way if is_up else way


## Signed centreline curvature (+ = right turn in the active direction), without building a sample.
func curvature_at(active_dist_m: float) -> float:
	return _sample_line(_curvatures, active_dist_m)


## Grade in the active direction (+ = climbing).
func sample_slope_at(active_dist_m: float) -> float:
	return _sample_line(_slopes, active_dist_m)


func _sample_line(values: PackedFloat32Array, active_dist_m: float) -> float:
	var is_up := active_direction == RaceRule.Direction.UPHILL
	var d := clampf(active_dist_m, 0.0, total_length_m)
	var f := (total_length_m - d if is_up else d) / SAMPLE_STEP_M
	var i := clampi(int(f), 0, values.size() - 1)
	var v := lerpf(values[i], values[mini(i + 1, values.size() - 1)], clampf(f - float(i), 0.0, 1.0))
	return -v if is_up else v


func set_direction(direction: RaceRule.Direction) -> void:
	active_direction = direction


func get_sample_count() -> int:
	return _positions.size()


## Bulk access for the track builder, which compares every part of the road with every other.
func get_positions() -> PackedVector3Array:
	return _positions


func get_widths() -> PackedFloat32Array:
	return _widths


func _raw_index_for_active_dist(dist_m: float) -> int:
	var clamped := clampf(dist_m, 0.0, total_length_m)
	var downhill_d := clamped if active_direction == RaceRule.Direction.DOWNHILL else (total_length_m - clamped)
	return clampi(int(roundf(downhill_d / SAMPLE_STEP_M)), 0, _positions.size() - 1)


func sample_at(active_dist_m: float) -> Dictionary:
	if _positions.is_empty():
		return {
			"pos": Vector3.ZERO,
			"tangent": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"up": Vector3.UP,
			"curvature": 0.0,
			"slope": 0.0,
			"width": 8.4,
			"gutter_side": 0,
			"sector": null,
			"distance_m": 0.0,
		}
	var clamped := clampf(active_dist_m, 0.0, total_length_m)
	var downhill_d := clamped if active_direction == RaceRule.Direction.DOWNHILL else (total_length_m - clamped)
	var idx := clampi(int(roundf(downhill_d / SAMPLE_STEP_M)), 0, _positions.size() - 1)
	var is_up := (active_direction == RaceRule.Direction.UPHILL)
	var tan_v := -_tangents[idx] if is_up else _tangents[idx]
	var right_v := -_rights[idx] if is_up else _rights[idx]
	var curv := -_curvatures[idx] if is_up else _curvatures[idx]
	var slp := -_slopes[idx] if is_up else _slopes[idx]
	var g_side := _gutters[idx]
	if is_up:
		if g_side == TrackSector.GutterSide.LEFT:
			g_side = TrackSector.GutterSide.RIGHT
		elif g_side == TrackSector.GutterSide.RIGHT:
			g_side = TrackSector.GutterSide.LEFT

	return {
		"pos": _positions[idx],
		"tangent": tan_v,
		"right": right_v,
		"up": _ups[idx],
		"curvature": curv,
		"slope": slp,
		"width": _widths[idx],
		"gutter_side": g_side,
		"sector": _find_sector_downhill(downhill_d),
		"distance_m": clamped,
	}


func get_downhill_sample(raw_idx: int) -> Dictionary:
	var idx := clampi(raw_idx, 0, _positions.size() - 1)
	return {
		"pos": _positions[idx],
		"tangent": _tangents[idx],
		"right": _rights[idx],
		"up": _ups[idx],
		"curvature": _curvatures[idx],
		"slope": _slopes[idx],
		"width": _widths[idx],
		"gutter_side": _gutters[idx],
		"distance_m": float(idx) * SAMPLE_STEP_M,
	}


func project_world_point(world_pos: Vector3, hint_dist_m: float = -1.0) -> Dictionary:
	if _positions.is_empty():
		return {"distance_m": 0.0, "lateral_offset_m": 0.0, "height_error_m": 0.0, "sample": sample_at(0.0)}

	var best_idx := 0
	var best_dist_sq := INF

	if hint_dist_m >= 0.0:
		var center_raw := _raw_index_for_active_dist(hint_dist_m)
		# A car moves well under one sample per tick: look nearby, widen only if the best hit is on the rim.
		for reach: int in [6, 45]:
			var lo := maxi(0, center_raw - reach)
			var hi := mini(_positions.size() - 1, center_raw + reach)
			for i in range(lo, hi + 1):
				var d_sq := _positions[i].distance_squared_to(world_pos)
				if d_sq < best_dist_sq:
					best_dist_sq = d_sq
					best_idx = i
			if absi(best_idx - center_raw) < reach:
				break
	else:
		for i in range(_positions.size()):
			var d_sq := _positions[i].distance_squared_to(world_pos)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_idx = i

	# If hint drifted far away, do full pass
	if best_dist_sq > 900.0 and hint_dist_m >= 0.0:
		for i in range(_positions.size()):
			var d_sq := _positions[i].distance_squared_to(world_pos)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_idx = i

	var downhill_d := float(best_idx) * SAMPLE_STEP_M
	var active_d := downhill_d if active_direction == RaceRule.Direction.DOWNHILL else (total_length_m - downhill_d)
	var s := sample_at(active_d)
	var offset_vec: Vector3 = world_pos - s["pos"]
	var along := offset_vec.dot(s["tangent"])
	var exact_d := clampf(active_d + along, 0.0, total_length_m)
	var lat := offset_vec.dot(s["right"])
	var h_err := offset_vec.dot(s["up"])
	return {
		"distance_m": exact_d,
		"lateral_offset_m": lat,
		"height_error_m": h_err,
		"sample": s,
	}


func get_max_abs_curvature_ahead(active_dist_m: float, min_look: float, max_look: float) -> Dictionary:
	var best_abs := 0.0
	var signed_curv := 0.0
	var dist_at_peak := min_look
	var d := min_look
	while d <= max_look:
		var s := sample_at(active_dist_m + d)
		var ac := absf(float(s["curvature"]))
		if ac > best_abs:
			best_abs = ac
			signed_curv = float(s["curvature"])
			dist_at_peak = d
		d += 4.0
	return {
		"abs_curvature": best_abs,
		"signed_curvature": signed_curv,
		"distance_ahead": dist_at_peak,
	}


func get_spawn_transform(active_dist_m: float, lateral_offset_m: float) -> Transform3D:
	var s := sample_at(active_dist_m)
	var origin: Vector3 = s["pos"] + s["right"] * lateral_offset_m + s["up"] * 0.72
	var forward: Vector3 = s["tangent"]
	var up: Vector3 = s["up"]
	var right: Vector3 = forward.cross(up).normalized()
	up = right.cross(forward).normalized()
	var basis := Basis(right, up, -forward)
	return Transform3D(basis, origin)


func _find_sector_downhill(downhill_d: float) -> TrackSector:
	if track_data == null or track_data.sectors.is_empty():
		return null
	var ratio := downhill_d / maxf(total_length_m, 1.0)
	var scaled_d := ratio * track_data.total_length_m
	for sec in track_data.sectors:
		if scaled_d >= sec.start_distance_m and scaled_d <= sec.end_distance_m:
			return sec
	return track_data.sectors[track_data.sectors.size() - 1]
