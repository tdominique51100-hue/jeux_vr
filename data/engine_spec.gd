class_name EngineSpec
extends RefCounted
## Fiche technique d'un moteur. Les grandeurs dérivées sont calculées à partir des cotes.

var id := ""
var maker := ""
var name := ""
var year0 := 1986
var year1 := 2026
var car := ""
var layout := "I"      ## I, V, F (à plat), W, R (rotatif), E (électrique)
var cyl := 4           ## cylindres, ou rotors pour un rotatif
var angle := 0.0       ## angle entre bancs
var cc := 0.0          ## cylindrée publiée
var bore := 80.0
var stroke := 80.0
var cr := 10.0
var valves := 4        ## soupapes par cylindre
var valvetrain := "DACT"
var fuel := "E"        ## E essence, D diesel, V électrique
var feed := "mpi"      ## carbu, mpi, di, pompe (diesel mécanique), rail, ev
var induction := "atmo" ## atmo, turbo, biturbo, compresseur
var boost := 0.0       ## pression relative maxi en bar
var hp := 100.0        ## chevaux DIN
var hp_rpm := 6000.0
var nm := 150.0
var nm_rpm := 4000.0
var idle := 850.0
var redline := 6500.0
var mass := 130.0
var order: Array[int] = []
var odd_even := false  ## numérotation des bancs : impairs d'un côté, pairs de l'autre
var drive := "courroie" ## courroie, chaine, humide, cascade, aucune
var cooling := "eau"
var weak: Array[String] = []  ## identifiants de pannes typiques
var assist_kw := 0.0   ## moteur électrique d'assistance (hybride)
var assist_nm := 0.0
var frail := 0.0       ## contrainte mécanique d'une création du bureau d'études ; au-delà de 1, elle casse

func is_ev() -> bool: return layout == "E"
func is_rotary() -> bool: return layout == "R"
func is_diesel() -> bool: return fuel == "D"
func is_boosted() -> bool: return induction != "atmo"
func has_turbo() -> bool: return induction == "turbo" or induction == "biturbo"
func has_ecu() -> bool: return feed in ["mpi", "di", "rail", "ev"]
func has_obd() -> bool: return has_ecu() and year1 >= 1998
func watts() -> float: return hp * 735.49875
func full_name() -> String: return maker + " " + name

## Cylindrée géométrique en cm3 (un rotatif est donné par sa cylindrée de chambre).
func geometric_cc() -> float:
	if is_ev(): return 0.0
	if is_rotary(): return cc
	return PI / 4.0 * bore * bore * stroke * cyl / 1000.0

## Volume aspiré par cycle de 720°, en m3. Un rotatif aspire deux fois sa cylindrée.
func swept_720() -> float:
	return geometric_cc() * 1e-6 * (2.0 if is_rotary() else 1.0)

func banks() -> int:
	return 2 if layout in ["V", "F"] else (4 if layout == "W" else 1)

## Banc (0, 1...) du cylindre c numéroté à partir de 1.
func bank_of(c: int) -> int:
	var b := banks()
	if b == 1: return 0
	if odd_even: return (c - 1) % b
	return (c - 1) / (cyl / b)

## Rang du cylindre dans son banc.
func slot_of(c: int) -> int:
	var b := banks()
	if b == 1: return c - 1
	if odd_even: return (c - 1) / b
	return (c - 1) % (cyl / b)

## Angle d'explosion (sur 720°) de chaque cylindre, indexé à partir de 0.
func firing_angles() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(cyl)
	if is_ev(): return out
	if is_rotary():
		for i in cyl: out[i] = 360.0 * i / cyl
		return out
	var a := 0.0
	for k in order.size():
		out[order[k] - 1] = a
		if id == "viper_v10": a += 90.0 if k % 2 == 0 else 54.0
		else: a += 720.0 / cyl
	return out

## Encombrement en mm : longueur, largeur, hauteur.
func dims() -> Vector3:
	if is_ev(): return Vector3(420, 460, 400) * pow(mass / 90.0, 0.25)
	if is_rotary(): return Vector3(180.0 + 150.0 * cyl, 540, 500)
	var pitch := bore * 1.13 + 2.0
	var h := 250.0 + stroke * 3.2 + (55.0 if valvetrain == "DACT" else 25.0)
	var acc := 170.0
	var turbo_w := 90.0 if has_turbo() else 0.0
	match layout:
		"V":
			if angle < 20.0: return Vector3(pitch * 0.62 * cyl + acc, 520.0, h)
			var half := deg_to_rad(angle * 0.5)
			var l := 150.0 + stroke * 2.4
			return Vector3(pitch * cyl / 2.0 + 30.0 + acc, 2.0 * l * sin(half) + 260.0 + turbo_w, l * cos(half) + 330.0)
		"F": return Vector3(pitch * cyl / 2.0 + 30.0 + acc, 480.0 + stroke * 3.6, 420.0 + turbo_w)
		"W": return Vector3(pitch * cyl / 4.0 + 140.0 + acc, 890.0, 730.0)
	return Vector3(pitch * cyl + acc, 480.0 + turbo_w, h)

func layout_name() -> String:
	match layout:
		"I": return "%d cylindres en ligne" % cyl
		"V": return ("VR%d à %d°" if angle < 20 else "V%d à %d°") % [cyl, int(angle)]
		"F": return "%d cylindres à plat" % cyl
		"W": return "W%d" % cyl
		"R": return "Rotatif %d rotors" % cyl
	return "Électrique"

func fuel_name() -> String:
	return {"E": "Essence", "D": "Diesel", "V": "Électrique"}[fuel]

func feed_name() -> String:
	return {"carbu": "Carburateur", "mpi": "Injection indirecte", "di": "Injection directe",
		"pompe": "Pompe d'injection mécanique", "rail": "Injection haute pression", "ev": "Onduleur"}[feed]

func induction_name() -> String:
	return {"atmo": "Atmosphérique", "turbo": "Turbo", "biturbo": "Multi-turbo", "compresseur": "Compresseur"}[induction]
