class_name SkidMarks
extends MultiMeshInstance3D

## The rubber two cars leave on the road, wheel by wheel. It stays: later rounds drive over it. One draw call, the
## oldest pieces make room for new ones.

const PIECES: int = 4096
const PIECE_M: float = 0.9
const LIFT_M: float = 0.022
const DARKEST: float = 0.78

var _next: int = 0
var _count: int = 0
var _last: Array[Vector3] = []             # per wheel of both cars, INF = lifted
var _last_black: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	name = "SkidMarks"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var piece := PlaneMesh.new()
	piece.size = Vector2.ONE
	multimesh.mesh = piece
	multimesh.instance_count = PIECES
	multimesh.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/skid_marks.gdshader")
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # they lie where they lie
	custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 4000, 40000))
	lift_all()


## A new road.
func wipe() -> void:
	_next = 0
	_count = 0
	multimesh.visible_instance_count = 0
	lift_all()


## The cars have been put somewhere else: no line from there to here.
func lift_all() -> void:
	_last.resize(8)
	_last.fill(Vector3.INF)
	_last_black.resize(8)
	_last_black.fill(0.0)


func count() -> int:
	return _count


func follow(car: TougeVehicle, slot: int) -> void:
	for wheel in range(CarSenses.count_wheels(car)):
		var i := slot * 4 + wheel
		var at := CarSenses.get_touch(car, wheel)
		if at == Vector3.INF:
			_last[i] = Vector3.INF
			continue
		var up := CarSenses.get_road_up(car, wheel)
		at += up * LIFT_M
		var black := CarSenses.get_black(CarSenses.get_rub(car, wheel), car.speed_mps)
		if _last[i] == Vector3.INF or (black <= 0.02 and _last_black[i] <= 0.02):
			_last[i] = at
			_last_black[i] = black
			continue
		var way := at - _last[i]
		var length := way.length()
		if length < PIECE_M:
			continue
		if length < PIECE_M * 4.0:
			var ahead := way / length
			var right := ahead.cross(up).normalized()
			var sideways := absf(car.global_transform.basis.x.dot(ahead))    # a wheel dragged sideways paints a broader line
			var broad := (0.17 if wheel < 2 else 0.20) + 0.14 * sideways
			var place := Basis(right * broad, right.cross(ahead), -ahead * (length + 0.03))
			multimesh.set_instance_transform(_next, Transform3D(place, _last[i] + way * 0.5))
			multimesh.set_instance_custom_data(_next, Color(black * DARKEST, _last_black[i] * DARKEST, 0.0, 0.0))
			_next = (_next + 1) % PIECES
			_count = mini(_count + 1, PIECES)
			multimesh.visible_instance_count = _count
		_last[i] = at
		_last_black[i] = black
