class_name TougeTrackBuilder
extends Node3D

@export var track_data: TougeTrackData

var centerline_path: Path3D = null
var query_service: TrackQueryService = null
var trackside_cameras: Array[Dictionary] = []

var _slope_edges: PackedVector3Array = PackedVector3Array()

const SLOPE_REACH_M: float = 28.0
const WALL_HEIGHT_M: float = 1.15
const WALL_COLLISION_HEIGHT_M: float = 5.0   # invisible above the rail: nobody leaves the road
const GATE_CELL_M: float = 0.9
const GATE_HEIGHT_M: float = 6.4
const WALL_THICKNESS_M: float = 0.45
const ROAD_SHADER := preload("res://shaders/road_asphalt_touge.gdshader")


func build_track(data: TougeTrackData) -> TrackQueryService:
	track_data = data
	for child in get_children():
		child.queue_free()
	trackside_cameras.clear()

	centerline_path = Path3D.new()
	centerline_path.name = "CenterlinePath"
	centerline_path.curve = _generate_akina_curve()
	add_child(centerline_path)

	query_service = TrackQueryService.new()
	query_service.name = "TrackQueryService"
	add_child(query_service)
	query_service.bake_from_curve(centerline_path.curve, track_data)

	_compute_slope_edges()
	_build_road_and_walls()
	_build_scenery_multimeshes()
	_build_finish_gates()
	_build_valley_lights()
	_build_trackside_camera_markers()
	return query_service


## Akina, top to bottom: [sector_index, length_m, radius_m (+ right, - left, 0 straight), grade].
## Real switchbacks (R 12-15 m, 35-50 km/h) next to genuinely fast bends, and a road that
## dives, flattens and climbs instead of falling at one constant rate.
## Sector start/end distances in akina_pass.tres must match these lengths (checked by the tests).
const AKINA_SEGMENTS: Array = [
	# Opening straight: flat grid, then the road tips over the edge
	[0, 110.0, 0.0, -0.02],
	[0, 130.0, 0.0, -0.11],
	# Fast sweepers with a dip and a climb in the middle
	[1, 120.0, 135.0, -0.09],
	[1, 50.0, 0.0, -0.10],
	[1, 130.0, -115.0, 0.05],
	[1, 60.0, 0.0, -0.03],
	# Cliffside S-bends, tightening
	[2, 60.0, 62.0, -0.12],
	[2, 24.0, 0.0, -0.12],
	[2, 62.0, -50.0, -0.10],
	[2, 24.0, 0.0, -0.09],
	[2, 52.0, 42.0, -0.07],
	[2, 78.0, 0.0, -0.10],
	# Five consecutive hairpins joined by steep legs
	[3, 37.0, -13.5, -0.05],
	[3, 78.0, 0.0, -0.13],
	[3, 38.0, 14.0, -0.05],
	[3, 72.0, 0.0, -0.12],
	[4, 36.0, -13.0, -0.05],
	[4, 84.0, 0.0, -0.13],
	[4, 35.0, 12.5, -0.04],
	[4, 74.0, 0.0, -0.12],
	[4, 37.0, -13.5, -0.05],
	[4, 60.0, 0.0, -0.08],
	# Blind crest: climb, then the road drops away into a medium right
	[5, 80.0, 0.0, 0.07],
	[5, 70.0, 0.0, -0.13],
	[5, 74.0, 48.0, -0.11],
	[5, 40.0, 0.0, -0.06],
	# Finish sprint through a flat-out kink
	[6, 110.0, 0.0, -0.05],
	[6, 80.0, -210.0, -0.02],
	[6, 150.0, 0.0, -0.01],
]
const CURVE_STEP_M: float = 4.0
const CORNER_EASE_M: float = 12.0   # length over which steering is wound on
const GRADE_EASE_M: float = 36.0    # crests and dips are rounded over this length
const VALLEY_FLOOR_Y: float = 0.0


static func get_akina_sector_lengths() -> PackedFloat32Array:
	var lengths := PackedFloat32Array()
	for seg: Array in AKINA_SEGMENTS:
		if int(seg[0]) >= lengths.size():
			lengths.append(0.0)
		lengths[int(seg[0])] += float(seg[1])
	return lengths


func _generate_akina_curve() -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0

	# 1 m profile of curvature and grade, box-filtered so both change progressively.
	var curvature := PackedFloat32Array()
	var grade := PackedFloat32Array()
	for seg: Array in AKINA_SEGMENTS:
		for _i in range(int(seg[1])):
			curvature.append(0.0 if is_zero_approx(float(seg[2])) else 1.0 / float(seg[2]))
			grade.append(float(seg[3]))
	curvature = _box_filter(curvature, int(CORNER_EASE_M))
	grade = _box_filter(_box_filter(grade, int(GRADE_EASE_M)), int(GRADE_EASE_M * 0.5))

	var pts: Array[Vector3] = []
	var tangents: Array[Vector3] = []
	var pos := Vector3(0.0, 178.0, 0.0)
	var heading := 0.0  # 0 = -Z, + = right
	for i in range(curvature.size()):
		var dir := Vector3(sin(heading), grade[i], -cos(heading))
		if i % int(CURVE_STEP_M) == 0 or i == curvature.size() - 1:
			pts.append(pos)
			tangents.append(dir)
		pos += dir
		heading += curvature[i]

	for i in range(pts.size()):
		var handle := tangents[i] * (CURVE_STEP_M / 3.0)
		curve.add_point(pts[i], -handle, handle)
	return curve


static func _box_filter(values: PackedFloat32Array, width: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(values.size())
	var half := width / 2
	for i in range(values.size()):
		var sum := 0.0
		for k in range(-half, half + 1):
			sum += values[clampi(i + k, 0, values.size() - 1)]
		out[i] = sum / float(half * 2 + 1)
	return out


func _build_road_and_walls() -> void:
	var n := query_service.get_sample_count()
	if n < 2:
		return

	var road_root := Node3D.new()
	road_root.name = "RoadChunks"
	add_child(road_root)

	var road_mat := ShaderMaterial.new()
	road_mat.shader = ROAD_SHADER

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.76, 0.80, 0.88)
	wall_mat.roughness = 0.65
	wall_mat.metallic = 0.15

	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_color = Color(0.06, 0.08, 0.11)
	skirt_mat.roughness = 0.95

	var chunk_step := 120  # samples per chunk (240 m)
	var start_idx := 0
	var chunk_num := 0

	while start_idx < n - 1:
		var end_idx := mini(start_idx + chunk_step, n - 1)
		var st_road := SurfaceTool.new()
		st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_wall := SurfaceTool.new()
		st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
		var fence := PackedVector3Array()
		var st_skirt := SurfaceTool.new()
		st_skirt.begin(Mesh.PRIMITIVE_TRIANGLES)

		for i in range(start_idx, end_idx):
			var s0 := query_service.get_downhill_sample(i)
			var s1 := query_service.get_downhill_sample(i + 1)

			var hw0 := float(s0["width"]) * 0.5
			var hw1 := float(s1["width"]) * 0.5
			var v0 := float(s0["distance_m"]) / 6.0
			var v1 := float(s1["distance_m"]) / 6.0

			var g0 := int(s0["gutter_side"])
			var g1 := int(s1["gutter_side"])
			var gl0 := 1.0 if (g0 == TrackSector.GutterSide.LEFT or g0 == TrackSector.GutterSide.BOTH) else 0.0
			var gr0 := 1.0 if (g0 == TrackSector.GutterSide.RIGHT or g0 == TrackSector.GutterSide.BOTH) else 0.0
			var gl1 := 1.0 if (g1 == TrackSector.GutterSide.LEFT or g1 == TrackSector.GutterSide.BOTH) else 0.0
			var gr1 := 1.0 if (g1 == TrackSector.GutterSide.RIGHT or g1 == TrackSector.GutterSide.BOTH) else 0.0
			var c0 := Color(gl0, gr0, 0.0, 1.0)
			var c1 := Color(gl1, gr1, 0.0, 1.0)

			var p0l: Vector3 = s0["pos"] - s0["right"] * hw0
			var p0r: Vector3 = s0["pos"] + s0["right"] * hw0
			var p1l: Vector3 = s1["pos"] - s1["right"] * hw1
			var p1r: Vector3 = s1["pos"] + s1["right"] * hw1
			var up0: Vector3 = s0["up"]
			var up1: Vector3 = s1["up"]

			# Road quad (CW facing +Y upward in Godot)
			_add_quad_colored(st_road, p0l, p1l, p1r, p0r, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0), up0, c0, c1)

			# Left & right low-friction guardrail barrier walls (CW facing inward)
			var wl0b := p0l
			var wl0t := p0l + up0 * WALL_HEIGHT_M
			var wl1b := p1l
			var wl1t := p1l + up1 * WALL_HEIGHT_M
			_add_quad(st_wall, wl0b, wl0t, wl1t, wl1b, s0["right"])

			var wr0b := p0r
			var wr0t := p0r + up0 * WALL_HEIGHT_M
			var wr1b := p1r
			var wr1t := p1r + up1 * WALL_HEIGHT_M
			_add_quad(st_wall, wr1b, wr1t, wr0t, wr0b, -s0["right"])

			for edge: Array in [[p0l, p1l], [p0r, p1r]]:
				var top0: Vector3 = edge[0] + up0 * WALL_COLLISION_HEIGHT_M
				var top1: Vector3 = edge[1] + up1 * WALL_COLLISION_HEIGHT_M
				fence.append_array([edge[0], top0, top1, edge[0], top1, edge[1]])

			# Hillside on both edges; between two switchback legs it meets halfway (CW facing +Y)
			_add_quad(st_skirt, _slope_edge(i, -1.0), _slope_edge(i + 1, -1.0), p1l, p0l, Vector3.UP)
			_add_quad(st_skirt, p0r, p1r, _slope_edge(i + 1, 1.0), _slope_edge(i, 1.0), Vector3.UP)

		var chunk_body := StaticBody3D.new()
		chunk_body.name = "RoadChunk_%d" % chunk_num
		var pm := PhysicsMaterial.new()
		pm.friction = 0.04
		pm.bounce = 0.02
		chunk_body.physics_material_override = pm
		road_root.add_child(chunk_body)

		var road_mesh := st_road.commit()
		var road_mi := MeshInstance3D.new()
		road_mi.mesh = road_mesh
		road_mi.material_override = road_mat
		road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_body.add_child(road_mi)

		var road_shape := road_mesh.create_trimesh_shape()
		road_shape.backface_collision = true
		var road_col := CollisionShape3D.new()
		road_col.shape = road_shape
		chunk_body.add_child(road_col)

		var wall_mesh := st_wall.commit()
		var wall_mi := MeshInstance3D.new()
		wall_mi.mesh = wall_mesh
		wall_mi.material_override = wall_mat
		wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_body.add_child(wall_mi)

		var wall_shape := ConcavePolygonShape3D.new()
		wall_shape.set_faces(fence)
		wall_shape.backface_collision = true
		var wall_col := CollisionShape3D.new()
		wall_col.shape = wall_shape
		chunk_body.add_child(wall_col)

		var skirt_mesh := st_skirt.commit()
		var skirt_mi := MeshInstance3D.new()
		skirt_mi.mesh = skirt_mesh
		skirt_mi.material_override = skirt_mat
		skirt_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_body.add_child(skirt_mi)

		start_idx = end_idx
		chunk_num += 1


## A checkered line and gantry at both ends of the pass: one is the finish going down, the other
## going up. The race is decided here, so it has to be visible from afar.
func _build_finish_gates() -> void:
	var root := Node3D.new()
	root.name = "FinishGates"
	add_child(root)
	var white: Array[Transform3D] = []
	var black: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var run_off := TrackQueryService.FINISH_RUN_OFF_M
	for dist: float in [run_off, query_service.total_length_m - run_off]:
		var s := query_service.get_downhill_sample(int(roundf(dist / TrackQueryService.SAMPLE_STEP_M)))
		var pos: Vector3 = s["pos"]
		var right: Vector3 = s["right"]
		var up: Vector3 = s["up"]
		var along: Vector3 = s["tangent"]
		var half := float(s["width"]) * 0.5
		var cells := int(ceilf(half * 2.0 / GATE_CELL_M))
		var cell_w := half * 2.0 / cells
		var on_road := Basis(right * cell_w, up * 0.03, -along * GATE_CELL_M)
		var on_beam := Basis(right * cell_w, up * GATE_CELL_M * 0.5, -along * 0.25)
		for c in range(cells):
			var x := right * (-half + (c + 0.5) * cell_w)
			for row in range(2):
				var cell_list := white if (c + row) % 2 == 0 else black
				cell_list.append(Transform3D(on_road, pos + x + along * ((row - 0.5) * GATE_CELL_M) + up * 0.02))
				cell_list.append(Transform3D(on_beam, pos + x + up * (GATE_HEIGHT_M + row * GATE_CELL_M * 0.5)))
		for side: float in [-1.0, 1.0]:
			posts.append(Transform3D(Basis(right * 0.25, up * (GATE_HEIGHT_M + GATE_CELL_M), -along * 0.25), pos + right * side * (half + 0.3) + up * GATE_HEIGHT_M * 0.5))
	_spawn_multimesh(root, "White", BoxMesh.new(), _flat_material(Color(1.25, 1.25, 1.25)), white)
	_spawn_multimesh(root, "Black", BoxMesh.new(), _flat_material(Color(0.02, 0.02, 0.03)), black)
	_spawn_multimesh(root, "Posts", BoxMesh.new(), _flat_material(Color(0.55, 0.08, 0.08)), posts)


func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


## Outer edge of the hillside next to sample i (side: -1 left, +1 right).
func _slope_edge(i: int, side: float) -> Vector3:
	return _slope_edges[i * 2 + (0 if side < 0.0 else 1)]


func _compute_slope_edges() -> void:
	var n := query_service.get_sample_count()
	var road_pts := query_service.get_positions()
	var road_widths := query_service.get_widths()
	_slope_edges.resize(n * 2)
	for i in range(n):
		var s := query_service.get_downhill_sample(i)
		var half_w := float(s["width"]) * 0.5
		var curv := float(s["curvature"])
		for side: float in [-1.0, 1.0]:
			var edge: Vector3 = s["pos"] + (s["right"] as Vector3) * half_w * side
			var out_dir: Vector3 = (s["right"] as Vector3) * side
			var reach := SLOPE_REACH_M
			var rise := -22.0 if side < 0.0 else 14.0
			# Never reach past the centre of a hairpin on its inside.
			if curv * side > 0.0:
				reach = minf(reach, maxf(0.5, 1.0 / absf(curv) - half_w) * 0.96)
			# Another leg of the road nearby: slope towards it and meet halfway.
			var best := INF
			for j in range(0, n, 3):
				if absi(j - i) < 14:
					continue
				var to_other := road_pts[j] - edge
				var flat := Vector2(to_other.x, to_other.z)
				if absf(flat.x) > SLOPE_REACH_M * 2.5 or absf(flat.y) > SLOPE_REACH_M * 2.5:
					continue
				var along := flat.dot(Vector2(out_dir.x, out_dir.z))
				var gap := flat.length() - road_widths[j] * 0.5
				if along > 0.0 and along > flat.length() * 0.8 and gap < SLOPE_REACH_M * 2.0 and gap < best:
					best = gap
					reach = minf(reach, gap * 0.5)
					rise = to_other.y * clampf(reach / maxf(gap, 0.5), 0.0, 1.0)
			if best == INF and reach < SLOPE_REACH_M:
				rise *= reach / SLOPE_REACH_M
			_slope_edges[i * 2 + (0 if side < 0.0 else 1)] = edge + out_dir * reach + Vector3.UP * rise


## True if a prop at this spot would stand on some other part of the road.
func _is_on_road(pos: Vector3, margin: float) -> bool:
	var road_pts := query_service.get_positions()
	var road_widths := query_service.get_widths()
	for j in range(0, road_pts.size(), 2):
		var reach := road_widths[j] * 0.5 + margin
		var dx := road_pts[j].x - pos.x
		var dz := road_pts[j].z - pos.z
		if dx * dx + dz * dz < reach * reach:
			return true
	return false


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(b)
	st.set_normal(normal)
	st.add_vertex(c)

	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_normal(normal)
	st.add_vertex(d)


func _add_quad_colored(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2,
	normal: Vector3,
	col_ab: Color, col_cd: Color
) -> void:
	st.set_normal(normal)
	st.set_uv(uva)
	st.set_color(col_ab)
	st.add_vertex(a)

	st.set_normal(normal)
	st.set_uv(uvb)
	st.set_color(col_ab)
	st.add_vertex(b)

	st.set_normal(normal)
	st.set_uv(uvc)
	st.set_color(col_cd)
	st.add_vertex(c)

	st.set_normal(normal)
	st.set_uv(uva)
	st.set_color(col_ab)
	st.add_vertex(a)

	st.set_normal(normal)
	st.set_uv(uvc)
	st.set_color(col_cd)
	st.add_vertex(c)

	st.set_normal(normal)
	st.set_uv(uvd)
	st.set_color(col_cd)
	st.add_vertex(d)


func _build_scenery_multimeshes() -> void:
	var n := query_service.get_sample_count()
	if n < 10:
		return

	var props_root := Node3D.new()
	props_root.name = "PropMultiMeshes"
	add_child(props_root)

	# 1. Overhead emissive warm streetlamps every ~42 m (zero dynamic OmniLight cost!)
	var lamp_pole_transforms: Array[Transform3D] = []
	var lamp_bulb_transforms: Array[Transform3D] = []
	# 2. Corner chevron reflector boards on sharp curves
	var chevron_transforms: Array[Transform3D] = []
	# 3. Stylized mountain pine trees along slopes
	var tree_transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 863200

	for i in range(0, n, 21):
		var s := query_service.get_downhill_sample(i)
		var hw := float(s["width"]) * 0.5
		var side_sign := 1.0 if ((i / 21) % 2 == 0) else -1.0
		var base_p: Vector3 = s["pos"] + s["right"] * (hw + 0.55) * side_sign
		var up_v := Vector3.UP
		var fwd_v: Vector3 = s["tangent"]
		var r_v := fwd_v.cross(up_v).normalized()
		var basis := Basis(r_v * side_sign, up_v, fwd_v * side_sign)
		lamp_pole_transforms.append(Transform3D(basis, base_p + Vector3.UP * 3.2))
		lamp_bulb_transforms.append(Transform3D(Basis.IDENTITY, base_p - s["right"] * (1.2 * side_sign) + Vector3.UP * 6.35))

	for i in range(0, n, 4):
		var s := query_service.get_downhill_sample(i)
		var curv := float(s["curvature"])
		if absf(curv) > 0.018:
			var outside := -1.0 if curv > 0.0 else 1.0
			var hw := float(s["width"]) * 0.5
			var cp: Vector3 = s["pos"] + s["right"] * (hw + 0.35) * outside + Vector3.UP * 1.45
			var fwd_v: Vector3 = s["tangent"]
			var r_v := fwd_v.cross(Vector3.UP).normalized()
			chevron_transforms.append(Transform3D(Basis(r_v, Vector3.UP, -fwd_v), cp))

	for i in range(0, n, 5):
		var s := query_service.get_downhill_sample(i)
		var hw := float(s["width"]) * 0.5
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.72:
				var edge: Vector3 = s["pos"] + s["right"] * (hw * side)
				var foot := edge.lerp(_slope_edge(i, side), rng.randf_range(0.14, 0.95))
				if _is_on_road(foot, 2.6):
					continue
				var tp := foot + Vector3.UP * 3.2
				var sc := rng.randf_range(0.75, 1.45)
				tree_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 1.15, sc)), tp))

	# Lamp poles
	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.18, 6.4, 0.18)
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.24, 0.27, 0.33)
	_spawn_multimesh(props_root, "LampPoles", pole_mesh, pole_mat, lamp_pole_transforms)

	# Glowing amber sodium-vapor bulbs
	var bulb_mesh := BoxMesh.new()
	bulb_mesh.size = Vector3(0.85, 0.22, 0.36)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(2.4, 1.75, 0.72)
	_spawn_multimesh(props_root, "LampBulbs", bulb_mesh, bulb_mat, lamp_bulb_transforms)

	# Glowing yellow/orange corner chevrons
	var chev_mesh := BoxMesh.new()
	chev_mesh.size = Vector3(0.95, 0.58, 0.1)
	var chev_mat := StandardMaterial3D.new()
	chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chev_mat.albedo_color = Color(1.6, 0.86, 0.14)
	_spawn_multimesh(props_root, "Chevrons", chev_mesh, chev_mat, chevron_transforms)

	# Stylized mountain pines (cones)
	var tree_mesh := CylinderMesh.new()
	tree_mesh.top_radius = 0.08
	tree_mesh.bottom_radius = 2.4
	tree_mesh.height = 7.4
	tree_mesh.radial_segments = 6
	var tree_mat := StandardMaterial3D.new()
	tree_mat.albedo_color = Color(0.05, 0.12, 0.11)
	tree_mat.roughness = 0.9
	_spawn_multimesh(props_root, "MountainPines", tree_mesh, tree_mat, tree_transforms)


## Town lights far below: they give the eye a horizon, so climbs and drops read as height.
func _build_valley_lights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8086
	var bounds := AABB(query_service.get_downhill_sample(0)["pos"], Vector3.ZERO)
	for i in range(0, query_service.get_sample_count(), 10):
		bounds = bounds.expand(query_service.get_downhill_sample(i)["pos"])
	var centre := bounds.get_center()
	var lights: Array[Transform3D] = []
	for _i in range(900):
		var dir := rng.randf() * TAU
		var dist := bounds.size.length() * 0.5 + rng.randf_range(150.0, 900.0)
		# Clustered along a few streets rather than evenly sprinkled
		dir = lerpf(dir, roundf(dir * 7.0) / 7.0, 0.7)
		var p := Vector3(centre.x + cos(dir) * dist, VALLEY_FLOOR_Y - 30.0 + rng.randf_range(0.0, 8.0), centre.z + sin(dir) * dist)
		var size := rng.randf_range(0.8, 2.0)
		lights.append(Transform3D(Basis.IDENTITY.scaled(Vector3(size, size, size)), p))
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.6, 1.6, 1.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.5, 1.05, 0.55)
	mat.disable_fog = true
	_spawn_multimesh(self, "ValleyLights", mesh, mat, lights)


func _spawn_multimesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


func _build_trackside_camera_markers() -> void:
	var n := query_service.get_sample_count()
	if n < 20:
		return
	var cam_root := Node3D.new()
	cam_root.name = "TracksideCameras"
	add_child(cam_root)

	# Place dramatic apex cameras every ~180 m, perched outside the turn
	for i in range(45, n - 45, 85):
		var s := query_service.get_downhill_sample(i)
		var curv := float(s["curvature"])
		var side := -1.0 if curv >= 0.0 else 1.0
		var cam_pos: Vector3 = s["pos"] + s["right"] * (float(s["width"]) * 0.5 + 4.8) * side + Vector3.UP * 2.9
		var m := Marker3D.new()
		m.name = "ApexCam_%d" % i
		m.position = cam_pos
		cam_root.add_child(m)
		trackside_cameras.append({
			"node": m,
			"downhill_dist_m": float(s["distance_m"]),
			"position": cam_pos,
		})
