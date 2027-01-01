class_name Geo
extends RefCounted
## Primitives de forme pour les pièces mécaniques. Chaque maillage garde ses tableaux en mémoire
## (méta « a ») pour être fusionné sans relire la carte graphique.
static var _cache := {}
static var detail := 1.0        ## finesse des arrondis : 0,6 en qualité « Fluide »

static func trim_cache() -> void:
	if _cache.size() > 700: _cache.clear()

static func make(v: PackedVector3Array, n: PackedVector3Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	var m := ArrayMesh.new()
	if v.size() >= 3: m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.set_meta("a", [v, n])
	return m

## Tableaux [sommets, normales] sans index d'un maillage quelconque.
static func arrays(mesh: Mesh) -> Array:
	if mesh.has_meta("a"): return mesh.get_meta("a")
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var an: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix = a[Mesh.ARRAY_INDEX]
		if ix == null or ix.is_empty():
			v.append_array(av); n.append_array(an)
		else:
			for i in ix:
				v.append(av[i]); n.append(an[i])
	mesh.set_meta("a", [v, n])
	return [v, n]

## Bande de quadrilatères entre deux rangées de points.
static func strip(V: PackedVector3Array, N: PackedVector3Array, p0: PackedVector3Array, p1: PackedVector3Array, n0: PackedVector3Array, n1: PackedVector3Array) -> void:
	var c := p0.size() - 1
	var flip := false
	for k in c:
		var cr := (p0[k + 1] - p0[k]).cross(p1[k + 1] - p0[k])
		if cr.length_squared() < 1e-18: cr = (p1[k + 1] - p0[k]).cross(p1[k] - p0[k])
		if cr.length_squared() > 1e-18:
			flip = cr.dot(n0[k] + n1[k + 1]) > 0.0
			break
	for k in c:
		if flip:
			V.append_array([p0[k], p1[k + 1], p0[k + 1], p0[k], p1[k], p1[k + 1]])
			N.append_array([n0[k], n1[k + 1], n0[k + 1], n0[k], n1[k], n1[k + 1]])
		else:
			V.append_array([p0[k], p0[k + 1], p1[k + 1], p0[k], p1[k + 1], p1[k]])
			N.append_array([n0[k], n0[k + 1], n1[k + 1], n0[k], n1[k + 1], n1[k]])

## Segments d'un contour avec normales lissées sauf aux arêtes vives : [p0, p1, n0, n1].
static func crease(p: PackedVector2Array, closed: bool, limit := 0.72) -> Array:
	var segs := []
	var c := p.size() if closed else p.size() - 1
	for i in c:
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var d := b - a
		if d.length_squared() < 1e-14: continue
		var nn := Vector2(d.y, -d.x).normalized()
		segs.append([a, b, nn, nn, nn])
	for i in segs.size():
		if i == segs.size() - 1 and not closed: break
		var s: Array = segs[i]
		var q: Array = segs[(i + 1) % segs.size()]
		if (s[4] as Vector2).dot(q[4]) > limit:
			var m := ((s[4] as Vector2) + (q[4] as Vector2)).normalized()
			s[3] = m; q[2] = m
	return segs

## Solide de révolution autour de Y ; profil de bas en haut (rayon, hauteur). `lobe` module le rayon (plis, crans).
static func lathe(profile: PackedVector2Array, seg := 24, lobes := 0, depth := 0.0) -> ArrayMesh:
	if detail < 1.0 and lobes == 0 and seg > 8: seg = maxi(int(seg * detail), 8)
	var key := ["l", profile, seg, lobes, depth]
	if _cache.has(key): return _cache[key]
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var dir := PackedVector3Array()
	var k_r := PackedFloat32Array()
	var tilt := PackedVector3Array()     # pente des plis, le long de la tangente
	for k in seg + 1:
		var t := TAU * k / seg
		dir.append(Vector3(cos(t), 0, sin(t)))
		tilt.append(Vector3(sin(t), 0, -cos(t)) * (-depth * 0.5 * lobes * sin(t * lobes)) * -1.0)
		k_r.append(1.0 - depth * (0.5 - 0.5 * cos(t * lobes)) if lobes > 0 else 1.0)
	for s in crease(profile, false):
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var p0 := PackedVector3Array(); var p1 := PackedVector3Array()
		var n0 := PackedVector3Array(); var n1 := PackedVector3Array()
		for k in seg + 1:
			p0.append(dir[k] * a.x * k_r[k] + Vector3(0, a.y, 0))
			p1.append(dir[k] * b.x * k_r[k] + Vector3(0, b.y, 0))
			n0.append((dir[k] * s[2].x + Vector3(0, s[2].y, 0) + tilt[k] * absf(s[2].x)).normalized())
			n1.append((dir[k] * s[3].x + Vector3(0, s[3].y, 0) + tilt[k] * absf(s[3].x)).normalized())
		strip(V, N, p0, p1, n0, n1)
	var m := make(V, N)
	_cache[key] = m
	return m

## Profil (rayon, x) couché : l'axe devient X, dans le sens des x croissants.
const LAY := Vector3(0, 0, -PI / 2)

static func cyl(r: float, h: float, seg := 20, r2 := -1.0) -> ArrayMesh:
	var t := r if r2 < 0.0 else r2
	var c := minf(minf(r, t) * 0.12, h * 0.12)
	return lathe(PackedVector2Array([Vector2(0, -h * 0.5), Vector2(r - c, -h * 0.5), Vector2(r, -h * 0.5 + c), Vector2(t, h * 0.5 - c), Vector2(t - c, h * 0.5), Vector2(0, h * 0.5)]), seg)

static func torus(r: float, t: float, seg := 28, sides := 8) -> ArrayMesh:
	var p := PackedVector2Array()
	for i in sides + 1:
		var a := TAU * i / sides
		p.append(Vector2(r + cos(a) * t, sin(a) * t))
	return lathe(p, seg)

static func sphere(r: float) -> ArrayMesh:
	var p := PackedVector2Array()
	for i in 9:
		var a := -PI / 2 + PI * i / 8
		p.append(Vector2(cos(a) * r, sin(a) * r))
	return lathe(p, 16)

## Contour aux coins arrondis : points (x, y, rayon).
static func fillet(pts: Array, seg := 4) -> PackedVector2Array:
	var o := PackedVector2Array()
	var c := pts.size()
	for i in c:
		var p := Vector2(pts[i].x, pts[i].y)
		var r: float = pts[i].z
		var a := Vector2(pts[(i + c - 1) % c].x, pts[(i + c - 1) % c].y) - p
		var b := Vector2(pts[(i + 1) % c].x, pts[(i + 1) % c].y) - p
		if r <= 0.0001:
			o.append(p); continue
		var half := absf(a.angle_to(b)) * 0.5
		var d := minf(r / maxf(tan(half), 0.05), minf(a.length(), b.length()) * 0.49)
		var s := p + a.normalized() * d
		var e := p + b.normalized() * d
		for k in seg + 1:
			var t := float(k) / seg
			o.append(s.lerp(p, t).lerp(p.lerp(e, t), t))
	return o

static func rect(w: float, h: float, r: float, seg := 4) -> PackedVector2Array:
	return fillet([Vector3(-w * 0.5, -h * 0.5, r), Vector3(w * 0.5, -h * 0.5, r), Vector3(w * 0.5, h * 0.5, r), Vector3(-w * 0.5, h * 0.5, r)], seg)

## Enveloppe d'un ensemble de cercles [centre Vector2, rayon].
static func hull(circles: Array, seg := 30) -> PackedVector2Array:
	if detail < 1.0: seg = maxi(int(seg * detail), 12)
	var p := PackedVector2Array()
	for c in circles:
		for k in seg: p.append((c[0] as Vector2) + Vector2.from_angle(TAU * k / seg) * (c[1] as float))
	var h := Geometry2D.convex_hull(p)
	h.remove_at(h.size() - 1)
	return h

## Extrusion selon X d'un contour (z, y), chants arrondis.
static func extr(outline: PackedVector2Array, len_: float, bevel := 0.004, steps := 2, caps := true) -> ArrayMesh:
	if detail < 1.0: steps = 1
	var key := ["e", outline, len_, bevel, steps, caps]
	if _cache.has(key): return _cache[key]
	var o := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(o): o.reverse()
	var c := o.size()
	var miter := PackedVector2Array()
	for i in c:
		var d0 := (o[i] - o[(i + c - 1) % c]).normalized()
		var d1 := (o[(i + 1) % c] - o[i]).normalized()
		var n0 := Vector2(d0.y, -d0.x)
		var m := (n0 + Vector2(d1.y, -d1.x)).normalized()
		miter.append(m / maxf(m.dot(n0), 0.6))
	var idx := {}
	for i in c: idx[o[i]] = i
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var h := len_ * 0.5
	var b := minf(bevel, h * 0.9)
	var rings := []       # [x, retrait, part axiale de la normale]
	for k in range(steps, -1, -1):
		var a := PI * 0.5 * k / steps
		rings.append([-h + b * (1.0 - sin(a)), b * (1.0 - cos(a)), -sin(a)])
	for k in steps + 1:
		var a := PI * 0.5 * k / steps
		rings.append([h - b * (1.0 - sin(a)), b * (1.0 - cos(a)), sin(a)])
	for s in crease(o, true):
		var i0: int = idx[s[0]]
		var i1: int = idx[s[1]]
		var r0 := PackedVector3Array(); var r1 := PackedVector3Array()
		var m0 := PackedVector3Array(); var m1 := PackedVector3Array()
		for r in rings:
			var a := o[i0] - miter[i0] * (r[1] as float)
			var e := o[i1] - miter[i1] * (r[1] as float)
			r0.append(Vector3(r[0], a.y, a.x)); r1.append(Vector3(r[0], e.y, e.x))
			var q := sqrt(maxf(1.0 - r[2] * r[2], 0.0))
			m0.append(Vector3(r[2], s[2].y * q, s[2].x * q)); m1.append(Vector3(r[2], s[3].y * q, s[3].x * q))
		strip(V, N, r0, r1, m0, m1)
	var cap := PackedVector2Array()
	for i in c: cap.append(o[i] - miter[i] * b)
	var tri := Geometry2D.triangulate_polygon(cap)
	if tri.is_empty(): tri = Geometry2D.triangulate_polygon(o)
	for sg: float in ([-1.0, 1.0] if caps else []):
		for i in range(0, tri.size(), 3):
			var p := [cap[tri[i]], cap[tri[i + 1]], cap[tri[i + 2]]]
			var A := Vector3(sg * h, p[0].y, p[0].x)
			var B := Vector3(sg * h, p[1].y, p[1].x)
			var C := Vector3(sg * h, p[2].y, p[2].x)
			if (B - A).cross(C - A).x * sg > 0.0: V.append_array([A, C, B])
			else: V.append_array([A, B, C])
			for q in 3: N.append(Vector3(sg, 0, 0))
	var m := make(V, N)
	_cache[key] = m
	return m

## Tube le long d'une courbe. `r` : un rayon, ou un rayon par point. `pitch` > 0 : gaine annelée.
static func tube(points: Array, r, seg := 10, pitch := 0.0, tens := 0.22) -> ArrayMesh:
	if detail < 1.0:
		seg = maxi(int(seg * detail), 5)
		pitch = 0.0
	var c := Curve3D.new()
	c.bake_interval = 0.01
	for i in points.size():
		var p: Vector3 = points[i]
		var t: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * tens
		c.add_point(p, -t, t)
	var l := c.get_baked_length()
	var many: bool = r is Array or r is PackedFloat32Array
	var rmax: float = r[0] if many else r
	var n := clampi(int(l / maxf(rmax * 0.62 / detail, 0.004)), 4, 60)
	if pitch > 0.0: n = int(l / pitch) * 2
	var at := PackedFloat32Array()
	if many:
		for p in points: at.append(c.get_closest_offset(p) / l)
	var P := []; var M := []
	var up := Vector3.UP
	var first := Vector3.ZERO
	var last := Vector3.ZERO
	for i in n + 1:
		var o := l * i / n
		var p := c.sample_baked(o, true)
		var q := c.sample_baked(minf(o + 0.003, l), true) - c.sample_baked(maxf(o - 0.003, 0.0), true)
		var dir := q.normalized() if q.length() > 1e-6 else Vector3.RIGHT
		if absf(dir.dot(up)) > 0.95: up = Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK
		var s := dir.cross(up).normalized()
		var u := s.cross(dir).normalized()
		up = u
		var rr: float
		if many:
			var f := float(i) / n
			var j := 0
			while j < at.size() - 2 and f > at[j + 1]: j += 1
			rr = lerpf(r[j], r[j + 1], smoothstep(at[j], maxf(at[j + 1], at[j] + 1e-4), f))
		else: rr = r
		if pitch > 0.0 and i % 2 == 0: rr *= 0.82
		var row := PackedVector3Array(); var nr := PackedVector3Array()
		for k in seg + 1:
			var a := TAU * k / seg
			var nn := s * cos(a) + u * sin(a)
			row.append(p + nn * rr); nr.append(nn)
		P.append(row); M.append(nr)
		if i == 0: first = -dir
		last = dir
	var V := PackedVector3Array(); var N := PackedVector3Array()
	for i in n: strip(V, N, P[i], P[i + 1], M[i], M[i + 1])
	for e in [[P[0], first, points[0]], [P[n], last, points[points.size() - 1]]]:
		var row: PackedVector3Array = e[0]
		for k in seg:
			var A: Vector3 = e[2]
			if (row[k] - A).cross(row[k + 1] - A).dot(e[1]) > 0.0: V.append_array([A, row[k + 1], row[k]])
			else: V.append_array([A, row[k], row[k + 1]])
			for q in 3: N.append(e[1])
	return make(V, N)

## Courroie tendue autour de cercles [centre (z, y), rayon] ; `teeth` crante l'intérieur.
static func belt(circles: Array, width: float, th: float, teeth := false) -> ArrayMesh:
	var big := []
	for c in circles: big.append([c[0], (c[1] as float) + th])
	var o := hull(big, 40)
	if Geometry2D.is_polygon_clockwise(o): o.reverse()
	var V := PackedVector3Array(); var N := PackedVector3Array()
	var h := width * 0.5
	for s in crease(o, true, 0.5):
		var a: Vector2 = s[0]; var b: Vector2 = s[1]
		var na: Vector2 = s[2]; var nb: Vector2 = s[3]
		var l := (b - a).length()
		var parts := maxi(int(l / 0.008), 1) if teeth else 1
		var A := a - na * th; var B := b - nb * th
		var f := func(p: Vector2, x: float) -> Vector3: return Vector3(x, p.y, p.x)
		var fn := func(p: Vector2, sg: float) -> Vector3: return Vector3(0, p.y * sg, p.x * sg)
		strip(V, N, PackedVector3Array([f.call(a, -h), f.call(b, -h)]), PackedVector3Array([f.call(a, h), f.call(b, h)]), PackedVector3Array([fn.call(na, 1.0), fn.call(nb, 1.0)]), PackedVector3Array([fn.call(na, 1.0), fn.call(nb, 1.0)]))
		strip(V, N, PackedVector3Array([f.call(A, -h), f.call(B, -h)]), PackedVector3Array([f.call(A, h), f.call(B, h)]), PackedVector3Array([fn.call(na, -1.0), fn.call(nb, -1.0)]), PackedVector3Array([fn.call(na, -1.0), fn.call(nb, -1.0)]))
		for sg: float in [-1.0, 1.0]:
			var nx := PackedVector3Array([Vector3(sg, 0, 0), Vector3(sg, 0, 0)])
			strip(V, N, PackedVector3Array([f.call(a, sg * h), f.call(b, sg * h)]), PackedVector3Array([f.call(A, sg * h), f.call(B, sg * h)]), nx, nx)
		if teeth and l > 0.008:
			for k in parts:
				var t := (k + 0.5) / parts
				var bx := arrays(Kit.box(Vector3(width * 0.98, 0.003, 0.0035), 0.0008))
				var n2 := na.lerp(nb, t).normalized()
				var c2 := a.lerp(b, t) - n2 * (th + 0.0012)
				var tr := Transform3D(Basis(Vector3.RIGHT, atan2(n2.x, n2.y)), Vector3(0, c2.y, c2.x))
				V.append_array(tr * (bx[0] as PackedVector3Array)); N.append_array(Transform3D(tr.basis, Vector3.ZERO) * (bx[1] as PackedVector3Array))
	return make(V, N)

## Ruban souple le long d'une courbe ouverte (points x, y, z), crans du côté opposé à `away`, sauf sur la partie `bare` (0 à 1).
static func ribbon(points: Array, width: float, th: float, away: Vector3, bare := Vector2.ZERO, twist := 0.0, link := false) -> ArrayMesh:
	var c := Curve3D.new()
	c.bake_interval = 0.004
	for i in points.size():
		var t: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * 0.24
		c.add_point(points[i], -t, t)
	var l := c.get_baked_length()
	var n := int(l / 0.0045)
	var V := PackedVector3Array(); var N := PackedVector3Array()
	var rows := []; var nr := []; var sd := []
	var sg := 0.0
	for i in n + 1:
		var o := l * i / n
		var d := (c.sample_baked(minf(o + 0.003, l), true) - c.sample_baked(maxf(o - 0.003, 0.0), true)).normalized()
		var p := c.sample_baked(o, true)
		var side := (Vector3.RIGHT - d * d.x).normalized().rotated(d, twist * pow(float(i) / n, 3.0))
		var u := side.cross(d).normalized()
		if sg == 0.0: sg = 1.0 if u.dot(p - away) > 0.0 else -1.0
		u *= sg
		rows.append(p); nr.append(u); sd.append(side)
	var h := width * 0.5
	if not link:
		for i in n:
			var a: Vector3 = rows[i]; var b: Vector3 = rows[i + 1]
			var na: Vector3 = nr[i]; var nb: Vector3 = nr[i + 1]
			var sa: Vector3 = sd[i] * h; var sb: Vector3 = sd[i + 1] * h
			for k: float in [1.0, -1.0]:
				var ta := na * th * 0.5 * k; var tb := nb * th * 0.5 * k
				strip(V, N, PackedVector3Array([a - sa + ta, b - sb + tb]), PackedVector3Array([a + sa + ta, b + sb + tb]), PackedVector3Array([na * k, nb * k]), PackedVector3Array([na * k, nb * k]))
				var e := PackedVector3Array([sd[i] * k, sd[i + 1] * k])
				strip(V, N, PackedVector3Array([a + sa * k + na * th * 0.5, b + sb * k + nb * th * 0.5]), PackedVector3Array([a + sa * k - na * th * 0.5, b + sb * k - nb * th * 0.5]), e, e)
	var acc := 0.0
	for i in n:
		acc += l / n
		if acc < 0.008: continue
		acc -= 0.008
		var f := float(i) / n
		if f > bare.x and f < bare.y: continue
		var d: Vector3 = (sd[i] as Vector3).cross(nr[i]).normalized()
		var b := Basis(sd[i], nr[i], -d if (sd[i] as Vector3).cross(nr[i]).dot(-d) > 0.0 else d)
		if link: _link(V, N, Transform3D(b.orthonormalized(), rows[i]), width, int(f * l / 0.008))
		else:
			brick(V, N, Transform3D(b.orthonormalized(), rows[i] - nr[i] * (th * 0.5 + 0.0012)), Vector3(width * 0.98, 0.003, 0.0035))
	return make(V, N)

## Un maillon : deux plaquettes et un rouleau.
static func _link(V: PackedVector3Array, N: PackedVector3Array, t: Transform3D, w: float, i: int) -> void:
	var x := w * (0.5 if i % 2 else 0.36)
	for q in [[Vector3(0.0013, 0.0062, 0.0098), x], [Vector3(0.0013, 0.0062, 0.0098), -x], [Vector3(w * 0.8, 0.0036, 0.0036), 0.0]]: brick(V, N, t * Transform3D(Basis(), Vector3(q[1], 0, 0)), q[0])

## Pavé à arêtes vives : douze triangles, pour ce qui se répète par centaines.
static func brick(V: PackedVector3Array, N: PackedVector3Array, t: Transform3D, s: Vector3) -> void:
	for f in 6:
		var n := Vector3.ZERO
		n[f % 3] = 1.0 if f < 3 else -1.0
		var u := Vector3(n.y, n.z, n.x)
		var w := n.cross(u)
		var c := t * (n * s * 0.5)
		var a := t.basis * (u * s * 0.5); var b := t.basis * (w * s * 0.5)
		V.append_array([c - a - b, c + a + b, c + a - b, c - a - b, c - a + b, c + a + b])
		for k in 6: N.append(t.basis * n)

## Chaîne à rouleaux tendue autour de cercles [centre (z, y), rayon].
static func chain(circles: Array, width: float) -> ArrayMesh:
	var o := hull(circles, 40)
	o.append(o[0])
	var V := PackedVector3Array(); var N := PackedVector3Array()
	var acc := 0.0
	var k := 0
	for i in o.size() - 1:
		var a := o[i]; var b := o[i + 1]
		var l := a.distance_to(b)
		while acc < l:
			var d := (b - a) / l
			var p := a.lerp(b, acc / l)
			_link(V, N, Transform3D(Basis(Vector3.RIGHT, atan2(-d.y, d.x)), Vector3(0, p.y, p.x)), width, k)
			acc += 0.008
			k += 1
		acc -= l
	return make(V, N)

## Plan de joint percé des alésages (axe Y, dessus à y = 0), avec chemises descendant de `depth`.
static func deck(l: float, w: float, xs: PackedFloat32Array, r: float, th: float, depth: float, under := false) -> ArrayMesh:
	var V := PackedVector3Array(); var N := PackedVector3Array()
	for i in xs.size():
		var x0 := -l * 0.5 if i == 0 else (xs[i - 1] + xs[i]) * 0.5
		var x1 := l * 0.5 if i == xs.size() - 1 else (xs[i] + xs[i + 1]) * 0.5
		var c := Vector2(xs[i], 0.0)
		var ang := []
		for k in 36: ang.append(TAU * k / 36.0)
		for q in [Vector2(x0, -w * 0.5), Vector2(x1, -w * 0.5), Vector2(x1, w * 0.5), Vector2(x0, w * 0.5)]: ang.append(fposmod((q - c).angle(), TAU))
		ang.sort()
		ang.append(ang[0] + TAU)
		var ci := PackedVector3Array(); var ro := PackedVector3Array(); var up := PackedVector3Array(); var inw := PackedVector3Array()
		for a: float in ang:
			var d := Vector2.from_angle(a)
			var tx := INF if absf(d.x) < 1e-6 else ((x1 if d.x > 0.0 else x0) - c.x) / d.x
			var tz := INF if absf(d.y) < 1e-6 else w * 0.5 / absf(d.y)
			var e := c + d * maxf(minf(tx, tz), r)
			ci.append(Vector3(c.x + d.x * r, 0, d.y * r)); ro.append(Vector3(e.x, 0, e.y)); up.append(Vector3.UP); inw.append(Vector3(-d.x, 0, -d.y))
		strip(V, N, ci, ro, up, up)
		var lo := PackedVector3Array()
		for p in ci: lo.append(p + Vector3(0, -depth, 0))
		strip(V, N, ci, lo, inw, inw)
		if under:
			var dn := PackedVector3Array(); var a2 := PackedVector3Array(); var b2 := PackedVector3Array()
			for k in ci.size(): dn.append(Vector3.DOWN); a2.append(ci[k] + Vector3(0, -th, 0)); b2.append(ro[k] + Vector3(0, -th, 0))
			strip(V, N, a2, b2, dn, dn)
	var q := [Vector3(-l * 0.5, 0, -w * 0.5), Vector3(l * 0.5, 0, -w * 0.5), Vector3(l * 0.5, 0, w * 0.5), Vector3(-l * 0.5, 0, w * 0.5)]
	var nn := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for k in 4:
		var n2 := PackedVector3Array([nn[k], nn[k]])
		strip(V, N, PackedVector3Array([q[k], q[(k + 1) % 4]]), PackedVector3Array([q[k] + Vector3(0, -th, 0), q[(k + 1) % 4] + Vector3(0, -th, 0)]), n2, n2)
	return make(V, N)
