class_name ShowScene
extends RefCounted

## A sample to look at: the five lower hairpins of Akina, Nakazato in front, Fujiwara behind. Written by hand from the first metre to the last.
## Right 4978-5018, left 5076-5120, right 5204-5242, left 5314-5358.

const BEGINS_M: float = 4800.0


static func play(front: TougeVehicle, behind: TougeVehicle) -> ShowDuel:
	var pair: Array[ShowDriver] = []
	for car: TougeVehicle in [front, behind]:
		var skill := RaceStage.get_skill(&"akina", RaceRule.Direction.DOWNHILL)
		var numbers := load("res://resources/cars/%s.tres" % car.vehicle_spec.vehicle_id) as CarNumbers
		var driver := ShowDriver.new(car.driver_profile, numbers, skill, car.track_query, RandomNumberGenerator.new())
		driver.prepare(30.0 if car == behind else 11.0)
		pair.append(driver)
	var duel := make(pair[0], pair[1])
	for i in range(2):
		var car: TougeVehicle = [front, behind][i]
		car.racer = pair[i]
		car._take_wheel(pair[i])
		car.duel = duel
	duel.start_at(1.0)
	for car: TougeVehicle in [front, behind]:
		car.place_on_track(car.racer.at_m, car.racer.lat_m)
		car.global_transform = car._get_real_place()
		car.reset_physics_interpolation()
	return duel


## The pictures that go with it. Inside of a right bend is + (right of the middle)
static func film(duel: ShowDuel, front: TougeVehicle, behind: TougeVehicle, camera: Camera3D) -> ShowCamera:
	var eye := ShowCamera.new()
	eye.camera = camera
	eye.cars = [front, behind]
	eye.query = front.track_query
	eye.duel = duel
	eye.shots = [
		[0.0, ShowCamera.Shot.BEHIND],
		[4976.0, ShowCamera.Shot.ABOVE],
		[5030.0, ShowCamera.Shot.BEHIND],
		[5196.0, ShowCamera.Shot.AHEAD],
		[5252.0, ShowCamera.Shot.ABOVE],
		[5304.0, ShowCamera.Shot.AHEAD],
		[5372.0, ShowCamera.Shot.BEHIND],
	]
	return eye


static func make(front: ShowDriver, behind: ShowDriver) -> ShowDuel:
	var duel := ShowDuel.new(front, behind, BEGINS_M)
	duel.cues = [{
		"behind": [[0.0, 0.0]],
		"own": [[5034.0, 1.0], [5066.0, 0.0], [5122.0, 0.0], [5150.0, 0.0], [5400.0, 0.0], [5450.0, 1.0]],
		"right": [[5130.0, 0.0], [5186.0, 1.0], [5400.0, 1.0], [5450.0, 0.0]],
		"calm": [[0.0, 0.0]],
	}, {
		"behind": [[4860.0, 0.62], [4990.0, 0.50], [5125.0, 0.50], [5205.0, 0.24], [5228.0, 0.20], [5285.0, 0.0], [5310.0, 0.0], [5395.0, -0.40], [5480.0, -0.60]],
		"own": [[5018.0, 1.0], [5044.0, 0.0], [5052.0, 0.0], [5078.0, 1.0], [5122.0, 1.0], [5160.0, 0.0], [5385.0, 0.0], [5440.0, 1.0]],
		"right": [[5052.0, 0.0], [5053.0, 0.0]],
		"calm": [[5180.0, 0.0], [5206.0, 0.25], [5335.0, 0.25], [5380.0, 0.0]],
	}]
	duel.told = [[5034.0, 1, "attacks", -1, true], [5052.0, 0, "shuts the door", -1, true], [5078.0, 1, "", 0, false], [5125.0, 0, "", 0, false], [5150.0, 1, "attacks", -1, false], [5290.0, 1, "attacks", -1, true], [5430.0, 1, "", 0, false]]
	return duel
