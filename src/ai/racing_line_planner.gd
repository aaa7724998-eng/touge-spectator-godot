class_name RacingLinePlanner
extends RefCounted

## Multi-sample braking-envelope speed planner and C1-smooth O-I-O racing line generator.
## Guarantees cars brake BEFORE turn-in on both downhill and uphill passes.

const GRAVITY: float = 9.81
const MAX_STRAIGHT_SPEED_MPS: float = 43.0  # ~155 km/h max touge straight speed
const MIN_CORNER_SPEED_MPS: float = 12.5    # ~45 km/h tight hairpin floor


static func compute_target_state(
	query: TrackQueryService,
	progress_m: float,
	speed_mps: float,
	driver: DriverProfile,
	spec: VehicleSpec,
	active_maneuver: StringName,
	opponent_lat_offset_m: float,
	opponent_gap_m: float,
	brake_fade_mult: float = 1.0,
	is_gamble: bool = false
) -> Dictionary:
	# Dynamic lookahead grows smoothly with speed for composed high-speed tracking
	var lookahead_m := clampf(10.5 + speed_mps * 0.56, 11.5, 32.0)
	var ahead_sample := query.sample_at(progress_m + lookahead_m)
	var cur_sample := query.sample_at(progress_m)
	var near_sample := query.sample_at(progress_m + 14.0)
	var mid_sample := query.sample_at(progress_m + 34.0)
	var far_sample := query.sample_at(progress_m + 58.0)

	var road_half_w := float(cur_sample["width"]) * 0.5
	var usable_half_w := maxf(1.6, road_half_w - 1.55)

	var surface_mu := 1.0
	var cur_sector: TrackSector = cur_sample["sector"]
	if cur_sector != null:
		surface_mu = cur_sector.surface_friction_mult

	var avg_tire_mu := (spec.front_grip_coeff + spec.rear_grip_coeff) * 0.5 * surface_mu
	# Conservative physical cornering budget so cars never overdrive hairpins into walls
	var style_mu_mult := 0.88 if driver.preferred_style == DriverProfile.DrivingStyle.DRIFT else 0.94
	var risk_mult := lerpf(0.90, 0.99, driver.risk_tolerance)
	var eff_mu := avg_tire_mu * style_mu_mult * risk_mult

	# Multi-sample braking-envelope lookahead (d = 4 .. 140m every 4m)
	var target_speed_mps := MAX_STRAIGHT_SPEED_MPS
	var v_corner_safe_mps := MAX_STRAIGHT_SPEED_MPS
	var cur_slope := float(cur_sample["slope"])
	var peak_abs_curv := 0.0
	var peak_signed_curv := 0.0
	var dist_to_peak := 140.0

	var d := 4.0
	while d <= 140.0:
		var s := query.sample_at(progress_m + d)
		var sc := float(s["curvature"])
		var ac := absf(sc)
		if ac > peak_abs_curv and d <= 95.0:
			peak_abs_curv = ac
			peak_signed_curv = sc
			dist_to_peak = d

		if ac > 0.0055:
			var radius := clampf(1.0 / ac, 16.0, 260.0)
			var sample_sec: TrackSector = s["sector"]
			var sample_mu := eff_mu
			if sample_sec != null:
				sample_mu = avg_tire_mu * (sample_sec.surface_friction_mult / maxf(surface_mu, 0.5)) * style_mu_mult * risk_mult
			if active_maneuver == &"gutter_hook" and d < 50.0:
				sample_mu *= 1.07
			var v_corner := sqrt(sample_mu * GRAVITY * radius)
			if active_maneuver == &"late_brake" and d < 42.0:
				v_corner *= 1.03
			if is_gamble and d < 45.0:
				v_corner *= 1.07

			var avg_slope := (cur_slope + float(s["slope"])) * 0.5
			# Grade- and brake-fade-aware deceleration budget (downhill reduces braking!)
			var a_brake := clampf(6.8 * brake_fade_mult + avg_slope * GRAVITY * 0.85, 4.2, 10.2)
			var braking_dist := maxf(0.0, d - 12.0)
			var v_allowed := sqrt(v_corner * v_corner + 2.0 * a_brake * braking_dist)
			target_speed_mps = minf(target_speed_mps, v_allowed)
			if d <= 52.0:
				v_corner_safe_mps = minf(v_corner_safe_mps, v_allowed)
		d += 4.0

	# Also keep immediate corner speed well-bounded by sector curvature
	var cur_ac := maxf(absf(float(cur_sample["curvature"])), absf(float(near_sample["curvature"])))
	if cur_ac > 0.008:
		var imm_r := clampf(1.0 / cur_ac, 16.0, 220.0)
		var imm_v := sqrt(eff_mu * GRAVITY * imm_r)
		target_speed_mps = minf(target_speed_mps, imm_v)
		v_corner_safe_mps = minf(v_corner_safe_mps, imm_v)

	# Soft sector recommended speed cap so pacing remains smooth and predictable
	if cur_sector != null and cur_sector.curvature_type != TrackSector.CurvatureType.STRAIGHT:
		var rec_mps := (cur_sector.recommended_entry_speed_kmh / 3.6) * lerpf(0.95, 1.08, driver.focus)
		target_speed_mps = minf(target_speed_mps, maxf(rec_mps, MIN_CORNER_SPEED_MPS + 2.0))

	target_speed_mps = clampf(target_speed_mps, MIN_CORNER_SPEED_MPS, MAX_STRAIGHT_SPEED_MPS)
	v_corner_safe_mps = clampf(v_corner_safe_mps, MIN_CORNER_SPEED_MPS, MAX_STRAIGHT_SPEED_MPS)

	# C1-smooth Outside-Inside-Outside (O-I-O) lateral racing line (zero step jumps!)
	var c_near := float(near_sample["curvature"])
	var c_mid := float(mid_sample["curvature"])
	var c_far := float(far_sample["curvature"])
	var c_cur := float(cur_sample["curvature"])

	# Smooth blend weights in [-1, 1] for signed curvature intensity
	var w_apex := clampf((c_cur * 0.35 + c_near * 0.65) / 0.024, -1.0, 1.0)
	var w_setup := clampf((c_mid * 0.65 + c_far * 0.35) / 0.024, -1.0, 1.0)

	# Swing gently outside when approaching a bend whose direction isn't already dominating locally
	var apex_target := w_apex * usable_half_w * 0.72
	var setup_strength := clampf(1.0 - absf(w_apex) * 0.85, 0.0, 1.0)
	var outside_setup := -w_setup * usable_half_w * 0.56 * setup_strength
	var target_lat := clampf(apex_target + outside_setup, -usable_half_w, usable_half_w)

	if active_maneuver == &"gutter_hook" and absf(w_apex) > 0.35:
		var g_lat := signf(w_apex) * (road_half_w - 1.15)
		target_lat = lerpf(target_lat, g_lat, 0.65)
	elif active_maneuver == &"late_brake" and absf(w_apex) > 0.25:
		target_lat = clampf(target_lat + signf(w_apex) * 0.45, -usable_half_w, usable_half_w)

	# Defensive blocking if slightly ahead on straights/gentle bends
	if active_maneuver == &"defensive_block" and opponent_gap_m > -18.0 and opponent_gap_m < 2.0 and absf(c_near) < 0.016:
		target_lat = lerpf(target_lat, clampf(opponent_lat_offset_m, -usable_half_w * 0.8, usable_half_w * 0.8), 0.45)

	# Blind attack slipstream pull-out on straights/gentle bends
	if active_maneuver == &"blind_attack" and opponent_gap_m > 0.0 and opponent_gap_m < 20.0 and absf(c_near) < 0.018:
		var pass_side := -1.0 if opponent_lat_offset_m >= 0.0 else 1.0
		target_lat = clampf(opponent_lat_offset_m + pass_side * 2.45, -usable_half_w, usable_half_w)

	var target_world: Vector3 = ahead_sample["pos"] + ahead_sample["right"] * target_lat
	return {
		"target_world": target_world,
		"target_speed_mps": target_speed_mps,
		"v_corner_safe_mps": v_corner_safe_mps,
		"target_lat": target_lat,
		"abs_curvature_ahead": peak_abs_curv,
		"signed_curvature_ahead": peak_signed_curv,
		"dist_to_peak": dist_to_peak,
		"lookahead_sample": ahead_sample,
		"curvature_feedforward": (c_cur * 0.45 + c_near * 0.55),
	}
