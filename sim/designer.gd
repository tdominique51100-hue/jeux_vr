class_name Designer
extends RefCounted
## Bureau d'études : à partir de cotes et de choix techniques, prédit couple, puissance, masse, tenue, coût et consommation,
## puis produit une fiche EngineSpec utilisable partout dans le jeu.
# nom : [architecture, cylindres, angle, ordre d'allumage, équilibre naturel 0 à 1]
const LAYOUTS := {
	"3 en ligne": ["I", 3, 0, "1-3-2", 0.55], "4 en ligne": ["I", 4, 0, "1-3-4-2", 0.70], "5 en ligne": ["I", 5, 0, "1-2-4-5-3", 0.70],
	"6 en ligne": ["I", 6, 0, "1-5-3-6-2-4", 1.0], "V6 à 60°": ["V", 6, 60, "1-4-2-5-3-6", 0.75], "V6 à 90°": ["V", 6, 90, "1-4-3-6-2-5", 0.60],
	"V8 à 90°": ["V", 8, 90, "1-5-4-8-6-3-7-2", 0.92], "V10 à 90°": ["V", 10, 90, "1-6-5-10-2-7-3-8-4-9", 0.72],
	"V12 à 60°": ["V", 12, 60, "1-7-5-11-3-9-6-12-2-8-4-10", 1.0], "4 à plat": ["F", 4, 180, "1-3-2-4", 0.85], "6 à plat": ["F", 6, 180, "1-6-2-4-3-5", 1.0],
	"W16": ["W", 16, 90, "1-14-9-4-7-12-15-6-13-8-3-16-11-2-5-10", 0.95]}
const TRAINS := {"Culbuté 2 soupapes": ["Culbuté", 2], "SACT 2 soupapes": ["SACT", 2], "DACT 4 soupapes": ["DACT", 4], "DACT 5 soupapes": ["DACT", 5]}
const FEEDS := {"Carburateur": "carbu", "Injection indirecte": "mpi", "Injection directe": "di"}
const FEEDS_D := {"Pompe mécanique": "pompe", "Rail haute pression": "rail"}
const BOOSTS := {"Atmosphérique": "atmo", "Turbo": "turbo", "Multi-turbo": "biturbo", "Compresseur": "compresseur"}
# nom : [vitesse de piston maxi m/s, pression moyenne maxi bar, coût par cylindre, allègement]
const GUTS := {"Fonte et acier coulé": [20.5, 19.0, 60.0, 0.0], "Acier forgé": [25.0, 30.0, 190.0, 0.03], "Titane et forgé course": [28.5, 38.0, 720.0, 0.08]}
const BLOCKS := {"Fonte": [1.0, 1.12, 1.0], "Aluminium": [0.72, 1.0, 1.7]}

static func defaults() -> Dictionary:
	return {"name": "Mon moteur", "layout": "4 en ligne", "bore": 84.0, "stroke": 88.0, "cr": 10.5, "train": "DACT 4 soupapes", "diesel": false,
		"feed": "Injection indirecte", "air": "Atmosphérique", "boost": 0.8, "cams": 0.35, "redline": 7000.0, "guts": "Fonte et acier coulé", "block": "Aluminium", "cover": 0}

## Remet chaque choix dans ses bornes : une sauvegarde abîmée ne doit jamais bloquer.
static func clean(d: Dictionary) -> Dictionary:
	var o := defaults()
	for k in o:
		if d.has(k) and (typeof(d[k]) == typeof(o[k]) or typeof(o[k]) in [TYPE_FLOAT, TYPE_INT] and typeof(d[k]) in [TYPE_FLOAT, TYPE_INT]): o[k] = d[k]
	for p in [["layout", LAYOUTS], ["train", TRAINS], ["air", BOOSTS], ["guts", GUTS], ["block", BLOCKS]]:
		if not (p[1] as Dictionary).has(o[p[0]]): o[p[0]] = defaults()[p[0]]
	var fd: Dictionary = FEEDS_D if o.diesel else FEEDS
	if not fd.has(o.feed): o.feed = fd.keys()[1]
	o.bore = clampf(o.bore, 60, 115); o.stroke = clampf(o.stroke, 50, 120)
	o.cr = clampf(o.cr, 14.5, 23.0) if o.diesel else clampf(o.cr, 7.0, 14.0)
	o.redline = clampf(o.redline, 3500, 5500) if o.diesel else clampf(o.redline, 4500, 10500)
	o.boost = clampf(o.boost, 0.2, 2.5); o.cams = clampf(o.cams, 0, 1)
	return o

static func litres(d: Dictionary) -> float: return PI / 4.0 * d.bore * d.bore * d.stroke * LAYOUTS[d.layout][1] * 1e-6

## Calcul complet. Rend toutes les grandeurs et la liste des remarques de l'ingénieur.
static func compute(raw: Dictionary) -> Dictionary:
	var d := clean(raw)
	var lay: Array = LAYOUTS[d.layout]
	var tr: Array = TRAINS[d.train]
	var g: Array = GUTS[d.guts]
	var bl: Array = BLOCKS[d.block]
	var cyl: int = lay[1]
	var v := litres(d) * 0.001
	var boosted: bool = d.air != "Atmosphérique"
	var b: float = d.boost if boosted else 0.0
	var four: bool = tr[1] > 2
	var cams: float = d.cams if not d.diesel else 0.0
	# régime de puissance : les soupapes limitent la vitesse d'air, donc la vitesse de piston utile
	var sp := {"Culbuté": 15.2, "SACT": 14.6, "DACT": 16.9}[tr[0]] as float + cams * (6.3 if four else 4.2) + (0.3 if tr[1] == 5 else 0.0)
	sp *= pow(d.bore / d.stroke, 0.18)
	if boosted and d.air != "Compresseur": sp *= 0.93
	if d.diesel: sp = 11.9 if d.feed != "Pompe mécanique" else 10.6
	var hp_rpm: float = minf(sp * 30000.0 / d.stroke, d.redline * 0.965)
	var tuned: float = hp_rpm / (sp * 30000.0 / d.stroke)
	# remplissage, rendement et cliquetis
	var ve: float = (0.985 if four else 0.90) + cams * (0.09 if four else 0.06) + {"carbu": -0.05, "mpi": 0.0, "di": 0.025, "pompe": 0.0, "rail": 0.0}[(FEEDS_D if d.diesel else FEEDS)[d.feed]]
	var eta: float = (0.74 if d.diesel else 0.71) * (1.0 - pow(d.cr, -0.35))
	var t_in := 298.0 + 26.0 * b
	var rho := 101.3 * (1.0 + b) / (0.287 * t_in)
	var q := 2.95e6 / 1.32 if d.diesel else 2.96e6 * 1.04
	if d.feed == "Pompe mécanique": q *= 0.84     # débit limité pour ne pas fumer
	var limit: float = 11.9 + (0.9 if d.feed == "Injection directe" else 0.0) + (0.35 if four else 0.0) - (d.bore - 80.0) * 0.022
	var stress: float = d.cr * pow(1.0 + b, 0.42)
	var knock := maxf(stress - limit, 0.0) if not d.diesel else 0.0
	var retard := clampf(1.0 - 0.055 * knock, 0.45, 1.0)
	var sp_t := sp * (0.42 if boosted and d.air != "Compresseur" else 0.70)
	if d.diesel: sp_t = sp * 0.50
	var pmax := 1.013 * (1.0 + b) * pow(d.cr, 1.25) * 2.4
	var fr := func(s: float) -> float: return 0.33 + 0.0035 * pmax + 0.05 * s + 0.0016 * s * s + 0.15
	var bm_t: float = (ve * rho * q * eta * retard * 1e-5 - fr.call(sp_t)) * (1.0 - 0.045 * float(d.air == "Compresseur"))
	# haut de la courbe : le remplissage retombe
	var drop := 0.86 if not boosted else 0.80
	if d.diesel: drop = 0.70
	# rupteur trop bas : le remplissage n'a pas eu le temps de retomber
	drop = lerpf(1.0, drop, clampf((sp * tuned - sp_t) / maxf(sp - sp_t, 0.1), 0.0, 1.0))
	var bm_p: float = (ve * drop * rho * q * eta * retard * 1e-5 - fr.call(sp * tuned) * 0.92)
	bm_t = maxf(bm_t, 1.5); bm_p = clampf(bm_p, 1.0, bm_t * 0.985)
	var nm := bm_t * 1e5 * v / (4.0 * PI)
	var nm_p := bm_p * 1e5 * v / (4.0 * PI)
	var hp := nm_p * hp_rpm * TAU / 60.0 / 735.49875
	var nm_rpm: float = clampf(sp_t * 30000.0 / d.stroke, 1300.0, hp_rpm * 0.92)
	# tenue mécanique
	var sp_r: float = 2.0 * d.stroke * 0.001 * d.redline / 60.0
	var k_speed: float = sp_r / (g[0] as float)
	var k_load: float = bm_t / (g[1] as float) * (1.0 if d.block == "Fonte" or bm_t < 24.0 else 1.08)
	var valve_max: float = {"Culbuté": 6900.0, "SACT": 7600.0, "DACT": 10400.0}[tr[0]] + (600.0 if d.guts.begins_with("Titane") else 0.0)
	var k_valve: float = d.redline / valve_max
	var worst := maxf(k_speed, maxf(k_load, k_valve))
	var life := clampf(1.25 - pow(worst, 3.0) * 0.72 - knock * 0.09, 0.0, 1.0)
	var L := v * 1000.0
	var iron := (34.0 + 41.0 * L) * (1.22 if lay[0] in ["V", "F"] else 1.0) * (1.22 if lay[0] == "W" else 1.0)
	var mass: float = iron * (bl[0] as float) * (1.12 if d.diesel else 1.0) * (1.0 - g[3]) + cyl * (3.2 if tr[0] == "DACT" else 1.6) + (14.0 + 5.0 * L if boosted else 0.0) + 24.0
	var cost: float = 260.0 + iron * 3.1 * (bl[2] as float) + cyl * ((g[2] as float) + {"Culbuté": 22.0, "SACT": 30.0, "DACT": 62.0}[tr[0]] + tr[1] * 6.0)
	cost += {"carbu": 90.0, "mpi": 38.0 * cyl + 180.0, "di": 85.0 * cyl + 420.0, "pompe": 520.0, "rail": 95.0 * cyl + 560.0}[(FEEDS_D if d.diesel else FEEDS)[d.feed]]
	if boosted: cost += {"Turbo": 420.0, "Multi-turbo": 880.0, "Compresseur": 760.0}[d.air] + 160.0 * b * L
	var eff := eta * 0.80 * (1.0 - 0.012 * cyl) * (0.95 if d.feed == "Carburateur" else 1.0) * lerpf(1.0, 0.93, cams)
	var bsfc := 3600.0 / (eff * (42.6 if d.diesel else 43.4)) * 1.0
	var smooth: float = clampf((lay[4] as float) * (1.0 - 0.2 * cams) * clampf(1.15 - L / cyl * 0.35, 0.6, 1.0), 0.0, 1.0)
	var note: Array[String] = []
	if k_speed > 1.0: note.append("Vitesse de piston de %.1f m/s au rupteur : trop pour ces bielles. Réduis la course, le régime, ou forge." % sp_r)
	if k_load > 1.0: note.append("%.0f bar de pression moyenne : les pistons et bielles ne tiendront pas." % bm_t)
	if k_valve > 1.0: note.append("Affolement de soupapes au-delà de %d tr/min avec cette distribution." % valve_max)
	if knock > 0.4: note.append("Cliquetis : taux de %.1f:1 trop élevé%s. L'avance retirée coûte %d %% de couple." % [d.cr, " avec %.1f bar" % b if boosted else "", (1.0 - retard) * 100])
	if tuned < 0.93: note.append("Le rupteur coupe avant le pic de puissance : monte le régime maxi ou calme les cames.")
	if hp_rpm < d.redline * 0.80: note.append("Au-dessus de %d tr/min le moteur s'essouffle : %d tr/min de zone rouge inutiles." % [hp_rpm, d.redline - hp_rpm])
	if d.bore * 1.13 * cyl / (2 if lay[0] in ["V", "F"] else (4 if lay[0] == "W" else 1)) > 640.0: note.append("Bloc très long : peu de voitures pourront le recevoir.")
	if d.air == "Turbo" and L > 4.5: note.append("Un seul turbo pour %.1f litres : énorme temps de réponse. Passe en multi-turbo." % L)
	return {"d": d, "L": L, "hp": hp, "hp_rpm": hp_rpm, "nm": nm, "nm_rpm": nm_rpm, "mass": mass, "cost": cost, "bsfc": bsfc, "life": life, "smooth": smooth,
		"bmep": bm_t, "piston": sp_r, "knock": knock, "notes": note, "worst": worst, "spl": hp / L}

static func spec(raw: Dictionary, id: String) -> EngineSpec:
	var r := compute(raw)
	var d: Dictionary = r.d
	var lay: Array = LAYOUTS[d.layout]
	var s := EngineSpec.new()
	s.id = id; s.maker = "Atelier"; s.name = d.name; s.year0 = 2026; s.year1 = 2026; s.car = "Création maison"
	s.layout = lay[0]; s.cyl = lay[1]; s.angle = lay[2]
	s.bore = d.bore; s.stroke = d.stroke; s.cc = roundf(s.geometric_cc()); s.cr = d.cr
	s.valvetrain = TRAINS[d.train][0]; s.valves = TRAINS[d.train][1]
	s.fuel = "D" if d.diesel else "E"
	s.feed = (FEEDS_D if d.diesel else FEEDS)[d.feed]
	s.induction = BOOSTS[d.air]
	s.boost = d.boost if s.induction != "atmo" else 0.0
	s.hp = roundf(r.hp); s.hp_rpm = roundf(r.hp_rpm / 50.0) * 50.0; s.nm = roundf(r.nm); s.nm_rpm = roundf(r.nm_rpm / 50.0) * 50.0
	s.idle = 750.0 + d.cams * 350.0 if not d.diesel else 780.0
	s.redline = d.redline; s.mass = roundf(r.mass)
	for n in (lay[3] as String).split("-"): s.order.append(int(n))
	s.drive = "chaine"; s.cooling = "eau"
	s.frail = maxf(r.worst + r.knock * 0.12, 0.0)
	for w in ["segments" if r.knock > 0.4 else "bobine_hs", "coussinets" if r.worst > 1.0 else "fuite_huile", "turbo_hs" if s.has_turbo() else "pompe_eau"]:
		if FaultDB.possible(s, w): s.weak.append(w)
	return s

## Commandes de constructeurs : cahier des charges, volume, prime.
const BRIEFS := [
	{"id": "c1", "who": "Une marque généraliste", "what": "Petite citadine économique", "hp": [65, 100], "cost": 1500, "mass": 105, "bsfc": 268, "life": 0.75, "pay": 9000},
	{"id": "c2", "who": "Un fabricant d'utilitaires", "what": "Fourgon qui tire fort en bas", "nm": [320, 480], "nm_rpm": 2300, "cost": 3700, "bsfc": 242, "life": 0.75, "pay": 14000},
	{"id": "c3", "who": "Un préparateur allemand", "what": "Berline rapide et veloutée", "hp": [280, 380], "smooth": 0.85, "cost": 5200, "life": 0.6, "pay": 22000},
	{"id": "c4", "who": "Une petite marque anglaise", "what": "Roadster léger qui hurle", "hp": [180, 260], "spl": 95, "mass": 125, "cost": 3300, "life": 0.55, "pay": 26000},
	{"id": "c5", "who": "Une équipe d'endurance", "what": "Moteur de course atmosphérique", "hp": [480, 650], "atmo": true, "mass": 230, "life": 0.55, "pay": 48000},
	{"id": "c6", "who": "Un constructeur italien", "what": "Hypercar : tout, tout de suite", "hp": [900, 1600], "life": 0.5, "smooth": 0.8, "pay": 95000}]

static func check(brief: Dictionary, r: Dictionary) -> Array:
	var o := []
	var add := func(t: String, ok: bool): o.append([t, ok])
	if brief.has("hp"): add.call("Entre %d et %d ch : %d" % [brief.hp[0], brief.hp[1], r.hp], r.hp >= brief.hp[0] and r.hp <= brief.hp[1])
	if brief.has("nm"): add.call("Entre %d et %d Nm : %d" % [brief.nm[0], brief.nm[1], r.nm], r.nm >= brief.nm[0] and r.nm <= brief.nm[1])
	if brief.has("nm_rpm"): add.call("Couple maxi avant %d tr/min : %d" % [brief.nm_rpm, r.nm_rpm], r.nm_rpm <= brief.nm_rpm)
	if brief.has("cost"): add.call("Coût sous %s : %s" % [UI.money(brief.cost), UI.money(r.cost)], r.cost <= brief.cost)
	if brief.has("mass"): add.call("Moins de %d kg : %d" % [brief.mass, r.mass], r.mass <= brief.mass)
	if brief.has("bsfc"): add.call("Conso. mini sous %d g/kWh : %d" % [brief.bsfc, r.bsfc], r.bsfc <= brief.bsfc)
	if brief.has("smooth"): add.call("Agrément %d %% : %d %%" % [brief.smooth * 100, r.smooth * 100], r.smooth >= brief.smooth)
	if brief.has("spl"): add.call("Au moins %d ch/litre : %d" % [brief.spl, r.spl], r.spl >= brief.spl)
	if brief.has("atmo"): add.call("Sans suralimentation", r.d.air == "Atmosphérique")
	if brief.has("life"): add.call("Fiabilité %d %% : %d %%" % [brief.life * 100, r.life * 100], r.life >= brief.life)
	return o
