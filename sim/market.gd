class_name Market
extends RefCounted
## Marché de l'occasion : annonces, vices cachés, négociation, remise en état et revente.
const SEG := {"cita": "Sportives", "p5008": "Familiales", "cmax2": "Familiales", "p208": "Citadines", "c4": "Citadines", "c1": "Citadines", "deuche": "Collection", "compacte": "Sportives", "drift": "Japonaises", "roadster": "Cabriolets", "berline": "Berlines", "muscle": "Américaines",
	"gt": "Japonaises", "rallye": "Japonaises", "break": "Familiales", "arriere": "Prestige", "supercar": "Prestige", "pickup": "Américaines", "electrique": "Berlines"}
const YEAR := {"cita": 1991, "deuche": 1985, "compacte": 1992, "drift": 1986, "roadster": 1990, "berline": 1992, "muscle": 1989, "gt": 1994, "rallye": 1999, "break": 2003, "arriere": 1990, "supercar": 1988, "pickup": 1995, "electrique": 2013, "p5008": 2024, "cmax2": 2012, "p208": 2020, "c4": 2006, "c1": 2007}
const RENT := 45
const SELLERS := [
	["Particulier pressé", 0.80, 0.6, "Je déménage samedi, elle doit partir."], ["Passionné", 1.10, 0.95, "Toutes les factures, entretenue avec amour."],
	["Marchand", 1.05, 0.35, "Affaire à saisir, aucun frais à prévoir."], ["Héritage", 0.85, 0.8, "C'était la voiture de mon père, je n'y connais rien."],
	["Sortie de grange", 0.55, 0.9, "Ne roule plus depuis des années. À débarrasser."], ["Étudiant", 0.88, 0.7, "Elle démarre au quart de tour. Enfin, d'habitude."]]
const BUYERS := [["Un collectionneur", 1.08, 0.9], ["Un jeune conducteur", 0.93, 0.4], ["Une mère de famille", 1.0, 0.8], ["Un marchand", 0.82, 1.0], ["Un amateur de sorties circuit", 1.04, 0.6], ["Un voisin curieux", 0.95, 0.5]]

## Cote du segment, qui dérive lentement avec les jours.
static func trend(seg: String, day: int) -> float:
	var h := float(hash(seg) % 1000) * 0.01
	return 1.0 + 0.13 * sin(day * 0.11 + h) + 0.05 * sin(day * 0.37 + h * 2.0)

static func new_car(rng: RandomNumberGenerator, day: int, budget: int) -> Dictionary:
	var ids := CarDB.C.keys().filter(func(k): return CarDB.C[k].price * 0.45 < maxf(budget * 1.6, 6000.0) or rng.randf() < 0.10)
	var id: String = ids[rng.randi() % ids.size()]
	var se: Array = SELLERS[rng.randi() % SELLERS.size()]
	var c: Dictionary = CarDB.C[id]
	var age: int = 2026 - (YEAR[id] as int)
	var km := int(rng.randf_range(4000, 11500) * minf(age, 24.0) / 1000.0) * 1000 + rng.randi() % 1000
	if se[0] == "Sortie de grange": km = int(km * 0.6)
	var s := EngineDB.get_spec(c.engine)
	var n := clampi(int(rng.randf() * 2.2 + km / 160000.0 + (2 if se[0] == "Sortie de grange" else 0)), 0, 4)
	var pool: Array = Array(s.weak)
	pool.append_array(FaultDB.possible_for(s))
	var f := []
	while f.size() < n and not pool.is_empty():
		var x: String = pool.pop_at(rng.randi() % pool.size())
		if f.any(func(o): return FaultDB.part(o.id) == FaultDB.part(x)) or x == "distribution_rompue" and rng.randf() < 0.7: continue
		f.append({"id": x, "cyl": rng.randi() % maxi(s.cyl, 1), "sev": 1.0})
	var body := clampf(rng.randf_range(0.45, 1.0) - km / 900000.0 - (0.2 if se[0] == "Sortie de grange" else 0.0), 0.12, 1.0)
	var o := {"uid": "%d-%d" % [day, rng.randi() % 1000000], "car": id, "km": km, "faults": f, "body": body, "clean": rng.randf_range(0.1, 0.8), "known": [], "seen_body": false,
		"build": {"car_id": id, "engine_id": c.engine, "paint": ["", "", "8c0d0d", "0d2a6b", "0f4a26", "c9c9c4", "0a0b0d", "b87d08"][rng.randi() % 8]}, "paid": 0, "spent": 0, "day": day, "seller": se[0], "story": se[3], "honest": se[2]}
	# le vendeur avoue une partie de ce qu'il sait
	for x in f: if rng.randf() < se[2] * 0.6: o.known.append(x.id)
	var fair := value(o, day, false)
	o.ask = maxi(int(fair * se[1] * rng.randf_range(0.95, 1.22) / 50.0) * 50, 300)
	o.floor = mini(int(maxf(fair * se[1] * rng.randf_range(0.76, 0.93), 200.0)), o.ask)
	o.mood = 3
	return o

## Valeur marchande. `all` : tient compte de tout ; sinon seulement des défauts connus.
static func value(o: Dictionary, day: int, all := true) -> int:
	var c: Dictionary = CarDB.C[o.car]
	var b := Build.from_dict(o.build)
	var v: float = c.price * trend(SEG[o.car], day)
	v *= clampf(1.22 - o.km / 260000.0, 0.45, 1.2)
	v *= lerpf(0.50, 1.12, o.body) * lerpf(0.94, 1.04, o.clean)
	var bad := 0.0
	for f in o.faults:
		if all or f.id in o.known: bad += Parts.price(b.spec(), FaultDB.part(f.id)) * 1.1 + Parts.hours(FaultDB.part(f.id)) * 70.0
	v = maxf(v - bad, v * 0.22)
	# les modifications ne se revendent jamais à leur prix
	if b.is_swap(): v += Build.engine_price(b.spec()) * 0.62 - Build.engine_price(b.stock()) * 0.35
	v += (b.cost(false) - (Build.engine_price(b.spec()) if b.is_swap() else 0)) * 0.42
	return maxi(int(v / 10.0) * 10, 150)

## Proposition du joueur. Rend {ok, text, ask} ; l'humeur du vendeur baisse à chaque offre vexante.
static func haggle(o: Dictionary, offer: int, rng: RandomNumberGenerator) -> Dictionary:
	if offer >= o.ask: return {"ok": true, "price": o.ask, "text": "Marché conclu."}
	if o.mood <= 0: return {"ok": false, "text": "« On en reste là, au revoir. »", "dead": true}
	var lo := float(o.floor)
	if offer >= lo and (offer >= lerpf(lo, o.ask, 0.55) or rng.randf() < 0.45): return {"ok": true, "price": offer, "text": "« D'accord, elle est à vous. »"}
	o.mood -= 2 if offer < lo * 0.72 else 1
	if o.mood <= 0: return {"ok": false, "text": "« Vous vous moquez de moi. Au revoir. »", "dead": true}
	o.ask = maxi(int(lerpf(o.ask, maxf(offer, lo), rng.randf_range(0.25, 0.5)) / 10.0) * 10, int(lo))
	return {"ok": false, "text": "« Trop bas. Je peux descendre à %s. »" % UI.money(o.ask)}

## Un acheteur se présente : il regarde plus ou moins bien, puis propose.
static func buyer(o: Dictionary, day: int, rng: RandomNumberGenerator) -> Dictionary:
	var w: Array = BUYERS[rng.randi() % BUYERS.size()]
	var v := value(o, day, false) * (w[1] as float) * rng.randf_range(0.86, 1.02)
	var found := []
	for f in o.faults:
		if not f.id in o.known and rng.randf() < w[2] * 0.8:
			found.append(f.id)
			v -= Parts.price(Build.from_dict(o.build).spec(), FaultDB.part(f.id)) * 1.6 + 150.0
	return {"who": w[0], "price": maxi(int(minf(v, o.get("sale", 1 << 30)) / 10.0) * 10, 100), "found": found, "wait": 2}

static func body_cost(o: Dictionary) -> int: return int((1.0 - o.body) * (900.0 + CarDB.C[o.car].price * 0.14) / 10.0) * 10
const MO := 72.0       ## taux horaire de l'atelier
## Devis complet : carrosserie, puis chaque défaut moteur, pièce et main-d'œuvre. hurt et extra : dégâts de la sortie en cours, pas encore inscrits.
static func bill(o: Dictionary, hurt := 0.0, extra := []) -> Dictionary:
	var rows := []
	var b := body_cost({"body": clampf(o.body - hurt * 0.9, 0.08, 1.0), "car": o.car})
	if b > 0: rows.append(["Carrosserie, vitrages et trains", b])
	var s := Build.from_dict(o.build).spec()
	var seen := {}
	for f in o.faults + extra:
		if seen.has(f.id): continue
		seen[f.id] = true
		var p := FaultDB.part(f.id)
		rows.append([FaultDB.label(f.id), int((Parts.price(s, p) + maxf(Parts.hours(p), 0.3) * MO) / 5.0) * 5])
	var t := 0
	for r in rows: t += r[1]
	return {"rows": rows, "total": t}

## Montre le devis ; done est appelé une fois payé et la voiture remise à neuf dans le parc.
static func bill_dialog(host: Control, o: Dictionary, q: Dictionary, done: Callable) -> Control:
	var v := UI.vbox(6)
	for r in q.rows.slice(0, 9): v.add_child(UI.row(r[0], UI.money(r[1])))
	if q.rows.size() > 9: v.add_child(UI.label("et %d autres défauts" % (q.rows.size() - 9), 19, UI.DIM))
	v.add_child(UI.row("Total", UI.money(q.total), UI.ACC, 24))
	var rest: int = Game.data.money - q.total
	if rest < 0: v.add_child(UI.label("Il te manque %s." % UI.money(-rest), 20, UI.BAD))
	else: v.add_child(UI.row("Il te restera", UI.money(rest), UI.DIM))
	var bt := [["Plus tard" if rest >= 0 else "Fermer", Callable()]]
	if rest >= 0: bt.append(["Réparer", func():
		Game.data.money -= q.total
		o.spent += q.total
		o.body = 1.0
		o.faults = []
		Game.save()
		done.call(), true])
	return UI.dialog(host, "Réparer la voiture", v, bt)

static func engine_for(o: Dictionary) -> EngineSim:
	var e := EngineSim.new(Build.from_dict(o.build).spec())
	for f in o.faults: e.add_fault(f.id, int(f.cyl), f.sev)
	return e
