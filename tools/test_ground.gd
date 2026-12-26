extends Node3D

## Shows recorded tests of the car on open, flat ground, one after the other. Nobody drives: the places come from the file.
## Args: --tests=file.json   [{"title", "note", "marks": [[x, y], ...], "log": [[t, x, y, heading, km/h, slip, turning, steer,
## gas, brake, g ahead, g sideways, load x4 (N), slide x4 (1 = 100 %), wheel speed x4 (m/s), gear, nose down, leaning left,
## hand brake (may be missing)], ...],
## "above": [x, y, height, heading of what is up in the picture] of a camera that looks straight down and stays there. "rev": [rpm per m/s in every gear] shows the engine. "arrows": show where the front wheels point and where the nose goes. "side": seen from the side. "edges": [[[x, y], ...], ...] (lines on the ground)}]   x ahead, y right, angles in rad.
## The body stands as the springs say, nothing is exaggerated.

const ZOOM: float = 2.4
const TAIL_S: float = 1.2
const STEERING_RATIO: float = 16.0
const RIDE_M: float = 0.31

var _tests: Array = []
var _which: int = -1
var _time: float = 0.0
var _row: PackedFloat32Array = []
var _car: Node3D = null      # the wheels stand on this, the body moves on it
var _body: Node3D = null
var _built: Dictionary = {}
var _marks: Node3D = null
var _camera: Camera3D = null
var _panel: Control = null
var _trail: ImmediateMesh = null
var _rolled: Array[float] = [0.0, 0.0, 0.0, 0.0]


func _ready() -> void:
	WorldSim.persistence_enabled = false
	WorldSim.auto_challenges_enabled = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tests="):
			_tests = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--tests=")))
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.8
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200, 1200)
	ground.mesh = plane
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nvarying vec3 w;\nvoid vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment() { vec2 g = abs(fract(w.xz / 10.0 - 0.5) - 0.5) * 10.0; ALBEDO = mix(vec3(0.17, 0.18, 0.2), vec3(0.42), 1.0 - smoothstep(0.05, 0.12, min(g.x, g.y))); ROUGHNESS = 0.95; }"
	var paint := ShaderMaterial.new()
	paint.shader = shader
	ground.material_override = paint
	add_child(ground)
	var spec := WorldSim.get_vehicle_by_id(&"ae86_fr")
	_built = ProceduralCarMesh.build_car_visuals(spec)
	_body = _built["root"]
	_car = Node3D.new()
	add_child(_car)
	_car.add_child(_body)
	for pivot: Node3D in _built["wheel_pivots"]:
		pivot.reparent(_car)
	(_built["headlight_rig"] as Node3D).visible = false
	_trail = ImmediateMesh.new()
	var lines := MeshInstance3D.new()
	lines.mesh = _trail
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.vertex_color_use_as_albedo = true
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	lines.material_override = black
	add_child(lines)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	_camera.current = true
	var layer := CanvasLayer.new()
	layer.transform = Transform2D(0.0, Vector2.ONE * ZOOM, 0.0, Vector2.ZERO)
	add_child(layer)
	_panel = Control.new()
	_panel.draw.connect(_draw_panel)
	layer.add_child(_panel)
	_next()


func _next() -> void:
	_which += 1
	if _which >= _tests.size():
		print("TESTS SHOWN")
		get_tree().quit()
		_which -= 1
		return
	_time = 0.0
	if _marks != null:
		_marks.queue_free()
	_marks = Node3D.new()
	add_child(_marks)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.17
	cone.height = 0.5
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color(1.0, 0.35, 0.05)
	cone.material = orange
	for at: Array in _tests[_which]["marks"]:
		var one := MeshInstance3D.new()
		one.mesh = cone
		one.position = Vector3(at[1], 0.25, -float(at[0]))
		_marks.add_child(one)


	for edge: Array in _tests[_which].get("edges", []):
		var line := ImmediateMesh.new()
		line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(edge.size() - 1):
			var from := Vector3(edge[i][1], 0.01, -float(edge[i][0]))
			var to := Vector3(edge[i + 1][1], 0.01, -float(edge[i + 1][0]))
			var wide := (to - from).normalized().cross(Vector3.UP) * 0.12
			for corner: Vector3 in [from - wide, from + wide, to + wide, from - wide, to + wide, to - wide]:
				line.surface_add_vertex(corner)
		line.surface_end()
		var shown := MeshInstance3D.new()
		shown.mesh = line
		var yellow := StandardMaterial3D.new()
		yellow.albedo_color = Color(1.0, 0.75, 0.1)
		yellow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		yellow.cull_mode = BaseMaterial3D.CULL_DISABLED
		shown.material_override = yellow
		_marks.add_child(shown)


func _read(time: float) -> PackedFloat32Array:
	var log: Array = _tests[_which]["log"]
	var step := float(log[1][0]) - float(log[0][0])
	var f := clampf((time - float(log[0][0])) / step, 0.0, log.size() - 1.001)
	var out := PackedFloat32Array()
	for i in range((log[0] as Array).size()):
		out.append(lerpf(log[int(f)][i], log[int(f) + 1][i], f - int(f)))
	return out


func _process(delta: float) -> void:
	if _which >= _tests.size():
		return
	var log: Array = _tests[_which]["log"]
	_time += delta
	if _time > float(log[-1][0]) + TAIL_S:
		_next()
		return
	_row = _read(_time)
	_car.position = Vector3(_row[2], RIDE_M, -_row[1])
	_car.rotation = Vector3(0.0, -_row[3], 0.0)
	_body.rotation = Vector3(-_row[25], 0.0, _row[26])
	(_built["tail_material"] as StandardMaterial3D).albedo_color = ProceduralCarMesh.BRAKE_LAMP_ON if _row[9] > 0.05 else ProceduralCarMesh.BRAKE_LAMP_OFF
	var pivots: Array = _built.get("wheel_pivots", [])
	var spinners: Array = _built.get("wheel_spinners", [])
	for i in range(pivots.size()):
		if i < 2:
			(pivots[i] as Node3D).rotation.y = -_row[7]
		_rolled[i] -= _row[20 + i] / RIDE_M * delta
		(spinners[i] as Node3D).rotation.x = _rolled[i]
	_draw_trail()
	var way := Vector3(sin(_row[3] + _row[5]), 0.0, -cos(_row[3] + _row[5]))
	var beside := Vector3(-way.z, 0.0, way.x)
	_camera.position = _car.position - way * 12.0 + beside * 2.0 + Vector3.UP * 10.0
	_camera.look_at(_car.position + way * 0.5)
	if _tests[_which].has("side"):      # from beside the car: how the body stands
		_camera.position = _car.position + beside * 13.5 + Vector3.UP * 1.4
		_camera.look_at(_car.position + Vector3.UP * 0.6)
	if _tests[_which].has("above"):     # a camera that stays where it is: the only one that shows how the whole car slides
		var over: Array = _tests[_which]["above"]
		_camera.position = Vector3(over[1], over[2], -float(over[0]))
		_camera.rotation = Vector3(-PI / 2.0, -float(over[3]), 0.0)
	_panel.queue_redraw()


## Where each wheel has been: white while it grips, black where it slid.
func _draw_trail() -> void:
	_trail.clear_surfaces()
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var log: Array = _tests[_which]["log"]
	var step := float(log[1][0]) - float(log[0][0])
	var last := mini(int(_time / step), log.size() - 1)
	for i in range(4):
		var before := Vector3.INF
		for k in range(maxi(last - 500, 0), last, 4):
			var r: Array = log[k]
			var ahead := 1.13 if i < 2 else -1.27
			var side := -0.68 if i % 2 == 0 else 0.68
			var at := Vector3(r[2] + ahead * sin(r[3]) + side * cos(r[3]), 0.035 if float(r[16 + i]) > 1.2 else 0.02, -(r[1] + ahead * cos(r[3]) - side * sin(r[3])))
			if before != Vector3.INF and before.distance_to(at) > 0.001:
				var beside := (at - before).normalized().cross(Vector3.UP) * 0.07
				_trail.surface_set_color(Color(0.02, 0.02, 0.02) if float(r[16 + i]) > 1.2 else Color(0.75, 0.75, 0.78))
				for corner: Vector3 in [before - beside, before + beside, at + beside, before - beside, at + beside, at - beside]:
					_trail.surface_add_vertex(corner)
			before = at
	if _tests[_which].has("above"):     # where the car was every 0.3 s, the nose in red
		for k in range(0, last, int(0.3 / step)):
			var r: Array = log[k]
			var corners: Array[Vector3] = []
			for spot: Vector2 in [Vector2(2.0, -0.8), Vector2(2.0, 0.8), Vector2(-2.1, 0.8), Vector2(-2.1, -0.8)]:
				corners.append(Vector3(r[2] + spot.x * sin(r[3]) + spot.y * cos(r[3]), 0.04, -(r[1] + spot.x * cos(r[3]) - spot.y * sin(r[3]))))
			for i in range(4):
				var next := corners[(i + 1) % 4]
				var thick := (next - corners[i]).normalized().cross(Vector3.UP) * (0.14 if i == 0 else 0.05)
				_trail.surface_set_color(Color(1.0, 0.2, 0.15) if i == 0 else Color(0.5, 0.9, 1.0))
				for corner: Vector3 in [corners[i] - thick, corners[i] + thick, next + thick, corners[i] - thick, next + thick, next - thick]:
					_trail.surface_add_vertex(corner)
	if _tests[_which].has("arrows"):      # from the front axle: yellow = where the wheels point, white = where the nose really goes
		var speed := _row[4] / 3.6
		var goes := atan2(speed * sin(_row[5]) + 1.13 * _row[6], speed * cos(_row[5])) if speed > 2.0 else _row[7]
		for arrow: Array in [[goes, Color.WHITE, 0.05], [_row[7], Color(1.0, 0.85, 0.0), 0.06]]:
			var way: float = _row[3] + arrow[0]
			var from := Vector3(_row[2] + 1.13 * sin(_row[3]), arrow[2], -(_row[1] + 1.13 * cos(_row[3])))
			var along := Vector3(sin(way), 0.0, -cos(way))
			var wide := along.cross(Vector3.UP) * 0.09
			_trail.surface_set_color(arrow[1])
			for corner: Vector3 in [from - wide, from + wide, from + along * 6.0 + wide, from - wide, from + along * 6.0 + wide, from + along * 6.0 - wide,
					from + along * 6.0 - wide * 4.0, from + along * 6.0 + wide * 4.0, from + along * 7.0]:
				_trail.surface_add_vertex(corner)
	if last < 5:
		for _i in range(3):
			_trail.surface_add_vertex(Vector3.ZERO)
	_trail.surface_end()


func _draw_panel() -> void:
	if _row.is_empty():
		return
	var size := _panel.get_viewport_rect().size / ZOOM
	var font := TougeUIStyle.FONT_BOLD
	_panel.draw_rect(Rect2(6, 8, size.x - 12, 148), Color(0, 0, 0, 0.6))
	_panel.draw_string(font, Vector2(16, 40), _tests[_which]["title"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 24, Color(1.0, 0.9, 0.3))
	_panel.draw_string(font, Vector2(16, 70), _tests[_which]["note"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 17, Color.WHITE)
	_panel.draw_string(font, Vector2(16, 102), "%d km/h   車身 %d°   橫向 %.2f g   %d 檔" % [int(_row[4]), int(roundf(absf(rad_to_deg(_row[5])))), absf(_row[11]), int(roundf(_row[24]))], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 21, Color.WHITE)
	if _tests[_which].has("rev"):       # what the engine turns, from the driven wheels
		var rpm: float = (_row[22] + _row[23]) / 2.0 * _tests[_which]["rev"][int(roundf(_row[24])) - 1]
		var pedal: float = 0.0
		if _row.size() > 29:            # with a clutch the engine turns for itself
			rpm = _row[28]
			pedal = _row[29]
		var full := size.x - 32.0
		_panel.draw_rect(Rect2(16, 144, full, 16), Color(0.1, 0.1, 0.12))
		_panel.draw_rect(Rect2(16, 144, full * clampf(rpm / 9000.0, 0.0, 1.0), 16), Color(1.0, 0.35, 0.25) if rpm > 7500.0 else Color(0.4, 0.8, 1.0))
		_panel.draw_string(font, Vector2(16, 186), "引擎 %d 轉%s" % [int(roundf(rpm / 50.0) * 50.0), ("　離合器踩下" if pedal > 0.5 else "") + ("" if _row.size() < 31 or _row[30] < 0.0 else ("　手抓住" if _row[30] > 0.5 else "　手放開"))], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 24, Color.WHITE)
	_panel.draw_string(font, Vector2(16, 132), "%s %.1f°   往%s傾 %.1f°   （算出來的）" % ["點頭" if _row[25] >= 0.0 else "車尾下沉", absf(rad_to_deg(_row[25])), "左" if _row[26] >= 0.0 else "右", absf(rad_to_deg(_row[26]))], HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 21, Color(0.6, 1.0, 0.7))
	var top := size.y - 262.0
	_panel.draw_rect(Rect2(6, top - 8, size.x - 12, 262), Color(0, 0, 0, 0.6))
	var wide := size.x - 130.0
	_draw_row("油門", top, 0.0, _row[8], Color(0.4, 1.0, 0.4), wide)
	_draw_row("手煞車" if _row.size() > 27 and _row[27] > 0.05 else "煞車", top + 30, 0.0, _row[9], Color(1.0, 0.25, 0.2), wide)
	_draw_row("方向盤", top + 60, 0.5, 0.5 + clampf(rad_to_deg(_row[7]) * STEERING_RATIO / 576.0, -1.0, 1.0) * 0.5, Color(1.0, 0.9, 0.3), wide)
	_panel.draw_line(Vector2(100 + wide * 0.5, top + 58), Vector2(100 + wide * 0.5, top + 86), Color.WHITE, 2.0)
	# The four wheels from above: the bigger the disc the more weight on it, the colour is what it does.
	for i in range(4):
		var at := Vector2(size.x * (0.34 if i % 2 == 0 else 0.66), top + (128 if i < 2 else 204))
		var use := _row[16 + i]
		var stands := _row[20 + i] < 0.5 and _row[4] > 6.0
		var colour := Color(1.0, 0.25, 0.2) if stands else (Color(0.3, 0.8, 1.0) if use < 0.95 else (Color(0.4, 1.0, 0.4) if use < 1.2 else Color(1.0, 0.55, 0.15)))
		_panel.draw_circle(at, 9.0 + 26.0 * sqrt(maxf(_row[12 + i], 0.0) / 5000.0), colour)
		_panel.draw_string(font, at + Vector2(-60, 7), "%d" % int(roundf(_row[12 + i] / 9.81)), HORIZONTAL_ALIGNMENT_CENTER, 120, 19, Color.BLACK)
		_panel.draw_string(font, at + Vector2(-130 if i % 2 == 0 else 42, 7), "抱死" if stands else ("抓地" if use < 0.95 else ("極限" if use < 1.2 else _name_slide(i))), HORIZONTAL_ALIGNMENT_RIGHT if i % 2 == 0 else HORIZONTAL_ALIGNMENT_LEFT, 88, 19, colour)
	_panel.draw_string(font, Vector2(size.x * 0.5 - 60, top + 171), "公斤", HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Color.WHITE)


## A tire past its limit slides because the wheel turns too fast, too slowly, or because it points too far across.
func _name_slide(i: int) -> String:
	var road := _row[4] / 3.6 * cos(_row[5])
	if i > 1 and absf(_row[5]) < 1.2 and _row[20 + i] > road * 1.10 + 0.3:
		return "空轉"
	return "拖滑" if _row[9] > 0.05 and _row[20 + i] < road * 0.85 else "側滑"


func _draw_row(title: String, top: float, from: float, to: float, colour: Color, wide: float) -> void:
	_panel.draw_rect(Rect2(100, top, wide, 24), Color(0, 0, 0, 0.55))
	_panel.draw_rect(Rect2(100 + wide * minf(from, to), top, wide * absf(to - from), 24), colour)
	_panel.draw_string(TougeUIStyle.FONT_BOLD, Vector2(14, top + 19), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19)
