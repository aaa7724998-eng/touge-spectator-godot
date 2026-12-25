class_name Snowfall
extends GPUParticles3D

## Flakes in a box that travels with the camera; the flakes themselves stay where they are.

const BOX_M := Vector3(14.0, 7.0, 14.0)


func _ready() -> void:
	name = "Snowfall"
	amount = 420
	lifetime = 3.0
	preprocess = 3.0
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(-BOX_M * 3.0, BOX_M * 6.0)
	var fall := ParticleProcessMaterial.new()
	fall.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fall.emission_box_extents = BOX_M
	fall.direction = Vector3(0.35, -1.0, 0.1)
	fall.spread = 18.0
	fall.initial_velocity_min = 1.0
	fall.initial_velocity_max = 2.0
	fall.gravity = Vector3.ZERO
	process_material = fall
	var flake := QuadMesh.new()
	flake.size = Vector2(0.045, 0.045)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.62, 0.68, 0.80)
	flake.material = mat
	draw_pass_1 = flake


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		global_position = camera.global_position - camera.global_basis.z * 11.0 + Vector3.UP * 2.0
