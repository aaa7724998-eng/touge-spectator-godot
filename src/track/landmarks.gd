class_name Landmarks
extends RefCounted

## What tells you which mountain this is: the blue name board at both ends, and one or two things only this pass has.
## They stand on the valley side, where the ground falls away, on a wall of their own. No collision, no lights.

const BOARD_AT_M: float = 95.0
const IROHA: String = "いろはにほへとちりぬるをわかよたれそつねならむうゐのおくやまけふこえてあさきゆめみしゑひもせすん"
const SEEN_M: float = 420.0

var _road: TrackQueryService
var _root: Node3D
var _is_hill: Callable        # (sample, side) -> bool
var _is_on_road: Callable     # (position, margin) -> bool
var _glow: StandardMaterial3D
var _painted: StandardMaterial3D


func build(root: Node3D, track_id: StringName, road: TrackQueryService, is_hill: Callable, is_on_road: Callable) -> void:
	_root = Node3D.new()
	_root.name = "Landmarks"
	root.add_child(_root)
	_road = road
	_is_hill = is_hill
	_is_on_road = is_on_road
	_painted = StandardMaterial3D.new()
	_painted.vertex_color_use_as_albedo = true
	_painted.roughness = 0.9
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.vertex_color_use_as_albedo = true
	var last := road.get_sample_count() - 1
	var near_end := int(BOARD_AT_M / TrackQueryService.SAMPLE_STEP_M)
	_put_name_board(near_end, track_id, true)
	_put_name_board(last - near_end, track_id, false)
	match track_id:
		&"akina":
			_put_tofu_shop(last - 45)
			_put_lanterns(last - 110, 14)
		&"usui":
			for from in [last / 4, last / 2, last * 3 / 4]:
				_put_brick_bridge(from)
		&"akagi", &"irohazaka":
			_put_torii(near_end + 35)
			_put_torii(last - near_end - 35)
			if track_id == &"irohazaka":
				_number_hairpins()
		&"myogi":
			_put_torii(last / 2)
		&"shomaru":
			_put_tea_house(near_end + 40)
		&"tsubaki":
			_put_lanterns(last - 120, 18)
			_put_tea_house(last / 2)


## A spot beside the road where the hillside falls away: the transform looks along the road, x points away from it.
func _find_site(from: int, away_m: float, room_m: float) -> Dictionary:
	for step in range(0, 160, 2):
		for i: int in [from + step, from - step]:
			if i < 4 or i > _road.get_sample_count() - 5:
				continue
			var s := _road.get_downhill_sample(i)
			if absf(float(s["curvature"])) > 0.012:
				continue
			for side: float in [1.0, -1.0]:
				if _is_hill.call(i, side):
					continue
				var out: Vector3 = (s["right"] as Vector3) * side
				var pos: Vector3 = s["pos"] + out * (float(s["width"]) * 0.5 + away_m)
				if _is_on_road.call(pos, room_m):
					continue
				var flat := Vector3(out.x, 0.0, out.z).normalized()
				return {"place": Transform3D(Basis(flat, Vector3.UP, flat.cross(Vector3.UP)), pos), "i": i, "side": side}
	return {}


func _put(mesh: Mesh, place: Transform3D, material: Material, seen_m: float = SEEN_M, called: String = "Part") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = called
	node.mesh = mesh
	node.transform = place
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = seen_m
	_root.add_child(node)
	return node


func _write(text: String, place: Transform3D, high_m: float, color: Color, seen_m: float = 200.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = preload("res://assets/fonts/NotoSansTC-Bold.otf")
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = high_m / 64.0
	label.modulate = color
	label.double_sided = false
	label.transform = place
	label.visibility_range_end = seen_m
	_root.add_child(label)


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _box(tool: SurfaceTool, middle: Vector3, size: Vector3, color: Color, turn: Basis = Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	MountainScenery._paint_in(tool, box, Transform3D(turn, middle), color * 0.8, color)


# --- Signs -------------------------------------------------------------------------------------------------

## Faces whoever drives towards it.
func _put_name_board(i: int, track_id: StringName, down: bool) -> void:
	var s := _road.get_downhill_sample(i)
	var ahead: Vector3 = s["tangent"]
	var face := Vector3(-ahead.x, 0.0, -ahead.z).normalized() * (1.0 if down else -1.0)   # the way the board looks
	var out: Vector3 = Vector3.UP.cross(face) * -1.0          # left of the driver: Japan drives there
	var turned := Basis(Vector3.UP.cross(face), Vector3.UP, face)
	var foot: Vector3 = s["pos"] + out * (float(s["width"]) * 0.5 + 0.9)
	var tool := _begin()
	for x: float in [-1.35, 1.35]:
		_box(tool, Vector3(x, 1.9, -0.06), Vector3(0.11, 4.6, 0.11), Color(0.45, 0.47, 0.50))
	_put(tool.commit(), Transform3D(turned, foot), _painted)
	var plate := _begin()
	_box(plate, Vector3(0.0, 3.6, 0.0), Vector3(3.6, 1.7, 0.06), Color(0.80, 0.84, 0.90))
	_box(plate, Vector3(0.0, 3.6, 0.02), Vector3(3.44, 1.54, 0.06), Color(0.02, 0.09, 0.42))
	_put(plate.commit(), Transform3D(turned, foot), _glow)
	var key := "TRACK_%s" % String(track_id).to_upper()
	var white := Color(0.92, 0.94, 0.98)
	_write(LocaleManager.tr_key(key), Transform3D(turned, foot + turned * Vector3(0.0, 3.80, 0.06)), 0.62, white)
	_write(LocaleManager.tr_key(key + "_REGION"), Transform3D(turned, foot + turned * Vector3(0.0, 3.13, 0.06)), 0.27, white)


## The hairpins of Irohazaka carry the letters of the old alphabet poem, one each, from the top.
func _number_hairpins() -> void:
	var inside := false
	var count := 0
	for i in range(_road.get_sample_count()):
		var s := _road.get_downhill_sample(i)
		var curv := float(s["curvature"])
		if absf(curv) > 0.05 and not inside and count < IROHA.length():
			var before := _road.get_downhill_sample(maxi(i - 6, 0))
			var ahead: Vector3 = before["tangent"]
			var out: Vector3 = (s["right"] as Vector3) * -signf(curv)
			var face := Vector3(-ahead.x, 0.0, -ahead.z).normalized()
			var turned := Basis(Vector3.UP.cross(face), Vector3.UP, face)
			var foot: Vector3 = s["pos"] + out * (float(s["width"]) * 0.5 + 0.45)
			var post := _begin()
			_box(post, Vector3(0.0, 1.5, -0.05), Vector3(0.09, 3.6, 0.09), Color(0.45, 0.47, 0.50))
			_put(post.commit(), Transform3D(turned, foot), _painted, 200.0)
			var plate := _begin()
			_box(plate, Vector3(0.0, 3.1, 0.0), Vector3(1.15, 1.15, 0.05), Color(0.80, 0.84, 0.90))
			_box(plate, Vector3(0.0, 3.1, 0.02), Vector3(1.03, 1.03, 0.05), Color(0.02, 0.09, 0.42))
			_put(plate.commit(), Transform3D(turned, foot), _glow, 200.0)
			_write(IROHA[count], Transform3D(turned, foot + turned * Vector3(0.0, 3.13, 0.06)), 0.80, Color(0.92, 0.94, 0.98), 140.0)
			count += 1
		inside = absf(curv) > 0.05


# --- Buildings ---------------------------------------------------------------------------------------------

## Everything here is built with x away from the road and z along it.
func _put_house(i: int, sign: String, wall: Color, roof: Color, curtain: Color) -> void:
	var site := _find_site(i, 5.4, 4.2)
	if site.is_empty():
		return
	var place: Transform3D = site["place"]
	var tool := _begin()
	_box(tool, Vector3(0.6, -7.0, 0.0), Vector3(10.0, 14.0, 13.0), Color(0.16, 0.16, 0.16))      # the wall it stands on
	_box(tool, Vector3(1.4, 1.5, 0.0), Vector3(6.4, 3.0, 9.0), wall)
	_box(tool, Vector3(1.9, 4.0, 0.0), Vector3(5.0, 2.2, 7.8), wall * 0.85)
	for side: float in [-1.0, 1.0]:
		_box(tool, Vector3(1.9 + side * 1.5, 5.7, 0.0), Vector3(3.6, 0.18, 8.8), roof, Basis(Vector3.BACK, -side * 0.50))
	_box(tool, Vector3(-2.1, 3.05, 0.0), Vector3(1.6, 0.14, 9.4), roof, Basis(Vector3.BACK, 0.22))
	_box(tool, Vector3(-3.4, 0.45, 5.4), Vector3(0.8, 1.5, 0.9), Color(0.55, 0.06, 0.05))        # a vending machine
	_put(tool.commit(), place, _painted, SEEN_M, "House")
	var light := _begin()
	for z: float in [-3.0, -1.0, 1.0, 3.0]:
		_box(light, Vector3(-1.82, 1.25, z), Vector3(0.05, 2.0, 1.8), Color(1.25, 0.86, 0.44))
	_box(light, Vector3(-0.62, 4.1, -1.8), Vector3(0.05, 1.0, 1.6), Color(1.05, 0.72, 0.36))
	_box(light, Vector3(-3.82, 0.75, 5.4), Vector3(0.04, 0.8, 0.76), Color(1.2, 1.25, 1.35))
	_box(light, Vector3(-2.0, 3.62, 0.0), Vector3(0.10, 0.80, 6.6), Color(0.86, 0.82, 0.70))
	for z: float in [-2.6, -1.3, 0.0, 1.3, 2.6]:
		_box(light, Vector3(-1.92, 2.05, z), Vector3(0.04, 0.55, 1.2), curtain)
	_put(light.commit(), place, _glow)
	var reads := Basis(Vector3.UP, -PI * 0.5)      # letters look at the road
	_write(sign, place * Transform3D(reads, Vector3(-2.08, 3.62, 0.0)), 0.62, Color(0.05, 0.05, 0.07), 260.0)


## Where it all begins.
func _put_tofu_shop(i: int) -> void:
	_put_house(i, "藤原豆腐店", Color(0.42, 0.36, 0.28), Color(0.10, 0.12, 0.16), Color(0.06, 0.12, 0.36))


func _put_tea_house(i: int) -> void:
	_put_house(i, "峠の茶屋", Color(0.34, 0.24, 0.16), Color(0.14, 0.10, 0.08), Color(0.45, 0.06, 0.05))


## A vermilion gate over the way to the shrine.
func _put_torii(i: int) -> void:
	var site := _find_site(i, 4.6, 4.5)
	if site.is_empty():
		return
	var tool := _begin()
	var red := Color(0.72, 0.10, 0.04)
	var black := Color(0.05, 0.04, 0.04)
	_box(tool, Vector3(0.0, -7.0, 0.0), Vector3(6.0, 14.0, 10.0), Color(0.16, 0.16, 0.16))
	for z: float in [-2.7, 2.7]:
		var pillar := MountainScenery._make_cylinder(0.34, 0.28, 6.4, 10)
		MountainScenery._paint_in(tool, pillar, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, z)), red * 0.8, red)
		_box(tool, Vector3(0.0, 0.25, z), Vector3(0.85, 0.5, 0.85), black)
	_box(tool, Vector3(0.0, 4.9, 0.0), Vector3(0.30, 0.42, 6.9), red)
	_box(tool, Vector3(0.0, 6.35, 0.0), Vector3(0.50, 0.42, 8.3), red)
	_box(tool, Vector3(0.0, 6.70, 0.0), Vector3(0.70, 0.26, 9.0), black)
	_box(tool, Vector3(0.0, 5.62, 0.0), Vector3(0.24, 1.0, 0.62), black)
	var own := _painted.duplicate() as StandardMaterial3D
	own.emission_enabled = true
	own.emission = Color(0.16, 0.030, 0.012)      # lit from below at night
	_put(tool.commit(), site["place"], own, SEEN_M, "Torii")


## Paper lanterns along the rail: the hot spring town begins.
func _put_lanterns(from: int, count: int) -> void:
	var tool := _begin()
	var middle: Vector3 = _road.get_downhill_sample(from)["pos"]
	for k in range(count):
		var i := mini(from + k * 5, _road.get_sample_count() - 1)
		var s := _road.get_downhill_sample(i)
		for side: float in [-1.0, 1.0]:
			var pos: Vector3 = s["pos"] + s["right"] * side * (float(s["width"]) * 0.5 + 0.35) + Vector3.UP * 2.7 - middle
			var ball := SphereMesh.new()
			ball.radius = 0.17
			ball.height = 0.46
			ball.radial_segments = 8
			ball.rings = 4
			MountainScenery._paint_in(tool, ball, Transform3D(Basis.IDENTITY, pos), Color(1.5, 0.32, 0.10), Color(1.7, 0.62, 0.22))
			_box(tool, pos + Vector3(0.0, -1.35, 0.0), Vector3(0.05, 2.1, 0.05), Color(0.03, 0.03, 0.03))
	_put(tool.commit(), Transform3D(Basis.IDENTITY, middle), _glow)


## The old railway bridge of Usui: red brick arches standing in the valley.
func _put_brick_bridge(from: int) -> void:
	var site := _find_site(from, 17.0, 11.0)
	if site.is_empty():
		return
	var tool := _begin()
	var brick := Color(0.34, 0.115, 0.065)
	var span := 13.0
	var top := 1.5
	for k in range(-3, 4):
		_box(tool, Vector3(0.0, top - 16.0, k * span), Vector3(3.4, 30.0, 2.6), brick)
	for k in range(-3, 3):
		var centre := Vector3(0.0, top - 7.2, (k + 0.5) * span)
		var radius := (span - 2.6) * 0.5
		for a in range(10):     # each arch out of wedges
			var angle := (a + 0.5) * PI / 10.0
			var spot := Vector3(0.0, sin(angle) * (radius + 0.5), cos(angle) * (radius + 0.5))
			_box(tool, centre + spot, Vector3(3.5, 1.1, 1.9), brick * 1.25, Basis(Vector3.RIGHT, PI * 0.5 - angle))
			var up := top - 0.6 - (centre.y + spot.y)
			_box(tool, centre + spot + Vector3.UP * up * 0.5, Vector3(3.3, maxf(up, 0.2), 1.8), brick)
	_box(tool, Vector3(0.0, top, 0.0), Vector3(4.0, 1.0, span * 6.0 + 2.6), brick * 1.1)
	var own := _painted.duplicate() as StandardMaterial3D
	own.emission_enabled = true
	own.emission = Color(0.110, 0.036, 0.014)      # floodlit, as the real one is
	_put(tool.commit(), site["place"], own, 0.0, "Bridge")
