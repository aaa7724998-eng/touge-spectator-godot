extends Node

const DRIVER_PATHS: Array[String] = [
	"res://resources/drivers/fujiwara_drift.tres",
	"res://resources/drivers/nakazato_grip.tres",
	"res://resources/drivers/shingo_ff.tres",
	"res://resources/drivers/kogashiwa_mr.tres",
	"res://resources/drivers/ryosuke_fc.tres",
	"res://resources/drivers/keisuke_fd.tres",
	"res://resources/drivers/kyoichi_evo3.tres",
	"res://resources/drivers/kiyoji_evo4.tres",
	"res://resources/drivers/nagisa_na6.tres",
	"res://resources/drivers/reiji_s15.tres",
	"res://resources/drivers/toma_gc8.tres",
	"res://resources/drivers/sayo_dc2.tres",
	"res://resources/drivers/mako_sil80.tres",
	"res://resources/drivers/wataru_levin.tres",
]

## The hidden boss: in no list and no feed until he turns up himself. He comes for whoever wins BOSS_COMES_AT times in a row,
## or when the title is tapped (HubFeedScreen); from then on he can be chosen like anybody. He rules no road and starts no feud.
const BOSS_PATH: String = "res://resources/drivers/bunta_master.tres"
const BOSS_COMES_AT: int = 3

const VEHICLE_PATHS: Array[String] = [
	"res://resources/vehicles/ae86_fr.tres",
	"res://resources/vehicles/r32_awd.tres",
	"res://resources/vehicles/ek9_ff.tres",
	"res://resources/vehicles/sw20_mr.tres",
	"res://resources/vehicles/fc3s_fr.tres",
	"res://resources/vehicles/fd3s_fr.tres",
	"res://resources/vehicles/evo3_awd.tres",
	"res://resources/vehicles/evo4_awd.tres",
	"res://resources/vehicles/na6_fr.tres",
	"res://resources/vehicles/s15_fr.tres",
	"res://resources/vehicles/gc8_awd.tres",
	"res://resources/vehicles/dc2_ff.tres",
	"res://resources/vehicles/sil80_fr.tres",
	"res://resources/vehicles/levin_fr.tres",
	"res://resources/vehicles/gc8_bunta.tres",
]

const TRACK_PATHS: Array[String] = [
	"res://resources/tracks/akina_pass.tres",
	"res://resources/tracks/myogi_pass.tres",
	"res://resources/tracks/usui_pass.tres",
	"res://resources/tracks/akagi_pass.tres",
	"res://resources/tracks/irohazaka.tres",
	"res://resources/tracks/shionari_cliffs.tres",
	"res://resources/tracks/shimonaki_pass.tres",
	"res://resources/tracks/shomaru_pass.tres",
	"res://resources/tracks/tsubaki_line.tres",
]

const SAVE_VERSION: int = 1

const RULE_PATHS: Array[String] = [
	"res://resources/rules/sudden_death_downhill.tres",
	"res://resources/rules/sudden_death_uphill.tres",
	"res://resources/rules/alternating_lead_chase.tres",
	"res://resources/rules/standing_start.tres",
]

var drivers: Array[DriverProfile] = []
var boss: DriverProfile = null
var boss_met: bool = false
var vehicles: Array[VehicleSpec] = []
var rules: Array[RaceRule] = []
var tracks: Array[TougeTrackData] = []
var track_data: TougeTrackData = null  # the road being raced (or shown) now

# Rivalry matrix: key "id_a|id_b" -> tension [0.0..1.0]
var rivalry_matrix: Dictionary = {}
var win_streaks: Dictionary = {}
var home_turf_owner: Dictionary = {}
var head_to_head: Dictionary = {}  # "winner>loser" -> count
var autoplay_enabled: bool = true
# The viewer as somebody's strategist (Strategist): whose, how it went, and what is written down about the others
var advised_id: StringName = &""
var advice: Dictionary = {}        # driver -> [races, won, calls, read right]
var book: Dictionary = {}          # "driver>a" or "driver>d" -> [how often each of the three calls]
var _last_pair_key: String = ""
var _last_track: TougeTrackData = null

# Headless runs (tests, QA, CI) must never touch the player's real save.
var persistence_enabled: bool = DisplayServer.get_name() != "headless"
var save_path: String = "user://world_state.json"
var _challenge_timer: float = 0.0
var challenge_interval_sec: float = 75.0
var auto_challenges_enabled: bool = true
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_catalog()
	_init_world_state()
	load_state()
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

	boss = load(BOSS_PATH) as DriverProfile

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

	tracks.clear()
	for p in TRACK_PATHS:
		var t := load(p) as TougeTrackData
		if t != null:
			tracks.append(t)
	track_data = tracks[0]


func _init_world_state() -> void:
	for d in drivers:
		win_streaks[d.driver_id] = 0
	for t in tracks:
		home_turf_owner[t.track_id] = t.default_owner_driver_id

	# Seed initial rivalry tension
	set_rivalry(&"fujiwara", &"nakazato", 0.78)
	set_rivalry(&"fujiwara", &"shingo", 0.85)
	set_rivalry(&"fujiwara", &"kogashiwa", 0.82)
	set_rivalry(&"nakazato", &"shingo", 0.65)
	set_rivalry(&"nakazato", &"kogashiwa", 0.55)
	set_rivalry(&"shingo", &"kogashiwa", 0.60)
	set_rivalry(&"fujiwara", &"ryosuke", 0.90)
	set_rivalry(&"fujiwara", &"keisuke", 0.80)
	set_rivalry(&"fujiwara", &"kyoichi", 0.86)
	set_rivalry(&"fujiwara", &"kiyoji", 0.68)
	set_rivalry(&"ryosuke", &"kyoichi", 0.92)
	set_rivalry(&"keisuke", &"kiyoji", 0.76)
	set_rivalry(&"keisuke", &"kyoichi", 0.70)
	set_rivalry(&"keisuke", &"nakazato", 0.60)
	set_rivalry(&"nakazato", &"kiyoji", 0.66)
	set_rivalry(&"shingo", &"kiyoji", 0.55)
	set_rivalry(&"ryosuke", &"nakazato", 0.50)
	set_rivalry(&"kogashiwa", &"kyoichi", 0.60)
	set_rivalry(&"fujiwara", &"nagisa", 0.74)
	set_rivalry(&"nagisa", &"reiji", 0.72)
	set_rivalry(&"reiji", &"keisuke", 0.70)
	set_rivalry(&"reiji", &"nakazato", 0.58)
	set_rivalry(&"toma", &"kyoichi", 0.78)
	set_rivalry(&"toma", &"kiyoji", 0.66)
	set_rivalry(&"toma", &"sayo", 0.55)
	set_rivalry(&"sayo", &"shingo", 0.80)
	set_rivalry(&"sayo", &"ryosuke", 0.62)
	set_rivalry(&"nagisa", &"kogashiwa", 0.60)
	set_rivalry(&"fujiwara", &"mako", 0.76)
	set_rivalry(&"fujiwara", &"wataru", 0.84)
	set_rivalry(&"ryosuke", &"mako", 0.58)
	set_rivalry(&"mako", &"shingo", 0.70)
	set_rivalry(&"mako", &"nakazato", 0.52)
	set_rivalry(&"wataru", &"keisuke", 0.64)
	set_rivalry(&"wataru", &"kyoichi", 0.56)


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
	if boss != null and boss.driver_id == id:
		return boss
	return drivers[0] if not drivers.is_empty() else null


## Everybody who can be chosen
func get_roster() -> Array[DriverProfile]:
	var out := drivers.duplicate()
	if boss_met and boss != null:
		out.append(boss)
	return out


## He comes for somebody: on Akina, in the middle of the night. The other one goes first
func make_boss_challenge(rival: DriverProfile) -> Dictionary:
	boss_met = true
	save_state()
	var road := get_track_by_id(boss.home_pass_id)
	var road_rules := get_rules_for(road)
	return {"driver_a": rival, "driver_b": boss, "vehicle_a": get_vehicle_by_id(rival.default_vehicle_id), "vehicle_b": get_vehicle_by_id(boss.default_vehicle_id),
		"rule": road_rules[0], "track": road, "reason_key": "RIVALRY_REASON_BOSS", "tension": 1.0}


func get_vehicle_by_id(id: StringName) -> VehicleSpec:
	for v in vehicles:
		if v.vehicle_id == id:
			return v
	return vehicles[0] if not vehicles.is_empty() else null


## Whose road it is (the current one if none is given); empty if nobody rules there yet.
func get_turf_owner_id(track: TougeTrackData = null) -> StringName:
	var road := track if track != null else track_data
	return StringName(home_turf_owner.get(road.track_id, &"")) if road != null else &""


func get_track_by_id(id: StringName) -> TougeTrackData:
	for t in tracks:
		if t.track_id == id:
			return t
	return tracks[0]


## Every way to race on this road, without doubles.
func get_rules_for(track: TougeTrackData) -> Array[RaceRule]:
	var out: Array[RaceRule] = []
	for native: bool in [true, false]:
		for r in rules:
			if track.supports(r.direction) != native:
				continue
			var raced := r.on_track(track)
			if not out.any(func(o: RaceRule) -> bool: return o.format_type == raced.format_type and o.direction == raced.direction):
				out.append(raced)
	return out


## Creates a challenge and announces it (live banner during a race).
func spawn_dynamic_challenge() -> Dictionary:
	var challenge := create_challenge()
	if not challenge.is_empty():
		EventBus.rivalry_challenge_spawned.emit(challenge)
	return challenge


## Creates a challenge silently, for flows that open it directly.
func create_challenge() -> Dictionary:
	for d in drivers:
		if int(win_streaks.get(d.driver_id, 0)) >= BOSS_COMES_AT:
			return make_boss_challenge(d)
	var feed := generate_challenge_feed(1)
	return feed[0] if not feed.is_empty() else {}


func generate_challenge_feed(count: int = 3) -> Array[Dictionary]:
	var feed: Array[Dictionary] = []
	if drivers.size() < 2 or rules.is_empty() or track_data == null:
		return feed

	var candidates: Array[Dictionary] = []
	var roads := tracks.filter(func(t: TougeTrackData) -> bool: return tracks.size() < 2 or t != _last_track)
	for i in range(drivers.size()):
		for j in range(i + 1, drivers.size()):
			var road: TougeTrackData = roads[_rng.randi_range(0, roads.size() - 1)]
			var road_rules := get_rules_for(road)
			var turf_owner := get_turf_owner_id(road)
			var da := drivers[i]
			var db := drivers[j]
			var tension := get_rivalry(da.driver_id, db.driver_id)
			var streak_sum := int(win_streaks.get(da.driver_id, 0)) + int(win_streaks.get(db.driver_id, 0))
			var is_turf := (turf_owner == da.driver_id or turf_owner == db.driver_id)
			var score := tension * 0.65 + float(mini(streak_sum, 4)) * 0.10 + (0.15 if is_turf else 0.0) + _rng.randf_range(0.0, 0.55)
			if get_pair_key(da.driver_id, db.driver_id) == _last_pair_key:
				score -= 0.5  # keep consecutive matchups varied

			# Reasons must match the world state, and the turf owner / streak holder defends.
			var defender := db if _rng.randf() < 0.5 else da
			var reason_key := "RIVALRY_REASON_REVENGE"
			var streak_a := int(win_streaks.get(da.driver_id, 0))
			var streak_b := int(win_streaks.get(db.driver_id, 0))
			if maxi(streak_a, streak_b) >= 2 and _rng.randf() < 0.6:
				reason_key = "RIVALRY_REASON_STREAK"
				defender = da if streak_a > streak_b else db
			elif is_turf and _rng.randf() < 0.6:
				reason_key = "RIVALRY_REASON_TURF"
				defender = da if turf_owner == da.driver_id else db
			var challenger := db if defender == da else da

			candidates.append({
				"score": score,
				"driver_a": challenger,
				"driver_b": defender,
				"vehicle_a": get_vehicle_by_id(challenger.default_vehicle_id),
				"vehicle_b": get_vehicle_by_id(defender.default_vehicle_id),
				"rule": road_rules[_rng.randi_range(0, road_rules.size() - 1)],
				"track": road,
				"reason_key": reason_key,
				"tension": tension,
			})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	for i in range(candidates.size()):            # whoever is advised wants to race
		if advised_id in [candidates[i]["driver_a"].driver_id, candidates[i]["driver_b"].driver_id]:
			candidates.push_front(candidates.pop_at(i))
			break
	for k in range(mini(count, candidates.size())):
		var item: Dictionary = candidates[k]
		item.erase("score")
		feed.append(item)
	return feed


func record_race_result(winner_id: StringName, loser_id: StringName) -> void:
	if boss.driver_id in [winner_id, loser_id]:     # he was never there: only the count remains, and the streak is over
		var key := "%s>%s" % [winner_id, loser_id]
		head_to_head[key] = int(head_to_head.get(key, 0)) + 1
		win_streaks[loser_id if winner_id == boss.driver_id else winner_id] = 0
		save_state()
		return
	win_streaks[winner_id] = int(win_streaks.get(winner_id, 0)) + 1
	win_streaks[loser_id] = 0
	var h2h_key := "%s>%s" % [winner_id, loser_id]
	head_to_head[h2h_key] = int(head_to_head.get(h2h_key, 0)) + 1

	# This pair heats up while the others cool off, so tension never saturates everywhere.
	_last_pair_key = get_pair_key(winner_id, loser_id)
	_last_track = track_data
	for key: String in rivalry_matrix.keys():
		if key != _last_pair_key:
			rivalry_matrix[key] = maxf(0.35, float(rivalry_matrix[key]) - 0.025)
	set_rivalry(winner_id, loser_id, get_rivalry(winner_id, loser_id) + 0.10)

	# A road changes hands only by beating its owner while on a streak; one nobody rules goes to
	# the first driver to win there on a streak.
	var owner_id := get_turf_owner_id()
	if track_data != null and (loser_id == owner_id or owner_id == &"") and int(win_streaks[winner_id]) >= 2:
		home_turf_owner[track_data.track_id] = winner_id
	save_state()


func get_head_to_head_wins(winner_id: StringName, loser_id: StringName) -> int:
	return int(head_to_head.get("%s>%s" % [winner_id, loser_id], 0))


func format_head_to_head(id_a: StringName, id_b: StringName) -> String:
	return LocaleManager.tr_key("H2H_FMT") % [get_head_to_head_wins(id_a, id_b), get_head_to_head_wins(id_b, id_a)]


## Nobody (&""): just watch
func set_advised(id: StringName) -> void:
	advised_id = id
	save_state()


func get_advice(id: StringName) -> Array:
	return advice.get(String(id), [0, 0, 0, 0])


func note_advised_race(id: StringName, won: bool, calls: int, right: int) -> void:
	var had := get_advice(id)
	advice[String(id)] = [int(had[0]) + 1, int(had[1]) + int(won), int(had[2]) + calls, int(had[3]) + right]
	save_state()


func get_book(id: StringName, attacks: bool) -> Array:
	return book.get("%s>%s" % [id, "a" if attacks else "d"], [0, 0, 0])


func note_call(id: StringName, attacks: bool, call: int) -> void:
	var counts := get_book(id, attacks).duplicate()
	counts[call] += 1
	book["%s>%s" % [id, "a" if attacks else "d"]] = counts


func set_autoplay_enabled(enabled: bool) -> void:
	autoplay_enabled = enabled
	save_state()


func save_state() -> void:
	if not persistence_enabled:
		return
	var turf := {}
	for k in home_turf_owner:
		turf[String(k)] = String(home_turf_owner[k])
	var streaks := {}
	for k in win_streaks:
		streaks[String(k)] = int(win_streaks[k])
	# Write to a temp file first so a kill mid-write cannot corrupt the save.
	var tmp_path := save_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("WorldSim: cannot write %s" % tmp_path)
		return
	f.store_string(JSON.stringify({
		"version": SAVE_VERSION,
		"rivalry": rivalry_matrix,
		"streaks": streaks,
		"turf": turf,
		"head_to_head": head_to_head,
		"autoplay": autoplay_enabled,
		"advised": String(advised_id),
		"advice": advice,
		"book": book,
		"boss_met": boss_met,
		"fps_cap": ThermalGovernor.preferred_fps_cap,
	}))
	f.close()
	DirAccess.rename_absolute(tmp_path, save_path)


func load_state() -> bool:
	if not persistence_enabled or not FileAccess.file_exists(save_path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK or not (json.data is Dictionary):
		push_warning("WorldSim: ignoring unreadable save %s" % save_path)
		return false
	var data: Dictionary = json.data
	if int(data.get("version", 0)) != SAVE_VERSION:
		return false

	# Only known drivers are restored, so roster edits never break an old save.
	var rivalry := _dict_of(data, "rivalry")
	for key: String in rivalry_matrix.keys():
		if rivalry.has(key):
			rivalry_matrix[key] = clampf(float(rivalry[key]), 0.0, 1.0)
	var streaks := _dict_of(data, "streaks")
	for d in drivers:
		win_streaks[d.driver_id] = maxi(0, int(streaks.get(String(d.driver_id), 0)))
	for t in tracks:
		var owner_id := str(_dict_of(data, "turf").get(String(t.track_id), ""))
		for d in drivers:
			if String(d.driver_id) == owner_id:
				home_turf_owner[t.track_id] = d.driver_id
	head_to_head.clear()
	var h2h := _dict_of(data, "head_to_head")
	for key: String in h2h:
		head_to_head[key] = maxi(0, int(h2h[key]))
	boss_met = bool(data.get("boss_met", false))
	advised_id = &""
	advice.clear()
	book.clear()
	for d in drivers:
		var id := String(d.driver_id)
		if str(data.get("advised", "")) == id:
			advised_id = d.driver_id
		_restore_counts(_dict_of(data, "advice"), advice, id, 4)
		for side: String in [">a", ">d"]:
			_restore_counts(_dict_of(data, "book"), book, id + side, 3)
	autoplay_enabled = bool(data.get("autoplay", true))
	ThermalGovernor.set_preferred_fps_cap(int(data.get("fps_cap", ThermalGovernor.preferred_fps_cap)))
	return true


func _restore_counts(from: Dictionary, to: Dictionary, key: String, size: int) -> void:
	var saved: Variant = from.get(key)
	if saved is Array and (saved as Array).size() == size:
		to[key] = (saved as Array).map(func(n: Variant) -> int: return maxi(0, int(n)) if n is float or n is int else 0)


func _dict_of(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key, {})
	return value if value is Dictionary else {}


func _on_race_finished(_winner_slot: int, _winner_name_key: String, _reason_key: String) -> void:
	_challenge_timer = maxf(_challenge_timer, challenge_interval_sec * 0.65)
