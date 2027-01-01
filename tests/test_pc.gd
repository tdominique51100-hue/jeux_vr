extends RefCounted
## Édition PC : bureau d'études réaliste, circuits électriques justes et solubles, marché équilibré, signaux finis.
func run(t) -> void:
	crash(t); screws(t); designer(t); circuits(t); market(t); signals(t)

## La visserie démontable : chaque vis appartient à une pièce, et le modèle reste valide pour toute création.
func screws(t) -> void:
	Gfx.on = true
	for id in ["b_s54", "n_rb26", "d_vip", "r_k9k", "ev_leaf", "z_13b"]:
		var s := EngineDB.get_spec(id)
		if s == null: continue
		var v := EngineView.new()
		v.setup(s)
		t.ok(v.screws.size() >= 1, "%s : %d pièces vissées" % [id, v.screws.size()])
		for p in v.screws:
			t.ok(v.screw_count(p) > 0 and v.screw_count(p) <= EngineView.SCREW_MAX, "%s %s : nombre de vis" % [id, p])
			v.set_screw(p, 0, 0.5); v.set_screw(p, 0, 1.0)
			t.ok(v.screw_turn(p, 0) == 1.0, "vis sortie")
		v.free()
	for l in Designer.LAYOUTS:
		var d := Designer.defaults()
		d.layout = l; d.bore = 100.0; d.air = "Turbo"
		var v := EngineView.new()
		v.setup(Designer.spec(d, "perso_vue"))
		v.animate(200.0, null, 0.1)
		t.ok(v.triangles() > 30000, "%s : modèle complet" % l)
		v.free()
	Gfx.on = false

## Le prédicteur, nourri avec les cotes de vrais moteurs, doit retomber près de leurs chiffres publiés.
func designer(t) -> void:
	var n := 0
	var err := 0.0
	var bias := 0.0
	for s in EngineDB.all():
		if s.is_ev() or s.is_rotary() or s.cooling == "air" or s.angle in [15.0] or s.id == "f_73": continue   # f_73 : bridé d'usine
		var d := Designer.defaults()
		var lay := ""
		for k in Designer.LAYOUTS: if Designer.LAYOUTS[k][0] == s.layout and Designer.LAYOUTS[k][1] == s.cyl: lay = k
		if lay == "": continue
		d.layout = lay; d.bore = s.bore; d.stroke = s.stroke; d.cr = s.cr; d.diesel = s.is_diesel(); d.redline = s.redline
		d.train = "Culbuté 2 soupapes" if s.valvetrain == "Culbuté" else ("SACT 2 soupapes" if s.valves < 4 else ("DACT 5 soupapes" if s.valves == 5 else "DACT 4 soupapes"))
		var fd: Dictionary = Designer.FEEDS_D if d.diesel else Designer.FEEDS
		for k in fd: if fd[k] == s.feed: d.feed = k
		for k in Designer.BOOSTS: if Designer.BOOSTS[k] == s.induction: d.air = k
		d.boost = maxf(s.boost, 0.2)
		# profil de cames déduit de la vitesse de piston au régime de puissance
		d.cams = clampf((2.0 * s.stroke * s.hp_rpm / 60000.0 - 16.0) / 7.5, 0.0, 1.0)
		var r := Designer.compute(d)
		var e: float = r.hp / s.hp - 1.0
		n += 1; err += absf(e); bias += e
		t.ok(absf(e) < 0.42, "%s : %d ch prédits, %d publiés" % [s.id, r.hp, s.hp])
		t.ok(absf(r.mass / s.mass - 1.0) < 0.55, "%s : %d kg prédits, %d publiés" % [s.id, r.mass, s.mass])
	print("  bureau d'études : %d moteurs, erreur moyenne %.1f %%, biais %+.1f %%" % [n, err / n * 100, bias / n * 100])
	t.ok(err / n < 0.16, "erreur moyenne du prédicteur")
	# toute combinaison donne un moteur que la simulation sait faire tourner
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 24:
		var d := Designer.defaults()
		for p in [["layout", Designer.LAYOUTS], ["train", Designer.TRAINS], ["air", Designer.BOOSTS], ["guts", Designer.GUTS], ["block", Designer.BLOCKS]]: d[p[0]] = p[1].keys()[rng.randi() % p[1].size()]
		d.bore = rng.randf_range(60, 115); d.stroke = rng.randf_range(50, 120); d.cr = rng.randf_range(7, 20); d.boost = rng.randf_range(0.2, 2.5)
		d.redline = rng.randf_range(3500, 10500); d.diesel = rng.randf() < 0.25; d.cams = rng.randf()
		var s := Designer.spec(d, "perso_test")
		EngineDB.register(s)
		var e := EngineSim.new(s)
		e.warm_up(); e.ignition = true; e.starter = true; e.wear_on = false
		for k in 1400:
			e.advance(1.0 / 60.0)
			if e.running and e.rpm > s.idle * 0.7: e.starter = false
		t.ok(e.running and is_finite(e.rpm), "création %d démarre et tient le ralenti (%d tr/min, %s, %.1f l)" % [i, e.rpm, d.layout, Designer.litres(d)])
		var top := 0.0
		for p in e.dyno_run(8): top = maxf(top, p.z)
		t.ok(absf(top / s.hp - 1.0) < 0.12, "création %d : %d ch au banc pour %d calculés à %d, couple %d à %d, rupteur %d, %s" % [i, top, s.hp, s.hp_rpm, s.nm, s.nm_rpm, s.redline, d.air])
	EngineDB.unregister("perso_test")
	t.ok(EngineDB.get_spec("perso_test") == null, "création retirée du catalogue")
	t.ok(Designer.compute({"bore": "gros", "layout": "Z9", "cr": 900}).hp > 10, "fiche abîmée tolérée")
	# chaque commande de constructeur est réalisable
	var sol := {"c1": {"layout": "3 en ligne", "bore": 73.0, "stroke": 82.0, "cr": 11.5, "cams": 0.1, "redline": 6500.0},
		"c2": {"diesel": true, "feed": "Rail haute pression", "air": "Turbo", "boost": 1.4, "cr": 16.5, "bore": 86.0, "stroke": 96.0, "redline": 4600.0, "guts": "Acier forgé", "block": "Fonte"},
		"c3": {"layout": "6 en ligne", "bore": 84.0, "stroke": 88.0, "air": "Turbo", "boost": 0.8, "cr": 9.6, "cams": 0.2, "guts": "Acier forgé", "feed": "Injection directe", "redline": 6600.0},
		"c4": {"bore": 87.0, "stroke": 84.0, "cr": 11.6, "cams": 0.75, "redline": 8400.0, "guts": "Acier forgé"},
		"c5": {"layout": "V8 à 90°", "bore": 94.0, "stroke": 80.0, "cr": 12.0, "cams": 1.0, "redline": 9000.0, "guts": "Titane et forgé course", "feed": "Injection directe"},
		"c6": {"layout": "V12 à 60°", "bore": 88.0, "stroke": 82.0, "air": "Multi-turbo", "boost": 1.2, "cr": 9.2, "cams": 0.4, "redline": 8000.0, "guts": "Titane et forgé course", "feed": "Injection directe"}}
	for b in Designer.BRIEFS:
		var d := Designer.defaults()
		d.merge(sol[b.id], true)
		var r := Designer.compute(d)
		var miss: Array = Designer.check(b, r).filter(func(x): return not x[1]).map(func(x): return x[0])
		t.ok(miss.is_empty(), "commande %s faisable : %s" % [b.id, miss])

func circuits(t) -> void:
	for l in Circuit.LESSONS:
		var c := Circuit.new(l)
		for k in c.state: c.state[k] = true
		c.running = true; c.solve()
		for n in c.volts: t.ok(is_finite(c.volts[n]) and absf(c.volts[n]) < 15.0, "%s : tension finie en %s" % [l.id, n])
		# loi des nœuds
		for n in l.nodes:
			var i := 0.0
			for p in l.parts:
				if p[2] == n: i += c.amps[p[0]]
				if p[3] == n: i -= c.amps[p[0]]
			t.ok(absf(i) < 0.02, "%s : courants équilibrés en %s (%.4f)" % [l.id, n, i])
		# chaque panne change une mesure accessible, et deux pannes ne se confondent pas
		var sig := [_sign(l, [])]
		for f in l.faults:
			t.ok(l.parts.any(func(p): return p[0] == f[0]), "%s : pièce %s" % [l.id, f[0]])
			var s := _sign(l, f)
			for o in sig: t.ok(_far(o, s), "%s : %s se distingue" % [l.id, f[2]])
			sig.append(s)
		t.ok(l.quiz[2] < l.quiz[1].size(), l.id + " : question valide")
	var c := Circuit.new(Circuit.LESSONS[0])
	t.ok(is_nan(c.ohm("B", "F")), "ohmmètre refusé sous tension")
	c.dead = true; c.solve()
	t.ok(absf(c.ohm("L", "M") - 2.6) < 0.1, "ampoule : 2,6 ohms")
	t.ok(is_inf(c.ohm("F", "S")), "commodo ouvert : circuit ouvert")
	var can := Circuit.new(Circuit.LESSONS[6])
	t.ok(absf(can.ohm("H", "L") - 60.0) < 1.0, "bus CAN : 60 ohms")
	var dem := Circuit.new(Circuit.LESSONS[1])
	dem.state.cle = true; dem.solve()
	t.ok(dem.amps.mot > 90.0 and dem.volt("B", "P") < 0.5, "démarreur : %d A, chute %.2f V" % [dem.amps.mot, dem.volt("B", "P")])

func _sign(l: Dictionary, f: Array) -> Array:
	var c := Circuit.new(l)
	c.fault = f
	var o := []
	var ks: Array = l.nodes.keys()
	for on in [false, true]:
		for r in [false, true]:
			for k in c.state: c.state[k] = on
			c.running = r; c.solve()
			for n in ks: o.append(c.volts[n])
			for p in l.parts: o.append(c.amps[p[0]])
	c.dead = true; c.solve()
	for p in l.parts: o.append(log(clampf(c.ohm(p[2], p[3]), 0.05, 1e7)))
	for q in l.parts:
		c.unplugged = {q[0]: true}
		for p in l.parts: o.append(log(clampf(c.ohm(p[2], p[3]), 0.05, 1e7)))
	return o

func _far(a: Array, b: Array) -> bool:
	for i in a.size(): if absf(a[i] - b[i]) > 0.12: return true
	return false

func market(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var gain := 0.0
	var win := 0
	for i in 120:
		var o := Market.new_car(rng, i, 8000)
		t.ok(o.floor <= o.ask and o.ask >= 300, "annonce %d cohérente : %d / %d" % [i, o.floor, o.ask])
		var e := Market.engine_for(o)
		t.ok(e.faults.size() == o.faults.size(), "pannes reportées")
		var r := {}
		for k in 6:
			r = Market.haggle(o, int(o.floor * 1.02), rng)
			if r.ok or r.has("dead"): break
		if not r.ok: continue
		# remise en état complète puis vente
		var cost: int = r.price + Market.body_cost(o)
		for f in o.faults: cost += Parts.price(e.spec, FaultDB.part(f.id))
		o.faults = []; o.body = 0.95; o.clean = 1.0
		var g: int = Market.buyer(o, i + 3, rng).price - cost
		gain += g; win += int(g > 0)
	t.ok(win > 45, "acheter, réparer, revendre peut rapporter (%d fois)" % win)
	t.ok(win < 118, "mais pas à tous les coups (%d fois)" % win)
	print("  marché : %d affaires gagnantes, marge moyenne %d €" % [win, gain / 120])
	var o := Market.new_car(rng, 1, 8000)
	var j: Dictionary = JSON.parse_string(JSON.stringify(o))
	t.ok(Market.value(j, 1) == Market.value(o, 1), "une voiture survit à la sauvegarde")

func signals(t) -> void:
	for id in ["b_s54", "r_k9k", "e_f40", "p_a06", "z_13b", "ev_leaf"]:
		var e := EngineSim.new(EngineDB.get_spec(id))
		e.warm_up(); e.ignition = true; e.rpm = 2500; e.running = true; e.pedal = 0.4; e.fuel_rail = 1.0; e.volts = 13.9
		for i in 120: e.advance(0.01)
		var pk := 0.0
		for sg in Signals.LIST:
			for a in range(0, 720, 7):
				var v := Signals.value(e, sg, a)
				t.ok(is_finite(v), "%s %s fini" % [id, sg])
				if sg == "pression": pk = maxf(pk, v)
		if e.spec.cyl > 0: t.ok(pk > 12.0 and pk < 260.0, "%s : pression maxi %.0f bar" % [id, pk])

## Chocs : l'énergie ne peut que diminuer, un mur arrête la voiture, et la tôle s'écrase vers l'intérieur.
func crash(t) -> void:
	for v: float in [5.0, 14.0, 25.0, 40.0]:
		for ang: float in [0.0, 0.3, 1.2]:
			var s := CarSim.new(Build.new())
			s.ready_to_go()
			s.vx = v; s.yaw = ang
			var e0: float = 0.5 * s.m * v * v
			var n := 0
			for i in 400:
				s.advance(0.01)
				var o := Crash.overlap(s.pos, s.yaw, Vector2(1.8, 0.8), Vector2(8, 0), 0.0, Vector2(1, 400))
				if o.is_empty(): continue
				n += 1
				s.pos += o.n * o.depth
				Crash.damage(s, Crash.bounce(s, o.n, o.p), Vector2(1.8, 0.2), Vector2(1.8, 0.8))
			var e1 := 0.5 * s.m * (s.vx * s.vx + s.vy * s.vy) + 0.5 * s.iz * s.yaw_rate * s.yaw_rate
			t.ok(e1 < e0 * 1.01 and is_finite(e1), "choc à %d m/s, angle %.1f : énergie %.0f puis %.0f" % [v, ang, e0, e1])
			t.ok(s.pos.x < 8.0, "la voiture ne traverse pas le mur (%.1f)" % s.pos.x)
			if ang == 0.0: t.ok(n > 0 and s.hurt.avant > (0.0 if v < 10 else 0.4), "dégâts avant à %d m/s : %.2f" % [v, s.hurt.avant])
	t.ok(Crash.overlap(Vector2.ZERO, 0, Vector2(2, 1), Vector2(6, 0), 0, Vector2(1, 1)).is_empty(), "pas de contact à distance")
	var car := CarView.new()
	car.setup(Build.new())
	var d := Damage.new(car)
	var b0: AABB = (car.body.get_child(0) as MeshInstance3D).get_aabb()
	d.hit(Vector3(b0.position.x, 0.5, 0), Vector3(1, 0, 0), 0.6, 1.4)
	d._busy = d._todo; d._run(); d._apply()
	var b1: AABB = (car.body.get_child(0) as MeshInstance3D).get_aabb()
	t.ok(b1.position.x > b0.position.x + 0.3, "l'avant recule de %.2f m" % (b1.position.x - b0.position.x))
	t.ok(absf(b1.end.x - b0.end.x) < 0.05, "l'arrière ne bouge pas")
	car.free()
