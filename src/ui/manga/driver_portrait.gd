class_name DriverPortrait
extends TextureRect

## The driver, cut out of paper like the cars (drawn by tools/draw_drivers.py).

const FOLDER: String = "res://assets/drivers/"
const ASPECT: float = 750.0 / 900.0      # width by height
const EYES_AT: float = 316.0 / 720.0     # share of the height


static func make(p_outline: float = 8.0) -> DriverPortrait:
	var portrait := DriverPortrait.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED   # panels repeat their dots; a bust must not
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cutout.gdshader")
	mat.set_shader_parameter("outline_px", p_outline)
	mat.set_shader_parameter("dots", 0.0)
	portrait.material = mat
	return portrait


static func get_path_for(driver: DriverProfile) -> String:
	return "%s%s.svg" % [FOLDER, driver.driver_id]


func show_driver(driver: DriverProfile) -> void:
	texture = load(get_path_for(driver)) as Texture2D if driver != null and ResourceLoader.exists(get_path_for(driver)) else null


## Stands in a panel: how tall, how far its middle is from the left (0) or right (1) edge, and from the top.
func stand(tall: float, share_x: float, shift_x: float, top: float) -> void:
	anchor_left = share_x
	anchor_right = share_x
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = shift_x - tall * ASPECT * 0.5
	offset_right = shift_x + tall * ASPECT * 0.5
	offset_top = top
	offset_bottom = top + tall
