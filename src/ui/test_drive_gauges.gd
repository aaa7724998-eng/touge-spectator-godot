class_name TestDriveGauges
extends Control

## Drawn: the front wheels as they are turned, gas and brake, and how hard each of the four tires works (full = all static friction).
## On a car that wears: the grey part a tire has lost, and beside it the brake disc, from grey to glowing.

const FULL_RUB: float = 1.0
const ENDS_AT_RUB: float = 2.0
const WORN_SHOWN: float = 4.0             # a tire that has lost a tenth of its grip looks four tenths gone: nobody would see a tenth
const GLOWS_AT_C: float = 650.0

var car: TougeVehicle = null


func _draw() -> void:
	if car == null or car.wheel_rub.size() < 4:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(TougeUIStyle.INK, 0.72))
	var font := TougeUIStyle.FONT_BOLD
	# hands and feet
	var left := 28.0
	var wide := size.x * 0.52
	var rows := [["TEST_DRIVE_STEER", car.steer_input * deg_to_rad(TougeVehicle.MAX_STEER_DEG) / RealCar.FULL_LOCK, TougeUIStyle.PAPER], ["TEST_DRIVE_GAS", car.throttle_input, TougeUIStyle.ACCENT_GREEN], ["TEST_DRIVE_BRAKE", car.brake_input, TougeUIStyle.RED]]
	for i in range(rows.size()):
		var y := 30.0 + i * 62.0
		draw_string(font, Vector2(left, y + 34.0), LocaleManager.tr_key(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 130.0, 30, TougeUIStyle.TEXT_SECONDARY)
		var bar := Rect2(left + 130.0, y + 8.0, wide - 160.0, 30.0)
		draw_rect(bar, Color(1.0, 1.0, 1.0, 0.13))
		var share: float = rows[i][1]
		if i == 0:
			var middle := bar.get_center().x
			var end := middle + clampf(share, -1.0, 1.0) * bar.size.x * 0.5
			draw_rect(Rect2(minf(middle, end), bar.position.y, absf(end - middle), bar.size.y), rows[i][2])
			draw_line(Vector2(middle, bar.position.y - 5.0), Vector2(middle, bar.end.y + 5.0), TougeUIStyle.PAPER, 3.0)
		else:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(share, 0.0, 1.0), bar.size.y)), rows[i][2])
	# the four tires, seen from above
	var x := size.x * 0.60
	draw_string(font, Vector2(x + 150.0, 62.0), LocaleManager.tr_key("TEST_DRIVE_TIRES"), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, TougeUIStyle.TEXT_SECONDARY)
	var real := car.note_driver.car if car.note_driver != null and car.note_driver.car.wears() else null
	for i in range(4):
		var rub := car.wheel_rub[i]
		var place := Rect2(x + (92.0 if i % 2 == 1 else 0.0), 22.0 + (104.0 if i >= 2 else 0.0), 44.0, 84.0)
		draw_rect(place, Color(1.0, 1.0, 1.0, 0.13))
		var tall := place.size.y * clampf(rub / ENDS_AT_RUB, 0.0, 1.0)
		var ink := TougeUIStyle.RED if rub > 1.25 * FULL_RUB else (TougeUIStyle.YELLOW if rub > 0.85 * FULL_RUB else TougeUIStyle.ACCENT_CYAN)
		draw_rect(Rect2(place.position.x, place.end.y - tall, place.size.x, tall), ink)
		draw_line(Vector2(place.position.x - 5.0, place.get_center().y), Vector2(place.end.x + 5.0, place.get_center().y), TougeUIStyle.PAPER, 2.0)
		if real != null:
			var gone := place.size.y * clampf((1.0 - real.tire_left(i)) * WORN_SHOWN, 0.0, 1.0)
			draw_rect(Rect2(place.position, Vector2(place.size.x, gone)), Color(TougeUIStyle.INK, 0.92))
			draw_rect(Rect2(place.position, Vector2(place.size.x, gone)), Color(1.0, 1.0, 1.0, 0.35), false, 1.5)
			var hot := clampf((real.z[RealCar.DISC + i] - 150.0) / (GLOWS_AT_C - 150.0), 0.0, 1.0)
			var disc := Vector2(place.end.x + 18.0 if i % 2 == 0 else place.position.x - 18.0, place.get_center().y)
			draw_circle(disc, 11.0, Color(0.45, 0.45, 0.5).lerp(TougeUIStyle.RED, minf(hot * 2.0, 1.0)).lerp(TougeUIStyle.YELLOW, maxf(hot * 2.0 - 1.0, 0.0)))
	if real == null:
		draw_string(font, Vector2(x + 150.0, 110.0), LocaleManager.tr_key("TEST_DRIVE_TIRES_HELP"), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 170.0, 24, TougeUIStyle.TEXT_MUTED)
		return
	var front := (real.tire_left(0) + real.tire_left(1)) * 50.0
	var rear := (real.tire_left(2) + real.tire_left(3)) * 50.0
	var lines: Array[String] = [LocaleManager.tr_key("TEST_DRIVE_LEFT_FMT") % [roundi(front), roundi(rear)], LocaleManager.tr_key("TEST_DRIVE_DISC_FMT") % roundi((real.z[RealCar.DISC] + real.z[RealCar.DISC + 1]) / 2.0), LocaleManager.tr_key("TEST_DRIVE_BITE_FMT") % roundi(real.get_left().y * 100.0)]
	for i in range(3):
		draw_string(font, Vector2(x + 150.0, 104.0 + i * 38.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 156.0, 26, TougeUIStyle.PAPER)
