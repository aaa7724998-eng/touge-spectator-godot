class_name SoundWord
extends Control

## The noises of a comic, drawn across the picture for a moment. Letters grow along the word and lean with it.
## They are part of the drawing, so they are not translated.

const WORDS: Dictionary = {
	&"wall_hit": "ガシャッ", &"understeer": "ギャギャギャ", &"mistake": "ギャギャッ", &"cracked": "ズルッ",
	&"drift_block": "ギャアアア", &"handbrake_turn": "ズザザザ", &"all_out": "ゴオオオオ", &"final_gamble": "ゴオオオッ",
	&"commit": "ゴゴゴゴ", &"outside_pass": "ズバアアッ", &"inside_pass": "ズバッ", &"switchback": "ギュンッ",
	&"overtake": "ズバアアッ", &"start": "ヴォオオン", &"last_spurt": "ドドドドドド", &"drain": "ガコンッ",
}
const LASTS_S: float = 1.15

var _word: String = ""
var _ink: Color = TougeUIStyle.PAPER
var _age_s: float = 0.0
var _left: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func shout(id: StringName, ink: Color, left: bool) -> void:
	if not WORDS.has(id):
		return
	_word = WORDS[id]
	_ink = ink
	_left = left
	_age_s = 0.0
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_age_s += minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	if _age_s >= LASTS_S:
		visible = false
	queue_redraw()


func _draw() -> void:
	var font := TougeUIStyle.get_title_font()
	var pop := minf(_age_s / 0.10, 1.0)
	var fade := clampf((LASTS_S - _age_s) / 0.30, 0.0, 1.0)
	var n := _word.length()
	var full := size.x * 0.88
	var share := full / (n * 1.12)
	var x := size.x * 0.06
	for i in range(n):
		var t := float(i) / maxf(n - 1, 1)
		var big := share * lerpf(0.82, 1.38, t if _left else 1.0 - t) * lerpf(1.6, 1.0, pop)
		var letter := _word[i]
		var y := size.y * (0.62 - (t - 0.5) * 0.34 * (1.0 if _left else -1.0)) + sin(i * 2.4 + floorf(_age_s * 14.0)) * 7.0
		var place := Transform2D(-0.13 + sin(i * 1.7) * 0.05, Vector2(x, y))
		place.x += Vector2(0.0, -0.05)
		draw_set_transform_matrix(place)
		draw_string_outline(font, Vector2.ZERO, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, int(big), int(big * 0.24), Color(TougeUIStyle.INK, fade))
		draw_string(font, Vector2.ZERO, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, int(big), Color(_ink, fade))
		x += big * 0.90
	draw_set_transform_matrix(Transform2D.IDENTITY)
