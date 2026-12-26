extends Node

signal race_started(rule: RaceRule, track: TougeTrackData, driver_a: DriverProfile, driver_b: DriverProfile)
signal round_started(round_index: int, lead_slot: int)
signal round_finished(round_index: int, winner_slot: int, reason_key: String)
signal race_finished(winner_slot: int, winner_name_key: String, reason_key: String)

signal maneuver_triggered(slot: int, maneuver_id: StringName, label_key: String)
signal overtake_occurred(new_leader_slot: int, pass_speed_kmh: float)
## The first car has only RaceRuleController.LAST_SPURT_M left. For the show only: no driver listens.
signal car_knocked(slot: int, strength: float)   # 0.1 a rub, 1 a crash; for the picture and the sound
signal drain_hooked(slot: int)               # wheels are in the drain now
signal manga_moment(new_leader_slot: int)   # a pass worth a page
signal last_spurt_started(leader_slot: int, gap_m: float)
signal thermal_warning(slot: int, warning_key: String)
signal slowmo_state_changed(active: bool)
signal camera_mode_changed(mode_name_key: String, is_auto: bool)
signal focus_car_changed(slot: int)

signal thermal_tier_changed(tier: int, tier_label_key: String)
signal fps_preference_changed(target_fps: int)

signal rivalry_challenge_spawned(challenge: Dictionary)
signal rivalry_challenge_accepted(challenge: Dictionary)
