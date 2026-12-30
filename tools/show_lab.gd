## The staged fight (ShowScene) as text: do the two ever touch, does one leave the road?
extends Node
func _ready() -> void:
	var stage := RaceStage.new()
	add_child(stage)
	stage.track_query.set_direction(RaceRule.Direction.DOWNHILL)
	var p: Array[ShowDriver] = []
	for n in [["nakazato_r32","r32_awd",11.0],["fujiwara_ae86","ae86_fr",30.0]]:
		var who: DriverProfile = null
		for d in WorldSim.drivers:
			if String(d.default_vehicle_id) == n[1]: who = d
		var d2 := ShowDriver.new(who, load("res://resources/cars/%s.tres" % n[1]), RaceStage.get_skill(&"akina", RaceRule.Direction.DOWNHILL), stage.track_query, RandomNumberGenerator.new())
		d2.prepare(n[2]); p.append(d2)
	var duel := ShowScene.make(p[0], p[1]); duel.start_at(1.0)
	var k := 0
	var turned: Array = [[], []]
	var worst := [0.0, 0.0]
	var closest := INF
	while duel.pace_m() < 5560.0:
		duel.closest_m = INF
		duel.step(1.0/120.0); k += 1
		var a := p[0]; var b := p[1]
		closest = minf(closest, duel.closest_m)
		for c in range(2):
			(turned[c] as Array).append(p[c].car.z[RealCar.HEADING])
			var h: Array = turned[c]
			if h.size() > 30:                    # how fast the turning itself changes: wagging would show here
				worst[c] = maxf(worst[c], absf(float(h[-1]) - 2.0 * float(h[-13]) + float(h[-25])) * 100.0)
		var edge := INF
		for c in p:
			var ang := c.direction_rad
			edge = minf(edge, c.road.width_at(c.at_m)/2.0 - absf(c.lat_m) - c.car.half_width*cos(ang) - 2.05*absf(sin(ang)))
		if k % 24 == 0:
			print("%5.0f t%5.1f | N %5.1f km/h lat %5.2f %5.1f deg | T %5.1f lat %5.2f slip %5.1f steer %5.1f gear %d rpm %d | ds %5.1f room %.2f edge %.2f roll %.1f nod %.1f" % [duel.pace_m(), k/120.0, a._speed*3.6, a.lat_m, rad_to_deg(a.car.get_angle()), b._speed*3.6, b.lat_m, rad_to_deg(b.car.get_angle()), rad_to_deg(b.car.z[RealCar.STEER]), int(b.car.z[RealCar.GEAR])+1, b.car.rpm, b.at_m-a.at_m, duel.closest_m, edge, rad_to_deg(b.car.z[RealCar.LEAN]), rad_to_deg(b.car.z[RealCar.NOSE])])
	print("SHOW closest %.2f m, turning changes at most %.1f and %.1f rad/s2" % [closest, worst[0], worst[1]])
	get_tree().quit()
