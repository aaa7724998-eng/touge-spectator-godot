class_name TrackSector
extends Resource

enum CurvatureType { STRAIGHT, FAST_SWEEPER, S_BEND, HAIRPIN, CONSECUTIVE_HAIRPINS, CHICANE }
enum GutterSide { NONE, LEFT, RIGHT, BOTH }

@export var sector_index: int = 0
@export var name_key: String = "SECTOR_START_STRAIGHT"
@export var start_distance_m: float = 0.0
@export var end_distance_m: float = 200.0
@export var curvature_type: CurvatureType = CurvatureType.STRAIGHT
@export var recommended_entry_speed_kmh: float = 120.0
@export var road_width_m: float = 8.4
@export_range(0.0, 1.0) var overtaking_window_score: float = 0.5
@export_range(-0.18, 0.18) var downhill_grade_slope: float = -0.07
@export_range(0.5, 1.2) var surface_friction_mult: float = 1.0

@export_group("Touge Special Features")
@export var gutter_side: GutterSide = GutterSide.NONE
@export_range(0.0, 0.45) var gutter_hook_grip_bonus: float = 0.28
@export var has_blind_crest: bool = false
@export var has_trackside_camera: bool = true
