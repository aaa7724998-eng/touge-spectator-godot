extends "res://tools/test_ground.gd"

## Shows a recorded drive of the test car (test_car.py) on a real pass. Nobody drives here and the game's physics has no
## say: place, body, wheels and pedals are the recording.
## Args: --tests=file.json  as in test_ground.gd, every row with four more numbers at the end: metre of the road, place across
## (+ right), heading against the road (+ right). [--track=irohazaka]

const HIGH_M: Array[Vector2] = [Vector2(1590, 1830), Vector2(2050, 2400)]   # hairpins on top of each other: seen from above
const MARKS: int = 260

var _stage: RaceStage = null
var _ticks: int = 0
var _look: Vector3 = Vector3.ZERO
var _marks_left: Array[PackedVector3Array] = [[], [], [], []]
var _slid: Array[PackedByteArray] = [[], [], [], []]
var _high: bool = false
var _hide: Array[Node3D] = []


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
	_built = ProceduralCarMesh.build_car_visuals(WorldSim.get_vehicle_by_id(&"ae86_fr"))
	_body = _built["root"]
	_car = Node3D.new()
	add_child(_car)
	_car.add_child(_body)
	for pivot: Node3D in _built["wheel_pivots"]:
		pivot.reparent(_car)
	_trail = ImmediateMesh.new()
	var lines := MeshInstance3D.new()
	lines.mesh = _trail
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	lines.material_override = paint
	add_child(lines)
	# A little light of our own: the pass is dark, and this is for judging how the car moves.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 5.0, 2.0)
	lamp.omni_range = 14.0
	lamp.light_energy = 1.2
	_car.add_child(lamp)
	_camera = Camera3D.new()
	_camera.fov = 58.0
	add_child(_camera)
	_camera.current = true
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.transform = Transform2D(0.0, Vector2.ONE * ZOOM, 0.0, Vector2.ZERO)
	add_child(layer)
	_panel = Control.new()
	_panel.draw.connect(_draw_panel)
	layer.add_child(_panel)


func _process(delta: float) -> void:
	_ticks += 1
	if _ticks < 5:
		return
	if _ticks == 5:
		_start()
		return
	var log: Array = _tests[0]["log"]
	_time += delta
	if _time > float(log[-1][0]) + 0.3:
		print("TESTS SHOWN")
		get_tree().quit()
		return
	_row = _read(maxf(_time, float(log[0][0])))
	var at := _row[31]
	var road := _stage.track_query
	var way := road.tangent_at(at)
	var beside := way.cross(Vector3.UP).normalized()
	var up := beside.cross(way).normalized()
	var stands := Basis(beside, up, -way).rotated(up, -_row[33])
	_car.global_transform = Transform3D(stands, road.point_at(at, _row[32]) + up * RIDE_M)
	_body.rotation = Vector3(-_row[25], 0.0, _row[26])
	(_built["tail_material"] as StandardMaterial3D).albedo_color = ProceduralCarMesh.BRAKE_LAMP_ON if _row[9] > 0.05 else ProceduralCarMesh.BRAKE_LAMP_OFF
	var pivots: Array = _built.get("wheel_pivots", [])
	var spinners: Array = _built.get("wheel_spinners", [])
	for i in range(pivots.size()):
		if i < 2:
			(pivots[i] as Node3D).rotation.y = -_row[7]
		_rolled[i] -= _row[20 + i] / RIDE_M * delta
		(spinners[i] as Node3D).rotation.x = _rolled[i]
		_marks_left[i].append(_car.global_transform * Vector3((-0.68 if i % 2 == 0 else 0.68), 0.04 - RIDE_M, -1.13 if i < 2 else 1.27))
		_slid[i].append(1 if _row[16 + i] > 1.2 else 0)
		if _marks_left[i].size() > MARKS:
			_marks_left[i].remove_at(0)
			_slid[i].remove_at(0)
	_draw_trail()
	# Follows where the car goes, not where it points: the slide shows.
	var goes := (-stands.z).rotated(up, -_row[5])
	_look = goes if _look == Vector3.ZERO else _look.slerp(goes, 1.0 - exp(-5.0 * delta)).normalized()
	var high := HIGH_M.any(func(part: Vector2) -> bool: return at >= part.x and at < part.y)
	if high:
		_camera.global_position = _car.global_position + Vector3.UP * 26.0 - Vector3(_look.x, 0.0, _look.z).normalized() * 9.0
		_camera.look_at(_car.global_position - _look * 1.5)
	else:
		_camera.global_position = _car.global_position - _look * 8.6 + Vector3.UP * 4.6
		_camera.look_at(_car.global_position + _look * 1.0 - Vector3.UP * 0.9)      # the car above the panel
	_panel.queue_redraw()


## Only where a tire slid.
func _draw_trail() -> void:
	_trail.clear_surfaces()
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for _i in range(3):
		_trail.surface_add_vertex(Vector3.ZERO)
	for i in range(4):
		for k in range(1, _marks_left[i].size()):
			if _slid[i][k] == 0:
				continue
			var from := _marks_left[i][k - 1]
			var to := _marks_left[i][k]
			var wide := (to - from).normalized().cross(Vector3.UP) * 0.08
			_trail.surface_set_color(Color(1.0, 0.55, 0.15) if i > 1 else Color(1.0, 0.9, 0.4))
			for corner: Vector3 in [from - wide, from + wide, to + wide, from - wide, to + wide, to - wide]:
				_trail.surface_add_vertex(corner)
	_trail.surface_end()
