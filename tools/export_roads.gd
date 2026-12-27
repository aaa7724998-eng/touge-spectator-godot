extends Node

## Writes every road of the game down for the physics programs: how it bends (1/m, + right), climbs and how wide it is (m),
## a value every STEP_M along the way driven. Run after changing a road:
## godot --headless --path . res://tools/export_roads.tscn

const STEP_M: float = 2.0
const OUT: String = "res://tools/roads"


func _ready() -> void:
	WorldSim.auto_challenges_enabled = false
	SimClock.set_process(false)
	DirAccess.make_dir_recursive_absolute(OUT)
	var stage := (load("res://scenes/main.tscn") as PackedScene).instantiate() as RaceStage
	add_child(stage)
	await get_tree().process_frame
	for track in WorldSim.tracks:
		stage.use_track(track)
		var query := stage.track_query
		for direction: RaceRule.Direction in [RaceRule.Direction.DOWNHILL, RaceRule.Direction.UPHILL]:
			if not track.supports(direction):
				continue
			query.set_direction(direction)
			var road := {"curv": [], "slope": [], "width": []}
			for i in range(int(query.total_length_m / STEP_M) + 1):
				var at := i * STEP_M
				road["curv"].append(snappedf(query.curvature_at(at), 0.0000001))
				road["slope"].append(snappedf(query.sample_slope_at(at), 0.000001))
				road["width"].append(snappedf(float(query.sample_at(at)["width"]), 0.0001))
			var path := "%s/%s_%s.json" % [OUT, track.track_id, "dh" if direction == RaceRule.Direction.DOWNHILL else "uh"]
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(JSON.stringify(road))
			file.close()
			print("%s: %d m" % [path, int(query.total_length_m)])
	get_tree().quit()
