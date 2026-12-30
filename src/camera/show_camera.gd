class_name ShowCamera
extends Node

## Close pictures of two cars, cut by hand: which shot begins at which metre of the pace (ShowDuel). Takes the camera over from BroadcastDirector.

enum Shot { BEHIND, AHEAD, STANDS, ABOVE }

var camera: Camera3D
var cars: Array[TougeVehicle] = []
var query: TrackQueryService
var duel: ShowDuel
var shots: Array[Array] = []              # [from metre, Shot, (STANDS) metre, metres right of the middle, height]
var _now: int = -1
var _at: Vector3
var _look: Vector3


func _ready() -> void:
	process_priority = 100                 # after BroadcastDirector


func _process(delta: float) -> void:
	var s := duel.pace_m()
	var i := 0
	while i + 1 < shots.size() and s >= float(shots[i + 1][0]):
		i += 1
	var shot: Array = shots[i]
	var first := cars[0] if cars[0].track_progress_m >= cars[1].track_progress_m else cars[1]
	var second := cars[1] if first == cars[0] else cars[0]
	var a := first.get_global_transform_interpolated().origin
	var b := second.get_global_transform_interpolated().origin
	var middle := (a + b) / 2.0
	var apart := a.distance_to(b)
	var up := Vector3.UP
	var at := Vector3.ZERO
	var look := middle + up * 0.5
	var fov := 55.0
	match int(shot[1]):
		Shot.BEHIND:
			var along := query.tangent_at(second.track_progress_m - 1.0)
			at = b - along * 6.6 + up * 2.5
			look = b.lerp(a, 0.42) + up * 0.4
			fov = 60.0
		Shot.AHEAD:
			var along := query.tangent_at(first.track_progress_m + 3.0)
			at = a + along * 7.0 + up * 1.7
			look = a.lerp(b, 0.45) + up * 0.3
			fov = 58.0
		Shot.STANDS:
			at = query.smooth_point_at(float(shot[2]), float(shot[3])) + up * float(shot[4])
			fov = clampf(rad_to_deg(2.0 * atan((apart / 2.0 + 4.6) / maxf(at.distance_to(middle), 3.0))) * 1.25, 30.0, 78.0)
		Shot.ABOVE:
			var along := query.tangent_at((first.track_progress_m + second.track_progress_m) / 2.0)
			at = b - along * 7.0 + up * 6.5
			look = b.lerp(a, 0.35)
			fov = 52.0
	if i != _now:
		_at = at - middle
		_look = look - middle
		camera.fov = fov
	else:
		_at = _at.lerp(at - middle, 1.0 - exp(-delta * 7.0))
		_look = _look.lerp(look - middle, 1.0 - exp(-delta * 9.0))
		camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-delta * 5.0))
	_now = i
	camera.global_position = at if int(shot[1]) == Shot.STANDS else middle + _at
	camera.look_at(middle + _look, up)
