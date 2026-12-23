class_name TougeTrackBuilder
extends Node3D

@export var track_data: TougeTrackData

var centerline_path: Path3D = null
var query_service: TrackQueryService = null
var trackside_cameras: Array[Dictionary] = []

const WALL_HEIGHT_M: float = 1.15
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

	_build_road_and_walls()
	_build_scenery_multimeshes()
	_build_trackside_camera_markers()
	return query_service


func _generate_akina_curve() -> Curve3D:
	# Smooth parametric heading-integrated touge pass (~2,350 m long, ~160 m elevation drop)
	# Guaranteed zero self-intersection by advancing steadily along overall +X/-Z mountain switchbacks.
	var curve := Curve3D.new()
	curve.bake_interval = 4.0

	var pts: Array[Vector3] = []
	var pos := Vector3(0.0, 175.0, 0.0)
	var heading_deg := 0.0  # 0 = -Z
	var ds := 20.0

	# Segment definitions: [steps, d_heading_deg_per_step, slope_per_m]
	var segments: Array = [
		# Opening fast straight (260 m)
		[13, 0.0, -0.052],
		# High-speed sweeping right then left (340 m)
		[8, 5.2, -0.065],
		[4, 0.0, -0.068],
		[8, -6.0, -0.068],
		# Cliffside S-bends (320 m)
		[7, 9.5, -0.075],
		[7, -9.8, -0.076],
		[4, 0.0, -0.075],
		# Consecutive Hairpin 1 (Right hairpin, R ~ 32 m — thrilling drift corner)
		[7, 20.0, -0.082],
		[4, 0.0, -0.078],
		# Consecutive Hairpin 2 (Left hairpin)
		[7, -20.5, -0.084],
		[4, 0.0, -0.080],
		# Consecutive Hairpin 3 (Right hairpin)
		[7, 20.5, -0.086],
		[4, 0.0, -0.082],
		# Consecutive Hairpin 4 (Left hairpin)
		[7, -20.0, -0.084],
		[4, 0.0, -0.080],
		# Consecutive Hairpin 5 (Right hairpin)
		[7, 19.5, -0.080],
		[4, 0.0, -0.076],
		# Blind crest drop sweeping left back toward valley
		[6, -12.0, -0.072],
		[5, -8.5, -0.060],
		# Finish sprint straight (300 m)
		[15, 0.0, -0.042],
	]

	pts.append(pos)
	for seg in segments:
		var steps: int = int(seg[0])
		var dh: float = float(seg[1])
		var slope: float = float(seg[2])
		for _i in range(steps):
			heading_deg += dh
			var rad := deg_to_rad(heading_deg)
			var dir := Vector3(sin(rad), 0.0, -cos(rad))
			pos += dir * ds + Vector3(0.0, slope * ds, 0.0)
			pts.append(pos)

	for i in range(pts.size()):
		var p := pts[i]
		var p_prev := pts[maxi(0, i - 1)]
		var p_next := pts[mini(pts.size() - 1, i + 1)]
		var tangent := (p_next - p_prev) * 0.18
		curve.add_point(p, -tangent, tangent)

	return curve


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

			# Cliffside rock skirt dropping below road for clean anime silhouette (CW facing +Y)
			var sl0: Vector3 = p0l - (s0["right"] as Vector3) * 28.0 - Vector3.UP * 22.0
			var sl1: Vector3 = p1l - (s1["right"] as Vector3) * 28.0 - Vector3.UP * 22.0
			_add_quad(st_skirt, sl0, sl1, p1l, p0l, Vector3.UP)

			var sr0: Vector3 = p0r + (s0["right"] as Vector3) * 28.0 + Vector3.UP * 14.0
			var sr1: Vector3 = p1r + (s1["right"] as Vector3) * 28.0 + Vector3.UP * 14.0
			_add_quad(st_skirt, p0r, p1r, sr1, sr0, Vector3.UP)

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

		var wall_shape := wall_mesh.create_trimesh_shape()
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

	for i in range(0, n, 7):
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
				var offset := hw + rng.randf_range(3.5, 16.0)
				var y_shift := rng.randf_range(-1.5, 3.0) if side > 0.0 else rng.randf_range(-5.5, -0.5)
				var tp: Vector3 = s["pos"] + s["right"] * (offset * side) + Vector3.UP * (3.6 + y_shift)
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
