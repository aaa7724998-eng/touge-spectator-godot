class_name CarVoice
extends Node3D

## What one car sounds like: engine, turbo, tires, wind, the barrier. The sounds are made by tools/make_sounds.py.
## Each engine has loops at three revs, with the foot down and off; they are blended and tuned to the revs of the moment.
## Only listens to the car, never touches it.

const BUS: StringName = &"Cars"
const LAYER_RPM: Dictionary = {"low": 2400.0, "mid": 4400.0, "high": 7000.0}
const ENGINES: Dictionary = {   # chassis code -> engine
	"AE86": "twincam", "AE86T": "twincam", "NA6CE": "twincam", "EG6": "vtec", "DC2": "vtec", "BNR32": "six",
	"FC3S": "rotary", "FD3S": "rotary", "S15": "turbofour", "RPS13": "turbofour", "SW20": "turbofour",
	"CE9A": "rallyfour", "CN9A": "rallyfour", "GC8": "boxer",
}
const FLUTTERS: Array[String] = ["BNR32", "FC3S", "FD3S"]       # no valve to let the air out: it chops back through the turbo
const SILENT: float = 0.004
const SOUND_MPS: float = 343.0

static var _streams: Dictionary = {}

var car: TougeVehicle = null
var on_air: bool = false
var _loops: Dictionary = {}                # name -> AudioStreamPlayer3D
var _shots: Dictionary = {}
var _engine: String = ""
var _load: float = 0.0
var _air: float = 0.0                      # 0..1, fades the whole car in and out
var _rpm: float = 1000.0
var _squeal: float = 0.0
var _foot_was_down: bool = false
var _boost_was: float = 0.0
var _hiss_wait: float = 0.0
var _flame_was: bool = false
var _pitch: float = 1.0                    # Doppler


static func make_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, BUS)
	AudioServer.set_bus_volume_db(bus, 3.0)
	var hills := AudioEffectReverb.new()      # the mountain answers, faintly
	hills.room_size = 0.75
	hills.damping = 0.7
	hills.hipass = 0.25
	hills.dry = 1.0
	hills.wet = 0.09
	AudioServer.add_bus_effect(bus, hills)
	AudioServer.add_bus_effect(bus, AudioEffectHardLimiter.new())


static func is_muted() -> bool:
	var bus := AudioServer.get_bus_index(BUS)
	return bus >= 0 and AudioServer.is_bus_mute(bus)


static func set_muted(muted: bool) -> void:
	make_bus()
	AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS), muted)


static func get_stream(sound: String, loops: bool) -> AudioStreamWAV:
	if not _streams.has(sound):
		var stream := load("res://assets/sounds/%s.wav" % sound) as AudioStreamWAV
		if stream != null and loops:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		_streams[sound] = stream
	return _streams[sound]


func listen_to(vehicle: TougeVehicle) -> void:
	make_bus()
	car = vehicle
	var engine: String = ENGINES.get(car.vehicle_spec.chassis_code, "turbofour")
	if engine != _engine:
		_engine = engine
		for layer: String in LAYER_RPM:
			for load_name: String in ["on", "off"]:
				_set_loop("%s_%s" % [layer, load_name], "%s_%s_%s" % [engine, layer, load_name])
	for sound: String in ["squeal", "wind", "whistle", "scrape", "grate"]:
		_set_loop(sound, sound)
	for sound: String in ["blow_off", "flutter", "bang", "crash"]:
		if not _shots.has(sound):
			_shots[sound] = _make_player(sound, false)
	_rpm = car.vehicle_spec.idle_rpm


func _set_loop(key: String, sound: String) -> void:
	if not _loops.has(key):
		_loops[key] = _make_player(sound, true)
	var player: AudioStreamPlayer3D = _loops[key]
	player.stream = get_stream(sound, true)
	player.volume_linear = 0.0
	player.play(randf() * 0.5)
	player.stream_paused = true


func _make_player(sound: String, loops: bool) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = get_stream(sound, loops)
	player.bus = BUS
	player.unit_size = 9.0
	player.max_db = 3.0
	player.max_distance = 420.0
	player.attenuation_filter_cutoff_hz = 6000.0
	player.panning_strength = 0.8
	add_child(player)
	return player


func _play_loop(key: String, loud: float, pitch: float = 1.0) -> void:
	var player: AudioStreamPlayer3D = _loops[key]
	loud *= _air
	player.stream_paused = loud < SILENT
	if loud >= SILENT:
		player.volume_linear = loud
		player.pitch_scale = clampf(pitch * _pitch, 0.1, 4.0)


func shout(sound: String, loud: float, pitch: float = 1.0) -> void:
	if _air < 0.05 or not _shots.has(sound):
		return
	var player: AudioStreamPlayer3D = _shots[sound]
	player.volume_linear = loud * _air
	player.pitch_scale = pitch * _pitch
	player.play()


## How loud each revs layer is: even power on the way from one to the next.
static func get_layer_shares(rpm: float) -> Dictionary:
	var out := {"low": 0.0, "mid": 0.0, "high": 0.0}
	var below := "low" if rpm < LAYER_RPM["mid"] else "mid"
	var above := "mid" if below == "low" else "high"
	var t := smoothstep(0.2, 0.8, clampf(inverse_lerp(LAYER_RPM[below], LAYER_RPM[above], rpm), 0.0, 1.0))
	out[below] = cos(t * PI * 0.5)
	out[above] = sin(t * PI * 0.5)
	return out


## real_dt: seconds of the viewer. slow: 1 = normal speed, less in slow motion (everything sinks in pitch).
func hear(real_dt: float, slow: float, eye: Vector3, eye_moves: Vector3) -> void:
	if car == null or car.vehicle_spec == null:
		return
	var spec := car.vehicle_spec
	global_position = car.global_position + Vector3.UP * 0.4
	_air = move_toward(_air, 1.0 if on_air else 0.0, real_dt / 0.8)
	_hiss_wait -= real_dt

	# Coming closer it sounds higher, going away lower: the howl of a car that flies past the camera
	var towards := (eye - global_position).normalized()
	var closing := clampf((car.linear_velocity - eye_moves).dot(towards), -70.0, 70.0)
	_pitch = lerpf(_pitch, SOUND_MPS / (SOUND_MPS - closing) * sqrt(clampf(slow, 0.2, 1.0)), 1.0 - exp(-real_dt * 14.0))

	var foot := car.throttle_input
	var rpm := car.drivetrain.current_rpm
	if car.race_frozen:   # on the grid they play with the throttle, each at their own pace
		var beat := fmod(Time.get_ticks_msec() * 0.001 * (0.62 + 0.13 * car.slot_index) + car.slot_index * 0.4, 1.0)
		foot = 1.0 if beat < 0.28 else 0.0
		rpm = lerpf(spec.idle_rpm, spec.redline_rpm * 0.72, smoothstep(0.0, 0.28, beat) * (1.0 - smoothstep(0.30, 0.85, beat)))
	elif car.drivetrain._shift_cooldown > 0.10:
		foot = 0.0
	_load = lerpf(_load, foot, 1.0 - exp(-real_dt * 22.0))
	_rpm = lerpf(_rpm, rpm, 1.0 - exp(-real_dt * 30.0))

	var high := clampf(inverse_lerp(spec.idle_rpm, spec.redline_rpm, _rpm), 0.0, 1.0)
	var loud := 0.30 + 0.62 * high
	var shares := get_layer_shares(_rpm)
	for layer: String in shares:
		var tune: float = _rpm / LAYER_RPM[layer]
		_play_loop(layer + "_on", shares[layer] * loud * sqrt(_load), tune)
		_play_loop(layer + "_off", shares[layer] * loud * 0.55 * sqrt(1.0 - _load), tune)

	_hear_turbo(high)

	# Rubber: a tire sings a little before it lets go
	var sliding := 0.0
	if not car.race_frozen:
		for wheel in range(mini(car._wheel_rays.size(), 4)):
			sliding = maxf(sliding, SkidMarks.get_black(car, wheel, car._wheel_rays[wheel].global_position))
	_squeal = lerpf(_squeal, sliding, 1.0 - exp(-real_dt * (12.0 if sliding > _squeal else 6.0)))
	_play_loop("squeal", 0.42 * _squeal, 0.86 + 0.20 * _squeal + 0.10 * clampf(car.speed_mps / 40.0, 0.0, 1.0))
	_play_loop("wind", 0.55 * pow(clampf(car.speed_mps / 55.0, 0.0, 1.0), 1.5), 0.8 + car.speed_mps * 0.008)
	_play_loop("scrape", 0.6 * smoothstep(3.0, 20.0, car.speed_mps) if car.is_touching_wall else 0.0, 0.9 + car.speed_mps * 0.004)
	_play_loop("grate", 0.55 if car.is_gutter_hooked else 0.0, clampf(car.speed_mps / 16.0, 0.4, 2.0))


func _hear_turbo(high: float) -> void:
	var spec := car.vehicle_spec
	var boost := car.drivetrain.turbo_boost if spec.has_turbo and not car.race_frozen else 0.0
	_play_loop("whistle", 0.10 * boost * boost * (0.3 + 0.7 * _load), 0.75 + 0.9 * boost * (0.4 + 0.6 * high))
	var foot_down := car.throttle_input > 0.55 and car.drivetrain._shift_cooldown <= 0.10
	if spec.has_turbo and _foot_was_down and not foot_down and _boost_was > 0.45 and _hiss_wait <= 0.0:
		_hiss_wait = 0.7
		shout("flutter" if spec.chassis_code in FLUTTERS else "blow_off", 0.42 * _boost_was, randf_range(0.93, 1.07))
	_foot_was_down = foot_down
	_boost_was = boost
	var flame := car._flame != null and car._flame.visible and not car.race_frozen
	if flame and not _flame_was:
		shout("bang", randf_range(0.35, 0.65), randf_range(0.85, 1.2))
	_flame_was = flame
