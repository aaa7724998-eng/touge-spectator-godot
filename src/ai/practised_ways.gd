class_name PractisedWays
extends Resource

## Every way to drive one road that was practised with one car, and what its driver knows about them: where to change from one to another, what each
## costs in every bend, how often it goes wrong there, and which do not go together. Worked out by tools/person.py, written by tools/export_person.py.

@export var names: PackedStringArray = PackedStringArray()     # the first is grip
@export var notes: Array[RoadNotes] = []
@export var cuts: PackedFloat64Array = PackedFloat64Array()    # metre where bend k begins to matter
@export var bends: PackedFloat64Array = PackedFloat64Array()   # and where the hairpin itself begins
@export var costs: PackedFloat64Array = PackedFloat64Array()   # way by way, a number per bend: seconds against the fastest way there
@export var risk: PackedFloat64Array = PackedFloat64Array()    # how often everyday errors alone spoil it
@export var unfit: PackedInt32Array = PackedInt32Array()       # threes: bend, way before, way that cannot follow
