extends RefCounted
## Style et réglages de châssis, garage personnel, logements : achat, crédit, plans, décoration, revente.
var t
var g
func run(tt) -> void:
	t = tt
	await t.process_frame
	g = t.root.get_node("Game")
	g.save_locked = true
	g.data = g.defaults()
	_style(); _garage(); _plans(); _money()
	await _walk()

func _style() -> void:
	var b := Build.new()
	var m0 := b.mass()
	t.ok(Style.cost(b.look, b.setup) == 0, "voiture d'origine : rien à payer")
	var d := b.to_dict()
	d.look = {"finish": "mat", "rim": "n'importe quoi", "rim_d": INF, "tint": 9.0, "roof": "0a0b0d"}
	d.setup = {"camber_f": -99.0, "press_f": "x", "ride_f": NAN}
	var c := Build.from_dict(d)
	t.ok(c.look.finish == "mat" and Style.RIMS.has(c.look.rim) and c.look.rim_d == 0.0 and c.look.tint == 1.0, "style abîmé remis d'équerre")
	t.ok(c.setup.camber_f >= Style.SETUP.camber_f[1] and c.setup.press_f == b.setup.press_f and is_finite(c.setup.ride_f), "réglages bornés")
	t.ok(Style.cost(c.look, c.setup) > 400, "la personnalisation a un prix")
	t.ok(JSON.stringify(Build.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))).to_dict()) == JSON.stringify(c.to_dict()), "style et réglages relus à l'identique")
	t.ok(Style.bite(-2.2, 2.1) > Style.bite(0.0, 2.1) and Style.bite(-2.2, 2.1) > Style.bite(-6.0, 2.1), "carrossage : un optimum")
	t.ok(b.mass() == m0, "masse inchangée")

func _garage() -> void:
	var b := Build.new()
	b.car_id = "gt"
	b.look.finish = "mat"
	var u: String = g.keep_car(b, "  Bête de course ")
	t.ok(g.mine(u).nom == "Bête de course" and Build.from_dict(g.mine(u).build).look.finish == "mat", "voiture modifiée gardée")
	b.look.finish = "satin"
	t.ok(g.keep_car(b, "", u) == u and g.data.garage.size() == 1 and g.mine(u).build.look.finish == "satin", "mise à jour sans doublon")
	t.ok(g.mine("absente").is_empty(), "inconnue")

func _plans() -> void:
	for id in Foyer.LIEUX:
		var l: Dictionary = Foyer.LIEUX[id]
		t.ok(Foyer.PLANS.has(l.plan) and absf(l.n.length() - 1.0) < 0.01 and Foyer.places(id) > 0, "fiche " + id)
	for p in Foyer.PLANS:
		var pl: Dictionary = Foyer.PLANS[p]
		for r in pl.pieces: t.ok(Foyer.MURS.has(r[6]) and Foyer.SOLS.has(r[7]), "revêtements %s %s" % [p, r[0]])
		for r in Foyer.DEPART[p]: t.ok(Foyer.MEUBLES.has(r[0]), "meuble %s" % r[0])
	for m in Foyer.MEUBLES:
		var made: bool = Logis.file(m) != "" or m.begins_with("tapis") or m in ["cloison", "cloison_basse", "verriere", "plafonnier", "lampadaire", "neon_bleu", "neon_rouge"]
		t.ok(made and Foyer.MEUBLES[m][1] < Foyer.FAMILLES.size() and Foyer.MEUBLES[m][2] > 0, "catalogue " + m)

func _money() -> void:
	g.data.money = 1000
	t.ok(not Foyer.buy("roederer", true) and not Foyer.owned("roederer") and g.data.money == 1000, "trop pauvre")
	g.data.money = 20000
	t.ok(Foyer.buy("roederer", true) and g.data.money == 20000 - Foyer.apport("roederer"), "achat à crédit")
	t.ok(not Foyer.buy("roederer", true), "pas deux fois")
	var h: Dictionary = g.data.homes.roederer
	var r0: float = h.reste
	g.data.money = 5000000
	var paid := 0
	for i in Foyer.ECHEANCES: paid += Foyer.day()
	t.ok(h.reste == 0.0 and paid > r0 and paid < r0 * 1.6, "crédit soldé en %d jours, %d payés pour %d" % [Foyer.ECHEANCES, paid, r0])
	t.ok(Foyer.day() == 0, "plus rien à payer")
	g.mine(g.data.garage[0].uid).lieu = "roederer"
	t.ok(Foyer.cars("roederer").size() == 1, "voiture au garage")
	var m: int = g.data.money
	t.ok(Foyer.sell("roederer") > 80000 and g.data.money > m and g.data.garage[0].lieu == "", "revente, la voiture revient à l'atelier")
	t.ok(Foyer.buy("barbatre", false) and g.data.homes.barbatre.reste == 0.0, "achat comptant")
	var back: Dictionary = JSON.parse_string(JSON.stringify(g.data.homes))
	t.ok(back.barbatre.objs.size() == g.data.homes.barbatre.objs.size(), "décoration enregistrable")

## Chaque logement se parcourt : de l'entrée, on atteint toutes les pièces, et l'ameublement livré tient en place.
func _walk() -> void:
	t.change_scene_to_file("res://ui/main.tscn")
	await t.process_frame; await t.process_frame
	g.data.money = 90000000
	var seen := {}
	for id in Foyer.LIEUX:
		if seen.has(Foyer.LIEUX[id].plan): continue
		seen[Foyer.LIEUX[id].plan] = true
		Foyer.buy(id, false)
		while Foyer.cars(id).size() < mini(Foyer.places(id), 2): g.mine(g.keep_car(Build.new(), "Essai")).lieu = id
		g.go("chez", {"id": id})
		await t.process_frame; await t.physics_frame
		var c: Chez = g.current
		for o in c.logis.objs: t.ok(c.logis.gene(o) == "", "%s : %s bien placé (%s)" % [id, o.rec[0], c.logis.gene(o)])
		t.ok(c.logis.libre(c.pos), id + " : entrée dégagée")
		var todo := [c.pos]
		var done := {}
		var rooms := {}
		while not todo.is_empty():
			var p: Vector3 = todo.pop_back()
			var k := Vector2i(roundi(p.x / 0.15), roundi(p.z / 0.15))
			if done.has(k) or not c.logis.libre(p): continue
			done[k] = true
			rooms[c.logis.room_at(p)] = true
			for v: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]: todo.append(p + v * 0.15)
		for i in c.logis.plan.pieces.size(): t.ok(rooms.has(i), "%s : on entre dans %s" % [id, c.logis.plan.pieces[i][0]])
		if seen.size() == 1: await _decor(c)
		await t.process_frame

func _decor(c: Chez) -> void:
	var n: int = c.logis.objs.size()
	var m: int = g.data.money
	c.deco_mode()
	t.ok(c.edit, "mode décoration")
	c.buy("dining_chair_02")
	t.ok(not c.held.is_empty() and c.logis.objs.size() == n + 1 and g.data.money == m, "meuble neuf en main, pas encore payé")
	c.cancel()
	t.ok(c.held.is_empty() and c.logis.objs.size() == n and g.data.money == m, "achat annulé")
	c.buy("tapis")
	c.pitch = -1.0
	for i in 3: await t.physics_frame
	c.held.no = ""
	c.turn(1)
	c.use()
	t.ok(c.held.is_empty() and g.data.money == m - 190 and c.logis.deco.objs.size() == n + 1, "tapis posé et payé")
	var o: Dictionary = c.logis.objs.back()
	c.take(o); c.tint()
	t.ok(c.held.rec[5] == 1, "teinte changée")
	c.held.no = ""; c.use()
	o = c.logis.objs.back()
	c.take(o)
	var x: float = o.rec[1]
	o.rec[1] += 1.0
	c.cancel()
	t.ok(o.rec[1] == x, "déplacement annulé")
	c.take(o); c.drop_sale()
	t.ok(c.logis.objs.size() == n and c.logis.deco.objs.size() == n, "meuble revendu")
	c.logis.paint(0, "brique", false); c.logis.paint(0, "marbre", true)
	t.ok(g.data.homes[c.id].murs["0"] == "brique" and g.data.homes[c.id].sols["0"] == "marbre", "pièce refaite")
