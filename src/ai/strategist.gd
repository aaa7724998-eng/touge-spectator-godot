class_name Strategist
extends RefCounted

## The viewer as the strategist of one of the two: before a bend that is worth a fight they are asked for a call (Calls), the one on the other side makes
## theirs, and RoadDuel plays the scene that comes of it. No answer in time: the driver decides alone. A race without a strategist knows nothing of this.

signal asked
signal answered

const WORTH_MPS: float = 0.35             # so much faster here is worth mentioning

var car: int = 0                          # whose strategist: 0 or 1
var is_asking: bool = false
var theirs: int = 0                       # what the other one is going to call: made up before the viewer answers
var attacks: bool = false                 # what is asked for: an attack, or how to defend
var bend: Vector3 = Vector3.ZERO          # which one it is about: from, to, +1 to the right
var worth_mps: float = 0.0                # so much faster we are there, by car and knowledge of the road alone
var from_m: float = 0.0
var till_m: float = 0.0
var last: Dictionary = {}                 # mine, theirs, verdict (+1: we read them), attacks, alone
var calls: int = 0                        # answered by the viewer
var right: int = 0
var wrong: int = 0
var heard: Dictionary = {0: {true: [] as Array[int], false: [] as Array[int]}, 1: {true: [] as Array[int], false: [] as Array[int]}}      # car -> attacks -> what it called


func _init(slot: int) -> void:
	car = slot


func ask(p_attacks: bool, p_theirs: int, p_bend: Vector3, p_worth_mps: float, p_from_m: float, p_till_m: float) -> void:
	attacks = p_attacks
	theirs = p_theirs
	bend = p_bend
	worth_mps = p_worth_mps
	from_m = p_from_m
	till_m = p_till_m
	is_asking = true
	asked.emit()


func settle(mine: int, alone: bool) -> void:
	is_asking = false
	heard[car][attacks].append(mine)
	heard[1 - car][not attacks].append(theirs)
	var verdict := Calls.judge(mine if attacks else theirs, theirs if attacks else mine) * (1 if attacks else -1)
	if not alone:
		calls += 1
		right += int(verdict > 0)
		wrong += int(verdict < 0)
	last = {"mine": mine, "theirs": theirs, "verdict": verdict, "attacks": attacks, "alone": alone}
	answered.emit()
