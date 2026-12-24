class_name TrackQueryService
extends Node

const SAMPLE_STEP_M: float = 2.0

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


func set_direction(direction: RaceRule.Direction) -> void:
	active_direction = direction


func get_sample_count() -> int:
	return _positions.size()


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
