class_name ProceduralCarMesh
extends RefCounted

const TOON_CAR_SHADER := preload("res://shaders/toon_car_night.gdshader")
const BRAKE_DISC_SHADER := preload("res://shaders/brake_disc_glow.gdshader")
const HEADLIGHT_CONE_SHADER := preload("res://shaders/headlight_cone.gdshader")
const BRAKE_LAMP_ON := Color(4.4, 0.14, 0.14)     # above 1 so it glows
const BRAKE_LAMP_OFF := Color(0.16, 0.02, 0.02)   # unlit red plastic


static func build_car_visuals(spec: VehicleSpec) -> Dictionary:
	var root := Node3D.new()
	root.name = "ProceduralCarModel"

	var body_mat := ShaderMaterial.new()
	body_mat.shader = TOON_CAR_SHADER
	body_mat.set_shader_parameter("albedo_color", spec.body_color)
	body_mat.set_shader_parameter("rim_color", Color(0.55, 0.72, 1.0))
	body_mat.set_shader_parameter("rim_strength", 0.62)

	var accent_mat := ShaderMaterial.new()
	accent_mat.shader = TOON_CAR_SHADER
	accent_mat.set_shader_parameter("albedo_color", spec.accent_livery_color)
	accent_mat.set_shader_parameter("rim_color", Color(0.55, 0.72, 1.0))
	accent_mat.set_shader_parameter("rim_strength", 0.45)

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.08, 0.14, 0.94)
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.85

	var head_mat := StandardMaterial3D.new()
	head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head_mat.albedo_color = Color(2.6, 2.5, 2.1)

	var tail_mat := StandardMaterial3D.new()
	tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tail_mat.albedo_color = BRAKE_LAMP_OFF

	var brake_mat := ShaderMaterial.new()
	brake_mat.shader = BRAKE_DISC_SHADER
	brake_mat.set_shader_parameter("heat", 0.0)

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	tire_mat.roughness = 0.92

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.76, 0.80, 0.86)
	rim_mat.metallic = 0.72
	rim_mat.roughness = 0.25

	# Dimensions tailored by silhouette for crisp anime recognition
	var length := 4.18
	var width := 1.72
	var cabin_h := 0.56
	var cabin_len := 1.85
	var cabin_z := 0.18
	var has_big_wing := false
	var is_two_tone := false
	var is_mr := false

	match spec.silhouette_type:
		&"ae86":
			length = 4.15; width = 1.66; cabin_h = 0.56; cabin_len = 2.05; cabin_z = 0.34; is_two_tone = true
		&"r32":
			length = 4.46; width = 1.78; cabin_h = 0.53; cabin_len = 1.92; cabin_z = 0.16; has_big_wing = true
		&"ek9":
			length = 4.08; width = 1.70; cabin_h = 0.58; cabin_len = 2.25; cabin_z = 0.44; has_big_wing = true
		&"sw20":
			length = 4.16; width = 1.74; cabin_h = 0.46; cabin_len = 1.48; cabin_z = -0.05; has_big_wing = true; is_mr = true
		&"fc3s":
			length = 4.31; width = 1.72; cabin_h = 0.50; cabin_len = 1.95; cabin_z = 0.42; has_big_wing = true
		&"fd3s":
			length = 4.28; width = 1.80; cabin_h = 0.44; cabin_len = 1.70; cabin_z = 0.30; has_big_wing = true
		&"evo3":
			length = 4.31; width = 1.72; cabin_h = 0.62; cabin_len = 2.10; cabin_z = 0.22; has_big_wing = true
		&"evo4":
			length = 4.35; width = 1.76; cabin_h = 0.62; cabin_len = 2.05; cabin_z = 0.24; has_big_wing = true

	# Lower body hull
	var hull := _add_box(root, "BodyHull", Vector3(width, 0.52, length), Vector3(0.0, 0.30, 0.0), body_mat)
	# Two-tone lower skirt (iconic AE86 panda styling!)
	_add_box(root, "LowerSkirt", Vector3(width + 0.03, 0.22, length + 0.02), Vector3(0.0, 0.11, 0.0), accent_mat if is_two_tone else body_mat)
	# Hood accent strip
	_add_box(root, "Hood", Vector3(width - 0.10, 0.08, length * 0.34), Vector3(0.0, 0.56, -length * 0.28), accent_mat if is_two_tone else body_mat)

	# Cabin greenhouse
	var cabin := _add_box(root, "Cabin", Vector3(width - 0.24, cabin_h, cabin_len), Vector3(0.0, 0.54 + cabin_h * 0.5, cabin_z), body_mat)
	# Wraparound dark glass band
	_add_box(root, "GlassBand", Vector3(width - 0.20, cabin_h * 0.64, cabin_len - 0.14), Vector3(0.0, 0.52 + cabin_h * 0.52, cabin_z), glass_mat)

	if is_mr:
		# Side intakes & engine deck
		_add_box(root, "EngineDeck", Vector3(width - 0.32, 0.12, 0.85), Vector3(0.0, 0.62, 1.05), accent_mat)

	if has_big_wing:
		_add_box(root, "RearWingBlade", Vector3(width - 0.06, 0.06, 0.28), Vector3(0.0, 0.96, length * 0.44), accent_mat)
		_add_box(root, "WingStrutL", Vector3(0.07, 0.38, 0.14), Vector3(-width * 0.34, 0.75, length * 0.44), accent_mat)
		_add_box(root, "WingStrutR", Vector3(0.07, 0.38, 0.14), Vector3(width * 0.34, 0.75, length * 0.44), accent_mat)

	# Avoid unused local warnings
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Headlights & twin additive cones
	var hl_rig := Node3D.new()
	hl_rig.name = "HeadlightRig"
	root.add_child(hl_rig)

	var hl_l := _add_box(hl_rig, "HeadLampL", Vector3(0.32, 0.12, 0.08), Vector3(-width * 0.34, 0.38, -length * 0.5 - 0.01), head_mat)
	var hl_r := _add_box(hl_rig, "HeadLampR", Vector3(0.32, 0.12, 0.08), Vector3(width * 0.34, 0.38, -length * 0.5 - 0.01), head_mat)
	hl_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hl_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = HEADLIGHT_CONE_SHADER
	cone_mat.set_shader_parameter("beam_color", Color(0.95, 0.97, 1.0))
	cone_mat.set_shader_parameter("intensity", 0.24)

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.20
	cone_mesh.bottom_radius = 1.9
	cone_mesh.height = 14.0
	cone_mesh.radial_segments = 10
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false

	for side_x in [-width * 0.32, width * 0.32]:
		var cone := MeshInstance3D.new()
		cone.mesh = cone_mesh
		cone.material_override = cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.x = -PI * 0.5 + 0.08
		cone.position = Vector3(side_x, 0.28, -length * 0.5 - 6.8)
		hl_rig.add_child(cone)

	# 1 unshadowed SpotLight3D projecting light onto the asphalt ahead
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

	# Taillights
	_add_box(root, "TailLampL", Vector3(0.38, 0.13, 0.08), Vector3(-width * 0.32, 0.40, length * 0.5 + 0.01), tail_mat)
	_add_box(root, "TailLampR", Vector3(0.38, 0.13, 0.08), Vector3(width * 0.32, 0.40, length * 0.5 + 0.01), tail_mat)

	# Brake light ribbons, drawn only while braking (Godot 4.8 native Trail3D!)
	var trails: Array[Node3D] = []
	if ClassDB.class_exists(&"Trail3D"):
		for side_x in [-width * 0.34, width * 0.34]:
			var trail := ClassDB.instantiate(&"Trail3D") as Node3D
			trail.position = Vector3(side_x, 0.40, length * 0.5 + 0.06)
			trail.set("lifetime", 0.32)
			trail.set("width", 0.16)
			trail.set("min_section_length", 0.25)
			trail.set("color", Color(1.0, 0.10, 0.08, 0.70))
			trail.set("emitting", false)
			root.add_child(trail)
			trails.append(trail)

	# Misfiring system: flames out of the exhaust while the throttle is shut
	var flame: MeshInstance3D = null
	if spec.anti_lag:
		var flame_mat := StandardMaterial3D.new()
		flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame_mat.albedo_color = Color(3.6, 1.7, 0.4)
		flame = _add_box(root, "ExhaustFlame", Vector3(0.16, 0.12, 0.55), Vector3(width * 0.28, 0.16, length * 0.5 + 0.28), flame_mat)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false

	# 4 articulated wheel pivots + glowing brake discs
	var wheel_offsets := [
		Vector3(-width * 0.48, 0.0, -1.26),  # FL
		Vector3(width * 0.48, 0.0, -1.26),   # FR
		Vector3(-width * 0.48, 0.0, 1.24),   # RL
		Vector3(width * 0.48, 0.0, 1.24),    # RR
	]
	var wheel_pivots: Array[Node3D] = []
	var wheel_spinners: Array[Node3D] = []

	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.31
	tire_mesh.bottom_radius = 0.31
	tire_mesh.height = 0.24
	tire_mesh.radial_segments = 14

	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.21
	rim_mesh.bottom_radius = 0.21
	rim_mesh.height = 0.25
	rim_mesh.radial_segments = 10

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.165
	disc_mesh.bottom_radius = 0.165
	disc_mesh.height = 0.26
	disc_mesh.radial_segments = 10

	for i in range(4):
		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % i
		pivot.position = wheel_offsets[i]
		root.add_child(pivot)

		var spinner := Node3D.new()
		spinner.name = "Spinner"
		pivot.add_child(spinner)

		var tire_mi := MeshInstance3D.new()
		tire_mi.mesh = tire_mesh
		tire_mi.material_override = tire_mat
		tire_mi.rotation.z = PI * 0.5
		tire_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(tire_mi)

		var rim_mi := MeshInstance3D.new()
		rim_mi.mesh = rim_mesh
		rim_mi.material_override = rim_mat
		rim_mi.rotation.z = PI * 0.5
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(rim_mi)

		var disc_mi := MeshInstance3D.new()
		disc_mi.mesh = disc_mesh
		disc_mi.material_override = brake_mat
		disc_mi.rotation.z = PI * 0.5
		disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(disc_mi)

		wheel_pivots.append(pivot)
		wheel_spinners.append(spinner)

	return {
		"root": root,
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
