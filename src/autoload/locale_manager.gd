extends Node

const DEFAULT_LOCALE: String = "zh_TW"


func _ready() -> void:
	TranslationServer.set_locale(DEFAULT_LOCALE)


func get_locale() -> String:
	return TranslationServer.get_locale()


func set_locale(locale: String) -> void:
	TranslationServer.set_locale(locale)


func tr_key(key: String) -> String:
	return TranslationServer.translate(StringName(key))


func format_speed(kmh: float) -> String:
	return "%3d %s" % [int(roundf(maxf(0.0, kmh))), tr_key("HUD_SPEED_UNIT")]


func format_gap_meters(gap_m: float) -> String:
	var sign_str := "+" if gap_m >= 0.0 else "-"
	return "%s%.1f %s" % [sign_str, absf(gap_m), tr_key("HUD_GAP_UNIT_M")]


func format_round(round_num: int, is_overtime: bool) -> String:
	if is_overtime:
		return "%s %d" % [tr_key("HUD_OVERTIME"), round_num]
	return tr_key("HUD_ROUND_NUM") % round_num
