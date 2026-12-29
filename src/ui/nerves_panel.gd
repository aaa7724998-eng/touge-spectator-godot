class_name NervesPanel
extends Control

## Two of them on one road: who is in front, how far apart, and how tense each is. Above half they drive with nothing in hand; at the end it is too much.

var cars: Array[TougeVehicle] = []


func _draw() -> void:
	if cars.size() < 2 or cars[0].nerves == null or cars[1].nerves == null:
		return
	var font := TougeUIStyle.FONT_BOLD
	draw_rect(Rect2(Vector2.ZERO, size), Color(TougeUIStyle.INK, 0.72))
	var order: Array[TougeVehicle] = [cars[0], cars[1]]
	if cars[1].track_progress_m > cars[0].track_progress_m:
		order.reverse()
	for i in range(2):
		var y := 18.0 + i * 58.0
		var nerves := order[i].nerves
		draw_string(font, Vector2(24.0, y + 33.0), LocaleManager.tr_key(order[i].driver_profile.name_key), HORIZONTAL_ALIGNMENT_LEFT, 250.0, 32, TougeUIStyle.PAPER)
		var bar := Rect2(280.0, y + 6.0, size.x - 280.0 - 250.0, 32.0)
		draw_rect(bar, Color(1.0, 1.0, 1.0, 0.13))
		var color := TougeUIStyle.ACCENT_GREEN if nerves.level < 0.5 else (TougeUIStyle.YELLOW if nerves.level < 0.8 else TougeUIStyle.RED)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * nerves.level, bar.size.y)), color)
		draw_line(bar.position + Vector2(bar.size.x * 0.5, -4.0), bar.position + Vector2(bar.size.x * 0.5, bar.size.y + 4.0), TougeUIStyle.PAPER, 2.0)
		var key := "TEST_DRIVE_CALM" if nerves.level < 0.2 else ("TEST_DRIVE_TENSE" if nerves.level < 0.8 else "TEST_DRIVE_BREAKING")
		if nerves.fight != null and nerves.fight.get_words(order[1 - i].nerves) != "":
			key = nerves.fight.get_words(order[1 - i].nerves)
		if order[i].note_driver.is_on_their_own:
			key = "TEST_DRIVE_SAVES"
		draw_string(font, Vector2(size.x - 235.0, y + 33.0), LocaleManager.tr_key(key), HORIZONTAL_ALIGNMENT_LEFT, 225.0, 30, color if nerves.level >= 0.5 else TougeUIStyle.TEXT_SECONDARY)
	var gap := order[1].nerves.ahead_s
	if is_finite(gap):
		draw_string(font, Vector2(24.0, 160.0), LocaleManager.tr_key("TEST_DRIVE_GAP_FMT") % gap, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, TougeUIStyle.YELLOW)
