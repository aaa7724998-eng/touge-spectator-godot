class_name RoadWake
extends GPUParticles3D

## What a car throws up behind it: the leaves of this mountain, or its snow. The more lies there, the faster it is
## driven over and the closer to the edge (where nobody sweeps it away), the more flies.

const LEAVES_MOST: int = 150
const SNOW_MOST: int = 46
const HARDLY_ANY: float = 0.05

var _lies: float = 0.0                     # 0..1, how much there is on this road


func _init() -> void:
	name = "RoadWake"
	emitting = false
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 20, 60))


func dress(track_id: StringName) -> void:
	var look := MountainScenery.get_look(track_id)
	var snow: bool = look.get("snow", false)
	_lies = 1.0 if snow else float(look["leaves"])
	emitting = false
	if _lies < HARDLY_ANY:
		return
	amount = SNOW_MOST if snow else LEAVES_MOST
	lifetime = 1.0 if snow else 1.7
	var fly := ParticleProcessMaterial.new()
	fly.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fly.emission_box_extents = Vector3(0.85, 0.05, 0.5)
	fly.direction = Vector3(0.0, 1.0, 0.25)
	fly.spread = 55.0
	fly.inherit_velocity_ratio = 0.22 if snow else 0.30     # the air behind the car drags them along
	fly.damping_min = 1.5
	fly.damping_max = 4.0
	process_material = fly
	var quad := QuadMesh.new()
	if snow:
		fly.initial_velocity_min = 0.4
		fly.initial_velocity_max = 2.3
		fly.gravity = Vector3(0.0, -0.4, 0.0)
		fly.scale_min = 0.5
		fly.scale_max = 1.5
		fly.color_ramp = _make_ramp()
		quad.size = Vector2(0.95, 0.75)
		var powder := StandardMaterial3D.new()
		powder.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		powder.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		powder.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		powder.albedo_color = Color(0.66, 0.73, 0.92, 0.42)
		powder.albedo_texture = _make_puff()
		powder.vertex_color_use_as_albedo = true
		quad.material = powder
	else:
		fly.initial_velocity_min = 1.0
		fly.initial_velocity_max = 4.2
		fly.gravity = Vector3(0.0, -3.4, 0.0)
		fly.scale_min = 0.7
		fly.scale_max = 1.4
		quad.size = Vector2(0.21, 0.24)
		var leaf := ShaderMaterial.new()
		leaf.shader = preload("res://shaders/leaf_wake.gdshader")
		leaf.set_shader_parameter("leaf", look["leaf_road"])
		quad.material = leaf
	draw_pass_1 = quad


## 0..1 of what could fly.
static func get_share(lies: float, speed_mps: float, from_middle: float) -> float:
	var swept := 0.40 + 0.60 * smoothstep(0.18, 0.42, absf(from_middle))     # wheels keep the lanes clean
	return clampf(lies * 1.25, 0.0, 1.0) * smoothstep(6.0, 34.0, speed_mps) * swept


func follow(car: TougeVehicle, running: bool) -> void:
	if _lies < HARDLY_ANY:
		return
	var there := car.get_global_transform_interpolated()
	global_transform = there * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.22, 1.5))
	var width := 8.0
	if car.track_query != null:
		width = float(car.track_query.sample_at(car.track_progress_m)["width"])
	var share := get_share(_lies, car.speed_mps, car.lateral_offset_m / width) * ThermalGovernor.get_particle_amount() / 36.0
	emitting = running and not car.race_frozen and share > 0.02
	amount_ratio = clampf(share, 0.02, 1.0)


static func _make_puff() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var puff := GradientTexture2D.new()
	puff.gradient = fade
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	return puff


static func _make_ramp() -> GradientTexture1D:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	return ramp


## Steel on steel: the inside wheels in the drain.
static func make_drain_sparks() -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.name = "DrainSparks"
	sparks.amount = 130
	sparks.lifetime = 0.45
	sparks.emitting = false
	sparks.local_coords = false
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 10, 24))
	var fly := ParticleProcessMaterial.new()
	fly.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fly.emission_box_extents = Vector3(0.10, 0.02, 0.15)      # under the front wheel
	fly.direction = Vector3(0.0, 0.75, 1.0)
	fly.spread = 38.0
	fly.initial_velocity_min = 3.0
	fly.initial_velocity_max = 7.5
	fly.gravity = Vector3(0.0, -12.0, 0.0)
	fly.particle_flag_align_y = true
	sparks.process_material = fly
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.11, 0.012)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(3.6, 2.0, 0.6)
	streak.material = glow
	sparks.draw_pass_1 = streak
	var shine := OmniLight3D.new()            # what makes the wheel stand out of the dark
	shine.name = "Shine"
	shine.light_color = Color(1.0, 0.62, 0.25)
	shine.omni_range = 2.6
	shine.position = Vector3(0.0, 0.10, 0.35)
	shine.visible = false
	sparks.add_child(shine)
	return sparks
