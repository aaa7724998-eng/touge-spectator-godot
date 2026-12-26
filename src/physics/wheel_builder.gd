class_name WheelBuilder
extends RefCounted

## A wheel that looks towards +x: tire, rim with spokes, and the brake disc behind them (three surfaces).

const ROUND: int = 24

static var _built: Dictionary = {}


static func build(radius: float, spokes: int) -> ArrayMesh:
	var key := "%.3f/%d" % [radius, spokes]
	if _built.has(key):
		return _built[key]
	var rim := radius * 0.70
	var mesh := ArrayMesh.new()
	# x across the wheel, y from the hub outwards
	_add_lathe(mesh, [Vector2(-0.100, rim), Vector2(-0.108, radius * 0.90), Vector2(-0.090, radius), Vector2(0.090, radius), Vector2(0.108, radius * 0.90), Vector2(0.100, rim)], PackedVector3Array())
	_add_lathe(mesh, [Vector2(0.100, rim), Vector2(0.106, rim * 0.96), Vector2(0.092, rim * 0.90), Vector2(-0.02, rim * 0.86)], _make_spokes(rim, spokes))
	_add_lathe(mesh, [Vector2(0.004, radius * 0.50), Vector2(0.004, 0.0)], PackedVector3Array())
	_built[key] = mesh
	return mesh


static func _make_spokes(rim: float, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var foot := lerpf(0.060, 0.034, clampf((count - 5) / 4.0, 0.0, 1.0))
	var mesh_wheel := count >= 12      # so many are a mesh: thin ones that lean left and right by turns and cross
	if mesh_wheel:
		foot = 0.017
	for k in range(count):
		var turn := Basis(Vector3.RIGHT, k * TAU / count)
		var a := Vector3(0.072, 0.02, 0.0)         # hub
		var b := Vector3(0.094, rim * 0.92, 0.0)   # rim
		if mesh_wheel:
			var lean := (1.3 if k % 2 == 0 else -1.3) * TAU / count
			a = Vector3(0.072, 0.045, 0.0).rotated(Vector3.RIGHT, -lean)
			b = b.rotated(Vector3.RIGHT, lean)
		var w := Vector3(0.0, 0.0, foot * 0.62)
		var v := Vector3(0.0, 0.0, foot * 0.44)
		var back := Vector3(-0.045, 0.0, 0.0)
		_add_face(out, turn, [a - w, b - v, b + v, a + w])
		_add_face(out, turn, [a - w + back, b - v + back, b - v, a - w])
		_add_face(out, turn, [a + w, b + v, b + v + back, a + w + back])
	for k in range(12):   # hub cap
		var p := Vector3(0.078, cos(k * TAU / 12) * 0.045, sin(k * TAU / 12) * 0.045)
		var q := Vector3(0.078, cos((k + 1) * TAU / 12) * 0.045, sin((k + 1) * TAU / 12) * 0.045)
		out.append_array([Vector3(0.084, 0, 0), q, p])
	return out


static func _add_face(out: PackedVector3Array, turn: Basis, c: Array) -> void:
	for i: int in [0, 2, 1, 0, 3, 2]:
		out.append(turn * (c[i] as Vector3))


static func _add_lathe(mesh: ArrayMesh, profile: Array, extra: PackedVector3Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in range(profile.size() - 1):
		for k in range(ROUND):
			var c: Array[Vector3] = []
			for spot: Array in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
				var p: Vector2 = profile[spot[0]]
				var angle: float = spot[1] * TAU / ROUND
				c.append(Vector3(p.x, cos(angle) * p.y, sin(angle) * p.y))
			for j: int in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(c[j])
	for p in extra:
		tool.add_vertex(p)
	tool.generate_normals()
	tool.commit(mesh)
