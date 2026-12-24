class_name RaceForm
extends RefCounted

## What makes the same matchup end differently each night: a driver's form for this match,
## how well each sector clicks, and when the chaser stops studying the leader and attacks.
## Everything is rolled from the brain's seeded RNG, so seeded races stay reproducible.

const MATCH_FORM_SPREAD: float = 0.016
const SECTOR_FORM_SPREAD: float = 0.022
const TURF_BONUS: float = 0.004

## Early on, a gap makes the leader ease off and the chaser push, so the fight reaches
## the hairpins. After the showdown point the leader stops waiting.
const EASE_GAP_START_M: float = 16.0
const EASE_GAP_FULL_M: float = 42.0
const LEADER_EASE_MAX: float = 0.075
const CHASER_PUSH_MAX: float = 0.025   # on top of what the pressure of falling behind adds
## Extra commitment of a chaser who has studied the leader and is now attacking.
const ATTACK_BONUS: float = 0.036
const SHOWDOWN_PROGRESS: float = 0.66
## Good drivers keep something in hand. Only a close finish makes them use all of it.
const CRUISE_EFFORT: float = 0.95
const ALL_OUT_EFFORT: float = 1.015
const ALL_OUT_PROGRESS: float = 0.80
const ALL_OUT_GAP_M: float = 22.0

var match_form: float = 0.0
var sector_form: float = 0.0
var commit_progress: float = 0.5
var committed: bool = false
var all_out: bool = false
var _attacking: bool = false  # committed after stalking, i.e. a real chase

var _sector_index: int = -1


func begin_match(rng: RandomNumberGenerator, is_turf_owner: bool) -> void:
	match_form = rng.randf_range(-MATCH_FORM_SPREAD, MATCH_FORM_SPREAD)
	if is_turf_owner:
		match_form += TURF_BONUS


func begin_round(rng: RandomNumberGenerator, driver: DriverProfile, tension: float, can_stalk: bool) -> void:
	_sector_index = -1
	sector_form = 0.0
	committed = not can_stalk
	_attacking = false
	all_out = false
	# Hot-headed drivers and bitter rivals attack sooner.
	var impatience := driver.overtaking_appetite * 0.10 + driver.aggression * 0.08 + tension * 0.06
	commit_progress = clampf(rng.randf_range(0.46, 0.74) - impatience, 0.28, 0.66)


func enter_sector(rng: RandomNumberGenerator, driver: DriverProfile, sector: TrackSector) -> void:
	if sector == null or sector.sector_index == _sector_index:
		return
	_sector_index = sector.sector_index
	# Focused drivers are consistent; scattered ones swing between brilliant and sloppy.
	var spread := SECTOR_FORM_SPREAD * lerpf(1.25, 0.75, driver.focus)
	sector_form = rng.randf_range(-spread, spread)


## Returns true on the single tick the chaser decides to go for it.
func try_commit(progress_ratio: float, opponent_gap_m: float, sector: TrackSector) -> bool:
	if committed or opponent_gap_m <= 0.0 or opponent_gap_m > 30.0 or progress_ratio < commit_progress:
		return false
	# Prefer a sector that offers room, but never wait past the showdown.
	var window := sector.overtaking_window_score if sector != null else 0.5
	if window < 0.5 and progress_ratio < SHOWDOWN_PROGRESS:
		return false
	committed = true
	_attacking = true
	return true


## True on the tick a close fight reaches the final stretch and both drivers stop holding back.
func try_all_out(progress_ratio: float, opponent_gap_m: float) -> bool:
	if all_out or progress_ratio < ALL_OUT_PROGRESS or absf(opponent_gap_m) > ALL_OUT_GAP_M:
		return false
	all_out = true
	return true


## Speed multiplier from form and from the current gap (+ = opponent ahead).
func get_pace_multiplier(opponent_gap_m: float, progress_ratio: float) -> float:
	var pace := (ALL_OUT_EFFORT if all_out else CRUISE_EFFORT) + match_form + sector_form
	var gap_weight := smoothstep(EASE_GAP_START_M, EASE_GAP_FULL_M, absf(opponent_gap_m))
	if absf(opponent_gap_m) > 200.0:
		return pace  # no opponent to race against
	if opponent_gap_m > 0.0:
		pace += CHASER_PUSH_MAX * gap_weight
		if _attacking:
			pace += ATTACK_BONUS
	elif progress_ratio < SHOWDOWN_PROGRESS:
		pace -= LEADER_EASE_MAX * gap_weight
	return pace


## Speed cap that keeps an uncommitted chaser glued to the leader's bumper instead of passing.
func get_stalk_speed_cap(opponent_gap_m: float, opponent_speed_mps: float) -> float:
	if committed or opponent_gap_m <= 0.0 or opponent_gap_m > 30.0:
		return INF
	return maxf(4.0, opponent_speed_mps + (opponent_gap_m - 8.5) * 0.45)


## Before the showdown a leader with the faster car lifts on the straights instead of settling it
## on horsepower alone: the gap may open to a few car lengths, then the leader waits.
func get_wait_speed_cap(opponent_gap_m: float, opponent_speed_mps: float, progress_ratio: float) -> float:
	var lead := -opponent_gap_m
	if lead < EASE_GAP_START_M or lead > 200.0 or progress_ratio >= SHOWDOWN_PROGRESS:
		return INF
	return maxf(9.0, opponent_speed_mps + lerpf(5.0, -2.0, smoothstep(EASE_GAP_START_M, EASE_GAP_FULL_M * 0.8, lead)))
