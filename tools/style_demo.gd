extends Node

## One lap, alone on a piece of road, with what the front and the rear tires are doing on the screen. For
## judging a lap by eye. It comes from four_wheel.py ("way" in the practice file).
## --ideal: the car is carried along the practised lap itself, nobody drives. To judge the lap before the driver.
## Args: --lap=file.bin (merge_four_wheel.py --bins) --title=text --track=irohazaka --from=1050 --to=2150 [--up] [--csv=file]

const ZOOM: float = 2.4
const LEAD_IN_M: float = 30.0
const ROW: float = 34.0
const STEERING_RATIO: float = 16.0       # degrees at the steering wheel per degree at the front wheels
const WHEEL_SHOWN_DEG: float = 36.0 * STEERING_RATIO   # full lock, a turn and a half
const SPIN_SHOWN: float = 0.4   # the bar reaches its end when a rear wheel turns 40 % faster (right) or slower (left) than the road
const SLIDES_FROM: float = 1.2   # up to here an axle past 100 % loses less than 1 % of its grip: that is the limit, not a slide
const HIGH_VIEW: Array[Vector2] = [Vector2(1590, 1830), Vector2(2050, 2400)]

var _stage: RaceStage = null
var _args: Dictionary = {}
var _from: float = 1050.0
var _to: float = 2150.0
var _ticks: int = 0
var _time: float = 0.0
var _hits: int = 0
var _ideal: bool = false
var _peak: float = SimcadeTireModel.PEAK_SLIP_RAD   # --peak=14: the lap is for a road where 100 % comes at 14 degrees
var _at: float = 0.0
var _bars: Control = null
var _text: Label = null
var _front: float = 0.0
var _rear: float = 0.0
var _spin: float = 0.0   # the rear wheel furthest from the speed of the road: + spins, - drags, as a share of the speed
var _grip_front: float = 1.0   # what the axle can hold now, compared with the car standing on a flat road: the
var _grip_rear: float = 1.0    # weight goes forward on the brakes and downhill, backwards on the gas and uphill
var _state: String = "抓地"
var _high: bool = false
var _rows: PackedStringArray = ["m,t,v,lat,angle,front,rear,throttle,brake,steer"]
var _last_m: int = -1


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	_ideal = _args.has("ideal")
	_peak = deg_to_rad(float(_args.get("peak", str(rad_to_deg(SimcadeTireModel.PEAK_SLIP_RAD)))))
	_from = float(_args.get("from", "1050"))
	_to = float(_args.get("to", "2150"))
	WorldSim.auto_challenges_enabled = false
	WorldSim.persistence_enabled = false
	SimClock.set_process(false)
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)


func _start() -> void:
	var track := WorldSim.get_track_by_id(StringName(_args.get("track", "irohazaka")))
	var lap := FileAccess.get_file_as_bytes(_args["lap"])
	var place := PackedFloat32Array()
	for at in range(int(lap.size() / 2.0 / DriftPlan.FIELDS)):
		place.append(lap.decode_half((at * DriftPlan.FIELDS + DriftPlan.Field.PLACE) * 2))
	var known: PracticedLines = track.practiced
	var line := PackedFloat32Array()
	var every := PracticedLines.STEP_M / PracticedLines.DRIFT_STEP_M
	var way := RaceRule.Direction.UPHILL if _args.has("up") else RaceRule.Direction.DOWNHILL
	for i in range(known.get_line(&"fujiwara", way, known.road_length_m).size()):
		line.append(place[mini(int(i * every), place.size() - 1)])
	known.lines["fujiwara_uh" if _args.has("up") else "fujiwara_dh"] = line
	known.drifts["fujiwara_uh" if _args.has("up") else "fujiwara_dh"] = lap
	var rule := WorldSim.rules[3].on_track(track)
	rule.direction = way
	rule.enable_dramatic_slowmo = false
	var driver := WorldSim.get_driver_by_id(&"fujiwara")
	_stage.start_race(driver, driver, rule, 5, false)
	_stage.rule_controller.begin_race_immediately()
	_stage.rule_controller.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.game_flow._hide_all()
	_stage.hud.visible = false
	_stage.brain_a.drift_plan.learn_hands(FileAccess.get_file_as_bytes(String(_args["lap"]).replace(".bin", ".hands")))
	var other := _stage.vehicle_b
	_stage.brain_a.opponent = null
	_stage.brain_b.process_mode = Node.PROCESS_MODE_DISABLED
	other.place_on_track(_to + 800.0, 0.0)
	other.process_mode = Node.PROCESS_MODE_DISABLED
	other.visible = false
	var car := _stage.vehicle_a
	var at := _from - LEAD_IN_M
	var plan := _stage.brain_a.drift_plan
	car.place_on_track(at, plan._read(at, DriftPlan.Field.PLACE))
	car.rotate(car.global_transform.basis.y, -plan._read(at, DriftPlan.Field.HEADING))
	var angle := plan._read(at, DriftPlan.Field.ANGLE)
	car.linear_velocity = (-car.global_transform.basis.z).rotated(car.global_transform.basis.y, -angle) * plan.speed_at(at)
	_at = at
	if _ideal:
		_stage.brain_a.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.broadcast_director.set_grid_intro_mode(false)
	_stage.broadcast_director.set_focus_car(0)
	_stage.broadcast_director.set_mode(BroadcastDirector.CameraMode.CHASE)
	_show_panel()


func _carry(delta: float) -> void:
	var car := _stage.vehicle_a
	var plan := _stage.brain_a.drift_plan
	var speed := plan.speed_at(_at)
	var heading := plan._read(_at, DriftPlan.Field.HEADING)
	var angle := plan._read(_at, DriftPlan.Field.ANGLE)
	var lat := plan._read(_at, DriftPlan.Field.PLACE)
	_at += speed * cos(heading + angle) / (1.0 - lat * _stage.track_query.curvature_at(_at)) * delta
	var way := _stage.track_query.tangent_at(_at)
	var beside := way.cross(Vector3.UP).normalized()
	var spot := Transform3D(Basis(beside, beside.cross(way), -way), _stage.track_query.point_at(_at, lat) + Vector3.UP * 0.72)
	spot.basis = spot.basis.rotated(spot.basis.y.normalized(), -plan._read(_at, DriftPlan.Field.HEADING))
	car.global_transform = spot
	car.linear_velocity = (-spot.basis.z).rotated(spot.basis.y.normalized(), -plan._read(_at, DriftPlan.Field.ANGLE)) * plan.speed_at(_at)
	car.angular_velocity = -spot.basis.y * plan._read(_at, DriftPlan.Field.YAW)
	car.steer_input = plan.read_hands(_at, 0) / deg_to_rad(TougeVehicle.MAX_STEER_DEG)
	car.throttle_input = clampf(plan.read_hands(_at, 2), 0.0, 1.0)   # nobody drives, so the places of the corrections are free:
	car.brake_input = clampf(plan.read_hands(_at, 3), 0.0, 1.0)      # both feet apart, they may well work together


func _show_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.transform = Transform2D(0.0, Vector2.ONE * ZOOM, 0.0, Vector2.ZERO)
	add_child(layer)
	_text = Label.new()
	_text.position = Vector2(20, 16)
	_text.add_theme_font_override("font", TougeUIStyle.FONT_BOLD)
	_text.add_theme_font_size_override("font_size", 26)
	_text.add_theme_constant_override("outline_size", 8)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_text)
	_bars = Control.new()
	_bars.draw.connect(_draw_bars)
	layer.add_child(_bars)


## What the driver does: gas, brake, wheel (from the middle: right is right, left is left).
## What the tires do: 100 = all of the static friction. Below it grip, above it the tire slides.
func _draw_bars() -> void:
	var size := _bars.get_viewport_rect().size / ZOOM
	var wide := size.x - 130.0
	var top := size.y - ROW * 8.0 - 60.0
	var car := _stage.vehicle_a
	_bars.draw_rect(Rect2(6, top - 8, size.x - 12, size.y - top), Color(0, 0, 0, 0.6))
	_draw_row("油門", top, 0.0, car.throttle_input, Color(0.4, 1.0, 0.4))
	_draw_row("煞車", top + ROW, 0.0, car.brake_input, Color(1.0, 0.25, 0.2))
	var turned := clampf(_get_wheel_deg() / WHEEL_SHOWN_DEG, -1.0, 1.0) * 0.5
	_draw_row("方向盤", top + ROW * 2.0, 0.5, 0.5 + turned, Color(1.0, 0.9, 0.3))
	_bars.draw_string(TougeUIStyle.FONT_BOLD, Vector2(106, top + ROW * 2.0 + 21), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	_bars.draw_string(TougeUIStyle.FONT_BOLD, Vector2(80 + wide, top + ROW * 2.0 + 21), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	_bars.draw_line(Vector2(100 + wide * 0.5, top + ROW * 2.0 - 4), Vector2(100 + wide * 0.5, top + ROW * 2.0 + 30), Color.WHITE, 3.0)
	top += ROW * 3.0 + 24.0
	for i in range(2):
		var use := _front if i == 0 else _rear
		var colour := Color(0.3, 0.8, 1.0) if use < 0.95 else (Color(0.4, 1.0, 0.4) if use < 1.4 else Color(1.0, 0.55, 0.15))
		_draw_row("前輪用量" if i == 0 else "後輪用量", top + i * ROW, 0.0, use / 4.0, colour)
	var slides := _rear > SLIDES_FROM
	_draw_row("後輪", top + ROW * 2.0, 0.5, 0.5 + (clampf(_spin / SPIN_SHOWN, -1.0, 1.0) * 0.5 if slides else 0.0), Color(1.0, 0.45, 0.9) if _spin > 0.0 else Color(1.0, 0.25, 0.2))
	_bars.draw_string(TougeUIStyle.FONT_BOLD, Vector2(108, top + ROW * 2.0 + 21), _state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.4, 1.0, 0.4) if not slides else Color(1.0, 0.55, 0.15))
	_bars.draw_line(Vector2(100 + wide * 0.5, top + ROW * 2.0 - 2), Vector2(100 + wide * 0.5, top + ROW * 2.0 + 28), Color.WHITE, 3.0)
	_bars.draw_line(Vector2(100 + wide * 0.25, top - 6), Vector2(100 + wide * 0.25, top + ROW * 2.0 - 4), Color.WHITE, 3.0)
	for i in range(2):
		var grip := _grip_front if i == 0 else _grip_rear
		var row := top + ROW * (3.0 + i) + 16.0
		_draw_row("前輪抓地" if i == 0 else "後輪抓地", row, 0.0, grip * 0.5, Color(0.4, 1.0, 0.4) if grip > 1.0 else Color(1.0, 0.55, 0.15))
		_bars.draw_line(Vector2(100 + wide * 0.5, row - 2), Vector2(100 + wide * 0.5, row + 28), Color.WHITE, 3.0)
	_bars.draw_string(TougeUIStyle.FONT_BOLD, Vector2(82 + wide * 0.25, top - 8), "100%", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)


func _draw_row(title: String, top: float, from: float, to: float, colour: Color) -> void:
	var wide := _bars.get_viewport_rect().size.x / ZOOM - 130.0
	var left := clampf(minf(from, to), 0.0, 1.0)
	_bars.draw_rect(Rect2(100, top, wide, 26), Color(0, 0, 0, 0.55))
	_bars.draw_rect(Rect2(100 + wide * left, top, wide * (clampf(maxf(from, to), 0.0, 1.0) - left), 26), colour)
	_bars.draw_string(TougeUIStyle.FONT_BOLD, Vector2(14, top + 21), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)


## What the hands turn, + = to the right.
func _get_wheel_deg() -> float:
	return _stage.vehicle_a.steer_input * TougeVehicle.MAX_STEER_DEG * STEERING_RATIO


## A tire that pushes always turns a little faster than the road. It only spins once the axle is well past its static friction.
func _get_rear_state() -> String:
	if _rear <= SLIDES_FROM:
		return "抓地" if _rear < 0.95 else "極限"
	if absf(_spin) < _peak * 0.5:
		return "側滑"
	return "空轉" if _spin > 0.0 else "煞車拖滑"


## The gear of the lap, where it is known.
func _get_gear() -> String:
	var gear := int(roundf(_stage.brain_a.drift_plan.read_hands(_at, 12))) if _ideal else 0
	return "%d 檔" % gear if gear > 0 else ""


func _physics_process(delta: float) -> void:
	_ticks += 1
	if _ticks < 5:
		return
	if _ticks == 5:
		_start()
		return
	if _ideal:
		_carry(delta)
	var car := _stage.vehicle_a
	var spec := car.vehicle_spec
	var basis := car.global_transform.basis
	var side := car.linear_velocity.dot(basis.x)
	var ahead := maxf(car.linear_velocity.dot(-basis.z), 3.0)
	var yaw := -car.angular_velocity.dot(basis.y)
	var nose := atan2(side + yaw * spec.wheelbase_m * (1.0 - spec.front_weight), ahead) - deg_to_rad(car.steer_input * TougeVehicle.MAX_STEER_DEG)
	var tail := atan2(side - yaw * spec.wheelbase_m * spec.front_weight, ahead)
	var smooth := clampf(delta * 12.0, 0.0, 1.0)
	# Sideways and lengthways are one slide: a wheel that spins or drags has less left to hold the car in the bend.
	var turns: Array[float] = [0.0, 0.0, 0.0, 0.0]
	if _ideal:
		for i in range(4):
			turns[i] = _stage.brain_a.drift_plan.read_hands(_at, 4 + i)
	var use := Vector2(absf(nose), absf(tail)) / _peak
	if _ideal:      # both wheels of an axle, each by the weight it carries: a light inside wheel may lock without doing harm
		use = Vector2(_stage.brain_a.drift_plan.read_hands(_at, 10), _stage.brain_a.drift_plan.read_hands(_at, 11))
	_front = lerpf(_front, use.x, smooth)
	_rear = lerpf(_rear, use.y, smooth)
	if _ideal:
		_grip_front = lerpf(_grip_front, _stage.brain_a.drift_plan.read_hands(_at, 8), smooth)
		_grip_rear = lerpf(_grip_rear, _stage.brain_a.drift_plan.read_hands(_at, 9), smooth)
	_spin = lerpf(_spin, (turns[2] if absf(turns[2]) > absf(turns[3]) else turns[3]) * _peak, smooth)
	_state = _get_rear_state()
	var at := car.track_progress_m
	if at >= _from:
		_time += delta
		if int(at) > _last_m:
			_last_m = int(at)
			_rows.append("%.1f,%.3f,%.2f,%.2f,%.2f,%.3f,%.3f,%.2f,%.2f,%.2f" % [at, _time, car.speed_mps, car.lateral_offset_m, car.slip_angle_deg, _front, _rear, car.throttle_input, car.brake_input, car.steer_input * 32.0])
	_hits = car.wall_hits
	_text.text = "%s\n%.1f 秒   %d km/h   %s\n車身 %d°   方向盤%s %d°\n後輪 %s" % [_args.get("title", ""), _time, int(car.speed_kmh), _get_gear(), int(roundf(absf(car.slip_angle_deg))), "右" if _get_wheel_deg() >= 0.0 else "左", int(roundf(absf(_get_wheel_deg()))), _state + (" %+d%%" % int(roundf(_spin * 100.0)) if _state == "空轉" else "")]
	_bars.queue_redraw()
	var high := not _args.has("up") and HIGH_VIEW.any(func(part: Vector2) -> bool: return at >= part.x and at < part.y)
	if high != _high:
		_high = high
		_stage.broadcast_director.set_mode(BroadcastDirector.CameraMode.HELICOPTER if high else BroadcastDirector.CameraMode.CHASE)
	if at >= _to or _time > 120.0:
		print("DEMO %s: %.2f s, wall hits %d" % [_args.get("title", ""), _time, _hits])
		if _args.has("csv"):
			FileAccess.open(_args["csv"], FileAccess.WRITE).store_string("\n".join(_rows))
		get_tree().quit()
