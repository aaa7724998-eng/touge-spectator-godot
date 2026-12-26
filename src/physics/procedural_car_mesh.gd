class_name ProceduralCarMesh
extends RefCounted

## Puts a car together: the body of CarBodyBuilder with its materials, lights, wheels and brake ribbons.

const PAINT_SHADER := preload("res://shaders/car_paint.gdshader")
const GLASS_SHADER := preload("res://shaders/car_glass.gdshader")
const BRAKE_DISC_SHADER := preload("res://shaders/brake_disc_glow.gdshader")
const HEADLIGHT_CONE_SHADER := preload("res://shaders/headlight_cone.gdshader")
const BRAKE_LAMP_ON := Color(4.4, 0.14, 0.14)     # above 1 so it glows
const BRAKE_LAMP_OFF := Color(0.40, 0.025, 0.03)   # unlit red plastic
const WHEEL_R: float = 0.31

static var _bodies: Dictionary = {}   # silhouette -> [builder, meshes]: a body is only grown once


static func _get_body(silhouette: StringName) -> Array:
	if not _bodies.has(silhouette):
		var builder := CarBodyBuilder.new(CarBodyShapes.of(silhouette))
		_bodies[silhouette] = [builder, builder.build()]
	return _bodies[silhouette]


static func _make_plain(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


static func _make_glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


static func _make_paint(color: Color, second: Color, builder: CarBodyBuilder) -> ShaderMaterial:
	var shape := builder.shape
	var ground := CarBodyBuilder.GROUND_Y
	var doors: Vector2 = shape["doors"]
	var mat := ShaderMaterial.new()
	mat.shader = PAINT_SHADER
	mat.set_shader_parameter("paint", color)
	mat.set_shader_parameter("second", second)
	if float(shape["two_tone"]) > 0.0:
		mat.set_shader_parameter("split_y", float(shape["two_tone"]) + ground)
	mat.set_shader_parameter("door", Vector4(builder.at(doors.x), builder.at(doors.y), float(shape["sill"]) + 0.09 + ground, (shape["cowl"] as Vector2).y + 0.02 + ground))
	mat.set_shader_parameter("bumper", Vector2(float((shape["lamps"] as Array)[2]) - 0.025, builder._bumper_y(false)) + Vector2.ONE * ground)
	if float(shape["rear_door"]) > 0.0:
		mat.set_shader_parameter("back_door", builder.at(shape["rear_door"]))
	mat.set_shader_parameter("bonnet", Vector4(float(shape["width"]) * 0.39, builder.at(0.24), builder.at((shape["cowl"] as Vector2).x - 0.03), builder.at((shape["glass_end"] as Vector2).x + 0.03)))
	return mat


static func build_car_visuals(spec: VehicleSpec) -> Dictionary:
	var root := Node3D.new()
	root.name = "ProceduralCarModel"
	var body := _get_body(spec.silhouette_type)
	var builder: CarBodyBuilder = body[0]
	var shape := builder.shape
	var width := float(shape["width"])
	var length := float(shape["length"])

	var tail_mat := _make_glow(BRAKE_LAMP_OFF)
	var glass_mat := ShaderMaterial.new()
	glass_mat.shader = GLASS_SHADER
	var paint_mat := _make_paint(spec.body_color, spec.accent_livery_color, builder)
	var materials: Dictionary = {
		CarBodyBuilder.Part.PAINT: paint_mat,
		CarBodyBuilder.Part.GLASS: glass_mat,
		CarBodyBuilder.Part.TRIM: _make_plain(Color(0.022, 0.023, 0.027)),
		CarBodyBuilder.Part.LAMP: _make_plain(Color(0.75, 0.80, 0.88), 0.15, 0.3),
		CarBodyBuilder.Part.TAIL: tail_mat,
		CarBodyBuilder.Part.AMBER: _make_plain(Color(0.78, 0.33, 0.05), 0.3),
		CarBodyBuilder.Part.CHROME: _make_plain(Color(0.74, 0.76, 0.78), 0.35, 0.2),
		CarBodyBuilder.Part.SECOND: _make_paint(spec.accent_livery_color if float(shape["two_tone"]) == 0.0 else spec.body_color, spec.accent_livery_color, builder),
	}
	var meshes: Array[ArrayMesh] = body[1]
	for skin in range(meshes.size()):
		if meshes[skin] == null:
			continue
		var part := MeshInstance3D.new()
		part.name = "Body_%s" % CarBodyBuilder.Part.keys()[skin]
		part.mesh = meshes[skin]
		part.material_override = materials[skin]
		if skin != CarBodyBuilder.Part.PAINT and skin != CarBodyBuilder.Part.GLASS and skin != CarBodyBuilder.Part.SECOND:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(part)

	_add_lettering(root, builder)

	# Headlights & twin additive cones
	var hl_rig := Node3D.new()
	hl_rig.name = "HeadlightRig"
	root.add_child(hl_rig)
	var head_mat := _make_glow(Color(2.6, 2.5, 2.1))
	var lid_mat := paint_mat.duplicate() as ShaderMaterial
	for unused: String in ["split_y", "back_door"]:
		lid_mat.set_shader_parameter(unused, -9.0)
	lid_mat.set_shader_parameter("door", Vector4(-9.0, -9.0, -9.0, -9.0))
	lid_mat.set_shader_parameter("bonnet", Vector4(9.0, -9.0, -9.0, -9.0))
	lid_mat.set_shader_parameter("bumper", Vector2(-9.0, -9.0))
	for lid in builder.get_popup_boxes():
		_add_box(hl_rig, "Lid", lid.size, lid.get_center(), lid_mat)
		var lens := _add_box(hl_rig, "Lens", Vector3(lid.size.x * 0.84, lid.size.y * 0.62, 0.02), lid.get_center() + Vector3(0.0, 0.008, -lid.size.z * 0.5 - 0.004), head_mat)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not shape["popup"]:
		var lit := MeshInstance3D.new()
		lit.name = "Lens"
		lit.mesh = meshes[CarBodyBuilder.Part.LAMP]
		lit.material_override = head_mat
		lit.position.z = -0.004
		lit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hl_rig.add_child(lit)

	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = HEADLIGHT_CONE_SHADER
	cone_mat.set_shader_parameter("beam_color", Color(0.95, 0.97, 1.0))
	cone_mat.set_shader_parameter("intensity", 0.20)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.09
	cone_mesh.bottom_radius = 1.9
	cone_mesh.height = 14.0
	cone_mesh.radial_segments = 12
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false
	for side: float in [-1.0, 1.0]:
		var cone := MeshInstance3D.new()
		cone.mesh = cone_mesh
		cone.material_override = cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.x = PI * 0.5 - 0.05      # the narrow end (top) at the lamp, the wide end far ahead and a little lower
		cone.position = builder.get_lamp_spot(side) + Vector3(0.0, -0.35, -7.0)
		hl_rig.add_child(cone)

	# One light without shadows for the asphalt ahead
	var spot := SpotLight3D.new()
	spot.name = "HeadSpotLight"
	spot.position = Vector3(0.0, 0.65, -length * 0.48)
	spot.rotation_degrees = Vector3(-11.0, 0.0, 0.0)
	spot.light_color = Color(0.95, 0.97, 1.0)
	spot.light_energy = 3.2
	spot.spot_range = 34.0
	spot.spot_angle = 36.0
	spot.shadow_enabled = false
	hl_rig.add_child(spot)

	# Brake light ribbons, drawn only while braking (Godot 4.8 native Trail3D!)
	var trails: Array[Node3D] = []
	if ClassDB.class_exists(&"Trail3D"):
		for side: float in [-1.0, 1.0]:
			var trail := ClassDB.instantiate(&"Trail3D") as Node3D
			trail.position = builder.get_tail_spot(side) + Vector3(0.0, 0.0, 0.06)
			trail.set("lifetime", 0.24)
			trail.set("width", 0.07)
			trail.set("min_section_length", 0.25)
			trail.set("color", Color(1.0, 0.10, 0.08, 0.55))
			trail.set("emitting", false)
			root.add_child(trail)
			trails.append(trail)

	# Misfiring system: flames out of the exhaust while the throttle is shut
	var flame: MeshInstance3D = null
	if spec.anti_lag:
		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.albedo_color = Color(3.6, 1.7, 0.4)
		flame = _add_box(root, "ExhaustFlame", Vector3(0.16, 0.12, 0.55), Vector3(width * 0.28, -0.06, builder.at(length) + 0.25), flame_mat)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false

	var brake_mat := ShaderMaterial.new()
	brake_mat.shader = BRAKE_DISC_SHADER
	brake_mat.set_shader_parameter("heat", 0.0)
	var tire_mat := _make_plain(Color(0.028, 0.028, 0.032), 0.92)
	var rim_mat := _make_plain(shape["rim"], 0.32, 0.35)
	var wheel_mesh := WheelBuilder.build(WHEEL_R, int(shape["spokes"]))
	var wheel_pivots: Array[Node3D] = []
	var wheel_spinners: Array[Node3D] = []
	for i in range(4):
		var side := -1.0 if i % 2 == 0 else 1.0
		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % i
		pivot.position = Vector3(side * (width * 0.5 - 0.105), 0.0, builder.get_axle_z(i >= 2))
		root.add_child(pivot)
		var spinner := Node3D.new()
		spinner.name = "Spinner"
		pivot.add_child(spinner)
		var wheel := MeshInstance3D.new()
		wheel.mesh = wheel_mesh
		wheel.set_surface_override_material(0, tire_mat)
		wheel.set_surface_override_material(1, rim_mat)
		wheel.set_surface_override_material(2, brake_mat)
		wheel.rotation.y = 0.0 if side > 0.0 else PI
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(wheel)
		wheel_pivots.append(pivot)
		wheel_spinners.append(spinner)

	return {
		"root": root,
		"paints": [paint_mat, materials[CarBodyBuilder.Part.SECOND], lid_mat, glass_mat],
		"headlight_rig": hl_rig,
		"brake_material": brake_mat,
		"tail_material": tail_mat,
		"wheel_pivots": wheel_pivots,
		"wheel_spinners": wheel_spinners,
		"trails": trails,
		"flame": flame,
	}


static func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Team names on the doors and numbers on the plates.
static func _add_lettering(root: Node3D, builder: CarBodyBuilder) -> void:
	for mark: Array in builder.shape["marks"]:
		for side: float in [-1.0, 1.0]:
			var label := _add_text(root, mark[0], mark[3], mark[4])
			label.transform = builder.get_side_spot(mark[1], mark[2], side)
	for front: bool in [true, false]:
		if String(builder.shape["plate"]).is_empty():
			continue
		var label := _add_text(root, builder.shape["plate"], 0.082, Color(0.02, 0.16, 0.08))
		label.position = builder.get_plate_spot(front) + Vector3(0.0, 0.0, -0.003 if front else 0.003)
		label.rotation.y = PI if front else 0.0


static func _add_text(root: Node3D, text: String, high_m: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = preload("res://assets/fonts/NotoSansTC-Bold.otf")
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = high_m / 64.0
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 45.0
	root.add_child(label)
	return label
