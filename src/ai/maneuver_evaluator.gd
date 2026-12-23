class_name ManeuverEvaluator
extends RefCounted

var active_maneuver: StringName = &""
var active_label_key: String = ""
var maneuver_timer: float = 0.0
var cooldown_timer: float = 2.0


func reset() -> void:
	active_maneuver = &""
	active_label_key = ""
	maneuver_timer = 0.0
	cooldown_timer = 1.8


func evaluate(
	dt: float,
	vehicle: TougeVehicle,
	driver: DriverProfile,
	opponent_gap_m: float,      # + = opponent is ahead, - = we are ahead
	curv_ahead: Dictionary,
	sector: TrackSector,
	rng: RandomNumberGenerator
) -> Dictionary:
	cooldown_timer = maxf(0.0, cooldown_timer - dt)
	if maneuver_timer > 0.0:
		maneuver_timer -= dt
		if maneuver_timer <= 0.0:
			active_maneuver = &""
			active_label_key = ""

	var newly_triggered := false
	var abs_curv := float(curv_ahead["abs_curvature"])
	var signed_curv := float(curv_ahead["signed_curvature"])
	var dist_to_peak := float(curv_ahead["distance_ahead"])

	if active_maneuver == &"" and cooldown_timer <= 0.0 and vehicle.speed_kmh > 42.0:
		var scores: Array[Dictionary] = []

		# 1. Gutter Hook (水溝蓋跑法！)
		if sector != null and sector.gutter_side != TrackSector.GutterSide.NONE and abs_curv > 0.022 and dist_to_peak < 48.0:
			var side_ok := (
				sector.gutter_side == TrackSector.GutterSide.BOTH
				or (sector.gutter_side == TrackSector.GutterSide.LEFT and signed_curv < 0.0)
				or (sector.gutter_side == TrackSector.GutterSide.RIGHT and signed_curv > 0.0)
			)
			if side_ok:
				var s_gh := driver.gutter_hook_affinity * 1.15 + rng.randf_range(0.0, 0.25)
				scores.append({"id": &"gutter_hook", "key": "MOVE_GUTTER_HOOK", "score": s_gh, "dur": 2.4})

		# 2. Blind Attack (關燈偷襲！) — chasing closely!
		if opponent_gap_m > 3.5 and opponent_gap_m < 24.0 and (sector == null or sector.has_blind_crest or abs_curv < 0.026):
			var s_ba := driver.blind_attack_affinity * 1.05 + driver.overtaking_appetite * 0.35 + rng.randf_range(0.0, 0.22)
			scores.append({"id": &"blind_attack", "key": "MOVE_BLIND_ATTACK", "score": s_ba, "dur": 3.2})

		# 3. Late-Braking Dive (晚煞車切內線！)
		if opponent_gap_m > 1.5 and opponent_gap_m < 22.0 and abs_curv > 0.018 and dist_to_peak > 14.0 and dist_to_peak < 58.0:
			var s_lb := driver.late_brake_affinity * 1.05 + driver.aggression * 0.35 + rng.randf_range(0.0, 0.22)
			scores.append({"id": &"late_brake", "key": "MOVE_LATE_BRAKE", "score": s_lb, "dur": 2.2})

		# 4. Defensive Blocking (路線封鎖) — leading narrowly!
		if opponent_gap_m < -2.0 and opponent_gap_m > -19.0:
			var s_db := driver.defensive_block_affinity * 0.92 + rng.randf_range(0.0, 0.20)
			scores.append({"id": &"defensive_block", "key": "MOVE_BLOCKING", "score": s_db, "dur": 2.5})

		var best_score := 0.72  # Minimum threshold for spectacle clarity
		var chosen: Dictionary = {}
		for cand in scores:
			if float(cand["score"]) > best_score:
				best_score = float(cand["score"])
				chosen = cand

		if not chosen.is_empty():
			active_maneuver = chosen["id"]
			active_label_key = chosen["key"]
			maneuver_timer = float(chosen["dur"])
			cooldown_timer = float(chosen["dur"]) + rng.randf_range(3.2, 6.2)
			newly_triggered = true

	var want_drift := (driver.drift_bias > 0.52 and abs_curv > 0.020) or active_maneuver == &"late_brake"
	var headlights_on := (active_maneuver != &"blind_attack")

	return {
		"maneuver_id": active_maneuver,
		"label_key": active_label_key,
		"newly_triggered": newly_triggered,
		"want_drift": want_drift,
		"headlights_on": headlights_on,
	}
