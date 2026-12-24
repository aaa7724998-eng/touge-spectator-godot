class_name TougeTrackData
extends Resource

@export var track_id: StringName = &"akina"
@export var name_key: String = "TRACK_AKINA"
@export var region_key: String = "TRACK_AKINA_REGION"
@export var total_length_m: float = 2400.0
@export var default_owner_driver_id: StringName = &"fujiwara"
@export var sectors: Array[TrackSector] = []
@export var supports_downhill: bool = true
@export var supports_uphill: bool = true
## A loop that climbs as much as it falls (raced one way only, from start to end).
@export var is_mixed: bool = false
## Crews pick harder rubber for a road that is all hairpins, so the race is decided by driving.
@export_range(0.3, 1.5) var tire_wear_mult: float = 1.0
@export var tactic_key: String = "TRACK_AKINA_TACTIC"
## The road from top (or start) to end, one entry per piece: x = sector index, y = length in m (whole),
## z = radius in m (+ right, - left, 0 straight), w = grade (- falls). Sector start/end distances must
## match (checked by the tests).
@export var segments: PackedVector4Array = PackedVector4Array()
@export var practiced: PracticedLines = null


func supports(direction: RaceRule.Direction) -> bool:
	return supports_downhill if direction == RaceRule.Direction.DOWNHILL else supports_uphill


func get_sector_lengths() -> PackedFloat32Array:
	var lengths := PackedFloat32Array()
	for seg in segments:
		if int(seg.x) >= lengths.size():
			lengths.append(0.0)
		lengths[int(seg.x)] += seg.y
	return lengths
