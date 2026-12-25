class_name ManeuverEvaluator
extends RefCounted

var active_maneuver: StringName = &""
var active_label_key: String = ""
var maneuver_timer: float = 0.0
var cooldown_timer: float = 2.0
var _gamble_used_this_race: bool = false
var _use_counts: Dictionary = {}

# Each repeat of the same move makes it less attractive, so races show a varied repertoire.
const GUTTER_REPEAT_PENALTY: float = 0.4  # a trump card, not a habit: once or twice a race
const REPEAT_FORGOTTEN_S: float = 40.0
const REPEAT_PENALTY: float = 0.09

# The drain only grips in low-speed hairpins (R < 22 m); drifting only pays in tight corners.
const GUTTER_MIN_CURVATURE: float = 0.045
const DRIFT_MIN_CURVATURE: float = 0.026


func reset() -> void:
	active_maneuver = &""
	active_label_key = ""
	maneuver_timer = 0.0
	cooldown_timer = 1.8
	_gamble_used_this_race = false
	_use_counts.clear()


## Clears per-round state; the final gamble stays spent for the whole match.
func begin_round() -> void:
	active_maneuver = &""
	active_label_key = ""
	maneuver_timer = 0.0
	cooldown_timer = 1.8
	_use_counts.clear()


func evaluate(
	dt: float,
	vehicle: TougeVehicle,
	driver: DriverProfile,
	opponent_gap_m: float,      # + = opponent is ahead, - = we are ahead
	curv_ahead: Dictionary,
	sector: TrackSector,
	rng: RandomNumberGenerator,
	progress_ratio: float = 0.0,
	allow_final_gamble: bool = true,
	attack_allowed: bool = true,
	opponent_dark: bool = false
) -> Dictionary:
	cooldown_timer = maxf(0.0, cooldown_timer - dt)
	if maneuver_timer > 0.0:
		maneuver_timer -= dt
		if maneuver_timer <= 0.0:
			active_maneuver = &""
			active_label_key = ""

	# Cannot cover a line against a car we can no longer see.
	if opponent_dark and active_maneuver == &"defensive_block":
		active_maneuver = &""
		active_label_key = ""
		maneuver_timer = 0.0

	for id: StringName in _use_counts:
		_use_counts[id] = float(_use_counts[id]) * (1.0 - dt / REPEAT_FORGOTTEN_S)  # a long pass: old tricks are new again
	var newly_triggered := false
	var abs_curv := float(curv_ahead["abs_curvature"])
	var signed_curv := float(curv_ahead["signed_curvature"])
	var dist_to_peak := float(curv_ahead["distance_ahead"])

	if active_maneuver == &"" and cooldown_timer <= 0.0 and vehicle.speed_kmh > 42.0:
		var scores: Array[Dictionary] = []

		# 0. High-Stakes Final-Stretch Gamble (rare, explicit, only trailing closely late-race!)
		if (
			allow_final_gamble
			and not _gamble_used_this_race
			and progress_ratio >= 0.78
			and opponent_gap_m > 2.0
			and opponent_gap_m < 24.0
			and abs_curv > 0.018
			and driver.risk_tolerance >= 0.70
		):
			var gamble_chance := (driver.aggression * 0.6 + driver.risk_tolerance * 0.4) * 0.14 * dt
			if rng.randf() < gamble_chance:
				_gamble_used_this_race = true
				active_maneuver = &"final_gamble"
				active_label_key = "MOVE_FINAL_GAMBLE"
				maneuver_timer = 2.8
				cooldown_timer = 6.0
				newly_triggered = true

		# 1. Gutter Hook (水溝蓋跑法！)
		if active_maneuver == &"" and driver.gutter_hook_affinity > 0.0 and sector != null and sector.gutter_side != TrackSector.GutterSide.NONE and abs_curv > GUTTER_MIN_CURVATURE and dist_to_peak > 32.0 and dist_to_peak < 70.0:
			var side_ok := (
				sector.gutter_side == TrackSector.GutterSide.BOTH
				or (sector.gutter_side == TrackSector.GutterSide.LEFT and signed_curv < 0.0)
				or (sector.gutter_side == TrackSector.GutterSide.RIGHT and signed_curv > 0.0)
			)
			if side_ok:
				var s_gh := driver.gutter_hook_affinity * 1.15 + rng.randf_range(0.0, 0.22)
				scores.append({"id": &"gutter_hook", "key": "MOVE_GUTTER_HOOK", "score": s_gh, "dur": 5.0})

		# 2. Blind Attack (關燈偷襲！) — chasing closely
		if attack_allowed and active_maneuver == &"" and opponent_gap_m > 3.5 and opponent_gap_m < 22.0 and (sector == null or sector.has_blind_crest or abs_curv < 0.030):
			var s_ba := driver.blind_attack_affinity * 1.05 + driver.overtaking_appetite * 0.30 + rng.randf_range(0.0, 0.20)
			scores.append({"id": &"blind_attack", "key": "MOVE_BLIND_ATTACK", "score": s_ba, "dur": 3.0})

		# 3. Late-Braking Dive (晚煞車切內線！)
		if attack_allowed and active_maneuver == &"" and opponent_gap_m > 1.5 and opponent_gap_m < 20.0 and abs_curv > 0.018 and dist_to_peak > 18.0 and dist_to_peak < 56.0:
			var s_lb := driver.late_brake_affinity * 1.02 + driver.aggression * 0.30 + rng.randf_range(0.0, 0.20)
			scores.append({"id": &"late_brake", "key": "MOVE_LATE_BRAKE", "score": s_lb, "dur": 2.1})

		# 4. Defensive Blocking (路線封鎖) — leading narrowly
		if not opponent_dark and active_maneuver == &"" and opponent_gap_m < -2.0 and opponent_gap_m > -18.0 and abs_curv < 0.018:
			var s_db := driver.defensive_block_affinity * 0.90 + rng.randf_range(0.0, 0.18)
			scores.append({"id": &"defensive_block", "key": "MOVE_BLOCKING", "score": s_db, "dur": 2.3})

		if active_maneuver == &"":
			var best_score := 0.76
			var chosen: Dictionary = {}
			for cand in scores:
				var penalty := GUTTER_REPEAT_PENALTY if cand["id"] == &"gutter_hook" else REPEAT_PENALTY
				var score := float(cand["score"]) - penalty * float(_use_counts.get(cand["id"], 0.0))
				if score > best_score:
					best_score = score
					chosen = cand

			if not chosen.is_empty():
				active_maneuver = chosen["id"]
				_use_counts[active_maneuver] = float(_use_counts.get(active_maneuver, 0.0)) + 1.0
				active_label_key = chosen["key"]
				maneuver_timer = float(chosen["dur"])
				cooldown_timer = float(chosen["dur"]) + rng.randf_range(3.6, 6.8)
				newly_triggered = true

	var is_drift_driver := (driver.preferred_style == DriverProfile.DrivingStyle.DRIFT)
	var is_hybrid := (driver.preferred_style == DriverProfile.DrivingStyle.HYBRID)
	var want_drift := (
		((is_drift_driver or is_hybrid) and abs_curv > DRIFT_MIN_CURVATURE)
		or (active_maneuver == &"final_gamble")
	)
	var headlights_on := (active_maneuver != &"blind_attack")

	return {
		"maneuver_id": active_maneuver,
		"label_key": active_label_key,
		"newly_triggered": newly_triggered,
		"want_drift": want_drift,
		"headlights_on": headlights_on,
	}
