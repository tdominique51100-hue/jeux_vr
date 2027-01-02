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
	if t.mine(1): await logis()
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
		o.at = Ville.plan(s.pos + Vector2.from_angle(s.yaw) * 12.0); o.yaw = s.yaw; o.y = s.y
		var p0: Vector2 = o.at
		d.pc.put(s.pos, s.yaw, 40.0 / 3.6)
		for i in 200:
			s.throttle = 0.0; s.brake = 0.0; s.steer = 0.0
			d.town.drive(DT); d.pc.collide(DT)
			if o.get("hit", 0.0) > 0.0: c._slide(o, DT)
			if i % 20 == 0: await t.process_frame
		t.ok(o.at.distance_to(p0) > 0.5, "voiture poussée de %.1f m" % o.at.distance_to(p0))
		t.ok(d.pc.worst > 2.0 and d.pc.worst < 14.0, "choc entre voitures : %.1f m/s" % d.pc.worst)
	if t.mine(2): await swap()
	if t.mine(0): await over()

## Une image du jeu, sans attendre l'affichage.
func beat(n: int) -> void:
	for i in n:
		d._process(DT)
		if i % 20 == 0: await t.process_frame

## Descendre, marcher, monter dans une autre voiture, reprendre la sienne, et se faire livrer.
func swap() -> void:
	d.restart()
	var c: Cite = d.town.city
	c.quiet = false
	await beat(30)
	var f: Pied = d.foot
	var mine: CarView = d.car
	var id0: String = Game_id()
	var p0: Vector2 = Ville.plan(d.sim.pos)
	d.sim.vx = 8.0
	d.pc.put(d.sim.pos, d.sim.yaw, 8.0)
	t.ok(not f.get_out(), "on ne descend pas en roulant")
	d.restart()
	await beat(20)
	t.ok(f.get_out() and f.on, "le conducteur descend")
	t.ok(f.at.distance_to(p0) < 3.0 and f._clear(f.at), "il se tient à côté de la voiture, à %.1f m" % f.at.distance_to(p0))
	# il ne traverse ni sa voiture, ni les murs, ni les façades
	var inside := 0
	var far := 0.0
	for k in 8:
		f.test_move = Vector2(0, 1)
		f.yaw = k * TAU / 8.0
		for i in 140:
			d._process(DT)
			if i % 20 == 0: await t.process_frame
			if i % 4 == 0 and (c.ground(f.at) == Ville.BT or not c.walls(f.at, 0.12, f.y).is_empty()): inside += 1
			far = maxf(far, f.at.distance_to(p0))
		t.ok(Pied._out(f.at, [Ville.plan(d.sim.pos), d.sim.yaw, d.pc.half - Vector2(0.15, 0.15)]).length() == 0.0, "direction %d : il contourne sa voiture" % k)
	t.ok(inside == 0 and far > 4.0, "marche de %.0f m sans entrer dans un mur : %d" % [far, inside])
	t.ok(absf(f.y - f._floor(f.at)) < 0.12, "les pieds au sol")
	t.ok(Ville.plan(d.sim.pos).distance_to(p0) < 0.6, "la voiture vide ne bouge pas : %.2f m" % Ville.plan(d.sim.pos).distance_to(p0))
	# une voiture garée
	f.test_move = Vector2.ZERO
	var o: Dictionary = {}
	for x in c.parked:
		# sur un parking, l'une peut être garée nez à nez avec une autre : il faut la place de démarrer
		var nose: Vector2 = x.at + Ville.plan(Vector2.from_angle(x.yaw)) * 5.0
		if c.parked.any(func(z): return z != x and z.at.distance_to(nose) < 3.5) or not c.walls(nose, 2.0, x.y).is_empty(): continue
		if x.at.distance_to(f.at) < 250.0 and (o.is_empty() or x.at.distance_to(f.at) < o.at.distance_to(f.at)): o = x
	t.ok(not o.is_empty(), "une voiture garée à proximité")
	var side: Vector2 = Ville.plan(Vector2(0, 1).rotated(o.yaw)) * (o.half.y + 0.5)
	f.at = o.at + side; f.y = o.y; f.yaw = atan2(side.x, side.y)
	await beat(4)
	t.ok(f.aim.get("kind", "") == "city", "la voiture garée se propose : " + f._tip.text)
	var want: String = o.id
	var at: Vector2 = o.at
	f.toggle()
	await beat(40)
	t.ok(not f.on and Game_id() == want and d.car != mine and d.sim.build.car_id == want, "au volant de la voiture garée : " + want)
	t.ok(Ville.plan(d.sim.pos).distance_to(at) < 1.2 and d.sim.eng.running, "elle démarre là où elle était, à %.2f m" % Ville.plan(d.sim.pos).distance_to(at))
	t.ok(f.fleet.size() == 1 and is_instance_valid(mine) and mine.visible, "l'ancienne voiture reste dehors")
	# elle roule
	var s0: Vector2 = d.sim.pos
	for i in 200:
		d.sim.throttle = 0.5; d.sim.brake = 0.0; d.sim.steer = 0.0
		d.town.drive(DT); d.pc.collide(DT); d._show(DT)
		if i % 20 == 0: await t.process_frame
	t.ok(d.sim.pos.distance_to(s0) > 1.5, "elle avance de %.1f m" % d.sim.pos.distance_to(s0))
	# on reprend la première
	for i in 200: d.sim.throttle = 0.0; d.sim.brake = 1.0; d.town.drive(DT); d.pc.collide(DT)
	t.ok(f.get_out(), "descendre de la seconde")
	var l: Dictionary = f.fleet[0]
	side = Ville.plan(Vector2(0, 1).rotated(l.yaw)) * (l.half.y + 0.5)
	f.at = l.at + side; f.y = l.y; f.yaw = atan2(side.x, side.y)
	await beat(4)
	t.ok(f.aim.get("kind", "") == "fleet", "l'ancienne voiture se propose")
	f.toggle()
	await beat(20)
	t.ok(d.car == mine and Game_id() == id0 and f.fleet.size() == 1, "retour dans la première voiture")
	# livraison : trois voitures du catalogue
	for id in ["p5008", "break", "electrique"]:
		if not CarDB.C.has(id): continue
		var b := Build.new()
		b.car_id = id; b.engine_id = CarDB.C[id].engine
		t.ok(f.deliver(b) and Game_id() == id, "livraison : " + id)
		await beat(60)
		t.ok(not d.sim.flipped and Crash.total(d.sim) < 0.02 and absf(d.sim.vx) < 1.0, "%s posée sans choc : dégâts %.3f" % [id, Crash.total(d.sim)])
		t.ok(c.ground(Ville.plan(d.sim.pos)) in [Ville.AS, Ville.PK], "%s sur la chaussée" % id)
	t.ok(f.fleet.size() == 4, "voitures laissées dehors : %d" % f.fleet.size())
	f.catalogue()
	await t.process_frame
	t.ok(f.menu != null and f.menu.find_children("*", "Button", true, false).size() > CarDB.C.size(), "le catalogue liste toutes les voitures")
	f._close()
	d.restart()
	await beat(10)
	t.ok(not f.on, "recommencer remet au volant")

func Game_id() -> String: return g.build.car_id

## Franchit un pont par-dessus puis par-dessous avec la structure souple.
func over() -> void:
	var v: Ville = d.town.v
	d.restart()
	d.town.city.quiet = true
	var used := []
	var ok := 0
	var n := 0
	var low := 0
	for e in v.edges():
		if n >= 4: break
		if not v.drivable(e) or v.len_[e] < 30.0: continue
		var s := v.len_[e] * 0.5
		var y := v.level(e, s)
		var a := v.along(e, s)
		var p := Ville.plan(a[0])
		if y <= -Relief.HAUT or y - Relief.h(p) < 4.5 or used.any(func(u): return u.distance_to(p) < 250.0): continue
		used.append(p); n += 1
		var yaw := Ville.plan(a[1]).angle()
		d.town._put(p, yaw, y)
		d.pc.put(p, yaw, 9.0)
		var drop := 0.0
		for i in 70:
			d.sim.throttle = 0.2; d.sim.brake = 0.0; d.sim.steer = 0.0
			d.town.drive(DT); d.pc.collide(DT)
			if i % 20 == 0: await t.process_frame
			drop = maxf(drop, absf(d.sim.y - Relief.h(d.sim.pos, d.sim.y + 0.5)))
		if d.sim.y > y - 1.5 and d.sim.y > Relief.h(p) + 2.0 and drop < 0.6 and d.sim.pos.distance_to(p) > 4.0: ok += 1
		else: print("pont ", p, " y ", d.sim.y, " sol ", Relief.h(d.sim.pos), " écart ", drop, " ", d.sim.pos.distance_to(p))
		d.town._put(p, yaw)
		for i in 20: d.town.drive(DT); d.pc.collide(DT)
		if absf(d.sim.y - Relief.h(d.sim.pos)) < 1.2: low += 1
	t.ok(n == 4 and ok == n and low == n, "voiture souple : %d ponts, %d tenus dessus, %d dessous" % [n, ok, low])

## Logement en ville : on gare sa voiture modifiée au garage, on entre, on ressort à pied puis au volant.
func logis() -> void:
	g.data = g.defaults(); g.data.fullscreen = false; g.data.gfx = 0; g.data.money = 900000
	var b := Build.new()
	b.car_id = "gt"; b.look.finish = "mat"
	g.build = b
	g.go("drive", {"mode": "ville", "chez": "barbatre"})
	for i in 4: await t.process_frame
	d = g.current
	d.town.city.quiet = true
	var f: Pied = d.foot
	t.ok(d.town.perron.spots.size() == Foyer.LIEUX.size(), "une façade par logement")
	for i in 30: d._process(1.0 / 60.0)
	t.ok(f.chez == "barbatre", "devant le logement au départ (%s)" % f.chez)
	f.knock()
	t.ok(f.menu != null and not Foyer.owned("barbatre"), "proposition de visite et d'achat")
	f._close()
	t.ok(Foyer.buy("barbatre", false), "acheté")
	d.town.perron.refresh("barbatre")
	f.at_home(Ville.plan(d.sim.pos), d.town.alt(), true)
	f.knock()
	t.ok(f.inside != null and f.on and g.current == f.inside, "voiture rentrée, joueur chez lui")
	t.ok(Foyer.cars("barbatre").size() == 1 and not d.car.visible, "voiture rangée au garage")
	await t.process_frame
	t.ok(f.inside.logis.cars.size() == 1 and f.inside.logis.cars[0].build.look.finish == "mat", "on la voit dans le garage, modifiée")
	var u: String = f.inside.logis.cars[0].uid
	f.inside.leave()
	t.ok(f.inside == null and f.on and g.current == d and d.visible and d.world.visible, "ressorti à pied")
	t.ok(f._clear(f.at), "trottoir libre devant la porte")
	for i in 30: d._process(1.0 / 60.0)
	t.ok(f.aim.is_empty() and f.chez == "barbatre", "la voiture n'est plus dans la rue")
	f.knock()
	f.inside.roule(u)
	t.ok(not f.on and d.car.visible and g.build.car_id == "gt" and g.build.look.finish == "mat", "au volant de la voiture du garage")
	t.ok(f._arg("gar") == u and g.mine(u).lieu == "", "elle est sortie du garage")
	for i in 60: d._process(1.0 / 60.0)
	t.ok(absf(d.sim.pitch if "pitch" in d.sim else 0.0) < 0.3 and d.town.city.ground(Ville.plan(d.sim.pos)) != Ville.BT, "posée sur la chaussée")
	# une autre voiture modifiée, livrée devant soi
	var c := Build.new()
	c.car_id = "p208"; c.look.finish = "nacre"
	var w: String = g.keep_car(c, "Nacrée")
	d.sim.vx = 0.0
	t.ok(f.deliver(Build.from_dict(g.mine(w).build), "", w) and g.build.car_id == "p208" and g.build.look.finish == "nacre" and f._arg("gar") == w, "voiture modifiée livrée dans la rue")
	t.ok(f.fleet.size() == 1 and f.fleet[0].gar == u, "la précédente attend dehors")
	# garage : ses voitures figurent en tête du catalogue
	f.catalogue()
	t.ok(f.menu != null, "catalogue ouvert")
	f._close()
	# depuis l'intérieur, partir à l'atelier referme aussi la ville en pause
	f.enter("barbatre")
	var old: Node = d
	Chez.GarageSlot.edit(w)
	for i in 3: await t.process_frame
	t.ok(not is_instance_valid(old) and g.current_name == "garage" and g.build.car_id == "p208", "la ville en pause est refermée")
