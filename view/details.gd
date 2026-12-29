class_name Details
extends RefCounted
## Habillage du moteur : écran thermique, faisceaux, tresse de masse, durites, supports, plaques et étiquettes, machine hybride.

static func build(v: EngineView) -> void:
	var s := v.spec
	if s.is_ev() or s.is_rotary(): return
	var nb := v._bank.size()
	var l := v.length
	var bore := s.bore * 0.001
	var hh := 0.115 if s.valvetrain == "DACT" else (0.09 if s.valvetrain == "SACT" else 0.075)
	var narrow := s.layout == "V" and s.angle < 20.0
	var wide := bore * 1.32 if not (narrow or s.layout == "W") else bore * 1.95
	var cw := v._cw
	var top: float = v.deck + hh
	var water := s.cooling == "eau"
	var head: Node3D = v.parts.get("culasse", v)
	# plaque moteur rivetée et marquage de fonderie, sur le flanc
	var fl := Vector3(-l * 0.18, v._r * 0.35, cw * 0.485)
	_plate(v, v, fl, Basis(Vector3.RIGHT, PI / 2), "%s  %07d" % [s.id.trim_prefix(s.id.left(2)).to_upper(), 1000000 + hash(s.id) % 8999999], 0.075, "alu_usine")
	_text(v, v, "%d" % s.cc + (" HDI" if s.is_diesel() and s.maker in ["Peugeot", "Citroën"] else " CM3"), Vector3(l * 0.24, v._r * 0.42, cw * 0.489), Basis(Vector3.RIGHT, PI / 2), 0.055, "alu" if v._body_mat() == "alu" else "fonte", 0.0022)
	# manocontact d'huile
	var oc := Vector3(-l * 0.02, -v._r * 0.35, cw * 0.5 + 0.002)
	Kit.add(v, Geo.lathe(Pieces.P([0, 0, 0.0115, 0, 0.0115, 0.008, 0.009, 0.010, 0.009, 0.026, 0.005, 0.030, 0, 0.030]), 6), v._m("or"), oc, Pieces.Z)
	Pieces.plug(v, v, oc + Vector3(0, 0, 0.028), Basis(Vector3.RIGHT, PI / 2), "noir")
	# tresse de masse, du bloc au châssis
	var g0 := Vector3(l * 0.46, v._r * 1.1, -cw * 0.46)
	Kit.add(v, Geo.tube([g0, g0 + Vector3(0.03, -0.01, -0.03), g0 + Vector3(0.08, -0.07, -0.06), g0 + Vector3(0.13, -0.08, -0.05)], 0.0060, 8), v._m("tresse"))
	for p: Vector3 in [g0, g0 + Vector3(0.13, -0.08, -0.05)]:
		Kit.add(v, Geo.lathe(Pieces.P([0.004, -0.001, 0.011, -0.001, 0.011, 0.001, 0.004, 0.001]), 18), v._m("cuivre"), p, Pieces.Z)
		Kit.add(v, Geo.lathe(Pieces.P([0, 0, 0.0075, 0, 0.0075, 0.006, 0, 0.006]), 6), v._m("boulon"), p, -Pieces.Z)
	_mounts(v, cw, l, nb)
	_shield(v, wide, hh, nb)
	_front_loom(v, wide, hh, nb, cw)
	if v.parts.has("bobines") and nb == 1 or v.parts.has("bobines") and s.layout == "V" and not narrow: _coil_loom(v, wide, hh)
	if water:
		# durites de chauffage, vers le tablier
		var hx := Vector3(l * 0.5, v.deck - 0.02, -wide * 0.30 if nb == 1 else -0.045)
		for k in 2:
			var p := hx + Vector3(0, -0.055 * k, (0.012 if nb == 1 else 0.09) * k)
			Kit.add(head if k == 0 else v, Geo.lathe(Pieces.P([0.0125, -0.004, 0.0125, 0.0, 0.0085, 0.002, 0.0085, 0.020, 0, 0.020]), 18), v._m("zinc"), p, Pieces.X * Vector3(1, 1, 1))
			Pieces.hose(v, v, [p + Vector3(0.004, 0, 0), p + Vector3(0.035, 0.0, 0), p + Vector3(0.075, 0.025 + 0.01 * k, -0.03), p + Vector3(0.13, 0.05, -0.05 - 0.02 * k), p + Vector3(0.20, 0.045, -0.055 - 0.03 * k)], 0.0105, "caoutchouc")
		# sonde de température et son fil
		if s.has_ecu(): Pieces.plug(v, head, v._bank[0].transform.basis * Vector3(-l * 0.44, v.deck + hh * 0.5, -(wide * 0.54 + 0.026)), Basis(Vector3.RIGHT, -PI / 2), "vert")
	if s.has_ecu(): _sensor(v, wide, hh, nb)
	_fuel(v, wide, hh, nb)
	_vacuum(v, nb)
	_stickers(v, wide, hh, nb, top)
	if s.assist_kw > 0.0: _hybrid(v, cw)

static func _text(v: EngineView, n: Node3D, txt: String, p: Vector3, b: Basis, w: float, m: String, depth := 0.0012) -> MeshInstance3D:
	var t := TextMesh.new()
	t.text = txt
	t.font_size = 16
	t.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf") if ResourceLoader.exists("res://assets/fonts/BarlowCondensed-SemiBold.ttf") else null
	t.pixel_size = w / maxf(txt.length() * 7.4, 1.0)
	t.curve_step = 2.0
	t.depth = depth
	var i := Kit.add(n, t, v._m(m))
	i.transform = Transform3D(b * Basis(Vector3.RIGHT, -PI / 2), p)
	return i

## Plaque mince dans le plan (x, z) de la base `b`, avec un texte ; b.y est la normale.
static func _plate(v: EngineView, n: Node3D, p: Vector3, b: Basis, txt: String, w: float, m: String, ink := "noir") -> void:
	var i := Kit.add(n, Kit.box(Vector3(w, 0.0012, w * 0.30), 0.0004), v._m(m))
	i.transform = Transform3D(b, p)
	_text(v, n, txt, p + b * Vector3(0, 0.0009, 0), b, w * 0.86, ink, 0.0006)
	if m == "alu_usine":
		for sg: float in [-1.0, 1.0]:
			var r := Kit.add(n, Geo.sphere(0.0022), v._m("acier"))
			r.transform = Transform3D(b, p + b * Vector3(sg * w * 0.465, 0.0006, 0))

static func _mounts(v: EngineView, cw: float, l: float, nb: int) -> void:
	for sg: float in ([-1.0] if nb == 1 else [-1.0, 1.0]):
		var c := Vector3(l * 0.10, -v._r * 0.2, sg * (cw * 0.5 + 0.002))
		var o := Geo.fillet([Vector3(0, 0.045, 0.004), Vector3(0.012, 0.045, 0.004), Vector3(0.060, 0.010, 0.010), Vector3(0.066, -0.004, 0.004), Vector3(0.014, -0.004, 0.012), Vector3(0.012, -0.045, 0.004), Vector3(0, -0.045, 0.004)], 3)
		var br := Kit.add(v, Geo.extr(o, 0.052, 0.003), v._m("fonte"))
		br.transform = Transform3D(Basis() if sg > 0.0 else Basis(Vector3.UP, PI), c)
		for e: float in [-1.0, 1.0]: Pieces.bolt(v, v, c + Vector3(e * 0.016, 0.034, sg * 0.011), Basis(Vector3.RIGHT, PI / 2 * sg), 0.95)
		var r := c + Vector3(0, -0.006, sg * 0.046)
		Kit.add(v, Geo.lathe(Pieces.P([0, -0.036, 0.020, -0.036, 0.022, -0.033, 0.022, -0.030, 0.017, -0.026, 0.0165, -0.010, 0.022, -0.004, 0.022, 0.0, 0, 0.0]), 28), v._m("caoutchouc"), r)
		Kit.add(v, Geo.cyl(0.0235, 0.004, 28), v._m("zinc"), r + Vector3(0, -0.038, 0))
		Kit.add(v, Geo.cyl(0.0045, 0.022, 10), v._m("boulon"), r + Vector3(0, -0.050, 0))

## Tôle emboutie au-dessus du collecteur d'échappement.
static func _shield(v: EngineView, wide: float, hh: float, nb: int) -> void:
	var s := v.spec
	if nb != 1 or s.year0 < 1994 or s.cooling == "air" or s.maker in ["Ferrari", "Honda", "Porsche"] or s.valvetrain != "DACT" and not s.is_diesel(): return
	var n: Node3D = v.parts["echappement"]
	var c := Vector3(-v.length * 0.06, v.deck + hh * 0.4 - 0.012, wide * 0.565 + 0.052)
	var len_ := v.length * 0.70
	var shell := func(r: float, th: float) -> PackedVector2Array:
		var o := PackedVector2Array()
		for k in 15: o.append(Vector2.from_angle(lerpf(PI * 0.86, PI * 0.06, k / 14.0)) * r)
		for k in 15: o.append(Vector2.from_angle(lerpf(PI * 0.06, PI * 0.86, k / 14.0)) * (r - th))
		return o
	Kit.add(n, Geo.extr(shell.call(0.054, 0.0014), len_, 0.0004, 1), v._m("alu_brut"), c)
	for k in 7: Kit.add(n, Geo.extr(shell.call(0.0562, 0.0030), 0.007, 0.0018, 2), v._m("alu_brut"), c + Vector3(lerpf(-len_ * 0.42, len_ * 0.42, k / 6.0), 0, 0))
	for e: float in [-1.0, 1.0]:
		Kit.add(n, Geo.extr(shell.call(0.0565, 0.0034), 0.004, 0.001, 1), v._m("alu_brut"), c + Vector3(e * len_ * 0.496, 0, 0))
		Pieces.bolt(v, n, c + Vector3(e * len_ * 0.30, sin(1.25) * 0.0565, cos(1.25) * 0.0565), Basis(Vector3.RIGHT, PI / 2 - 1.25), 0.9)

## Faisceau avant : alternateur, manocontact, capteurs, avec ses attaches.
static func _front_loom(v: EngineView, wide: float, hh: float, nb: int, cw: float) -> void:
	var s := v.spec
	var l := v.length
	var z0 := wide * 0.5 + 0.010 if nb == 1 else cw * 0.42
	var y := v._r * 1.55 + 0.02 if nb == 1 else v._r * 1.0
	var a := Vector3(l * 0.47, y, z0 + 0.004)
	var pts := [a + Vector3(0.10, 0.05, -0.05), a, Vector3(l * 0.15, y - 0.006, z0 + 0.008), Vector3(-l * 0.20, y, z0 + 0.006), Vector3(-l * 0.38, y - 0.01, z0 + 0.022)]
	var ecu := s.has_ecu()
	Kit.add(v, Geo.tube(pts, 0.0062, 10, 0.0070 if ecu else 0.0), v._m("plastique" if ecu else "caoutchouc"))
	for k in 3:
		var p: Vector3 = (pts[1] as Vector3).lerp(pts[3], 0.15 + 0.35 * k)
		Kit.add(v, Geo.lathe(Pieces.P([0.0072, -0.004, 0.0084, -0.004, 0.0084, 0.004, 0.0072, 0.004]), 14), v._m("noir"), p, Pieces.X)
		Kit.add(v, Kit.box(Vector3(0.007, 0.016, 0.002), 0.0006), v._m("zinc"), p + Vector3(0, -0.011, -0.006))
	# fil de puissance de l'alternateur, capuchon rouge
	var alt := Vector3(-l * 0.5 + 0.12, v._r * 1.4 + 0.05, cw * 0.5 + 0.11)
	Kit.add(v, Geo.tube([alt, alt + Vector3(0.03, 0.02, -0.01), Vector3(-l * 0.18, y + 0.012, z0 + 0.018), Vector3(l * 0.12, y + 0.008, z0 + 0.014), a + Vector3(0.06, 0.03, -0.02)], 0.0045, 8), v._m("rouge_gaine"))
	Kit.add(v, Geo.lathe(Pieces.P([0, 0, 0.0085, 0, 0.0085, 0.010, 0.0055, 0.016, 0, 0.016]), 14), v._m("rouge_gaine"), alt, -Pieces.X)

static func _coil_loom(v: EngineView, wide: float, hh: float) -> void:
	var n: Node3D = v.parts["bobines"]
	for bk in v._bank.size():
		var b := v._bank[bk].transform.basis
		var y := v.deck + hh + 0.052
		var z := -0.052
		var at := func(p: Vector3) -> Vector3: return b * p
		var i := Kit.add(n, Geo.tube([Vector3(-v.length * 0.44, y, z), Vector3(-v.length * 0.1, y + 0.003, z - 0.003), Vector3(v.length * 0.25, y, z), Vector3(v.length * 0.49, y - 0.004, z), Vector3(v.length * 0.5 + 0.05, y - 0.05, z - 0.02)], 0.0052, 8, 0.0068), v._m("plastique"))
		i.transform = Transform3D(b, Vector3.ZERO)
		for p in v._pist:
			var g: Node3D = (p[0] as Node3D).get_parent()
			if g.get_parent() != v._bank[bk]: continue
			var x := g.position.x
			for q: float in ([-0.0022, 0.0022] if v.spec.cyl <= 12 else [0.0]): Kit.add(n, Geo.tube([at.call(Vector3(x + 0.012 + q, y, z)), at.call(Vector3(x + 0.006 + q, y + 0.009, z + 0.012)), at.call(Vector3(x + q, y - 0.002, z + 0.022))], 0.0013, 4), v._m("rouge_gaine" if q > 0.0 else "jaune"))
			Kit.add(n, Geo.lathe(Pieces.P([0.0058, -0.005, 0.0066, 0.0, 0.0058, 0.005]), 10), v._m("noir"), at.call(Vector3(x + 0.014, y, z)), Pieces.X)

## Capteur de pression sur le répartiteur, électrovanne et sa durite.
static func _sensor(v: EngineView, wide: float, hh: float, nb: int) -> void:
	if v._tb == Vector3.ZERO or v.spec.feed == "carbu": return
	var n: Node3D = v.parts["admission"]
	var p := v._tb + Vector3(v.length * 0.30, 0.050 if nb == 1 else 0.047, -0.012 if nb == 1 else 0.055)
	Kit.add(n, Kit.box(Vector3(0.040, 0.016, 0.022), 0.003), v._m("noir"), p + Vector3(0, 0.006, 0))
	Kit.add(n, Kit.box(Vector3(0.014, 0.012, 0.016), 0.002), v._m("plastique"), p + Vector3(0.026, 0.008, 0))
	Kit.add(n, Geo.tube([p + Vector3(0.033, 0.008, 0), p + Vector3(0.055, 0.016, 0.004), p + Vector3(0.080, 0.012, 0.024)], 0.0030, 7), v._m("caoutchouc"))
	Kit.add(n, Geo.lathe(Pieces.P([0, 0, 0.0055, 0, 0.0055, 0.005, 0, 0.005]), 6), v._m("boulon"), p + Vector3(-0.015, 0.014, 0))
	# étiquette d'électrovanne à code-barres
	Kit.add(n, Kit.box(Vector3(0.022, 0.0006, 0.014), 0.0002), v._m("blanc"), p + Vector3(0.002, 0.0143, 0))
	for k in 6: Kit.add(n, Kit.box(Vector3(0.0008 + 0.0008 * (k % 3), 0.0003, 0.008), 0.0001), v._m("noir"), p + Vector3(-0.006 + k * 0.0029, 0.0147, 0))

## Arrivée et retour de carburant, raccords rapides.
static func _fuel(v: EngineView, wide: float, hh: float, nb: int) -> void:
	var s := v.spec
	if not v.parts.has("injecteurs"): return
	var n: Node3D = v.parts["injecteurs"]
	var h := v._inj_at.get(0, Vector3.ZERO) as Vector3
	var e := Vector3(v.length * 0.45 + 0.03, h.y + 0.030, h.z + signf(h.z) * 0.022)
	for k in 2:
		var a := e + Vector3(0, -0.012 * k, 0.014 * k)
		Kit.add(n, Geo.lathe(Pieces.P([0, -0.010, 0.0075, -0.010, 0.0085, -0.004, 0.0085, 0.008, 0.0055, 0.012, 0, 0.012]), 14), v._m("vert" if k == 0 else "noir"), a + Vector3(0.010, 0, 0), Pieces.X)
		Kit.add(n, Geo.tube([a + Vector3(0.018, 0, 0), a + Vector3(0.045, 0.002, 0), a + Vector3(0.080, -0.04, -0.01), a + Vector3(0.10, -0.13, 0.0)], 0.0046, 9), v._m("noir"))
	if s.is_diesel():
		# rampe de retour des injecteurs
		var pr: Variant = null
		for c in s.cyl:
			if not v._inj_at.has(c): continue
			var q: Vector3 = v._inj_at[c] + Vector3(0, 0.040, signf(v._inj_at[c].z) * 0.022)
			Kit.add(n, Geo.lathe(Pieces.P([0, -0.006, 0.0042, -0.006, 0.0042, 0.006, 0, 0.006]), 10), v._m("noir"), q, Pieces.X)
			if pr != null and (pr as Vector3).distance_to(q) < 0.16: Kit.add(n, Geo.tube([pr, (pr as Vector3).lerp(q, 0.5) + Vector3(0, 0.016, 0), q], 0.0023, 7), v._m("caoutchouc"))
			pr = q

## Prise de dépression du servofrein, avec clapet.
static func _vacuum(v: EngineView, nb: int) -> void:
	if v._tb == Vector3.ZERO or v.spec.feed == "carbu": return
	var n: Node3D = v.parts["admission"]
	var p := v._tb + Vector3(v.length * 0.96, 0.012, 0.0)
	var m := p.lerp(p + Vector3(0.12, 0.05, 0.02), 0.6)
	Kit.add(n, Geo.tube([p, p + Vector3(0.03, 0.004, 0), m, p + Vector3(0.13, 0.055, 0.03), p + Vector3(0.20, 0.05, 0.05)], 0.0068, 10), v._m("caoutchouc"))
	Kit.add(n, Geo.lathe(Pieces.P([0.007, -0.016, 0.0095, -0.014, 0.0115, -0.004, 0.0115, 0.004, 0.0095, 0.014, 0.007, 0.016]), 16), v._m("blanc"), m, Pieces.X + Vector3(0, 0, 0.4))

static func _stickers(v: EngineView, wide: float, hh: float, nb: int, top: float) -> void:
	var s := v.spec
	var n: Node3D = v.parts["couvre_culasse"]
	var b := v._bank[0].transform.basis
	if s.year0 >= 1990 and s.cooling == "eau":
		var oil := "0W-20" if s.year0 >= 2017 else ("5W-30" if s.year0 >= 2003 else "10W-40")
		# rappel d'huile près du bouchon de remplissage
		var p := b * Vector3(v.length * 0.36 - 0.052, top + 0.0665 if not (s.valvetrain == "DACT" and s.year0 < 2002) else top + 0.058, wide * 0.5 * 0.40)
		_plate(v, n, p, b, "HUILE " + oil, 0.042, "jaune")
	if v.parts.has("alternateur") and s.year0 >= 1985:
		var c := Vector3(-v.length * 0.5 + 0.075, v._r * 1.4 + 0.05, v._cw * 0.5 + 0.11)
		_plate(v, v.parts["alternateur"], c + Vector3(0, 0.0665, 0.012), Basis(Vector3.RIGHT, 0.18), "14V 120A", 0.030, "blanc")

## Machine électrique en sortie de vilebrequin, boîtier de puissance et câbles orange.
static func _hybrid(v: EngineView, cw: float) -> void:
	var R := v.spec.stroke * 0.001 * 1.55 + 0.05 + 0.022
	var x := v.length * 0.5 + 0.010
	Kit.add(v, Geo.lathe(Pieces.P([R, 0.0, R + 0.020, 0.0, R + 0.022, 0.004, R + 0.022, 0.058, R + 0.020, 0.062, R, 0.062, R, 0.0]), 72), v._m("alu_brut"), Vector3(x, 0, 0), Pieces.X * -1.0)
	for k in 5: Kit.add(v, Geo.lathe(Pieces.P([R + 0.020, -0.0018, R + 0.028, -0.0010, R + 0.028, 0.0010, R + 0.020, 0.0018]), 72), v._m("alu_brut"), Vector3(x + 0.010 + k * 0.0105, 0, 0), Pieces.X)
	# bobinages visibles par l'arrière
	for k in 24:
		var a := TAU * k / 24
		Kit.add(v, Kit.box(Vector3(0.010, 0.017, 0.016), 0.004), v._m("cuivre"), Vector3(x + 0.060, cos(a) * (R - 0.004), sin(a) * (R - 0.004)), Vector3(a, 0, 0))
	var c := Vector3(x + 0.028, R + 0.050, -0.03)
	Kit.add(v, Geo.extr(Geo.rect(0.16, 0.042, 0.008), 0.10, 0.005, 3), v._m("alu_brut"), c)
	Kit.add(v, Geo.extr(Geo.rect(0.166, 0.006, 0.002, 2), 0.106, 0.002), v._m("alu_usine"), c + Vector3(0, 0.022, 0))
	_plate(v, v, c + Vector3(0.0, 0.0262, 0.035), Basis(Vector3.UP, PI / 2), "HYBRIDE  %d KW" % v.spec.assist_kw, 0.07, "jaune")
	for k in 3:
		var p := c + Vector3(0.050, 0.0, -0.045 + k * 0.032)
		Kit.add(v, Geo.lathe(Pieces.P([0.0075, -0.004, 0.0115, -0.002, 0.0115, 0.012, 0.0085, 0.016]), 16), v._m("orange"), p, -Pieces.X)
		Kit.add(v, Geo.tube([p, p + Vector3(0.035, 0, 0), p + Vector3(0.050, -0.03, -0.01), p + Vector3(0.024, -0.062, -0.02 + 0.006 * k)], 0.0066, 10), v._m("orange"))
	for k in 4: Pieces.bolt(v, v, c + Vector3(0.042 if k % 2 else -0.042, 0.025, 0.070 if k < 2 else -0.070), Basis.IDENTITY, 0.7)
