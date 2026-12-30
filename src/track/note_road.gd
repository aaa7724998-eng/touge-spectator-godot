class_name NoteRoad
extends RefCounted

## The road laid flat, as the new physics and the notes know it (tools/drive.py, Road): a value every 2 m, bends + = to the right.
## Made from the road of the game itself, so both are always the same road.

const STEP_M: float = 2.0

var length_m: float = 0.0
var xs: PackedFloat64Array = PackedFloat64Array()
var ys: PackedFloat64Array = PackedFloat64Array()
var headings: PackedFloat64Array = PackedFloat64Array()
var slopes: PackedFloat64Array = PackedFloat64Array()
var widths: PackedFloat64Array = PackedFloat64Array()


func _init(query: TrackQueryService) -> void:
	var count := query.get_sample_count()
	var bends := PackedFloat64Array()
	for i in range(count):
		bends.append(query.curvature_at(i * STEP_M))          # never sample_at(): uphill its points lie beside these, by up to 2 m
		slopes.append(query.sample_slope_at(i * STEP_M))
		widths.append(float(query.sample_at(i * STEP_M)["width"]))
	var smooth := PackedFloat64Array()
	for i in range(count):
		var sum := 0.0
		for j in range(-2, 3):
			sum += bends[clampi(i + j, 0, count - 1)]
		smooth.append(sum / 5.0)
	xs.append(0.0)
	ys.append(0.0)
	headings.append(0.0)
	for i in range(1, count):
		headings.append(headings[i - 1] + (smooth[i] + smooth[i - 1]) / 2.0 * STEP_M)
		var middle := (headings[i] + headings[i - 1]) / 2.0
		xs.append(xs[i - 1] + STEP_M * cos(middle))
		ys.append(ys[i - 1] + STEP_M * sin(middle))
	length_m = (count - 1) * STEP_M


## x: metres along (looked for near `near_m`), y: metres right of the middle, z: direction against the road
func find(x: float, y: float, heading: float, near_m: float) -> Vector3:
	var s := near_m
	var h := 0.0
	var dx := 0.0
	var dy := 0.0
	for turn in range(5):
		var i := clampi(int(s / STEP_M), 0, headings.size() - 2)
		var t := s / STEP_M - i
		h = headings[i] + t * (headings[i + 1] - headings[i])
		dx = x - xs[i] - t * (xs[i + 1] - xs[i])
		dy = y - ys[i] - t * (ys[i + 1] - ys[i])
		if turn < 4:
			s += dx * cos(h) + dy * sin(h)
	return Vector3(s, -dx * sin(h) + dy * cos(h), wrapf(heading - h, -PI, PI))      # whoever has turned once round is not wrong by that


## The same on a curve through the points, for the eye: between two points a hairpin bulges 4 cm, and a car laid on the mountain by the
## straight pieces wags its nose. The physics keeps the straight pieces, as in Python.
func find_smooth(x: float, y: float, heading: float, near_m: float) -> Vector3:
	var s := near_m
	var h := 0.0
	var off := Vector2.ZERO
	for turn in range(4):
		var i := clampi(int(s / STEP_M), 0, headings.size() - 2)
		var t := s / STEP_M - i
		h = headings[i] + t * (headings[i + 1] - headings[i])
		var third := STEP_M / 3.0
		var u := 1.0 - t      # written out: a Vector2 is too coarse this far from the start
		var a := u * u * u
		var b := 3.0 * u * u * t
		var c := 3.0 * u * t * t
		var d := t * t * t
		var on_x := (a + b) * xs[i] + (c + d) * xs[i + 1] + third * (b * cos(headings[i]) - c * cos(headings[i + 1]))
		var on_y := (a + b) * ys[i] + (c + d) * ys[i + 1] + third * (b * sin(headings[i]) - c * sin(headings[i + 1]))
		off = Vector2(x - on_x, y - on_y)
		if turn < 3:
			s += off.x * cos(h) + off.y * sin(h)
	return Vector3(s, -off.x * sin(h) + off.y * cos(h), heading - h)


func _at(values: PackedFloat64Array, s: float) -> float:
	var i := clampi(int(s / STEP_M), 0, values.size() - 2)
	return lerpf(values[i], values[i + 1], clampf(s / STEP_M - i, 0.0, 1.0))


func heading_at(s: float) -> float:
	return _at(headings, s)


func slope_at(s: float) -> float:
	return _at(slopes, s)


func width_at(s: float) -> float:
	return _at(widths, s)


func point_at(s: float, lat_m: float) -> Vector2:
	var h := heading_at(s)
	return Vector2(_at(xs, s) - sin(h) * lat_m, _at(ys, s) + cos(h) * lat_m)
