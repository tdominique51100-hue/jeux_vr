extends "res://tests/test_ville.gd"
## Reims dans l'édition PC : structure souple sur les rues, contre les façades et les autres voitures.
func run(tt) -> void:
	t = tt
	if not SoftCar.available(): print("bibliothèque absente : essais sautés"); return
	await t.process_frame
	g = t.root.get_node("Game")
	g.save_locked = true
	g.data = g.defaults(); g.data.fullscreen = false; g.data.gfx = 0
	t.change_scene_to_file("res://ui/main.tscn")
	await t.process_frame; await t.process_frame
	await open()
	t.ok(d.pc != null and d.pc.soft, "structure souple en ville")
	if t.mine(0): judge("Opéra de Reims", await pilot("Opéra de Reims"), " (souple)")
	if t.mine(1): judge("Place Drouet-d’Erlon", await pilot("Place Drouet-d’Erlon"), " (souple)")
	if t.mine(3): await stay(d.town)
	if t.mine(2):
		d.restart()
		d.town.city.quiet = true
		var s: SoftCar = d.sim
		# trottoir monté au pas, puis façade à 50 km/h
		var q := Ville.plan(s.pos)
		var w: Array = d.town.city.walls(q, 30.0)
		w.sort_custom(func(a, b): return a[2] < b[2])
		var dir: Vector2 = (w[0][3] - q).normalized()
		d.pc.put(s.pos, Ville.plan(dir).angle(), 50.0 / 3.6)
		var hi := -9.0
		for i in 150:
			s.throttle = 0.3; s.brake = 0.0; s.steer = 0.0
			d.town.drive(DT); d.pc.collide(DT)
			hi = maxf(hi, s.y - Relief.h(s.pos))
			if i % 20 == 0: await t.process_frame
		t.ok(d.pc.worst > 7.0, "façade : variation de vitesse %.1f m/s" % d.pc.worst)
		t.ok(Ville.plan(s.pos).distance_to(q) < w[0][2] + 1.0, "la façade arrête la voiture à %.1f m sur %.1f" % [Ville.plan(s.pos).distance_to(q), w[0][2]])
		t.ok(Crash.total(s) > 0.02, "dégâts relevés")
		t.ok(hi < 1.0, "la voiture ne s'envole pas : %.2f m" % hi)
	if t.mine(3):
		d.restart()
		var c: Cite = d.town.city
		c.quiet = true
		var s: SoftCar = d.sim
		var o: Dictionary = c._make(0)
		o.merge({"e": -1, "v": 0.0, "vel": Vector2.ZERO, "stuck": 0.0}, true)
		c.cars.append(o)
		o.at = Ville.plan(s.pos + Vector2.from_angle(s.yaw) * 12.0); o.yaw = s.yaw
		var p0: Vector2 = o.at
		d.pc.put(s.pos, s.yaw, 40.0 / 3.6)
		for i in 200:
			s.throttle = 0.0; s.brake = 0.0; s.steer = 0.0
			d.town.drive(DT); d.pc.collide(DT)
			if o.get("hit", 0.0) > 0.0: c._slide(o, DT)
			if i % 20 == 0: await t.process_frame
		t.ok(o.at.distance_to(p0) > 0.5, "voiture poussée de %.1f m" % o.at.distance_to(p0))
		t.ok(d.pc.worst > 2.0 and d.pc.worst < 14.0, "choc entre voitures : %.1f m/s" % d.pc.worst)
