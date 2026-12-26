class_name RaceEffects
extends Node3D

## What the race leaves for eyes and ears: rubber on the road, the lights of the chaser on the car ahead, knocks and
## the sound of both cars. It watches the cars and never changes how they drive.

const RUB_EVERY_S: float = 0.45
const BUMP_MPS: float = 0.9                # sudden change of speed of both cars that counts as touching
const BUMP_REACH_M: float = 5.4
const LAMP_FADE: float = 9.0               # per second: lights switched off are gone at once, but do not blink

var marks: SkidMarks = SkidMarks.new()
var voices: Array[CarVoice] = []
var wakes: Array[RoadWake] = []
var _drain_sparks: Array[GPUParticles3D] = []
var _hooked: Array[bool] = [false, false]
var _pages: int = 0                        # drawn pages in this race
var _page_s: float = 0.0                   # since the last one
var _in_spurt: bool = false
var _cars: Array[TougeVehicle] = []
var _camera: Camera3D = null
var _track_id: StringName = &""
var _walls: Array[int] = [0, 0]
var _speeds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _wait: Array[float] = [0.0, 0.0]
var _beams: Array[float] = [0.0, 0.0]
var _eye: Vector3 = Vector3.ZERO
var _eye_moves: Vector3 = Vector3.ZERO
var _running: bool = false


func _init() -> void:
	name = "RaceEffects"
	add_child(marks)
	EventBus.overtake_occurred.connect(_on_overtake)
	EventBus.last_spurt_started.connect(func(_leader: int, _gap: float) -> void: _in_spurt = true)
	EventBus.round_started.connect(func(_round: int, _lead: int) -> void: _in_spurt = false)


func setup(car_a: TougeVehicle, car_b: TougeVehicle, camera: Camera3D, track_id: StringName) -> void:
	_cars = [car_a, car_b]
	_camera = camera
	_running = false
	_pages = 0
	_in_spurt = false
	if track_id != _track_id:
		_track_id = track_id
		marks.wipe()
	forget()
	if DisplayServer.get_name() == "headless":
		return   # nobody listens
	while voices.size() < 2:
		var voice := CarVoice.new()
		voices.append(voice)
		add_child(voice)
		var wake := RoadWake.new()
		wakes.append(wake)
		add_child(wake)
		var sparks := RoadWake.make_drain_sparks()
		_drain_sparks.append(sparks)
		add_child(sparks)
	for wake in wakes:
		wake.dress(track_id)
	for slot in range(2):
		voices[slot].listen_to(_cars[slot])


## The cars were put somewhere: what was before does not count.
func forget() -> void:
	marks.lift_all()
	for slot in range(_cars.size()):
		_walls[slot] = _cars[slot].wall_hits
		_speeds[slot] = _cars[slot].linear_velocity
		_wait[slot] = 0.0


func set_running(on: bool) -> void:
	_running = on
	for voice in voices:
		voice.on_air = on


func _physics_process(delta: float) -> void:
	if not _running:
		return
	var jumps: Array[float] = [0.0, 0.0]
	for slot in range(2):
		var car := _cars[slot]
		if car.race_frozen:
			forget()
			return
		marks.follow(car, slot)
		_wait[slot] = maxf(0.0, _wait[slot] - delta)
		jumps[slot] = (car.linear_velocity - _speeds[slot]).length()
		_speeds[slot] = car.linear_velocity
	var at_walls := false
	for slot in range(2):
		var car := _cars[slot]
		at_walls = at_walls or car.is_touching_wall
		if car.wall_hits < _walls[slot]:
			_walls[slot] = car.wall_hits
		if car.wall_hits > _walls[slot]:
			_walls[slot] = car.wall_hits
			_knock(slot, clampf(0.25 + car.last_wall_impact_mps * 0.11, 0.3, 1.0))
		elif car.is_touching_wall and car.speed_mps > 6.0 and _wait[slot] <= 0.0:
			_knock(slot, 0.12)
	# Door to door. A car put back on the road jumps too, but alone.
	if not at_walls and minf(jumps[0], jumps[1]) > BUMP_MPS * 0.35 and maxf(jumps[0], jumps[1]) > BUMP_MPS and maxf(jumps[0], jumps[1]) < 15.0:
		if _wait[0] <= 0.0 and _cars[0].global_position.distance_to(_cars[1].global_position) < BUMP_REACH_M:
			_knock(0, clampf(maxf(jumps[0], jumps[1]) * 0.14, 0.15, 0.8))
			_wait[1] = RUB_EVERY_S


func _knock(slot: int, strength: float) -> void:
	_wait[slot] = RUB_EVERY_S
	EventBus.car_knocked.emit(slot, strength)
	if slot < voices.size() and strength > 0.2:
		voices[slot].shout("crash", 0.35 + 0.75 * strength, lerpf(1.25, 0.85, strength))


func _process(delta: float) -> void:
	if _cars.is_empty() or _camera == null:
		return
	var real_dt := clampf(delta / maxf(Engine.time_scale, 0.05), 0.0001, 0.1)
	_page_s += real_dt
	_light_each_other(real_dt)
	for slot in range(wakes.size()):
		wakes[slot].follow(_cars[slot], _running)
		_show_drain(slot)
	if voices.is_empty():
		return
	var eye := _camera.global_position
	var moved := (eye - _eye) / maxf(delta, 0.0001)
	if moved.length() < 90.0:   # else the picture cut to another camera
		_eye_moves = _eye_moves.lerp(moved, 1.0 - exp(-real_dt * 10.0))
	_eye = eye
	for voice in voices:
		voice.hear(real_dt, Engine.time_scale / maxf(SimClock.user_speed_scale, 0.05), eye, _eye_moves)


func _show_drain(slot: int) -> void:
	var car := _cars[slot]
	var hooked := _running and car.is_gutter_hooked and car.speed_mps > 5.0
	var sparks := _drain_sparks[slot]
	sparks.emitting = hooked
	var shine := sparks.get_node("Shine") as OmniLight3D
	shine.visible = hooked
	if hooked:
		var side := 1.0 if car.current_curvature >= 0.0 else -1.0
		sparks.global_transform = car.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, Vector3(side * 0.88, -0.27, -1.15))
		shine.light_energy = 0.35 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.071) * sin(Time.get_ticks_msec() * 0.043))
		if not _hooked[slot]:
			voices[slot].shout("crash", 0.45, 1.7)
			EventBus.drain_hooked.emit(slot)
	_hooked[slot] = hooked


func _on_overtake(new_leader: int, _speed_kmh: float) -> void:
	if not _running or voices.is_empty() or not MangaMoment.is_worth_it(_pages, _page_s, _in_spurt):
		return
	_pages += 1
	_page_s = 0.0
	EventBus.manga_moment.emit.call_deferred(new_leader)   # after everybody has heard of the pass


func _light_each_other(real_dt: float) -> void:
	for slot in range(2):
		var from := _cars[1 - slot]
		var there := from.get_global_transform_interpolated()
		_beams[slot] = lerpf(_beams[slot], 1.0 if from.headlights_on else 0.0, 1.0 - exp(-real_dt * LAMP_FADE))
		for paint in _cars[slot]._paints:
			paint.set_shader_parameter("beam_at", there * Vector3(0.0, 0.35, -1.9))
			paint.set_shader_parameter("beam_to", -there.basis.z)
			paint.set_shader_parameter("beam", _beams[slot])
