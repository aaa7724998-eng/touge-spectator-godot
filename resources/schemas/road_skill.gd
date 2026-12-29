class_name RoadSkill
extends Resource

## What everybody has learned about one road in one direction (tools/fight_school/school.py, packed by tools/pack_skill.gd): for every car a line, how much
## of the grip they manage there, how light the foot has to be and the gear, every 2 m. The speeds are worked out while driving (RaceDriver).

const STEP_M: float = 2.0
const NUMBERS: int = 5           # y in fifths of a mm (centimetres would make every bend look rough), grip in thousandths, foot in hundredths of m/s2, gear, grip when sliding in thousandths

@export var track_id: StringName = &""
@export var direction: int = 0             # RaceRule.Direction
@export var holds: float = 1.0             # how good the road is: 1 dry asphalt, less for snow
@export var count: int = 0
@export var halves: PackedByteArray = PackedByteArray()      # the two lines that keep to one half of the road, fifths of a mm: all of the right one, then the left one
@export var cars: Dictionary = {}          # vehicle_id -> PackedByteArray, NUMBERS of 16 bit a row
@export var slides: Dictionary = {}        # vehicle_id -> PackedFloat32Array, EyeDriver.SLIDE numbers a bend
@export var laps: Dictionary = {}          # vehicle_id -> seconds for the lap alone
