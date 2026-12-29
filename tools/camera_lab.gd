extends Node

## Does the picture shake? Screenshots cannot show it, so this films a race without a picture and measures, frame by
## frame, how the view jerks: the change of the change of where the camera looks and where the car sits in the picture.
## Smooth motion gives almost nothing. In pixels of a 1080 wide screen. Frames come at uneven times, as on a phone.
## Args: --mode=1 (BroadcastDirector.CameraMode) --track=irohazaka --seconds=40 [--spurt] [--rival=nakazato: with irohazaka the new physics]; run with --fixed-fps 90

const PIXELS_PER_RADIAN: float = 1080.0 / 0.9

var _stage: RaceStage = null
var _args: Dictionary = {}
var _frames: int = 0
var _time: float = 0.0
var _seen: Array[Vector2] = []
var _turned: Array[Vector2] = []
var _shot: int = -1


func _ready() -> void:
	process_priority = 1000
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)


func _process(delta: float) -> void:
	_frames += 1
	if _frames < 10:
		return
	if _frames == 10:
		var rule := WorldSim.rules[3].on_track(WorldSim.get_track_by_id(StringName(_args.get("track", "irohazaka"))))
		rule.enable_dramatic_slowmo = false
		_stage.start_race(WorldSim.drivers[0], WorldSim.get_driver_by_id(StringName(_args.get("rival", WorldSim.drivers[3].driver_id))), rule, 5, false)
		_stage.rule_controller.begin_race_immediately()
		_stage.broadcast_director.set_grid_intro_mode(false)
		_stage.broadcast_director.set_mode(int(_args.get("mode", "1")))
		return
	_time += delta
	if _args.has("spurt") and not _stage.broadcast_director._spurting:   # the camera of the last few hundred metres
		EventBus.last_spurt_started.emit(0, 5.0)
	if _time < 8.0:
		return
	var camera := _stage.broadcast_director.active_camera
	var car := _stage.broadcast_director.get_focus_vehicle()
	var view := camera.global_transform
	var there := view.affine_inverse() * car.get_global_transform_interpolated().origin
	var ahead := -view.basis.z
	if _shot != _stage.broadcast_director.current_shot * 2 + car.slot_index:
		_shot = _stage.broadcast_director.current_shot * 2 + car.slot_index
		_report_break()
	_seen.append(Vector2(there.x, there.y) / -there.z * PIXELS_PER_RADIAN)
	_turned.append(Vector2(atan2(ahead.x, ahead.z), ahead.y) * PIXELS_PER_RADIAN)
	if _time > 8.0 + float(_args.get("seconds", "40")):
		print("CAMERA mode %s: car in the picture jerks %s px, the view jerks %s px" % [_args.get("mode", "1"), _jerk(_seen), _jerk(_turned)])
		get_tree().quit()


func _report_break() -> void:
	for list: Array[Vector2] in [_seen, _turned]:
		list.append(Vector2.INF)


## Typical (rms) and worst of a hundred frames.
func _jerk(points: Array[Vector2]) -> String:
	var all: Array[float] = []
	var sum := 0.0
	for i in range(2, points.size()):
		if points[i] == Vector2.INF or points[i - 1] == Vector2.INF or points[i - 2] == Vector2.INF:
			continue
		var change := points[i] - 2.0 * points[i - 1] + points[i - 2]
		if absf(change.x) > 3000.0:
			continue  # the angle went once round
		all.append(change.length())
		sum += change.length_squared()
	all.sort()
	return "%.2f (half: %.2f, 1 in 100: %.1f, worst %.0f)" % [sqrt(sum / all.size()), all[all.size() / 2], all[int(all.size() * 0.99)], all[-1]]
