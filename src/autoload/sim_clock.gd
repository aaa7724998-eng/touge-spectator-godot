extends Node

var _target_scale: float = 1.0
var _slowmo_remaining: float = 0.0
var _cooldown_remaining: float = 0.0
var _is_active: bool = false
var _enabled: bool = true

var min_cooldown_sec: float = 8.0


func _process(delta: float) -> void:
	# Compute unscaled real time delta regardless of Engine.time_scale
	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)

	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(0.0, _cooldown_remaining - real_dt)

	if _slowmo_remaining > 0.0:
		_slowmo_remaining -= real_dt
		if _slowmo_remaining <= 0.0:
			_target_scale = 1.0
			if _is_active:
				_is_active = false
				EventBus.slowmo_state_changed.emit(false)

	Engine.time_scale = lerpf(Engine.time_scale, _target_scale, clampf(real_dt * 9.0, 0.0, 1.0))
	if absf(Engine.time_scale - _target_scale) < 0.01:
		Engine.time_scale = _target_scale


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled:
		reset_immediate()


func trigger_slowmo(scale: float = 0.34, duration_real_sec: float = 1.15) -> bool:
	if not _enabled:
		return false
	if _cooldown_remaining > 0.0 or _is_active:
		return false
	_target_scale = clampf(scale, 0.2, 0.85)
	_slowmo_remaining = clampf(duration_real_sec, 0.35, 2.5)
	_cooldown_remaining = min_cooldown_sec
	_is_active = true
	EventBus.slowmo_state_changed.emit(true)
	return true


func is_slowmo_active() -> bool:
	return _is_active


func reset_immediate() -> void:
	_slowmo_remaining = 0.0
	_target_scale = 1.0
	Engine.time_scale = 1.0
	if _is_active:
		_is_active = false
		EventBus.slowmo_state_changed.emit(false)
