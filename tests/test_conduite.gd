extends RefCounted
## Conduite de l'édition PC : relief, pneus, antiblocage, boîtes, tour complet sur le circuit vallonné, bruits de roulage.
const DT := 1.0 / 240.0
var maker = load("res://tests/test_souple.gd").new()

func car(id: String, w: RefCounted, p: Vector2, yaw: float, v: float) -> SoftCar:
	var s := Relief.seat(p, yaw)
	return maker.make(id, Transform3D(s, Scenery.on(p)), s * Vector3(-v, 0, 0), w)

func stop(id: String, helped: bool, mu := 1.0) -> Dictionary:
	var c := car(id, null, Vector2.ZERO, 0.0, 0.0)
	c.gear = 1
	c.throttle = 1.0
	var i := 0
	while c.kmh() < 90.0 and i < 9000: c.step(DT); i += 1
	c.throttle = 0.0
	c.surface = mu
	c.brake = 1.0
	c.abs_on = helped
	var d0 := c.dist
	var v0 := c.kmh()
	var pulses := 0
	var locked := false
	var hot: float = c.brake_t[0]
	while c.vx > 0.5 and i < 12000:
		c.step(DT); i += 1
		if c.abs_live: pulses += 1
		if c.vx > 6.0 and absf(c._w[0]) < 0.5: locked = true
	return {"d": (c.dist - d0) * pow(100.0 / v0, 2.0), "abs": pulses, "lock": locked, "heat": c.brake_t[0] - hot}

func run(t) -> void:
	if not SoftCar.available(): print("bibliothèque absente : essais sautés"); return
	var k := 0
	for id in ["p5008", "cita", "gt"]:
		k += 1
		if t.mine(k): lap(t, id)
	if not t.mine(0): return
	# le relief lu par GDScript et par la bibliothèque est le même
	Relief.on = true
	var w := SoftCar.new_world()
	w.relief(Relief.grid(), Relief.NX, Relief.X0, Relief.Z0, Relief.STEP)
	t.ok(Relief.grid().size() == Relief.NX * Relief.NZ, "grille de relief présente")
	var tr := Track.new()
	var bad := 0.0
	var lo := 9e9
	var hi := -9e9
	for p in tr.pts:
		bad = maxf(bad, absf(w.hauteur(-p.x, p.y) - Relief.h(p)))
		bad = maxf(bad, (w.pente(-p.x, p.y) as Vector3).distance_to(Relief.normal(p)) * 0.2)
		lo = minf(lo, Relief.h(p)); hi = maxf(hi, Relief.h(p))
	t.ok(bad < 0.01, "hauteurs identiques des deux côtés (%.4f)" % bad)
	t.ok(hi - lo > 10.0, "dénivelé de %.1f m" % (hi - lo))
	Relief.on = false
	# freinage : distances d'essais routiers, antiblocage qui pulse, roues bloquées sans lui
	for q in [["p5008", true], ["cmax2", true], ["cita", false], ["gt", true]]:
		var s := stop(q[0], q[1])
		t.ok(s.d > 34.0 and s.d < 54.0, "%s : 100 à 0 km/h en %.1f m" % [q[0], s.d])
		if q[1]: t.ok(s.heat > 25.0 and s.heat < 400.0, "%s : disques avant chauffés de %d °C" % [q[0], s.heat])
		t.ok(s.abs > 200 and not s.lock if q[1] else s.lock, "%s : %s" % [q[0], "l'antiblocage travaille (%.1f s)" % (s.abs * DT) if q[1] else "roues bloquées sans antiblocage"])
	var dry := stop("p5008", true)
	var wet := stop("p5008", true, 0.70)
	t.ok(wet.d > dry.d * 1.2, "freinage allongé sous la pluie : %.1f m" % wet.d)
	# les boîtes automatiques rampent au ralenti, la boîte manuelle non
	for q in [["p5008", 3.0, 12.0], ["cmax2", 3.0, 12.0], ["cita", -0.5, 0.5]]:
		var c := car(q[0], null, Vector2.ZERO, 0.0, 0.0)
		c.gear = 1
		for i in 1400: c.step(DT)
		t.ok(c.kmh() >= q[1] and c.kmh() <= q[2] and c.eng.running, "%s au ralenti en première : %.1f km/h" % [q[0], c.kmh()])
	# la gomme chauffe en glissant ; la charge transférée réduit l'adhérence totale
	var g := car("gt", null, Vector2.ZERO, 0.0, 0.0)
	g.gear = 1; g.traction = false; g.stability = false; g.steer = 1.0; g.throttle = 1.0
	var t0: float = g.wheels[2].temp
	for i in 1500: g.step(DT)
	t.ok(maxf(g.wheels[2].temp, g.wheels[3].temp) > t0 + 8.0, "pneus arrière : %d puis %d °C" % [t0, maxf(g.wheels[2].temp, g.wheels[3].temp)])
	# braquer à fond ne couche pas une voiture, quelle que soit la gomme
	for q in [["pickup", "slick"], ["p5008", "drag"], ["compacte", "drag"], ["p208", "slick"], ["gt", "drag"]]:
		for v in [70.0, 110.0]:
			var r := maker.make(q[0], Transform3D(), Vector3(-v / 3.6, 0, 0), null, q[1]) as SoftCar
			var top := 0.0
			for i in 720:
				r.steer = move_toward(r.steer, 1.0 if i % 400 < 200 or v < 80.0 else -1.0, 0.03)
				r.throttle = 0.6
				r.step(DT)
				top = maxf(top, rad_to_deg(acos(clampf((r.world.repere(r.id) as Transform3D).basis.y.y, -1.0, 1.0))))
			t.ok(top < 12.0, "%s en %s à %d km/h : penche de %.0f° au plus" % [q[0], q[1], v, top])
	# bruits de roulage
	var a := RoadAudio.new()
	var c := car("cita", null, Vector2.ZERO, 0.0, 0.0)
	c.brake = 1.0
	for i in 300: c.step(DT)
	a.update(c, 0.0, false, 0.016)
	var quiet: float = a.levels.roll
	c.brake = 0.0; c.throttle = 1.0; c.gear = 1; c.auto_shift = true
	for i in 3000: c.step(DT)
	a.update(c, 0.0, false, 0.016)
	t.ok(a.levels.roll > quiet + 0.05 and a.levels.wind > 0.01, "roulement et vent montent avec la vitesse")
	t.ok(a.levels.sq_f < 0.06, "pas de crissement en ligne droite (%.2f)" % a.levels.sq_f)
	c.throttle = 0.0; c.brake = 1.0; c.abs_on = false
	for i in 120: c.step(DT)
	a.update(c, 0.0, false, 0.016)
	t.ok(a.levels.sq_f > 0.1, "roues bloquées : ça crisse (%.2f)" % a.levels.sq_f)
	a.free()

func lap(t, id: String) -> void:
	Relief.on = true
	var w := SoftCar.new_world()
	w.asperites(1.0)
	w.relief(Relief.grid(), Relief.NX, Relief.X0, Relief.Z0, Relief.STEP)
	var tr := Track.new()
	var c := car(id, w, tr.pts[0], tr.dirs[0].angle(), 0.0)
	c.gear = 1
	c.traction = true; c.stability = true
	c.under = func(p: Vector2) -> Array:
		var o := absf(tr.offset(p))
		return [1.0, 1.0, 0.0, 0.0] if o < Track.HALF + 1.2 else [0.54, 5.5, 0.10, 0.0]
	var tm := 0.0
	var off := 0.0
	var gap := 0.0
	var st := 0.0
	var work := 0.0
	var n := tr.pts.size()
	while tr.lap < 1 and tm < 200.0:
		var vt := 70.0
		for k in 45: vt = minf(vt, sqrt(9.81 * 0.55 / maxf(absf(tr.curvature(tr.idx + k)), 0.0005) + 2.0 * 4.5 * k * Track.STEP))
		var look := tr.pts[(tr.idx + 2 + int(c.vx * 0.18)) % n] - c.pos
		var a := wrapf(look.angle() - c.yaw, -PI, PI)
		c.steer = 1.0
		st = clampf(2.0 * c.build.car().wb * sin(a) / look.length() / c.wheel_angle(), -1.0, 1.0)
		c.throttle = clampf((vt - c.vx) * 0.4, 0.0, 1.0)
		c.brake = clampf((c.vx - vt - 0.5) * 0.35, 0.0, 1.0)
		c.steer = st
		for i in 4: c.step(DT)
		tr.update(c.pos, DT * 4.0)
		tm += DT * 4.0
		off = maxf(off, absf(tr.offset(c.pos)))
		gap = maxf(gap, absf(c.y - Relief.h(c.pos)))
		work = maxf(work, absf(float(c.wheels[0].comp)))
		if not is_finite(c.pos.x) or c.flipped: break
	Relief.on = false
	t.ok(tr.lap == 1 and not c.flipped, "%s : tour bouclé en %.1f s" % [id, tm])
	t.ok(off < Track.HALF + 1.0, "%s : reste en piste (%.1f m)" % [id, off])
	t.ok(gap < 0.35, "%s : suit le relief (%.2f m)" % [id, gap])
	t.ok(work > 0.015, "%s : la suspension travaille (%.0f mm)" % [id, work * 1000.0])
	t.ok(c.world.etat(c.id).plastique < 0.5, "%s : aucune déformation (%.2f)" % [id, c.world.etat(c.id).plastique])
