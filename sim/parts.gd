class_name Parts
extends RefCounted
## Pièces démontables : nom, pièces à déposer avant, coût relatif, heures de main-d'œuvre.
## « distribution? » signifie : seulement si la pièce existe et si l'entraînement est une courroie.
const P := {
"cache": ["Cache moteur", [], 0.3, 0.1],
"batterie": ["Batterie", [], 1.0, 0.2],
"demarreur": ["Démarreur", ["batterie"], 1.8, 1.0],
"courroie_acc": ["Courroie d'accessoires", [], 0.35, 0.4],
"alternateur": ["Alternateur", ["batterie", "courroie_acc"], 2.4, 0.8],
"ventilateur": ["Motoventilateur", [], 1.4, 0.6],
"radiateur": ["Radiateur", ["ventilateur", "durites"], 2.0, 1.0],
"durites": ["Durites de refroidissement", [], 0.4, 0.4],
"thermostat": ["Thermostat", ["durites"], 0.5, 0.4],
"pompe_eau": ["Pompe à eau", ["durites", "courroie_acc", "distribution?"], 1.1, 1.0],
"bobines": ["Bobines d'allumage", ["cache"], 0.9, 0.2],
"allumeur": ["Allumeur", ["cache"], 1.6, 0.5],
"bougies": ["Bougies d'allumage", ["cache", "bobines"], 0.4, 0.4],
"bougies_prechauffage": ["Bougies de préchauffage", ["cache"], 0.7, 0.7],
"debitmetre": ["Débitmètre d'air", [], 1.3, 0.2],
"durite_turbo": ["Durite de suralimentation", [], 0.7, 0.4],
"papillon": ["Boîtier papillon", ["debitmetre"], 2.2, 0.5],
"ralenti": ["Régulateur de ralenti", ["debitmetre"], 0.9, 0.3],
"carburateur": ["Carburateur", ["cache"], 2.6, 0.9],
"admission": ["Collecteur d'admission", ["cache", "papillon", "carburateur"], 1.8, 1.2],
"injecteurs": ["Injecteurs", ["cache", "admission?"], 2.4, 0.8],
"pompe_carburant": ["Pompe à carburant", [], 1.9, 0.9],
"filtre_carburant": ["Filtre à carburant", [], 0.35, 0.3],
"pompe_hp": ["Pompe haute pression", ["cache", "distribution?"], 4.5, 1.5],
"capteur_pmh": ["Capteur de régime", [], 0.5, 0.4],
"capteur_cliquetis": ["Capteur de cliquetis", ["admission"], 0.6, 0.3],
"sonde_lambda": ["Sonde lambda", [], 0.9, 0.3],
"catalyseur": ["Catalyseur ou filtre à particules", ["sonde_lambda"], 5.0, 1.2],
"egr": ["Vanne EGR", ["cache"], 1.7, 0.7],
"echappement": ["Collecteur d'échappement", ["turbo", "catalyseur"], 1.8, 1.3],
"wastegate": ["Soupape de décharge", ["catalyseur"], 1.5, 0.9],
"turbo": ["Turbocompresseur", ["durite_turbo", "catalyseur", "wastegate"], 7.0, 2.2],
"distribution": ["Kit de distribution", ["cache", "courroie_acc"], 2.6, 2.6],
"vvt": ["Déphaseur d'arbre à cames", ["distribution", "couvre_culasse"], 3.0, 1.0],
"couvre_culasse": ["Couvre-culasse", ["cache", "bobines"], 0.5, 0.4],
"culasse": ["Culasse", ["couvre_culasse", "distribution", "admission", "echappement", "durites", "injecteurs"], 9.0, 3.0],
"joint_culasse": ["Joint de culasse", ["culasse"], 1.2, 1.0],
"carter_huile": ["Carter d'huile et crépine", [], 1.3, 1.0],
"pompe_huile": ["Pompe à huile", ["carter_huile"], 2.8, 1.4],
"coussinets": ["Coussinets de bielle", ["carter_huile"], 2.2, 3.5],
"pistons": ["Pistons et segments", ["culasse", "carter_huile"], 5.5, 5.0],
"onduleur": ["Onduleur", ["batterie"], 14.0, 1.8],
"cable_ht": ["Faisceau haute tension", ["batterie"], 4.0, 1.5],
"resolveur": ["Capteur de position rotor", ["batterie"], 1.8, 1.5],
"roulement_ev": ["Roulements de rotor", ["batterie", "onduleur", "resolveur"], 2.5, 4.0],
}

static func exists(s: EngineSpec, id: String) -> bool:
	if s.is_ev():
		return id in ["batterie", "onduleur", "cable_ht", "resolveur", "roulement_ev", "pompe_eau", "durites", "radiateur", "ventilateur"]
	var d := s.is_diesel()
	match id:
		"onduleur", "cable_ht", "resolveur", "roulement_ev": return false
		"radiateur", "durites", "thermostat", "pompe_eau": return s.cooling == "eau"
		"ventilateur": return s.cooling == "eau"
		"allumeur": return not d and (s.feed == "carbu" or (s.year0 < 1990 and not s.id in ["n_rb26", "z_b6"]) or s.id in ["h_b16", "j_40"])
		"bobines": return not d and not exists(s, "allumeur")
		"bougies", "sonde_lambda": return not d and (id == "bougies" or s.feed != "carbu")
		"bougies_prechauffage": return d and s.id != "c_6bt"
		"debitmetre": return s.feed in ["mpi", "di", "rail"] or s.id == "v_afn"
		"capteur_pmh": return s.has_ecu()
		"papillon", "ralenti": return s.feed in ["mpi", "di"]
		"carburateur": return s.feed == "carbu"
		"injecteurs": return s.feed != "carbu"
		"pompe_hp": return s.feed in ["di", "rail", "pompe"]
		"capteur_cliquetis": return not d and s.has_ecu() and s.year1 >= 1990
		"catalyseur": return s.year1 >= 1993 or s.feed != "carbu"
		"egr": return d and s.year1 >= 1998
		"wastegate": return s.has_turbo()
		"turbo": return s.has_turbo()
		"durite_turbo": return s.has_turbo()
		"distribution": return not s.is_rotary() and s.drive != "cascade"
		"vvt": return s.valvetrain == "DACT" and s.year1 >= 1998 and not d
		"couvre_culasse", "culasse", "joint_culasse": return not s.is_rotary() and not (id == "joint_culasse" and s.cooling == "air")
	return P.has(id)

static func label(s: EngineSpec, id: String) -> String:
	if s.is_rotary() and id == "pistons": return "Rotors et segments d'arête"
	if s.is_rotary() and id == "coussinets": return "Coussinets d'arbre excentrique"
	if s.is_ev() and id == "batterie": return "Batterie 12 V de servitude"
	if s.is_ev() and id == "pompe_eau": return "Pompe de refroidissement"
	return P[id][0]

static func list(s: EngineSpec) -> Array[String]:
	var out: Array[String] = []
	for id in P:
		if exists(s, id): out.append(id)
	return out

## Pièces à déposer directement avant celle-ci.
static func needs(s: EngineSpec, id: String) -> Array[String]:
	var out: Array[String] = []
	for n: String in P[id][1]:
		var k := n.trim_suffix("?")
		if not exists(s, k): continue
		if n == "distribution?" and s.drive != "courroie": continue
		if n == "admission?" and s.feed not in ["di"]: continue
		if s.is_ev() and k in ["courroie_acc", "distribution"]: continue
		out.append(k)
	return out

## Prix d'une pièce neuve, selon la puissance et le prestige du moteur.
static func price(s: EngineSpec, id: String) -> int:
	var k := 55.0 + s.hp * 0.32
	if s.maker in ["Ferrari", "Bugatti", "Lamborghini", "BMW-McLaren", "Lexus"]: k *= 5.0
	elif s.maker in ["Porsche", "Mercedes-AMG"]: k *= 2.0
	return int(round(k * P[id][2] / 5.0)) * 5

## Couple de serrage en newtons-mètres.
const NM := {"culasse": 95.0, "coussinets": 60.0, "pistons": 60.0, "couvre_culasse": 10.0, "carter_huile": 12.0, "pompe_huile": 25.0, "pompe_eau": 22.0, "distribution": 45.0, "vvt": 90.0,
	"admission": 20.0, "echappement": 28.0, "turbo": 32.0, "catalyseur": 40.0, "alternateur": 45.0, "demarreur": 48.0, "bougies": 25.0, "bougies_prechauffage": 18.0, "injecteurs": 22.0, "pompe_hp": 26.0, "sonde_lambda": 45.0}
static func torque(id: String) -> float: return NM.get(id, 10.0)

## Défaut créé par un remontage bâclé, ou "".
static func leak(s: EngineSpec, id: String) -> String:
	var f: String = {"culasse": "joint_culasse", "joint_culasse": "joint_culasse", "carter_huile": "fuite_huile", "couvre_culasse": "fuite_huile", "pompe_eau": "fuite_ldr", "durites": "fuite_ldr", "radiateur": "fuite_ldr",
		"admission": "prise_air", "papillon": "prise_air", "durite_turbo": "fuite_suralim", "coussinets": "coussinets", "bobines": "bobine_hs", "bougies": "bougie_hs"}.get(id, "")
	return f if f != "" and FaultDB.possible(s, f) else ""

## État visuel d'une pièce usée, de 0 à 1, stable pour un même chantier.
static func state(seed_: int, id: String, broken: bool) -> float:
	var r := float(hash([seed_, id]) % 1000) / 1000.0
	return 0.04 + r * 0.22 if broken else 0.52 + r * 0.42

static func hours(id: String) -> float: return P[id][3]
