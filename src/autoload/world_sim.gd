extends Node

const DRIVER_PATHS: Array[String] = [
	"res://resources/drivers/fujiwara_drift.tres",
	"res://resources/drivers/nakazato_grip.tres",
	"res://resources/drivers/shingo_ff.tres",
	"res://resources/drivers/kogashiwa_mr.tres",
]

const VEHICLE_PATHS: Array[String] = [
	"res://resources/vehicles/ae86_fr.tres",
	"res://resources/vehicles/r32_awd.tres",
	"res://resources/vehicles/ek9_ff.tres",
	"res://resources/vehicles/sw20_mr.tres",
]

const RULE_PATHS: Array[String] = [
	"res://resources/rules/sudden_death_downhill.tres",
	"res://resources/rules/sudden_death_uphill.tres",
	"res://resources/rules/alternating_lead_chase.tres",
	"res://resources/rules/standing_start.tres",
]

var drivers: Array[DriverProfile] = []
var vehicles: Array[VehicleSpec] = []
var rules: Array[RaceRule] = []
var track_data: TougeTrackData = null

# Rivalry matrix: key "id_a|id_b" -> tension [0.0..1.0]
var rivalry_matrix: Dictionary = {}
var win_streaks: Dictionary = {}
var home_turf_owner: Dictionary = {}
var _challenge_timer: float = 0.0
var challenge_interval_sec: float = 75.0
var auto_challenges_enabled: bool = true
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_catalog()
	_init_world_state()
	EventBus.race_finished.connect(_on_race_finished)


func _process(delta: float) -> void:
	if not auto_challenges_enabled or drivers.size() < 2:
		return
	var safe_scale := maxf(Engine.time_scale, 0.05)
	_challenge_timer += delta / safe_scale
	if _challenge_timer >= challenge_interval_sec:
		_challenge_timer = 0.0
		spawn_dynamic_challenge()


func _load_catalog() -> void:
	drivers.clear()
	for p in DRIVER_PATHS:
		var d := load(p) as DriverProfile
		if d != null:
			drivers.append(d)

	vehicles.clear()
	for p in VEHICLE_PATHS:
		var v := load(p) as VehicleSpec
		if v != null:
			vehicles.append(v)

	rules.clear()
	for p in RULE_PATHS:
		var r := load(p) as RaceRule
		if r != null:
			rules.append(r)

	track_data = load("res://resources/tracks/akina_pass.tres") as TougeTrackData


func _init_world_state() -> void:
	for d in drivers:
		win_streaks[d.driver_id] = 0
	if track_data != null:
		home_turf_owner[track_data.track_id] = track_data.default_owner_driver_id

	# Seed initial rivalry tension
	set_rivalry(&"fujiwara", &"nakazato", 0.78)
	set_rivalry(&"fujiwara", &"shingo", 0.85)
	set_rivalry(&"fujiwara", &"kogashiwa", 0.82)
	set_rivalry(&"nakazato", &"shingo", 0.65)
	set_rivalry(&"nakazato", &"kogashiwa", 0.55)
	set_rivalry(&"shingo", &"kogashiwa", 0.60)


func get_pair_key(id_a: StringName, id_b: StringName) -> String:
	var a := String(id_a)
	var b := String(id_b)
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


func get_rivalry(id_a: StringName, id_b: StringName) -> float:
	return float(rivalry_matrix.get(get_pair_key(id_a, id_b), 0.35))


func set_rivalry(id_a: StringName, id_b: StringName, value: float) -> void:
	rivalry_matrix[get_pair_key(id_a, id_b)] = clampf(value, 0.0, 1.0)


func get_driver_by_id(id: StringName) -> DriverProfile:
	for d in drivers:
		if d.driver_id == id:
			return d
	return drivers[0] if not drivers.is_empty() else null


func get_vehicle_by_id(id: StringName) -> VehicleSpec:
	for v in vehicles:
		if v.vehicle_id == id:
			return v
	return vehicles[0] if not vehicles.is_empty() else null


func spawn_dynamic_challenge() -> Dictionary:
	if drivers.size() < 2 or rules.is_empty() or track_data == null:
		return {}

	var best_a: DriverProfile = drivers[0]
	var best_b: DriverProfile = drivers[1]
	var best_score: float = -1.0
	var reason_key := "RIVALRY_REASON_REVENGE"

	for i in range(drivers.size()):
		for j in range(i + 1, drivers.size()):
			var da := drivers[i]
			var db := drivers[j]
			var tension := get_rivalry(da.driver_id, db.driver_id)
			var streak_bonus := float(int(win_streaks.get(da.driver_id, 0)) + int(win_streaks.get(db.driver_id, 0))) * 0.12
			var turf_bonus := 0.18 if (home_turf_owner.get(track_data.track_id) == da.driver_id or home_turf_owner.get(track_data.track_id) == db.driver_id) else 0.0
			var score := tension * 0.65 + streak_bonus + turf_bonus + _rng.randf_range(0.0, 0.45)
			if score > best_score:
				best_score = score
				if _rng.randf() < 0.5:
					best_a = da
					best_b = db
				else:
					best_a = db
					best_b = da
				if turf_bonus > 0.0 and _rng.randf() < 0.4:
					reason_key = "RIVALRY_REASON_TURF"
				elif streak_bonus > 0.15:
					reason_key = "RIVALRY_REASON_STREAK"
				else:
					reason_key = "RIVALRY_REASON_REVENGE"

	var rule := rules[_rng.randi_range(0, rules.size() - 1)]
	var challenge := {
		"driver_a": best_a,
		"driver_b": best_b,
		"vehicle_a": get_vehicle_by_id(best_a.default_vehicle_id),
		"vehicle_b": get_vehicle_by_id(best_b.default_vehicle_id),
		"rule": rule,
		"track": track_data,
		"reason_key": reason_key,
		"tension": get_rivalry(best_a.driver_id, best_b.driver_id),
	}
	EventBus.rivalry_challenge_spawned.emit(challenge)
	return challenge


func generate_challenge_feed(count: int = 3) -> Array[Dictionary]:
	var feed: Array[Dictionary] = []
	if drivers.size() < 2 or rules.is_empty() or track_data == null:
		return feed

	var candidates: Array[Dictionary] = []
	var reasons: Array[String] = ["RIVALRY_REASON_TURF", "RIVALRY_REASON_REVENGE", "RIVALRY_REASON_STREAK"]
	for i in range(drivers.size()):
		for j in range(i + 1, drivers.size()):
			var da := drivers[i]
			var db := drivers[j]
			var tension := get_rivalry(da.driver_id, db.driver_id)
			var streak_sum := int(win_streaks.get(da.driver_id, 0)) + int(win_streaks.get(db.driver_id, 0))
			var turf_owner: StringName = home_turf_owner.get(track_data.track_id, &"")
			var is_turf := (turf_owner == da.driver_id or turf_owner == db.driver_id)
			var score := tension * 0.65 + float(streak_sum) * 0.10 + (0.15 if is_turf else 0.0) + _rng.randf_range(0.0, 0.55)
			var first := da if _rng.randf() < 0.5 else db
			var second := db if first == da else da
			var reason_key: String = reasons[_rng.randi_range(0, reasons.size() - 1)]
			if is_turf and _rng.randf() < 0.45:
				reason_key = "RIVALRY_REASON_TURF"
			elif streak_sum >= 2 and _rng.randf() < 0.5:
				reason_key = "RIVALRY_REASON_STREAK"
			var rule := rules[_rng.randi_range(0, rules.size() - 1)]
			candidates.append({
				"score": score,
				"driver_a": first,
				"driver_b": second,
				"vehicle_a": get_vehicle_by_id(first.default_vehicle_id),
				"vehicle_b": get_vehicle_by_id(second.default_vehicle_id),
				"rule": rule,
				"track": track_data,
				"reason_key": reason_key,
				"tension": tension,
			})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	for k in range(mini(count, candidates.size())):
		var item: Dictionary = candidates[k]
		item.erase("score")
		feed.append(item)
	return feed


func record_race_result(winner_id: StringName, loser_id: StringName) -> void:
	win_streaks[winner_id] = int(win_streaks.get(winner_id, 0)) + 1
	win_streaks[loser_id] = 0
	var new_tension := clampf(get_rivalry(winner_id, loser_id) + 0.12, 0.0, 1.0)
	set_rivalry(winner_id, loser_id, new_tension)
	if track_data != null and int(win_streaks[winner_id]) >= 2:
		home_turf_owner[track_data.track_id] = winner_id


func _on_race_finished(_winner_slot: int, _winner_name_key: String, _reason_key: String) -> void:
	_challenge_timer = maxf(_challenge_timer, challenge_interval_sec * 0.65)
