extends RefCounted
## Structure souple : tenue au repos, comparaison avec le châssis simple, chocs, trains, indépendance au nombre de cœurs.
const DT := 1.0 / 240.0

func make(id: String, tr: Transform3D, v: Vector3, w: RefCounted = null, tyres := "route", susp := "origine") -> SoftCar:
	var b := Build.new()
	b.tyres = tyres
	b.susp = susp
	b.car_id = id
	b.engine_id = CarDB.C[id].engine
	var cv := CarView.new()
	cv.setup(b)
	var c := SoftCar.new(b)
	c.attach(w if w else SoftCar.new_world(), SoftView.vertices(cv), SoftView.hubs(cv))
	c.panels = SoftView.new(cv, c.world, c.id, false).panels
	cv.free()
	c.ready_to_go()
	c.auto_shift = true
	c.place(tr, v)
	if v != Vector3.ZERO: c.gear = 0
	return c

func at(x: float, y := 0.0, b := Basis()) -> Transform3D: return Transform3D(b, Vector3(x, y, 0))
func go(c: SoftCar, s: float) -> void: for i in int(s / DT): c.step(DT)
func crush(c: SoftCar) -> PackedFloat32Array: return c.world.ecrasement(c.id)
func wall(c: SoftCar, z := 0.0, half := 5.0) -> void: c.world.boite(Transform3D(Basis(), Vector3(-3, 1.5, z)), Vector3(1, 1.5, half), 0.4)

func run(t) -> void:
	if not SoftCar.available():
		print("bibliothèque absente : essais sautés")
		return
	for id in CarDB.C:
		var c := make(id, at(0), Vector3.ZERO)
		c.brake = 1.0
		go(c, 1.0)
		var fz := 0.0
		for i in 4: fz += c.world.roue_etat(c.id, i).fz
		t.ok(absf(c.y) < 0.03 and absf(c.vx) < 0.05 and c.world.etat(c.id).plastique < 0.01, "%s posée : %.3f m" % [id, c.y])
		t.ok(absf(fz / (c.m * 9.81) - 1.0) < 0.05, "%s : les pneus portent le poids (%.2f)" % [id, fz / (c.m * 9.81)])
		c = make(id, at(4), Vector3(-56 / 3.6, 0, 0))
		wall(c)
		go(c, 0.6)
		var k := crush(c)
		t.ok(k[0] > 0.2 and k[0] < 0.85 and k[1] < 0.1, "%s à 56 km/h : %.2f m" % [id, k[0]])
		t.ok(c.rec.g > 12.0 and c.rec.g < 60.0 and c.rec.dv * 3.6 > 54.0 and c.rec.dv * 3.6 < 82.0, "%s : %.0f g, %.0f km/h" % [id, c.rec.g, c.rec.dv * 3.6])
	# suspension : la caisse descend ou monte d'autant, et la voiture reste droite
	for k in Build.SUSP:
		var c := make("compacte", at(0), Vector3.ZERO, null, "route", k)
		c.brake = 1.0
		go(c, 1.5)
		t.ok(absf(c.y - Build.SUSP[k][2]) < 0.03 and absf(c.vx) < 0.05 and not c.flipped, "suspension %s : caisse à %+.3f m" % [k, c.y])
	# plus vite, plus écrasé
	var last := 0.0
	for kmh: float in [20.0, 40.0, 64.0, 90.0]:
		var c := make("gt", at(4), Vector3(-kmh / 3.6, 0, 0))
		wall(c)
		go(c, 0.6)
		t.ok(crush(c)[0] > last, "écrasement croissant : %.2f m à %d km/h" % [crush(c)[0], kmh])
		last = crush(c)[0]
		c.repair()
		c.place(at(4), Vector3.ZERO)
		t.ok(crush(c)[0] < 0.005, "réparée")
	# performances proches du châssis simple
	var b := Build.new()
	b.car_id = "gt"
	b.engine_id = CarDB.C.gt.engine
	var flat := CarSim.new(b)
	flat.ready_to_go()
	var res := []
	var gt := make("gt", at(0), Vector3.ZERO)
	for c: CarSim in [flat, gt]:
		c.traction = true
		c.launch_hold = true
		c.throttle = 0.6
		for i in 190: c.step(DT)
		c.launch_hold = false
		c.throttle = 1.0
		var s := 0.0
		while c.kmh() < 100.0 and s < 20.0: c.step(DT); s += DT
		var p := c.pos
		c.throttle = 0.0
		c.brake = 1.0
		while c.vx > 0.5 and s < 40.0: c.step(DT); s += DT * 0.0001
		res.append([s, c.pos.distance_to(p)])
	t.ok(absf(res[0][0] - res[1][0]) < 0.6, "0 à 100 : %.2f s, châssis simple %.2f s" % [res[1][0], res[0][0]])
	t.ok(absf(res[0][1] - res[1][1]) < 5.0, "100 à 0 : %.1f m, châssis simple %.1f m" % [res[1][1], res[0][1]])
	t.ok(absf(gt.pos.y) < 0.3, "elle roule droit : %.2f m" % gt.pos.y)
	# choc décalé : la roue touchée s'arrache, pas les roues arrière
	var o := make("gt", at(8), Vector3(-25, 0, 0))
	wall(o, 2.7, 2.0)
	go(o, 1.5)
	t.ok(o.lost[0] and not o.lost[2] and not o.lost[3], "roue avant gauche arrachée : %s" % [o.lost])
	t.ok(absf(o.world.repere(o.id).basis.get_euler().y) > 0.4, "la voiture pivote")
	# chutes et tonneau
	var f := make("gt", at(0, 1.2), Vector3(-20, 0, 0))
	go(f, 2.0)
	t.ok(absf(f.y) < 0.05 and f.vx > 14.0 and crush(f)[0] < 0.02, "un saut de 1,2 m se rattrape")
	f = make("gt", at(0, 1.6, Basis(Vector3(1, 0, 0), PI)), Vector3(-15, 0, 0))
	go(f, 2.5)
	t.ok(f.flipped and f.y < 2.0, "elle reste sur le toit")
	# énergie : rien ne s'emballe
	var e0: float = f.world.energie(f.id)
	go(f, 1.0)
	t.ok(f.world.energie(f.id) <= e0 * 1.01, "l'énergie ne remonte pas")
	# deux voitures : quantité de mouvement, et même résultat sur un ou trois cœurs
	var ref = null
	for n in [1, 3]:
		var w := SoftCar.new_world()
		w.coeurs(n)
		var p := make("gt", at(6), Vector3(-15, 0, 0), w)
		var q := make("cita", Transform3D(Basis(Vector3.UP, PI), Vector3(-6, 0, 0.3)), Vector3(15, 0, 0), w)
		for i in 150: p.step(DT)
		q._read(DT, true)
		var v: Vector3 = w.etat(p.id).v * p.m + w.etat(q.id).v * q.m
		var want := (q.m - p.m) * 15.0
		t.ok(absf(v.x - want) < 0.12 * p.m * 15.0, "quantité de mouvement %.0f, attendu %.0f" % [v.x, want])
		t.ok(crush(q)[0] > 0.1 and crush(p)[0] > 0.05 and w.etat(q.id).v.x < 0.0, "la plus légère est repoussée")
		var now := [w.repere(p.id), w.repere(q.id)]
		if ref != null: t.ok(ref == now, "même résultat quel que soit le nombre de cœurs")
		ref = now
	# découpe de la tôle : même surface, arêtes courtes
	var w2 := SoftCar.new_world()
	var r: Array = w2.decoupe([PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 1, 0)]), PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK]), PackedVector2Array(), PackedInt32Array([0, 1, 2])], 0.2)
	var area := 0.0
	var longest := 0.0
	for i in range(0, r[3].size(), 3):
		var a: Vector3 = r[0][r[3][i]]
		var c1: Vector3 = r[0][r[3][i + 1]]
		var c2: Vector3 = r[0][r[3][i + 2]]
		area += (c1 - a).cross(c2 - a).z * 0.5
		longest = maxf(longest, maxf(a.distance_to(c1), maxf(c1.distance_to(c2), c2.distance_to(a))))
	t.ok(absf(area - 0.5) < 1e-4 and longest <= 0.2001, "découpe : aire %.4f, arête %.2f" % [area, longest])
	_panels(t)

## Portes, capot, coffre : fermés au repos, arrachés dans les gros chocs, puis posés au sol ; réparés à la demande.
func _panels(t) -> void:
	for id in CarDB.C:
		var c := make(id, at(0), Vector3.ZERO)
		c.brake = 1.0
		go(c, 0.3)
		t.ok(c.panels.size() >= 3, "%s : %d ouvrants" % [id, c.panels.size()])
		t.ok(c.panels.all(func(p): return p.k >= 0 and c.world.ouvrant_etat(c.id, p.k)[0] == 0), id + " : tout est fermé à l'arrêt")
	for id: String in ["gt", "cita", "p208"]:
		var c := make(id, at(4), Vector3(-15 / 3.6, 0, 0))
		wall(c)
		go(c, 0.6)
		t.ok(c.panels.all(func(p): return p.state == 0), id + " : rien ne s'ouvre à 15 km/h")
		c = make(id, at(4), Vector3(-130 / 3.6, 0, 0))
		var said := []
		c.event.connect(func(s): said.append(s))
		wall(c)
		go(c, 3.0)
		var hood: Dictionary = c.panels[0]
		t.ok(hood.id == "capot" and hood.state == 2, id + " : capot arraché à 130 km/h")
		t.ok(said.any(func(s): return "Capot" in s), id + " : l'arrachement est annoncé")
		for p in c.panels:
			var e: Array = c.world.ouvrant_etat(c.id, p.k)
			t.ok((e[1] as Transform3D).is_finite() and absf(e[1].origin.x) < 60.0 and e[1].origin.y > -3.0 and e[1].origin.y < 4.0, "%s %s reste dans la scène : %s" % [id, p.id, e[1].origin])
		c.repair()
		c.place(at(4), Vector3.ZERO)
		t.ok(c.panels.all(func(p): return p.state == 0 and c.world.ouvrant_etat(c.id, p.k)[0] == 0), id + " : réparée, tout est remis")
		c = make(id, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1, 0, 0)), Vector3(-75 / 3.6, 0, 0))
		wall(c)
		go(c, 1.0)
		t.ok(c.panels.any(func(p): return p.id in ["avg", "avd"] and p.state > 0), id + " : une portière cède dans un choc latéral")
