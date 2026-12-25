class_name VehicleSpec
extends Resource

enum Drivetrain { FR, FF, AWD, MR }

@export_group("Identity")
@export var vehicle_id: StringName = &""
@export var display_name_key: String = "CAR_AE86"
@export var chassis_code: String = "AE86"
@export var body_color: Color = Color(0.95, 0.96, 0.98)
@export var accent_livery_color: Color = Color(0.09, 0.1, 0.13)
@export var silhouette_type: StringName = &"ae86"

@export_group("Chassis & Drivetrain")
@export var drivetrain: Drivetrain = Drivetrain.FR
@export var mass_kg: float = 940.0
@export var center_of_mass_offset: Vector3 = Vector3(0.0, -0.34, 0.04)
@export_range(0.0, 1.0) var front_torque_ratio: float = 0.0
@export_range(0.0, 1.0) var lsd_lock_factor: float = 0.65

@export_group("Powertrain & Turbo")
@export var peak_torque_nm: float = 165.0
@export var idle_rpm: float = 950.0
@export var redline_rpm: float = 8200.0
@export var shift_up_rpm: float = 7900.0
@export var shift_down_rpm: float = 4400.0
@export var torque_curve: Curve
@export var gear_ratios: PackedFloat32Array = PackedFloat32Array([3.58, 2.02, 1.38, 1.0, 0.86])
@export var final_drive_ratio: float = 4.30
@export var has_turbo: bool = false
@export var turbo_max_boost_mult: float = 1.35
@export var turbo_spool_rate: float = 2.2
@export var turbo_full_boost_rpm: float = 4000.0
## Misfiring system: fuel burns in the exhaust while the throttle is shut and keeps the turbo spinning.
@export var anti_lag: bool = false

@export_group("Simcade Tire, Drift & Brakes")
## Share of the weight on the front wheels, and how high it sits.
@export_range(0.35, 0.70) var front_weight: float = 0.53
@export var cg_height_m: float = 0.50
@export var wheelbase_m: float = 2.45
## Load each tire is made for: follows from its width.
@export var front_tire_load_n: float = 3000.0
@export var rear_tire_load_n: float = 3000.0
## Share of the body roll the front springs carry. More: the front outer tire is overworked, understeer.
@export_range(0.3, 0.7) var front_roll_share: float = 0.52
## How little a knock upsets the car. FF cars pull themselves straight and drive on.
@export_range(0.0, 1.0) var knock_resistance: float = 0.0
@export var optimal_drift_slip_deg: float = 24.0
@export var drift_assist_damping: float = 0.72
@export var max_brake_force_n: float = 11500.0
@export var brake_bias_front: float = 0.64
## What the discs can swallow: the iron of the front pair, which does most of the work.
@export var brake_heat_kj_per_k: float = 7.0

## A car rebuilt for every road by an owner who knows how: road and direction ("akina_dh") -> names from
## SETUPS. Chosen by the clock (tools/run_tuning.sh).
@export var setups: Dictionary = {}

@export_group("Visual Spectacle Multipliers")
@export_range(0.8, 2.0) var visual_roll_multiplier: float = 1.45
@export_range(0.8, 2.0) var visual_pitch_multiplier: float = 1.35


## Every part gives something and takes something: factors on the car's own numbers.
const SETUPS: Dictionary = {
	"TURBO_BIG": {"peak_torque_nm": 1.05, "turbo_full_boost_rpm": 1.5, "turbo_spool_rate": 0.55},
	"TURBO_QUICK": {"peak_torque_nm": 0.97, "turbo_full_boost_rpm": 0.65, "turbo_spool_rate": 1.8},
	"GEARS_SHORT": {"final_drive_ratio": 1.08},
	"GEARS_LONG": {"final_drive_ratio": 0.93},
	"SPRINGS_LOOSE": {"front_roll_share": 0.92},
	"SPRINGS_TIGHT": {"front_roll_share": 1.08},
}


## The car as it stands at the start on this road.
func for_road(track_id: StringName, direction: RaceRule.Direction) -> VehicleSpec:
	return with_parts(get_parts(track_id, direction))


func get_parts(track_id: StringName, direction: RaceRule.Direction) -> Array:
	return setups.get("%s_%s" % [track_id, "dh" if direction == RaceRule.Direction.DOWNHILL else "uh"], []) as Array


func with_parts(parts: Array) -> VehicleSpec:
	if parts.is_empty():
		return self
	var tuned := duplicate() as VehicleSpec
	for part: String in parts:
		for property: String in SETUPS[part]:
			tuned.set(property, float(tuned.get(property)) * float(SETUPS[part][property]))
	return tuned


## What the car can do on a grade never changes, and planners ask thousands of times a second.
const SLOPE_STEP: float = 0.01
const SLOPE_MOST: float = 0.20
var _balanced_limits: PackedFloat32Array = []
var _corner_limits: Array[PackedFloat32Array] = []
var _brake_limit: float = 0.0
var _push_at: PackedFloat32Array = []


## Steady cornering limit in g on this grade (+ = climbing). See SimcadeTireModel.get_corner_limit().
func get_corner_limit(slope: float, sliding: bool) -> float:
	if _corner_limits.is_empty():
		for s: bool in [false, true]:
			var table := PackedFloat32Array()
			for i in range(int(2.0 * SLOPE_MOST / SLOPE_STEP) + 2):
				table.append(SimcadeTireModel.get_corner_limit(self, i * SLOPE_STEP - SLOPE_MOST, s))
			_corner_limits.append(table)
	var f := (clampf(slope, -SLOPE_MOST, SLOPE_MOST) + SLOPE_MOST) / SLOPE_STEP
	var i := int(f)
	var limits := _corner_limits[int(sliding)]
	return lerpf(limits[i], limits[i + 1], f - i)


func get_balanced_limit(slope: float) -> float:
	if _balanced_limits.is_empty():
		for i in range(int(2.0 * SLOPE_MOST / SLOPE_STEP) + 2):
			_balanced_limits.append(SimcadeTireModel.get_balanced_limit(self, i * SLOPE_STEP - SLOPE_MOST))
	var f := (clampf(slope, -SLOPE_MOST, SLOPE_MOST) + SLOPE_MOST) / SLOPE_STEP
	return lerpf(_balanced_limits[int(f)], _balanced_limits[int(f) + 1], f - int(f))


func get_brake_limit() -> float:
	if _brake_limit <= 0.0:
		_brake_limit = SimcadeTireModel.get_brake_limit(self)
	return _brake_limit


## Full throttle in the right gear at this speed, m/s², as far as the driven tires can take it.
func get_push_at(speed_mps: float) -> float:
	if _push_at.is_empty():
		var engine := DrivetrainSolver.new()
		var most := SimcadeTireModel.get_drive_limit(self)
		for v in range(0, 61):
			engine.settle(self, float(v))
			var force := 0.0
			for _k in range(40):
				force = float(engine.step(self, float(v), 1.0, 0.02)["total_drive_force_n"])
			_push_at.append(minf(force / mass_kg, most))
	var f := clampf(speed_mps, 0.0, 59.0)
	return lerpf(_push_at[int(f)], _push_at[int(f) + 1], f - int(f))


func get_drivetrain_key() -> String:
	match drivetrain:
		Drivetrain.FR:
			return "DRIVETRAIN_FR"
		Drivetrain.FF:
			return "DRIVETRAIN_FF"
		Drivetrain.AWD:
			return "DRIVETRAIN_AWD"
		_:
			return "DRIVETRAIN_MR"


func sample_torque_multiplier(normalized_rpm: float) -> float:
	var x := clampf(normalized_rpm, 0.0, 1.0)
	if torque_curve != null:
		return maxf(0.25, torque_curve.sample_baked(x))
	return 0.65 + 0.35 * sin(x * PI)
