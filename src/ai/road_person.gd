class_name RoadPerson
extends RefCounted

## Somebody drives, not a machine: for every bend they choose one of the ways they have practised, judge it a little differently each time, and now
## and then get it wrong. The same as tools/person.py; change it there first. NoteDriver does the driving.

const PATIENCE: Dictionary = {"grip": 2.0, "power": 1.0, "fast": 1.5, "hold": 1.0, "four": 1.4}
const LATE: int = 0       # a row of `misjudged`: metres late with the feet, m/s and metres right they take themselves for, patience with the notes
const FAST: int = 1
const RIGHT: int = 2
const PATIENT: int = 3
const IN_HAND: int = 4     # 1: can be driven with something in hand; a slide cannot, slower than practised it is no slide any more
const COLUMNS: int = 5
const CAN_WAIT: Dictionary = {"grip": 1.0, "power": 1.0, "fast": 0.0, "hold": 0.0, "four": 0.0}
const ALL_IN_M: float = 100.0      # before a slide: there they begin to use all of it
const PEOPLE: Dictionary = {
	&"fujiwara": {"likes": {"four": 1.0, "fast": 0.55, "hold": 0.2, "grip": 0.3}, "tenth": 0.25, "care": 8.0, "feet": 0.35, "speed": 0.12, "place": 0.10, "wrong": 0.018, "by": [2.5, 5.0], "cruise": 0.96, "nerves": 160.0, "shaky": 0.5},
	&"nakazato": {"likes": {"grip": 1.0, "power": 1.6}, "tenth": 0.8, "care": 2.0, "feet": 0.6, "speed": 0.2, "place": 0.08, "wrong": 0.05, "by": [3.0, 7.0], "cruise": 0.94, "nerves": 60.0, "shaky": 1.0},
}


## One bend of the plan: a way (number in PractisedWays), and what they misjudge there.
class Bend:
	var way: int = 0
	var late_m: float = 0.0
	var fast_mps: float = 0.0
	var right_m: float = 0.0
	var is_wrong: bool = false


var known: PractisedWays
var plan: Array[Bend] = []
var rows: PackedFloat32Array
var answers: PackedFloat32Array
var misjudged: PackedFloat64Array
var used: PackedFloat32Array               # RoadNotes.used of the ways they chose


func _init(p_known: PractisedWays) -> void:
	known = p_known


func make_plan(driver_id: StringName, rng: RandomNumberGenerator) -> void:
	plan.clear()
	for k in range(known.cuts.size()):
		plan.append(choose(driver_id, rng, k))
	lay_out()


## One bend more. tense: 0..1, how much the other car weighs on them; breaks: it has become too much, this one goes wrong (RoadNerves)
func choose(driver_id: StringName, rng: RandomNumberGenerator, k: int, tense: float = 0.0, breaks: bool = false) -> Bend:
	var habits: Dictionary = PEOPLE[driver_id]
	var last := plan[k - 1].way if k > 0 else 0
	var worth := PackedFloat64Array()
	var sum := 0.0
	for way in range(known.names.size()):
		var at := way * known.cuts.size() + k
		var is_fit := true
		for i in range(0, known.unfit.size(), 3):
			is_fit = is_fit and not (known.unfit[i] == k and known.unfit[i + 1] == last and known.unfit[i + 2] == way)
		worth.append(float(habits["likes"][known.names[way]]) * exp(-float(habits["tenth"]) * 10.0 * known.costs[at] - float(habits["care"]) * known.risk[at]) if is_fit else 0.0)
		sum += worth[way]
	var drawn := rng.randf() * sum
	var bend := Bend.new()
	for way in range(worth.size()):
		if worth[way] > 0.0:
			bend.way = way
			if drawn < worth[way]:
				break
		drawn -= worth[way]
	var shaky := 1.0 + float(habits["shaky"]) * tense
	bend.late_m = rng.randfn(0.0, float(habits["feet"]) * shaky)
	bend.fast_mps = rng.randfn(0.0, float(habits["speed"]) * shaky)
	bend.right_m = rng.randfn(0.0, float(habits["place"]) * shaky)
	if rng.randf() < float(habits["wrong"]) * shaky * shaky or breaks:
		bend.is_wrong = true
		bend.late_m = rng.randf_range(habits["by"][0], habits["by"][1])
	return bend


## The plan as notes for the whole road, and what they misjudge as rows beside them.
func lay_out() -> void:
	begin()
	for k in range(plan.size()):
		lay_bend(k)


## Grip all the way: where they have not made up their mind yet.
func begin() -> void:
	var grip := known.notes[0]
	var count := grip.rows.size() / RoadNotes.ROW
	rows = grip.rows.duplicate()
	answers = grip.answers.duplicate()
	used = grip.used.duplicate()
	misjudged = PackedFloat64Array()
	misjudged.resize(count * COLUMNS)
	for i in range(count):
		misjudged[i * COLUMNS + PATIENT] = PATIENCE["grip"]
		misjudged[i * COLUMNS + IN_HAND] = 1.0


func lay_bend(k: int, from_m: float = 0.0) -> void:
	var bend := plan[k]
	var notes := known.notes[bend.way]
	var way: String = known.names[bend.way]
	var first_m := known.notes[0].first_m
	var count := misjudged.size() / COLUMNS
	var a := known.cuts[k]
	var z := known.cuts[k + 1] if k + 1 < known.cuts.size() else 1e9
	var to := minf(z, known.bends[k] + 120.0)
	var from := maxi(ceili((a - first_m) / RoadNotes.STEP_M), 0)
	if CAN_WAIT[way] == 0.0:          # a slide begins as fast as it was practised: by then nothing is held back any more
		for i in range(maxi(ceili((a - ALL_IN_M - first_m) / RoadNotes.STEP_M), maxi(int((from_m - first_m) / RoadNotes.STEP_M), 0)), from):
			var at := i * COLUMNS + IN_HAND
			misjudged[at] = minf(misjudged[at], clampf((a - first_m - i * RoadNotes.STEP_M) / ALL_IN_M, 0.0, 1.0))
	for i in range(from, count):
		var s := first_m + i * RoadNotes.STEP_M
		if s >= z:
			break
		for j in range(RoadNotes.ROW):
			rows[i * RoadNotes.ROW + j] = notes.rows[i * RoadNotes.ROW + j]
		for j in range(RoadNotes.ANSWERS):
			answers[i * RoadNotes.ANSWERS + j] = notes.answers[i * RoadNotes.ANSWERS + j]
		if not used.is_empty():
			used[i * 2] = notes.used[i * 2]
			used[i * 2 + 1] = notes.used[i * 2 + 1]
		var at := i * COLUMNS
		misjudged[at + LATE] = bend.late_m * clampf((s - a) / 10.0, 0.0, 1.0) * clampf((known.bends[k] + 4.0 - s) / 10.0, 0.0, 1.0)
		var on := clampf((s - a) / 20.0, 0.0, 1.0) * clampf((to - s) / 20.0, 0.0, 1.0)
		misjudged[at + FAST] = bend.fast_mps * on
		misjudged[at + RIGHT] = bend.right_m * on
		misjudged[at + PATIENT] = PATIENCE[way]
		misjudged[at + IN_HAND] = CAN_WAIT[way]


## Not that way there after all, but grip: somebody is beside them.
func make_grip(k: int, from_m: float) -> void:
	plan[k].way = 0
	var first_m := known.notes[0].first_m
	for i in range(maxi(int((from_m - first_m) / RoadNotes.STEP_M), 0), clampi(ceili((known.cuts[k] - first_m) / RoadNotes.STEP_M), 0, misjudged.size() / COLUMNS)):
		var bend := get_bend_at(first_m + i * RoadNotes.STEP_M)      # nothing to be fast for any more: again as much in hand as before
		misjudged[i * COLUMNS + IN_HAND] = CAN_WAIT[known.names[bend.way]] if bend != null else 1.0
	lay_bend(k, from_m)


func get_bend_at(metre: float) -> Bend:
	var k := known.cuts.bsearch(metre, false) - 1
	return plan[k] if k >= 0 and k < plan.size() else null
