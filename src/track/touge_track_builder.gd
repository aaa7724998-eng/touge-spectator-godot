class_name TougeTrackBuilder
extends Node3D

@export var track_data: TougeTrackData

var centerline_path: Path3D = null
var query_service: TrackQueryService = null
var trackside_cameras: Array[Dictionary] = []
var _seen_from: Array[PackedInt32Array] = []      # every SIGHT_STEP samples downhill: the cameras that see a car there, no hill between
var _hides: Array[MeshInstance3D] = []            # walls, rails and hillsides
var _landmarks: Array[Node] = []
var _tree_cells: Dictionary = {}                  # per TREE_CELL_M: foot of a tree, then its radius and height

var _slope_edges: PackedVector3Array = PackedVector3Array()
var _road_cells: Dictionary = {}   # Vector2i -> samples of the road in that square

const ROAD_CELL_M: float = 74.0
const SLOPE_REACH_M: float = 28.0
const SLOPE_EASE_M: float = 1.0          # how much a hillside may change in height from one sample to the next (2 m)
const WALL_COLLISION_HEIGHT_M: float = 5.0   # invisible above the rail: nobody leaves the road
const GATE_CELL_M: float = 0.9
const GATE_HEIGHT_M: float = 6.4
const ROAD_SHADER := preload("res://shaders/road_asphalt_touge.gdshader")
const ROADSIDE_SHADER := preload("res://shaders/roadside.gdshader")
const SIGHT_STEP: int = 5                # samples (10 m)
const CAMERA_SEES_M: float = 100.0
const CAMERA_MUST_SEE: Array[float] = [0.55, 0.85, 1.15]   # these heights of a car: over the rail, not through it
const TREE_CELL_M: float = 24.0
const CAMERA_OUT_M: float = 4.8          # cameras beside the road: this far out,
const CAMERA_STANDS_M: float = 2.2       # and this high above a hillside
const HILL_WALL_M: float = 1.5           # retaining wall on the mountain side
const RAIL: Array[Vector2] = [Vector2(0.10, 0.44), Vector2(0.02, 0.50), Vector2(0.09, 0.60), Vector2(0.02, 0.70), Vector2(0.10, 0.77)]   # guard rail: outwards, up


func build_track(data: TougeTrackData) -> TrackQueryService:
	track_data = data
	for child in get_children():
		child.queue_free()
	trackside_cameras.clear()
	_hides.clear()

	centerline_path = Path3D.new()
	centerline_path.name = "CenterlinePath"
	centerline_path.curve = _generate_curve()
	add_child(centerline_path)

	query_service = TrackQueryService.new()
	query_service.name = "TrackQueryService"
	add_child(query_service)
	query_service.bake_from_curve(centerline_path.curve, track_data)

	_index_road()
	_compute_slope_edges()
	_build_road_and_walls()
	var props := Node3D.new()
	props.name = "PropMultiMeshes"
	add_child(props)
	var scenery := MountainScenery.new()
	scenery.build(props, track_data.track_id, query_service, _slope_edge, _is_on_road)
	_remember_trees(scenery)
	_landmarks = props.find_children("*", "MeshInstance3D", true, false).filter(func(node: Node) -> bool: return node.get_parent().name == "Landmarks")
	_build_finish_gates()
	_build_valley_lights()
	_build_trackside_camera_markers()
	return query_service


const CURVE_STEP_M: float = 4.0
const CORNER_EASE_M: float = 12.0   # length over which steering is wound on
const GRADE_EASE_M: float = 36.0    # crests and dips are rounded over this length
const VALLEY_FLOOR_Y: float = 0.0
const LOWEST_ROAD_Y: float = 36.0


func _generate_curve() -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0

	# 1 m profile of curvature and grade, box-filtered so both change progressively.
	var curvature := PackedFloat32Array()
	var grade := PackedFloat32Array()
	for seg in track_data.segments:
		for _i in range(int(seg.y)):
			curvature.append(0.0 if is_zero_approx(seg.z) else 1.0 / seg.z)
			grade.append(seg.w)
	curvature = _box_filter(curvature, int(CORNER_EASE_M))
	grade = _box_filter(_box_filter(grade, int(GRADE_EASE_M)), int(GRADE_EASE_M * 0.5))

	var pts: Array[Vector3] = []
	var tangents: Array[Vector3] = []
	var height := 0.0
	var lowest := 0.0
	for g in grade:
		height += g
		lowest = minf(lowest, height)
	var pos := Vector3(0.0, LOWEST_ROAD_Y - lowest, 0.0)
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

	var look := MountainScenery.get_look(track_data.track_id)
	road_mat.set_shader_parameter("leaves", look["leaves"])
	road_mat.set_shader_parameter("leaf_color", look["leaf_road"])
	var beside: Array[ShaderMaterial] = []   # wall, rail, hillside
	for kind in range(3):
		var mat := ShaderMaterial.new()
		mat.shader = ROADSIDE_SHADER
		mat.set_shader_parameter("kind", kind)
		mat.set_shader_parameter("ground", look["ground"])
		mat.set_shader_parameter("ground_two", look["ground_two"])
		beside.append(mat)

	var chunk_step := 120  # samples per chunk (240 m)
	var start_idx := 0
	var chunk_num := 0

	while start_idx < n - 1:
		var end_idx := mini(start_idx + chunk_step, n - 1)
		var st_road := SurfaceTool.new()
		st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tools: Array[SurfaceTool] = []
		for _kind in range(3):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools.append(tool)
		var fence := PackedVector3Array()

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
			var c0 := Color(gl0, gr0, hw0 / 10.0, 0.5 + float(s0["curvature"]))
			var c1 := Color(gl1, gr1, hw1 / 10.0, 0.5 + float(s1["curvature"]))

			var p0l: Vector3 = s0["pos"] - s0["right"] * hw0
			var p0r: Vector3 = s0["pos"] + s0["right"] * hw0
			var p1l: Vector3 = s1["pos"] - s1["right"] * hw1
			var p1r: Vector3 = s1["pos"] + s1["right"] * hw1
			var up0: Vector3 = s0["up"]
			var up1: Vector3 = s1["up"]

			# Road quad (CW facing +Y upward in Godot)
			_add_quad_colored(st_road, p0l, p1l, p1r, p0r, Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0), up0, c0, c1)

			for side: float in [-1.0, 1.0]:
				_add_roadside(tools, i, side, s0, s1)

			for edge: Array in [[p0l, p1l], [p0r, p1r]]:
				var top0: Vector3 = edge[0] + up0 * WALL_COLLISION_HEIGHT_M
				var top1: Vector3 = edge[1] + up1 * WALL_COLLISION_HEIGHT_M
				fence.append_array([edge[0], top0, top1, edge[0], top1, edge[1]])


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

		for kind in range(3):
			var part := MeshInstance3D.new()
			part.mesh = tools[kind].commit()
			part.material_override = beside[kind]
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_body.add_child(part)
			_hides.append(part)

		var wall_shape := ConcavePolygonShape3D.new()
		wall_shape.set_faces(fence)
		wall_shape.backface_collision = true
		var wall_col := CollisionShape3D.new()
		wall_col.shape = wall_shape
		chunk_body.add_child(wall_col)

		start_idx = end_idx
		chunk_num += 1


## What closes the road off next to one sample: a wall with the hill above it, or a rail with the drop behind it.
func _add_roadside(tools: Array[SurfaceTool], i: int, side: float, s0: Dictionary, s1: Dictionary) -> void:
	var samples: Array[Dictionary] = [s0, s1]
	var edge: Array[Vector3] = []
	var outer: Array[Vector3] = []
	var tone: Array[Color] = []
	var along: Array[float] = []
	for k in range(2):
		var s := samples[k]
		edge.append(s["pos"] + s["right"] * float(s["width"]) * 0.5 * side)
		outer.append(_slope_edge(i + k, side))
		tone.append(Color(1.0 if side > 0.0 else 0.0, 0.0, float(s["width"]) / 20.0))
		along.append(float(s["distance_m"]))
	var out_dir: Vector3 = s0["right"] * side
	var hill := outer[0].y - edge[0].y > 1.2
	if hill:
		var top := Vector3.UP * HILL_WALL_M
		_add_strip(tools[0], edge[0], edge[0] + top, edge[1] + top, edge[1], along, 0.0, HILL_WALL_M, -out_dir, tone)
		var cap := out_dir * 0.3
		_add_strip(tools[0], edge[0] + top, edge[0] + top + cap, edge[1] + top + cap, edge[1] + top, along, HILL_WALL_M, HILL_WALL_M, Vector3.UP, tone)
		for k in range(2):
			edge[k] += top + cap
			outer[k].y = maxf(outer[k].y, edge[k].y)
	else:
		for step in range(RAIL.size() - 1):
			var a := RAIL[step]
			var b := RAIL[step + 1]
			var tilt := (-out_dir + Vector3.UP * signf(b.x - a.x) * 0.9).normalized()
			_add_strip(tools[1], edge[0] + out_dir * a.x + Vector3.UP * a.y, edge[0] + out_dir * b.x + Vector3.UP * b.y,
				edge[1] + out_dir * b.x + Vector3.UP * b.y, edge[1] + out_dir * a.x + Vector3.UP * a.y, along, a.y, b.y, tilt, tone)
	if i > 0:
		# Where a hill ends and the drop begins, its side has to be closed.
		var before := _slope_edge(i - 1, side).y - (query_service.get_downhill_sample(i - 1)["pos"] as Vector3).y > 1.2
		if before != hill:
			var road_side: Vector3 = s0["pos"] + s0["right"] * float(s0["width"]) * 0.5 * side
			var far := Vector3(outer[0].x, 0.0, outer[0].z)
			var peak := maxf(outer[0].y, _slope_edge(i - 1, side).y)
			var stripe: Array[float] = [along[0], along[0] + road_side.distance_to(outer[0])]
			_add_strip(tools[2], road_side + Vector3.DOWN, road_side + Vector3.UP * HILL_WALL_M, Vector3(far.x, peak, far.z), Vector3(far.x, road_side.y - 22.0, far.z),
				stripe, 0.0, 6.0, s0["tangent"], [tone[0], tone[0]])
	# Rolling ground instead of one flat ramp
	var from := edge
	for step in range(1, 4):
		var t := step / 3.0
		var to: Array[Vector3] = []
		for k in range(2):
			var p := edge[k].lerp(outer[k], t)
			if step < 3:
				p.y += (sin(along[k] * 0.11 + side) + sin(along[k] * 0.047 + 2.0)) * 0.018 * edge[k].distance_to(outer[k])
			to.append(p)
		var normal := (to[0] - from[0]).cross(from[1] - from[0]).normalized()
		if normal.y < 0.0:
			normal = -normal
		_add_strip(tools[2], from[0], to[0], to[1], from[1], along, from[0].y - edge[0].y + HILL_WALL_M, to[0].y - edge[0].y + HILL_WALL_M, normal, tone)
		from = to


func _add_strip(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, along: Array[float], low: float, high: float, normal: Vector3, tone: Array[Color]) -> void:
	for corner: Array in [[a, 0, low], [b, 0, high], [c, 1, high], [a, 0, low], [c, 1, high], [d, 1, low]]:
		tool.set_normal(normal)
		tool.set_color(tone[corner[1]])
		tool.set_uv(Vector2(along[corner[1]], corner[2]))
		tool.add_vertex(corner[0])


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


## Passes are kilometres long: looking for other legs nearby must not mean looking at all of them.
func _index_road() -> void:
	_road_cells.clear()
	var points := query_service.get_positions()
	for i in range(points.size()):
		var cell := Vector2i(int(floorf(points[i].x / ROAD_CELL_M)), int(floorf(points[i].z / ROAD_CELL_M)))
		if not _road_cells.has(cell):
			_road_cells[cell] = PackedInt32Array()
		_road_cells[cell].append(i)


func _get_road_near(pos: Vector3) -> PackedInt32Array:
	var found := PackedInt32Array()
	var x := int(floorf(pos.x / ROAD_CELL_M))
	var z := int(floorf(pos.z / ROAD_CELL_M))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			found.append_array(_road_cells.get(Vector2i(x + dx, z + dz), PackedInt32Array()))
	return found


func _compute_slope_edges() -> void:
	var n := query_service.get_sample_count()
	var road_pts := query_service.get_positions()
	var road_widths := query_service.get_widths()
	_slope_edges.resize(n * 2)
	var reaches := PackedFloat32Array()
	var rises := PackedFloat32Array()
	var tied := PackedByteArray()      # meets another leg of the road, so its height is given
	reaches.resize(n * 2)
	rises.resize(n * 2)
	tied.resize(n * 2)
	for i in range(n):
		var s := query_service.get_downhill_sample(i)
		var near := _get_road_near(s["pos"])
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
			for j in near:
				if j % 3 != 0 or absi(j - i) < 14:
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
			var at := i * 2 + (0 if side < 0.0 else 1)
			reaches[at] = reach
			rises[at] = rise
			tied[at] = 1 if best < INF else 0
	# A hill runs out into the drop beside it instead of ending like a wall.
	for at in range(2, n * 2):
		_ease_slope(reaches, rises, tied, at, at - 2)
	for at in range(n * 2 - 3, -1, -1):
		_ease_slope(reaches, rises, tied, at, at + 2)
	for at in range(n * 2):
		var s := query_service.get_downhill_sample(at / 2)
		var out_dir: Vector3 = (s["right"] as Vector3) * (-1.0 if at % 2 == 0 else 1.0)
		_slope_edges[at] = s["pos"] + out_dir * (float(s["width"]) * 0.5 + reaches[at]) + Vector3.UP * rises[at]


static func _ease_slope(reaches: PackedFloat32Array, rises: PackedFloat32Array, tied: PackedByteArray, at: int, beside: int) -> void:
	if tied[at] == 1:
		return
	rises[at] = clampf(rises[at], rises[beside] - SLOPE_EASE_M, rises[beside] + SLOPE_EASE_M)
	reaches[at] = minf(reaches[at], reaches[beside] + SLOPE_EASE_M * 1.5)


## True if a prop at this spot would stand on some other part of the road.
func _is_on_road(pos: Vector3, margin: float) -> bool:
	var road_pts := query_service.get_positions()
	var road_widths := query_service.get_widths()
	for j in _get_road_near(pos):
		var reach := road_widths[j] * 0.5 + margin
		var dx := road_pts[j].x - pos.x
		var dz := road_pts[j].z - pos.z
		if dx * dx + dz * dz < reach * reach:
			return true
	return false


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

	# Every 90 m one, perched outside the turn
	for i in range(45, n - 45, 45):
		var s := query_service.get_downhill_sample(i)
		var curv := float(s["curvature"])
		var side := -1.0 if curv >= 0.0 else 1.0
		var cam_pos: Vector3 = s["pos"] + s["right"] * (float(s["width"]) * 0.5 + CAMERA_OUT_M) * side + Vector3.UP * 2.9
		# On the mountain side the ground rises behind the wall: stand on it, not in it
		var edge: Vector3 = s["pos"] + s["right"] * float(s["width"]) * 0.5 * side
		for j in range(i - 3, i + 4):
			var outer := _slope_edge(j, side)
			var reach := maxf(Vector2(outer.x - edge.x, outer.z - edge.z).length(), 0.5)
			var ground := lerpf(edge.y + HILL_WALL_M, maxf(outer.y, edge.y + HILL_WALL_M), minf(CAMERA_OUT_M / reach, 1.0)) if outer.y - edge.y > 1.2 else edge.y
			cam_pos.y = maxf(cam_pos.y, ground + CAMERA_STANDS_M)
		var m := Marker3D.new()
		m.name = "ApexCam_%d" % i
		m.position = cam_pos
		cam_root.add_child(m)
		trackside_cameras.append({
			"node": m,
			"downhill_dist_m": float(s["distance_m"]),
			"position": cam_pos,
		})
	_look_around(n)


func _look_around(n: int) -> void:
	_seen_from.clear()
	var hills: Array[TriangleMesh] = []
	var boxes: Array[AABB] = []
	for part in _hides:
		if part.mesh != null and part.mesh.get_surface_count() > 0:
			hills.append(part.mesh.generate_triangle_mesh())
			boxes.append(part.mesh.get_aabb())
	for part: MeshInstance3D in _landmarks:    # boards, houses, gates: somewhere of their own
		var stands := part.global_transform
		var solid := TriangleMesh.new()
		if solid.create_from_faces(stands * part.mesh.get_faces()):
			hills.append(solid)
			boxes.append(stands * part.mesh.get_aabb())
	for i in range(0, n, SIGHT_STEP):
		var road: Vector3 = query_service.get_downhill_sample(i)["pos"]
		var sees := PackedInt32Array()
		for k in range(trackside_cameras.size()):
			var from: Vector3 = trackside_cameras[k]["position"]
			if from.distance_squared_to(road) > CAMERA_SEES_M * CAMERA_SEES_M or _is_behind_trees(from, road + Vector3.UP * 0.9):
				continue
			if CAMERA_MUST_SEE.all(func(up_m: float) -> bool: return _is_open(from, road + Vector3.UP * up_m, hills, boxes)):
				sees.append(k)
		_seen_from.append(sees)


static func _is_open(from: Vector3, to: Vector3, hills: Array[TriangleMesh], boxes: Array[AABB]) -> bool:
	for m in range(hills.size()):
		if boxes[m].intersects_segment(from, to) != null and not hills[m].intersect_segment(from, to).is_empty():
			return false
	return true


func _remember_trees(scenery: MountainScenery) -> void:
	_tree_cells.clear()
	for t in range(scenery.trees.size()):
		var stands := scenery.trees[t]
		var box := scenery.tree_boxes[t]
		var size := stands.basis.get_scale()
		var cell := Vector2i((Vector2(stands.origin.x, stands.origin.z) / TREE_CELL_M).floor())
		var spots: PackedVector3Array = _tree_cells.get(cell, PackedVector3Array())
		spots.append(stands.origin)
		spots.append(Vector3(maxf(box.size.x, box.size.z) * 0.5 * size.x, box.end.y * size.y, 0.0))
		_tree_cells[cell] = spots


## A tree is a cone here, half as wide at the top
func _is_behind_trees(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var low := Vector2i(((a.min(b) - Vector2.ONE * 4.0) / TREE_CELL_M).floor())
	var high := Vector2i(((a.max(b) + Vector2.ONE * 4.0) / TREE_CELL_M).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var spots: PackedVector3Array = _tree_cells.get(Vector2i(x, y), PackedVector3Array())
			for t in range(0, spots.size(), 2):
				var foot := Vector2(spots[t].x, spots[t].z)
				var near := Geometry2D.get_closest_point_to_segment(foot, a, b)
				var share := a.distance_to(near) / maxf(a.distance_to(b), 0.01)
				var up := (lerpf(from.y, to.y, share) - spots[t].y) / spots[t + 1].y
				if up > 0.0 and up < 1.0 and near.distance_to(foot) < spots[t + 1].x * (1.0 - up * 0.5):
					return true
	return false


## Can this camera beside the road see a car there?
func can_see(camera: int, downhill_m: float) -> bool:
	return not _seen_from.is_empty() and _seen_from[clampi(roundi(downhill_m / 2.0 / SIGHT_STEP), 0, _seen_from.size() - 1)].has(camera)


## The camera beside the road for a car there: the nearest that sees it, but the one in use stays while it does nearly as well. -1: none sees it.
func get_camera_for(downhill_m: float, at: Vector3, in_use: int) -> int:
	if _seen_from.is_empty():
		return -1
	var spot := clampi(roundi(downhill_m / 2.0 / SIGHT_STEP), 0, _seen_from.size() - 1)
	var best := -1
	var best_m := INF
	for k in _seen_from[spot]:
		var away := (trackside_cameras[k]["position"] as Vector3).distance_to(at) - (15.0 if k == in_use else 0.0)
		if away < best_m:
			best_m = away
			best = k
	return best
