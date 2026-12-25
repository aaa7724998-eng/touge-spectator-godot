class_name CarPortrait
extends TextureRect

## A car drawn like a panel of a comic: rendered once in a studio of its own, then only a picture.

var _studio: SubViewport = null
var _stand: Node3D = null
var _camera: Camera3D = null
var _shown: VehicleSpec = null
## Where the camera stands around the car, in degrees (0 looks at the nose), how high, and how wide it sees.
var angle_deg: float = 38.0
var height_m: float = 0.75
var fov: float = 17.5
var lights_on: bool = true


static func make(p_angle: float, p_size: Vector2i = Vector2i(960, 560), p_outline: float = 7.0) -> CarPortrait:
	var portrait := CarPortrait.new()
	portrait.angle_deg = p_angle
	portrait._build(p_size, p_outline)
	return portrait


func _build(pixels: Vector2i, outline_px: float) -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cutout.gdshader")
	mat.set_shader_parameter("outline_px", outline_px)
	material = mat
	_studio = SubViewport.new()
	_studio.size = pixels
	_studio.transparent_bg = true
	_studio.own_world_3d = true
	_studio.msaa_3d = Viewport.MSAA_4X
	_studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_studio.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # one picture, taken at once
	add_child(_studio)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.85)
	env.ambient_light_energy = 0.75
	world.environment = env
	_studio.add_child(world)
	for lamp: Array in [[Vector3(-38.0, 150.0, 0.0), 1.35, Color(1.0, 0.97, 0.90)], [Vector3(-15.0, -70.0, 0.0), 0.5, Color(0.55, 0.70, 1.0)]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = lamp[0]
		light.light_energy = lamp[1]
		light.light_color = lamp[2]
		_studio.add_child(light)
	_stand = Node3D.new()
	_studio.add_child(_stand)
	_camera = Camera3D.new()
	_studio.add_child(_camera)
	texture = _studio.get_texture()


func show_car(spec: VehicleSpec) -> void:
	if spec == null or spec == _shown:
		return
	_shown = spec
	for old in _stand.get_children():
		old.queue_free()
	var built := ProceduralCarMesh.build_car_visuals(spec)
	var car: Node3D = built["root"]
	_stand.add_child(car)
	(built["headlight_rig"] as Node3D).visible = lights_on
	for part in (built["headlight_rig"] as Node3D).get_children():
		if part is SpotLight3D or String(part.name).contains("Cone") or (part is MeshInstance3D and (part as MeshInstance3D).mesh is CylinderMesh):
			(part as Node3D).visible = false   # no beam in a studio
	var turn := deg_to_rad(angle_deg)
	_camera.fov = fov
	_camera.position = Vector3(sin(turn) * 9.4, height_m, -cos(turn) * 9.4)
	_camera.look_at_from_position(_camera.position, Vector3(0.0, 0.22, 0.0))
	_studio.render_target_update_mode = SubViewport.UPDATE_ONCE
