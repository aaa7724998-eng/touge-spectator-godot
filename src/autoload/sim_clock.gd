extends Node

signal playback_speed_changed(speed_scale: float)

const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 1.5, 2.0]

var user_speed_scale: float = 1.0
var _target_scale: float = 1.0
var _slowmo_remaining: float = 0.0
var _cooldown_remaining: float = 0.0
var _is_active: bool = false
var _enabled: bool = true

const HOLD_SCALE: float = 0.05             # as good as still; everybody divides by at least this much
var _hold_s: float = 0.0
const THINK_SCALE: float = 0.1             # while the strategist thinks (Strategist)
var _thinks: bool = false

var min_cooldown_sec: float = 8.0


func _process(delta: float) -> void:
	var safe_scale := maxf(Engine.time_scale, 0.05)
	var real_dt := minf(delta / safe_scale, 0.1)

	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(0.0, _cooldown_remaining - real_dt)

	if _hold_s > 0.0:
		_hold_s -= real_dt
		Engine.time_scale = HOLD_SCALE
		return

	if _thinks:
		Engine.time_scale = lerpf(Engine.time_scale, THINK_SCALE, clampf(real_dt * 14.0, 0.0, 1.0))
		return

	if _slowmo_remaining > 0.0:
		_slowmo_remaining -= real_dt
		if _slowmo_remaining <= 0.0:
			_target_scale = user_speed_scale
			if _is_active:
				_is_active = false
				EventBus.slowmo_state_changed.emit(false)
	else:
		_target_scale = user_speed_scale

	Engine.time_scale = lerpf(Engine.time_scale, _target_scale, clampf(real_dt * 9.0, 0.0, 1.0))
	if absf(Engine.time_scale - _target_scale) < 0.01:
		Engine.time_scale = _target_scale


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled:
		reset_immediate()


func set_user_speed_scale(scale: float) -> void:
	user_speed_scale = clampf(scale, 0.5, 2.5)
	if not _is_active:
		_target_scale = user_speed_scale
		Engine.time_scale = user_speed_scale
	playback_speed_changed.emit(user_speed_scale)


func cycle_user_speed_scale() -> float:
	var best_idx := 0
	var best_diff := INF
	for i in range(SPEED_OPTIONS.size()):
		var diff := absf(SPEED_OPTIONS[i] - user_speed_scale)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	var next_scale := SPEED_OPTIONS[(best_idx + 1) % SPEED_OPTIONS.size()]
	set_user_speed_scale(next_scale)
	return next_scale


## The race stands still for a moment, then slow motion or normal speed goes on.
func hold(real_sec: float) -> void:
	if _enabled:
		_hold_s = clampf(real_sec, 0.0, 1.5)


## The race nearly stands still for as long as somebody has to make up their mind
func think(on: bool) -> void:
	_thinks = on and _enabled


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
	_hold_s = 0.0
	_thinks = false
	_slowmo_remaining = 0.0
	_target_scale = user_speed_scale
	Engine.time_scale = user_speed_scale
	if _is_active:
		_is_active = false
		EventBus.slowmo_state_changed.emit(false)
