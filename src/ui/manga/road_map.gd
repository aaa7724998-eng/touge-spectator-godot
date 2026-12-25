class_name RoadMap
extends Control

## A pass seen from above, drawn with a brush. During a race the cars move along it.

const EVERY_M: int = 12

static var _outlines: Dictionary = {}   # track id -> points, 1 = the longer side

var ink: Color = TougeUIStyle.PAPER
var thick: float = 7.0
var _track: TougeTrackData = null
var _spots: Array = []                  # [share of the way from the top, colour, radius]


static func get_outline(track: TougeTrackData) -> PackedVector2Array:
	if not _outlines.has(track.track_id):
		var points := PackedVector2Array()
		var at := Vector2.ZERO
		var heading := 0.0
		var metre := 0
		var box := Rect2(at, Vector2.ZERO)
		for piece in track.segments:
			var turn := 0.0 if is_zero_approx(piece.z) else 1.0 / piece.z
			for _i in range(int(piece.y)):
				if metre % EVERY_M == 0:
					points.append(at)
					box = box.expand(at)
				at += Vector2(sin(heading), -cos(heading))
				heading += turn
				metre += 1
		points.append(at)
		box = box.expand(at)
		var scale := 1.0 / maxf(box.size.x, box.size.y)
		for i in range(points.size()):
			points[i] = (points[i] - box.get_center()) * scale
		_outlines[track.track_id] = points
	return _outlines[track.track_id]


func show_track(track: TougeTrackData) -> void:
	if track != _track:
		_track = track
		queue_redraw()


func show_spots(spots: Array) -> void:
	_spots = spots
	queue_redraw()


func _place(points: PackedVector2Array) -> PackedVector2Array:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	var room := size - Vector2.ONE * thick * 3.0
	# A tall road in a wide space lies down, so it can be drawn larger.
	var lying := (box.size.x < box.size.y) != (room.x < room.y)
	var extent := Vector2(box.size.y, box.size.x) if lying else box.size
	var scale := minf(room.x / maxf(extent.x, 0.01), room.y / maxf(extent.y, 0.01))
	var out := PackedVector2Array()
	for p in points:
		var q := p - box.get_center()
		if lying:
			q = Vector2(q.y, -q.x)
		out.append(q * scale + size * 0.5)
	return out


func _draw() -> void:
	if _track == null or size.x < 20.0 or size.y < 20.0:
		return
	var road := _place(get_outline(_track))
	draw_polyline(road, Color(0.0, 0.0, 0.0, 0.85), thick * 2.1, true)
	draw_polyline(road, ink, thick, true)
	draw_circle(road[0], thick * 1.35, TougeUIStyle.YELLOW)
	draw_circle(road[road.size() - 1], thick * 1.35, TougeUIStyle.RED)
	for spot: Array in _spots:
		var f := clampf(float(spot[0]), 0.0, 1.0) * (road.size() - 1)
		var i := mini(int(f), road.size() - 2)
		var p := road[i].lerp(road[i + 1], f - i)
		draw_circle(p, float(spot[2]) + 4.0, Color.BLACK)
		draw_circle(p, float(spot[2]), spot[1])
