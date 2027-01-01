class_name Jantes
## Roues forgées dessinées par le jeu : pneu, jante, disque et étrier. Axe de la roue : Z, face visible vers +Z.
const LAY := Vector3(PI / 2, 0, 0)      ## une révolution autour de Y couchée le long de Z

static func finish(l: Dictionary, c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	match l.rim_f:
		"satin": m.metallic = 0.75; m.roughness = 0.36
		"poli": m.metallic = 1.0; m.roughness = 0.10
		"mat": m.metallic = 0.15; m.roughness = 0.72
		"bronze":
			m.metallic = 0.95; m.roughness = 0.30
			m.anisotropy_enabled = true; m.anisotropy = 0.7
	if l.rim_f != "mat": m.clearcoat_enabled = true; m.clearcoat = 0.35; m.clearcoat_roughness = 0.12
	return m

## Peau tendue entre des sections fermées ; `ends` : bouche les deux extrémités.
static func loft(rings: Array, ends := true) -> ArrayMesh:
	var n: int = rings[0].size()
	var nor := []
	for i in rings.size():
		var q := PackedVector3Array()
		for k in n:
			var along: Vector3 = rings[mini(i + 1, rings.size() - 1)][k] - rings[maxi(i - 1, 0)][k]
			var round_: Vector3 = rings[i][(k + 1) % n] - rings[i][(k + n - 1) % n]
			q.append(round_.cross(along).normalized())
		nor.append(q)
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	# sens : la normale doit sortir de la section
	var c := Vector3.ZERO
	for p: Vector3 in rings[0]: c += p / n
	var sg := 1.0 if nor[0][0].dot(rings[0][0] - c) >= 0.0 else -1.0
	for i in rings.size() - 1:
		for k in n:
			var j := (k + 1) % n
			var a := [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
			var b := [nor[i][k] * sg, nor[i][j] * sg, nor[i + 1][j] * sg, nor[i + 1][k] * sg]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var u: Array = t
				# face avant dans le sens horaire pour le moteur
				if ((a[t[1]] - a[t[0]]) as Vector3).cross(a[t[2]] - a[t[0]]).dot(b[t[0]] + b[t[1]] + b[t[2]]) > 0.0: u = [t[0], t[2], t[1]]
				for z in u: V.append(a[z]); N.append(b[z])
	if ends:
		for e in [0, rings.size() - 1]:
			var r: PackedVector3Array = rings[e]
			var m := Vector3.ZERO
			for p in r: m += p / n
			var o: Vector3 = (m - _mid(rings[1 if e == 0 else e - 1])).normalized()
			for k in n:
				var t := [m, r[k], r[(k + 1) % n]]
				if (t[1] - t[0] as Vector3).cross(t[2] - t[0]).dot(o) > 0.0: t = [t[0], t[2], t[1]]
				for z in t: V.append(z); N.append(o)
	return Geo.make(V, N)

static func _mid(r: PackedVector3Array) -> Vector3:
	var m := Vector3.ZERO
	for p in r: m += p / r.size()
	return m

## Branche : section arrondie qui court du moyeu au voile. Largeurs et épaisseurs au pied et au bout, creux du voile, vrille et écart angulaires.
static func _spoke(r0: float, r1: float, w0: float, w1: float, t0: float, t1: float, z0: float, z1: float, a0: float, a1: float, waist := 0.0) -> ArrayMesh:
	var rings := []
	for i in 9:
		var t := i / 8.0
		var r := lerpf(r0, r1, t)
		var w := (lerpf(w0, w1, t) * (1.0 - waist * sin(PI * t))) * 0.5
		var h := lerpf(t0, t1, t)
		# le voile plonge vers le moyeu, puis rejoint la jante presque à plat
		var z := lerpf(z0, z1, 1.0 - pow(1.0 - t, 1.9))
		var a := lerpf(a0, a1, t * t * (3.0 - 2.0 * t))
		var q := PackedVector3Array()
		for k in 12:
			var f := TAU * (k + 0.5) / 12.0
			# carré adouci : dessus plat, arêtes rondes, dos plus étroit
			var x := signf(cos(f)) * pow(absf(cos(f)), 0.42)
			var y := signf(sin(f)) * pow(absf(sin(f)), 0.42)
			q.append(Vector3(r, 0, 0) + Vector3(0, x * w * (1.0 if y > 0.0 else 0.72), z + (y * 0.5 - 0.5) * h))
		rings.append(PackedVector3Array(Array(q).map(func(p: Vector3): return p.rotated(Vector3.BACK, a))))
	return loft(rings)

## rt : rayon du pneu, wd : largeur, rr : rayon de jante. Rend [partie tournante, étrier].
static func make(style: String, rt: float, wd: float, rr: float, l: Dictionary, rim_c: Color, front: bool, brakes: String, slick: bool) -> Array:
	var n := Node3D.new()
	var hw := wd * 0.5
	var gum := Kit.mat("caoutchouc")
	var m := finish(l, rim_c)
	var side := rt - rr
	# --- pneu : flanc galbé, épaule, bande de roulement rainurée
	var p := [Vector2(rr - 0.004, -hw * 0.80), Vector2(rr + side * 0.10, -hw * 0.90), Vector2(rr + side * 0.45, -hw * 1.0), Vector2(rr + side * 0.80, -hw * 0.965), Vector2(rt - 0.006, -hw * 0.86)]
	var tr := [Vector2(rt - 0.001, -hw * 0.78)]
	if not slick:
		for g: float in [-0.50, -0.17, 0.17, 0.50]:
			var w := 0.0045
			tr += [Vector2(rt, hw * g - w), Vector2(rt - 0.0065, hw * g - w * 0.7), Vector2(rt - 0.0065, hw * g + w * 0.7), Vector2(rt, hw * g + w)]
	tr.append(Vector2(rt - 0.001, hw * 0.78))
	var q := p.duplicate(); q.reverse()
	Kit.add(n, Kit.lathe(p + tr + q.map(func(v): return Vector2(v.x, -v.y)), 72), gum, Vector3.ZERO, LAY)
	if not slick:
		# sculptures : lamelles obliques de chaque épaule
		var V := PackedVector3Array(); var N := PackedVector3Array()
		for sg: float in [-1.0, 1.0]:
			for k in 64:
				var a := TAU * (k + (0.5 if sg > 0.0 else 0.0)) / 64.0
				Geo.brick(V, N, Transform3D(Basis(Vector3.BACK, a) * Basis(Vector3.RIGHT, 0.32 * sg), Basis(Vector3.BACK, a) * Vector3(rt - 0.0005, 0, sg * hw * 0.67)), Vector3(0.006, TAU * rt / 64.0 * 0.72, hw * 0.26))
		Kit.add(n, Geo.make(V, N), gum)
	# --- jante : lèvre, gorge, rebord arrière
	var lip := hw * 0.86
	Kit.add(n, Kit.lathe([Vector2(rr - 0.004, lip), Vector2(rr + 0.007, lip), Vector2(rr + 0.007, lip - 0.008), Vector2(rr - 0.003, lip - 0.014), Vector2(rr - 0.006, lip * 0.5), Vector2(rr - 0.030, lip * 0.2), Vector2(rr - 0.030, -lip * 0.3), Vector2(rr - 0.008, -lip * 0.6), Vector2(rr + 0.006, -lip)], 72), m, Vector3.ZERO, LAY)
	Kit.add(n, Kit.lathe([Vector2(rr - 0.012, -lip), Vector2(rr - 0.014, -lip * 0.6), Vector2(rr - 0.036, -lip * 0.3), Vector2(rr - 0.036, lip * 0.2), Vector2(rr - 0.013, lip * 0.5), Vector2(rr - 0.011, lip - 0.004), Vector2(rr - 0.004, lip)], 72), m, Vector3.ZERO, LAY)
	var deep := {"creuse": 0.085, "turbine": 0.015, "rallye": 0.020}.get(style, 0.032) as float
	var zr := lip - 0.012 - (0.055 if style == "creuse" else 0.0)
	var z0 := maxf(zr - deep * (1.2 if front else 1.6), 0.012)
	var hub := 0.070
	var re := rr - 0.008
	match style:
		"cinq": for k in 5: Kit.add(n, _spoke(hub * 0.5, re, 0.080, 0.066, 0.042, 0.030, z0, zr, TAU * k / 5, TAU * k / 5, 0.18), m)
		"double":
			for k in 5:
				for sg: float in [-1.0, 1.0]: Kit.add(n, _spoke(hub * 0.6, re, 0.032, 0.026, 0.040, 0.026, z0, zr, TAU * k / 5 + sg * 0.13, TAU * k / 5 + sg * 0.20), m)
		"dix": for k in 10: Kit.add(n, _spoke(hub * 0.6, re, 0.036, 0.022, 0.036, 0.024, z0, zr, TAU * k / 10, TAU * k / 10), m)
		"multi":
			for k in 10:
				var a := TAU * k / 10
				Kit.add(n, _spoke(hub * 0.6, lerpf(hub, re, 0.45), 0.034, 0.030, 0.036, 0.032, z0, lerpf(z0, zr, 0.72), a, a), m)
				for sg: float in [-1.0, 1.0]: Kit.add(n, _spoke(lerpf(hub, re, 0.38), re, 0.020, 0.016, 0.030, 0.022, lerpf(z0, zr, 0.60), zr, a + sg * 0.01, a + sg * 0.16), m)
		"turbine": for k in 20: Kit.add(n, _spoke(hub * 0.8, re, 0.014, 0.038, 0.026, 0.020, z0, zr, TAU * k / 20, TAU * k / 20 + 0.38), m)
		"etoile": for k in 6: Kit.add(n, _spoke(hub * 0.5, re, 0.052, 0.104, 0.040, 0.030, z0, zr, TAU * k / 6, TAU * k / 6, 0.22), m)
		"rallye": for k in 8: Kit.add(n, _spoke(hub * 0.6, re, 0.060, TAU * re / 8 * 0.92, 0.030, 0.022, z0, zr, TAU * k / 8, TAU * k / 8, 0.34), m)
		"creuse":
			for k in 7: Kit.add(n, _spoke(hub * 0.5, re, 0.058, 0.044, 0.044, 0.026, z0, zr, TAU * k / 7, TAU * k / 7, 0.10), m)
			for k in 28: Kit.add(n, Geo.cyl(0.0042, 0.006, 8), Kit.mat("acier"), Vector3((re - 0.010) * cos(TAU * k / 28), (re - 0.010) * sin(TAU * k / 28), zr + 0.002), LAY)
	# --- moyeu, goujons, cache
	Kit.add(n, Kit.lathe([Vector2(0.0, z0 - 0.045), Vector2(hub, z0 - 0.045), Vector2(hub, z0 - 0.008), Vector2(hub - 0.006, z0), Vector2(0.034, z0 + 0.001), Vector2(0.032, z0 - 0.010), Vector2(0.0, z0 - 0.010)], 40), m, Vector3.ZERO, LAY)
	Kit.add(n, Kit.lathe([Vector2(0.030, z0 - 0.010), Vector2(0.030, z0 + 0.002), Vector2(0.026, z0 + 0.005), Vector2(0.0, z0 + 0.007)], 32), Gfx.flat(Color(0.02, 0.02, 0.022), 0.25, 0.4), Vector3.ZERO, LAY)
	Kit.add(n, Geo.torus(0.022, 0.0018), Kit.mat("acier"), Vector3(0, 0, z0 + 0.006), LAY)
	for k in 5: Kit.add(n, Geo.cyl(0.0095, 0.018, 6), Kit.mat("acier"), Vector3(0.050 * cos(TAU * (k + 0.5) / 5), 0.050 * sin(TAU * (k + 0.5) / 5), z0 - 0.002), LAY)
	Kit.add(n, Geo.cyl(0.004, 0.034, 10), Kit.mat("caoutchouc"), Vector3((rr - 0.022) * cos(0.31), (rr - 0.022) * sin(0.31), lip - 0.022), Vector3(PI / 2 - 0.3, 0, 0))
	# --- disque
	var big := {"origine": 0.80, "sport": 0.90, "carbone": 0.93}[brakes] as float
	var rd := minf((rr - 0.040) * big, 0.205 if front else 0.185)
	var zd := z0 - 0.075
	var dm := Gfx.flat(Color(0.20, 0.20, 0.21), 0.55, 0.3) if brakes == "carbone" else Gfx.flat(Color(0.62, 0.62, 0.63), 0.26, 0.95)
	for sg: float in [0.0, 0.016]: Kit.add(n, Kit.lathe([Vector2(rd * 0.55, zd - 0.004 + sg), Vector2(rd, zd - 0.004 + sg), Vector2(rd, zd + 0.004 + sg), Vector2(rd * 0.55, zd + 0.004 + sg), Vector2(rd * 0.55, zd - 0.004 + sg)], 64), dm, Vector3.ZERO, LAY)
	for k in 36: Kit.add(n, Kit.box(Vector3(rd * 0.40, 0.004, 0.010), 0.0005), dm, Vector3(rd * 0.76 * cos(TAU * k / 36), rd * 0.76 * sin(TAU * k / 36), zd + 0.008), Vector3(0, 0, TAU * k / 36))
	if brakes != "origine":
		var V := PackedVector3Array(); var N := PackedVector3Array()
		for k in 48:
			var a := TAU * k / 48.0
			var r := rd * (0.66 + 0.10 * (k % 4))
			Geo.brick(V, N, Transform3D(Basis(Vector3.BACK, a), Vector3(r * cos(a), r * sin(a), zd + 0.0203)), Vector3(0.006, 0.006, 0.0006))
		Kit.add(n, Geo.make(V, N), Gfx.flat(Color(0.01, 0.01, 0.01), 0.9))
	Kit.add(n, Kit.lathe([Vector2(rd * 0.56, zd - 0.002), Vector2(rd * 0.56, zd + 0.018), Vector2(rd * 0.42, zd + 0.030), Vector2(rd * 0.42, z0 - 0.040)], 40), Gfx.flat(Color(0.08, 0.08, 0.085), 0.5, 0.5), Vector3.ZERO, LAY)
	Kit.merge(n, [], [])
	# --- étrier : suit le disque sur un arc, fixe quand la roue tourne
	var cal := Node3D.new()
	var cc := Color.html(l.caliper) if l.caliper != "" else ({"origine": Color(0.33, 0.34, 0.35), "sport": Color(0.62, 0.02, 0.02), "carbone": Color(0.80, 0.55, 0.02)}[brakes] as Color)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = cc; cm.roughness = 0.30; cm.metallic = 0.1; cm.clearcoat_enabled = true; cm.clearcoat = 0.6
	var span := 0.42 if brakes == "origine" else 0.62
	var rings := []
	for i in 11:
		var t := i / 10.0
		var a := (t - 0.5) * 2.0 * span
		var k := 1.0 - pow(absf(t - 0.5) * 2.0, 6.0) * 0.35
		var ri := rd * lerpf(0.78, 0.66, k)
		var ro := minf(rd + 0.018 * k, rr - 0.034)
		var q4 := PackedVector3Array()
		for w in Geo.rect(ro - ri, 0.066 * k, 0.009, 3): q4.append(Vector3((ri + ro) * 0.5 + w.x, 0, zd + 0.008 + w.y).rotated(Vector3.BACK, a))
		rings.append(q4)
	Kit.add(cal, loft(rings), cm)
	if brakes != "origine":
		for i in 3: Kit.add(cal, Geo.cyl(0.013, 0.004, 20), cm, Vector3(rd * 0.84, 0, zd + 0.042).rotated(Vector3.BACK, (i - 1) * 0.30), LAY)
	return [n, cal]
