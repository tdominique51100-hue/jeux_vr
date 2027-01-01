class_name Style
## Personnalisation d'une voiture : apparence (Build.look) et géométrie des trains (Build.setup). Tout est borné à la lecture.
const FINISH := {"vernis": ["Vernie", 0], "metal": ["Métallisée", 350], "nacre": ["Nacrée", 900], "satin": ["Satinée", 1200], "mat": ["Mate", 1400], "chrome": ["Chromée", 3200]}
const STRIPES := {"aucune": ["Aucune", 0], "double": ["Double bande", 380], "centrale": ["Bande centrale", 300], "decalee": ["Bande décalée", 300], "bas": ["Filets latéraux", 250], "biton": ["Bas de caisse peint", 650], "diagonale": ["Diagonales de course", 700]}
## Jantes forgées : nom, prix du jeu de quatre, masse gagnée par roue en kg.
const RIMS := {"origine": ["D'origine", 0, 0.0], "cinq": ["Cinq branches", 1100, 1.5], "double": ["Cinq branches doubles", 1350, 1.2], "dix": ["Dix bâtons", 1500, 2.0], "multi": ["Multibranches", 1700, 1.8], "turbine": ["Turbine", 1600, 0.8], "etoile": ["Étoile à six branches", 1200, 1.6], "rallye": ["Pleine à trous", 900, 0.5], "creuse": ["Jante creuse à déport", 2100, 0.6]}
const RIM_FINISH := {"satin": "Satinée", "poli": "Polie", "mat": "Mate", "bronze": "Brossée"}
const WINGS := {"gt": ["Aileron GT sur pieds", 0], "becquet": ["Becquet de malle", 260], "canard": ["Queue de canard", 420]}
const KIT := {"noir": "Noir satiné", "carbone": "Carbone", "caisse": "Couleur caisse"}
const LAMPS := {"origine": ["D'origine", 0], "blanc": ["Blanc froid", 180], "jaune": ["Jaune sélectif", 120], "xenon": ["Xénon bleuté", 240]}
const TRIMS := {"": "D'origine", "15161a": "Noir", "6a4a2c": "Cuir cognac", "8c8478": "Beige", "6b1116": "Rouge", "1c2c48": "Bleu nuit", "d8d4cc": "Blanc"}

static func look() -> Dictionary:
	return {"finish": "vernis", "flip": "", "roof": "", "hood": "", "stripe": "aucune", "stripe_c": "e8e8e4", "rim": "origine", "rim_d": 0.0, "rim_f": "satin", "caliper": "", "tint": 0.0,
		"lip": false, "skirt": false, "diff": false, "kit": "noir", "wing_s": "gt", "neon": "", "lamp": "origine", "trim": "", "glow": ""}

## clé : [valeur d'origine, mini, maxi, pas]
const SETUP := {"ride_f": [0.0, -60.0, 60.0, 5.0], "ride_r": [0.0, -60.0, 60.0, 5.0], "camber_f": [-0.5, -5.0, 1.0, 0.1], "camber_r": [-1.0, -5.0, 1.0, 0.1], "track_f": [0.0, 0.0, 50.0, 5.0], "track_r": [0.0, 0.0, 50.0, 5.0],
	"spring_f": [1.0, 0.7, 2.0, 0.05], "spring_r": [1.0, 0.7, 2.0, 0.05], "damp_f": [1.0, 0.5, 2.0, 0.05], "damp_r": [1.0, 0.5, 2.0, 0.05], "bar_f": [1.0, 0.0, 2.5, 0.1], "bar_r": [1.0, 0.0, 2.5, 0.1],
	"press_f": [2.3, 1.4, 3.4, 0.1], "press_r": [2.3, 1.4, 3.4, 0.1], "bias": [62.0, 45.0, 80.0, 1.0], "lock": [0.0, 0.0, 1.0, 0.05], "steer": [1.0, 0.7, 1.4, 0.05]}
static func setup() -> Dictionary:
	var o := {}
	for k in SETUP: o[k] = SETUP[k][0]
	return o

static func clean_look(d: Variant) -> Dictionary:
	var o := look()
	if not d is Dictionary: return o
	for k in o:
		if not d.has(k): continue
		var v = d[k]
		if o[k] is float and (v is int or v is float): o[k] = float(v)
		elif typeof(v) == typeof(o[k]): o[k] = v
	for k in ["flip", "roof", "hood", "stripe_c", "caliper", "neon", "trim", "glow"]: if o[k] != "" and not Color.html_is_valid(o[k]): o[k] = ""
	if o.stripe_c == "": o.stripe_c = "e8e8e4"
	for p in [["finish", FINISH], ["stripe", STRIPES], ["rim", RIMS], ["rim_f", RIM_FINISH], ["wing_s", WINGS], ["kit", KIT], ["lamp", LAMPS]]:
		if not (p[1] as Dictionary).has(o[p[0]]): o[p[0]] = (p[1] as Dictionary).keys()[0]
	o.rim_d = clampf(o.rim_d, -1.0, 3.0) if is_finite(o.rim_d) else 0.0
	o.tint = clampf(o.tint, 0.0, 1.0) if is_finite(o.tint) else 0.0
	return o

static func clean_setup(d: Variant) -> Dictionary:
	var o := setup()
	if d is Dictionary:
		for k in o: if d.has(k) and (d[k] is float or d[k] is int) and is_finite(d[k]): o[k] = clampf(d[k], SETUP[k][1], SETUP[k][2])
	return o

static func cost(l: Dictionary, s: Dictionary) -> int:
	var c: int = FINISH[l.finish][1] + STRIPES[l.stripe][1] + RIMS[l.rim][1] + WINGS[l.wing_s][1] + LAMPS[l.lamp][1]
	for k in [["roof", 450], ["hood", 400], ["caliper", 120], ["neon", 220], ["trim", 1900], ["glow", 90]]: if l[k[0]] != "": c += k[1]
	for k in [["lip", 380], ["skirt", 520], ["diff", 460]]: if l[k[0]]: c += k[1]
	if l.rim != "origine": c += int(maxf(l.rim_d, 0.0) * 160.0)
	if l.tint > 0.0: c += 320
	# des combinés réglables et des cales : on ne paie qu'une fois le jeu
	var o := setup()
	if ["ride_f", "ride_r", "spring_f", "spring_r", "damp_f", "damp_r"].any(func(k): return s[k] != o[k]): c += 1100
	if ["camber_f", "camber_r"].any(func(k): return s[k] != o[k]): c += 240
	if s.track_f > 0.0 or s.track_r > 0.0: c += 190
	if s.bar_f != 1.0 or s.bar_r != 1.0: c += 420
	if s.bias != o.bias: c += 260
	if s.lock > 0.0: c += 1250
	if s.steer != 1.0: c += 330
	return c

## Adhérence latérale d'un essieu selon son carrossage et sa pression : maximum vers -2,2° et 2,1 bar à froid.
static func bite(camber: float, press: float) -> float:
	var q := func(c: float, p: float) -> float: return 1.0 - 0.010 * pow(c + 2.2, 2.0) - 0.085 * pow(p - 2.1, 2.0)
	return q.call(camber, press) / q.call(-0.75, 2.3)

## Motricité et freinage : un fort carrossage réduit la bande de roulement posée au sol.
static func hold(camber: float, press: float) -> float: return 1.0 - 0.006 * pow(maxf(absf(camber) - 1.0, 0.0), 2.0) - 0.05 * absf(press - 2.3)

static func effect(k: String, b: Build) -> String:
	var s := b.setup
	match k:
		"camber_f", "camber_r", "press_f", "press_r":
			var e := k.right(1)
			return "tenue %s %+d %%" % ["avant" if e == "f" else "arrière", roundi((bite(s["camber_" + e], s["press_" + e]) - 1.0) * 100.0)]
	return ""
