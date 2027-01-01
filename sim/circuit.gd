class_name Circuit
extends RefCounted
## Circuits automobiles à courant continu, résolus par la méthode des nœuds. Chaque exercice cache une panne à trouver au multimètre.
# composant : id, genre, nœud a, nœud b, valeur (ohms ; volts pour une pile), nom
# genres : pile, r, lampe, fusible, inter (contact fermé si state[id]), bobine, contact (fermé si la bobine citée est excitée), moteur, ntc, fil, masse
const G := "0"
const LESSONS := [
{"id": "feu", "name": "Feu de croisement", "goal": "Le feu gauche ne s'allume pas.",
 "theory": "Un circuit fonctionne si le courant peut faire le tour complet : pile, fusible, commande, ampoule, masse. On mesure des tensions en marche, entre un point et la masse. Avant la coupure on lit 12 V, après on lit 0 V.\n\nU = R × I : une ampoule de 55 W sous 12 V consomme 4,6 A et fait 2,6 Ω à chaud.",
 "nodes": {"B": [0, 0, "Borne +"], "F": [2, 0, "Sortie fusible"], "S": [4, 0, "Sortie commodo"], "L": [6, 0, "Entrée ampoule"], "M": [6, 3, "Masse ampoule"], "0": [0, 3, "Borne -"]},
 "parts": [["bat", "pile", "B", "0", 12.6, "Batterie"], ["fus", "fusible", "B", "F", 0.01, "Fusible 10 A"], ["com", "inter", "F", "S", 0.02, "Commodo"], ["fil", "fil", "S", "L", 0.03, "Fil d'alimentation"], ["amp", "lampe", "L", "M", 2.6, "Ampoule H7"], ["mas", "masse", "M", "0", 0.01, "Tresse de masse"]],
 "faults": [["fus", 1e7, "fusible fondu"], ["amp", 1e7, "filament coupé"], ["mas", 9.0, "masse oxydée"], ["fil", 1e7, "fil coupé"], ["com", 1e7, "commodo coupé"]],
 "quiz": ["12 V avant l'ampoule et 12 V après : où est la panne ?", ["Le fusible", "La masse", "La batterie"], 1]},
{"id": "dem", "name": "Circuit de démarrage", "goal": "Le démarreur claque ou tourne lentement.",
 "theory": "Le contacteur à clé alimente une bobine, qui ferme un gros contact de puissance. Plus de 100 A passent alors dans les câbles : 0,02 Ω de trop suffit à perdre 2 V.\n\nOn traque ces résistances par la chute de tension : une sonde à chaque bout du câble, démarreur actionné. Au-delà de 0,5 V, le câble ou sa cosse est mauvais.",
 "nodes": {"B": [0, 0, "Borne +"], "K": [2, -2, "Sortie clé"], "C": [4, -2, "Borne 50"], "P": [3, 0, "Borne 30"], "D": [5, 0, "Sortie contacteur"], "M": [7, 0, "Induit +"], "X": [7, 3, "Carcasse moteur"], "0": [0, 3, "Borne -"]},
 "parts": [["bat", "pile", "B", "0", 12.6, "Batterie", 0.012], ["cle", "inter", "B", "K", 0.02, "Clé de contact"], ["fil", "fil", "K", "C", 0.05, "Fil de commande"], ["bob", "bobine", "C", "X", 1.6, "Bobine du solénoïde"], ["cab", "fil", "B", "P", 0.002, "Câble de puissance"], ["con", "contact", "P", "D", 0.001, "Contact du solénoïde", "bob"], ["liai", "fil", "D", "M", 0.001, "Liaison induit"], ["mot", "moteur", "M", "X", 0.075, "Démarreur"], ["mas", "masse", "X", "0", 0.002, "Tresse moteur"]],
 "faults": [["cab", 0.09, "cosse de câble corrodée"], ["mas", 0.10, "tresse de masse oxydée"], ["con", 1e6, "contact du solénoïde brûlé"], ["fil", 1e7, "fil de commande coupé"], ["mot", 1e6, "charbons usés"]],
 "quiz": ["Entre la borne + et la borne 30 on lit 5 V pendant l'action du démarreur. Conclusion ?", ["Câble ou cosse résistif", "Démarreur mort", "Batterie parfaite"], 0]},
{"id": "pompe", "name": "Relais de pompe à carburant", "goal": "La pompe reste muette, contact mis.",
 "theory": "Un relais sépare la commande (0,15 A) de la puissance (8 A). Bornes 85 et 86 : la bobine. Borne 30 : l'alimentation. Borne 87 : la sortie.\n\nLe calculateur commande par la masse. Au repos on lit 12 V sur la commande ; relais collé, on lit près de 0 V.",
 "nodes": {"B": [0, 0, "Borne +"], "F": [2, 0, "Borne 30"], "A": [2, -2, "Borne 86"], "E": [4, -2, "Borne 85"], "S": [4, 0, "Borne 87"], "P": [6, 0, "Pompe +"], "M": [6, 3, "Pompe -"], "0": [0, 3, "Borne -"]},
 "parts": [["bat", "pile", "B", "0", 12.6, "Batterie"], ["fus", "fusible", "B", "F", 0.01, "Fusible 15 A"], ["cle", "inter", "B", "A", 0.02, "Contact"], ["bob", "bobine", "A", "E", 85.0, "Bobine du relais"], ["ecu", "ecu", "E", "0", 0.5, "Calculateur"], ["con", "contact", "F", "S", 0.015, "Contact du relais", "bob"], ["fil", "fil", "S", "P", 0.05, "Fil de pompe"], ["pom", "moteur", "P", "M", 1.5, "Pompe à carburant"], ["mas", "masse", "M", "0", 0.02, "Masse de caisse"]],
 "faults": [["fus", 1e7, "fusible fondu"], ["bob", 1e7, "bobine coupée"], ["con", 1e6, "contact charbonné"], ["fil", 1e7, "fil sectionné"], ["pom", 1e7, "moteur de pompe coupé"], ["mas", 6.0, "masse oxydée"], ["ecu", 1e7, "sortie calculateur morte"]],
 "quiz": ["12 V sur la 30, 12 V sur la 86, 0,1 V sur la 85, mais 0 V sur la 87. Coupable ?", ["Le calculateur", "Le contact du relais", "La pompe"], 1]},
{"id": "temp", "name": "Sonde de température", "goal": "Le calculateur affiche -40 °C ou 140 °C.",
 "theory": "La sonde est une résistance qui diminue quand il fait chaud : 2 500 Ω à 20 °C, 230 Ω à 90 °C. Le calculateur l'alimente en 5 V à travers une résistance interne et lit la tension du milieu.\n\nCoupure : 5 V, lu comme -40 °C. Court-circuit : 0 V, lu comme 140 °C.",
 "nodes": {"V": [0, 0, "5 V interne"], "S": [2, 0, "Voie calculateur"], "C": [5, 0, "Broche 1 sonde"], "M": [5, 3, "Broche 2 sonde"], "0": [0, 3, "Masse calculateur"]},
 "parts": [["alim", "pile", "V", "0", 5.0, "Alimentation capteurs"], ["pul", "r", "V", "S", 2200.0, "Résistance de rappel"], ["fil", "fil", "S", "C", 0.3, "Fil de signal"], ["ctn", "ntc", "C", "M", 2500.0, "Sonde de température"], ["ret", "masse", "M", "0", 0.3, "Fil de retour"]],
 "faults": [["fil", 1e8, "fil de signal coupé"], ["ctn", 1e8, "sonde coupée"], ["ctn", 1.0, "sonde en court-circuit"], ["ret", 1e8, "retour de masse coupé"], ["ret", 1800.0, "connecteur oxydé"]],
 "quiz": ["Sonde débranchée, on lit 5 V à la broche 1. Le faisceau est-il bon ?", ["Oui, le signal arrive", "Non, il faut 12 V"], 0]},
{"id": "pap", "name": "Potentiomètre de papillon", "goal": "Trou à l'accélération, voyant moteur.",
 "theory": "Trois fils : 5 V, masse, et un curseur dont la tension suit l'ouverture, de 0,5 V fermé à 4,5 V ouvert. Un curseur usé donne une coupure à un endroit précis de la course.\n\nOn vérifie d'abord l'alimentation et la masse, ensuite seulement le signal.",
 "nodes": {"V": [0, 0, "5 V calculateur"], "A": [4, 0, "Broche 5 V"], "S": [6, 1.5, "Curseur"], "E": [0, 1.5, "Voie signal"], "M": [4, 3, "Broche masse"], "0": [0, 3, "Masse calculateur"]},
 "parts": [["alim", "pile", "V", "0", 5.0, "Alimentation capteurs"], ["fv", "fil", "V", "A", 0.3, "Fil 5 V"], ["ph", "pot_h", "A", "S", 4000.0, "Piste, moitié haute"], ["pb", "pot_b", "S", "M", 4000.0, "Piste, moitié basse"], ["fs", "fil", "S", "E", 0.3, "Fil de signal"], ["ent", "r", "E", "0", 1e6, "Entrée calculateur"], ["fm", "masse", "M", "0", 0.3, "Fil de masse"]],
 "faults": [["fv", 1e8, "fil 5 V coupé"], ["fm", 1e8, "fil de masse coupé"], ["fs", 1e8, "fil de signal coupé"], ["ph", 1e8, "piste usée"]],
 "quiz": ["Le signal reste à 5 V quelle que soit la pédale. Cause probable ?", ["Masse du capteur coupée", "Fil 5 V coupé"], 0]},
{"id": "ven", "name": "Motoventilateur à deux vitesses", "goal": "Pas de petite vitesse.",
 "theory": "En petite vitesse, une résistance de 0,4 Ω en série réduit la tension du moteur. En grande vitesse, un second contact la court-circuite.\n\nC'est la résistance qui grille le plus souvent : le ventilateur ne marche alors qu'en grande vitesse, et le moteur chauffe dans les bouchons.",
 "nodes": {"B": [0, 0, "Borne +"], "F": [2, 0, "Sortie fusible"], "R": [4, -1.5, "Entrée résistance"], "P": [6, 0, "Moteur +"], "M": [6, 3, "Moteur -"], "0": [0, 3, "Borne -"]},
 "parts": [["bat", "pile", "B", "0", 13.8, "Batterie"], ["fus", "fusible", "B", "F", 0.01, "Fusible 40 A"], ["pv", "inter", "F", "R", 0.02, "Relais petite vitesse"], ["res", "r", "R", "P", 0.4, "Résistance de puissance"], ["gv", "inter", "F", "P", 0.02, "Relais grande vitesse"], ["mot", "moteur", "P", "M", 0.75, "Ventilateur"], ["mas", "masse", "M", "0", 0.02, "Masse"]],
 "faults": [["res", 1e7, "résistance grillée"], ["pv", 1e7, "relais de petite vitesse coupé"], ["mas", 3.0, "masse oxydée"], ["mot", 1e7, "charbons usés"], ["fus", 1e7, "fusible fondu"]],
 "quiz": ["Grande vitesse correcte, petite vitesse morte. On remplace d'abord ?", ["Le moteur", "La résistance"], 1]},
{"id": "can", "name": "Bus de données CAN", "goal": "Les calculateurs ne se parlent plus.",
 "theory": "Le bus CAN relie les calculateurs par deux fils torsadés. À chaque bout, une résistance de 120 Ω évite les échos. Les deux en parallèle : on doit lire 60 Ω entre les deux fils, batterie débranchée.\n\n120 Ω : une terminaison est coupée. Proche de 0 Ω : les deux fils se touchent.",
 "nodes": {"H": [0, 0, "CAN haut, moteur"], "I": [6, 0, "CAN haut, ABS"], "L": [0, 3, "CAN bas, moteur"], "0": [6, 3, "CAN bas, ABS"]},
 "parts": [["t1", "r", "H", "L", 120.0, "Terminaison calculateur moteur"], ["fh", "fil", "H", "I", 0.4, "Fil CAN haut"], ["t2", "r", "I", "0", 120.0, "Terminaison calculateur ABS"], ["fl", "fil", "L", "0", 0.4, "Fil CAN bas"], ["iso", "isolant", "I", "0", 1e8, "Isolant entre les fils"]],
 "faults": [["t1", 1e7, "terminaison moteur coupée"], ["t2", 1e7, "terminaison ABS coupée"], ["fh", 1e7, "fil haut coupé"], ["iso", 0.5, "fils en court-circuit"]],
 "quiz": ["On mesure 120 Ω entre les deux fils. Diagnostic ?", ["Bus sain", "Une terminaison ou un fil coupé"], 1]},
{"id": "cha", "name": "Circuit de charge", "goal": "Batterie à plat chaque matin.",
 "theory": "Moteur tournant, l'alternateur doit donner 14,2 V aux bornes de la batterie. S'il donne 14,2 V sur sa borne mais 12,6 V sur la batterie, c'est le câble qui perd.\n\nMoteur arrêté, un courant de fuite supérieur à 50 mA vide la batterie en quelques jours.",
 "nodes": {"A": [0, 0, "Borne B+"], "B": [3, 0, "Borne + batterie"], "Q": [6, 0, "Consommateurs"], "X": [0, 3, "Carcasse alternateur"], "0": [3, 3, "Borne -"]},
 "parts": [["alt", "alter", "A", "X", 14.3, "Alternateur", 0.03], ["cab", "fil", "A", "B", 0.004, "Câble de charge"], ["bat", "pile", "B", "0", 12.3, "Batterie", 0.02], ["con", "inter", "B", "Q", 0.02, "Contact et phares"], ["chg", "r", "Q", "0", 0.8, "Consommateurs"], ["mas", "masse", "X", "0", 0.003, "Tresse moteur"], ["fui", "isolant", "B", "0", 1e6, "Autoradio en veille"]],
 "faults": [["cab", 0.4, "câble de charge corrodé"], ["mas", 0.4, "masse moteur oxydée"], ["alt", 1e6, "alternateur mort"], ["fui", 25.0, "consommateur fantôme"]],
 "quiz": ["14,3 V à l'alternateur, 12,6 V à la batterie, moteur tournant. Que change-t-on ?", ["L'alternateur", "La batterie", "Le câble de charge"], 2]},
]

var lesson: Dictionary
var fault := []                ## [composant, valeur, description]
var state := {}                ## positions des interrupteurs
var volts := {}
var amps := {}
var dead := false              ## batterie débranchée
var temp := 20.0
var pedal := 0.0
var running := false
var closed := {}
var unplugged := {}            ## composants débranchés de leur connecteur

func _init(l: Dictionary) -> void:
	lesson = l
	for p in l.parts: if p[1] == "inter": state[p[0]] = false
	solve()

func value(p: Array) -> float:
	if not fault.is_empty() and fault[0] == p[0]: return fault[1]
	match p[1]:
		"ntc": return 2500.0 * exp(3500.0 * (1.0 / (temp + 273.0) - 1.0 / 293.0))
		"pot_h": return lerpf(3600.0, 400.0, pedal)
		"pot_b": return lerpf(400.0, 3600.0, pedal)
	return p[4]

## Résistance équivalente du composant dans l'état courant ; très grande s'il est ouvert.
func ohms(p: Array) -> float:
	if unplugged.has(p[0]): return 1e9
	match p[1]:
		"inter": return value(p) if state[p[0]] else 1e9
		"contact": return value(p) if closed.get(p[0], false) else 1e9
		"alter": return value(p) if fault.size() > 0 and fault[0] == p[0] else (p[6] as float if running else 1e9)
		"pile": return p[6] if p.size() > 6 else 0.01
	return value(p)

func _sources() -> Array:
	var o := []
	if dead: return o
	for p in lesson.parts:
		if unplugged.has(p[0]): continue
		if p[1] == "pile": o.append(p)
		if p[1] == "alter" and running and not (fault.size() > 0 and fault[0] == p[0]): o.append(p)
	return o

func solve() -> void:
	closed.clear()
	for it in 3:
		volts = _nodal(_sources(), {})
		for p in lesson.parts:
			amps[p[0]] = (volts[p[2]] - volts[p[3]] - (p[4] if p[1] in ["pile", "alter"] and p in _sources() else 0.0)) / ohms(p)
			if dead and p[1] in ["pile", "alter"]: amps[p[0]] = 0.0
		var again := false
		for p in lesson.parts:
			if p[1] != "contact": continue
			var coil: Array = lesson.parts.filter(func(x): return x[0] == p[6])[0]
			var on: bool = absf(volts[coil[2]] - volts[coil[3]]) > 7.0
			if on != closed.get(p[0], false): closed[p[0]] = on; again = true
		if not again: break

## Tensions de nœud pour des sources (Norton) et des courants injectés donnés.
func _nodal(src: Array, inject: Dictionary) -> Dictionary:
	var names: Array = lesson.nodes.keys().filter(func(k): return k != G)
	var n := names.size()
	var m := []
	for i in n:
		var row := PackedFloat64Array()
		row.resize(n + 1)
		row[i] = 1e-10
		m.append(row)
	for p in lesson.parts:
		if p[1] in ["pile", "alter"] and not p in src: continue
		var g := 1.0 / maxf(ohms(p), 1e-4)
		var a := names.find(p[2])
		var b := names.find(p[3])
		if a >= 0: m[a][a] += g
		if b >= 0: m[b][b] += g
		if a >= 0 and b >= 0: m[a][b] -= g; m[b][a] -= g
		if p in src:
			if a >= 0: m[a][n] += p[4] * g
			if b >= 0: m[b][n] -= p[4] * g
	for k in inject:
		var a := names.find(k)
		if a >= 0: m[a][n] += inject[k]
	for i in n:
		var piv := i
		for r in range(i + 1, n): if absf(m[r][i]) > absf(m[piv][i]): piv = r
		var t = m[i]; m[i] = m[piv]; m[piv] = t
		for r in range(i + 1, n):
			var f: float = m[r][i] / m[i][i]
			if f == 0.0: continue
			for c in range(i, n + 1): m[r][c] -= f * m[i][c]
	var x := PackedFloat64Array()
	x.resize(n)
	for i in range(n - 1, -1, -1):
		var s: float = m[i][n]
		for c in range(i + 1, n): s -= m[i][c] * x[c]
		x[i] = s / m[i][i]
	var out := {G: 0.0}
	for i in n: out[names[i]] = x[i]
	return out

func volt(a: String, b: String) -> float: return volts[a] - volts[b]

## Ohmmètre : INF en circuit ouvert, NAN si le circuit est encore alimenté.
func ohm(a: String, b: String) -> float:
	if a == b: return 0.0
	if not dead and not _sources().is_empty(): return NAN
	var v := _nodal([], {a: 0.001, b: -0.001})
	var r: float = (v[a] - v[b]) / 0.001
	return INF if r > 2e7 else maxf(r, 0.0)

static func fmt(x: float, unit: String) -> String:
	if is_nan(x): return "Err"
	if is_inf(x): return "OL"
	if unit == "Ω" and x >= 1e6: return "%.2f MΩ" % (x / 1e6)
	if unit == "Ω" and x >= 1000.0: return "%.2f kΩ" % (x / 1000.0)
	if unit == "A" and absf(x) < 0.5: return "%.1f mA" % (x * 1000.0)
	return ("%.2f " if absf(x) < 100.0 else "%.1f ") % x + unit
