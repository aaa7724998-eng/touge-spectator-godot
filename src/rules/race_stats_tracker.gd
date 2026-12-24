class_name RaceStatsTracker
extends Node

## Tracks match highlights and telemetry during live races for Post-Race Results.

var vehicle_a: TougeVehicle = null
var vehicle_b: TougeVehicle = null
var rule_controller: RaceRuleController = null

var elapsed_s: float = 0.0
var peak_speed_kmh: Array[float] = [0.0, 0.0]
var peak_slip_deg: Array[float] = [0.0, 0.0]
var maneuver_counts: Array[int] = [0, 0]
var last_maneuver_keys: Array[String] = ["", ""]
var highlights: Array[String] = []
var overtake_count: int = 0
var gamble_count: int = 0
var final_gap_m: float = 0.0
var winner_slot: int = -1
var finish_reason_key: String = ""
var _tracking_active: bool = false


func _ready() -> void:
	EventBus.maneuver_triggered.connect(_on_maneuver_triggered)
	EventBus.overtake_occurred.connect(_on_overtake_occurred)
	EventBus.race_finished.connect(_on_race_finished)


func reset_and_bind(p_rules: RaceRuleController, va: TougeVehicle, vb: TougeVehicle) -> void:
	rule_controller = p_rules
	vehicle_a = va
	vehicle_b = vb
	elapsed_s = 0.0
	peak_speed_kmh = [0.0, 0.0]
	peak_slip_deg = [0.0, 0.0]
	maneuver_counts = [0, 0]
	last_maneuver_keys = ["", ""]
	highlights.clear()
	overtake_count = 0
	gamble_count = 0
	final_gap_m = 0.0
	winner_slot = -1
	finish_reason_key = ""
	_tracking_active = true


func _physics_process(delta: float) -> void:
	if not _tracking_active or rule_controller == null or vehicle_a == null or vehicle_b == null:
		return
	if rule_controller.state != RaceRuleController.State.RACING or rule_controller.line_crossed:
		return  # the gap at the line is the result, not the one while slowing down
	elapsed_s += delta
	peak_speed_kmh[0] = maxf(peak_speed_kmh[0], vehicle_a.speed_kmh)
	peak_speed_kmh[1] = maxf(peak_speed_kmh[1], vehicle_b.speed_kmh)
	peak_slip_deg[0] = maxf(peak_slip_deg[0], absf(vehicle_a.slip_angle_deg))
	peak_slip_deg[1] = maxf(peak_slip_deg[1], absf(vehicle_b.slip_angle_deg))
	final_gap_m = vehicle_a.track_progress_m - vehicle_b.track_progress_m


func _on_maneuver_triggered(slot: int, maneuver_id: StringName, label_key: String) -> void:
	if not _tracking_active or slot < 0 or slot > 1:
		return
	maneuver_counts[slot] += 1
	last_maneuver_keys[slot] = label_key
	if maneuver_id == &"final_gamble":
		gamble_count += 1
	var driver_name := ""
	var car := vehicle_a if slot == 0 else vehicle_b
	if car != null and car.driver_profile != null:
		driver_name = LocaleManager.tr_key(car.driver_profile.name_key)
	var line := "%s：%s" % [driver_name, LocaleManager.tr_key(label_key)]
	if highlights.size() < 5:
		highlights.append(line)


func _on_overtake_occurred(new_leader_slot: int, pass_speed_kmh: float) -> void:
	if not _tracking_active:
		return
	overtake_count += 1
	var car := vehicle_a if new_leader_slot == 0 else vehicle_b
	var driver_name := LocaleManager.tr_key(car.driver_profile.name_key) if (car != null and car.driver_profile != null) else ""
	var line := "%s %s (%d km/h)" % [driver_name, LocaleManager.tr_key("MOVE_OVERTAKE"), int(roundf(pass_speed_kmh))]
	if highlights.size() < 5:
		highlights.append(line)


func _on_race_finished(w_slot: int, _winner_name_key: String, reason_key: String) -> void:
	winner_slot = w_slot
	finish_reason_key = reason_key
	_tracking_active = false


func get_summary() -> Dictionary:
	return {
		"elapsed_s": elapsed_s,
		"peak_speed_kmh": peak_speed_kmh.duplicate(),
		"peak_slip_deg": peak_slip_deg.duplicate(),
		"maneuver_counts": maneuver_counts.duplicate(),
		"last_maneuver_keys": last_maneuver_keys.duplicate(),
		"highlights": highlights.duplicate(),
		"overtake_count": overtake_count,
		"gamble_count": gamble_count,
		"final_gap_m": final_gap_m,
		"chase_gap_m": rule_controller.chase_gap_m.duplicate(),
		"winner_slot": winner_slot,
		"finish_reason_key": finish_reason_key,
	}
