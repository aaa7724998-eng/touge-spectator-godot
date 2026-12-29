class_name TrackQueryService
extends Node

const SAMPLE_STEP_M: float = 2.0

## Racing lines baked once per track. Out-in-out for everyone, but a drifting car needs room for
## its tail on the outside, and the gutter line hugs the inside of tight corners.
const FINISH_RUN_OFF_M: float = 45.0      # road left after the finish line
const HAIRPIN_EXTRA_WIDTH_M: float = 1.9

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

	_smooth_widths()

## 0 for fast bends, 1 for hairpins. 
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


func _find_sector_downhill(downhill_d: float) -> TrackSector:
	if track_data == null or track_data.sectors.is_empty():
		return null
	var ratio := downhill_d / maxf(total_length_m, 1.0)
	var scaled_d := ratio * track_data.total_length_m
	for sec in track_data.sectors:
		if scaled_d >= sec.start_distance_m and scaled_d <= sec.end_distance_m:
			return sec
	return track_data.sectors[track_data.sectors.size() - 1]
