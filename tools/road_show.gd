extends "res://tools/test_ground.gd"

## Shows a recorded drive of the test car (test_car.py) on a real pass. Nobody drives here and the game's physics has no
## say: place, body, wheels and pedals are the recording.
## Two tests in the file are a chase: the first car leads, the second is behind it, both on one clock (their logs start at the
## time they pass the start). Neither knows of the other.
## "traffic" in the first test: the others are only cars in its way, the camera and the numbers belong to the first.
## "fight" in the first test: seen from above all the time, and the gap is in metres.
## "worn" in both tests: rows of time and what each tire has lost so far ("left" in the first test: the grip it has left, %).
## Args: --tests=file.json  as in test_ground.gd, every row with four more numbers at the end: metre of the road, place across
## (+ right), heading against the road (+ right). [--track=irohazaka]

const HIGH_M: Array[Vector2] = [Vector2(1590, 1830), Vector2(2050, 2400)]   # hairpins on top of each other: seen from above
const MARKS: int = 260

var _stage: RaceStage = null
var _ticks: int = 0
var _look: Vector3 = Vector3.ZERO
var _cars: Array[Dictionary] = []      # {car, body, built, rolled, row, marks, slid} each


func _ready() -> void:
	WorldSim.persistence_enabled = false
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tests="):
			_tests = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--tests=")))
	_stage = (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(_stage)
	_which = 0


func _start() -> void:
	var rule := WorldSim.rules[3].on_track(WorldSim.get_track_by_id(&"irohazaka"))
	rule.direction = RaceRule.Direction.DOWNHILL
	rule.enable_dramatic_slowmo = false
	var driver := WorldSim.get_driver_by_id(&"fujiwara")
	_stage.start_race(driver, driver, rule, 5, false)
	_stage.rule_controller.begin_race_immediately()
	_stage.rule_controller.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.game_flow._hide_all()
	_stage.hud.visible = false
	for brain: Node in [_stage.brain_a, _stage.brain_b]:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for car: Node3D in [_stage.vehicle_a, _stage.vehicle_b]:
		car.process_mode = Node.PROCESS_MODE_DISABLED
		car.visible = false
	_stage.broadcast_director.process_mode = Node.PROCESS_MODE_DISABLED
	for i in range(_tests.size()):
		_cars.append(_make_car(Color(0.95, 0.95, 0.95) if i == 0 else (Color(0.95, 0.35, 0.12) if not _tests[0].has("traffic") else Color(0.25, 0.45, 0.75))))
	_trail = ImmediateMesh.new()
	var lines := MeshInstance3D.new()
	lines.mesh = _trail
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	lines.material_override = paint
	add_child(lines)
	_camera = Camera3D.new()
	_camera.fov = 58.0
	add_child(_camera)
	_camera.current = true
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.transform = Transform2D(0.0, Vector2.ONE * ZOOM, 0.0, Vector2.ZERO)
	add_child(layer)
	_panel = Control.new()
	_panel.draw.connect(_draw_panel if _tests.size() == 1 or _tests[0].has("traffic") else _draw_chase)
	layer.add_child(_panel)


func _make_car(paint: Color) -> Dictionary:
	var spec: VehicleSpec = WorldSim.get_vehicle_by_id(&"ae86_fr").duplicate()
	spec.body_color = paint
	var built := ProceduralCarMesh.build_car_visuals(spec)
	var car := Node3D.new()
	add_child(car)
	car.add_child(built["root"])
	for pivot: Node3D in built["wheel_pivots"]:
		pivot.reparent(car)
	# A little light of our own: the pass is dark, and this is for judging how the car moves.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 5.0, 2.0)
	lamp.omni_range = 14.0
	lamp.light_energy = 1.2
	car.add_child(lamp)
	var marks: Array[PackedVector3Array] = [[], [], [], []]
	var slid: Array[PackedByteArray] = [[], [], [], []]
	return {"car": car, "built": built, "rolled": [0.0, 0.0, 0.0, 0.0], "row": PackedFloat32Array(), "marks": marks, "slid": slid}


func _process(delta: float) -> void:
	_ticks += 1
	if _ticks < 5:
		return
	if _ticks == 5:
		_start()
		return
	var behind := 0 if _tests[0].has("traffic") else _tests.size() - 1
	_time += delta
	if _time > float(_tests[behind]["log"][-1][0]) + (0.3 if behind == 0 else 1.2):
		print("TESTS SHOWN")
		get_tree().quit()
		return
	for i in range(_cars.size()):
		_which = i
		var log: Array = _tests[i]["log"]
		_cars[i]["row"] = _read(clampf(_time, float(log[0][0]), float(log[-1][0])))
		_place(_cars[i], delta)
	_draw_trail()
	_which = behind
	_row = _cars[behind]["row"]
	var car: Node3D = _cars[behind]["car"]
	# Follows where the car goes, not where it points: the slide shows.
	var goes := (-car.global_transform.basis.z).rotated(car.global_transform.basis.y, -_row[5])
	_look = goes if _look == Vector3.ZERO else _look.slerp(goes, 1.0 - exp(-5.0 * delta)).normalized()
	var at := _row[31]
	var middle := car.global_position
	if behind == 1:
		var other := (_cars[0]["car"] as Node3D).global_position
		middle = middle.lerp(other, 0.5 if middle.distance_to(other) < 26.0 else 13.0 / middle.distance_to(other))
	if _tests[0].has("fight") or HIGH_M.any(func(part: Vector2) -> bool: return at >= part.x and at < part.y):
		_camera.global_position = middle + Vector3.UP * (26.0 if behind == 0 else 32.0) - Vector3(_look.x, 0.0, _look.z).normalized() * 9.0
		_camera.look_at(middle - _look * 1.5)
	elif behind == 0:
		var far := 1.35 if _tests[0].has("traffic") else 1.0
		_camera.global_position = car.global_position + (Vector3.UP * 4.6 - _look * 8.6) * far
		_camera.look_at(car.global_position + _look * far - Vector3.UP * 0.9 * far)      # the car above the panel
	else:
		_camera.global_position = car.global_position - _look * 8.6 + Vector3.UP * 4.2
		_camera.look_at(car.global_position + _look * 5.0 + Vector3.UP * 0.2)
	_panel.queue_redraw()


func _place(one: Dictionary, delta: float) -> void:
	var row: PackedFloat32Array = one["row"]
	var car: Node3D = one["car"]
	var road := _stage.track_query
	var way := road.tangent_at(row[31])
	var beside := way.cross(Vector3.UP).normalized()
	var up := beside.cross(way).normalized()
	car.global_transform = Transform3D(Basis(beside, up, -way).rotated(up, -row[33]), road.point_at(row[31], row[32]) + up * RIDE_M)
	var built: Dictionary = one["built"]
	(built["root"] as Node3D).rotation = Vector3(-row[25], 0.0, row[26])
	(built["tail_material"] as StandardMaterial3D).albedo_color = ProceduralCarMesh.BRAKE_LAMP_ON if row[9] > 0.05 else ProceduralCarMesh.BRAKE_LAMP_OFF
	var pivots: Array = built.get("wheel_pivots", [])
	var spinners: Array = built.get("wheel_spinners", [])
	for i in range(pivots.size()):
		if i < 2:
			(pivots[i] as Node3D).rotation.y = -row[7]
		one["rolled"][i] -= row[20 + i] / RIDE_M * delta
		(spinners[i] as Node3D).rotation.x = one["rolled"][i]
		one["marks"][i].append(car.global_transform * Vector3((-0.68 if i % 2 == 0 else 0.68), 0.04 - RIDE_M, -1.13 if i < 2 else 1.27))
		one["slid"][i].append(1 if row[16 + i] > 1.2 else 0)
		if one["marks"][i].size() > MARKS:
			one["marks"][i].remove_at(0)
			one["slid"][i].remove_at(0)


## Only where a tire slid.
func _draw_trail() -> void:
	_trail.clear_surfaces()
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for _i in range(3):
		_trail.surface_add_vertex(Vector3.ZERO)
	for one in _cars:
		for i in range(4):
			var spots: PackedVector3Array = one["marks"][i]
			for k in range(1, spots.size()):
				if one["slid"][i][k] == 0 or spots[k].is_equal_approx(spots[k - 1]):
					continue
				var wide := (spots[k] - spots[k - 1]).normalized().cross(Vector3.UP) * 0.08
				_trail.surface_set_color(Color(1.0, 0.55, 0.15) if i > 1 else Color(1.0, 0.9, 0.4))
				for corner: Vector3 in [spots[k - 1] - wide, spots[k - 1] + wide, spots[k] + wide, spots[k - 1] - wide, spots[k] + wide, spots[k] - wide]:
					_trail.surface_add_vertex(corner)
	_trail.surface_end()


## What the four tires have lost so far, kJ: front left, front right, rear left, rear right.
func _get_worn(log: Array) -> Array:
	var i := 0
	while i < log.size() - 1 and float(log[i + 1][0]) <= _time:
		i += 1
	return log[i].slice(1)


## Seconds between the two cars at the place where the one behind is now (or at the finish).
func _get_gap() -> float:
	var ahead: Array = _tests[0]["log"]
	var metre: float = _cars[1]["row"][31]
	var log: Array = _tests[1]["log"]
	var low := 0
	var high := ahead.size() - 1
	while high - low > 1:
		var half := (low + high) >> 1
		if float(ahead[half][31]) < metre:
			low = half
		else:
			high = half
	var share := clampf((metre - float(ahead[low][31])) / maxf(float(ahead[high][31]) - float(ahead[low][31]), 0.01), 0.0, 1.0)
	return clampf(_time, float(log[0][0]), float(log[-1][0])) - lerpf(ahead[low][0], ahead[high][0], share)


func _draw_chase() -> void:
	if _row.is_empty():
		return
	var size := _panel.get_viewport_rect().size / ZOOM
	var font := TougeUIStyle.FONT_BOLD
	var started := _time >= float(_tests[1]["log"][0][0])
	var gap := _get_gap()
	var ahead := _cars[1]["row"][31] - _cars[0]["row"][31] as float
	var told := "差距 %.2f 秒" % gap if started else "準備出發"
	if _tests[0].has("left") and started:
		told = "%s領先 %.1f 秒" % [_tests[0 if gap >= 0.0 else 1]["title"], absf(gap)]
	if _tests[0].has("fight"):
		told = "並排" if absf(ahead) < 4.1 else ("橘車領先 %d 公尺" if ahead > 0.0 else "橘車落後 %d 公尺") % int(absf(ahead))
	var worn: bool = _tests[0].has("worn")
	_panel.draw_rect(Rect2(6, 8, size.x - 12, 148 if worn else 96), Color(0, 0, 0, 0.6))
	if worn:
		for i in range(2):
			var lost := _get_worn(_tests[i]["worn"])
			_panel.draw_string(font, Vector2(16, 120 + i * 24), "%s%s 前%d/%d 後%d/%d" % [_tests[i]["title"], "抓地力剩% " if _tests[0].has("left") else "磨耗", lost[0], lost[1], lost[2], lost[3]], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 18, Color.WHITE if i == 0 else Color(1.0, 0.55, 0.3))
	_panel.draw_string(font, Vector2(16, 34), _tests[0]["note"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 19, Color.WHITE)
	_panel.draw_string(font, Vector2(16, 72), told, HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 32, Color(1.0, 0.9, 0.3))
	_panel.draw_string(font, Vector2(16, 96), "剩 %d 公尺" % int(maxf(float(_tests[1]["log"][-1][31]) - _row[31], 0.0)), HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 18, Color.WHITE)
	var wide := size.x - 130.0
	for i in range(2):
		var row: PackedFloat32Array = _cars[i]["row"]
		var top := size.y - 248.0 + i * 122.0
		_panel.draw_rect(Rect2(6, top - 6, size.x - 12, 118), Color(0, 0, 0, 0.6))
		_panel.draw_string(font, Vector2(14, top + 18), "%s %s" % ["" if _tests[0].has("left") else ("前" if i == 0 else "後"), _tests[i]["title"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE if i == 0 else Color(1.0, 0.55, 0.3))
		_panel.draw_string(font, Vector2(150, top + 18), "%d km/h  車身 %d°  後輪 %d%%" % [int(row[4]), int(roundf(absf(rad_to_deg(row[5])))), int(maxf(row[18], row[19]) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE if maxf(row[18], row[19]) < 1.0 else Color(1.0, 0.65, 0.2))
		_draw_row("油門", top + 26, 0.0, row[8], Color(0.4, 1.0, 0.4), wide)
		_draw_row("煞車", top + 53, 0.0, row[9], Color(1.0, 0.25, 0.2), wide)
		_draw_row("方向盤", top + 80, 0.5, 0.5 + clampf(rad_to_deg(row[7]) * STEERING_RATIO / 576.0, -1.0, 1.0) * 0.5, Color(1.0, 0.9, 0.3), wide)
		_panel.draw_line(Vector2(100 + wide * 0.5, top + 78), Vector2(100 + wide * 0.5, top + 106), Color.WHITE, 2.0)
