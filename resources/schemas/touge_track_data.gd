class_name TougeTrackData
extends Resource

@export var track_id: StringName = &"akina"
@export var name_key: String = "TRACK_AKINA"
@export var region_key: String = "TRACK_AKINA_REGION"
@export var scene_path: String = "res://scenes/tracks/akina_pass.tscn"
@export var total_length_m: float = 2400.0
@export var default_owner_driver_id: StringName = &"fujiwara"
@export var sectors: Array[TrackSector] = []
@export var supports_downhill: bool = true
@export var supports_uphill: bool = true
