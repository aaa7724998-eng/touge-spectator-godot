class_name MountainScenery
extends RefCounted

## What stands beside the road. Every pass has its own trees and season. Props are gathered per stretch of road, so
## that the phone only draws the stretch around the cars.

const CHUNK_SAMPLES: int = 120        # 240 m, like the road itself
const HAIRPIN_VIEW: int = 15        # samples (30 m) before and after a hairpin that keep a low hedge on the inside
const LAMP_EVERY_M: float = 42.0
const SEA_Y: float = 20.0             # the lowest road lies at 36
const SEE_PROPS_M: float = 420.0
const SEE_SMALL_M: float = 190.0

## trees: what grows (kind -> share). leaves: how many lie on the road.
const LOOKS: Dictionary = {
	&"akina": {"trees": {"pine": 0.8, "broad": 0.2}, "leaf": Color(0.10, 0.17, 0.07), "ground": Color(0.050, 0.075, 0.045), "ground_two": Color(0.095, 0.085, 0.050), "leaves": 0.12, "leaf_road": Color(0.30, 0.22, 0.08), "density": 0.80},
	&"myogi": {"trees": {"pine": 0.35, "broad": 0.30, "rock": 0.35}, "leaf": Color(0.16, 0.17, 0.06), "ground": Color(0.080, 0.080, 0.075), "ground_two": Color(0.13, 0.12, 0.11), "leaves": 0.10, "leaf_road": Color(0.30, 0.24, 0.10), "density": 0.70},
	&"usui": {"trees": {"cedar": 0.85, "broad": 0.15}, "leaf": Color(0.07, 0.15, 0.07), "ground": Color(0.040, 0.065, 0.040), "ground_two": Color(0.060, 0.070, 0.040), "leaves": 0.35, "leaf_road": Color(0.26, 0.17, 0.07), "density": 0.95},
	&"akagi": {"trees": {"birch": 0.6, "pine": 0.4}, "leaf": Color(0.36, 0.27, 0.06), "ground": Color(0.090, 0.080, 0.045), "ground_two": Color(0.130, 0.105, 0.055), "leaves": 0.25, "leaf_road": Color(0.58, 0.40, 0.08), "density": 0.70},
	&"irohazaka": {"trees": {"maple": 0.7, "pine": 0.3}, "leaf": Color(0.50, 0.085, 0.030), "ground": Color(0.100, 0.055, 0.035), "ground_two": Color(0.150, 0.070, 0.035), "leaves": 0.75, "leaf_road": Color(0.62, 0.17, 0.05), "density": 0.85},
	&"shionari": {"trees": {"pine": 0.35, "broad": 0.30, "rock": 0.35}, "leaf": Color(0.10, 0.16, 0.08), "ground": Color(0.085, 0.080, 0.065), "ground_two": Color(0.055, 0.085, 0.045), "leaves": 0.03, "leaf_road": Color(0.30, 0.24, 0.10), "density": 0.55, "sea": true},
	&"shimonaki": {"trees": {"snowy": 0.75, "bare": 0.25}, "leaf": Color(0.42, 0.48, 0.58), "ground": Color(0.36, 0.41, 0.52), "ground_two": Color(0.22, 0.25, 0.32), "leaves": 0.0, "leaf_road": Color(0.6, 0.6, 0.6), "density": 0.85, "snow": true},
	&"shomaru": {"trees": {"cedar": 0.7, "broad": 0.3}, "leaf": Color(0.13, 0.19, 0.06), "ground": Color(0.050, 0.065, 0.035), "ground_two": Color(0.085, 0.070, 0.040), "leaves": 0.30, "leaf_road": Color(0.34, 0.24, 0.09), "density": 0.95},
	&"tsubaki": {"trees": {"camellia": 0.55, "broad": 0.30, "pine": 0.15}, "leaf": Color(0.07, 0.16, 0.06), "ground": Color(0.085, 0.095, 0.045), "ground_two": Color(0.140, 0.125, 0.060), "leaves": 0.35, "leaf_road": Color(0.62, 0.08, 0.10), "density": 0.65},
}

## The skyline. peak: which way it stands (radians), how high, how wide; jag: rocks instead of ridges; town: how many
## lights there are down in the valley.
const SKIES: Dictionary = {
	&"akina": {"peak": Vector3(0.0, 0.30, 0.55), "town": 1.0},              # the little Fuji of Haruna
	&"myogi": {"peak": Vector3(0.9, 0.12, 1.2), "jag": 1.0, "town": 0.6},
	&"usui": {"peak": Vector3(2.4, 0.10, 1.4), "jag": 0.25, "town": 0.35},
	&"akagi": {"peak": Vector3(-2.2, 0.20, 1.1), "town": 1.0},
	&"irohazaka": {"peak": Vector3(0.6, 0.36, 0.85), "town": 0.5},          # Nantai
	&"shionari": {"peak": Vector3(2.0, 0.08, 1.2), "town": 0.0},
	&"shimonaki": {"peak": Vector3(1.4, 0.24, 0.9), "jag": 0.35, "town": 0.3, "snow": 1.0},
	&"shomaru": {"peak": Vector3(-0.8, 0.12, 1.0), "town": 0.7},
	&"tsubaki": {"peak": Vector3(2.7, 0.42, 0.62), "town": 0.8, "snow": 0.7},   # Fuji itself
}


## Everything the sky shader wants to know about this pass.
static func dress_sky(sky: ShaderMaterial, track_id: StringName) -> void:
	var own: Dictionary = SKIES.get(track_id, {})
	sky.set_shader_parameter("ridge_seed", float(hash(String(track_id)) % 97))
	sky.set_shader_parameter("peak", own.get("peak", Vector3(0.0, 0.0, 1.0)))
	sky.set_shader_parameter("jag", own.get("jag", 0.0))
	sky.set_shader_parameter("town", own.get("town", 0.5))
	sky.set_shader_parameter("snow", own.get("snow", 0.0))


var trees: Array[Transform3D] = []      # everything tall that was planted; what kind: tree_boxes
var tree_boxes: Array[AABB] = []

var _road: TrackQueryService
var _root: Node3D
var _slope_edge: Callable      # (sample, side) -> outer end of the hillside
var _is_on_road: Callable      # (position, margin) -> bool
var _look: Dictionary
var _rng := RandomNumberGenerator.new()
var _meshes: Dictionary = {}
var _materials: Dictionary = {}


## How brightly the street lamps shine on a car (the same lamps as in street_lamps.gdshaderinc).
static func get_lamp_light(road: TrackQueryService, progress_m: float, lateral_m: float) -> float:
	if road == null:
		return 0.0
	var top_down := road.active_direction == RaceRule.Direction.DOWNHILL
	var along := progress_m if top_down else road.total_length_m - progress_m
	var lateral := lateral_m if top_down else -lateral_m
	var nearest := int(roundf(along / LAMP_EVERY_M))
	var sum := 0.0
	for which in [nearest - 1, nearest, nearest + 1]:
		var side := 1.0 if posmod(which, 2) == 0 else -1.0
		var off := Vector3(along - which * LAMP_EVERY_M, lateral - side * 3.4, 5.2)
		var d2 := off.length_squared()
		sum += 900.0 / (d2 * d2 * 0.02 + d2 * 6.0)
	return minf(sum * 0.16, 0.9)


static func get_look(track_id: StringName) -> Dictionary:
	return LOOKS.get(track_id, LOOKS[&"akina"])


func build(root: Node3D, track_id: StringName, road: TrackQueryService, slope_edge: Callable, is_on_road: Callable) -> void:
	_root = root
	_road = road
	_slope_edge = slope_edge
	_is_on_road = is_on_road
	_look = get_look(track_id)
	_rng.seed = hash(String(track_id))
	_make_kit()
	var count := road.get_sample_count()
	for from in range(0, count - 1, CHUNK_SAMPLES):
		_dress(from, mini(from + CHUNK_SAMPLES, count - 1))
	Landmarks.new().build(root, track_id, road, _is_hill, is_on_road)
	if _look.get("sea", false):
		_pour_sea()
	if _look.get("snow", false):
		_root.add_child(Snowfall.new())


func _pour_sea() -> void:
	var middle: Vector3 = _road.get_downhill_sample(_road.get_sample_count() / 2)["pos"]
	var water := PlaneMesh.new()
	water.size = Vector2(9000.0, 9000.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/night_sea.gdshader")
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = water
	sea.material_override = mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position = Vector3(middle.x, SEA_Y, middle.z)
	_root.add_child(sea)


## The mountain side of the road has a wall, the valley side a rail.
func _is_hill(i: int, side: float) -> bool:
	var s := _road.get_downhill_sample(i)
	return (_slope_edge.call(i, side) as Vector3).y - (s["pos"] as Vector3).y > 1.2


func _dress(from: int, to: int) -> void:
	var props: Dictionary = {}
	for kind: String in _meshes:
		props[kind] = [] as Array[Transform3D]
	var middle: Vector3 = _road.get_downhill_sample((from + to) / 2)["pos"]
	for i in range(from, to):
		var s := _road.get_downhill_sample(i)
		var pos: Vector3 = s["pos"]
		var right: Vector3 = s["right"]
		var ahead: Vector3 = s["tangent"]
		var half := float(s["width"]) * 0.5
		var curv := float(s["curvature"])
		if i % 21 == 0:
			var side := 1.0 if (i / 21) % 2 == 0 else -1.0
			var foot := pos + right * (half + 0.55) * side - middle
			var turned := Basis(right * -side, Vector3.UP, (right * -side).cross(Vector3.UP).normalized())
			props["lamp"].append(Transform3D(turned, foot))
			props["bulb"].append(Transform3D(turned, foot))
		for side: float in [-1.0, 1.0]:
			var edge := pos + right * half * side
			var hill := _is_hill(i, side)
			if not hill and i % 2 == 0:
				props["post"].append(Transform3D(Basis(right, Vector3.UP, -ahead), edge + right * side * 0.12 - middle))
				if i % 10 == 0:
					props["reflector"].append(Transform3D(Basis(right, Vector3.UP, -ahead), edge + right * side * 0.12 + Vector3.UP * 0.95 - middle))
			if i % 2 == 0:
				_plant(props, i, side, edge, hill, middle)
		if absf(curv) > 0.018 and i % 4 == 0:
			var outside := -signf(curv)
			var up := 2.05 if _is_hill(i, outside) else 1.30
			var face := Basis(-ahead * signf(curv), Vector3.UP, right * outside)   # x along the arrows
			props["arrow"].append(Transform3D(face, pos + right * (half + 0.30) * outside + Vector3.UP * up - middle))
		if absf(curv) > 0.045 and i % 24 == 12:
			var outside := -signf(curv)
			props["mirror"].append(Transform3D(Basis(right * outside, Vector3.UP, (right * outside).cross(Vector3.UP).normalized()), pos + right * (half + 0.75) * outside - middle))
		if absf(curv) > 0.035:
			_gather_people(props, i, half, middle)
	for kind: String in props:
		_place(kind, props[kind], middle)


## Trees there would stand between the camera and the best part of the race.
func _is_inside_hairpin(i: int, side: float) -> bool:
	for step in range(-HAIRPIN_VIEW, HAIRPIN_VIEW + 1, 3):
		var k := clampi(i + step, 0, _road.get_sample_count() - 1)
		if float(_road.get_downhill_sample(k)["curvature"]) * side > 0.030:
			return true
	return false


func _plant(props: Dictionary, i: int, side: float, edge: Vector3, hill: bool, middle: Vector3) -> void:
	var open_view := _is_inside_hairpin(i, side)
	for _try in range(2):
		if _rng.randf() > float(_look["density"]) * (0.62 if hill else 0.45):
			continue
		var share := _rng.randf_range(0.10 if hill else 0.16, 0.98)
		var top := edge + (Vector3.UP * 1.5 if hill else Vector3.ZERO)
		var foot := top.lerp(_slope_edge.call(i, side), share)
		if _is_on_road.call(foot, 3.0):
			continue
		var pick := _rng.randf()
		var chosen := "pine"
		for kind: String in _look["trees"]:
			chosen = kind
			pick -= float(_look["trees"][kind])
			if pick <= 0.0:
				break
		if open_view:
			chosen = "bush"
		var size := _rng.randf_range(0.70, 1.35)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.9, 1.25), size))
		props[chosen].append(Transform3D(basis, foot - Vector3.UP * 0.4 - middle))
		if chosen != "bush":
			trees.append(Transform3D(basis, foot - Vector3.UP * 0.4))
			tree_boxes.append((_meshes[chosen] as Mesh).get_aabb())
	if _rng.randf() < 0.5:
		var near := (edge + (Vector3.UP * 1.5 if hill else Vector3.ZERO)).lerp(_slope_edge.call(i, side), _rng.randf_range(0.03, 0.30))
		if not _is_on_road.call(near, 0.8):
			var size := _rng.randf_range(0.6, 1.4)
			props["bush"].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.8, size)), near - middle))


## Hairpins are where people come to watch, on the wall if there is one.
func _gather_people(props: Dictionary, i: int, half: float, middle: Vector3) -> void:
	var s := _road.get_downhill_sample(i)
	for side: float in [-1.0, 1.0]:
		if not _is_hill(i, side) or _rng.randf() > 0.42:
			continue
		var edge: Vector3 = s["pos"] + s["right"] * (half + 0.2) * side + Vector3.UP * 1.5
		var outer: Vector3 = _slope_edge.call(i, side)
		var spot := edge.lerp(outer, clampf(_rng.randf_range(0.3, 1.6) / maxf(edge.distance_to(outer), 1.0), 0.0, 0.6))
		if _is_on_road.call(spot, 0.4):
			continue
		var size := _rng.randf_range(0.92, 1.06)
		var turned := Basis(Vector3.UP, atan2(s["right"].x * side, s["right"].z * side) + _rng.randf_range(-0.5, 0.5)).scaled(Vector3(size, size, size))
		props["person_%d" % _rng.randi_range(0, 2)].append(Transform3D(turned, spot - middle))


func _place(kind: String, spots: Array, middle: Vector3) -> void:
	if spots.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _meshes[kind]
	many.instance_count = spots.size()
	for i in range(spots.size()):
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.name = kind.capitalize().replace(" ", "")
	node.multimesh = many
	node.position = middle
	node.material_override = _materials[kind]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEE_SMALL_M if kind in ["bush", "post", "reflector", "person_0", "person_1", "person_2"] else SEE_PROPS_M
	if kind == "bulb":
		node.visibility_range_end = 0.0   # a chain of lamps up the mountain, seen from anywhere
	_root.add_child(node)


# --- The kit ---------------------------------------------------------------------------------------------

func _make_kit() -> void:
	var grown := StandardMaterial3D.new()
	grown.vertex_color_use_as_albedo = true
	grown.vertex_color_is_srgb = false
	grown.roughness = 0.95
	grown.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var leaf: Color = _look["leaf"]
	_add("pine", _make_conifer(4, 7.6, 2.1, Color(0.035, 0.085, 0.055)), grown)
	_add("cedar", _make_conifer(6, 12.5, 1.7, Color(0.030, 0.075, 0.045)), grown)
	_add("broad", _make_leafy(leaf, Color(0.075, 0.055, 0.040), 3.0, 1.0), grown)
	_add("maple", _make_leafy(leaf, Color(0.075, 0.050, 0.040), 2.6, 1.15), grown)
	_add("camellia", _make_leafy(leaf, Color(0.075, 0.055, 0.040), 1.7, 0.95, Color(0.75, 0.06, 0.10)), grown)
	_add("birch", _make_leafy(leaf, Color(0.46, 0.46, 0.43), 4.2, 0.75), grown)
	_add("rock", _make_rock(), grown)
	_add("snowy", _make_conifer(5, 9.0, 1.9, Color(0.24, 0.31, 0.38)), grown)
	_add("bare", _make_bare_tree(), grown)
	_add("bush", _make_blob(Vector3(0.0, 0.25, 0.0), Vector3(0.75, 0.55, 0.75), leaf.lerp(Color(0.05, 0.09, 0.04), 0.5), 3), grown)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.34, 0.36, 0.38)
	steel.roughness = 0.6
	_add("lamp", _make_lamp_post(), steel)
	var post := BoxMesh.new()
	post.size = Vector3(0.10, 1.4, 0.10)
	_add("post", post, steel)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(2.6, 1.72, 0.72)
	var bulb := BoxMesh.new()
	bulb.size = Vector3(0.62, 0.08, 0.24)
	_add("bulb", _shift(bulb, Vector3(1.55, 6.24, 0.0)), glow)
	var dot := StandardMaterial3D.new()
	dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.albedo_color = Color(1.25, 0.62, 0.14)
	var disc := BoxMesh.new()
	disc.size = Vector3(0.10, 0.10, 0.06)
	_add("reflector", disc, dot)

	var arrows := ShaderMaterial.new()
	arrows.shader = preload("res://shaders/arrow_board.gdshader")
	var board := QuadMesh.new()
	board.size = Vector2(1.25, 0.55)
	_add("arrow", board, arrows)
	_add("mirror", _make_mirror(), grown)
	for k in range(3):
		_add("person_%d" % k, _make_person(k), grown)


func _add(kind: String, mesh: Mesh, material: Material) -> void:
	_meshes[kind] = mesh
	_materials[kind] = material


static func _shift(mesh: PrimitiveMesh, by: Vector3) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.append_from(mesh, 0, Transform3D(Basis.IDENTITY, by))
	return tool.commit()


static func _paint_in(tool: SurfaceTool, mesh: PrimitiveMesh, place: Transform3D, low: Color, high: Color, rough: float = 0.0) -> void:
	var data := mesh.get_mesh_arrays()
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var bottom := INF
	var top := -INF
	for p in points:
		bottom = minf(bottom, p.y)
		top = maxf(top, p.y)
	if rough > 0.0:
		# Pushed in and out, so that a ball becomes a heap of leaves with faces of its own.
		for i in range(points.size()):
			var key := Vector3i((points[i] * 100.0).round())
			points[i] *= 1.0 + (float(posmod(hash(key), 1000)) / 500.0 - 1.0) * rough
		for t in range(0, order.size(), 3):
			var n := (points[order[t + 2]] - points[order[t]]).cross(points[order[t + 1]] - points[order[t]])
			n = (place.basis.inverse().transposed() * n).normalized()
			for k in range(3):
				var p := points[order[t + k]]
				tool.set_color(low.lerp(high, clampf((p.y - bottom) / maxf(top - bottom, 0.001), 0.0, 1.0)))
				tool.set_normal(n)
				tool.add_vertex(place * p)
		return
	for i in order:
		tool.set_color(low.lerp(high, (points[i].y - bottom) / maxf(top - bottom, 0.001)))
		tool.set_normal((place.basis.inverse().transposed() * normals[i]).normalized())
		tool.add_vertex(place * points[i])


static func _make_cylinder(low: float, high: float, tall: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = low
	mesh.top_radius = high
	mesh.height = tall
	mesh.radial_segments = sides
	mesh.rings = 0
	return mesh


static func _make_conifer(tiers: int, tall: float, reach: float, green: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.060, 0.042, 0.030)
	_paint_in(tool, _make_cylinder(0.17, 0.12, tall * 0.35, 5), Transform3D(Basis.IDENTITY, Vector3.UP * tall * 0.17), trunk, trunk)
	for k in range(tiers):
		var t := float(k) / tiers
		var cone := _make_cylinder(reach * (1.0 - t * 0.78), 0.03, tall * (0.80 / tiers + 0.17), 7)
		cone.cap_top = false
		var lean := Basis(Vector3.UP, k * 0.7).rotated(Vector3.RIGHT, 0.05 * (1 if k % 2 == 0 else -1))
		_paint_in(tool, cone, Transform3D(lean, Vector3.UP * tall * (0.24 + 0.74 * t + 0.05)), green * 0.45, green * 1.35)
	return tool.commit()


static func _make_leafy(leaf: Color, bark: Color, trunk_m: float, spread: float, blossom: Color = Color.TRANSPARENT) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_paint_in(tool, _make_cylinder(0.15, 0.09, trunk_m + 1.2, 5), Transform3D(Basis.IDENTITY, Vector3.UP * (trunk_m + 1.2) * 0.5), bark, bark)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in range(6):
		var angle := k * TAU / 5.0
		var off := Vector3(cos(angle), 0.0, sin(angle)) * (1.15 * spread if k < 5 else 0.0)
		var blob := SphereMesh.new()
		blob.radius = rng.randf_range(1.0, 1.35) * spread
		blob.height = blob.radius * 1.6
		blob.radial_segments = 6
		blob.rings = 3
		var shade := rng.randf_range(0.8, 1.2)
		_paint_in(tool, blob, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), off + Vector3.UP * (trunk_m + rng.randf_range(0.5, 1.1) + (1.3 if k == 5 else 0.0))), leaf * 0.35 * shade, leaf * 1.25 * shade, 0.22)
	if blossom.a > 0.0:
		for k in range(26):
			var dot := BoxMesh.new()
			dot.size = Vector3(0.24, 0.24, 0.24)
			var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.2, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			_paint_in(tool, dot, Transform3D(Basis(Vector3(1, 1, 0).normalized(), k), Vector3.UP * (trunk_m + 1.2) + way * Vector3(2.1, 1.7, 2.1) * spread), blossom, blossom * 1.4)
	return tool.commit()


static func _make_blob(at: Vector3, size: Vector3, color: Color, count: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(count):
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 6
		ball.rings = 2
		var off := Vector3(cos(k * 2.1), 0.0, sin(k * 2.1)) * 0.35 if k > 0 else Vector3.ZERO
		_paint_in(tool, ball, Transform3D(Basis.IDENTITY.scaled(size * (1.0 - k * 0.15) * 1.6), at + off), color * 0.35, color * 1.2)
	return tool.commit()


static func _make_bare_tree() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.34, 0.34, 0.34)
	_paint_in(tool, _make_cylinder(0.14, 0.03, 7.0, 5), Transform3D(Basis.IDENTITY, Vector3.UP * 3.5), bark, bark)
	for k in range(9):
		var lean := Basis(Vector3.UP, k * 2.4) * Basis(Vector3.BACK, -0.95)
		var tall := 2.3 - k * 0.15
		_paint_in(tool, _make_cylinder(0.05, 0.012, tall, 4), Transform3D(lean, Vector3.UP * (2.2 + k * 0.5) + lean * Vector3.UP * tall * 0.5), bark, bark * 1.5)
	return tool.commit()


static func _make_rock() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spot: Array in [[Vector3(0, 1.6, 0), 1.7, 4.4], [Vector3(1.3, 0.9, 0.5), 1.2, 2.6], [Vector3(-1.0, 0.7, -0.7), 1.3, 2.0]]:
		_paint_in(tool, _make_cylinder(spot[1], spot[1] * 0.35, spot[2], 5), Transform3D(Basis(Vector3(0.2, 1, 0.1).normalized(), spot[1] * 3.0), spot[0]), Color(0.040, 0.040, 0.040), Color(0.125, 0.120, 0.110))
	return tool.commit()


static func _make_lamp_post() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.append_from(_make_cylinder(0.09, 0.055, 6.1, 6), 0, Transform3D(Basis.IDENTITY, Vector3.UP * 3.05))
	tool.append_from(_make_cylinder(0.05, 0.045, 1.75, 5), 0, Transform3D(Basis(Vector3.BACK, -PI * 0.5 + 0.13), Vector3(0.82, 6.18, 0.0)))
	var head := BoxMesh.new()
	head.size = Vector3(0.78, 0.10, 0.30)
	tool.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(1.55, 6.32, 0.0)))
	return tool.commit()


## The orange mirror that stands on every blind bend.
static func _make_mirror() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var orange := Color(0.85, 0.26, 0.03)
	_paint_in(tool, _make_cylinder(0.045, 0.045, 3.2, 6), Transform3D(Basis.IDENTITY, Vector3.UP * 1.6), orange, orange)
	var flat := Basis(Vector3.BACK, PI * 0.5 + 0.12)
	_paint_in(tool, _make_cylinder(0.48, 0.48, 0.07, 14), Transform3D(flat, Vector3(-0.06, 3.1, 0.0)), orange, orange)
	_paint_in(tool, _make_cylinder(0.42, 0.42, 0.02, 14), Transform3D(flat, Vector3(-0.11, 3.105, 0.0)), Color(0.20, 0.25, 0.36), Color(0.45, 0.52, 0.68))
	return tool.commit()


## Somebody in a jacket, seen from a car at 80: 0 stands, 1 holds up a phone, 2 cheers.
static func _make_person(pose: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jacket: Color = [Color(0.10, 0.13, 0.30), Color(0.42, 0.07, 0.06), Color(0.50, 0.46, 0.36)][pose]
	var trousers := Color(0.035, 0.040, 0.060)
	var skin := Color(0.50, 0.34, 0.25)
	for side: float in [-1.0, 1.0]:
		_paint_in(tool, _make_cylinder(0.065, 0.085, 0.82, 5), Transform3D(Basis.IDENTITY, Vector3(0.10 * side, 0.41, 0.0)), trousers, trousers)
		var arm := Transform3D(Basis(Vector3.BACK, 0.18 * side), Vector3(0.25 * side, 1.12, 0.0))
		if pose == 2:
			arm = Transform3D(Basis(Vector3.BACK, -0.35 * side), Vector3(0.30 * side, 1.66, 0.0))
		elif pose == 1:
			arm = Transform3D(Basis(Vector3.RIGHT, 1.25), Vector3(0.16 * side, 1.40, -0.26))
		_paint_in(tool, _make_cylinder(0.05, 0.055, 0.60, 5), arm, jacket, jacket)
	_paint_in(tool, _make_cylinder(0.16, 0.21, 0.62, 7), Transform3D(Basis.IDENTITY, Vector3.UP * 1.12), jacket * 0.7, jacket * 1.2)
	var head := SphereMesh.new()
	head.radius = 0.115
	head.height = 0.26
	head.radial_segments = 8
	head.rings = 4
	_paint_in(tool, head, Transform3D(Basis.IDENTITY, Vector3.UP * 1.60), skin, Color(0.03, 0.025, 0.025))
	if pose == 1:
		var phone := BoxMesh.new()
		phone.size = Vector3(0.16, 0.09, 0.02)
		_paint_in(tool, phone, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.52, -0.54)), Color(3.0, 3.3, 4.0), Color(3.0, 3.3, 4.0))
	return tool.commit()
