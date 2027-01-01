class_name Build
extends RefCounted
## Assemblage voiture + moteur + préparation. Tout est sérialisable par to_dict().
const GEARBOXES := {
	"origine": ["Boîte d'origine", 0.0, 0, 0.0, 0.24], "renforcee": ["Boîte renforcée 6 rapports", 650.0, 3800, 12.0, 0.25],
	"sequentielle": ["Séquentielle de course", 1100.0, 11500, 5.0, 0.08], "drag": ["Boîte de dragster", 2200.0, 18000, 30.0, 0.05],
	"auto8": ["Automatique 8 rapports", 900.0, 5200, 35.0, 0.16], "dct7": ["Double embrayage 7 rapports", 750.0, 7800, 22.0, 0.09]}
## Commande des boîtes montées : convertisseur ou double embrayage ; les autres ont un embrayage piloté.
const BOX := {"auto8": "conv", "dct7": "dct"}
const GEARS := {"drag": [2.2, 1.55, 1.18, 1.0], "auto8": [4.71, 3.14, 2.10, 1.67, 1.29, 1.0, 0.84, 0.67], "dct7": [3.92, 2.43, 1.54, 1.11, 0.85, 0.70, 0.58]}
## Freins : nom, couple, chaleur absorbée, prix.
const BRAKES := {"origine": ["Freins d'origine", 1.0, 1.0, 0], "sport": ["Grands disques, 4 pistons", 1.2, 1.6, 900], "carbone": ["Carbone-céramique", 1.45, 2.6, 6500]}
## Suspension : nom, raideur, garde au sol ajoutée en m, prix.
const SUSP := {"origine": ["Suspension d'origine", 1.0, 0.0, 0], "courts": ["Ressorts courts", 1.25, -0.030, 450], "combines": ["Combinés filetés", 1.55, -0.045, 1400], "haute": ["Rehausse tout-terrain", 0.92, 0.050, 900]}
const G6: Array[float] = [3.36, 2.10, 1.49, 1.14, 0.92, 0.76]
const TYRES := {"route": ["Pneus route", 1.0, 0], "sport": ["Semi-slicks", 1.17, 1200], "slick": ["Slicks", 1.40, 2400], "drag": ["Pneus de dragster", 1.75, 2800]}
const COOLERS := {"origine": ["Radiateur d'origine", 0.0, 0, 0.0], "grand": ["Grand radiateur alu", 450.0, 650, 6.0], "course": ["Double radiateur de course", 1100.0, 2400, 18.0]}
const DRIVES := {"origine": ["Transmission d'origine", 0, 0.0], "RWD": ["Conversion propulsion", 6500, 25.0], "AWD": ["Conversion intégrale", 12000, 95.0]}
const DIETS := {"aucun": ["Habitacle complet", 0.0, 0], "leger": ["Vidée (-12 %)", 0.12, 1500], "course": ["Coque nue et carbone (-24 %)", 0.24, 9000]}

var car_id := "cita"
var engine_id := "r_c1j"
var gearbox := "origine"
var tyres := "route"
var cooler := "origine"
var drive := "origine"
var diet := "aucun"
var paint := ""          ## couleur choisie, en hexadécimal ; vide : teinte d'origine
var final_k := 1.0        ## multiplicateur du pont
var brakes := "origine"
var susp := "origine"
var rims := ""            ## couleur des jantes ; vide : d'origine
var gear_k: Array = []    ## correction de chaque rapport ; vide : étagement de la boîte
var wing := 0.0           ## appui aérodynamique 0 à 1
var tune := Tuning.defaults()
var look := Style.look()       ## apparence
var setup := Style.setup()     ## géométrie, suspension et freinage réglés

const KEYS := ["car_id", "engine_id", "gearbox", "tyres", "cooler", "drive", "diet", "final_k", "wing", "paint", "brakes", "susp", "rims", "gear_k"]

func to_dict() -> Dictionary:
	var d := {"tune": tune.duplicate(true)}
	for k in KEYS: d[k] = get(k)
	d.gear_k = gear_k.duplicate()
	d.look = look.duplicate()
	d.setup = setup.duplicate()
	return d

## Tolère une sauvegarde incomplète ou abîmée.
static func from_dict(d: Dictionary) -> Build:
	var b := Build.new()
	for k in KEYS:
		if d.has(k) and typeof(d[k]) == typeof(b.get(k)): b.set(k, d[k])
	if not CarDB.C.has(b.car_id): b.car_id = "cita"
	if EngineDB.get_spec(b.engine_id) == null: b.engine_id = "r_c1j"
	for p in [["gearbox", GEARBOXES], ["tyres", TYRES], ["cooler", COOLERS], ["drive", DRIVES], ["diet", DIETS], ["brakes", BRAKES], ["susp", SUSP]]:
		if not (p[1] as Dictionary).has(b.get(p[0])): b.set(p[0], (p[1] as Dictionary).keys()[0])
	if b.gear_k.size() != b.gears_base().size() or not b.gear_k.all(func(x): return x is float or x is int): b.gear_k = []
	b.gear_k = b.gear_k.map(func(x): return clampf(x, 0.75, 1.3))
	b.tune = Tuning.clean(d.get("tune"))
	b.look = Style.clean_look(d.get("look"))
	b.setup = Style.clean_setup(d.get("setup"))
	return b

func car() -> Dictionary: return CarDB.C[car_id]
func paint_color() -> Color: return Color.html(paint) if paint != "" and Color.html_is_valid(paint) else car().color as Color
func year() -> int: return Market.YEAR.get(car_id, 2000)
func spec() -> EngineSpec: return EngineDB.get_spec(engine_id)
func stock() -> EngineSpec: return EngineDB.get_spec(car().engine)
func is_swap() -> bool: return engine_id != car().engine

## Encombrement : dépassement en mm par axe et niveau de travaux (0 à 3).
func fit() -> Dictionary:
	var d := spec().dims()
	var b: Vector3 = car().bay
	var over := Vector3(maxf(d.x - b.x, 0), maxf(d.y - b.y, 0), maxf(d.z - b.z, 0))
	var worst := maxf(over.x, maxf(over.y, over.z))
	var lvl := 0
	if is_swap() and engine_id != car().engine:
		lvl = 0 if worst <= 0.0 else (1 if worst < 90.0 else (2 if worst < 200.0 else 3))
	return {"dims": d, "bay": b, "over": over, "level": lvl,
		"text": ["Le moteur entre sans découpe.", "Ça touche : berceau et supports à refaire.",
			"Il faut découper le tablier et le capot.", "Il faut un châssis tubulaire sur mesure."][lvl]}

func fit_mass() -> float: return [0.0, 6.0, 18.0, 55.0][fit().level]
func fit_cost() -> int: return ([0, 900, 3200, 14000][fit().level] as int) + (700 if is_swap() else 0)

func engine_mass() -> float:
	var s := spec()
	var m := s.mass + (22.0 if tune.turbo_kit > 0.0 else 0.0)
	# un moteur électrique impose sa batterie de traction, un thermique son réservoir et son échappement
	if s.is_ev() and not stock().is_ev(): m += 150.0 + s.hp * 0.65
	if not s.is_ev() and stock().is_ev(): m += 70.0
	return m

func mass() -> float:
	var c := car()
	var shell: float = c.mass - stock().mass
	if stock().is_ev() and not spec().is_ev(): shell -= 540.0
	shell *= 1.0 - (DIETS[diet][1] as float)
	return shell - (Style.RIMS[look.rim][2] as float) * 4.0 + engine_mass() + fit_mass() + (GEARBOXES[gearbox][3] as float) + (COOLERS[cooler][3] as float) + (DRIVES[drive][2] as float) + 75.0

## Part du poids sur l'avant.
func front_share() -> float:
	var c := car()
	var where: float = [0.95, 0.30, -0.05][c.pos]
	var shell: float = c.mass - stock().mass
	var shell_front: float = c.front * c.mass - where * stock().mass
	var k := 1.0 - (DIETS[diet][1] as float)
	var extra := fit_mass() + engine_mass()
	var tot := shell * k + extra + 75.0
	return clampf((shell_front * k + where * extra + 75.0 * 0.5) / tot, 0.12, 0.88)

func drivetrain() -> String:
	var d: String = car().drive if drive == "origine" else drive
	return d

func gear_limit() -> float:
	var g: float = GEARBOXES[gearbox][1]
	return g if g > 0.0 else car().gear_nm

func gears() -> Array:
	var g := gears_base()
	if gear_k.size() != g.size() or spec().is_ev(): return g
	var o := []
	for i in g.size(): o.append(g[i] * gear_k[i])
	return o

## Vitesse au régime maxi sur chaque rapport, en km/h.
func gear_speeds() -> Array:
	var f := final_ratio()
	var n := (spec().redline + maxf(tune.rev, 0.0)) * TAU / 60.0
	return gears().map(func(x): return n / (x * f) * car().wheel * 3.6)

func ride() -> float: return (SUSP[susp][2] as float) + (setup.ride_f + setup.ride_r) * 0.0005
## Assiette réglée, en radians : positive quand le nez plonge.
func rake() -> float: return atan((setup.ride_r - setup.ride_f) * 0.001 / (car().wb as float))

func gears_base() -> Array:
	if spec().is_ev(): return [1.0]
	if gearbox == "origine":
		return G6 if stock().is_ev() else car().gears
	if GEARS.has(gearbox): return GEARS[gearbox]
	return G6

## Pont : adapté au régime maxi du moteur monté.
func final_ratio() -> float:
	var s := spec()
	var wheel: float = car().wheel
	if not is_swap() and gearbox == "origine": return car().final * final_k
	var top := clampf(pow(s.watts() * 0.8 / (0.5 * 1.2 * car().cx * car().s), 1.0 / 3.0) * 1.08, 28.0, 118.0)
	var g := gears_base()
	return (s.redline * TAU / 60.0) * wheel / top / (g[g.size() - 1] as float) * final_k

func grip() -> float: return car().mu * (TYRES[tyres][1] as float)

func cooling_factor() -> float:
	var cap := maxf(car().cool, COOLERS[cooler][1])
	return clampf(cap / maxf(spec().hp * (1.0 + tune.turbo_kit * 0.6), 1.0), 0.05, 2.0)

## Ce que change une pièce de châssis, en une ligne.
func effect(kind: String, k: String) -> String:
	match kind:
		"gearbox":
			var g: Array = GEARBOXES[k]
			var n: int = car().gears.size() if k == "origine" and not stock().is_ev() else (GEARS[k].size() if GEARS.has(k) else 6)
			var tm: float = g[4]
			if k == "origine": tm = {"conv": 0.16, "dct": 0.09}.get(car().get("box", "man"), g[4])
			if spec().is_ev(): return "Moteur électrique : un seul rapport, encaisse %d Nm" % (g[1] if g[1] > 0.0 else car().gear_nm)
			return "%d rapports, encaisse %d Nm, passage en %s s" % [n, g[1] if g[1] > 0.0 else car().gear_nm, UI.num(tm, 2)] + (", +%d kg" % g[3] if g[3] > 0.0 else "")
		"tyres":
			var x: float = TYRES[k][1]
			return "Adhérence d'origine" if x == 1.0 else "+%d %% d'adhérence" % roundi((x - 1.0) * 100.0)
		"cooler":
			return "Évacue %d ch" % maxf(car().cool, COOLERS[k][1]) + (", +%d kg" % COOLERS[k][3] if COOLERS[k][3] > 0.0 else "")
		"drive":
			var to: String = car().drive if k == "origine" else k
			return {"FWD": "Roues avant motrices", "RWD": "Roues arrière motrices", "AWD": "Quatre roues motrices"}[to] + (", +%d kg" % DRIVES[k][2] if DRIVES[k][2] > 0.0 else "")
		"brakes": return "D'origine" if k == "origine" else "+%d %% de couple, +%d %% d'endurance" % [roundi((BRAKES[k][1] - 1.0) * 100.0), roundi((BRAKES[k][2] - 1.0) * 100.0)]
		"susp": return "Hauteur d'origine" if k == "origine" else "%+d mm, raideur %+d %%" % [roundi(SUSP[k][2] * 1000.0), roundi((SUSP[k][1] - 1.0) * 100.0)]
		"diet":
			var x := Build.from_dict(to_dict())
			x.diet = k
			return "%d kg en ordre de marche" % x.mass()
	return ""

func make_engine() -> EngineSim:
	var e := EngineSim.new(spec())
	e.tune = tune.duplicate(true)
	e.tune.cooling = cooling_factor()
	return e

func tune_cost() -> int:
	var k := spec().hp
	var c := 0
	if tune.turbo_kit > 0.0: c += 2800 + int(k * 6)
	if tune.forged: c += 1800 + int(k * 9)
	if tune.exhaust: c += 700
	if tune.cams > 0.0: c += 900
	return c + Tuning.cost(spec(), tune)

static func engine_price(s: EngineSpec) -> int:
	var p := 350.0 + pow(s.hp, 1.45) * 1.6
	if s.maker in ["Ferrari", "Bugatti", "Lamborghini", "BMW-McLaren", "Lexus"]: p *= 4.0
	elif s.maker in ["Porsche", "Mercedes-AMG"]: p *= 1.8
	return int(round(p / 50.0)) * 50

func cost(with_car := true) -> int:
	var c: int = car().price if with_car else 0
	if is_swap(): c += engine_price(spec())
	c += fit_cost() + tune_cost()
	c += (GEARBOXES[gearbox][2] as int) + (TYRES[tyres][2] as int) + (COOLERS[cooler][2] as int) + (DRIVES[drive][1] as int) + (DIETS[diet][2] as int)
	c += (BRAKES[brakes][3] as int) + (SUSP[susp][3] as int) + (400 if rims != "" else 0) + (600 if not gear_k.is_empty() else 0)
	return c + int(wing * 900.0) + Style.cost(look, setup)

## Avertissements lisibles pour le joueur.
func warnings() -> Array[String]:
	var o: Array[String] = []
	var s := spec()
	var f := fit()
	if f.level > 0: o.append(f.text)
	var nm: float = s.nm * (1.0 + tune.turbo_kit * 0.75 + maxf(tune.boost, 0.0) / (1.0 + s.boost))
	if nm > gear_limit() * 1.05: o.append("La boîte encaisse %d Nm, le moteur en donne %d : elle cassera." % [gear_limit(), nm])
	if cooling_factor() < 0.75: o.append("Refroidissement trop juste : surchauffe en charge prolongée.")
	var fs := front_share()
	if fs > 0.66: o.append("%d %% du poids à l'avant : la voiture tirera tout droit." % (fs * 100))
	if fs < 0.36: o.append("%d %% du poids à l'arrière : attention au tête-à-queue." % ((1.0 - fs) * 100))
	if s.hp / mass() > 0.42 and tyres == "route": o.append("Les pneus route ne passeront jamais cette puissance.")
	if drivetrain() == "FWD" and s.nm > 420.0: o.append("Traction et %d Nm : énorme patinage à prévoir." % s.nm)
	if tune.turbo_kit > 0.5 and s.cr > 10.4 and not tune.forged: o.append("Turbo sur un moteur à %.1f:1 sans bas moteur forgé : risque de casse." % s.cr)
	if tune.turbo_kit > 0.7 and minf(tune.inj, tune.pump) < 1.3 and s.feed != "carbu": o.append("Injecteurs et pompe trop petits pour cette pression : le mélange va s'appauvrir.")
	if tune.nitrous > s.hp * 0.35 and not tune.forged: o.append("%d ch de protoxyde sans bas moteur forgé : à tes risques." % tune.nitrous)
	if tune.rev > 600.0 and tune.spring < 1.15 and not s.is_rotary() and not s.is_ev(): o.append("Rupteur relevé sans ressorts renforcés : les soupapes vont s'affoler.")
	return o
