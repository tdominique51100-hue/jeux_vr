class_name Tuning
extends RefCounted
## Catalogue de tout ce qui se règle sur un moteur : bornes, unités, moteurs concernés, prix, et effet physique.
## Toutes les valeurs par défaut sont neutres : un moteur non touché garde sa courbe constructeur.

const GROUPS := ["Allumage", "Carburant", "Injection diesel", "Carburateur", "Air", "Distribution", "Bas moteur", "Suralimentation", "Échappement", "Huile et eau", "Électronique"]

## id : [famille, nom, mini, maxi, pas, défaut, format, concerné, prix, aide]
## format « a|b|c » : choix ; « bool » : oui ou non. concerné : conditions jointes par & (voir _is).
const T := {
"adv": ["Allumage", "Avance générale", -10.0, 12.0, 0.5, 0.0, "%+.1f°", "E", 0, "Allumer plus tôt donne du couple, jusqu'au cliquetis qui perce les pistons."],
"gap": ["Allumage", "Écartement des bougies", 0.4, 1.4, 0.05, 0.8, "%.2f mm", "E", 0, "Large : belle étincelle, mais ratés sous forte pression. Serré : tient la pression, broute au ralenti."],
"plug": ["Allumage", "Indice thermique des bougies", 0.0, 4.0, 1.0, 2.0, "très chaude|chaude|d'origine|froide|très froide", "E", 60, "Froide : retarde le cliquetis en charge. Chaude : reste propre en ville, mais allume trop tôt à fond."],
"dwell": ["Allumage", "Temps de charge des bobines", 1.5, 6.0, 0.1, 3.0, "%.1f ms", "E", 0, "Trop court : étincelle faible en haut. Au-delà de 4,5 ms les bobines chauffent et grillent."],
"knock_k": ["Allumage", "Sensibilité anticliquetis", 0.0, 2.0, 0.1, 1.0, "×%.1f", "knock", 0, "Zéro : le calculateur n'écoute plus le moteur et ne le protège plus."],
"octane": ["Carburant", "Carburant", 0.0, 3.0, 1.0, 98.0, "SP95|SP98|Course 102|Éthanol 112", "E", 0, "Un indice d'octane élevé repousse le cliquetis et autorise plus d'avance et de pression."],
"lambda": ["Carburant", "Richesse à pleine charge", 0.70, 1.15, 0.01, 0.88, "lambda %.2f", "E", 0, "0,88 donne le meilleur couple. Plus riche refroidit, plus pauvre fait fondre les pistons."],
"l_cruise": ["Carburant", "Richesse en croisière", 0.85, 1.20, 0.01, 1.0, "lambda %.2f", "E", 0, "1,00 pour le catalyseur, 1,05 à 1,10 pour consommer moins, au prix d'un peu de couple."],
"l_cold": ["Carburant", "Enrichissement à froid", 0.70, 1.00, 0.01, 0.86, "lambda %.2f", "E", 0, "Trop pauvre, le moteur froid hésite. Trop riche, il fume noir et lave les cylindres."],
"fuel_p": ["Carburant", "Pression d'essence", 0.6, 1.6, 0.05, 1.0, "%.0f %%", "inj", 120, "Plus de pression : plus de débit par injecteur. La régulation lambda corrige en croisière, pas à fond."],
"inj": ["Carburant", "Débit des injecteurs", 0.7, 2.5, 0.05, 1.0, "%.0f %%", "inj", 420, "À agrandir avec la puissance : à bout de débit, le mélange s'appauvrit. Trop gros, le ralenti devient gras."],
"pump": ["Carburant", "Débit de la pompe", 0.7, 2.5, 0.05, 1.0, "%.0f %%", "ICE", 260, "La pompe et les injecteurs se suivent : le plus petit des deux fixe la limite."],
"fuel_max": ["Injection diesel", "Débit de pleine charge", -30.0, 60.0, 1.0, 0.0, "%+.0f %%", "D", 0, "Plus de gazole : plus de couple, puis fumée noire et chaleur si l'air ne suit pas."],
"smoke_l": ["Injection diesel", "Limiteur de fumée", 1.02, 1.60, 0.01, 1.12, "lambda %.2f", "D", 0, "Richesse maximale permise. Bas : couple et fumée. Haut : propre mais mou."],
"soi": ["Injection diesel", "Avance à l'injection", -8.0, 8.0, 0.5, 0.0, "%+.1f°", "D", 0, "Avancer améliore le rendement et charge les coussinets ; retarder chauffe l'échappement."],
"rail_p": ["Injection diesel", "Pression d'injection", 0.7, 1.35, 0.01, 1.0, "%.0f %%", "D", 0, "Gouttes plus fines : meilleure combustion et moins de fumée, mais la pompe souffre."],
"pilot": ["Injection diesel", "Préinjection", 0.0, 4.0, 0.25, 2.0, "%.2f mm³", "rail", 0, "Une petite dose avant la principale : adoucit le claquement et aide les départs à froid."],
"glow_k": ["Injection diesel", "Puissance de préchauffage", 0.4, 2.0, 0.1, 1.0, "×%.1f", "D", 90, "Bougies plus rapides : l'attente à froid raccourcit."],
"jet": ["Carburateur", "Gicleur principal", 75.0, 135.0, 1.0, 100.0, "%.0f", "carbu", 25, "100 est le gicleur d'origine. Plus gros enrichit à mi-charge et à fond."],
"pilot_jet": ["Carburateur", "Vis de richesse de ralenti", 60.0, 150.0, 2.0, 100.0, "%.0f %%", "carbu", 0, "Ne joue que papillon presque fermé."],
"float": ["Carburateur", "Niveau de cuve", -4.0, 4.0, 0.5, 0.0, "%+.1f mm", "carbu", 0, "Un niveau haut enrichit partout ; trop bas, le moteur manque en virage et à fond."],
"accel": ["Carburateur", "Pompe de reprise", 0.0, 2.0, 0.1, 1.0, "×%.1f", "carbu", 0, "Dose envoyée à l'enfoncement du pied. Trop peu : trou à l'accélération."],
"choke": ["Carburateur", "Starter", 0.0, 1.0, 0.05, 0.0, "%.0f %%", "carbu", 0, "Enrichit et accélère le ralenti à froid. À repousser une fois chaud."],
"idle": ["Air", "Régime de ralenti", -250.0, 700.0, 10.0, 0.0, "%+.0f tr/min", "ICE", 0, "Plus haut avec des cames sport, plus bas pour consommer moins, jusqu'au calage."],
"thr": ["Air", "Diamètre du papillon", 0.8, 1.4, 0.01, 1.0, "%.0f %%", "E", 380, "Plus grand : réponse vive et un peu d'air en haut. Trop grand : dosage brutal."],
"runner": ["Air", "Longueur des conduits d'admission", -50.0, 50.0, 1.0, 0.0, "%+.0f %%", "piston", 450, "Longs : couple à bas régime. Courts : puissance en haut."],
"filter": ["Air", "Filtre à air", 0.0, 2.0, 1.0, 0.0, "d'origine|sport|cornets ouverts", "ICE", 140, "Moins de perte à haut régime ; les cornets avalent l'air chaud du moteur."],
"egr_k": ["Air", "Recyclage des gaz (EGR)", 0.0, 2.0, 0.1, 1.0, "×%.1f", "egr", 0, "Zéro : admission propre et réponse nette, mais oxydes d'azote. Agit à charge partielle."],
"cams": ["Distribution", "Profil des cames", 0.0, 1.0, 0.25, 0.0, "origine|route|sport|rallye|course", "piston", 900, "Plus de levée et de durée : le couple monte dans les tours, le ralenti se creuse."],
"cam_in": ["Distribution", "Calage d'arbre à cames, admission", -14.0, 14.0, 0.5, 0.0, "%+.1f°", "piston", 0, "Avancer donne du bas, retarder donne du haut. Trop loin, tout baisse."],
"cam_ex": ["Distribution", "Calage d'arbre à cames, échappement", -14.0, 14.0, 0.5, 0.0, "%+.1f°", "dact", 0, "Retarder augmente le croisement : bon pour le haut et le turbo, mauvais pour le ralenti."],
"vvt": ["Distribution", "Débattement du déphaseur", 0.0, 100.0, 5.0, 100.0, "%.0f %%", "vvt", 0, "À zéro, le calage reste fixe : creux en bas et mou en haut."],
"lash_in": ["Distribution", "Jeu aux soupapes d'admission", 0.0, 0.6, 0.01, 0.20, "%.2f mm", "piston", 0, "Trop serré : la soupape ne ferme plus à chaud. Trop large : claquement et remplissage en baisse."],
"lash_ex": ["Distribution", "Jeu aux soupapes d'échappement", 0.0, 0.7, 0.01, 0.30, "%.2f mm", "piston", 0, "La soupape la plus chaude : trop serrée, elle brûle."],
"spring": ["Distribution", "Ressorts de soupapes", 0.7, 1.8, 0.05, 1.0, "%.0f %%", "piston", 340, "Plus durs : les soupapes suivent plus haut dans les tours, avec un peu de frottement en plus."],
"cr": ["Bas moteur", "Rapport volumétrique", -3.0, 3.5, 0.1, 0.0, "%+.1f", "piston", 1100, "Plus haut : rendement et cliquetis. Plus bas : accepte plus de pression de turbo."],
"rebore": ["Bas moteur", "Réalésage", 0.0, 2.5, 0.1, 0.0, "+%.1f mm", "piston", 1300, "Augmente la cylindrée ; les parois amincies refroidissent moins bien."],
"forged": ["Bas moteur", "Bielles et pistons forgés", 0.0, 1.0, 1.0, false, "bool", "ICE", 0, "Trois fois plus résistants à la pression, au cliquetis et au surrégime."],
"mls": ["Bas moteur", "Joint multi-feuilles et goujons", 0.0, 1.0, 1.0, false, "bool", "ICE", 620, "La culasse ne se soulève plus sous la pression."],
"flywheel": ["Bas moteur", "Masse du volant moteur", 35.0, 150.0, 5.0, 100.0, "%.0f %%", "ICE", 480, "Léger : montées en régime vives. Lourd : ralenti rond, départs faciles."],
"ring": ["Bas moteur", "Jeu à la coupe des segments", 0.15, 0.90, 0.01, 0.35, "%.2f mm", "piston", 160, "Serré : étanche, mais les segments se touchent et serrent à forte charge. Large : fuite et huile brûlée."],
"bearing": ["Bas moteur", "Jeu aux coussinets", 0.020, 0.100, 0.001, 0.045, "%.3f mm", "ICE", 220, "Serré : pression d'huile et frottement. Large : pression en baisse, martèlement."],
"balance": ["Bas moteur", "Équilibrage de précision", 0.0, 1.0, 1.0, false, "bool", "ICE", 540, "Moins de vibrations : supporte un surrégime plus long."],
"boost": ["Suralimentation", "Pression ajoutée", -0.8, 2.0, 0.05, 0.0, "%+.2f bar", "boost", 0, "Le réglage le plus payant, et le plus dangereux pour le bas moteur."],
"turbo_kit": ["Suralimentation", "Kit turbo", 0.0, 1.5, 0.1, 0.0, "%.1f bar", "atmo", 0, "Suralimente un moteur atmosphérique. Zéro : pas de turbo."],
"turbo_size": ["Suralimentation", "Taille du turbo", 0.6, 1.8, 0.05, 1.0, "%.0f %%", "turbine", 1400, "Petit : souffle tôt et s'essouffle. Gros : attend, puis pousse jusqu'au rupteur."],
"wg_gain": ["Suralimentation", "Vivacité de la régulation", 0.4, 2.0, 0.1, 1.0, "×%.1f", "turbine", 0, "Vive : la pression monte vite et dépasse la consigne. Douce : progressive."],
"antilag": ["Suralimentation", "Anti-lag", 0.0, 1.0, 1.0, false, "bool", "turbine&E", 900, "Le turbo reste lancé pied levé. Bruyant, et la turbine cuit."],
"pulley": ["Suralimentation", "Poulie du compresseur", 0.8, 1.5, 0.05, 1.0, "%.0f %%", "comp", 280, "Compresseur plus rapide : plus de pression, plus de couple prélevé au vilebrequin."],
"ic": ["Suralimentation", "Échangeur d'air", 0.4, 2.5, 0.1, 1.0, "%.0f %%", "blown", 520, "Un air plus froid est plus dense et repousse le cliquetis."],
"water": ["Suralimentation", "Injection d'eau et méthanol", 0.0, 600.0, 25.0, 0.0, "%.0f ml/min", "E", 650, "Refroidit la charge à fond : quelques degrés d'avance gagnés sur le cliquetis."],
"nitrous": ["Suralimentation", "Protoxyde d'azote", 0.0, 200.0, 5.0, 0.0, "%.0f ch", "ICE", 1200, "Coup de fouet pied au plancher au-dessus de 2 500 tr/min. Retire de l'avance avant d'en abuser."],
"exh_d": ["Échappement", "Diamètre de la ligne", 0.7, 1.6, 0.05, 1.0, "%.0f %%", "ICE", 600, "Plus large : moins de contre-pression en haut. Démesuré : couple perdu en bas."],
"header": ["Échappement", "Longueur des collecteurs", -50.0, 50.0, 1.0, 0.0, "%+.0f %%", "E&piston", 750, "Longs : l'accord aide à mi-régime. Courts : il aide en haut."],
"cat_k": ["Échappement", "Catalyseur ou filtre à particules", 0.0, 2.0, 1.0, 0.0, "d'origine|sport|supprimé", "cat", 480, "Le retirer libère les gaz ; c'est interdit sur route ouverte."],
"exhaust": ["Échappement", "Silencieux libres", 0.0, 1.0, 1.0, false, "bool", "ICE", 0, "Plus de bruit et quelques chevaux en haut."],
"oil_w": ["Huile et eau", "Viscosité de l'huile", 0.0, 4.0, 1.0, 2.0, "0W20|5W30|5W40|10W50|15W60", "ICE", 70, "Fine : moins de frottement. Épaisse : film et pression tenus à chaud."],
"oil_fill": ["Huile et eau", "Niveau d'huile", 0.3, 1.4, 0.05, 1.0, "%.0f %%", "ICE", 0, "Trop bas : la pompe avale de l'air. Trop haut : le vilebrequin fait mousser l'huile."],
"oil_rel": ["Huile et eau", "Tarage du clapet d'huile", 0.7, 1.5, 0.05, 1.0, "%.0f %%", "ICE", 40, "Fixe la pression maximale. Plus haut protège à haut régime et coûte un peu de puissance."],
"oil_cool": ["Huile et eau", "Radiateur d'huile", 0.0, 1.0, 1.0, false, "bool", "ICE", 390, "Indispensable en circuit avec un moteur préparé."],
"therm": ["Huile et eau", "Ouverture du thermostat", 65.0, 98.0, 1.0, 84.0, "%.0f °C", "eau", 45, "Froid : marge contre le cliquetis. Chaud : moins de frottement, moins de consommation."],
"fan_t": ["Huile et eau", "Enclenchement du ventilateur", 80.0, 110.0, 1.0, 97.0, "%.0f °C", "eau", 0, "Trop tard, l'eau bout dans les bouchons."],
"water_p": ["Huile et eau", "Débit de la pompe à eau", 0.6, 1.6, 0.05, 1.0, "%.0f %%", "eau", 190, "Plus de débit refroidit mieux et coûte un peu de puissance."],
"rev": ["Électronique", "Rupteur", -2000.0, 2500.0, 50.0, 0.0, "%+.0f tr/min", "tout", 0, "Au-delà du régime d'origine, les soupapes s'affolent sans ressorts renforcés."],
"rev_hys": ["Électronique", "Souplesse du rupteur", 30.0, 500.0, 10.0, 120.0, "%.0f tr/min", "ICE", 0, "Écart de reprise : petit, il hache vite ; grand, il cogne."],
"launch": ["Électronique", "Régime de départ arrêté", 0.0, 7000.0, 100.0, 0.0, "%.0f tr/min", "ICE", 0, "Tient ce régime sur la ligne, pied au plancher. Zéro : désactivé."],
"vmax": ["Électronique", "Limiteur de vitesse", 0.0, 320.0, 10.0, 0.0, "%.0f km/h", "tout", 0, "Zéro : désactivé."],
"pedal": ["Électronique", "Réponse de l'accélérateur", 0.5, 2.0, 0.05, 1.0, "×%.2f", "tout", 0, "Sous 1, la moindre pression ouvre en grand ; au-dessus, dosage fin."],
"dfco": ["Électronique", "Coupure franche en décélération", 0.0, 1.0, 1.0, false, "bool", "ecu", 0, "Plus une goutte pied levé : frein moteur plus fort et consommation nulle."],
"ev_power": ["Électronique", "Courant maxi", 0.0, 1.0, 0.1, 0.0, "+%.0f %%", "EV", 0, "Plus de couple et de chaleur dans l'onduleur."],
"regen": ["Électronique", "Freinage régénératif", 0.0, 2.5, 0.1, 1.0, "×%.1f", "EV", 0, "Fort : conduite à une pédale."],
"ev_temp": ["Électronique", "Seuil de protection thermique", 75.0, 115.0, 1.0, 95.0, "%.0f °C", "EV", 0, "Plus haut : pleine puissance plus longtemps, au détriment des isolants."],
"ev_cool": ["Électronique", "Refroidissement du moteur", 0.6, 2.0, 0.1, 1.0, "%.0f %%", "EV", 380, "Débit de la pompe et surface d'échange."],
}
## Sans objet tant qu'un moteur atmosphérique n'a pas reçu son kit turbo.
const NEED_KIT := ["turbo_size", "wg_gain", "antilag", "ic"]
const PCT := ["fuel_p", "inj", "pump", "rail_p", "choke", "thr", "spring", "turbo_size", "pulley", "ic", "exh_d", "oil_fill", "oil_rel", "water_p", "ev_cool"]
const OCT := [95.0, 98.0, 102.0, 112.0]
## Cartographies : NL charges × NR régimes, et pression par régime.
const NR := 8
const NL := 5
const LOADS := [20.0, 40.0, 60.0, 80.0, 100.0]
const MAPS := {"map_ign": [40, -15.0, 15.0], "map_fuel": [40, -30.0, 40.0], "map_boost": [8, -1.0, 1.0]}

static func defaults() -> Dictionary:
	var d := {"cooling": 1.0}
	for k in T: d[k] = T[k][5]
	for k in MAPS:
		var a := []
		a.resize(MAPS[k][0]); a.fill(0.0)
		d[k] = a
	return d

## Remet dans les bornes tout ce qui vient d'une sauvegarde ; ce qui est illisible reprend la valeur d'origine.
static func clean(src: Variant) -> Dictionary:
	var d := defaults()
	if not src is Dictionary: return d
	for k in d:
		if not src.has(k): continue
		var v = src[k]
		if typeof(v) == TYPE_INT and typeof(d[k]) == TYPE_FLOAT: v = float(v)
		if typeof(v) != typeof(d[k]): continue
		if MAPS.has(k):
			if v.size() != MAPS[k][0]: continue
			for i in v.size():
				if (typeof(v[i]) == TYPE_FLOAT or typeof(v[i]) == TYPE_INT) and is_finite(v[i]): d[k][i] = clampf(v[i], MAPS[k][1], MAPS[k][2])
		elif v is float:
			if not is_finite(v): continue
			if k == "octane": d[k] = v if v in OCT else 98.0
			elif T.has(k): d[k] = clampf(v, T[k][2], T[k][3])
			else: d[k] = clampf(v, 0.05, 4.0)
		else: d[k] = v
	return d

static func _is(s: EngineSpec, c: String) -> bool:
	match c:
		"tout": return true
		"EV": return s.is_ev()
	if s.is_ev(): return false
	match c:
		"ICE": return true
		"E": return not s.is_diesel()
		"D": return s.is_diesel()
		"rail": return s.feed == "rail"
		"inj": return not s.is_diesel() and s.feed != "carbu"
		"carbu": return s.feed == "carbu"
		"ecu": return s.has_ecu()
		"piston": return not s.is_rotary()
		"dact": return s.valvetrain == "DACT" and not s.is_rotary()
		"vvt": return Parts.exists(s, "vvt")
		"knock": return Parts.exists(s, "capteur_cliquetis")
		"cat": return Parts.exists(s, "catalyseur")
		"egr": return s.year1 >= 1998 and s.has_ecu()
		"eau": return s.cooling == "eau"
		"boost": return s.is_boosted()
		"comp": return s.induction == "compresseur"
		"atmo": return not s.is_boosted()
		"turbine": return s.induction != "compresseur"
		"blown": return true
	return false

static func applies(s: EngineSpec, id: String) -> bool:
	for c in (T[id][7] as String).split("&"):
		if not _is(s, c): return false
	return true

## Réglages d'une famille valables pour ce moteur.
static func list(s: EngineSpec, group := "") -> Array[String]:
	var o: Array[String] = []
	for k in T: if (group == "" or T[k][0] == group) and applies(s, k): o.append(k)
	return o

static func groups(s: EngineSpec) -> Array:
	return GROUPS.filter(func(g): return not list(s, g).is_empty())

static func has_maps(s: EngineSpec) -> bool: return s.has_ecu() and not s.is_ev()

static func text(s: EngineSpec, id: String, v: Variant) -> String:
	var f: String = T[id][6]
	if f == "bool": return "oui" if v else "non"
	if id == "octane": return f.get_slice("|", maxi(OCT.find(v), 0))
	if id == "cams": return f.get_slice("|", int(round(v * 4.0)))
	if "|" in f: return f.get_slice("|", int(round(v)))
	if id == "rev": return "%d tr/min" % (s.redline + v)
	if id == "idle": return "%d tr/min" % (s.idle + v)
	if id == "cr": return UI.num(s.cr + v) + ":1"
	if id in ["launch", "vmax", "water", "nitrous", "turbo_kit"] and v < 0.01: return "aucun"
	if id == "ev_power": v = v * 15.0
	if id in PCT: v = v * 100.0
	return (f % (v + 0.0)).replace("+0.00", "0").replace("+0.0", "0").replace("+0 ", "0 ").replace(".", ",") if absf(v) < 0.0001 else (f % v).replace(".", ",")

## Copie où les réglages sans objet pour ce moteur reprennent leur valeur d'origine.
static func only(s: EngineSpec, t: Dictionary) -> Dictionary:
	var o := defaults()
	for k in t: if o.has(k) and (not T.has(k) or applies(s, k)): o[k] = t[k]
	return o

static func changed(t: Dictionary, id: String) -> bool:
	var d = T[id][5]
	return t[id] != d if d is bool else absf(t[id] - d) > 0.0001

static func map_used(t: Dictionary, k: String) -> bool: return (t[k] as Array).any(func(x): return absf(x) > 0.01)

static func count(s: EngineSpec, t: Dictionary) -> int:
	var n := 0
	for k in list(s): n += int(changed(t, k))
	for k in MAPS: n += int(map_used(t, k))
	return n

## Prix des pièces et du passage au banc (hors éléments déjà comptés par Build : turbo, forgé, cames, silencieux).
static func cost(s: EngineSpec, t: Dictionary) -> int:
	var c := 0
	var soft := false
	for k in list(s):
		if not changed(t, k) or k in ["turbo_kit", "forged", "exhaust", "cams"]: continue
		if T[k][8] > 0: c += int(T[k][8] * (1.0 + s.hp / 600.0))
		elif T[k][0] in ["Électronique", "Carburant", "Injection diesel", "Allumage"] or k == "boost": soft = soft or k != "octane" and k != "lambda"
	for k in MAPS: soft = soft or map_used(t, k)
	return c + (450 if soft else 0)

# ------------------------------------------------------------------ préparations toutes faites

const PRESETS := ["Origine", "Économie", "Route sportive", "Circuit", "Dragster"]
static func preset(s: EngineSpec, name: String) -> Dictionary:
	var p := {}
	var d := s.is_diesel()
	match name:
		"Économie": p = {"l_cruise": 1.06, "oil_w": 1.0, "therm": 88.0, "rev": -300.0, "pedal": 1.3, "adv": 1.0, "dfco": true, "soi": 1.0, "rail_p": 1.05, "idle": -40.0, "regen": 1.8}
		"Route sportive": p = {"boost": 0.25 if s.is_boosted() else 0.0, "filter": 1.0, "exh_d": 1.1, "exhaust": true, "ic": 1.4, "plug": 3.0, "octane": 98.0, "pedal": 0.85, "fuel_max": 12.0, "inj": 1.15, "pump": 1.2, "runner": -8.0, "ev_power": 0.4}
		"Circuit": p = {"boost": 0.45 if s.is_boosted() else 0.0, "filter": 1.0, "exh_d": 1.2, "exhaust": true, "cat_k": 1.0, "ic": 1.8, "plug": 3.0, "gap": 0.7, "octane": 102.0, "forged": true, "mls": true, "cams": 0.5, "spring": 1.3, "rev": 0.0 if d else 400.0,
			"idle": 100.0, "flywheel": 70.0, "oil_w": 3.0, "oil_cool": true, "therm": 78.0, "fan_t": 90.0, "inj": 1.5, "pump": 1.5, "fuel_max": 25.0, "rail_p": 1.1, "runner": -15.0, "header": -10.0, "pedal": 0.8, "ev_power": 0.7, "ev_cool": 1.6}
		"Dragster": p = {"boost": 0.9 if s.is_boosted() else 0.0, "turbo_kit": 0.0 if s.is_boosted() or d else 0.6, "turbo_size": 1.3, "filter": 1.0, "exh_d": 1.35, "exhaust": true, "cat_k": 2.0, "ic": 2.5, "plug": 4.0, "gap": 0.6, "octane": 112.0, "forged": true, "mls": true,
			"cams": 0.5, "spring": 1.5, "rev": 200.0 if d else 600.0, "idle": 150.0, "oil_w": 3.0, "oil_cool": true, "therm": 75.0, "inj": 2.2, "pump": 2.2, "fuel_max": 45.0, "rail_p": 1.2, "water": 300.0, "cr": 0.0 if d else -0.8, "launch": 0.0 if d else minf(roundf(s.nm_rpm / 100.0) * 100.0, 5000.0), "ev_power": 1.0, "ev_cool": 2.0}
	var o := defaults()
	for k in p: if applies(s, k): o[k] = p[k]
	return clean(o)

## Calage automatique : à chaque régime, cherche l'avance qui donne le meilleur couple avec deux degrés de marge.
static func auto(s: EngineSpec, t: Dictionary) -> void:
	var m: Array = t.map_ign
	if s.is_diesel():
		for j in NL: for i in NR: m[j * NR + i] = clampf(roundf((2.0 - t.soi) * 2.0) * 0.5, -15.0, 15.0)
		return
	for i in m.size(): m[i] = 0.0
	var e := EngineSim.new(s)
	e.tune = t
	e.warm_up()
	e.ignition = true; e.wear_on = false; e.heat_speed = 0.0; e.fuel_rail = 1.0; e.volts = 13.8
	for go in 3:
		for j in [2, 3, 4]:
			e.pedal = [0.0, 0.0, 0.45, 0.62, 1.0][j]
			for i in NR:
				e.hold_rpm = maxf(s.redline * (i + 1.0) / NR, 900.0)
				e._tick = 0
				e.knock_ret = 0.0
				for k in 70:
					e.running = true
					e.t_charge = e._charge_goal()
					e.step(EngineSim.DT)
				var room := e.knock_margin + e.knock_ret - 2.0
				var c: int = j * NR + i
				m[c] = clampf(roundf((m[c] + minf(room, e.ret_cmd)) * 2.0) * 0.5, -15.0, 15.0)

# ------------------------------------------------------------------ effets

## Valeurs dérivées lues à chaque pas de simulation. Neutres par défaut.
class Mods:
	var t := {}
	var vd := 1.0          ## cylindrée relative
	var cr := 0.0
	var x0 := 0.6          ## accord d'admission d'origine, en fraction du régime maxi
	var red := 6500.0
	var vvt_loss := 0.0
	var lash := 0.0        ## remplissage perdu par les jeux
	var comp := 1.0        ## étanchéité à chaud
	var burn := 0.0        ## soupapes qui ne ferment plus
	var top := 0.0         ## claquement ajouté
	var bottom := 0.0
	var exk := 1.0         ## contre-pression relative de la ligne
	var bpk := 1.0         ## contre-pression de turbine
	var visc := 1.0
	var fric := 1.0
	var inertia := 1.0
	var clr := 1.0
	var flow := 1.0        ## débit de carburant disponible
	var fp := 1.0
	var gauss := 0.0
	var ign := PackedFloat32Array()
	var fuel := PackedFloat32Array()
	var boost := PackedFloat32Array()
	var maps := false
	var bmap := false

	func _init(s: EngineSpec, tune: Dictionary) -> void:
		t = tune
		red = s.redline
		x0 = clampf(s.nm_rpm / s.redline, 0.25, 0.9)
		if not s.is_rotary() and not s.is_ev(): vd = pow((s.bore + t.rebore) / s.bore, 2.0)
		cr = t.cr
		vvt_loss = 0.16 * (1.0 - t.vvt / 100.0)
		var li: float = t.lash_in - 0.20
		var le: float = t.lash_ex - 0.30
		lash = 0.22 * maxf(li - 0.05, 0.0) + 0.16 * maxf(le - 0.05, 0.0)
		burn = maxf(-li - 0.08, 0.0) + 1.5 * maxf(-le - 0.08, 0.0)
		comp = clampf((1.0 - burn * 1.4) * (1.0 - maxf(t.ring - 0.40, 0.0) * 0.35), 0.4, 1.0)
		top = clampf(maxf(li - 0.08, 0.0) * 1.8 + maxf(le - 0.08, 0.0) * 1.8, 0.0, 1.0)
		if s.feed == "rail": top = maxf(top, (2.0 - t.pilot) * 0.18)
		if s.is_diesel(): top = maxf(top, maxf(t.soi, 0.0) * 0.03)
		bottom = clampf((t.bearing - 0.065) * 14.0, 0.0, 0.8)
		exk = pow(t.exh_d, -3.0) * [1.0, 0.72, 0.5][clampi(int(t.cat_k), 0, 2)]
		bpk = pow(t.turbo_size, -0.45)
		visc = [0.76, 0.9, 1.0, 1.2, 1.45][clampi(int(t.oil_w), 0, 4)]
		clr = t.bearing / 0.045
		fric = 1.0 + (0.045 - t.bearing) * (3.0 if t.bearing < 0.045 else 0.6) + (t.spring - 1.0) * 0.025 + (t.oil_rel - 1.0) * 0.02 + (t.water_p - 1.0) * 0.015
		fric += (0.35 - t.ring) * 0.08 - 0.008 * float(t.balance)
		inertia = 0.4 + 0.6 * t.flywheel / 100.0
		fp = sqrt(t.fuel_p)
		flow = minf(t.inj * fp, t.pump) if s.feed != "carbu" and not s.is_diesel() else float(t.pump)
		maps = s.has_ecu() and (Tuning.map_used(t, "map_ign") or Tuning.map_used(t, "map_fuel"))
		bmap = s.is_boosted() and Tuning.map_used(t, "map_boost")
		ign = PackedFloat32Array(t.map_ign); fuel = PackedFloat32Array(t.map_fuel); boost = PackedFloat32Array(t.map_boost)

	static func _g(x: float) -> float: return exp(-x * x * 15.0)

	## Remplissage relatif à un régime donné.
	func ve(n: float) -> float:
		var x := n / red
		var k := 1.0
		if t.runner != 0.0: k += 0.11 * (_g(x - x0 * (1.0 - t.runner * 0.006)) - _g(x - x0))
		if t.header != 0.0: k += 0.06 * (_g(x - x0 * (1.0 - t.header * 0.006)) - _g(x - x0))
		if t.filter > 0.0: k += (0.012 if t.filter < 1.5 else 0.050) * x * x
		if t.thr != 1.0: k += (1.0 - pow(t.thr, -4.0)) * 0.012 * x * x
		if t.cam_in != 0.0: k += 0.0045 * t.cam_in * (0.55 - x) * 2.0 - 0.00022 * t.cam_in * t.cam_in
		if t.cam_ex != 0.0: k += 0.0028 * t.cam_ex * (x - 0.5) * 2.0 - 0.00016 * t.cam_ex * t.cam_ex
		if exk != 1.0: k += (0.022 * (x - 0.45) if exk < 1.0 else 0.05 * x) * (1.0 - exk)
		if vvt_loss > 0.0: k -= vvt_loss * absf(x * 2.0 - 0.9)
		return maxf(k - lash, 0.2)

	## Lecture bilinéaire d'une cartographie : charge en %, régime.
	func at(m: PackedFloat32Array, n: float, load: float) -> float:
		var fx := clampf(n / red * NR - 1.0, 0.0, NR - 1.001)
		var fy := clampf(load / 20.0 - 1.0, 0.0, NL - 1.001)
		var i := int(fx)
		var j := int(fy) * NR
		return lerpf(lerpf(m[j + i], m[j + i + 1], fx - i), lerpf(m[j + NR + i], m[j + NR + i + 1], fx - i), fy - int(fy))

	func boost_at(n: float) -> float:
		var f := clampf(n / red * NR - 1.0, 0.0, NR - 1.001)
		return lerpf(boost[int(f)], boost[int(f) + 1], f - int(f))
