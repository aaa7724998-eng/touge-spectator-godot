class_name Burst
extends Control

## A star of paper with a jagged edge, behind a shout.

var fill: Color = TougeUIStyle.PAPER
var line: Color = TougeUIStyle.INK
var spikes: int = 18
var depth: float = 0.24
var line_px: float = 7.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var points := PackedVector2Array()
	for i in range(spikes * 2):
		var wild := 0.5 + 0.5 * sin(i * 12.9898 + 4.0)
		var reach := (1.0 - 0.14 * wild) if i % 2 == 0 else (1.0 - depth - 0.10 * wild)
		var angle := i * PI / spikes
		points.append(size * 0.5 + Vector2(cos(angle) * size.x, sin(angle) * size.y) * 0.5 * reach)
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, line, line_px, true)
