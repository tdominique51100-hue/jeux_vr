extends RefCounted
## 0 à 100 km/h attendu (secondes) pour les voitures d'origine, avec une tolérance large.
const REF := {"p5008": 11.1, "cmax2": 11.8, "cita": 7.8, "compacte": 7.4, "drift": 8.6, "roadster": 9.0, "berline": 7.8, "muscle": 6.6, "gt": 5.3,
	"rallye": 4.9, "break": 11.0, "arriere": 5.6, "supercar": 4.3, "pickup": 13.0, "electrique": 4.6, "deuche": -1.0,
	"p208": 9.9, "c4": 11.2, "c1": 13.7}

func run(t) -> void:
	var idx := -1
	for id in CarDB.C:
		idx += 1
		if not t.mine(idx): continue
		var b := Build.new()
		b.car_id = id
		b.engine_id = CarDB.C[id].engine
		var r := CarSim.drag_run(b)
		var c: CarSim = r.car
		print("  %-11s 0-100 %5.1f s  400 m %5.1f s à %3d km/h  (%d kg, %d %% avant)" % [id, r.t100, r.t400, r.v400, b.mass(), b.front_share() * 100])
		t.ok(r.broken == "", "%s d'origine ne casse pas : %s" % [id, r.broken])
		if REF[id] > 0: t.ok(r.t100 > REF[id] * 0.72 and r.t100 < REF[id] * 1.3, "%s 0-100 en %.1f, attendu %.1f" % [id, r.t100, REF[id]])
		else: t.ok(r.t100 < 0.0 or r.t100 > 20.0, id + " reste lente")
		t.ok(is_finite(c.pos.x) and is_finite(c.yaw), id + " fini")
		t.ok(b.fit().level == 0 and b.warnings().is_empty(), "%s d'origine sans avertissement %s" % [id, b.warnings()])
	# W16 en citadine : la boîte casse, tout reste fini
	var b := Build.new()
	b.engine_id = "w_16"
	var r := CarSim.drag_run(b)
	t.ok(r.broken != "", "W16 : la boîte d'origine casse")
	t.ok(b.fit().level == 3 and b.warnings().size() >= 4, "W16 en citadine : avertissements")
	t.ok(is_finite((r.car as CarSim).vx), "W16 fini")
	b.gearbox = "drag"; b.drive = "AWD"; b.tyres = "drag"; b.cooler = "course"; b.diet = "course"
	r = CarSim.drag_run(b)
	print("  W16 citadine : 0-100 %.1f s, 400 m %.1f s à %d" % [r.t100, r.t400, r.v400])
	t.ok(r.t400 > 5.0 and r.t400 < 10.5 and r.broken == "", "W16 préparée rapide : %.1f %s" % [r.t400, r.broken])
	# toutes les combinaisons moteur x quelques voitures restent finies
	for s in EngineDB.all():
		idx += 1
		if not t.mine(idx): continue
		for id in ["deuche", "pickup"]:
			b = Build.new()
			b.car_id = id; b.engine_id = s.id; b.gearbox = "sequentielle"
			r = CarSim.drag_run(b, 60.0, 6.0)
			var c: CarSim = r.car
			t.ok(is_finite(c.vx) and is_finite(c.yaw) and c.vx > 1.0 and absf(c.yaw) < 0.2, "%s dans %s : vx %.1f" % [s.id, id, c.vx])
	if t.shard != 0: return
	# virage stabilisé
	b = Build.new()
	b.car_id = "berline"; b.engine_id = "b_m50"
	var c := CarSim.new(b)
	c.ready_to_go(); c.vx = 20.0; c.wf = 20.0 / c.radius; c.wr = c.wf; c.gear = 3; c.steer = 0.25; c.throttle = 0.25
	for i in 240 * 4: c.step(CarSim.DT)
	t.ok(c.yaw_rate > 0.1 and absf(c.ay) < 11.0 and absf(c.vy) < 6.0, "virage stable : lacet %.2f, ay %.1f, vy %.1f" % [c.yaw_rate, c.ay, c.vy])
	c.throttle = 0.0; c.brake = 1.0; c.steer = 0.0
	for i in 240 * 5: c.step(CarSim.DT)
	t.ok(absf(c.vx) < 0.3, "s'arrête au frein %.2f" % c.vx)
	# pièces de châssis : chaque boîte roule, de meilleurs freins arrêtent plus court avec de la gomme
	for k in Build.GEARBOXES:
		b = Build.new()
		b.gearbox = k
		r = CarSim.drag_run(b)
		t.ok(r.t100 > 5.0 and r.t100 < 13.0 and r.broken == "", "boîte %s : 0-100 en %.1f" % [k, r.t100])
	var stop := []
	for k in ["origine", "carbone"]:
		b = Build.new()
		b.tyres = "drag"; b.brakes = k
		c = CarSim.new(b)
		c.ready_to_go(); c.vx = 40.0; c.wf = 40.0 / c.radius; c.wr = c.wf; c.gear = 5; c.brake = 1.0
		for i in 240 * 12:
			if c.vx < 0.5: break
			c.step(CarSim.DT)
		stop.append(c.dist)
	t.ok(stop[1] < stop[0] - 2.0, "freins : %.0f m puis %.0f m" % stop)
	# sauvegarde abîmée
	b = Build.from_dict({"car_id": 12, "engine_id": "zzz", "gearbox": "x", "tune": {"boost": "a"}})
	t.ok(b.car_id == "cita" and b.engine_id == "r_c1j" and b.gearbox == "origine" and b.tune.boost == 0.0, "montage abîmé toléré")
