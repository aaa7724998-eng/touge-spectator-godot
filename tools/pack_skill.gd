extends Node

## build/skill/*.json (tools/fight_school/pack_skill.py) -> resources/skill/ROAD.res and resources/cars/CAR.tres
## godot --headless --path . res://tools/pack_skill.tscn


func _ready() -> void:
	WorldSim.auto_challenges_enabled = false
	for folder in ["res://resources/skill", "res://resources/cars"]:
		DirAccess.make_dir_recursive_absolute(folder)
	for file in DirAccess.get_files_at("res://build/skill"):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://build/skill/" + file))
		if file == "cars.json":
			for id: String in data:
				var made := CarNumbers.new()
				made.vehicle_id = id
				made.car = PackedFloat64Array(data[id]["car"])
				made.gears = PackedFloat64Array(data[id]["gears"])
				made.curve_x = PackedFloat64Array(data[id]["curve_x"])
				made.curve_y = PackedFloat64Array(data[id]["curve_y"])
				made.pulls = PackedFloat64Array(data[id]["pulls"])
				ResourceSaver.save(made, "res://resources/cars/%s.tres" % id)
			continue
		var skill := RoadSkill.new()
		skill.track_id = data["track"]
		skill.direction = int(data["direction"])
		skill.holds = data["holds"]
		skill.count = int(data["count"])
		skill.halves = Marshalls.base64_to_raw(data["halves"])
		for id: String in data["cars"]:
			skill.cars[StringName(id)] = Marshalls.base64_to_raw(data["cars"][id])
			skill.laps[StringName(id)] = float(data["laps"][id])
		for id: String in data["slides"]:
			skill.slides[StringName(id)] = PackedFloat32Array(data["slides"][id])
		var path := "res://resources/skill/%s.res" % file.get_basename()
		ResourceSaver.save(skill, path, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d cars, %d with slides" % [path, skill.cars.size(), skill.slides.size()])
	get_tree().quit()
