class_name Calls
extends RefCounted

## What two strategists shout into the radio before a bend: one of three ways to attack, one of three ways to defend. Each one beats one and fears one:
##   inside  beats "keeps the line" (the door is open),        fears "shuts the inside"
##   cut     beats "brakes late" (he runs wide, cut in there), fears "keeps the line" (he does not run wide)
##   outside beats "shuts the inside" (he is slow there),      fears "brakes late" (he runs out of road with him)
## Whoever read the other one right has it his way, unless the car cannot do it here at all; if neither did, the road decides (RoadDuel._edge).

enum Attack { INSIDE, CUT, OUTSIDE }
enum Defence { SHUTS, LINE, LATE }

const ATTACK_IDS: Array[String] = ["INSIDE", "CUT", "OUTSIDE"]
const DEFENCE_IDS: Array[String] = ["SHUTS", "LINE", "LATE"]
const HABIT_POWER: float = 3.0            # how far they stand out from each other
const REMEMBERS: int = 5                  # so many calls of the other side they keep in mind


## +1: the one who attacks read it right, -1: the one who defends did, 0: nobody
static func judge(attack: int, defence: int) -> int:
	return -1 if attack == defence else (1 if defence == (attack + 1) % 3 else 0)


## The call that beats this one
static func get_answer_to(call: int, attacks: bool) -> int:
	return call if attacks else (call + 2) % 3        # attacks: the call to be beaten is an attack, so the answer is a defence


## What somebody likes to do, as shares of one. It comes from who they are, and never changes: that is what can be learned about them
static func get_habit(who: DriverProfile, attacks: bool) -> PackedFloat32Array:
	var likes := PackedFloat32Array()
	if attacks:
		likes = [0.35 + 0.35 * who.overtaking_appetite + (0.45 if who.own_moves.has(&"late_brake") else 0.0),
			0.15 + 0.50 * who.composure_under_pressure + (0.45 if who.own_moves.has(&"cross") else 0.0) + (0.25 if who.own_moves.has(&"shadow") else 0.0),
			0.20 + 0.45 * who.risk_tolerance + (0.45 if who.own_moves.has(&"linked") else 0.0) + who.slide_deg / 100.0]
	else:
		likes = [0.10 + 0.95 * who.defensive_block_affinity,
			0.05 + 0.55 * who.focus + 0.35 * who.composure_under_pressure,
			0.15 + 0.60 * who.risk_tolerance + (0.50 if who.own_moves.has(&"late_brake") else 0.0)]
	return _share(likes, HABIT_POWER)


## seen: what the other side called so far in this race. A clear head looks for a pattern in it and answers that; full of nerves only the habits are left
static func choose(who: DriverProfile, attacks: bool, nerves: float, seen: Array[int], rng: RandomNumberGenerator) -> int:
	var likes := get_habit(who, attacks)
	var reads := who.focus * clampf(1.2 - nerves, 0.0, 1.0) * clampf(seen.size() / 3.0, 0.0, 1.0) * 0.4
	var counts := PackedFloat32Array([0.0, 0.0, 0.0])
	for call in seen.slice(-REMEMBERS):
		counts[call] += 1.0
	if not seen.is_empty():
		var expects := _share(counts, 1.5)
		for call in range(3):
			var answer := get_answer_to(call, not attacks)
			likes[answer] += expects[call] * reads / (1.0 - reads)
	return _draw(_share(likes, 1.0 + clampf(nerves - 0.5, 0.0, 0.5) * 2.0), rng)


static func _share(likes: PackedFloat32Array, power: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var sum := 0.0
	for one in likes:
		out.append(pow(maxf(one, 0.0), power))
		sum += out[-1]
	for i in range(out.size()):
		out[i] /= maxf(sum, 0.0001)
	return out


static func _draw(shares: PackedFloat32Array, rng: RandomNumberGenerator) -> int:
	var at := rng.randf()
	for i in range(shares.size()):
		at -= shares[i]
		if at < 0.0:
			return i
	return shares.size() - 1


static func get_key(call: int, attacks: bool) -> String:
	return "CALL_" + (ATTACK_IDS[call] if attacks else DEFENCE_IDS[call])
