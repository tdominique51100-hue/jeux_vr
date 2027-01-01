class_name Diagnostics
extends RefCounted
## Outils de mesure. Chaque outil lit l'état simulé ; aucun ne nomme la panne.
## Résultat : tableau de lignes {t: libellé, v: valeur mesurée, r: référence, s: 0 normal, 1 limite, 2 hors tolérance}

## id : nom, minutes, prix d'achat en campagne (0 = fourni), aide
const TOOLS := {
"ecoute": ["Écoute et observation", 5, 0, "Bruits, vibrations et couleur de la fumée."],
"visuel": ["Inspection visuelle", 10, 0, "Niveaux, traces et fuites visibles."],
"voltmetre": ["Multimètre 12 V", 5, 0, "Batterie au repos, au démarrage et en charge."],
"etincelle": ["Testeur d'étincelle", 10, 0, "Étincelle de chaque cylindre au démarreur."],
"bougies": ["Lecture des bougies", 20, 0, "Couleur des électrodes par cylindre."],
"obd": ["Valise de diagnostic", 5, 450, "Codes défaut et valeurs en direct."],
"compression": ["Compressiomètre", 30, 180, "Pression de chaque cylindre au démarreur."],
"fuites": ["Contrôleur de fuite cylindre", 35, 260, "Pourcentage de fuite, et où part l'air."],
"huile": ["Manomètre d'huile", 15, 120, "Pression réelle au ralenti et à 3 000 tr/min."],
"carburant": ["Manomètre de carburant", 15, 140, "Pression au repos et sous débit."],
"injection": ["Banc d'injecteurs", 30, 380, "Débit de chaque injecteur."],
"fumigene": ["Machine à fumée", 15, 520, "Fuites d'admission et de suralimentation."],
"depression": ["Dépressiomètre", 10, 60, "Pression au collecteur au ralenti."],
"gaz": ["Analyseur de gaz", 10, 850, "CO, HC, CO2, lambda et opacité."],
"refroid": ["Contrôle du refroidissement", 20, 160, "Tenue en pression, températures, CO2 dans l'eau."],
"calage": ["Contrôle du calage", 25, 220, "Avance à la lampe et repères de distribution."],
"echap": ["Contre-pression d'échappement", 15, 110, "Pression avant catalyseur à 2 500 tr/min."],
"turbo": ["Contrôle du turbo", 20, 90, "Jeu d'axe, tige de soupape et pression maxi."],
"actionneurs": ["Test des actionneurs", 10, 300, "Papillon, ralenti, EGR, déphaseur, volets."],
"isolement": ["Contrôleur d'isolement", 10, 480, "Isolement haute tension et phases."],
}

static func available(s: EngineSpec, id: String) -> bool:
	if s.is_ev(): return id in ["ecoute", "visuel", "voltmetre", "obd", "refroid", "isolement"]
	match id:
		"isolement": return false
		"etincelle", "bougies": return not s.is_diesel()
		"obd": return s.has_ecu() and s.year1 >= 1990
		"injection": return s.feed != "carbu"
		"depression": return not s.is_diesel()
		"refroid": return s.cooling == "eau"
		"turbo": return s.has_turbo()
		"echap": return Parts.exists(s, "catalyseur")
		"actionneurs": return s.has_ecu() or s.is_diesel()
	return true

static func _l(t: String, v: String, r: String, s: int) -> Dictionary: return {"t": t, "v": v, "r": r, "s": s}
static func _band(x: float, warn: float, bad: float) -> int:
	return 0 if x < warn else (1 if x < bad else 2)
static func _cyl(s: EngineSpec, i: int) -> String: return ("Rotor %d" if s.is_rotary() else "Cylindre %d") % (i + 1)

## Fait tourner une copie du moteur dans une situation donnée. Rend la copie.
static func probe(e: EngineSim, n: float, pedal: float, temp := 90.0, secs := 1.4) -> EngineSim:
	var c := EngineSim.new(e.spec)
	c.faults = e.faults.duplicate(true)
	c.tune = e.tune
	c.refresh_faults()
	c.ignition = true
	c.wear_on = false
	c.heat_speed = 0.0
	c.t_cool = temp; c.t_oil = temp
	c.oil_l = e.oil_l; c.cool_l = e.cool_l; c.soc = maxf(e.soc, 0.6)
	c.trim = e.trim
	c.fuel_rail = c.fx.fuel_p
	c.pedal = pedal
	if n > 0.0:
		c.hold_rpm = n
		for i in int(secs * 240.0):
			c.running = true
			c.step(EngineSim.DT)
	return c

## Fonctionnement libre au ralenti, moteur chaud. Rend [sim, régime mini, régime maxi].
static func idle_probe(e: EngineSim) -> Array:
	var c := probe(e, -1.0, 0.0)
	c.hold_rpm = -1.0
	c.rpm = e.spec.idle * 1.3
	c.running = true
	for i in 240 * 2: c.step(EngineSim.DT)
	var lo := 1e9
	var hi := 0.0
	for i in 240:
		c.step(EngineSim.DT)
		lo = minf(lo, c.rpm); hi = maxf(hi, c.rpm)
	return [c, lo, hi]

static func run(e: EngineSim, id: String) -> Array[Dictionary]:
	var s := e.spec
	var x := e.fx
	var out: Array[Dictionary] = []
	match id:
		"ecoute": _listen(e, out)
		"visuel":
			if not s.is_ev():
				out.append(_l("Niveau d'huile", "%d %%" % (e.oil_l * 100), "80 à 100 %", _band(1.0 - e.oil_l, 0.21, 0.36)))
				out.append(_l("Sous le moteur", "Flaque noire, ça coule en continu" if x.oil_leak > 20.0 else "Traces d'huile fraîche" if x.oil_leak > 1.0 else ("Suintement gras" if x.oil_leak > 0.1 else "Sec"), "Sec", 2 if x.oil_leak > 1.0 else (1 if x.oil_leak > 0.1 else 0)))
			if s.cooling == "eau" and not s.is_ev():
				out.append(_l("Niveau de liquide", "%d %%" % (e.cool_l * 100), "80 à 100 %", _band(1.0 - e.cool_l, 0.21, 0.36)))
				out.append(_l("Durites et raccords", "Dépôts séchés, humidité" if x.cool_leak > 5.0 else "Propres", "Propres", 2 if x.cool_leak > 5.0 else 0))
				out.append(_l("Bouchon d'huile", "Mayonnaise beige" if x.gasket > 0.3 else "Propre", "Propre", 2 if x.gasket > 0.3 else 0))
			if s.has_turbo():
				out.append(_l("Durites de turbo", "Film d'huile et éraflure" if x.boost_leak > 0.1 else "Sèches", "Sèches", 1 if x.boost_leak > 0.1 else 0))
			if Parts.exists(s, "allumeur"):
				out.append(_l("Tête d'allumeur", "Plots charbonnés" if _has(e, "allumeur") else "Plots propres", "Propres", 2 if _has(e, "allumeur") else 0))
			if s.is_ev():
				out.append(_l("Câbles orange", "Gaine marquée, trace d'humidité" if x.isolation < 500 else "Intacts", "Intacts", 2 if x.isolation < 500 else 0))
				out.append(_l("Voyants", "Tortue" if x.inverter < 0.9 else ("Batterie" if x.battery < 0.5 else "Aucun"), "Aucun", 1 if x.inverter < 0.9 or x.battery < 0.5 else 0))
		"voltmetre":
			var ocv := 11.55 + 1.2 * e.soc
			out.append(_l("Tension au repos", "%.1f V" % ocv, "12,4 à 12,8 V", _band(12.75 - ocv, 0.4, 0.75)))
			var r := 0.011 / maxf(x.battery, 0.08)
			if s.is_ev():
				out.append(_l("Tension sous charge", "%.1f V" % (ocv - 40.0 * r), "plus de 11,5 V", _band(12.7 - (ocv - 40.0 * r), 1.0, 1.4)))
			else:
				var amps := (90.0 + clampf(e.starter_t0 * 1.4, 60.0, 420.0) * 0.6) * (1.0 if x.starter > 0.6 else 1.6)
				var vs := maxf(ocv - amps * r, 4.0)
				out.append(_l("Tension au démarreur", "%.1f V" % vs, "plus de 9,6 V", _band(13.0 - vs, 3.3, 3.8)))
				out.append(_l("Courant du démarreur", "%d A" % (amps if vs > 8.0 else 30.0), "%d A environ" % (90.0 + clampf(e.starter_t0 * 1.4, 60.0, 420.0) * 0.6), 2 if x.starter < 0.6 or vs <= 8.0 else 0))
				var va := 13.1 + 1.2 * x.alt if x.alt > 0.3 else ocv - 0.3
				out.append(_l("Tension moteur tournant", "%.1f V" % va, "13,8 à 14,5 V", _band(14.4 - va, 0.6, 1.0)))
		"etincelle":
			for i in s.cyl:
				var sp := x.spark[i] if x.crank_signal or not s.has_ecu() else 0.0
				# une bougie morte se voit ici comme une bobine morte : il faut permuter
				var v := "Bleue et franche" if sp > 0.9 else ("Jaune et faible" if sp > 0.05 else "Absente")
				out.append(_l(_cyl(s, i), v, "Bleue et franche", 0 if sp > 0.9 else (1 if sp > 0.05 else 2)))
			for f in e.faults:
				if f.id == "bougie_hs": out.append(_l("Bougie permutée depuis le n°%d" % (f.cyl + 1), "Le raté suit la bougie", "-", 1))
				if f.id == "bobine_hs": out.append(_l("Bougie permutée depuis le n°%d" % (f.cyl + 1), "Le raté reste sur le cylindre", "-", 1))
		"bougies":
			var c := probe(e, 2500.0, 0.3)
			for i in s.cyl:
				var v := "Électrode brun clair"
				var k := 0
				if x.spark[i] < 0.5: v = "Mouillée de carburant"; k = 2
				elif x.comp[i] < 0.6 and x.oil_burn < 0.3: v = "Encrassée, culot humide"; k = 2
				elif x.gasket > 0.3 and x.comp[i] < 0.9: v = "Lavée, presque blanche"; k = 2
				elif x.oil_burn > 0.3 and (x.comp[i] < 0.9 or x.turbo_noise > 0.5): v = "Noire et grasse"; k = 2
				elif c.lam / x.inj[i] < 0.8: v = "Noire et sèche"; k = 2
				elif c.lam / x.inj[i] > 1.2: v = "Blanche, mélange pauvre"; k = 2
				out.append(_l(_cyl(s, i), v, "Brun clair", k))
		"obd": _obd(e, out)
		"compression":
			var ref := 1.35 * s.cr if not s.is_diesel() else 1.45 * s.cr
			if s.is_rotary(): ref = 8.2
			for i in s.cyl:
				var p := ref * x.comp[i] * (1.0 - 0.012 * absf(x.cam_offset)) * (1.0 if x.starter > 0.6 else 0.8) * (1.0 + 0.015 * sin(i * 7.3))
				out.append(_l(_cyl(s, i), "%.1f bar" % p, "%.1f bar, écart maxi 1,5" % ref, _band(1.0 - p / ref, 0.12, 0.22)))
			if x.oil_burn > 0.3 and not s.is_rotary():
				for i in s.cyl:
					if x.comp[i] < 0.9: out.append(_l(_cyl(s, i) + ", huile ajoutée", "%.1f bar" % (ref * lerpf(x.comp[i], 1.0, 0.7)), "Doit peu changer", 1))
		"fuites":
			for i in s.cyl:
				var leak := 5.0 + (1.0 - x.comp[i]) * 92.0
				var where := "-"
				if x.comp[i] < 0.95:
					if x.valves_dead: where = "Souffle à l'admission et à l'échappement"
					elif x.gasket > 0.3: where = "Bulles dans le vase d'expansion" if s.cooling == "eau" else "Souffle entre cylindres"
					elif x.oil_burn > 0.3: where = "Souffle par le bouchon d'huile"
					else: where = "Souffle à l'échappement"
				out.append(_l(_cyl(s, i), "%d %%" % leak + ("" if where == "-" else ", " + where.to_lower()), "moins de 15 %", _band(leak, 15.0, 25.0)))
		"huile":
			var a := probe(e, s.idle, 0.0)
			var b := probe(e, minf(3000.0, s.redline * 0.7), 0.2)
			out.append(_l("Au ralenti, à chaud", "%.1f bar" % a.oil_bar, "plus de 1,2 bar", 0 if a.oil_bar > 1.2 else (1 if a.oil_bar > 0.8 else 2)))
			out.append(_l("À %d tr/min" % b.hold_rpm, "%.1f bar" % b.oil_bar, "3,5 à 5,0 bar", 0 if b.oil_bar > 3.4 else (1 if b.oil_bar > 2.6 else 2)))
			var cold := probe(e, minf(3000.0, s.redline * 0.7), 0.2, 15.0)
			out.append(_l("À froid, même régime", "%.1f bar" % cold.oil_bar, "4,0 à 5,5 bar", 0 if cold.oil_bar > 3.8 else 2))
			out.append(_l("Huile vidangée", "Paillettes de bronze" if x.oil_clear > 2.0 else ("Débris noirs dans la crépine" if _has(e, "crepine") else "Propre"), "Propre", 2 if x.oil_clear > 2.0 or _has(e, "crepine") else 0))
		"carburant":
			var nom: float = {"carbu": 0.25, "mpi": 3.0, "di": 120.0, "rail": 1350.0, "pompe": 700.0}[s.feed]
			var fmt := "%.2f bar" if nom < 1.0 else ("%.1f bar" if nom < 20.0 else "%.0f bar")
			out.append(_l("Pression au ralenti", fmt % (nom * x.fuel_p), fmt % nom, _band(1.0 - x.fuel_p, 0.08, 0.2)))
			var under := nom * minf(x.fuel_p, x.fuel_flow)
			out.append(_l("Pression à plein débit", fmt % under, fmt % nom, _band(1.0 - under / nom, 0.1, 0.25)))
			var before := 1.0
			if _has(e, "filtre_carburant"): before = 1.3
			if _has(e, "pompe_essence"): before = 0.55
			out.append(_l("Alimentation avant filtre", "%d %%" % (before * 100), "95 à 105 %", _band(absf(before - 1.0), 0.06, 0.2)))
		"injection":
			for i in s.cyl:
				var q := 100.0 * x.inj[i] * (1.0 + 0.012 * sin(i * 5.1))
				out.append(_l(_cyl(s, i), "%d ml" % q, "95 à 105 ml", _band(absf(q - 100.0), 6.0, 15.0)))
		"fumigene":
			out.append(_l("Collecteur d'admission", "Fumée au joint" if x.air_leak > 0.2 else "Étanche", "Étanche", 2 if x.air_leak > 0.2 else 0))
			if s.has_turbo(): out.append(_l("Circuit de suralimentation", "Fumée à une durite" if x.boost_leak > 0.1 else "Étanche", "Étanche", 2 if x.boost_leak > 0.1 else 0))
		"depression":
			var ip := idle_probe(e)
			var c: EngineSim = ip[0]
			if not c.running: out.append(_l("Collecteur au ralenti", "Le moteur cale", "25 à 45 kPa", 2))
			else:
				out.append(_l("Collecteur au ralenti", "%d kPa" % c.map_kpa, "25 à 45 kPa", _band(c.map_kpa, 47.0, 56.0)))
				var sh := 0.0
				for m in c.misfire: sh = maxf(sh, m)
				out.append(_l("Aiguille", "Bat régulièrement" if sh > 0.2 else ("Flotte" if ip[2] - ip[1] > s.idle * 0.12 else "Stable"), "Stable", 2 if sh > 0.2 else 0))
		"gaz": _gas(e, out)
		"refroid":
			if s.is_ev():
				out.append(_l("Débit de la pompe", "%d %%" % (x.cool_pump * 100), "90 à 100 %", _band(1.0 - x.cool_pump, 0.1, 0.3)))
			else:
				var drop := x.cool_leak * 0.09
				out.append(_l("Chute de pression en 5 min", "%.2f bar" % drop, "moins de 0,10 bar", _band(drop, 0.1, 0.2)))
				out.append(_l("CO2 dans le vase d'expansion", "Réactif jaune" if x.gasket > 0.2 else "Réactif bleu", "Bleu", 2 if x.gasket > 0.2 else 0))
				var op := x.thermostat
				out.append(_l("Thermostat dans l'eau chaude", "Ouvre à 88 °C" if op < 0.0 else ("Reste ouvert" if op > 0.5 else "Reste fermé"), "Ouvre vers 88 °C", 0 if op < 0.0 else 2))
				out.append(_l("Circulation dans le vase", "Franche" if x.cool_pump > 0.7 else "Aucune", "Franche", 0 if x.cool_pump > 0.7 else 2))
			out.append(_l("Ventilateur alimenté en direct", "Tourne" if x.fan > 0.5 else "Ne tourne pas", "Tourne", 0 if x.fan > 0.5 else 2))
			out.append(_l("Radiateur, écart de température", "Uniforme" if x.rad > 0.7 else "Zones froides", "Uniforme", 0 if x.rad > 0.7 else 2))
		"calage":
			if not s.is_diesel():
				var adv := 10.0 + x.ign_offset
				out.append(_l("Avance au ralenti", "%d°" % adv, "8 à 12°", _band(absf(adv - 10.0), 3.0, 6.0)))
			if Parts.exists(s, "distribution"):
				out.append(_l("Repères de distribution", "Vilebrequin tourne, arbre à cames fixe" if x.valves_dead else ("Décalage de %d°" % x.cam_offset if x.cam_offset > 3.0 else "Alignés"), "Alignés", 2 if x.valves_dead or x.cam_offset > 3.0 else 0))
			else: out.append(_l("Repères mécaniques", "Alignés", "Alignés", 0))
		"echap":
			var p := 0.08 + 0.9 * x.exh_block
			out.append(_l("Pression avant catalyseur", "%.2f bar" % p, "moins de 0,20 bar", _band(p, 0.2, 0.35)))
		"turbo":
			out.append(_l("Jeu d'axe de turbine", "0,45 mm, roue marquée" if x.turbo_eff < 0.6 else "0,05 mm", "moins de 0,10 mm", 2 if x.turbo_eff < 0.6 else 0))
			out.append(_l("Tige de soupape de décharge", "Ne bouge pas, reste ouverte" if x.wg_leak > 0.3 else "Course libre", "Course libre", 2 if x.wg_leak > 0.3 else 0))
			var c := probe(e, maxf(s.nm_rpm, s.redline * 0.55), 1.0, 90.0, 2.2)
			var ref := c._lut(c.bst_t, c.hold_rpm)
			out.append(_l("Pression à %d tr/min" % c.hold_rpm, "%.2f bar" % c.boost_bar, "%.2f bar" % ref, _band(1.0 - c.boost_bar / maxf(ref, 0.01), 0.12, 0.3)))
		"actionneurs":
			if Parts.exists(s, "papillon"): out.append(_l("Papillon, pédale à fond", "%d %%" % (x.throttle_max * 100), "95 à 100 %", _band(1.0 - x.throttle_max, 0.06, 0.2)))
			if Parts.exists(s, "ralenti"): out.append(_l("Régulateur de ralenti", "%d %% de débit" % ((1.0 - x.idle_block * 0.92) * 100), "90 à 100 %", _band(x.idle_block, 0.12, 0.3)))
			if Parts.exists(s, "egr"): out.append(_l("Vanne EGR commandée fermée", "Reste ouverte" if x.egr > 0.05 else "Fermée", "Fermée", 2 if x.egr > 0.05 else 0))
			if Parts.exists(s, "vvt"): out.append(_l("Déphaseur commandé de 0 à 30°", "Reste à 0°" if x.vvt_dead else "0 à 30°", "0 à 30°", 2 if x.vvt_dead else 0))
			if s.is_diesel() and s.valves > 2: out.append(_l("Volets d'admission", "Bloqués" if x.swirl > 0.3 else "Libres", "Libres", 2 if x.swirl > 0.3 else 0))
			if s.is_diesel(): out.append(_l("Préchauffage", "%.0f A" % (4.0 + 60.0 * x.glow), "55 à 70 A", _band(1.0 - x.glow, 0.15, 0.3)))
			if out.is_empty(): out.append(_l("Actionneurs", "Aucun à commander", "-", 0))
		"isolement":
			out.append(_l("Isolement haute tension", "%d kΩ" % x.isolation, "plus de 500 kΩ", 0 if x.isolation > 500.0 else 2))
			out.append(_l("Signal de position rotor", "Sinus et cosinus propres" if x.resolver else "Pas de signal", "Propres", 0 if x.resolver else 2))
			out.append(_l("Courant de phase maxi", "%d %%" % (x.inverter * 100), "95 à 100 %", _band(1.0 - x.inverter, 0.06, 0.2)))
	return out

static func _has(e: EngineSim, id: String) -> bool:
	for f in e.faults:
		if f.id == id: return true
	return false

static func _listen(e: EngineSim, out: Array[Dictionary]) -> void:
	var s := e.spec
	var x := e.fx
	if s.is_ev():
		out.append(_l("Prêt à rouler", "Non" if x.isolation < 500 or x.battery < 0.5 or not x.resolver else "Oui", "Oui", 2 if x.isolation < 500 or x.battery < 0.5 or not x.resolver else 0))
		out.append(_l("Bruit en rotation", "Ronflement grave" if x.ev_bearing > 0.3 else "Sifflement léger", "Sifflement léger", 2 if x.ev_bearing > 0.3 else 0))
		return
	# essai de démarrage à froid
	var c := EngineSim.new(s)
	c.faults = e.faults.duplicate(true)
	c.refresh_faults()
	c.soc = e.soc; c.oil_l = e.oil_l; c.cool_l = e.cool_l
	c.ignition = true; c.wear_on = false
	for i in 480: c.step(EngineSim.DT)
	c.starter = true
	var crank := 0.0
	var time := 0.0
	var click := false
	while time < 7.0 and not c.running:
		c.step(EngineSim.DT)
		time += EngineSim.DT
		if time > 0.5 and time < 0.6: crank = c.rpm
		click = click or c.clicking
	out.append(_l("Démarreur", "Claquements" if click else ("Lent" if crank < 130.0 and not c.running else ("Rapide, sans résistance" if x.valves_dead else "Régulier")), "Régulier", 2 if click or crank < 130.0 and not c.running else (2 if x.valves_dead else 0)))
	out.append(_l("Démarrage à froid", "Ne démarre pas" if not c.running else ("En %.1f s" % time), "moins de 2 s", 2 if not c.running else _band(time, 2.0, 4.0)))
	var ip := idle_probe(e)
	c = ip[0]
	if c.running:
		out.append(_l("Ralenti", "%d à %d tr/min" % [ip[1], ip[2]], "%d tr/min" % s.idle, 2 if ip[1] < s.idle * 0.78 or ip[2] > s.idle * 1.3 else 0))
		var mf := 0.0
		for m in c.misfire: mf = maxf(mf, m)
		out.append(_l("Vibrations", "Un raté régulier" if mf > 0.25 else "Aucune", "Aucune", 2 if mf > 0.25 else 0))
	else: out.append(_l("Ralenti", "Cale", "%d tr/min" % s.idle, 2))
	var noise := "Aucun"
	var k := 0
	if x.bottom_noise > 0.3: noise = "Cognement sourd en bas moteur"; k = 2
	elif x.turbo_noise > 0.3: noise = "Sifflement de sirène"; k = 2
	elif x.top_noise > 0.3: noise = "Claquement métallique en haut"; k = 2
	elif x.boost_leak > 0.2: noise = "Souffle en charge"; k = 2
	elif x.air_leak > 0.4: noise = "Sifflement à l'admission"; k = 2
	out.append(_l("Bruits anormaux", noise, "Aucun", k))
	var full := probe(e, s.redline * 0.7, 1.0)
	var sm := full.smoke
	var col := "Incolore"
	if sm.z > 0.3: col = "Blanche, odeur sucrée"
	elif sm.y > 0.2: col = "Bleue"
	elif sm.x > 0.45: col = "Noire"
	out.append(_l("Fumée à l'accélération", col, "Incolore", 0 if col == "Incolore" else 2))
	var ref := full._lut(full.tq_ref, full.hold_rpm)
	var pc := 100.0 * full.torque / ref
	out.append(_l("Poussée ressentie", "Franche" if pc > 90.0 else ("Molle" if pc > 60.0 else "Très faible"), "Franche", 0 if pc > 90.0 else (1 if pc > 80.0 else 2)))

static func _obd(e: EngineSim, out: Array[Dictionary]) -> void:
	var s := e.spec
	var codes := {}
	for f in e.faults:
		for c: String in FaultDB.F[f.id][3]:
			if c == "P035x" and s.year1 < 2000: continue
			codes[c.replace("x", ("%X" % (f.cyl + 1)))] = true
			if FaultDB.F[f.id][3].size() > 1 and c == "P030x" and f.id in ["joint_culasse"]: break
	var has_cat := codes.keys()
	has_cat.sort()
	for c in has_cat: out.append(_l("Code " + c, code_text(c), "Aucun", 2))
	if codes.is_empty(): out.append(_l("Codes défaut", "Aucun", "Aucun", 0))
	if s.is_ev():
		out.append(_l("Puissance disponible", "%d %%" % (e.fx.inverter * 100), "100 %", _band(1.0 - e.fx.inverter, 0.05, 0.2)))
		return
	var c := probe(e, 2500.0, 0.25)
	if not s.is_diesel():
		var err := 0.0
		if e.fx.o2_dead: err = 24.0
		else:
			var meas := e.fx.maf * (1.0 - clampf(e.fx.air_leak * 0.12, 0.0, 0.5)) * minf(1.0, sqrt(e.fx.fuel_p))
			err = clampf((1.0 / meas - 1.0) * 100.0, -25.0, 25.0)
			var mean := 0.0
			for v in e.fx.inj: mean += v
			mean /= s.cyl
			err -= (mean - 1.0) * 60.0
		out.append(_l("Correction de richesse", "%+d %%" % err, "-8 à +8 %", _band(absf(err), 8.5, 15.0)))
	var real := c.air_gps
	out.append(_l("Débit d'air à 2 500 tr/min", "%.1f g/s" % (real * e.fx.maf), "%.1f g/s estimés" % real, _band(1.0 - e.fx.maf, 0.08, 0.2)))
	var temp := stable_temp(e)
	out.append(_l("Température d'eau stabilisée", "%d °C" % temp, "85 à 102 °C", _temp_state(temp)))
	if s.is_boosted():
		var b := probe(e, maxf(s.nm_rpm, s.redline * 0.5), 1.0, 90.0, 2.2)
		out.append(_l("Suralimentation mesurée", "%.2f bar" % b.boost_bar, "%.2f bar demandés" % b._lut(b.bst_t, b.hold_rpm), _band(1.0 - b.boost_bar / maxf(b._lut(b.bst_t, b.hold_rpm), 0.01), 0.12, 0.3)))

static func _temp_state(t: float) -> int:
	if t < 78.0 or t > 112.0: return 2
	return 1 if t > 105.0 else 0

## Température d'équilibre au ralenti prolongé puis à mi-charge (la plus défavorable).
static func stable_temp(e: EngineSim) -> float:
	var c := probe(e, e.spec.redline * 0.42, 0.22, 88.0, 0.3)
	c.heat_speed = 160.0
	c.airflow = 1.0 if e.fx.fan < 0.5 else 8.0
	for i in 240 * 3:
		c.running = true
		c.step(EngineSim.DT)
	return c.t_cool

static func _gas(e: EngineSim, out: Array[Dictionary]) -> void:
	var s := e.spec
	var c := probe(e, 2500.0, 0.25)
	if s.is_diesel():
		var f := probe(e, s.redline * 0.7, 1.0)
		var k := 0.4 + 3.6 * f.smoke.x + 1.0 * f.smoke.y
		out.append(_l("Opacité", "%.1f m-1" % k, "moins de 1,5", _band(k, 1.5, 2.4)))
		out.append(_l("CO2 ouvert à l'admission", "%d %%" % (e.fx.egr * 45.0), "0 % pleine charge", _band(e.fx.egr, 0.03, 0.1)))
		return
	var mf := 0.0
	var rich := 0.0
	for i in s.cyl:
		mf += c.misfire[i] / s.cyl
		rich = maxf(rich, e.fx.inj[i] - 1.0)
	var lam := c.lam
	if not e.fx.o2_dead and s.feed != "carbu": lam = clampf(lam, 0.97, 1.35)
	var ref_co := 0.3 if s.year0 >= 1993 else 3.0
	var co := (0.15 if s.year0 >= 1993 else 1.5) + maxf(1.0 - lam, 0.0) * 28.0 + rich * 3.0
	out.append(_l("Lambda", "%.2f" % lam, "0,97 à 1,03" if s.feed != "carbu" else "0,90 à 1,05", _band(absf(lam - 1.0), 0.045 if s.feed != "carbu" else 0.15, 0.17)))
	out.append(_l("CO", "%.1f %%" % co, "moins de %.1f %%" % ref_co, 0 if co < ref_co else 2))
	out.append(_l("HC", "%d ppm" % (60 + 2400 * mf + 700 * e.fx.oil_burn), "moins de 200 ppm", _band(60 + 2400 * mf + 700 * e.fx.oil_burn, 200, 400)))

static func code_text(c: String) -> String:
	if c.begins_with("P030"): return "Ratés d'allumage, cylindre %d" % c.substr(4).hex_to_int()
	if c.begins_with("P020"): return "Circuit d'injecteur, cylindre %d" % c.substr(4).hex_to_int()
	if c.begins_with("P035"): return "Circuit primaire de bobine %d" % c.substr(4).hex_to_int()
	return {"P0172": "Mélange trop riche", "P0171": "Mélange trop pauvre", "P0087": "Pression de rampe trop basse",
		"P0217": "Surchauffe moteur", "P0016": "Corrélation vilebrequin / arbre à cames", "P0340": "Signal d'arbre à cames",
		"P0011": "Position d'arbre à cames", "P0524": "Pression d'huile trop basse", "P0128": "Température d'eau trop basse",
		"P0480": "Commande de ventilateur", "P0562": "Tension système basse", "P0335": "Signal de régime absent",
		"P0101": "Débit d'air incohérent", "P0131": "Signal de sonde lambda bas", "P0505": "Régulation de ralenti",
		"P2111": "Papillon, position incohérente", "P0299": "Suralimentation insuffisante", "P0401": "Recyclage des gaz, débit incorrect",
		"P0420": "Efficacité du catalyseur", "P0380": "Circuit de préchauffage", "P2015": "Position des volets d'admission",
		"P0325": "Circuit de capteur de cliquetis", "P0A78": "Onduleur, performance", "P0A3F": "Capteur de position moteur",
		"P0AA6": "Défaut d'isolement haute tension"}.get(c, "Défaut inconnu")

## Contrôle final : le moteur est-il redevenu sain ? Rend {ok, lignes}.
static func validate(e: EngineSim) -> Dictionary:
	var lines: Array[Dictionary] = []
	var good := e.can_run() == ""
	for id in ["ecoute", "obd", "voltmetre", "refroid", "huile"]:
		if id != "ecoute" and not available(e.spec, id): continue
		if e.spec.is_ev() and id == "huile": continue
		for l in run(e, id):
			if l.s == 2:
				lines.append(l)
	if e.spec.is_ev() == false and e.spec.is_diesel() == false:
		for l in run(e, "gaz"):
			if l.s == 2: lines.append(l)
	return {"ok": good and lines.is_empty() and e.faults.is_empty(), "lines": lines}
