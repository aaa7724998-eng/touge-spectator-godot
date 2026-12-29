class_name RoadNotes
extends Resource

## The notes of one driver in one car for one road, made on the computer (tools/fight_school/notes.py, then tools/export_notes.py):
## what the car does and what hands and feet do, metre by metre, and how they answer when the car is a little off it.

const STEP_M: float = 2.0
const ROW: int = 13      # speed, angle, turning, metres right, direction | wheel, gas, brake, hand brake | gear |
#                         the slowest front wheel, the slowest and the fastest rear wheel, against the speed of the car
const ANSWERS: int = 10  # wheel to each of the first five, then the pedals to each

@export var track_id: StringName = &""
@export var direction: int = 0             # RaceRule.Direction
@export var vehicle_id: StringName = &""
@export var first_m: float = 28.0
@export var planned_s: float = 0.0
@export var car: PackedFloat64Array = PackedFloat64Array()      # test_car.numbers()
@export var gears: PackedFloat64Array = PackedFloat64Array()
@export var curve_x: PackedFloat64Array = PackedFloat64Array()
@export var curve_y: PackedFloat64Array = PackedFloat64Array()
@export var rows: PackedFloat32Array = PackedFloat32Array()
@export var answers: PackedFloat32Array = PackedFloat32Array()
## A car that wears: what was left of tires and brakes when each row was practised (tools/fight_school/worn.py), two numbers a row. Empty: nothing wears
@export var used: PackedFloat32Array = PackedFloat32Array()
## Driven by eye (EyeDriver): the bends taken sideways and how, EyeDriver.SLIDE numbers each. Empty: the notes are followed (NoteDriver)
@export var slides: PackedFloat32Array = PackedFloat32Array()
## Reckoned out and only shown (ReplayDriver.SHOWN numbers a row). Empty: somebody drives
@export var shown: PackedFloat32Array = PackedFloat32Array()
