class_name RacingLinePlanner
extends RefCounted

const GRAVITY: float = 9.81


static func compute_target_state(
	query: TrackQueryService,
	progress_m: float,
	speed_mps: float,
	driver: DriverProfile,
	spec: VehicleSpec,
	active_maneuver: StringName,
	opponent_lat_offset_m: float,
	opponent_gap_m: float
) -> Dictionary:
	# Dynamic lookahead grows with speed for smooth high-speed sweepers and tight hairpins
	var lookahead_m := clampf(11.0 + speed_mps * 0.58, 12.0, 34.0)
	var ahead_sample := query.sample_at(progress_m + lookahead_m)
	var cur_sample := query.sample_at(progress_m)
	var road_half_w := float(cur_sample["width"]) * 0.5
	var usable_half_w := maxf(1.8, road_half_w - 1.35)

	# Compute peak curvature ahead to plan corner entry speed
	var curv_info := query.get_max_abs_curvature_ahead(progress_m, 10.0, 105.0)
	var abs_curv := float(curv_info["abs_curvature"])
	var peak_curv := float(curv_info["signed_curvature"])
	var dist_to_peak := float(curv_info["distance_ahead"])

	var surface_mu := 1.0
	var cur_sector: TrackSector = cur_sample["sector"]
	if cur_sector != null:
		surface_mu = cur_sector.surface_friction_mult

	var base_grip := (spec.front_grip_coeff + spec.rear_grip_coeff) * 0.5 * surface_mu
	var risk_bonus := lerpf(0.92, 1.16, driver.risk_tolerance)
	var target_speed_mps := 46.0  # ~165 km/h max touge straight speed

	if abs_curv > 0.005:
		var corner_radius := clampf(1.0 / abs_curv, 18.0, 260.0)
		var v_corner := sqrt(base_grip * GRAVITY * corner_radius) * risk_bonus
		if active_maneuver == &"gutter_hook":
			v_corner *= 1.14
		elif active_maneuver == &"late_brake":
			v_corner *= 1.06

		# Deceleration distance adjustment (downhill grade reduces net braking capability)
		var slope := float(cur_sample["slope"])  # negative downhill, positive uphill
		var grade_decel := maxf(5.5, 9.2 + slope * GRAVITY)
		var dist_adj := maxf(0.0, dist_to_peak - 8.0)
		if active_maneuver == &"late_brake":
			dist_adj += 9.0
		var v_allowed := sqrt(v_corner * v_corner + 2.0 * grade_decel * dist_adj)
		target_speed_mps = minf(target_speed_mps, v_allowed)

	# Respect sector recommended ceiling slightly while keeping battles lively
	if cur_sector != null and cur_sector.curvature_type != TrackSector.CurvatureType.STRAIGHT:
		var rec_mps := (cur_sector.recommended_entry_speed_kmh / 3.6) * lerpf(0.98, 1.18, driver.aggression)
		target_speed_mps = minf(target_speed_mps, maxf(rec_mps, 17.0))

	target_speed_mps = clampf(target_speed_mps, 15.0, 48.0)

	# Racing line lateral offset: outside -> apex inside -> outside exit
	var target_lat := 0.0
	if abs_curv > 0.011:
		var inside_sign := signf(peak_curv)  # + = right, - = left
		if dist_to_peak > 46.0:
			# Swing wide before turn-in
			target_lat = -inside_sign * usable_half_w * 0.52
		else:
			# Dive toward apex
			target_lat = inside_sign * usable_half_w * 0.72
			if active_maneuver == &"gutter_hook":
				target_lat = inside_sign * (road_half_w - 0.92)
			elif active_maneuver == &"late_brake":
				target_lat = inside_sign * (usable_half_w * 0.85)

	# Defensive blocking if slightly ahead and defending
	if active_maneuver == &"defensive_block" and opponent_gap_m > -18.0 and opponent_gap_m < 2.0:
		target_lat = lerpf(target_lat, clampf(opponent_lat_offset_m, -usable_half_w, usable_half_w), 0.65)

	# Blind attack slipstream pull-out maneuver
	if active_maneuver == &"blind_attack" and opponent_gap_m > 0.0 and opponent_gap_m < 20.0:
		var pass_side := -1.0 if opponent_lat_offset_m >= 0.0 else 1.0
		target_lat = clampf(opponent_lat_offset_m + pass_side * 2.55, -usable_half_w, usable_half_w)

	var target_world: Vector3 = ahead_sample["pos"] + ahead_sample["right"] * target_lat
	return {
		"target_world": target_world,
		"target_speed_mps": target_speed_mps,
		"target_lat": target_lat,
		"abs_curvature_ahead": abs_curv,
		"signed_curvature_ahead": peak_curv,
		"dist_to_peak": dist_to_peak,
		"lookahead_sample": ahead_sample,
	}
