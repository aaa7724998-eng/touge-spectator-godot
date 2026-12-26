class_name CarBodyBuilder
extends RefCounted

## Grows a car body out of the numbers in CarBodyShapes: cross-sections along the car, joined to a skin with
## open wheel arches, a cabin with windows on top, and lamps, grille and plates that follow the skin.
## Everything ends up in a handful of meshes: phones pay per material, not per triangle.

const GROUND_Y: float = -0.31        # the wheels stand on y = 0 of the model: their centre
const ARCH_R: float = 0.355
const STATION_M: float = 0.09
const CREASE: float = 0.80           # cosine: faces that meet at more than 37 degrees keep a sharp edge
const ACROSS: int = 7                # columns of a half nose or tail
const BUMPER_M: float = 0.045        # how far the bumpers stand out
const BUMPER_EDGE_M: float = 0.022

enum Part { PAINT, GLASS, TRIM, LAMP, TAIL, AMBER, CHROME, SECOND }

var shape: Dictionary
var _tris: Array[PackedVector3Array] = []
var _half: float
var _length: float
var _axles: PackedFloat32Array


func _init(p_shape: Dictionary) -> void:
	shape = p_shape
	_half = float(shape["width"]) * 0.5
	_length = shape["length"]
	_axles = PackedFloat32Array([shape["overhang"], float(shape["overhang"]) + float(shape["wheelbase"])])
	for _i in range(Part.size()):
		_tris.append(PackedVector3Array())


## z of the model for a point along the car: the wheels sit evenly around the middle.
func at(along: float) -> float:
	return along - (_axles[0] + _axles[1]) * 0.5


func get_axle_z(rear: bool) -> float:
	return at(_axles[1 if rear else 0])


func build() -> Array[ArrayMesh]:
	_build_shell()
	_build_cabin()
	_build_front()
	_build_rear()
	_build_extras()
	var meshes: Array[ArrayMesh] = []
	for skin in range(Part.size()):
		meshes.append(_commit(skin))
	return meshes


# --- The lines of the car -------------------------------------------------------------------------------

static func _ease(points: Array, x: float) -> float:
	if x <= (points[0] as Vector2).x:
		return (points[0] as Vector2).y
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		if x <= b.x:
			var before: Vector2 = points[maxi(i - 2, 0)]
			var after: Vector2 = points[mini(i + 1, points.size() - 1)]
			return cubic_interpolate_in_time(a.y, b.y, before.y, after.y, (x - a.x) / (b.x - a.x), b.x - a.x, before.x - a.x, after.x - a.x)
	return (points[points.size() - 1] as Vector2).y


## Height of the bonnet, the shoulder under the windows and the boot, along the middle of the car.
func _deck_y(z: float) -> float:
	var cowl: Vector2 = shape["cowl"]
	var end: Vector2 = shape["glass_end"]
	var nose: float = shape["nose"]
	var belly := lerpf(0.60, 0.74, shape["round"])
	return _ease([Vector2(0.0, nose), Vector2(cowl.x * 0.45, lerpf(nose, cowl.y, belly)), cowl, end, Vector2(_length, shape["tail"])], z)


## Half the width seen from above: drawn in at both ends.
func _plan_x(z: float) -> float:
	var tuck: float = shape["tuck"]
	var front := clampf(z / 0.85, 0.0, 1.0)
	var back := clampf((_length - z) / 0.75, 0.0, 1.0)
	var draw := lerpf(tuck, 1.0, sin(front * PI * 0.5)) * lerpf(float(shape["tail_tuck"]), 1.0, sin(back * PI * 0.5))
	return _half * draw


## The ends lean back above the bumper and bow outwards in the middle.
func _end_shift(x: float, y: float, z: float, front: bool) -> float:
	var reach := z if front else _length - z
	var fade := pow(clampf(1.0 - reach / 0.5, 0.0, 1.0), 1.5)
	if fade <= 0.0:
		return 0.0
	var across := absf(x) / _half
	var bow := float(shape["bow"]) * (1.0 if front else 0.55) * across * across
	var top := float(shape["nose"]) if front else float(shape["tail"])
	var up := clampf((y - 0.44) / maxf(top - 0.44, 0.05), 0.0, 1.0)
	var lean := lerpf(0.05, 0.15 if front else 0.09, shape["round"]) * up * up + 0.05 * clampf((0.36 - y) / 0.18, 0.0, 1.0)
	var edge := _bumper_y(front)
	var out := BUMPER_M * (1.0 - smoothstep(edge - BUMPER_EDGE_M, edge, y)) * smoothstep(0.17, 0.28, y)
	return ((bow + lean) * fade - out * fade * fade) * (1.0 if front else -1.0)


## Top edge of the bumper. The paint shader draws its gap at the same height.
func _bumper_y(front: bool) -> float:
	return float((shape["lamps"] as Array)[2]) - 0.025 if front else float(shape["tail_bumper"]) if float(shape["tail_bumper"]) > 0.0 else float((shape["tails"] as Array)[2]) - 0.035


func _put(x: float, y: float, z: float) -> Vector3:
	var shift := _end_shift(x, y, z, z < _length * 0.5)
	return Vector3(x, y + GROUND_Y, at(z + shift))


# --- Part -----------------------------------------------------------------------------------------------

func _stations(from: float, to: float) -> PackedFloat32Array:
	var found: Array[float] = []
	var z := from
	while z < to:
		found.append(z)
		z += STATION_M
	found.append(to)
	for axle in _axles:
		for k in range(13):
			var spot := axle - cos(k * PI / 12.0) * ARCH_R
			if spot > from and spot < to:
				found.append(spot)
	found.sort()
	var out := PackedFloat32Array()
	for spot in found:
		if out.is_empty() or spot - out[out.size() - 1] > 0.012:
			out.append(spot)
	return out


## One half of a cross-section, from the sill up over the shoulder to the middle.
func _section(z: float) -> PackedVector2Array:
	var wide := _plan_x(z)
	var deck := _deck_y(z)
	var soft: float = shape["round"]
	var crown := lerpf(0.018, 0.045, soft)
	var belt := deck - crown
	var sill: float = shape["sill"]
	var ends := maxf(clampf(1.0 - z / 0.5, 0.0, 1.0), clampf(1.0 - (_length - z) / 0.5, 0.0, 1.0))
	sill += ends * 0.03
	var line := lerpf(sill, belt, 0.62)
	var points := PackedVector2Array([
		Vector2(wide * 0.955, sill),
		Vector2(wide * 0.985, lerpf(sill, line, 0.42)),
		Vector2(wide, line),
		Vector2(wide * lerpf(0.990, 0.975, soft), lerpf(line, belt, 0.62)),
		Vector2(wide * lerpf(0.972, 0.925, soft), belt - lerpf(0.004, 0.012, soft)),
		Vector2(wide * lerpf(0.930, 0.830, soft), belt + crown * 0.42),
		Vector2(wide * 0.45, belt + crown * 0.88),
		Vector2(0.0, deck),
	])
	for axle in _axles:
		var off := absf(z - axle)
		var swell := clampf(1.0 - maxf(off - ARCH_R * 0.7, 0.0) / 0.34, 0.0, 1.0)
		swell = swell * swell * (3.0 - 2.0 * swell) * float(shape["flare"]) * (float(shape["hips"]) if axle == _axles[1] else 1.0)
		for i in range(5):
			points[i].x += swell * [1.0, 1.0, 0.85, 0.45, 0.12][i]
		if off < ARCH_R:
			var rim := -GROUND_Y + sqrt(ARCH_R * ARCH_R - off * off)
			for i in range(4):
				points[i].y = maxf(points[i].y, minf(rim + i * 0.012, belt - 0.02 + i * 0.004))
	return _refine(points, _bumper_y(z < _length * 0.5))


## More rows up the side, two of them on the edge of the bumper so that it gets a sharp step.
func _refine(points: PackedVector2Array, bumper: float) -> PackedVector2Array:
	var heights: Array[float] = [bumper, bumper - BUMPER_EDGE_M, lerpf(bumper, points[4].y, 0.5)]
	for i in range(5):
		heights.append(points[i].y)
	for i in range(heights.size()):
		heights[i] = clampf(heights[i], points[0].y, points[4].y)
	heights.sort()
	var out := PackedVector2Array()
	for y in heights:
		var k := 0
		while k < 3 and points[k + 1].y < y:
			k += 1
		out.append(points[k].lerp(points[k + 1], clampf((y - points[k].y) / maxf(points[k + 1].y - points[k].y, 0.0001), 0.0, 1.0)))
	for i in range(5, points.size()):
		out.append(points[i])
	return out


## A spot on the skin of the side, and how far the skin leans inwards there.
func get_side_spot(z: float, y: float, side: float) -> Transform3D:
	var rows := _section(z)
	var k := 0
	while k < 6 and rows[k + 1].y < y:
		k += 1
	var x := lerpf(rows[k].x, rows[k + 1].x, clampf((y - rows[k].y) / maxf(rows[k + 1].y - rows[k].y, 0.001), 0.0, 1.0))
	return Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3((x + 0.006) * side, y + GROUND_Y, at(z)))


## Where the number plates are: the middle of their face, on the front or the rear. They are flat, the car is not.
func get_plate_spot(front: bool) -> Vector3:
	var y := 0.44 if front else float(shape["plate_y"])
	var z := 0.0 if front else _length
	var out := -INF
	for off: float in [-0.05, 0.05]:
		out = maxf(out, absf(_put(0.0, y + off, z).z))
	return Vector3(0.0, y + GROUND_Y, (out + 0.028) * (-1.0 if front else 1.0))


func _add_plate(front: bool) -> void:
	var spot := get_plate_spot(front)
	var into := 1.0 if front else -1.0
	_add_box(Part.TRIM, spot + Vector3(0.0, 0.0, 0.045 * into), Vector3(0.37, 0.125, 0.07))
	_add_box(Part.CHROME, spot + Vector3(0.0, 0.0, 0.011 * into), Vector3(0.34, 0.10, 0.02))


func _build_shell() -> void:
	var spots := _stations(0.0, _length)
	var rows: Array[PackedVector2Array] = []
	for z in spots:
		rows.append(_section(z))
	for side: float in [-1.0, 1.0]:
		var grid: Array[PackedVector3Array] = []
		for i in range(spots.size()):
			var line := PackedVector3Array()
			for p in rows[i]:
				line.append(_put(p.x * side, p.y, spots[i]))
			grid.append(line)
		_add_grid(Part.PAINT, grid, side < 0.0)
	# Dark wells, or you would look through the arch and out on the other side.
	for axle in _axles:
		for side: float in [-1.0, 1.0]:
			_add_well(axle, side)
	# Nose and tail: the first and the last section, filled.
	for front: bool in [true, false]:
		var z := 0.0 if front else _length
		var rim := rows[0] if front else rows[rows.size() - 1]
		var grid: Array[PackedVector3Array] = []
		for p in rim:
			var line := PackedVector3Array()
			for c in range(-ACROSS, ACROSS + 1):
				line.append(_put(p.x * c / ACROSS, p.y, z))
			grid.append(line)
		_add_grid(Part.PAINT, grid, front)
	# Floor
	var low: float = float(shape["sill"]) + GROUND_Y + 0.03
	_add_box(Part.TRIM, Vector3(0.0, low, at(_length * 0.5)), Vector3(_half * 1.50, 0.05, _length * 0.86))


func _add_well(axle: float, side: float) -> void:
	var outer := _plan_x(axle) * 0.965
	var ring := PackedVector3Array()
	for k in range(13):
		var angle := k * PI / 12.0
		ring.append(Vector3(0.0, sin(angle) * ARCH_R * 1.02, at(axle) - cos(angle) * ARCH_R * 1.02))
	for k in range(12):
		var a := ring[k] + Vector3(outer * side, 0.0, 0.0)
		var b := ring[k + 1] + Vector3(outer * side, 0.0, 0.0)
		var inwards := Vector3(-0.34 * side, 0.0, 0.0)
		_add_quad(Part.TRIM, a, b, b + inwards, a + inwards, side < 0.0)
		_add_quad(Part.TRIM, a + inwards, b + inwards, Vector3((outer - 0.34) * side, 0.0, at(axle)), Vector3((outer - 0.34) * side, 0.0, at(axle)), side < 0.0)


func _roof_y(z: float) -> float:
	var cowl: Vector2 = shape["cowl"]
	var end: Vector2 = shape["glass_end"]
	var top: float = shape["height"]
	var front: float = shape["roof_front"]
	var rear: float = shape["roof_rear"]
	var base := _deck_y(z)
	if z <= front:
		var t := clampf((z - cowl.x) / (front - cowl.x), 0.0, 1.0)
		return lerpf(base, top - 0.035, sin(t * PI * 0.5) * 0.22 + t * 0.78)
	if z >= rear:
		var t := clampf((z - rear) / (end.x - rear), 0.0, 1.0)
		return lerpf(top - 0.025, base, (1.0 - cos(t * PI * 0.5)) * 0.35 + t * 0.65)
	var m := (z - front) / (rear - front)
	return lerpf(top - 0.035, top - 0.025, m) + 0.03 * sin(m * PI)


func _build_cabin() -> void:
	var cowl: Vector2 = shape["cowl"]
	var end: Vector2 = shape["glass_end"]
	var front: float = shape["roof_front"]
	var rear: float = shape["roof_rear"]
	var doors: Vector2 = shape["doors"]
	var back_door: float = shape["rear_door"]
	var pillar: float = shape["pillar"]
	var soft: float = shape["round"]
	var glass_to := (back_door if back_door > 0.0 else minf(rear + 0.28, end.x - 0.30))
	# Where the window frames are, so that they get straight edges.
	var marks: Array[float] = [cowl.x, front, rear, end.x, doors.y - pillar * 0.5, doors.y + pillar * 0.5, glass_to, cowl.x + 0.20, end.x - 0.14, rear + 0.05, front - 0.05]
	for k in range(1, 24):
		marks.append(lerpf(cowl.x, end.x, k / 24.0))
	marks.sort()
	var spots := PackedFloat32Array()
	for z in marks:
		if spots.is_empty() or z - spots[spots.size() - 1] > 0.02:
			spots.append(z)
	for side: float in [-1.0, 1.0]:
		var grid: Array[PackedVector3Array] = []
		for z in spots:
			var top := _roof_y(z)
			var deck := _deck_y(z)
			var wide := _plan_x(z)
			var tall := maxf(top - deck, 0.0)
			var foot := wide * lerpf(0.945, 0.870, soft)
			var lean := tall / (float(shape["height"]) - 0.9) * lerpf(0.13, 0.17, soft)
			var head := foot - lean
			var line := PackedVector3Array()
			var low := deck - 0.05
			line.append(Vector3(foot * side, low + GROUND_Y, at(z)))
			line.append(Vector3(lerpf(foot, head, 0.10) * side, lerpf(deck, top, 0.10) + GROUND_Y, at(z)))
			line.append(Vector3((head + 0.018) * side, lerpf(deck, top, 0.86) + GROUND_Y, at(z)))
			line.append(Vector3((head - 0.015) * side, lerpf(deck, top, 0.97) + GROUND_Y, at(z)))
			line.append(Vector3((head - 0.075) * side, top + GROUND_Y, at(z)))
			line.append(Vector3(head * 0.5 * side, top + 0.018 * tall / 0.4 + GROUND_Y, at(z)))
			line.append(Vector3(0.0, top + 0.024 * tall / 0.4 + GROUND_Y, at(z)))
			grid.append(line)
		for i in range(spots.size() - 1):
			var mid := (spots[i] + spots[i + 1]) * 0.5
			for j in range(6):
				var skin := Part.PAINT
				if j == 1 and mid > cowl.x + 0.10 and mid < glass_to:
					skin = Part.TRIM if absf(mid - doors.y) < pillar * 0.5 else Part.GLASS
				elif j >= 4 and mid < front - 0.02 and mid > cowl.x:
					skin = Part.GLASS
				elif j >= 4 and mid > rear + 0.04 and mid < end.x - 0.10:
					skin = Part.GLASS
				_add_quad(skin, grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j], side > 0.0)


# --- Face and back ---------------------------------------------------------------------------------------

## A panel lying on the nose or the tail. Corners as (share of half the width, height), inner first.
func _add_patch(skin: Part, front: bool, x0: float, x1: float, y0: float, y1: float, proud: float, slant: float = 0.0, taper: float = 0.0) -> void:
	var z := 0.0 if front else _length
	var wide := _plan_x(z)
	var mirror: Array[float] = [-1.0, 1.0]
	if is_zero_approx(x0):
		mirror = [1.0]   # one piece right across the middle
	var from := -x1 if is_zero_approx(x0) else x0
	for side in mirror:
		var grid: Array[PackedVector3Array] = []
		for r in range(4):
			var line := PackedVector3Array()
			for c in range(7):
				var t := c / 6.0
				var x := lerpf(from, x1, t)
				var low := y0 - slant * (1.0 - t)
				var y := lerpf(low, lerpf(y1 - slant * (1.0 - t), low, taper * (1.0 - t)), r / 3.0)
				var p := _put(x * wide * side, y, z)
				p.z += -proud if front else proud
				line.append(p)
			grid.append(line)
		_add_grid(skin, grid, (side > 0.0) == front)


## A round or oval lamp on the tail (or nose), size in metres.
func _add_oval(skin: Part, front: bool, x: float, y: float, wide_m: float, high_m: float, proud: float) -> void:
	var z := 0.0 if front else _length
	var wide := _plan_x(z)
	for side: float in [-1.0, 1.0]:
		var middle := _put(x * wide * side, y, z)
		middle.z += -proud - 0.006 if front else proud + 0.006
		for k in range(20):
			var points: Array[Vector3] = []
			for step in [k, k + 1]:
				var angle: float = step * TAU / 20.0
				var p := _put(x * wide * side + cos(angle) * wide_m, y + sin(angle) * high_m, z)
				p.z += -proud if front else proud
				points.append(p)
			_add_quad(skin, middle, points[0], points[1], points[1], not front)


func _build_front() -> void:
	var lamps: Array = shape["lamps"]
	var grille: Array = shape["grille"]
	var intake: Array = shape["intake"]
	var slant: float = shape["lamp_slant"]
	if shape["popup"]:
		# Closed lids are part of the bonnet; what shines is only there with the lights on (see get_popup_boxes).
		_add_patch(Part.AMBER, true, lamps[0] + 0.06, lamps[1], float(lamps[2]) - 0.02, float(lamps[3]) - 0.02, 0.006)
	else:
		_add_patch(Part.TRIM, true, float(lamps[0]) - 0.02, float(lamps[1]) + 0.015, float(lamps[2]) - 0.012, float(lamps[3]) + 0.012, 0.004, slant)
		_add_patch(Part.LAMP, true, lamps[0], lerpf(lamps[0], lamps[1], 0.80), lamps[2], lamps[3], 0.010, slant)
		_add_patch(Part.AMBER, true, lerpf(lamps[0], lamps[1], 0.84), lamps[1], lamps[2], lamps[3], 0.010, 0.0)
	if float(grille[1]) > 0.0:
		_add_patch(Part.TRIM, true, 0.0, grille[1], grille[2], grille[3], 0.006)
		_add_patch(Part.CHROME, true, 0.0, float(grille[1]) * 0.12, lerpf(grille[2], grille[3], 0.30), lerpf(grille[2], grille[3], 0.75), 0.014)
	_add_patch(Part.TRIM, true, 0.0, intake[1], intake[2], intake[3], 0.004)
	_add_patch(Part.TRIM, true, float(intake[1]) + 0.06, 0.93, float(intake[2]) + 0.01, float(intake[3]) - 0.03, 0.004)
	if shape["cooler"]:
		_add_patch(Part.CHROME, true, 0.0, float(intake[1]) * 0.86, float(intake[2]) + 0.03, float(intake[3]) - 0.055, 0.007)
	for fog: Array in shape["fogs"]:
		_add_oval(Part.TRIM, true, fog[0], fog[1], float(fog[2]) * 1.22, float(fog[2]) * 1.22, 0.008)
		_add_oval(Part.LAMP if fog[3] else Part.AMBER, true, fog[0], fog[1], fog[2], fog[2], 0.022)
	_add_plate(true)
	# The lip under the bumper
	var lip_y: float = float(shape["sill"]) + 0.045
	var grid: Array[PackedVector3Array] = []
	for c in range(-ACROSS, ACROSS + 1):
		var x := _plan_x(0.0) * 0.98 * c / ACROSS
		var base := _put(x, 0.22, 0.0)
		grid.append(PackedVector3Array([Vector3(base.x, lip_y + GROUND_Y + 0.02, base.z + 0.02), Vector3(base.x, lip_y + GROUND_Y, base.z - 0.05), Vector3(base.x, lip_y + GROUND_Y - 0.035, base.z - 0.045), Vector3(base.x, lip_y + GROUND_Y - 0.04, base.z + 0.10)]))
	_add_grid(Part.TRIM, grid, true)


func _build_rear() -> void:
	for piece: Array in shape["tail_art"]:
		var skin: Part = piece[0]
		var proud: float = [0.004, 0.012, 0.018][int(piece[6])]
		if String(piece[1]) == "oval":
			_add_oval(skin, false, piece[2], piece[3], piece[4], piece[5], proud)
		else:
			_add_patch(skin, false, piece[2], piece[3], piece[4], piece[5], proud, piece[7] if piece.size() > 7 else 0.0, piece[8] if piece.size() > 8 else 0.0)
	_add_plate(false)
	_add_patch(Part.TRIM, false, 0.0, 0.80, 0.21, 0.29, 0.006)
	for side: float in ([1.0] if int(shape["pipes"]) == 1 else [1.0, -1.0]):
		var pipe := _put(_half * 0.56 * side, 0.25, _length)
		_add_tube(Part.CHROME, pipe + Vector3(0.0, 0.0, -0.10), 0.055, 0.19)


func _build_extras() -> void:
	# Mirrors
	var cowl: Vector2 = shape["cowl"]
	for side: float in [-1.0, 1.0]:
		var spot := cowl.x + 0.30
		var x := _plan_x(spot) * lerpf(0.98, 0.94, shape["round"])
		_add_box(Part.PAINT, Vector3((x + 0.07) * side, _deck_y(spot) + 0.075 + GROUND_Y, at(spot)), Vector3(0.17, 0.105, 0.09), 0.02)
		_add_box(Part.TRIM, Vector3((x + 0.0) * side, _deck_y(spot) + 0.03 + GROUND_Y, at(spot)), Vector3(0.09, 0.03, 0.05))
		var handle: Vector2 = shape["doors"]
		_add_box(Part.TRIM, Vector3(_section(handle.y - 0.16)[3].x * side, _section(handle.y - 0.16)[3].y + GROUND_Y - 0.01, at(handle.y - 0.16)), Vector3(0.022, 0.030, 0.13))
	if shape["vents"]:
		for side: float in [-1.0, 1.0]:
			var z := cowl.x * 0.52
			_add_box(Part.TRIM, Vector3(_half * 0.36 * side, _deck_y(z) + GROUND_Y + 0.001, at(z)), Vector3(0.26, 0.012, 0.14))
	# Skirts between the wheels
	var from := _axles[0] + ARCH_R + 0.03
	var to := _axles[1] - ARCH_R - 0.03
	for side: float in [-1.0, 1.0]:
		_add_box(Part.TRIM, Vector3(_half * 0.955 * side, float(shape["sill"]) + 0.012 + GROUND_Y, at((from + to) * 0.5)), Vector3(0.09, 0.055, to - from), 0.012)
	_build_wing()


func _build_wing() -> void:
	var kind := String(shape["wing"])
	if kind == "none":
		return
	var tail: float = shape["tail"]
	var reach: float = {"lip": 0.10, "low": 0.16, "tall": 0.20, "twin": 0.22}[kind]
	var up: float = {"lip": 0.035, "low": 0.15, "tall": 0.27, "twin": 0.29}[kind]
	var wide := _plan_x(_length - reach) * (0.90 if kind == "lip" else 0.96)
	var z := _length - reach
	var y := tail + up
	var skin := Part.SECOND if shape["wing_second"] else Part.PAINT
	_add_blade(skin, y, z, wide, 0.20 if kind == "lip" else 0.24, 0.030)
	if kind == "twin":
		_add_blade(skin, y - 0.13, z + 0.01, wide * 0.92, 0.16, 0.022)
	if kind != "lip":
		for side: float in [-1.0, 1.0]:
			_add_box(skin, Vector3(wide * 0.965 * side, (tail + y) * 0.5 + GROUND_Y, at(z)), Vector3(0.035, up + 0.05, 0.22), 0.01)


## A wing profile right across the car, its leading edge lower than the trailing one.
func _add_blade(skin: Part, y: float, z: float, wide: float, chord: float, thick: float) -> void:
	var profile: Array[Vector2] = [
		Vector2(-0.50, 0.00), Vector2(-0.30, 0.55), Vector2(0.10, 0.60), Vector2(0.50, 0.30),
		Vector2(0.50, 0.05), Vector2(0.10, -0.30), Vector2(-0.30, -0.45), Vector2(-0.50, 0.00)]
	var grid: Array[PackedVector3Array] = []
	for side in range(7):
		var x := lerpf(-wide, wide, side / 6.0)
		var arch := 0.012 * (1.0 - pow(absf(x) / wide, 2.0))
		var line := PackedVector3Array()
		for p in profile:
			line.append(Vector3(x, y + GROUND_Y + p.y * thick + arch + p.x * 0.05, at(z) + p.x * chord))
		grid.append(line)
	_add_grid(skin, grid, false)
	for side: float in [-1.0, 1.0]:
		for k in range(1, profile.size() - 2):
			var points: Array[Vector3] = []
			for p: Vector2 in [profile[0], profile[k], profile[k + 1]]:
				points.append(Vector3(wide * side, y + GROUND_Y + p.y * thick + p.x * 0.05, at(z) + p.x * chord))
			_add_quad(skin, points[0], points[1], points[2], points[2], side < 0.0)


## Raised lamps: centre and size of the box on each side.
func get_popup_boxes() -> Array[AABB]:
	var found: Array[AABB] = []
	if not shape["popup"]:
		return found
	var lamps: Array = shape["lamps"]
	for side: float in [-1.0, 1.0]:
		var x := (float(lamps[0]) + float(lamps[1])) * 0.5 * _plan_x(0.32) * side
		var size := Vector3((float(lamps[1]) - float(lamps[0])) * _half * 0.92, 0.135, 0.22)
		found.append(AABB(Vector3(x, _deck_y(0.34) + GROUND_Y + 0.045, at(0.34)) - size * 0.5, size))
	return found


## Middle of the light on one side, on the nose.
func get_lamp_spot(side: float) -> Vector3:
	var lamps: Array = shape["lamps"]
	var y := (float(lamps[2]) + float(lamps[3])) * 0.5 + (0.12 if shape["popup"] else 0.0)
	return _put((float(lamps[0]) + float(lamps[1])) * 0.5 * _plan_x(0.0) * side, y, 0.0)


func get_tail_spot(side: float) -> Vector3:
	var tails: Array = shape["tails"]
	return _put(lerpf(tails[0], tails[1], 0.72) * _plan_x(_length) * side, (float(tails[2]) + float(tails[3])) * 0.5, _length)


# --- Triangles --------------------------------------------------------------------------------------------

func _add_grid(skin: Part, grid: Array[PackedVector3Array], flip: bool) -> void:
	for i in range(grid.size() - 1):
		for j in range(grid[i].size() - 1):
			_add_quad(skin, grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1], flip)


func _add_quad(skin: Part, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip: bool) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).length_squared() < 1e-12:
			continue
		if flip:
			_tris[skin].append_array([tri[0], tri[2], tri[1]])
		else:
			_tris[skin].append_array([tri[0], tri[1], tri[2]])


func _add_box(skin: Part, centre: Vector3, size: Vector3, bevel: float = 0.0) -> void:
	var h := size * 0.5
	var t := Vector3(h.x - bevel, h.y, h.z - bevel)
	var c: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var reach := t if y > 0.0 else h
			c.append(centre + Vector3(corner.x * reach.x, y * h.y, corner.y * reach.z))
	_add_quad(skin, c[4], c[5], c[6], c[7], false)
	_add_quad(skin, c[0], c[3], c[2], c[1], false)
	for k in range(4):
		var n := (k + 1) % 4
		_add_quad(skin, c[k], c[n], c[n + 4], c[k + 4], false)


func _add_tube(skin: Part, from: Vector3, radius: float, length: float) -> void:
	for k in range(10):
		var a := k * TAU / 10.0
		var b := (k + 1) * TAU / 10.0
		var p := Vector3(cos(a) * radius, sin(a) * radius, 0.0)
		var q := Vector3(cos(b) * radius, sin(b) * radius, 0.0)
		var back := Vector3(0.0, 0.0, length)
		_add_quad(skin, from + p, from + q, from + q + back, from + p + back, false)
		_add_quad(Part.TRIM, from + back * 0.96, from + p * 0.95 + back * 0.96, from + q * 0.95 + back * 0.96, from + q * 0.95 + back * 0.96, true)


## Rounded where faces meet gently, sharp where they do not.
func _commit(skin: int) -> ArrayMesh:
	var points := _tris[skin]
	if points.is_empty():
		return null
	var faces: Dictionary = {}
	var flat := PackedVector3Array()
	for i in range(0, points.size(), 3):
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
		flat.append(n)
		for k in range(3):
			var key := Vector3i((points[i + k] * 2000.0).round())
			if not faces.has(key):
				faces[key] = PackedInt32Array()
			faces[key].append(i / 3)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(points.size()):
		var own := flat[i / 3].normalized()
		var sum := Vector3.ZERO
		for f in faces[Vector3i((points[i] * 2000.0).round())]:
			if flat[f].normalized().dot(own) > CREASE:
				sum += flat[f]
		normals[i] = sum.normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
