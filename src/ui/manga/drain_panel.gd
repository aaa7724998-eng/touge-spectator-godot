class_name DrainPanel
extends Control

## Takumi's trick, seen from where it happens: a slanted panel with a live picture of the inside front wheel in the
## drain. The second picture is only drawn while the panel is there, and not at all when the phone runs hot.

const LASTS_S: float = 1.9
const REST_S: float = 22.0                 # five hairpins in a row: not every one of them
const PIXELS := Vector2i(760, 420)

var _panel: MangaPanel
var _eye: SubViewport
var _camera: Camera3D
var _word: Label
var _car: TougeVehicle = null
var _side: float = 1.0
var _age_s: float = 0.0
var _rest_s: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	_eye = SubViewport.new()
	_eye.size = PIXELS
	_eye.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_eye.positional_shadow_atlas_size = 0
	add_child(_eye)
	_camera = Camera3D.new()
	_camera.fov = 58.0
	_camera.near = 0.03
	_camera.far = 260.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_eye.add_child(_camera)
	_camera.current = true
	_panel = MangaPanel.make(TougeUIStyle.INK, TougeUIStyle.PAPER, 9.0)
	_panel.climb = Vector2(40.0, 40.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var picture := TextureRect.new()
	picture.texture = _eye.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_art(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_art(TougeUIStyle.make_lines(Color(1.0, 1.0, 1.0, 0.40), false, 1.0, 0.42, 150.0))
	_panel.pad = Vector4(30.0, 40.0, 30.0, 4.0)
	_word = TougeUIStyle.make_title("", 64, TougeUIStyle.YELLOW, 12)
	_word.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_panel.add_child(_word)


func reset() -> void:
	_rest_s = 0.0
	_close()


func _close() -> void:
	visible = false
	_eye.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Returns false if it was there a moment ago or the phone needs its strength for the race.
func play(car: TougeVehicle) -> bool:
	if _rest_s > 0.0 or ThermalGovernor.current_tier == ThermalGovernor.ThermalTier.TIER_2_COOLING:
		return false
	_rest_s = REST_S
	_age_s = 0.0
	_car = car
	_side = 1.0 if car.current_curvature >= 0.0 else -1.0
	_eye.world_3d = car.get_world_3d()
	_eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	TougeUIStyle.fit(_word, LocaleManager.tr_key("MOVE_GUTTER_HOOK"), 64, 760.0)
	visible = true
	_pose()
	return true


func _process(delta: float) -> void:
	var real_s := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	_rest_s -= real_s
	if not visible:
		return
	_age_s += real_s
	if _age_s >= LASTS_S or not is_instance_valid(_car):
		_close()
		return
	_pose()


func _pose() -> void:
	# Between the wheels, just above the road, looking along the drain at the front wheel
	var there := _car.get_global_transform_interpolated()
	_camera.global_position = there * Vector3(_side * 1.62, 0.22, 0.55)
	_camera.look_at(there * Vector3(_side * 0.98, -0.10, -1.4), Vector3.UP)
	var come := pow(1.0 - clampf(_age_s / 0.15, 0.0, 1.0), 3.0)
	var leave := pow(clampf((_age_s - LASTS_S + 0.18) / 0.18, 0.0, 1.0), 2.0)
	_panel.size = size
	_panel.position.x = -_side * (come - leave) * -size.x * 1.05
