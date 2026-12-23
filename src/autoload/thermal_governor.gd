extends Node

enum ThermalTier { TIER_0_OPTIMAL = 0, TIER_1_BALANCED = 1, TIER_2_COOLING = 2 }

var current_tier: ThermalTier = ThermalTier.TIER_0_OPTIMAL
var preferred_fps_cap: int = 60
var session_seconds: float = 0.0
var rolling_frame_ms: float = 10.0

var _samples: PackedFloat32Array = PackedFloat32Array()
var _sample_timer: float = 0.0
var _eval_timer: float = 0.0

# Bound references registered by active race stage
var _moon_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _particle_nodes: Array[GPUParticles3D] = []


func _ready() -> void:
	Engine.max_fps = preferred_fps_cap


func _process(delta: float) -> void:
	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.25)
	session_seconds += real_dt

	_samples.append(real_dt * 1000.0)
	_sample_timer += real_dt
	_eval_timer += real_dt

	if _eval_timer >= 5.0 and _samples.size() > 10:
		var total := 0.0
		for ms in _samples:
			total += ms
		rolling_frame_ms = total / float(_samples.size())
		_samples.clear()
		_eval_timer = 0.0
		_evaluate_thermal_tier()


func register_stage_targets(moon: DirectionalLight3D, env: WorldEnvironment, particles: Array[GPUParticles3D]) -> void:
	_moon_light = moon
	_world_env = env
	_particle_nodes = particles
	_apply_tier_settings()


func set_preferred_fps_cap(target_fps: int) -> void:
	preferred_fps_cap = clampi(target_fps, 30, 120)
	if current_tier == ThermalTier.TIER_2_COOLING:
		Engine.max_fps = mini(preferred_fps_cap, 60)
	else:
		Engine.max_fps = preferred_fps_cap
	EventBus.fps_preference_changed.emit(preferred_fps_cap)


func get_tier_label_key() -> String:
	match current_tier:
		ThermalTier.TIER_0_OPTIMAL:
			return "HUD_THERMAL_T0"
		ThermalTier.TIER_1_BALANCED:
			return "HUD_THERMAL_T1"
		_:
			return "HUD_THERMAL_T2"


func get_render_scale() -> float:
	match current_tier:
		ThermalTier.TIER_0_OPTIMAL:
			return 0.85
		ThermalTier.TIER_1_BALANCED:
			return 0.75
		_:
			return 0.65


func get_particle_amount() -> int:
	match current_tier:
		ThermalTier.TIER_0_OPTIMAL:
			return 36
		ThermalTier.TIER_1_BALANCED:
			return 24
		_:
			return 16


func _evaluate_thermal_tier() -> void:
	var target := ThermalTier.TIER_0_OPTIMAL
	if rolling_frame_ms > 15.5:
		target = ThermalTier.TIER_2_COOLING
	elif rolling_frame_ms > 13.5 or session_seconds > 1200.0:
		target = ThermalTier.TIER_1_BALANCED

	if target != current_tier:
		current_tier = target
		_apply_tier_settings()
		EventBus.thermal_tier_changed.emit(int(current_tier), get_tier_label_key())


func _apply_tier_settings() -> void:
	var vp := get_viewport()
	if vp != null and DisplayServer.get_name() != "headless":
		vp.scaling_3d_scale = get_render_scale()

	if _moon_light != null and is_instance_valid(_moon_light):
		_moon_light.shadow_enabled = (current_tier == ThermalTier.TIER_0_OPTIMAL)

	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var env := _world_env.environment
		env.glow_enabled = (current_tier != ThermalTier.TIER_2_COOLING)

	var p_amount := get_particle_amount()
	for p in _particle_nodes:
		if is_instance_valid(p):
			p.amount = p_amount

	if current_tier == ThermalTier.TIER_2_COOLING:
		Engine.max_fps = mini(preferred_fps_cap, 60)
	else:
		Engine.max_fps = preferred_fps_cap
