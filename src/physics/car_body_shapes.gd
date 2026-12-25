class_name CarBodyShapes
extends RefCounted

## What each body looks like, in metres. z runs from the nose (0) to the tail (length), y from the road up.
## Lengths, widths, heights and wheelbases are those of the real cars; the lines in between are drawn after
## their side view.

const DEFAULT: Dictionary = {
	"length": 4.30, "width": 1.70, "height": 1.32, "wheelbase": 2.50, "overhang": 0.88,
	"nose": 0.68, "cowl": Vector2(1.45, 0.90), "roof_front": 2.10, "roof_rear": 2.95, "glass_end": Vector2(3.75, 0.94), "tail": 0.94,
	"sill": 0.17, "flare": 0.030, "tuck": 0.80, "bow": 0.16, "doors": Vector2(1.52, 2.62), "rear_door": 0.0, "pillar": 0.09,
	"round": 0.5,          # 0: folded steel of the eighties, 1: a pebble
	"popup": false,
	"lamps": [0.40, 0.76, 0.56, 0.66],         # inner x, outer x (share of half the width: 1 = edge), y low, y high
	"lamp_slant": 0.0,     # how much the inner end hangs down, m
	"grille": [0.0, 0.36, 0.57, 0.65],
	"intake": [0.0, 0.62, 0.25, 0.40],
	"tails": [0.42, 0.90, 0.66, 0.80], "tail_kind": "bar",   # bar, round (two pairs), wide (one strip right across)
	"wing": "none",        # none, lip, low, tall, twin (tall with an extra blade)
	"vents": false,        # slots in the bonnet
	"spokes": 5, "rim": Color(0.72, 0.75, 0.80),
	"two_tone": 0.0,       # below this height the second colour starts; 0 for one colour
}

const SHAPES: Dictionary = {
	&"ae86": {
		"length": 4.205, "width": 1.625, "height": 1.335, "wheelbase": 2.40, "overhang": 0.80,
		"nose": 0.70, "cowl": Vector2(1.40, 0.89), "roof_front": 2.02, "roof_rear": 2.88, "glass_end": Vector2(3.92, 0.93), "tail": 0.91,
		"flare": 0.022, "tuck": 0.86, "bow": 0.08, "doors": Vector2(1.46, 2.66), "round": 0.12, "popup": true,
		"lamps": [0.50, 0.92, 0.52, 0.60], "grille": [0.0, 0.46, 0.53, 0.59], "intake": [0.0, 0.70, 0.24, 0.34],
		"tails": [0.40, 0.93, 0.67, 0.81], "wing": "lip", "spokes": 8, "rim": Color(0.10, 0.10, 0.11), "two_tone": 0.56,
	},
	&"r32": {
		"length": 4.545, "width": 1.755, "height": 1.340, "wheelbase": 2.615, "overhang": 0.90,
		"nose": 0.70, "cowl": Vector2(1.60, 0.93), "roof_front": 2.22, "roof_rear": 3.05, "glass_end": Vector2(3.78, 0.98), "tail": 0.96,
		"flare": 0.052, "tuck": 0.84, "bow": 0.12, "doors": Vector2(1.66, 2.86), "round": 0.35,
		"lamps": [0.46, 0.94, 0.56, 0.67], "grille": [0.0, 0.42, 0.57, 0.66], "intake": [0.0, 0.66, 0.22, 0.44],
		"tails": [0.44, 0.90, 0.70, 0.86], "tail_kind": "round", "wing": "low", "spokes": 5,
	},
	&"ek9": {
		"length": 4.18, "width": 1.695, "height": 1.36, "wheelbase": 2.62, "overhang": 0.80,
		"nose": 0.70, "cowl": Vector2(1.22, 0.91), "roof_front": 1.92, "roof_rear": 3.30, "glass_end": Vector2(3.98, 0.97), "tail": 0.95,
		"flare": 0.024, "tuck": 0.80, "bow": 0.18, "doors": Vector2(1.36, 2.62), "round": 0.6,
		"lamps": [0.44, 0.96, 0.57, 0.70], "lamp_slant": 0.03, "grille": [0.0, 0.40, 0.61, 0.66], "intake": [0.0, 0.62, 0.24, 0.40],
		"tails": [0.66, 0.97, 0.66, 0.90], "wing": "lip", "spokes": 7, "rim": Color(0.92, 0.92, 0.90),
	},
	&"sw20": {
		"length": 4.17, "width": 1.695, "height": 1.24, "wheelbase": 2.40, "overhang": 0.92,
		"nose": 0.60, "cowl": Vector2(1.34, 0.86), "roof_front": 1.96, "roof_rear": 2.50, "glass_end": Vector2(3.16, 0.92), "tail": 0.90,
		"flare": 0.036, "tuck": 0.74, "bow": 0.22, "doors": Vector2(1.42, 2.52), "round": 0.85, "popup": true,
		"lamps": [0.52, 0.84, 0.46, 0.52], "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.58, 0.24, 0.36],
		"tails": [0.42, 0.92, 0.66, 0.80], "tail_kind": "round", "wing": "low", "spokes": 5,
	},
	&"fc3s": {
		"length": 4.31, "width": 1.69, "height": 1.27, "wheelbase": 2.43, "overhang": 0.90,
		"nose": 0.62, "cowl": Vector2(1.58, 0.88), "roof_front": 2.18, "roof_rear": 2.90, "glass_end": Vector2(4.02, 0.92), "tail": 0.89,
		"flare": 0.042, "tuck": 0.80, "bow": 0.15, "doors": Vector2(1.62, 2.74), "round": 0.4, "popup": true,
		"lamps": [0.50, 0.90, 0.47, 0.54], "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.62, 0.22, 0.38],
		"tails": [0.38, 0.93, 0.64, 0.79], "wing": "low", "spokes": 5, "vents": true,
	},
	&"fd3s": {
		"length": 4.285, "width": 1.76, "height": 1.23, "wheelbase": 2.425, "overhang": 0.92,
		"nose": 0.56, "cowl": Vector2(1.60, 0.83), "roof_front": 2.22, "roof_rear": 2.78, "glass_end": Vector2(3.70, 0.89), "tail": 0.87,
		"flare": 0.055, "tuck": 0.70, "bow": 0.26, "doors": Vector2(1.66, 2.70), "round": 1.0, "popup": true,
		"lamps": [0.50, 0.80, 0.42, 0.48], "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.50, 0.23, 0.38],
		"tails": [0.0, 0.88, 0.63, 0.74], "tail_kind": "wide", "wing": "tall", "spokes": 5, "vents": true,
	},
	&"evo3": {
		"length": 4.31, "width": 1.695, "height": 1.42, "wheelbase": 2.51, "overhang": 0.86,
		"nose": 0.73, "cowl": Vector2(1.36, 0.96), "roof_front": 2.00, "roof_rear": 2.98, "glass_end": Vector2(3.60, 1.02), "tail": 1.00,
		"flare": 0.034, "tuck": 0.82, "bow": 0.13, "doors": Vector2(1.44, 2.28), "rear_door": 3.02, "round": 0.45,
		"lamps": [0.48, 0.96, 0.60, 0.72], "grille": [0.0, 0.44, 0.61, 0.70], "intake": [0.0, 0.74, 0.22, 0.48],
		"tails": [0.52, 0.95, 0.72, 0.88], "wing": "tall", "spokes": 6, "rim": Color(0.92, 0.92, 0.90), "vents": true,
	},
	&"evo4": {
		"length": 4.33, "width": 1.69, "height": 1.415, "wheelbase": 2.51, "overhang": 0.88,
		"nose": 0.73, "cowl": Vector2(1.40, 0.97), "roof_front": 2.04, "roof_rear": 3.00, "glass_end": Vector2(3.62, 1.04), "tail": 1.02,
		"flare": 0.044, "tuck": 0.80, "bow": 0.12, "doors": Vector2(1.48, 2.32), "rear_door": 3.06, "round": 0.35,
		"lamps": [0.46, 0.97, 0.60, 0.73], "lamp_slant": 0.05, "grille": [0.0, 0.40, 0.60, 0.69], "intake": [0.0, 0.80, 0.21, 0.50],
		"tails": [0.56, 0.96, 0.70, 0.94], "wing": "twin", "spokes": 5, "rim": Color(0.92, 0.92, 0.90), "vents": true,
	},
	&"na6": {
		"length": 3.97, "width": 1.675, "height": 1.235, "wheelbase": 2.265, "overhang": 0.80,
		"nose": 0.58, "cowl": Vector2(1.38, 0.86), "roof_front": 1.94, "roof_rear": 2.36, "glass_end": Vector2(2.86, 0.92), "tail": 0.88,
		"flare": 0.034, "tuck": 0.76, "bow": 0.24, "doors": Vector2(1.44, 2.40), "round": 0.95, "popup": true,
		"lamps": [0.48, 0.86, 0.45, 0.51], "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.46, 0.24, 0.40],
		"tails": [0.54, 0.92, 0.62, 0.78], "tail_kind": "round", "wing": "none", "spokes": 7, "rim": Color(0.86, 0.80, 0.62),
	},
	&"s15": {
		"length": 4.445, "width": 1.695, "height": 1.285, "wheelbase": 2.525, "overhang": 0.92,
		"nose": 0.64, "cowl": Vector2(1.56, 0.89), "roof_front": 2.16, "roof_rear": 2.96, "glass_end": Vector2(3.76, 0.95), "tail": 0.94,
		"flare": 0.044, "tuck": 0.78, "bow": 0.20, "doors": Vector2(1.60, 2.78), "round": 0.62,
		"lamps": [0.42, 0.97, 0.53, 0.65], "lamp_slant": 0.06, "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.70, 0.21, 0.43],
		"tails": [0.50, 0.96, 0.66, 0.83], "wing": "tall", "spokes": 5, "rim": Color(0.92, 0.92, 0.90), "vents": true,
	},
	&"gc8": {
		"length": 4.34, "width": 1.69, "height": 1.405, "wheelbase": 2.52, "overhang": 0.88,
		"nose": 0.70, "cowl": Vector2(1.38, 0.94), "roof_front": 2.02, "roof_rear": 3.00, "glass_end": Vector2(3.64, 1.00), "tail": 0.98,
		"flare": 0.040, "tuck": 0.80, "bow": 0.16, "doors": Vector2(1.46, 2.30), "rear_door": 3.04, "round": 0.55,
		"lamps": [0.46, 0.95, 0.56, 0.69], "lamp_slant": 0.02, "grille": [0.0, 0.40, 0.58, 0.67], "intake": [0.0, 0.84, 0.21, 0.42],
		"tails": [0.50, 0.95, 0.68, 0.86], "wing": "tall", "spokes": 6, "rim": Color(0.80, 0.62, 0.20), "vents": true,
	},
	&"dc2": {
		"length": 4.395, "width": 1.695, "height": 1.32, "wheelbase": 2.57, "overhang": 0.88,
		"nose": 0.63, "cowl": Vector2(1.36, 0.88), "roof_front": 2.02, "roof_rear": 2.94, "glass_end": Vector2(3.96, 0.95), "tail": 0.93,
		"flare": 0.028, "tuck": 0.78, "bow": 0.22, "doors": Vector2(1.46, 2.68), "round": 0.7,
		"lamps": [0.44, 0.90, 0.50, 0.60], "grille": [0.0, 0.0, 0.0, 0.0], "intake": [0.0, 0.60, 0.23, 0.40],
		"tails": [0.42, 0.95, 0.66, 0.79], "wing": "low", "spokes": 5, "rim": Color(0.92, 0.92, 0.90),
	},
}


static func of(silhouette: StringName) -> Dictionary:
	var shape := DEFAULT.duplicate()
	shape.merge(SHAPES.get(silhouette, {}), true)
	return shape
