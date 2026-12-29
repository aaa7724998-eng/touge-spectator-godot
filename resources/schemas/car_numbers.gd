class_name CarNumbers
extends Resource

## One car for RealCar, written by tools/pack_skill.gd from tools/cars.py, car.py and gtr.py.

@export var vehicle_id: StringName = &""
@export var car: PackedFloat64Array = PackedFloat64Array()       # test_car.numbers()
@export var gears: PackedFloat64Array = PackedFloat64Array()
@export var curve_x: PackedFloat64Array = PackedFloat64Array()
@export var curve_y: PackedFloat64Array = PackedFloat64Array()
@export var pulls: PackedFloat64Array = PackedFloat64Array()     # by_eye.line(): what the engine gives at 1 m/s, what the driven wheels can hold (m/s2), air
