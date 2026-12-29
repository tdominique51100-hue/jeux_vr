class_name EngineSkin
extends RefCounted
## Formes propres à chaque famille de moteurs, choisies par EngineLook : couvre-culasses, admissions,
## collecteurs, habillages et ligne d'échappement complète.

static func P(a: Array) -> PackedVector2Array: return Pieces.P(a)

## Section arrondie (z, y) posée sur y = 0.
static func dome(w: float, h: float, r: float, slope := 0.94) -> PackedVector2Array:
	return Geo.fillet([Vector3(-w, 0, 0.001), Vector3(w, 0, 0.001), Vector3(w * slope, h, r), Vector3(-w * slope, h, r)], 6)

static func bar(v: EngineView, n: Node3D, m: String, bas: Basis, pos: Vector3, w: float, h: float, l: float, r := 0.002) -> void:
	v._on(n, Geo.extr(Geo.rect(w, h, r, 2), l, minf(r, l * 0.3), 2), m, bas, pos, Vector3.ZERO, true)

static func text(v: EngineView, n: Node3D, bas: Basis, pos: Vector3, txt: String, w: float, m: String, h := 0.024) -> void:
	if txt == "": return
	var k := minf(w, h * txt.length() * 0.62)
	Details._text(v, n, txt, bas * pos, bas, k, m, 0.0032)

# ------------------------------------------------------------------ couvre-culasses

static func cover(v: EngineView, n: Node3D, bas: Basis, bk: int, wide: float, hh: float, per: int, x0: float, pitch: float) -> void:
	var k: Dictionary = v.look
	var m: String = k.cover_mat
	var y := v.deck + hh + 0.003
	var w := wide * 0.5
	var L := v.length
	var tm: String = k.txt_mat
	var hy := 0.055          # hauteur du sommet, pour le bouchon et le reniflard
	var fz := w * 0.58
	var out := 1.0 if bk == 0 else -1.0
	var flange := func(ww: float) -> void:
		bar(v, n, m, bas, Vector3(0, y + 0.0045, 0), ww * 2.0, 0.009, L * 0.99)
		v._on(n, Geo.extr(Geo.rect(ww * 1.97, 0.003, 0.001, 1), L * 0.985, 0.0005, 1), "caoutchouc", bas, Vector3(0, y - 0.0005, 0))
	var bolts := func(ww: float, step: float, yy := 0.009) -> void:
		var c := maxi(int(L / step), 3)
		for i in c + 1:
			for sg: float in [-1.0, 1.0]: Pieces.bolt(v, n, bas * Vector3(lerpf(-L * 0.47, L * 0.47, float(i) / c), y + yy, sg * ww), bas, 0.75)
	match str(k.cover):
		"bosses", "cosworth":
			flange.call(w * 1.05); bolts.call(w, 0.075)
			var o := Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.96, 0.034, 0.016), Vector3(w * 0.78, 0.054, 0.016), Vector3(w * 0.42, 0.054, 0.016), Vector3(w * 0.25, 0.020, 0.010),
				Vector3(-w * 0.25, 0.020, 0.010), Vector3(-w * 0.42, 0.054, 0.016), Vector3(-w * 0.78, 0.054, 0.016), Vector3(-w * 0.96, 0.034, 0.016)], 5)
			v._on(n, Geo.extr(o, L * 0.965, 0.010, 4), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for sg: float in [-1.0, 1.0]:
				for e: float in [-1.0, 1.0]: v._on(n, Geo.lathe(P([0, 0, w * 0.27, 0, w * 0.26, 0.006, w * 0.19, 0.008, w * 0.18, 0.005, 0, 0.005]), 28), m, bas, Vector3(e * L * 0.481, y + 0.030, sg * w * 0.60), Vector3(0, 0, -PI / 2 * e))
			if k.cover == "cosworth":
				# ponts coulés entre les puits de bougie, grandes lettres en relief sur les deux bossages
				for i in per + 1: bar(v, n, m, bas, Vector3(clampf(x0 + pitch * (i - 0.5), -L * 0.46, L * 0.46), y + 0.036, 0), w * 0.9, 0.032, 0.016, 0.004)
				text(v, n, bas, Vector3(0, y + 0.0555, -w * 0.60), "FORD", L * 0.5, tm, 0.032)
			text(v, n, bas, Vector3(-L * 0.04, y + 0.0555, w * 0.60), k.txt, L * 0.62, tm, 0.026)
		"jumeaux":
			# un couvercle par arbre à cames, fond de culasse nu entre les deux
			for sg: float in [-1.0, 1.0]:
				var z := sg * w * 0.62
				bar(v, n, m, bas, Vector3(0, y + 0.004, z), w * 0.86, 0.008, L * 0.99)
				v._on(n, Geo.extr(dome(w * 0.37, 0.060, w * 0.30, 0.92), L * 0.955, 0.010, 4), m, bas, Vector3(0, y, z), Vector3.ZERO, true)
				for e: float in [-1.0, 1.0]: v._on(n, Geo.lathe(P([0, 0, w * 0.26, 0, w * 0.25, 0.007, w * 0.10, 0.010, 0, 0.010]), 28), m, bas, Vector3(e * L * 0.476, y + 0.030, z), Vector3(0, 0, -PI / 2 * e))
				for i in per + 1:
					for q: float in [-1.0, 1.0]: Pieces.bolt(v, n, bas * Vector3(clampf(x0 + pitch * (i - 0.5), -L * 0.47, L * 0.47), y + 0.008, z + q * w * 0.40), bas, 0.7)
				for i in 3: bar(v, n, m, bas, Vector3(0, y + 0.0600, z + (i - 1) * w * 0.17 + w * 0.02), 0.003, 0.004, L * 0.18, 0.001)
			text(v, n, bas, Vector3(-L * 0.02, y + 0.0605, w * 0.62), k.txt, L * 0.55, tm, 0.028)
			bar(v, n, "alu_usine", bas, Vector3(0, y - 0.001, 0), w * 0.40, 0.004, L * 0.95, 0.001)
			hy = 0.058; fz = w * 0.62
		"dome":
			# grand couvercle lisse à épaules rondes, nervures longues
			flange.call(w * 1.05); bolts.call(w, 0.062)
			hy = 0.070
			v._on(n, Geo.extr(dome(w * 0.97, hy, 0.030, 0.90), L * 0.965, 0.014, 5), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in 6: bar(v, n, m, bas, Vector3(0, y + hy + 0.0005, -out * w * (0.30 + i * 0.085)), 0.0035, 0.005, L * 0.84, 0.0012)
			text(v, n, bas, Vector3(-L * 0.05, y + hy + 0.0005, out * w * 0.36), k.txt, L * 0.4, tm, 0.026)
		"plat", "ls":
			flange.call(w * 1.04); bolts.call(w * 0.99, 0.07)
			hy = 0.046
			var o := Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.90, hy, 0.012), Vector3(w * 0.28, hy, 0.006), Vector3(w * 0.24, hy - 0.010, 0.005), Vector3(-w * 0.24, hy - 0.010, 0.005), Vector3(-w * 0.28, hy, 0.006), Vector3(-w * 0.90, hy, 0.012)], 4)
			v._on(n, Geo.extr(o, L * 0.965, 0.008, 3), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			if k.cover == "ls":
				# bobines séparées, alignées sur une platine au sommet du cache-culbuteurs
				bar(v, n, "noir", bas, Vector3(0, y + hy + 0.004, 0), w * 0.7, 0.005, L * 0.86)
				for i in per:
					var c := Vector3(x0 + pitch * i, y + hy + 0.022, 0)
					bar(v, n, "plastique", bas, c, w * 0.62, 0.032, pitch * 0.52, 0.005)
					for q in 3: bar(v, n, "acier", bas, c + Vector3((q - 1) * 0.008, 0, w * 0.05), w * 0.60, 0.036, 0.002, 0.001)
					var a := bas * (c + Vector3(0, -0.004, out * w * 0.32))
					var b := bas * Vector3(c.x, v.deck + hh * 0.35, out * w * 1.16)
					Kit.add(n, Geo.tube([a, a + bas * Vector3(0, 0.004, out * 0.030), b + bas * Vector3(0, 0.05, out * 0.018), b], 0.0042, 7), v._m("rouge_gaine" if v.spec.induction == "compresseur" else "caoutchouc"))
			else:
				for i in per + 1: bar(v, n, m, bas, Vector3(clampf(x0 + pitch * (i - 0.5), -L * 0.47, L * 0.47), y + hy - 0.004, 0), w * 0.5, 0.010, 0.006)
				for i in 4: bar(v, n, m, bas, Vector3(L * 0.10, y + hy + 0.0005, -w * (0.42 + i * 0.12)), 0.003, 0.004, L * 0.55, 0.001)
			text(v, n, bas, Vector3(-L * 0.06, y + hy + 0.0005, w * 0.58), k.txt, L * 0.5, tm, 0.026)
		"plastique":
			# composite moulé : nervures en grille, marche côté admission, décanteur d'huile intégré
			flange.call(w * 1.05); bolts.call(w, 0.09)
			hy = 0.050
			var o := Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.92, 0.030, 0.008), Vector3(w * 0.40, 0.034, 0.010), Vector3(w * 0.30, hy, 0.010), Vector3(-w * 0.90, hy, 0.014)], 4)
			v._on(n, Geo.extr(o, L * 0.965, 0.006, 3), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in per * 2 + 1: bar(v, n, m, bas, Vector3(lerpf(-L * 0.45, L * 0.45, i / (per * 2.0)), y + 0.032, w * 0.64), w * 0.52, 0.012, 0.0028, 0.001)
			for i in 3: bar(v, n, m, bas, Vector3(0, y + 0.034, w * (0.46 + i * 0.18)), 0.0028, 0.012, L * 0.92, 0.001)
			v._on(n, Geo.lathe(P([0, 0, 0.036, 0, 0.036, 0.012, 0.031, 0.017, 0.012, 0.018, 0.010, 0.014, 0, 0.014]), 36), m, bas, Vector3(-L * 0.22, y + hy - 0.002, -w * 0.45), Vector3.ZERO, true)
			for i in 8: v._on(n, Kit.box(Vector3(0.018, 0.003, 0.0022), 0.0008), m, bas, Vector3(-L * 0.22 + cos(TAU * i / 8) * 0.022, y + hy + 0.016, -w * 0.45 + sin(TAU * i / 8) * 0.022), Vector3(0, -TAU * i / 8, 0), true)
			fz = w * 0.10
		"diesel":
			# cache bas à conduits intégrés et brides d'injecteurs
			flange.call(w * 1.05); bolts.call(w, 0.07)
			hy = 0.040
			v._on(n, Geo.extr(Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.94, 0.028, 0.010), Vector3(w * 0.10, hy, 0.012), Vector3(-w * 0.94, hy, 0.016)], 4), L * 0.965, 0.008, 3), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in per: v._on(n, Geo.extr(Geo.fillet([Vector3(-w * 0.80, 0, 0.004), Vector3(w * 0.70, 0, 0.004), Vector3(w * 0.50, 0.018, 0.010), Vector3(-w * 0.80, 0.022, 0.012)], 3), pitch * 0.34, 0.006, 3), m, bas, Vector3(x0 + pitch * i, y + hy - 0.012, -w * 0.1), Vector3.ZERO, true)
			v._on(n, Geo.lathe(P([0, -0.05, 0.022, -0.05, 0.025, -0.044, 0.025, 0.044, 0.022, 0.05, 0, 0.05]), 24), m, bas, Vector3(-L * 0.18, y + hy + 0.010, w * 0.62), Pieces.X, true)
			fz = w * 0.60
		"etroit":
			# simple arbre : cache étroit et haut, plan de joint décalé
			bar(v, n, m, bas, Vector3(0, y + 0.0045, 0), w * 1.5, 0.009, L * 0.985)
			bar(v, n, "alu", bas, Vector3(0, y - 0.001, 0), w * 2.0, 0.006, L * 0.985)
			hy = 0.066
			v._on(n, Geo.extr(dome(w * 0.66, hy, 0.026, 0.88), L * 0.94, 0.016, 5), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in 5: bar(v, n, m, bas, Vector3(-L * 0.10 + (i - 2) * 0.016, y + hy, 0), w * 0.8, 0.004, 0.005, 0.0015)
			for i in 3: Pieces.bolt(v, n, bas * Vector3((i - 1) * L * 0.36, y + hy, 0), bas, 1.1)
			text(v, n, bas, Vector3(L * 0.10, y + hy + 0.0005, w * 0.12), k.txt, L * 0.36, tm, 0.024)
			fz = 0.0
		"tole":
			# tôle emboutie : lèvre roulée, angles généreux, fixations centrales sur coupelles
			bar(v, n, m, bas, Vector3(0, y + 0.002, 0), w * 1.74, 0.0036, L * 0.97, 0.0015)
			hy = 0.068
			v._on(n, Geo.extr(dome(w * 0.78, hy, 0.030, 0.84), L * 0.93, 0.022, 6), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			v._on(n, Geo.extr(dome(w * 0.56, 0.006, 0.003, 0.96), L * 0.62, 0.0015, 2), m, bas, Vector3(0, y + hy - 0.002, 0), Vector3.ZERO, true)
			for i in 4:
				for sg: float in [-1.0, 1.0]:
					var c := Vector3(lerpf(-L * 0.42, L * 0.42, i / 3.0), y + 0.004, sg * w * 0.83)
					v._on(n, Kit.box(Vector3(0.030, 0.004, 0.014), 0.0015), "acier", bas, c)
					Pieces.bolt(v, n, bas * (c + Vector3(0, 0.002, 0)), bas, 0.9)
			text(v, n, bas, Vector3(0, y + hy + 0.0045, 0), k.txt, L * 0.55, tm, 0.030)
			fz = w * 0.25
		"ailettes":
			# fonte d'alu à ailettes longues et vis centrales
			bar(v, n, m, bas, Vector3(0, y + 0.005, 0), w * 1.72, 0.010, L * 0.98)
			hy = 0.060
			v._on(n, Geo.extr(dome(w * 0.80, hy, 0.014, 0.86), L * 0.95, 0.010, 4), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in 9:
				if i in [3, 4, 5]:
					for e: float in [-1.0, 1.0]: bar(v, n, "alu_usine" if m != "rouge" else m, bas, Vector3(e * L * 0.35, y + hy + 0.003, w * 0.62 * (i - 4) / 4.0), 0.0035, 0.009, L * 0.16, 0.001)
				else: bar(v, n, "alu_usine" if m != "rouge" else m, bas, Vector3(0, y + hy + 0.003, w * 0.62 * (i - 4) / 4.0), 0.0035, 0.009, L * 0.86, 0.001)
			for i in 4: Pieces.bolt(v, n, bas * Vector3(lerpf(-L * 0.40, L * 0.40, i / 3.0), y + hy + 0.004, 0), bas, 1.2)
			text(v, n, bas, Vector3(0, y + hy + 0.0005, 0), k.txt, L * 0.5, tm, 0.026)
			fz = w * 0.80
		"pots":
			# un cache-culbuteurs par cylindre
			hy = 0.066
			for i in per:
				var c := Vector3(x0 + pitch * i, y, 0)
				bar(v, n, m, bas, c + Vector3(0, 0.004, 0), w * 1.72, 0.008, pitch * 0.90, 0.003)
				v._on(n, Geo.extr(dome(w * 0.76, hy, 0.024, 0.90), pitch * 0.80, 0.016, 5), m, bas, c, Vector3.ZERO, true)
				bar(v, n, m, bas, c + Vector3(0, hy, 0), w * 0.9, 0.004, pitch * 0.30, 0.0015)
				Pieces.bolt(v, n, bas * (c + Vector3(0, hy + 0.002, 0)), bas, 1.4)
			text(v, n, bas, Vector3(x0 + pitch * 2, y + hy + 0.0005, w * 0.5), k.txt, pitch * 0.7, tm, 0.018)
			fz = w * 0.30
		"vr":
			# un seul couvercle large pour les deux rangées serrées, six fils qui en sortent
			flange.call(w * 1.05); bolts.call(w, 0.06)
			hy = 0.056
			v._on(n, Geo.extr(dome(w * 0.97, hy, 0.022, 0.93), L * 0.965, 0.016, 5), m, bas, Vector3(0, y, 0), Vector3.ZERO, true)
			for i in 9: bar(v, n, m, bas, Vector3(lerpf(-L * 0.12, L * 0.42, i / 8.0), y + hy, -w * 0.45), w * 0.7, 0.005, 0.006, 0.002)
			text(v, n, bas, Vector3(0, y + hy + 0.0005, w * 0.55), k.txt, L * 0.4, tm, 0.040)
		"air":
			if v.spec.cyl == 2:
				# cache-culbuteurs rond de bicylindre, un seul écrou au centre
				for i in per:
					var c := Vector3(x0 + pitch * i, y, 0)
					v._on(n, Geo.lathe(P([0, 0.050, 0.012, 0.050, 0.030, 0.046, w * 0.80, 0.030, w * 0.92, 0.012, w * 0.94, 0.0, 0, 0]), 40), m, bas, c, Vector3.ZERO, true)
					for q in 5: bar(v, n, m, bas, c + Vector3((q - 2) * 0.012, 0.040, 0), w * 0.9, 0.012, 0.0025, 0.001)
					Pieces.bolt(v, n, bas * (c + Vector3(0, 0.050, 0)), bas, 1.8)
				hy = 0.040
			else:
				# deux couvercles par rangée, haut et bas, sur goujons
				for sg: float in [-1.0, 1.0]:
					bar(v, n, m, bas, Vector3(0, y + 0.005, sg * w * 0.56), w * 0.92, 0.010, L * 0.97, 0.003)
					v._on(n, Geo.extr(dome(w * 0.40, 0.034, 0.012, 0.90), L * 0.93, 0.007, 3), m, bas, Vector3(0, y, sg * w * 0.56), Vector3.ZERO, true)
					for i in 11: bar(v, n, m, bas, Vector3(lerpf(-L * 0.42, L * 0.42, i / 10.0), y + 0.034, sg * w * 0.56), w * 0.60, 0.007, 0.004, 0.001)
					for i in 4:
						for q: float in [-1.0, 1.0]: Pieces.bolt(v, n, bas * Vector3(lerpf(-L * 0.45, L * 0.45, i / 3.0), y + 0.010, sg * w * 0.56 + q * w * 0.42), bas, 0.9)
				hy = 0.034
	# bouchon de remplissage
	if bk == 0 and k.cover != "air":
		if k.cover in ["tole", "ailettes", "pots", "jumeaux"]:
			v._on(n, Geo.lathe(P([0.014, -0.01, 0.014, 0.016, 0.027, 0.017, 0.028, 0.022, 0.027, 0.030, 0.012, 0.033, 0, 0.033]), 40), "acier" if v.spec.year0 < 1994 else "noir", bas, Vector3(L * 0.36, y + hy - 0.006, fz))
		else:
			v._on(n, Geo.lathe(P([0.020, 0, 0.020, 0.010, 0.026, 0.011, 0.027, 0.014, 0.027, 0.024, 0.024, 0.027, 0, 0.027]), 48, 12, 0.07), "plastique" if v.spec.maker != "Volkswagen" else "noir", bas, Vector3(L * 0.36, y + hy - 0.010, fz))
			v._on(n, Kit.box(Vector3(0.036, 0.008, 0.009), 0.003), "plastique" if v.spec.year0 < 2010 else "jaune", bas, Vector3(L * 0.36, y + hy + 0.020, fz))
	# reniflard : il recycle les vapeurs d'huile dans l'admission
	var rz := -w * 0.55
	v._on(n, Geo.lathe(P([0, 0, 0.012, 0, 0.011, 0.012, 0.0075, 0.014, 0.0075, 0.030, 0, 0.030]), 16), m if m != "" else "alu", bas, Vector3(-L * 0.36, y + hy - 0.006, rz))
	var a := bas * Vector3(-L * 0.36, y + hy + 0.020, rz)
	var to := Vector3(-L * 0.30, v.deck + hh * 0.6 + 0.045, -(wide * 0.55 + (0.09 if k.intake == "rail" else 0.17)))
	if k.intake in ["arche", "dessus"]: to = Vector3(-L * 0.47, y + 0.05, -w * 1.1)
	if v._bank.size() > 1: to = Vector3(-L * 0.30, (v.deck * 0.95 if v.spec.layout == "F" else (bas * Vector3(0, v.deck + hh * 0.45, -wide * 0.55 * out)).y + 0.13), 0.06 * out)
	Pieces.hose(v, n, [a, a + bas * Vector3(0.0, 0.026, 0.0), a.lerp(to, 0.45) + Vector3(0, 0.030, 0), to + Vector3(0, 0.015, 0), to], 0.0085, "caoutchouc", false)

# ------------------------------------------------------------------ habillage du dessus

static func cap(v: EngineView, n: Node3D, nb: int, wide: float, hh: float) -> void:
	var k: Dictionary = v.look
	var s := v.spec
	var m: String = k.cap_mat if k.cap_mat != "" else "plastique"
	var L := v.length
	var w := wide * 0.5
	var B := Basis.IDENTITY
	var ink := "noir" if m in ["alu_brut", "alu_usine", "gris"] else "alu_usine"
	var y := v.deck + hh + (0.104 if v.parts.has("bobines") or v.parts.has("allumeur") else 0.072)
	var style: String = k.cap
	if style in ["", "carbu", "soufflante"] or (nb > 1 and not style in ["carenage", "aucun", "plaque", "tuyaux"]): v._top_cover(n, nb, wide, hh); return
	if nb > 1: y = v._tb.y + (0.058 if k.intake in ["valise", "ls"] else 0.078)
	match style:
		"dalle":
			# grand cache insonorisant à deux gorges longues
			v._on(n, Geo.extr(dome(w * 1.10, 0.036, 0.018, 0.92), L * 0.95, 0.009, 4), m, B, Vector3(0, y - 0.018, 0))
			for sg: float in [-1.0, 1.0]:
				bar(v, n, "noir", B, Vector3(0, y + 0.0165, sg * w * 0.52), 0.010, 0.005, L * 0.84)
				bar(v, n, "alu_usine", B, Vector3(0, y + 0.0185, sg * w * 0.52), 0.0022, 0.003, L * 0.80, 0.0008)
			text(v, n, B, Vector3(0, y + 0.0185, w * 0.06), k.cap_txt, L * 0.62, ink, 0.026)
		"vague":
			# petit cache galbé, décalé vers l'avant
			var o := PackedVector2Array()
			for i in 25: o.append(Vector2(lerpf(w * 0.98, -w * 0.98, i / 24.0), 0.018 + 0.012 * sin(i / 24.0 * PI * 1.6)))
			for i in 25: o.append(Vector2(lerpf(-w * 0.98, w * 0.98, i / 24.0), 0.012 * sin((1.0 - i / 24.0) * PI * 1.6)))
			o.reverse()
			v._on(n, Geo.extr(o, L * 0.72, 0.004, 3), m, B, Vector3(L * 0.08, y - 0.014, 0))
			for i in 4: bar(v, n, m, B, Vector3(L * 0.34 - i * 0.016, y + 0.017, 0), w * 1.0, 0.006, 0.006)
			text(v, n, B, Vector3(-L * 0.02, y + 0.0155, w * 0.20), k.cap_txt, L * 0.46, ink, 0.024)
		"carre":
			# bloc anguleux à facettes
			v._on(n, Geo.extr(Geo.fillet([Vector3(-w * 1.05, -0.012, 0.002), Vector3(w * 1.05, -0.012, 0.002), Vector3(w * 1.05, 0.010, 0.004), Vector3(w * 0.45, 0.034, 0.005), Vector3(-w * 0.75, 0.034, 0.005), Vector3(-w * 1.05, 0.016, 0.004)], 3), L * 0.96, 0.008, 2), m, B, Vector3(0, y - 0.010, 0))
			for i in 3: bar(v, n, "noir", B, Vector3(-L * 0.36 + i * 0.030, y + 0.024, -w * 0.15), w * 1.0, 0.004, 0.012)
			text(v, n, B, Vector3(L * 0.08, y + 0.0245, -w * 0.1), k.cap_txt, L * 0.5, ink, 0.024)
		"filtre":
			# boîte à air posée sur le moteur, avec son col et ses clips
			v._on(n, Geo.extr(Geo.rect(w * 1.75, 0.045, 0.014, 4), L * 0.80, 0.012, 3), m, B, Vector3(-L * 0.02, y - 0.004, -w * 0.05))
			v._on(n, Geo.extr(Geo.rect(w * 1.70, 0.040, 0.020, 5), L * 0.77, 0.018, 4), m, B, Vector3(-L * 0.02, y + 0.036, -w * 0.05))
			bar(v, n, m, B, Vector3(-L * 0.02, y + 0.018, -w * 0.05), w * 1.86, 0.006, L * 0.84)
			for i in 6: bar(v, n, m, B, Vector3(-L * 0.10 + (i - 2.5) * 0.022, y + 0.056, -w * 0.35), w * 0.9, 0.006, 0.005)
			for i in 3:
				for sg: float in [-1.0, 1.0]: v._on(n, Kit.box(Vector3(0.016, 0.030, 0.003), 0.001), "acier", B, Vector3((i - 1) * L * 0.26 - L * 0.02, y + 0.018, -w * 0.05 + sg * w * 0.94))
			Pieces.hose(v, n, [Vector3(-L * 0.42, y + 0.030, -w * 0.3), Vector3(-L * 0.52, y + 0.030, -w * 0.4), Vector3(-L * 0.60, y - 0.02, -w * 0.9), Vector3(-L * 0.60, y - 0.09, -w * 1.5)], 0.030, "plastique", false, 0.010)
			text(v, n, B, Vector3(L * 0.10, y + 0.0565, w * 0.42), k.cap_txt, L * 0.46, ink, 0.024)
		"bouclier":
			# écran d'insonorisation bombé, pattes visibles, emblème central rond
			v._on(n, Geo.extr(dome(w * 0.92, 0.030, 0.020, 0.80), L * 0.88, 0.008, 4), m, B, Vector3(0, y - 0.012, -w * 0.08))
			v._on(n, Geo.lathe(P([0.040, 0, 0.040, 0.004, 0.036, 0.005, 0.035, 0.002, 0, 0.002]), 48), m, B, Vector3(-L * 0.24, y + 0.018, -w * 0.08))
			for e: float in [-1.0, 1.0]:
				for sg: float in [-1.0, 1.0]:
					v._on(n, Geo.lathe(P([0, 0, 0.014, 0, 0.014, 0.010, 0.010, 0.012, 0.005, 0.012, 0.005, 0.004, 0, 0.004]), 24), m, B, Vector3(e * L * 0.36, y + 0.004, sg * w * 0.66 - w * 0.08))
			text(v, n, B, Vector3(L * 0.10, y + 0.0185, -w * 0.02), k.cap_txt, L * 0.5, ink, 0.030)
		"centrale":
			# plaque de vallée entre les arbres à cames, vissée : elle cache bobines ou fils
			var yy := v.deck + hh + 0.003 + (0.066 if s.year0 < 2002 else 0.064)
			bar(v, n, m, B, Vector3(0, yy, 0), w * 0.62, 0.012, L * 0.90, 0.003)
			bar(v, n, m, B, Vector3(0, yy + 0.006, 0), w * 0.46, 0.006, L * 0.84, 0.002)
			for i in 6: Pieces.bolt(v, n, Vector3(lerpf(-L * 0.43, L * 0.43, (i / 2) / 2.0), yy + 0.006, (0.26 if i % 2 else -0.26) * w), B, 0.7)
			text(v, n, B, Vector3(0, yy + 0.0095, 0), k.cap_txt, L * 0.7, "rouge_gaine" if s.maker == "Honda" and m == "noir_craquele" else ink, 0.022)
		"rampes":
			# deux capots longs : injecteurs d'un côté, bobines au centre
			for q in [[-w * 0.62, w * 0.62], [w * 0.10, w * 0.74]]:
				v._on(n, Geo.extr(dome(q[1] * 0.5, 0.030, 0.012, 0.92), L * 0.93, 0.006, 3), m, B, Vector3(0, y - 0.020, q[0]))
				for i in 11: bar(v, n, m, B, Vector3(lerpf(-L * 0.42, L * 0.42, i / 10.0), y + 0.010, q[0]), q[1] * 0.8, 0.004, 0.006, 0.0015)
			text(v, n, B, Vector3(0, y + 0.0125, w * 0.10), k.cap_txt, L * 0.4, ink, 0.022)
		"carenage":
			v._on(n, Geo.extr(Geo.fillet([Vector3(-0.150, -0.050, 0.006), Vector3(-0.138, -0.050, 0.004), Vector3(-0.100, 0.0, 0.02), Vector3(0.100, 0.0, 0.02), Vector3(0.138, -0.050, 0.004), Vector3(0.150, -0.050, 0.006), Vector3(0.118, 0.014, 0.022), Vector3(0.050, 0.030, 0.016), Vector3(-0.050, 0.030, 0.016), Vector3(-0.118, 0.014, 0.022)], 5), L * 0.70, 0.006, 3), m, B, Vector3(0, y, 0))
			for sg: float in [-1.0, 1.0]:
				for i in 5: v._on(n, Kit.box(Vector3(L * 0.060, 0.004, 0.030), 0.0015), "noir", B, Vector3((i - 2) * L * 0.115, y + 0.0225, sg * 0.083), Vector3(sg * 0.24, 0, 0))
			text(v, n, B, Vector3(0, y + 0.0305, 0), k.cap_txt, L * 0.52, ink, 0.032)
		"plaque":
			if nb == 1:
				bar(v, n, m, B, Vector3(0, v.deck + hh * 0.6 + 0.060, -(wide * 0.55 + 0.17)), 0.050, 0.006, L * 0.6)
				text(v, n, B, Vector3(0, v.deck + hh * 0.6 + 0.0635, -(wide * 0.55 + 0.17)), k.cap_txt, L * 0.5, ink, 0.022)
			else:
				var c := v._tb + Vector3(L * 0.44, 0.052, 0)
				bar(v, n, m, B, c, 0.11, 0.010, L * 0.50, 0.003)
				for i in 4: Pieces.bolt(v, n, c + Vector3(L * (0.22 if i % 2 else -0.22), 0.005, 0.044 if i < 2 else -0.044), B, 0.9)
				text(v, n, B, c + Vector3(0, 0.0055, 0), k.cap_txt, L * 0.42, ink, 0.034)
		"tuyaux":
			# diesel nu : tubulures d'injecteurs en acier, bridées en nappe
			if nb == 1:
				for i in s.cyl:
					var x: float = (v._pist[i][0] as Node3D).get_parent().position.x
					var a := Vector3(x, v.deck + hh * 0.95, -wide * 0.60)
					var q := Vector3(-L * 0.22 + i * 0.013, v._r * 2.0 + 0.055, -(v._cw * 0.5 + 0.075))
					Kit.add(n, Geo.tube([a, a + Vector3(0, 0.045, -0.012), a.lerp(q, 0.45) + Vector3(0, 0.07, -0.045 - 0.004 * i), q + Vector3(0, 0.05, 0), q], 0.0031, 7), v._m("acier"))
					Kit.add(n, Geo.lathe(P([0, 0, 0.0075, 0, 0.0075, 0.012, 0, 0.012]), 6), v._m("or"), a)
			else: bar(v, n, "zinc", B, v._tb + Vector3(L * 0.4, 0.055, 0), 0.05, 0.004, L * 0.3)
		_:
			# rien par-dessus : seulement la patte de levage et l'étiquette de réglage
			var c := Vector3(L * 0.47, y - 0.045, w * 0.2) if nb == 1 else Vector3(L * 0.40, v._topy(hh) + 0.02, 0)
			bar(v, n, "zinc", B, c, 0.045, 0.030, 0.004)
			Pieces.bolt(v, n, c + Vector3(-0.003, 0, 0.012), Basis(Vector3.BACK, PI / 2), 0.9)

# ------------------------------------------------------------------ admissions

## Renvoie la position du papillon.
static func intake(v: EngineView, n: Node3D, R: Array, nb: int, wide: float, hh: float, rad: float) -> Variant:
	var k: Dictionary = v.look
	var m: String = k.intake_mat
	var s := v.spec
	var L := v.length
	var st: String = k.intake
	var B := Basis.IDENTITY
	var y := v.deck + hh * 0.6
	var z := -(wide * 0.55 + 0.17)
	var top := v.deck + hh
	var drum := func(c: Vector3, l: float, r: float, mat: String) -> void:
		Kit.add(n, Geo.lathe(P([0, -l * 0.5 - r * 0.35, r * 0.55, -l * 0.5 - r * 0.28, r * 0.90, -l * 0.5 - r * 0.05, r, -l * 0.5 + r * 0.18, r, l * 0.5 - r * 0.18, r * 0.90, l * 0.5 + r * 0.05, r * 0.55, l * 0.5 + r * 0.28, 0, l * 0.5 + r * 0.35]), 40), v._m(mat), c, Pieces.X)
	if st == "" or st in ["carbu", "boite", "valise"]: return null
	match st:
		"tambour":
			drum.call(Vector3(0, y + 0.004, z), L * 0.92, 0.054, m)
			for r in R:
				var p: Vector3 = r[0]
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.006, -0.045), Vector3(p.x, y + 0.020, z + 0.075), Vector3(p.x * 0.97, y + 0.006, z + 0.030)], [rad, rad, rad, rad * 1.3], 14), v._m(m))
				bar(v, n, m, B, Vector3(p.x, y - 0.012, z + 0.075), 0.060, 0.012, 0.005)
			if m != "plastique": bar(v, n, m, B, Vector3(0, y + 0.058, z), 0.030, 0.008, L * 0.55)
			return Vector3(-L * 0.5 - 0.035, y, z)
		"escargot":
			# coque plastique soudée : chaque conduit s'enroule autour du volume central
			var c := Vector3(0, y - 0.075, z + 0.010)
			drum.call(c, L * 0.94, 0.044, m)
			for r in R:
				var p: Vector3 = r[0]
				var pts := [p, p + Vector3(0, 0.004, -0.030)]
				for i in 8:
					var a := lerpf(1.30, -3.6, i / 7.0)
					pts.append(c + Vector3(p.x * 0.95, sin(a) * 0.074, -cos(a) * 0.074))
				Kit.add(n, Geo.tube(pts, [rad, rad, rad * 1.05, rad * 1.05, rad * 1.05, rad, rad, rad, rad * 0.95, rad * 0.9], 12), v._m(m))
				for i in 3:
					var a := 0.8 - i * 1.0
					var q := Kit.add(n, Geo.torus(rad * 1.05 + 0.001, 0.0022, 18, 6), v._m(m))
					q.transform = Transform3D(Basis(Vector3.RIGHT, a), c + Vector3(p.x * 0.95, sin(a) * 0.074, -cos(a) * 0.074))
			for e: float in [-1.0, 1.0]: bar(v, n, m, B, c + Vector3(e * L * 0.40, 0.03, -0.01), 0.16, 0.10, 0.004)
			return Vector3(-L * 0.5 - 0.035, c.y, c.z)
		"dessus":
			# collecteur plastique qui coiffe le moteur
			var c := Vector3(0, top + 0.128, -wide * 0.10)
			var lid: bool = k.cap == "filtre"
			if lid: c = Vector3(0, y + 0.050, z + 0.030)
			v._on(n, Geo.extr(Geo.rect(wide * (0.46 if lid else 0.86), 0.072, 0.030, 6), L * 0.92, 0.022, 5), m, B, c)
			for r in R:
				var p: Vector3 = r[0]
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.014, -0.045), Vector3(p.x, lerpf(p.y, c.y, 0.55), z + 0.080), Vector3(p.x, c.y + 0.012, c.z - wide * (0.12 if lid else 0.40)), Vector3(p.x, c.y + 0.026, c.z)], [rad, rad, rad * 1.1, rad * 1.1, rad], 14), v._m(m))
				bar(v, n, m, B, Vector3(p.x, c.y + 0.034, c.z), wide * (0.4 if lid else 0.8), 0.008, 0.010, 0.003)
			return Vector3(-L * 0.5 - 0.030, c.y, c.z)
		"arche":
			# quatre à six conduits coulés qui passent par-dessus la culasse
			var c := Vector3(0, top + 0.090, wide * 0.52)
			drum.call(c, L * 0.92, 0.046, m)
			for r in R:
				var p: Vector3 = r[0]
				var x := p.x * 0.97
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.012, -0.040), Vector3(x, top + 0.035, -wide * 0.86), Vector3(x, top + 0.118, -wide * 0.42), Vector3(x, top + 0.132, wide * 0.10), c + Vector3(x, 0.024, -0.012)], [rad, rad, rad * 1.02, rad * 1.05, rad * 1.05, rad * 1.15], 16), v._m(m))
			bar(v, n, m, B, Vector3(0, top + 0.140, -wide * 0.16), 0.026, 0.008, L * 0.80)
			return Vector3(-L * 0.5 - 0.030, c.y, c.z)
		"papillons":
			# un papillon par cylindre, axe commun, boîte à air fine
			for r in R:
				var p: Vector3 = r[0]
				var a := p + Vector3(0, 0.010, -0.032)
				var t := Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.22), a)
				Kit.add(n, Geo.tube([p, a], rad, 14), v._m("alu_brut"))
				Kit.add(n, Geo.lathe(P([rad, 0, rad + 0.006, 0, rad + 0.006, 0.006, rad + 0.003, 0.008, rad + 0.003, 0.036, rad + 0.007, 0.038, rad + 0.007, 0.044, rad, 0.044]), 26), v._m("alu_usine")).transform = t
				var e := t * Vector3(0, 0.044, 0)
				Kit.add(n, Geo.lathe(P([rad + 0.002, 0, rad + 0.006, 0.002, rad + 0.006, 0.018, rad + 0.002, 0.020]), 22), v._m("caoutchouc")).transform = Transform3D(t.basis, e)
				Kit.add(n, Geo.torus(rad + 0.007, 0.0016, 24, 6), v._m("acier")).transform = Transform3D(t.basis, e + t.basis * Vector3(0, 0.010, 0))
				Kit.add(n, Geo.tube([e + t.basis * Vector3(0, 0.018, 0), Vector3(p.x, y + 0.018, z + 0.020)], [rad, rad * 1.25], 14), v._m(m))
			var ax: Vector3 = (R[0][0] as Vector3) + Vector3(0, 0.022, -0.056)
			Kit.add(n, Geo.cyl(0.0045, L * 0.94, 10), v._m("acier"), Vector3(0, ax.y + 0.028, ax.z), Pieces.X)
			v._on(n, Geo.extr(Geo.fillet([Vector3(-0.060, -0.040, 0.020), Vector3(0.040, -0.040, 0.012), Vector3(0.040, 0.040, 0.012), Vector3(-0.060, 0.055, 0.036)], 6), L * 0.98, 0.024, 5), m, B, Vector3(0, y + 0.020, z - 0.015))
			for i in 7: bar(v, n, m, B, Vector3(lerpf(-L * 0.42, L * 0.42, i / 6.0), y + 0.027, z - 0.025), 0.094, 0.094, 0.005, 0.030)
			return Vector3(-L * 0.5 - 0.035, y + 0.02, z - 0.02)
		"rail":
			# répartiteur diesel : tube court collé à la culasse, vanne d'air et prise EGR
			var zz := -(wide * 0.55 + 0.062)
			v._on(n, Geo.extr(Geo.rect(0.056, 0.062, 0.018, 5), L * 0.95, 0.012, 4), m, B, Vector3(0, y - 0.018, zz))
			for r in R:
				var p: Vector3 = r[0]
				Kit.add(n, Geo.tube([p, Vector3(p.x, y - 0.018, zz + 0.015)], rad * 1.2, 14), v._m(m))
				bar(v, n, m, B, Vector3(p.x, y - 0.018, zz - 0.029), 0.006, 0.050, 0.010)
			Kit.add(n, Geo.lathe(P([0, 0, 0.022, 0, 0.022, 0.022, 0.017, 0.028, 0.017, 0.050, 0, 0.052]), 28), v._m("alu_brut"), Vector3(L * 0.30, y + 0.012, zz))
			Pieces.plug(v, n, Vector3(L * 0.30, y + 0.062, zz), B)
			return Vector3(-L * 0.5 - 0.030, y - 0.015, zz)
		"trompettes":
			# cornets ouverts, un par cylindre
			var tip := 0.13 if nb > 1 else 0.10
			for r in R:
				var p: Vector3 = r[0]
				var sg: float = -r[4]
				var u := Vector3(0, 1, 0.10 * sg if nb > 1 else -0.75).normalized()
				var a := p + (r[1] as Basis) * Vector3(0, 0, sg * 0.018) + u * 0.030
				Kit.add(n, Geo.tube([p, p.lerp(a, 0.5) + u * 0.006, a], rad, 14), v._m("alu_brut"))
				var bb := Pieces.axis(u)
				Kit.add(n, Geo.lathe(P([rad, 0, rad + 0.006, 0, rad + 0.006, 0.034, rad, 0.034]), 26), v._m("alu_usine")).transform = Transform3D(bb, a)
				Kit.add(n, Geo.lathe(P([rad - 0.003, 0.034, rad + 0.001, 0.034, rad + 0.001, tip * 0.72, rad + 0.006, tip * 0.88, rad + 0.013, tip * 0.96, rad + 0.013, tip, rad + 0.003, tip * 0.92, rad - 0.003, tip * 0.70]), 30), v._m(m)).transform = Transform3D(bb, a)
			var r0: Vector3 = R[0][0]
			for sg: float in ([1.0, -1.0] if nb > 1 else [1.0]): Kit.add(n, Geo.cyl(0.005, L * 0.92, 10), v._m("acier"), Vector3(0, r0.y + 0.050, r0.z * sg - (0.03 if nb == 1 else 0.034 * sg)), Pieces.X)
			var cy := r0.y + 0.20
			if nb > 1:
				# socle de boîte à air en carbone, ouvert au-dessus des cornets
				for sg: float in [-1.0, 1.0]: bar(v, n, "carbone", B, Vector3(0, r0.y + 0.105, sg * 0.150), 0.006, 0.060, L * 0.98)
				for e: float in [-1.0, 1.0]: bar(v, n, "carbone", B, Vector3(e * L * 0.49, r0.y + 0.105, 0), 0.300, 0.060, 0.006)
			return Vector3(-L * 0.5 - 0.040, cy - 0.095, 0.0 if nb > 1 else z)
		"double":
			# deux collecteurs hauts, un au-dessus de chaque rangée, conduits croisés dans le V
			var vy: float = R[0][0].y
			var ez := absf((v._bank[0].transform.basis * Vector3(0, top, 0)).z)
			var py := maxf(v._topy(hh) + 0.100, vy + 0.10)
			for sg: float in [1.0, -1.0]:
				var c := Vector3(0, py, sg * ez * 0.74)
				v._on(n, Geo.extr(Geo.rect(0.120, 0.078, 0.030, 6), L * 0.90, 0.022, 5), m, B, c)
				for i in 7: bar(v, n, "alu_usine" if m == "rouge" else m, B, c + Vector3(0, 0.039, (i - 3) * 0.012), 0.004, 0.006, L * 0.60, 0.0012)
				if m == "rouge": text(v, n, B, c + Vector3(0, 0.0395, 0.050 * 0), "Ferrari", L * 0.36, "alu_usine", 0.030)
				Kit.add(n, Geo.tube([c + Vector3(-L * 0.42, 0, 0), Vector3(-L * 0.5 - 0.004, py, sg * ez * 0.60), Vector3(-L * 0.5 - 0.020, py, sg * 0.035)], 0.034, 16), v._m(m if m != "rouge" else "alu_brut"))
			for r in R:
				var p: Vector3 = r[0]
				var sg := 1.0 if r[2] == 0 else -1.0
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.045, -0.012 * sg), Vector3(p.x, py - 0.030, -sg * ez * 0.16), Vector3(p.x, py - 0.004, -sg * ez * 0.52)], [rad, rad, rad, rad * 1.15], 10 if s.cyl > 12 else 14), v._m("alu_brut" if m == "rouge" else m))
			return Vector3(-L * 0.5 - 0.045, py, 0)
		"busso":
			# six tubes chromés qui coiffent la rangée avant et plongent dans le V
			var py := v._topy(hh) + 0.105
			var ez := absf((v._bank[0].transform.basis * Vector3(0, top, 0)).z)
			var c := Vector3(0, py - 0.010, -ez * 0.95)
			v._on(n, Geo.extr(Geo.rect(0.095, 0.075, 0.024, 6), L * 0.98, 0.018, 5), "alu_brut", B, c)
			var i := 0
			for r in R:
				var p: Vector3 = r[0]
				var x := lerpf(-L * 0.40, L * 0.40, float((i % 3) * 2 + (1 if r[2] == 0 else 0)) / 5.0)
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.050, 0), Vector3(lerpf(p.x, x, 0.5), py + 0.050, ez * (0.34 if r[2] == 0 else 0.05)), Vector3(x, py + 0.068, -ez * 0.40), c + Vector3(x, 0.040, 0.020)], [rad * 1.0, rad * 1.05, rad * 1.08, rad * 1.08, rad * 1.1], 20), v._m(m))
				i += 1
			for q in 6: Kit.add(n, Geo.torus(rad * 1.16, 0.003, 22, 6), v._m("alu_usine"), c + Vector3(lerpf(-L * 0.40, L * 0.40, q / 5.0), 0.036, 0.018))
			return Vector3(-L * 0.5 - 0.035, c.y, c.z)
		"tpi":
			# longs tubes accordés qui débordent de chaque côté du répartiteur
			var vy: float = R[0][0].y
			v._on(n, Geo.extr(dome(0.085, 0.060, 0.012, 0.8), L * 0.80, 0.008, 3), "alu_brut", B, Vector3(0, vy + 0.010, 0))
			var c := Vector3(0, vy + 0.175, 0)
			v._on(n, Geo.extr(Geo.rect(0.105, 0.070, 0.016, 5), L * 0.78, 0.012, 4), m, B, c)
			for i in 8: bar(v, n, m, B, c + Vector3(lerpf(-L * 0.34, L * 0.34, i / 7.0), 0.036, 0), 0.085, 0.005, 0.007, 0.002)
			for sg: float in [-1.0, 1.0]:
				for i in 4:
					var x := lerpf(-L * 0.30, L * 0.30, i / 3.0)
					Kit.add(n, Geo.tube([c + Vector3(x, 0.0, sg * 0.040), c + Vector3(x, 0.010, sg * 0.085), c + Vector3(x, -0.030, sg * 0.150), c + Vector3(x * 1.05, -0.100, sg * 0.140), Vector3(x * 1.1, vy + 0.030, sg * 0.060)], rad * 1.05, 16), v._m("alu_usine"))
				bar(v, n, m, B, c + Vector3(0, -0.006, sg * 0.058), 0.012, 0.062, L * 0.74)
			return Vector3(-L * 0.42 - 0.040, c.y, 0)
		"ls":
			# large coquille plastique basse, huit conduits bombés
			var vy: float = R[0][0].y
			var c := Vector3(0, vy + 0.085, 0)
			v._on(n, Geo.extr(Geo.fillet([Vector3(-0.120, -0.055, 0.014), Vector3(0.120, -0.055, 0.014), Vector3(0.128, 0.0, 0.034), Vector3(0.070, 0.046, 0.030), Vector3(-0.070, 0.046, 0.030), Vector3(-0.128, 0.0, 0.034)], 6), L * 0.88, 0.024, 5), m, B, c)
			for r in R:
				var p: Vector3 = r[0]
				var sg := 1.0 if r[2] == 0 else -1.0
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.022, 0), Vector3(p.x, c.y - 0.022, sg * 0.118), Vector3(p.x, c.y + 0.030, sg * 0.092), Vector3(p.x, c.y + 0.052, sg * 0.020), Vector3(p.x, c.y + 0.034, -sg * 0.045)], [rad, rad * 1.1, rad * 1.15, rad * 1.15, rad * 1.05, rad * 0.6], 14), v._m(m))
			return Vector3(-L * 0.45 - 0.030, c.y, 0)
		"302":
			# collecteur supérieur en coffre, décalé, sur son embase
			var vy: float = R[0][0].y
			v._on(n, Geo.extr(dome(0.095, 0.075, 0.014, 0.75), L * 0.84, 0.010, 3), "alu_brut", B, Vector3(0, vy - 0.005, 0))
			var c := Vector3(0, vy + 0.150, -0.020)
			v._on(n, Geo.extr(Geo.rect(0.150, 0.066, 0.020, 5), L * 0.62, 0.014, 4), m, B, c)
			for i in 8:
				var x := lerpf(-L * 0.27, L * 0.27, i / 7.0)
				Kit.add(n, Geo.tube([c + Vector3(x, 0.006, 0.060), c + Vector3(x, 0.000, 0.110), c + Vector3(x, -0.055, 0.118), Vector3(x, vy + 0.055, 0.050)], rad * 0.92, 12), v._m(m))
			return Vector3(-L * 0.31 - 0.045, c.y, c.z)
		"croise":
			# deux longs répartiteurs dont les conduits se croisent
			var vy: float = R[0][0].y
			var py := v._topy(hh) + 0.100
			for sg: float in [-1.0, 1.0]: drum.call(Vector3(0, py, sg * 0.135), L * 0.88, 0.046, m)
			for r in R:
				var p: Vector3 = r[0]
				var sg := 1.0 if r[2] == 0 else -1.0
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.05, 0), Vector3(p.x, lerpf(vy, py, 0.7), -sg * 0.050), Vector3(p.x, py, -sg * 0.115)], [rad, rad, rad, rad * 1.2], 14), v._m(m))
			for sg: float in [-1.0, 1.0]: Kit.add(n, Geo.tube([Vector3(-L * 0.42, py, sg * 0.135), Vector3(-L * 0.5 - 0.010, py, sg * 0.110), Vector3(-L * 0.5 - 0.030, py, sg * 0.030)], 0.034, 16), v._m(m))
			return Vector3(-L * 0.5 - 0.050, py, 0)
		"plat6":
			# deux boîtes de résonance latérales reliées au papillon central
			var y6 := v.deck * 0.95 + 0.010
			for sg: float in [-1.0, 1.0]:
				drum.call(Vector3(L * 0.05, y6, sg * v.deck * 0.52), L * 0.74, 0.050, m)
				for q: float in [-0.20, 0.24]: Kit.add(n, Geo.tube([Vector3(L * q, y6, sg * v.deck * 0.45), Vector3(L * q * 0.7, y6 + 0.012, sg * 0.055), Vector3(L * 0.02, y6 + 0.004, 0)], 0.030, 16), v._m(m))
			for r in R:
				var p: Vector3 = r[0]
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.05, 0), Vector3(p.x * 0.92, y6 - 0.045, signf(p.z) * v.deck * 0.62), Vector3(p.x * 0.85, y6 - 0.010, signf(p.z) * v.deck * 0.53)], [rad, rad, rad, rad * 1.2], 14), v._m("alu_brut"))
			return Vector3(-L * 0.30, y6 + 0.004, 0)
		"araignee":
			# quatre bras coulés qui plongent vers les culasses opposées
			var y4 := v.deck * 0.95 + 0.035
			v._on(n, Geo.extr(Geo.rect(0.120, 0.074, 0.026, 6), L * 0.58, 0.018, 5), m, B, Vector3(-L * 0.04, y4, 0))
			for i in 3: bar(v, n, m, B, Vector3(-L * 0.04, y4 + 0.038, (i - 1) * 0.030), 0.006, 0.006, L * 0.46)
			for r in R:
				var p: Vector3 = r[0]
				Kit.add(n, Geo.tube([p, p + Vector3(0, 0.045, 0), Vector3(p.x, y4 - 0.030, p.z * 0.78), Vector3(p.x * 0.9, y4 + 0.012, p.z * 0.42), Vector3(p.x * 0.55, y4, signf(p.z) * 0.035)], [rad, rad * 1.05, rad * 1.1, rad * 1.2, rad * 1.35], 16), v._m(m))
			return Vector3(-L * 0.36, y4, 0)
	return null

# ------------------------------------------------------------------ collecteurs d'échappement

## P : sorties de culasse d'une rangée ; `d` : direction vers l'extérieur ; pose les départs de ligne dans v._logs.
static func manifold(v: EngineView, n: Node3D, pts: Array, bas: Basis, out_z: float, rad: float, nb: int) -> void:
	var st: String = v.look.exh
	var m: String = v.look.exh_mat
	var L := v.length
	var d := bas * Vector3(0, 0, out_z)
	var flat := v.spec.layout == "F"
	var sz := signf(pts[0].z) if flat or absf(d.z) < 0.01 else signf(d.z)
	var c := Vector3.ZERO
	for p: Vector3 in pts: c += p
	c /= pts.size()
	var nn := pts.size()
	var side := Vector3(0, 0, sz)
	var weld := func(p: Vector3) -> void: Kit.add(n, Geo.torus(rad, 0.0022, 18, 6), v._m("acier")).transform = Transform3D(Pieces.axis(d), p + d * 0.010)
	var flange := func(p: Vector3, r: float) -> void:
		Kit.add(n, Geo.extr(Geo.hull([[Vector2.ZERO, r + 0.006], [Vector2(r * 1.55, 0), 0.010], [Vector2(-r * 1.55, 0), 0.010]], 24), 0.010, 0.002), v._m("fonte"), p)
		for q: float in [-1.0, 1.0]: Pieces.bolt(v, n, p + Vector3(-0.005, 0, q * r * 1.55), Basis(Vector3.BACK, PI / 2))
	match st:
		"log", "lognat":
			# fonte : tube commun épais, tubulures trapues
			var twin1 := nb == 1 and v.spec.induction == "biturbo"
			var o := d * (0.066 if st == "log" else 0.052) + bas * Vector3(0, -0.018, 0)
			var groups := [pts]
			if twin1: groups = [pts.slice(0, nn / 2), pts.slice(nn / 2)]
			for g: Array in groups:
				for p: Vector3 in g: Kit.add(n, Geo.tube([p, p + d * 0.035, p + o], [rad * 1.15, rad * 1.10, rad * 1.25], 12), v._m(m))
				var A: Vector3 = g[0] + o - Vector3(rad * 1.3, 0, 0)
				var E: Vector3 = g[-1] + o + Vector3(rad * 1.3, 0, 0)
				Kit.add(n, Geo.tube([A, A.lerp(E, 0.04), A.lerp(E, 0.5), A.lerp(E, 0.96), E], [rad * 0.7, rad * 1.3, rad * 1.6, rad * 1.3, rad * 0.7], 16), v._m(m))
				if st == "log": v._logs.append(A.lerp(E, 0.5))
				else:
					var e := Vector3(L * 0.5 - 0.030, A.y - 0.10, E.z + sz * 0.012)
					Kit.add(n, Geo.tube([A.lerp(E, 0.72), A.lerp(E, 0.78) + Vector3(0, -0.045, sz * 0.012), e + Vector3(-0.06, 0.010, 0), e], [rad * 1.3, rad * 1.4, rad * 1.5, rad * 1.5], 16), v._m(m))
					flange.call(e, rad * 1.5)
					v._logs.append(e)
		"ram":
			# pieuvre courte en fonte vers une bride centrale
			var hub := Vector3(c.x + L * 0.02, c.y - 0.030, c.z) + d * 0.082
			for p: Vector3 in pts: Kit.add(n, Geo.tube([p, p + d * 0.036 + Vector3((hub.x - p.x) * 0.10, 0.004, 0), Vector3(lerpf(p.x, hub.x, 0.62), hub.y + 0.016, hub.z), hub], [rad * 1.12, rad * 1.12, rad * 1.15, rad * 1.35], 14), v._m(m))
			Kit.add(n, Geo.extr(Geo.rect(0.070, 0.062, 0.010), 0.012, 0.002), v._m(m), hub + Vector3(0, -0.012, 0), Vector3(0, 0, PI / 2))
			for i in 4: Pieces.bolt(v, n, hub + Vector3(0.024 if i % 2 else -0.024, -0.004, 0.027 if i < 2 else -0.027), Basis.IDENTITY, 0.9)
			v._logs.append(hub)
		"tubes":
			# acier soudé : tubes égaux vers la bride du turbo
			var hub := Vector3(L * 0.22, c.y - 0.060, c.z) + d * 0.075
			for i in nn:
				var p: Vector3 = pts[i]
				var a := TAU * i / nn
				Kit.add(n, Geo.tube([p, p + d * 0.045, p + d * 0.075 + Vector3(0.02, -0.035 - 0.012 * i, 0), hub + Vector3(-0.075, -0.012 * i * 0.6, sin(a) * 0.016), hub + Vector3(0, cos(a) * 0.012, sin(a) * 0.012)], rad * 0.92, 14), v._m(m)); weld.call(p)
			Kit.add(n, Geo.lathe(P([rad * 1.9, -0.03, rad * 1.5, 0.01, rad * 1.5, 0.03]), 24), v._m(m), hub, Pieces.X)
			v._logs.append(hub)
		"integre":
			# collecteur noyé dans la culasse : une seule bride
			var h := Vector3(c.x, c.y - 0.002, c.z) + d * 0.004
			Kit.add(n, Geo.extr(Geo.rect(0.110, 0.066, 0.016), 0.012, 0.003), v._m("alu_brut"), h, Vector3(0, PI / 2, 0))
			Kit.add(n, Geo.tube([h, h + side * 0.030, h + side * 0.055 + Vector3(0, -0.010, 0)], [0.028, 0.027, 0.026], 18), v._m(m))
			for i in 4: Pieces.bolt(v, n, h + Vector3(0.045 if i % 2 else -0.045, 0.022 if i < 2 else -0.022, sz * 0.007), Pieces.axis(side), 1.0)
			v._logs.append(h + side * 0.055 + Vector3(0, -0.010, 0))
		"cat":
			# tubulures très courtes qui tombent droit dans le catalyseur
			var hub := Vector3(c.x + L * 0.03, c.y - 0.090, c.z) + d * 0.075
			for p: Vector3 in pts:
				Kit.add(n, Geo.tube([p, p + d * 0.042 + Vector3((hub.x - p.x) * 0.12, 0, 0), Vector3(lerpf(p.x, hub.x, 0.68), hub.y + 0.050, hub.z + sz * 0.004), hub], [rad, rad, rad, rad * 1.05], 14), v._m(m))
				if m == "inox": weld.call(p)
			Kit.add(n, Geo.lathe(P([rad * 2.1, -0.018, rad * 1.8, 0.012, rad * 1.2, 0.030]), 28), v._m(m), hub)
			v._logs.append(hub + Vector3(0, -0.015, 0))
		"421", "fonte":
			# deux paires puis un seul tube
			var iron := m != "inox"
			var k := 1.18 if iron else 1.0
			var drop := -0.075 if iron else -0.110
			var mids := []
			var gr := [[], []]
			for i in nn: gr[(0 if i in [0, nn - 1] else 1) if nn == 4 else (0 if i < nn / 2.0 else 1)].append(pts[i])
			if nn == 3: gr = [[pts[0], pts[1]], [pts[2]]]
			for g in 2:
				var q := Vector3(L * (0.04 + 0.05 * g), c.y + drop - 0.012 * g, c.z) + side * (0.062 + 0.044 * g)
				if nn != 4: q.x = lerpf(-L * 0.10, L * 0.16, g)
				for p: Vector3 in gr[g]:
					Kit.add(n, Geo.tube([p, p + d * (0.040 + 0.018 * g), Vector3(lerpf(p.x, q.x, 0.55), lerpf(p.y, q.y, 0.45), q.z), q], rad * k, 14), v._m(m))
					if not iron: weld.call(p)
				mids.append(q)
			var e := Vector3(L * 0.5 - 0.025, c.y + drop - 0.115, c.z + sz * 0.080)
			var y := e + Vector3(-0.085, 0.030, 0)
			for q: Vector3 in mids: Kit.add(n, Geo.tube([q, q + Vector3(0.012, -0.045, 0), y.lerp(q, 0.30) + Vector3(0, -0.012, 0), y], [rad * 1.12 * k, rad * 1.12 * k, rad * 1.15, rad * 1.2], 16), v._m(m))
			Kit.add(n, Geo.tube([y, e], [rad * 1.55, rad * 1.45], 18), v._m(m))
			flange.call(e, rad * 1.45)
			v._logs.append(e)
		"41", "faisceau", "2x3":
			# tubes longs égaux réunis en botte dans un cône
			var groups := [pts]
			if st == "2x3": groups = [pts.slice(0, nn / 2), pts.slice(nn / 2)]
			var gi := 0
			for g: Array in groups:
				var gn := g.size()
				var gx := 0.0
				for p: Vector3 in g: gx += p.x / gn
				var col := Vector3(L * 0.5 - 0.115 - (L * 0.40 if st == "2x3" and gi == 0 else 0.0), c.y - (0.215 if nb == 1 else 0.135) - (0.050 if st == "2x3" and gi == 0 else 0.0), c.z + sz * (0.105 + 0.030 * gi if nb == 1 else 0.055))
				if flat: col = Vector3(L * 0.5 - 0.115, c.y - 0.085, c.z - sz * 0.020)
				for i in gn:
					var p: Vector3 = g[i]
					var a := TAU * (i + 0.5) / gn
					var off := Vector3(0, sin(a), cos(a)) * rad * (1.02 if gn <= 4 else 1.45)
					var lead := Vector3(-0.055, 0, 0)
					var mid := Vector3(lerpf(p.x, col.x - 0.05, 0.30 + 0.12 * (i % 2)), lerpf(p.y, col.y, 0.55), lerpf(p.z + d.z * 0.07, col.z, 0.55) + sz * 0.020 * (1 if i % 2 else -0.3))
					Kit.add(n, Geo.tube([p, p + d * 0.048 + Vector3(0, 0.004, 0), mid, col + off + lead, col + off], rad * 0.96, 14), v._m(m)); weld.call(p)
				var big := rad * (2.15 if gn <= 4 else 2.55)
				Kit.add(n, Geo.lathe(P([rad * 1.55, -0.080, rad * 1.60, -0.060, big, -0.006, big, 0.012]), 28), v._m(m), col, Pieces.X)
				Kit.add(n, Geo.torus(big, 0.0028, 28, 6), v._m("acier"), col, Pieces.X)
				var e := Vector3(L * 0.5 - 0.020 + 0.012 * gi, col.y - 0.010, col.z)
				Kit.add(n, Geo.tube([col + Vector3(0.005, 0, 0), col.lerp(e, 0.6) + Vector3(0.03, -0.004, 0), e], rad * 1.55, 18), v._m(m))
				if st != "2x3" or gi == 1: flange.call(e, rad * 1.5)
				else: Kit.add(n, Geo.tube([e + Vector3(-0.02, 0, 0), e + Vector3(0.01, 0.010, sz * 0.012), e + Vector3(0.045, 0.040, sz * 0.045)], rad * 1.5, 16), v._m(m))
				v._logs.append(e)
				gi += 1
			if st == "2x3": v._logs.remove_at(v._logs.size() - 2)
		"nappe":
			# tubes courts plongeant l'un après l'autre dans un collecteur horizontal
			var y := c.y - 0.115
			var z := c.z + sz * 0.052
			var e := Vector3(L * 0.5 - 0.020, y - 0.018, z)
			Kit.add(n, Geo.tube([Vector3(pts[0].x + 0.02, y + 0.012, z), Vector3(c.x, y, z), e], [rad * 1.15, rad * 1.5, rad * 1.7], 18), v._m(m))
			for p: Vector3 in pts:
				Kit.add(n, Geo.tube([p, p + d * 0.052 + Vector3(0, 0.004, 0), Vector3(p.x + 0.024, y + 0.060, z + sz * 0.012), Vector3(p.x + 0.055, y + 0.006, z)], rad, 14), v._m(m)); weld.call(p)
			flange.call(e, rad * 1.7)
			v._logs.append(e)
		"boxer":
			# quatre tubes sous le carter, réunis en Y puis remontant vers le turbo
			var q := Vector3(L * 0.10, -v._r * 1.3 - 0.145, sz * 0.030)
			for p: Vector3 in pts:
				Kit.add(n, Geo.tube([p, p + d * 0.045, Vector3(lerpf(p.x, q.x, 0.5), q.y + 0.012, lerpf(p.z, q.z, 0.45)), q], rad, 14), v._m(m)); weld.call(p)
			if sz < 0.0:
				var up := Vector3(L * 0.5 - 0.020, v.deck * 0.45, -0.180)
				Kit.add(n, Geo.tube([Vector3(q.x, q.y, 0.040), Vector3(L * 0.30, q.y, -0.02), Vector3(L * 0.5 + 0.010, q.y + 0.050, -0.110), up], rad * 1.4, 18), v._m(m))
				v._logs.append(up)
		"echangeur":
			# boîtes d'échange de chaleur du chauffage, en tôle
			var bx := Vector3(L * 0.02, c.y - 0.075, c.z)
			for p: Vector3 in pts: Kit.add(n, Geo.tube([p, p + d * 0.040, Vector3(p.x, bx.y, bx.z)], rad * 1.1, 14), v._m(m))
			Kit.add(n, Geo.extr(Geo.rect(0.120, 0.085, 0.034, 6), L * 0.80, 0.026, 5), v._m("zinc"), bx)
			for i in 4: Kit.add(n, Geo.extr(Geo.rect(0.124, 0.089, 0.036, 6), 0.006, 0.002), v._m("zinc"), bx + Vector3(lerpf(-L * 0.30, L * 0.30, i / 3.0), 0, 0))
			Pieces.hose(v, n, [bx + Vector3(-L * 0.40, 0, 0), bx + Vector3(-L * 0.52, 0.02, 0), bx + Vector3(-L * 0.55, 0.12, -sz * 0.05), Vector3(-L * 0.30, v.deck * 0.62, sz * 0.13)], 0.028, "alu_brut", false, 0.008)
			var e := Vector3(L * 0.5 - 0.020, bx.y - 0.006, bx.z)
			Kit.add(n, Geo.tube([bx + Vector3(L * 0.36, 0, 0), e], rad * 1.5, 18), v._m(m))
			flange.call(e, rad * 1.5)
			v._logs.append(e)
		"deuche":
			# deux coudes vers l'avant puis un tube sous le carter
			var p: Vector3 = pts[0]
			var e := Vector3(L * 0.5 - 0.02, -v._r * 1.3 - 0.150, sz * 0.09)
			Kit.add(n, Geo.tube([p, p + d * 0.05, Vector3(p.x - 0.02, e.y + 0.02, p.z * 0.75), Vector3(p.x, e.y, sz * 0.11), e], rad * 0.9, 14), v._m(m))
			Kit.add(n, Geo.lathe(P([rad, -0.07, 0.038, -0.055, 0.040, 0.055, rad, 0.07]), 24), v._m("zinc"), Vector3(p.x, p.y - 0.075, p.z * 0.90), Vector3(-0.25 * sz, 0, 0))
			v._logs.append(e)

# ------------------------------------------------------------------ ligne d'échappement

## Silencieux : enveloppe ovale (z, y) ou cylindrique, viroles serties, soudures.
static func can(v: EngineView, n: Node3D, c: Vector3, l: float, w: float, h: float, m: String, across := false) -> void:
	var sec := Geo.rect(w, h, minf(w, h) * 0.48, 8)
	var r := Vector3(0, PI / 2, 0) if across else Vector3.ZERO
	var ax := Vector3(0, 0, 1) if across else Vector3(1, 0, 0)
	Kit.add(n, Geo.extr(sec, l, 0.010, 4), v._m(m), c, r)
	for e: float in [-1.0, 1.0]: Kit.add(n, Geo.extr(Geo.rect(w + 0.007, h + 0.007, minf(w, h) * 0.48, 8), 0.008, 0.003, 2), v._m(m), c + ax * e * (l * 0.5 - 0.012), r)
	if l > 0.3: Kit.add(n, Geo.extr(Geo.rect(w + 0.003, h + 0.003, minf(w, h) * 0.48, 8), l * 0.5, 0.002, 1), v._m(m), c, r)

static func tip(v: EngineView, n: Node3D, a: Vector3, p: Vector3, r: float, m: String, kind := "rond") -> void:
	Kit.add(n, Geo.tube([a, a.lerp(p, 0.45) + Vector3(0, 0.0, 0), p + Vector3(-0.09, 0, 0)], r * 0.80, 16), v._m("inox"))
	var o := p + Vector3(-0.10, 0, 0)
	match kind:
		"bas":  # simple tube coupé en biais, tourné vers le sol
			Kit.add(n, Geo.tube([o, p + Vector3(-0.03, 0, 0), p + Vector3(0.01, -0.030, 0)], r * 0.82, 16), v._m(m))
			Kit.add(n, Geo.cyl(r * 0.70, 0.002, 18), v._m("trou"), p + Vector3(0.0118, -0.034, 0), Vector3(0, 0, -0.62))
		"rond":
			Kit.add(n, Geo.lathe(P([r * 0.80, 0, r, 0.018, r, 0.100, r - 0.004, 0.104, r - 0.007, 0.100, r - 0.007, 0.020]), 32), v._m(m), o, -Pieces.X)
			Kit.add(n, Geo.cyl(r - 0.007, 0.002, 26), v._m("trou"), o + Vector3(0.030, 0, 0), Pieces.X)
		_:
			var W := r * 3.0 if kind == "ovale" else r * 3.4
			var H := r * 1.7 if kind == "ovale" else r * 1.5
			Kit.add(n, Geo.extr(Geo.rect(W, H, H * (0.48 if kind == "ovale" else 0.18), 8), 0.100, 0.004, 3), v._m(m), o + Vector3(0.050, 0, 0))
			Kit.add(n, Geo.extr(Geo.rect(W - 0.012, H - 0.012, H * (0.42 if kind == "ovale" else 0.12), 8), 0.004, 0.0005, 1), v._m("trou"), o + Vector3(0.0995, 0, 0))

## Ligne complète depuis `starts` (repère du parent, vers +x), queue en x = xe, hauteur y, sorties écartées de half.
static func line(v: EngineView, n: Node3D, starts: Array, xe: float, y: float, half: float) -> void:
	var s := v.spec
	var st: String = v.look.line
	var r := clampf(0.017 + s.hp / 24000.0 + (0.004 if s.has_turbo() else 0.0), 0.018, 0.034)
	var rough := s.year0 < 1994 and s.hp < 260
	var pipe := "rouille" if rough else ("titane" if v.look.exh_mat == "titane" else "inox")
	var box := "rouille" if rough and s.hp < 100 else ("titane" if v.look.exh_mat == "titane" else "inox")
	var A: Vector3 = starts[0]
	var Z := Vector3(0, 0, 1)
	var sgs: Array = [1.0, -1.0]
	var hang := func(p: Vector3) -> void:
		Kit.add(n, Geo.tube([p, p + Vector3(0, 0.035, 0.012), p + Vector3(0, 0.055, 0.012)], 0.0042, 7), v._m("acier"))
		Kit.add(n, Geo.extr(Geo.rect(0.030, 0.045, 0.012, 4), 0.014, 0.003), v._m("caoutchouc"), p + Vector3(0, 0.070, 0.012))
	var run := func(pts: Array, rr := 1.0) -> void: Kit.add(n, Geo.tube(pts, r * rr, 18), v._m(pipe))
	var x1: float = A.x
	var len_ := xe - x1
	var dual := starts.size() > 1
	var m1 := x1 + len_ * 0.30       # premier silencieux
	var m2 := xe - 0.38              # silencieux arrière
	match st:
		"petit":
			var c := Vector3(m2 + 0.02, y, half * 0.55)
			run.call([A, Vector3(x1 + 0.10, y, A.z), Vector3(m1, y, 0.02), Vector3(m2 - 0.32, y, 0.02), Vector3(m2 - 0.20, y + 0.02, c.z), c])
			can(v, n, c, 0.34, 0.165, 0.105, box)
			tip(v, n, c + Vector3(0.15, 0.01, 0.02), Vector3(xe, y, c.z + 0.02), r * 1.05, pipe, "bas"); hang.call(c + Vector3(0.10, 0.05, 0))
		"transverse", "scr":
			var c := Vector3(m2 + 0.12, y + 0.01, 0)
			run.call([A, Vector3(x1 + 0.10, y, A.z), Vector3(m1, y, 0), Vector3(m2 - 0.25, y, 0), Vector3(m2 - 0.02, y + 0.015, -half * 0.35), c + Vector3(-0.06, 0, -half * 0.35)])
			if st == "scr":
				# dépollution diesel : catalyseur SCR isolé, injecteur d'AdBlue et sonde NOx
				can(v, n, Vector3(m1, y, 0), 0.36, 0.170, 0.150, "alu_brut")
				Kit.add(n, Geo.lathe(P([0, 0, 0.016, 0, 0.016, 0.030, 0.010, 0.036, 0, 0.036]), 20), v._m("bleu_ano"), Vector3(m1 - 0.24, y + r, 0))
				Kit.add(n, Geo.tube([Vector3(m1 - 0.24, y + r + 0.03, 0), Vector3(m1 - 0.20, y + 0.13, 0.03), Vector3(m1 + 0.1, y + 0.13, 0.10)], 0.004, 7), v._m("bleu_silicone"))
			else: can(v, n, Vector3(m1, y, 0), 0.30, 0.120, 0.100, box)
			can(v, n, c, half * 1.35, 0.200, 0.135, box, true)
			tip(v, n, c + Vector3(0.08, -0.01, half * 0.42), Vector3(xe - 0.03, y - 0.03, half * 0.62), r * 1.05, pipe, "bas")
			for sg: float in sgs: hang.call(c + Vector3(0, 0.065, sg * half * 0.45))
		"double":
			var c := Vector3(m2 + 0.03, y, half * 0.52)
			run.call([A, Vector3(x1 + 0.10, y, A.z), Vector3(m1, y, 0), Vector3(m2 - 0.32, y, 0), Vector3(m2 - 0.20, y + 0.01, c.z), c], 1.05)
			can(v, n, Vector3(m1, y, 0), 0.30, 0.130, 0.090, box); can(v, n, c, 0.40, 0.200, 0.130, box)
			for q: float in [-0.042, 0.042]: tip(v, n, c + Vector3(0.18, 0, q), Vector3(xe, y, c.z + q), r * 1.25, "acier")
			hang.call(c + Vector3(0.12, 0.06, 0))
		"canon":
			# ligne libre : gros tube et long silencieux cylindrique
			var c := Vector3(xe - 0.27, y + 0.03, half * 0.62)
			run.call([A, Vector3(x1 + 0.10, y, A.z), Vector3(m1, y, 0.03), Vector3(m2 - 0.40, y, 0.03), Vector3(m2 - 0.22, y + 0.02, c.z), c], 1.35)
			can(v, n, Vector3(m1, y, 0.03), 0.34, 0.110, 0.110, "inox")
			can(v, n, c, 0.40, 0.165, 0.165, "titane" if s.hp > 300 else "inox")
			tip(v, n, c + Vector3(0.18, 0, 0), Vector3(xe + 0.03, c.y, c.z), 0.056, "inox"); hang.call(c + Vector3(0.05, 0.08, 0))
		"ovale", "ovales", "bi", "quad", "v8", "f1":
			# deux silencieux arrière, un par côté
			var two := st in ["quad"]
			for i in 2:
				var sg: float = sgs[i]
				var a: Vector3 = starts[i] if dual else A
				var zz := sg * 0.055 if dual else 0.0
				var c := Vector3(m2 + 0.04, y, sg * half * 0.60)
				if st == "ovale" and sg < 0.0: break
				if dual or i == 0: run.call([a, Vector3(x1 + 0.12, y, lerpf(a.z, zz, 0.5)), Vector3(m1, y, zz), Vector3(m2 - 0.42, y, zz)], 1.1)
				run.call([Vector3(m2 - 0.42, y, zz), Vector3(m2 - 0.30, y + 0.006, zz + sg * 0.05), Vector3(m2 - 0.20, y + 0.01, c.z), c])
				if st == "v8":
					# deux longs silencieux ovales couchés sous le plancher
					can(v, n, Vector3(m1 + len_ * 0.14, y, sg * 0.100 if dual else 0.0), 0.46, 0.180, 0.110, box)
					run.call([c, Vector3(m2 + 0.12, y + 0.05, c.z), Vector3(xe - 0.16, y + 0.02, c.z)])
				elif st == "f1": can(v, n, c + Vector3(0, 0.02, 0), 0.34, 0.24, 0.20, box)
				else: can(v, n, c, 0.34, 0.210, 0.140, box)
				if st in ["ovale", "ovales"]: tip(v, n, c + Vector3(0.10, 0, 0), Vector3(xe, y, c.z), 0.050, "acier", "ovale")
				else:
					for q: float in ([-0.046, 0.046] if two or st == "f1" else [0.0]): tip(v, n, c + Vector3(0.10, 0, q), Vector3(xe, y + (0.01 if st == "f1" else 0.0), c.z + q), 0.040 if two else 0.036, "acier" if v.look.exh_mat != "titane" else "titane")
				hang.call(c + Vector3(0.12, 0.066, 0))
			if dual:
				# croisement en X
				run.call([Vector3(m1 - 0.16, y, 0.055), Vector3(m1 - 0.08, y, 0.0), Vector3(m1, y, -0.055)]); run.call([Vector3(m1 - 0.16, y, -0.055), Vector3(m1 - 0.08, y, 0.0), Vector3(m1, y, 0.055)])
			elif st != "ovale": can(v, n, Vector3(m1, y, 0), 0.32, 0.200, 0.100, box)
		"central", "triangle", "triple", "carre":
			# sorties groupées au centre du pare-chocs
			var c := Vector3(m2 + 0.06, y + 0.01, 0)
			for i in starts.size():
				var a: Vector3 = starts[i]
				var zz: float = sgs[i] * 0.060 if dual else 0.0
				run.call([a, Vector3(x1 + 0.12, y, lerpf(a.z, zz, 0.5)), Vector3(m1, y, zz), c + Vector3(0, 0, zz)], 1.15)
			can(v, n, c, half * (1.15 if st != "triple" else 0.75), 0.240, 0.165, box, true)
			if st == "central":
				for q: float in [-0.055, 0.055]: tip(v, n, c + Vector3(0.10, 0, q), Vector3(xe, c.y, q), 0.045, "acier")
			elif st == "triangle":
				for q in [[0.0, -0.045], [-0.055, 0.045], [0.055, 0.045]]: tip(v, n, c + Vector3(0.10, q[1] * 0.6, q[0]), Vector3(xe, c.y + q[1], q[0]), 0.046, "titane")
			elif st == "triple":
				for q: float in [-0.115, 0.0, 0.115]: tip(v, n, c + Vector3(0.10, 0, q), Vector3(xe, c.y, q), 0.047 if q != 0.0 else 0.036, "inox")
			else: tip(v, n, c + Vector3(0.10, 0, 0), Vector3(xe, c.y, 0), 0.062, "acier", "carre")
			for sg: float in sgs: hang.call(c + Vector3(0, 0.08, sg * half * 0.4))
		"fagots":
			# 911 refroidie par air : catalyseur au centre, silencieux en travers derrière chaque aile
			var c := Vector3(m2 - 0.02, y + 0.02, 0)
			for i in starts.size(): run.call([starts[i], Vector3(x1 + 0.10, y + 0.01, starts[i].z), Vector3(c.x - 0.16, c.y, sgs[i] * 0.10), c + Vector3(-0.05, 0, sgs[i] * 0.05)], 1.1)
			can(v, n, c, half * 1.0, 0.150, 0.130, box, true)
			for sg: float in sgs:
				can(v, n, c + Vector3(0.16, 0.0, sg * half * 0.70), 0.30, 0.190, 0.190, box)
				tip(v, n, c + Vector3(0.28, -0.01, sg * half * 0.72), Vector3(xe, y, sg * half * 0.74), 0.040, "acier", "ovale" if sg > 0.0 else "rond")
		"lateral":
			# sorties sous les bas de caisse, tôle ajourée
			for i in 2:
				var sg: float = sgs[i]
				var a: Vector3 = starts[i] if dual else A
				var zz := sg * half * 1.12
				run.call([a, Vector3(x1 + 0.10, y, zz * 0.7), Vector3(x1 + 0.24, y + 0.02, zz), Vector3(m1 + 0.30, y + 0.02, zz)], 1.3)
				can(v, n, Vector3(m1 + 0.16, y + 0.02, zz), 0.70, 0.105, 0.105, "inox")
				for q in 9: Kit.add(n, Kit.box(Vector3(0.050, 0.010, 0.003), 0.001), v._m("trou"), Vector3(m1 - 0.10 + q * 0.066, y + 0.030, zz + sg * 0.0535))
				tip(v, n, Vector3(m1 + 0.50, y + 0.02, zz), Vector3(m1 + 0.74, y + 0.01, zz), 0.046, "acier")
		"moto":
			for i in 2:
				var sg: float = sgs[i]
				var c := Vector3(x1 + 0.62, y + 0.12, sg * 0.20)
				run.call([A, Vector3(x1 + 0.12, y - 0.01, A.z * 0.5), Vector3(x1 + 0.28, y + 0.01, sg * 0.14), c], 1.1)
				Kit.add(n, Geo.extr(Geo.fillet([Vector3(-0.060, -0.055, 0.03), Vector3(0.060, -0.055, 0.03), Vector3(0.050, 0.070, 0.035), Vector3(-0.050, 0.070, 0.035)], 6), 0.42, 0.020, 5), v._m("titane"), c + Vector3(0.05, 0.01, 0))
				tip(v, n, c + Vector3(0.22, 0, 0), c + Vector3(0.33, 0.01, 0), 0.030, "noir")
		"camion":
			# gros tube de cinq pouces, silencieux tonneau, sortie coupée devant la roue arrière
			var c := Vector3(m1 + 0.25, y, half * 0.30)
			run.call([A, Vector3(x1 + 0.12, y, A.z), Vector3(m1 - 0.12, y, c.z), c, Vector3(m2, y, c.z), Vector3(xe - 0.18, y + 0.02, half * 0.90)], 1.6)
			can(v, n, c, 0.62, 0.240, 0.240, "alu_brut")
			tip(v, n, Vector3(xe - 0.20, y + 0.02, half * 0.88), Vector3(xe, y + 0.01, half * 0.98), 0.060, "acier")
			for q: float in [-0.2, 0.2]: Kit.add(n, Geo.torus(0.122, 0.004, 32, 6), v._m("acier"), c + Vector3(q, 0, 0), Pieces.X)
		"deuche":
			# pot de détente en travers, long tube fin
			can(v, n, Vector3(x1 + 0.16, y, 0), 0.34, 0.150, 0.080, "rouille", true)
			for a: Vector3 in starts: run.call([a, Vector3(x1 + 0.08, y, a.z), Vector3(x1 + 0.14, y, a.z * 0.8)])
			run.call([Vector3(x1 + 0.20, y, 0.12), Vector3(m1, y, 0.16), Vector3(m2 - 0.25, y, 0.16)], 0.9)
			can(v, n, Vector3(m2 - 0.10, y, 0.16), 0.42, 0.100, 0.100, "rouille")
			tip(v, n, Vector3(m2 + 0.10, y, 0.16), Vector3(xe, y - 0.01, 0.20), r, "rouille", "bas")
	# colliers de jonction
	for q in [x1 + 0.13, m1 + 0.22]:
		if st in ["petit", "transverse", "double", "canon"]: Kit.add(n, Geo.lathe(P([r + 0.001, -0.022, r + 0.007, -0.020, r + 0.007, 0.020, r + 0.001, 0.022]), 24), v._m("acier"), Vector3(q, y, 0.0 if q > m1 else lerpf(A.z, 0.0, 0.15)), Pieces.X)

# ------------------------------------------------------------------ soufflantes des moteurs à air

static func blower(v: EngineView, n: Node3D, hh: float) -> void:
	var L := v.length
	if v.spec.cyl == 6:
		# turbine verticale à onze pales, alternateur dans le moyeu, chapeaux de tôle sur les cylindres
		var c := Vector3(-L * 0.5 - 0.075, v.deck * 0.78, 0)
		var R := 0.118
		Kit.add(n, Geo.lathe(P([R + 0.003, -0.035, R + 0.012, -0.040, R + 0.012, 0.050, R + 0.003, 0.055, R + 0.003, -0.035]), 60), v._m("alu_brut"), c, Pieces.X)
		var w := Node3D.new()
		n.add_child(w); w.position = c; w.rotation = Pieces.X
		Kit.add(w, Geo.lathe(P([0, -0.030, 0.030, -0.030, 0.046, -0.018, 0.048, 0.030, 0, 0.030]), 36), v._m("alu_usine*"))
		for i in 11:
			var a := TAU * i / 11
			Kit.add(w, Geo.extr(Geo.rect(0.034, 0.004, 0.0015, 2), R - 0.046, 0.001), v._m("alu_brut*"), Vector3(cos(a), 0, sin(a)) * (R + 0.046) * 0.5, Vector3(0, -a, 0) + Vector3(0.62, 0, 0))
		Kit.merge(w, [], [])
		v._spin.append([w, 1.8])
		for sg: float in [-1.0, 1.0]:
			Kit.add(n, Geo.extr(Geo.fillet([Vector3(sg * 0.02, 0.0, 0.01), Vector3(sg * v.deck * 0.98, -0.030, 0.02), Vector3(sg * v.deck * 0.98, 0.010, 0.02), Vector3(sg * 0.02, 0.090, 0.03)] if sg > 0.0 else [Vector3(-0.02, 0.090, 0.03), Vector3(-v.deck * 0.98, 0.010, 0.02), Vector3(-v.deck * 0.98, -0.030, 0.02), Vector3(-0.02, 0.0, 0.01)], 5), L * 0.86, 0.012, 3), v._m("noir"), Vector3(L * 0.02, v._cw * 0.5 + 0.055, 0))
	else:
		# hélice blanche derrière sa grille, sur le nez du vilebrequin
		var c := Vector3(-L * 0.5 - 0.115, 0, 0)
		Kit.add(n, Geo.lathe(P([0.150, -0.030, 0.156, -0.032, 0.156, 0.040, 0.150, 0.045, 0.150, -0.030]), 60), v._m("gris"), c, Pieces.X)
		var w := Node3D.new()
		n.add_child(w); w.position = c; w.rotation = Pieces.X
		Kit.add(w, Geo.lathe(P([0, -0.018, 0.028, -0.014, 0.034, 0.014, 0, 0.014]), 30), v._m("blanc"))
		for i in 8:
			var a := TAU * i / 8
			Kit.add(w, Geo.extr(Geo.rect(0.052, 0.004, 0.0015, 2), 0.112, 0.001), v._m("blanc"), Vector3(cos(a), 0, sin(a)) * 0.088, Vector3(0.45, -a, 0))
		Kit.merge(w, [], [])
		v._spin.append([w, 1.0])
		for i in 7: Kit.add(n, Geo.torus(0.022 * (i + 1), 0.0016, 40, 5), v._m("acier"), c + Vector3(-0.045, 0, 0), Pieces.X)
		for i in 4: Kit.add(n, Geo.cyl(0.0022, 0.31, 6), v._m("acier"), c + Vector3(-0.046, 0, 0), Vector3(PI * i / 4, 0, 0))
