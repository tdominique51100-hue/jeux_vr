class_name Pieces
extends RefCounted
## Organes détaillés posés sur le moteur. `v` fournit les matières, `n` est la pièce démontable qui reçoit les maillages.
const X := Vector3(0, 0, -PI / 2)      ## couche un solide de révolution : son axe devient +X
const Z := Vector3(PI / 2, 0, 0)       ## son axe devient +Z

static func P(a: Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(0, a.size(), 2): o.append(Vector2(a[i], a[i + 1]))
	return o

static func bolt(v: EngineView, n: Node3D, p: Vector3, b: Basis, k := 1.0) -> void:
	var xf := Transform3D(b.scaled_local(Vector3.ONE * k), p)
	if Gfx.on and v.add_screw(n, xf): return
	Kit.add(n, Geo.lathe(P([0.0088, 0, 0.0088, 0.0016, 0.0056, 0.0018, 0.0056, 0.0062, 0.0046, 0.0072, 0, 0.0072]), 6), v._m("boulon")).transform = xf

static func bolt_mesh() -> Mesh: return Geo.lathe(P([0.0088, 0, 0.0088, 0.0016, 0.0056, 0.0018, 0.0056, 0.0062, 0.0046, 0.0072, 0, 0.0072]), 6)

## Vis complète avec sa tige filetée : seulement pour celle qu'on est en train de sortir.
static func rod_mesh() -> Mesh:
	var pr := [0, -0.026, 0.0030, -0.026, 0.0036, -0.0245]
	for i in 12: pr.append_array([0.0036, -0.0245 + i * 0.0018, 0.0031, -0.0236 + i * 0.0018])
	pr.append_array([0.0036, -0.002, 0.0036, 0.0])
	var head := Geo.arrays(Geo.lathe(P([0.0036, 0, 0.0088, 0, 0.0088, 0.0016, 0.0056, 0.0018, 0.0056, 0.0062, 0.0046, 0.0072, 0, 0.0072]), 6))
	var rod := Geo.arrays(Geo.lathe(P(pr), 10))
	var v: PackedVector3Array = head[0]
	var nn: PackedVector3Array = head[1]
	v.append_array(rod[0]); nn.append_array(rod[1])
	return Geo.make(v, nn)

static func axis(d: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, d.normalized())) if d.normalized().dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)

## Tuyau et ses deux colliers à vis.
static func hose(v: EngineView, n: Node3D, pts: Array, r: float, m: String, clamps := true, pitch := 0.0) -> void:
	Kit.add(n, Geo.tube(pts, r, 14, pitch), v._m(m))
	if not clamps: return
	for e in [[pts[0], pts[1]], [pts[-1], pts[-2]]]:
		var d: Vector3 = (e[1] - e[0]).normalized()
		var b := axis(d)
		var c: Vector3 = e[0] + d * 0.014
		var k := Kit.add(n, Geo.lathe(P([r + 0.0002, -0.0045, r + 0.0018, -0.0045, r + 0.0018, 0.0045, r + 0.0002, 0.0045]), 20), v._m("acier"))
		k.transform = Transform3D(b, c)
		var s := Kit.add(n, Kit.box(Vector3(0.009, 0.008, 0.017), 0.0015), v._m("acier"))
		s.transform = Transform3D(b, c + b * Vector3(r + 0.005, 0, 0))

static func plug(v: EngineView, n: Node3D, p: Vector3, b: Basis, m := "plastique", wire := true) -> void:
	for q in [[Vector3(0.018, 0.013, 0.022), Vector3(0, 0.0065, 0), m], [Vector3(0.020, 0.004, 0.012), Vector3(0, 0.012, 0), "gris"]]:
		var i := Kit.add(n, Kit.box(q[0], 0.002), v._m(q[2]))
		i.transform = Transform3D(b, p + b * (q[1] as Vector3))
	if wire: Kit.add(n, Geo.tube([p + b * Vector3(0, 0.012, 0), p + b * Vector3(0.002, 0.03, 0.002), p + b * Vector3(0.012, 0.042, 0.012)], 0.0036, 6), v._m("caoutchouc"))

# ------------------------------------------------------------------ allumage, injection

static func coil(v: EngineView, n: Node3D, p: Vector3, b: Basis, col := "plastique") -> void:
	var o := Transform3D(b, p)
	for q in [
		[Geo.lathe(P([0.011, -0.05, 0.0125, -0.045, 0.0125, 0.0, 0.018, 0.002, 0.018, 0.008, 0.0, 0.008]), 14), Vector3.ZERO, Vector3.ZERO, "caoutchouc"],
		[Geo.extr(Geo.fillet([Vector3(-0.020, -0.016, 0.005), Vector3(0.018, -0.018, 0.006), Vector3(0.018, 0.018, 0.006), Vector3(-0.020, 0.016, 0.005)], 3), 0.026, 0.004), Vector3(0, 0.020, 0), Vector3(0, 0, PI / 2), col],
		[Kit.box(Vector3(0.022, 0.004, 0.026), 0.001), Vector3(0, 0.034, 0), Vector3.ZERO, "gris"],
		[Kit.box(Vector3(0.016, 0.006, 0.020), 0.002), Vector3(0, 0.011, 0.026), Vector3.ZERO, col]]:
		var i := Kit.add(n, q[0], v._m(q[3]))
		i.transform = o * Transform3D(Basis.from_euler(q[2]), q[1])
	bolt(v, n, o * Vector3(0, 0.014, 0.028), b, 0.8)
	plug(v, n, o * Vector3(0, 0.020, -0.022), b * Basis(Vector3.RIGHT, -PI / 2))

static func injector(v: EngineView, n: Node3D, p: Vector3, b: Basis, col: String) -> void:
	var i := Kit.add(n, Geo.lathe(P([0, -0.036, 0.0035, -0.036, 0.0035, -0.028, 0.0062, -0.026, 0.0062, -0.012, 0.0095, -0.010, 0.0095, 0.012, 0.0072, 0.014, 0.0072, 0.028, 0.0088, 0.030, 0.0088, 0.036, 0, 0.036]), 14), v._m(col))
	i.transform = Transform3D(b, p)
	plug(v, n, p + b * Vector3(0, 0.004, -0.008), b * Basis(Vector3.RIGHT, -PI / 2), "plastique", false)

static func rail(v: EngineView, n: Node3D, c: Vector3, l: float, diesel: bool) -> void:
	if diesel:
		Kit.add(n, Geo.lathe(P([0, -l * 0.5, 0.014, -l * 0.5, 0.014, l * 0.5, 0, l * 0.5]), 16), v._m("acier"), c, X)
		for sg: float in [-1.0, 1.0]: Kit.add(n, Geo.lathe(P([0, 0, 0.011, 0, 0.011, 0.02, 0.0085, 0.024, 0.0085, 0.036, 0, 0.036]), 6), v._m("or"), c + Vector3(sg * l * 0.5, 0, 0), Vector3(0, 0, -sg * PI / 2))
	else:
		Kit.add(n, Geo.extr(Geo.rect(0.020, 0.024, 0.004, 2), l, 0.002), v._m("alu_usine"), c)
		for sg: float in [-1.0, 1.0]: Kit.add(n, Geo.lathe(P([0, 0, 0.0105, 0, 0.0105, 0.009, 0.0075, 0.011, 0.0075, 0.024, 0, 0.024]), 6), v._m("bleu_ano"), c + Vector3(sg * l * 0.5, 0, 0), Vector3(0, 0, -sg * PI / 2))
		# régulateur de pression
		Kit.add(n, Geo.lathe(P([0, 0, 0.012, 0, 0.019, 0.008, 0.021, 0.012, 0.021, 0.015, 0.017, 0.020, 0.005, 0.023, 0.005, 0.036, 0, 0.036]), 20), v._m("or"), c + Vector3(l * 0.36, 0.012, 0))

static func throttle(v: EngineView, n: Node3D, c: Vector3, r: float, electric: bool) -> void:
	Kit.add(n, Geo.lathe(P([r - 0.004, 0.030, r - 0.004, -0.032, r + 0.003, -0.032, r + 0.005, -0.026, r + 0.003, -0.022, r + 0.004, 0.0, r + 0.006, 0.030]), 32), v._m("alu"), c, X)
	Kit.add(n, Geo.lathe(P([r - 0.005, 0.030, r - 0.0045, -0.032]), 32), v._m("alu_usine"), c, X)
	Kit.add(n, Geo.lathe(P([0, -0.0008, r - 0.005, -0.0008, r - 0.005, 0.0008, 0, 0.0008]), 28), v._m("or"), c, Vector3(0, 0, -PI / 2 + 0.16))
	Kit.add(n, Geo.extr(Geo.rect(r * 2.5, r * 2.5, r * 0.45), 0.009, 0.002), v._m("alu_usine"), c + Vector3(0.026, 0, 0))
	for a: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]: bolt(v, n, c + Vector3(0.021, a * r * 0.98, e * r * 0.98), Basis(Vector3.BACK, PI / 2), 0.75)
	if electric:
		Kit.add(n, Geo.extr(Geo.rect(0.052, 0.075, 0.012), 0.036, 0.005), v._m("plastique"), c + Vector3(-0.002, 0.006, r + 0.022), Vector3(0, PI / 2, 0))
		plug(v, n, c + Vector3(-0.002, 0.04, r + 0.028), Basis.IDENTITY)
	else:
		Kit.add(n, Geo.lathe(P([0, 0, 0.026, 0, 0.026, 0.003, 0.021, 0.005, 0.021, 0.008, 0.026, 0.010, 0.026, 0.012, 0, 0.012]), 24), v._m("or"), c + Vector3(0, 0, r + 0.004), Z)
		Kit.add(n, Geo.tube([c + Vector3(0, 0.024, r + 0.013), c + Vector3(-0.05, 0.035, r + 0.013), c + Vector3(-0.07, 0.10, r + 0.0), c + Vector3(0.05, 0.112, r - 0.01), Vector3(v.length * 0.30, c.y + 0.095, c.z + r - 0.02), Vector3(v.length * 0.5 + 0.06, c.y - 0.03, c.z + r)], 0.0035, 6), v._m("caoutchouc"))
		plug(v, n, c + Vector3(0.0, 0.0, -r - 0.004), Basis(Vector3.RIGHT, -PI / 2))

## Admission d'air : débitmètre, soufflet et filtre, vers -X depuis `c`.
static func inlet(v: EngineView, n: Node3D, c: Vector3, r: float, sport: bool) -> void:
	hose(v, n, [c, c + Vector3(-0.03, 0, 0), c + Vector3(-0.085, 0, 0)], r + 0.004, "caoutchouc", true, 0.013)
	Kit.add(n, Geo.lathe(P([r, -0.09, r + 0.003, -0.09, r + 0.003, -0.075, r + 0.006, -0.073, r + 0.006, -0.02, r + 0.003, -0.018, r + 0.003, 0.0, r, 0.0]), 28), v._m("plastique"), c + Vector3(-0.075, 0, 0), X)
	Kit.add(n, Kit.box(Vector3(0.034, 0.020, 0.026), 0.003), v._m("plastique"), c + Vector3(-0.12, r + 0.012, 0))
	plug(v, n, c + Vector3(-0.12, r + 0.022, 0), Basis.IDENTITY)
	var f := c + Vector3(-0.16, 0, 0)
	if sport:
		Kit.add(n, Geo.lathe(P([r + 0.030, -0.022, r + 0.033, -0.010, r + 0.030, -0.002, r - 0.002, 0]), 32), v._m("caoutchouc"), f, X)
		Kit.add(n, Geo.lathe(P([r + 0.014, -0.125, r + 0.029, -0.018]), 192, 48, 0.09), v._m("filtre"), f, X)
		Kit.add(n, Geo.lathe(P([0, -0.128, r + 0.010, -0.130, r + 0.017, -0.124, r + 0.017, -0.114, r + 0.012, -0.112]), 32), v._m("caoutchouc"), f, X)
	else:
		var bx := f + Vector3(-0.09, -0.025, 0)
		Kit.add(n, Geo.extr(Geo.rect(0.17, 0.060, 0.014), 0.18, 0.012, 3), v._m("plastique"), bx + Vector3(0, -0.032, 0))
		Kit.add(n, Geo.extr(Geo.rect(0.17, 0.070, 0.022), 0.18, 0.018, 3), v._m("plastique"), bx + Vector3(0, 0.036, 0))
		Kit.add(n, Geo.extr(Geo.rect(0.182, 0.007, 0.002), 0.192, 0.001), v._m("plastique"), bx)
		for k in 5: Kit.add(n, Kit.box(Vector3(0.15, 0.004, 0.005), 0.0015), v._m("plastique"), bx + Vector3(0, 0.0725, -0.056 + k * 0.028))
		for sx: float in [-0.055, 0.055]:
			for sz: float in [-1.0, 1.0]: Kit.add(n, Kit.box(Vector3(0.014, 0.030, 0.003), 0.001), v._m("acier"), bx + Vector3(sx, 0.002, sz * 0.092))
		Kit.add(n, Geo.tube([bx + Vector3(-0.085, -0.03, 0.04), bx + Vector3(-0.13, -0.03, 0.045), bx + Vector3(-0.16, -0.05, 0.06)], 0.026, 14), v._m("plastique"))

static func round_filter(v: EngineView, n: Node3D, c: Vector3, r: float, chrome: bool) -> void:
	var lid := "acier" if chrome else "noir"
	Kit.add(n, Geo.lathe(P([0.03, -0.034, r * 0.9, -0.034, r, -0.030, r, -0.024, r * 0.93, -0.022]), 40), v._m(lid), c)
	Kit.add(n, Geo.lathe(P([r * 0.92, -0.024, r * 0.92, 0.022]), 160, 40, 0.05), v._m("papier"), c)
	Kit.add(n, Geo.lathe(P([r * 0.93, 0.020, r, 0.022, r, 0.028, r * 0.95, 0.032, r * 0.45, 0.034, r * 0.42, 0.030, 0.02, 0.030, 0, 0.030]), 40), v._m(lid), c)
	Kit.add(n, Geo.lathe(P([0, 0.03, 0.010, 0.03, 0.010, 0.038, 0.004, 0.040, 0.004, 0.050, 0, 0.050]), 12), v._m("acier"), c)
	Kit.add(n, Kit.box(Vector3(0.034, 0.012, 0.004), 0.002), v._m("acier"), c + Vector3(0, 0.044, 0))
	Kit.add(n, Geo.extr(Geo.rect(0.065, 0.034, 0.010), 0.10, 0.003), v._m(lid), c + Vector3(-r - 0.03, 0, 0))

static func carb(v: EngineView, n: Node3D, c: Vector3) -> void:
	Kit.add(n, Geo.extr(Geo.rect(0.088, 0.012, 0.004), 0.098, 0.002), v._m("alu"), c + Vector3(0, -0.044, 0))
	Kit.add(n, Geo.extr(Geo.rect(0.066, 0.050, 0.010), 0.070, 0.006), v._m("zinc"), c + Vector3(0, -0.012, 0))
	Kit.add(n, Geo.extr(Geo.rect(0.078, 0.022, 0.006), 0.090, 0.004), v._m("zinc"), c + Vector3(0, 0.024, 0))
	for z: float in [-0.018, 0.018]: Kit.add(n, Geo.lathe(P([0.013, 0.0, 0.017, 0.0, 0.018, 0.026, 0.015, 0.028, 0.013, 0.018]), 20), v._m("zinc"), c + Vector3(-0.012, 0.034, z))
	Kit.add(n, Geo.extr(Geo.rect(0.056, 0.042, 0.008), 0.040, 0.005), v._m("zinc"), c + Vector3(0.052, -0.006, 0))
	for q in [[0.052, 0.03], [0.052, -0.03], [-0.03, 0.036], [-0.03, -0.036]]: bolt(v, n, c + Vector3(q[0], 0.036, q[1]), Basis.IDENTITY, 0.6)
	Kit.add(n, Geo.lathe(P([0, 0, 0.018, 0, 0.018, 0.010, 0.010, 0.016, 0, 0.016]), 18), v._m("or"), c + Vector3(0, -0.01, 0.036), Z)
	Kit.add(n, Geo.tube([c + Vector3(0.072, 0.0, 0), c + Vector3(0.11, 0.0, 0.01), c + Vector3(0.13, -0.05, 0.03), c + Vector3(0.13, -0.12, 0.05)], 0.0055, 8), v._m("caoutchouc"))

# ------------------------------------------------------------------ suralimentation

## Escargot : volute à section croissante et sortie tangente dans la direction d'angle `a_out` (plan zy).
static func volute(v: EngineView, n: Node3D, c: Vector3, s: float, a_out: float, dir: float, m: String, ext: float) -> Vector3:
	var pts := []; var rr := []
	for i in 15:
		var f := i / 14.0
		var a := a_out - dir * TAU * 0.94 * (1.0 - f)
		var r := lerpf(0.010, 0.0215, f) * s
		var R := 0.034 * s + r
		pts.append(c + Vector3(0, sin(a) * R, cos(a) * R)); rr.append(r)
	var t := Vector3(0, cos(a_out), -sin(a_out)) * dir
	var e: Vector3 = pts[-1]
	pts.append(e + t * ext * 0.5); rr.append(0.0215 * s)
	pts.append(e + t * ext); rr.append(0.0225 * s)
	Kit.add(n, Geo.tube(pts, rr, 14, 0.0, 0.17), v._m(m))
	return e + t * ext

## Turbo complet ; renvoie [entrée air, sortie air, entrée gaz, sortie gaz].
static func turbo(v: EngineView, n: Node3D, p: Vector3, s: float, sg: float) -> Array:
	var cc := p + Vector3(-0.052 * s, 0, 0)
	var tc := p + Vector3(0.050 * s, 0, 0)
	var q := func(a: Array) -> PackedVector2Array:
		var o := P(a)
		for i in o.size(): o[i] *= s
		return o
	# compresseur : sortie vers le bas côté extérieur ; turbine : entrée par le haut, côté culasse
	var out := volute(v, n, cc, s, 0.0 if sg > 0 else PI, -sg, "alu_brut", 0.05 * s)
	Kit.add(n, Geo.lathe(q.call([0.020, -0.052, 0.0275, -0.052, 0.029, -0.049, 0.027, -0.045, 0.027, -0.024, 0.040, -0.016, 0.046, -0.004, 0.046, 0.016, 0.038, 0.020, 0.0, 0.020]), 32), v._m("alu_brut"), cc, X)
	Kit.add(n, Geo.lathe(q.call([0.0, -0.013, 0.0235, -0.012, 0.0205, -0.030, 0.0225, -0.050, 0.0275, -0.052]), 28), v._m("alu_usine"), cc, X)
	var w := Node3D.new()
	n.add_child(w)
	w.position = cc + Vector3(-0.030 * s, 0, 0)
	w.rotation = X
	Kit.add(w, Geo.lathe(q.call([0, 0.018, 0.010, 0.018, 0.006, 0.0, 0.0045, -0.008, 0.0, -0.010]), 14), v._m("alu_usine*"))
	for k in 12:
		var a := TAU * k / 12
		Kit.add(w, Kit.box(Vector3(0.0135, 0.016, 0.0009) * s, 0.0003), v._m("alu_usine*"), Vector3(cos(a) * 0.0125, 0.006, sin(a) * 0.0125) * s, Vector3(0.55, -a, 0))
	Kit.merge(w, [], [])
	v._spin.append([w, 7.0])
	# palier central, colliers, carter de turbine
	Kit.add(n, Geo.lathe(q.call([0.030, -0.034, 0.030, -0.026, 0.021, -0.022, 0.021, 0.018, 0.034, 0.024, 0.034, 0.030]), 28), v._m("fonte"), p, X)
	for x: float in [-0.031, 0.026]: Kit.add(n, Geo.lathe(q.call([0.044, -0.004, 0.048, -0.004, 0.0495, 0.0, 0.048, 0.004, 0.044, 0.004]), 32), v._m("acier"), p + Vector3(x * s, 0, 0), X)
	volute(v, n, tc, s * 1.02, PI * 0.5, sg, "rouille", 0.028 * s)
	Kit.add(n, Geo.lathe(q.call([0.046, -0.020, 0.048, -0.004, 0.046, 0.012, 0.034, 0.024, 0.032, 0.044, 0.040, 0.046, 0.040, 0.054, 0.027, 0.054, 0.026, 0.02, 0.0, 0.018]), 32), v._m("rouille"), tc, X)
	for k in 5:
		var a := TAU * k / 5
		bolt(v, n, tc + Vector3(0.054 * s, sin(a) * 0.0345 * s, cos(a) * 0.0345 * s), Basis(Vector3.BACK, -PI / 2), 0.6)
	# bride d'entrée des gaz
	var gin := tc + Vector3(0, 0.0565 * s, -sg * 0.030 * s)
	Kit.add(n, Geo.extr(Geo.rect(0.066 * s, 0.060 * s, 0.010), 0.010, 0.002), v._m("fonte"), gin, Vector3(0, PI / 2, 0))
	for a: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]: bolt(v, n, gin + Vector3(a * 0.026 * s, e * 0.023 * s, sg * 0.005), axis(Vector3(0, 0, sg)), 0.75)
	# huile : alimentation tressée et retour
	Kit.add(n, Geo.lathe(P([0, 0, 0.008, 0, 0.008, 0.008, 0.006, 0.010, 0.006, 0.018, 0, 0.018]), 6), v._m("bleu_ano"), p + Vector3(0, 0.020 * s, 0))
	Kit.add(n, Geo.tube([p + Vector3(0, 0.03 * s, 0), p + Vector3(0, 0.075, 0), p + Vector3(-0.01, 0.075, -sg * 0.06), p + Vector3(-0.02, 0.0, -sg * 0.10)], 0.0042, 8), v._m("tresse"))
	Kit.add(n, Geo.tube([p + Vector3(0, -0.018 * s, 0), p + Vector3(0, -0.07, 0), p + Vector3(-0.01, -0.13, -sg * 0.05), p + Vector3(-0.01, -0.16, -sg * 0.10)], 0.009, 10), v._m("caoutchouc"))
	return [cc + Vector3(-0.050 * s, 0, 0), out, gin, tc + Vector3(0.054 * s, 0, 0)]

static func actuator(v: EngineView, n: Node3D, p: Vector3, s: float, sg: float) -> void:
	var c := p + Vector3(-0.035 * s, 0.092 * s, 0.030 * sg)
	Kit.add(n, Geo.lathe(P([0, -0.022, 0.012, -0.022, 0.021, -0.016, 0.022, -0.004, 0.026, -0.002, 0.026, 0.002, 0.022, 0.004, 0.021, 0.014, 0.012, 0.020, 0, 0.020]), 26), v._m("or"), c, X)
	Kit.add(n, Geo.cyl(0.0028, 0.085 * s, 8), v._m("acier"), c + Vector3(0.060 * s, 0, 0), X)
	Kit.add(n, Kit.box(Vector3(0.006, 0.05 * s, 0.012), 0.002), v._m("fonte"), c + Vector3(0.102 * s, -0.022 * s, 0))
	Kit.add(n, Kit.box(Vector3(0.004, 0.055 * s, 0.026), 0.001), v._m("acier"), c + Vector3(0.022, -0.026 * s, 0))
	Kit.add(n, Geo.tube([c + Vector3(-0.02, 0.0, 0), c + Vector3(-0.045, 0.005, 0), c + Vector3(-0.05, -0.04, 0), c + Vector3(-0.045, -0.06 * s, -0.01 * sg)], 0.0036, 7), v._m("caoutchouc"))

# ------------------------------------------------------------------ façade

static func pulley(v: EngineView, n: Node3D, p: Vector3, r: float, w: float, ratio: float, bolts := 0, m := "acier*") -> void:
	var h := w * 0.5
	var pr := [0, -h * 0.5, r * 0.30, -h * 0.5, r * 0.32, -h * 0.3, r * 0.70, -h * 0.2, r * 0.80, -h, r + 0.0012, -h, r + 0.0012, -h * 0.82]
	for k in 4:
		var y := lerpf(-h * 0.72, h * 0.72, k / 3.0)
		pr.append_array([r - 0.0002, y - h * 0.10, r - 0.0028, y, r - 0.0002, y + h * 0.10])
	pr.append_array([r + 0.0012, h * 0.82, r + 0.0012, h, 0, h])
	var i := Kit.add(n, Geo.lathe(P(pr), 40), v._m(m), p, X)
	Kit.add(i, Geo.lathe(P([0, 0, 0.0095, 0, 0.0095, 0.009, 0, 0.009]), 6), v._m("boulon*"), Vector3(0, -h * 0.5 - 0.008, 0))
	for k in bolts:
		var a := TAU * k / bolts
		Kit.add(i, Geo.lathe(P([0, 0, 0.0055, 0, 0.0055, 0.005, 0, 0.005]), 6), v._m("boulon*"), Vector3(cos(a), 0, sin(a)) * r * 0.55 + Vector3(0, -h * 0.2 - 0.005, 0))
	v._spin.append([i, ratio])

static func alternator(v: EngineView, n: Node3D, p: Vector3) -> void:
	Kit.add(n, Geo.lathe(P([0, -0.052, 0.030, -0.052, 0.034, -0.048, 0.056, -0.044, 0.064, -0.034, 0.064, -0.014, 0.060, -0.012]), 36), v._m("alu_brut"), p, X)
	Kit.add(n, Geo.lathe(P([0.0605, -0.013, 0.0605, 0.013]), 72, 36, 0.035), v._m("fonte"), p, X)
	Kit.add(n, Geo.lathe(P([0.060, 0.012, 0.064, 0.014, 0.064, 0.034, 0.056, 0.046, 0.036, 0.050, 0.034, 0.058, 0, 0.058]), 36), v._m("alu_brut"), p, X)
	for k in 14:
		var a := TAU * k / 14
		var rd := Vector3(0, cos(a), sin(a))
		for sx: float in [-1.0, 1.0]:
			Kit.add(n, Kit.box(Vector3(0.017, 0.004, 0.010), 0.0015), v._m("trou"), p + rd * 0.0628 + Vector3(sx * 0.024, 0, 0), Vector3(a, 0, 0))
			Kit.add(n, Kit.box(Vector3(0.012, 0.002, 0.007), 0.0008), v._m("cuivre"), p + rd * 0.0638 + Vector3(sx * 0.024, 0, 0), Vector3(a, 0, 0))
	for k in 4:
		var a := TAU * (k + 0.5) / 4
		Kit.add(n, Geo.cyl(0.0042, 0.076, 8), v._m("acier"), p + Vector3(0, cos(a), sin(a)) * 0.066, X)
	Kit.add(n, Geo.extr(Geo.rect(0.034, 0.020, 0.005), 0.020, 0.003), v._m("plastique"), p + Vector3(0.062, 0.02, 0))
	Kit.add(n, Geo.lathe(P([0, 0, 0.007, 0, 0.007, 0.006, 0.003, 0.007, 0.003, 0.016, 0, 0.016]), 6), v._m("cuivre"), p + Vector3(0.058, -0.028, 0.012), X)
	Kit.add(n, Geo.tube([p + Vector3(0.07, -0.028, 0.012), p + Vector3(0.10, -0.03, 0.012), p + Vector3(0.13, -0.07, 0.0), p + Vector3(0.18, -0.09, -0.02)], 0.0065, 8), v._m("rouge_gaine"))
	for y: float in [-1.0, 1.0]:
		Kit.add(n, Geo.extr(Geo.hull([[Vector2(0, 0), 0.030], [Vector2(-0.030, y * 0.072), 0.013]], 20), 0.012, 0.002), v._m("alu_brut"), p + Vector3(-0.040, 0, 0))
		bolt(v, n, p + Vector3(-0.047, y * 0.072, -0.030), Basis(Vector3.BACK, PI / 2), 1.1)

static func starter(v: EngineView, n: Node3D, p: Vector3) -> void:
	Kit.add(n, Geo.lathe(P([0, -0.085, 0.026, -0.085, 0.035, -0.078, 0.0365, -0.070, 0.0365, -0.066, 0.038, -0.064, 0.038, 0.020, 0.0365, 0.022, 0.0365, 0.028, 0.032, 0.050, 0.028, 0.072, 0, 0.072]), 28), v._m("noir"), p, X)
	Kit.add(n, Geo.lathe(P([0.0375, 0.022, 0.041, 0.024, 0.041, 0.034, 0.034, 0.052, 0.030, 0.076, 0, 0.076]), 28), v._m("alu_brut"), p, X)
	Kit.add(n, Geo.lathe(P([0, -0.05, 0.019, -0.05, 0.0215, -0.046, 0.0215, 0.022, 0.018, 0.026, 0, 0.026]), 22), v._m("acier"), p + Vector3(0, 0.058, 0), X)
	Kit.add(n, Geo.lathe(P([0, -0.066, 0.016, -0.064, 0.018, -0.05, 0, -0.05]), 20), v._m("plastique"), p + Vector3(0, 0.058, 0), X)
	Kit.add(n, Geo.extr(Geo.hull([[Vector2(0, 0), 0.046], [Vector2(0, 0.062), 0.024], [Vector2(0.0, -0.055), 0.014]], 24), 0.012, 0.003), v._m("alu_brut"), p + Vector3(0.062, 0, 0))
	for y: float in [0.074, -0.055]: bolt(v, n, p + Vector3(0.055, y, 0), Basis(Vector3.BACK, PI / 2), 1.2)
	for y: float in [0.068, 0.048]: Kit.add(n, Geo.lathe(P([0, 0, 0.0055, 0, 0.0055, 0.005, 0.0025, 0.006, 0.0025, 0.012, 0, 0.012]), 6), v._m("cuivre"), p + Vector3(-0.064, y, 0), Vector3(0, 0, PI / 2))
	Kit.add(n, Geo.tube([p + Vector3(-0.072, 0.068, 0), p + Vector3(-0.10, 0.075, 0), p + Vector3(-0.11, 0.13, 0.01), p + Vector3(-0.05, 0.19, 0.02)], 0.0065, 8), v._m("rouge_gaine"))

static func compressor(v: EngineView, n: Node3D, p: Vector3) -> void:
	Kit.add(n, Geo.lathe(P([0, -0.06, 0.040, -0.06, 0.052, -0.054, 0.054, -0.03, 0.056, -0.028, 0.056, -0.018, 0.052, -0.016, 0.052, 0.040, 0.056, 0.042, 0.056, 0.052, 0.050, 0.062, 0, 0.066]), 32), v._m("alu_brut"), p, X)
	for k in 6:
		var a := TAU * k / 6
		Kit.add(n, Geo.cyl(0.006, 0.085, 8), v._m("alu_brut"), p + Vector3(0.012, cos(a) * 0.054, sin(a) * 0.054), X)
		bolt(v, n, p + Vector3(0.053, cos(a) * 0.050, sin(a) * 0.050), Basis(Vector3.BACK, -PI / 2), 0.7)
	Kit.add(n, Geo.extr(Geo.rect(0.05, 0.026, 0.006), 0.040, 0.003), v._m("alu_usine"), p + Vector3(0.02, 0.060, 0))
	for z: float in [-0.013, 0.013]: Kit.add(n, Geo.tube([p + Vector3(0.02, 0.07, z), p + Vector3(0.02, 0.10, z), p + Vector3(-0.05, 0.10, z * 2.0 - 0.03), p + Vector3(-0.20, 0.03, z * 2.0 - 0.04), p + Vector3(-0.375, 0.03, z * 2.0 - 0.02)], 0.007, 8), v._m("alu_usine"))

static func flywheel(v: EngineView, x: float, r: float) -> void:
	var i := Kit.add(v, Geo.lathe(P([0.0, -0.011, r * 0.35, -0.011, r * 0.36, -0.006, r * 0.62, -0.006, r * 0.63, -0.010, r * 0.96, -0.010, r * 0.97, -0.006, r * 0.97, 0.010, r * 0.94, 0.011, 0, 0.011]), 48), v._m("acier*"), Vector3(x, 0, 0), X)
	v._spin.append([i, 1.0])
	var g := Kit.add(v, Geo.lathe(P([r * 0.965, -0.005, r + 0.004, -0.0045, r + 0.004, 0.0045, r * 0.965, 0.005]), 240, 80, 0.028), v._m("fonte*"), Vector3(x, 0, 0), X)
	v._spin.append([g, 1.0])
	# mécanisme d'embrayage
	var e := Node3D.new()
	v.add_child(e)
	e.position = Vector3(x + 0.011, 0, 0)
	e.rotation = X
	Kit.add(e, Geo.lathe(P([r * 0.80, 0.0, r * 0.82, 0.004, r * 0.74, 0.007, r * 0.70, 0.026, r * 0.56, 0.032, r * 0.50, 0.030]), 40), v._m("zinc*"))
	Kit.add(e, Geo.lathe(P([r * 0.52, 0.027, r * 0.17, 0.034, r * 0.16, 0.030]), 72, 18, 0.05), v._m("fonte*"))
	Kit.add(e, Geo.lathe(P([0.0, 0.004, 0.022, 0.004, 0.022, 0.02, 0.0, 0.02]), 16), v._m("fonte*"))
	for k in 9:
		var a := TAU * k / 9
		Kit.add(e, Geo.lathe(P([0, 0, 0.0065, 0, 0.0065, 0.006, 0, 0.006]), 6), v._m("boulon*"), Vector3(cos(a) * r * 0.78, 0.005, sin(a) * r * 0.78))
	Kit.merge(e, [], [])
	v._spin.append([e, 1.0])

static func oil_filter(v: EngineView, n: Node3D, p: Vector3, sg: float, m: String) -> void:
	Kit.add(n, Geo.lathe(P([0.026, -0.044, 0.036, -0.042, 0.0375, -0.038, 0.0375, -0.034, 0.036, -0.032, 0.036, 0.022]), 36), v._m(m), p, Z * sg)
	Kit.add(n, Geo.lathe(P([0.036, 0.022, 0.0345, 0.036, 0.028, 0.044, 0, 0.045]), 56, 14, 0.05), v._m(m), p, Z * sg)
	Kit.add(n, Geo.cyl(0.040, 0.018, 28), v._m("alu"), p - Vector3(0, 0, sg * 0.052), Z)

# ------------------------------------------------------------------ refroidissement

static func radiator(v: EngineView, n: Node3D, h: float, w: float) -> void:
	Kit.add(n, Kit.box(Vector3(0.030, h - 0.02, w - 0.05), 0.001), v._m("ailettes"))
	for sg: float in [-1.0, 1.0]:
		Kit.add(n, Geo.extr(Geo.rect(0.048, 0.052, 0.012), h, 0.008), v._m("plastique"), Vector3(0, 0, sg * w * 0.5), Vector3(0, 0, PI / 2))
		Kit.add(n, Kit.box(Vector3(0.040, h, 0.008), 0.001), v._m("alu_brut"), Vector3(0, 0, sg * (w * 0.5 - 0.027)))
		for k in 11: Kit.add(n, Kit.box(Vector3(0.056, 0.005, 0.050), 0.002), v._m("plastique"), Vector3(0, lerpf(-h * 0.45, h * 0.45, k / 10.0), sg * (w * 0.5 + 0.002)))
		Kit.add(n, Geo.extr(Geo.rect(w - 0.05, 0.012, 0.002, 2), 0.034, 0.001), v._m("alu_brut"), Vector3(0, sg * (h * 0.5 - 0.006), 0))
		Kit.add(n, Geo.lathe(P([0.017, 0, 0.021, 0.002, 0.021, 0.006, 0.018, 0.008, 0.018, 0.05, 0.016, 0.05]), 20), v._m("plastique"), Vector3(0.012, sg * h * 0.42, -sg * w * 0.375), Vector3(0, 0, -PI / 2))
	Kit.add(n, Geo.lathe(P([0, 0, 0.018, 0, 0.018, 0.012, 0.025, 0.013, 0.026, 0.020, 0.022, 0.023, 0, 0.024]), 24, 6, 0.04), v._m("alu_usine"), Vector3(0, h * 0.5, w * 0.5))

static func fan(v: EngineView, n: Node3D, r: float, h: float, w: float) -> void:
	var o := Geo.rect(w, h, 0.03, 4)
	# buse : cadre ajouré, bras et moteur
	Kit.add(n, Geo.lathe(P([r + 0.004, 0.018, r + 0.004, -0.012, r + 0.012, -0.018, r + 0.034, -0.018, r + 0.034, -0.014, r + 0.014, -0.012, r + 0.009, -0.006, r + 0.009, 0.018, r + 0.004, 0.018]), 48), v._m("plastique"), Vector3.ZERO, X)
	for a: float in [0.35, 1.22, 1.92, 2.79, 3.49, 4.36, 5.06, 5.93]:
		Kit.add(n, Kit.box(Vector3(0.010, r - 0.03, 0.007), 0.002), v._m("plastique"), Vector3(0.018, cos(a), sin(a)) * Vector3(1, r * 0.5 + 0.02, r * 0.5 + 0.02), Vector3(a, 0, 0))
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var c := Vector2(sz * w * 0.5, sy * h * 0.5)
			Kit.add(n, Geo.tube([Vector3(-0.016, c.y * 0.96, c.x * 0.94), Vector3(-0.016, sy * r * 0.76, sz * r * 0.76)], 0.009, 8), v._m("plastique"))
	Kit.add(n, Geo.lathe(P([0, 0.0, 0.040, 0.0, 0.042, 0.004, 0.042, 0.034, 0.036, 0.040, 0.012, 0.042, 0, 0.042]), 28), v._m("noir"), Vector3(0.014, 0, 0), X)
	var hub := Node3D.new()
	n.add_child(hub)
	hub.rotation = X
	Kit.add(hub, Geo.lathe(P([0, -0.020, 0.030, -0.018, 0.044, -0.010, 0.046, 0.012, 0, 0.012]), 28), v._m("plastique*"))
	Kit.add(hub, Geo.lathe(P([r - 0.006, -0.010, r - 0.003, -0.010, r - 0.003, 0.010, r - 0.006, 0.010, r - 0.006, -0.010]), 40), v._m("plastique*"))
	for k in 7:
		var b := Kit.add(hub, Geo.extr(Geo.fillet([Vector3(-0.030, -0.004, 0.001), Vector3(0.0, 0.004, 0.02), Vector3(0.032, 0.006, 0.001), Vector3(0.032, 0.0085, 0.001), Vector3(0.0, 0.0075, 0.02), Vector3(-0.030, -0.001, 0.001)], 3), r - 0.045, 0.0008), v._m("plastique*"))
		var a := TAU * k / 7
		b.transform = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.42), Basis(Vector3.UP, a) * Vector3((r + 0.035) * 0.5, 0, 0))
	Kit.merge(hub, [], [])
	v._spin.append([hub, -0.6])

static func battery(v: EngineView, n: Node3D) -> void:
	Kit.add(n, Geo.extr(Geo.rect(0.24, 0.135, 0.006), 0.17, 0.005), v._m("plastique"), Vector3(0, -0.015, 0))
	Kit.add(n, Geo.extr(Geo.rect(0.244, 0.030, 0.005), 0.174, 0.004), v._m("plastique"), Vector3(0, 0.068, 0))
	Kit.add(n, Geo.extr(Geo.rect(0.16, 0.055, 0.003), 0.003, 0.001), v._m("jaune"), Vector3(-0.086, -0.012, 0))
	for k in 6: Kit.add(n, Geo.lathe(P([0, 0, 0.010, 0, 0.010, 0.003, 0, 0.003]), 16), v._m("noir"), Vector3(-0.035, 0.083, -0.09 + k * 0.036))
	for z: float in [-0.085, 0.085]:
		var c := "rouge_gaine" if z > 0 else "caoutchouc"
		Kit.add(n, Geo.lathe(P([0, 0, 0.0095, 0, 0.0085, 0.017, 0, 0.017]), 16), v._m("zinc"), Vector3(0.045, 0.083, z))
		Kit.add(n, Geo.extr(Geo.rect(0.028, 0.012, 0.004), 0.040, 0.003), v._m("or"), Vector3(0.050, 0.092, z))
		Kit.add(n, Geo.tube([Vector3(0.07, 0.092, z), Vector3(0.10, 0.095, z), Vector3(0.115, 0.05, z * 0.9), Vector3(0.11, -0.05, z * 0.8)], 0.0065, 8), v._m(c))
	Kit.add(n, Kit.box(Vector3(0.19, 0.008, 0.26), 0.002), v._m("acier"), Vector3(0, -0.087, 0))

## Intercooler air-air et ses boîtes à air.
static func cooler(v: EngineView, n: Node3D, c: Vector3, w: float, h: float) -> void:
	Kit.add(n, Kit.box(Vector3(0.055, h, w), 0.001), v._m("ailettes"), c)
	for sg: float in [-1.0, 1.0]:
		Kit.add(n, Geo.extr(Geo.rect(0.06, 0.062, 0.018), h + 0.004, 0.012), v._m("alu_brut"), c + Vector3(0, 0, sg * (w * 0.5 + 0.022)), Vector3(0, 0, PI / 2))
		Kit.add(n, Kit.box(Vector3(0.060, 0.005, w), 0.001), v._m("alu_brut"), c + Vector3(0, sg * h * 0.5, 0))

static func spark(v: EngineView, n: Node3D, t: Transform3D) -> void:
	for q in [[P([0, -0.052, 0.0055, -0.050, 0.0062, -0.022]), "acier", 12], [P([0.0062, -0.022, 0.0105, -0.021, 0.0105, -0.008, 0.0085, -0.005]), "acier", 6], [P([0.0075, -0.006, 0.0055, 0.002, 0.0058, 0.006, 0.0052, 0.010, 0.0055, 0.014, 0.0048, 0.024, 0, 0.024]), "blanc", 12], [P([0, 0.024, 0.003, 0.024, 0.003, 0.032, 0, 0.032]), "or", 8]]:
		var i := Kit.add(n, Geo.lathe(q[0], q[2]), v._m(q[1]))
		i.transform = t
