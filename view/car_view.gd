class_name CarView
extends Node3D
## Carrosserie procédurale. L'avant regarde vers -X ; origine au sol, au milieu de l'empattement.
var wheels: Array = []       ## [pivot de direction, roue, avant]
var body: Node3D
var _paint: StandardMaterial3D
var _glass: StandardMaterial3D
var brake_mat: StandardMaterial3D
var engine_at := Vector3.ZERO
var engine_yaw := 0.0
var bay_center := Vector3.ZERO

## Profils : hauteurs relatives [x de -0.5 à 0.5, hauteur de caisse, demi-largeur], puis toit.
const SHAPES := {
	"hatch": {"low": [[-0.5, 0.40, 0.80], [-0.46, 0.52, 0.94], [-0.30, 0.60, 1.0], [-0.18, 0.65, 1.0], [0.30, 0.68, 1.0], [0.46, 0.68, 0.96], [0.5, 0.45, 0.86]],
		"top": [[-0.20, 0.64], [-0.06, 0.96], [0.06, 1.0], [0.32, 0.97], [0.47, 0.69]]},
	"wagon": {"low": [[-0.5, 0.36, 0.80], [-0.46, 0.48, 0.94], [-0.30, 0.56, 1.0], [-0.20, 0.61, 1.0], [0.30, 0.63, 1.0], [0.47, 0.63, 0.96], [0.5, 0.42, 0.88]],
		"top": [[-0.22, 0.60], [-0.09, 0.95], [0.05, 1.0], [0.40, 0.96], [0.485, 0.65]]},
	"sedan": {"low": [[-0.5, 0.38, 0.80], [-0.47, 0.50, 0.93], [-0.30, 0.58, 1.0], [-0.16, 0.64, 1.0], [0.28, 0.67, 1.0], [0.46, 0.68, 0.95], [0.5, 0.48, 0.86]],
		"top": [[-0.17, 0.63], [-0.03, 0.96], [0.06, 1.0], [0.18, 0.97], [0.34, 0.67]]},
	"coupe": {"low": [[-0.5, 0.38, 0.80], [-0.47, 0.50, 0.93], [-0.30, 0.59, 1.0], [-0.13, 0.65, 1.0], [0.28, 0.68, 1.0], [0.46, 0.68, 0.95], [0.5, 0.48, 0.86]],
		"top": [[-0.13, 0.64], [0.02, 0.96], [0.10, 1.0], [0.20, 0.96], [0.41, 0.68]]},
	"roadster": {"low": [[-0.5, 0.38, 0.78], [-0.46, 0.50, 0.92], [-0.30, 0.60, 1.0], [-0.10, 0.67, 1.0], [0.0, 0.66, 1.0], [0.25, 0.70, 1.0], [0.45, 0.66, 0.94], [0.5, 0.45, 0.84]],
		"top": [[-0.10, 0.66], [-0.02, 0.95], [-0.005, 0.95], [0.0, 0.67]]},
	"beetle": {"low": [[-0.5, 0.34, 0.62], [-0.44, 0.50, 0.80], [-0.28, 0.60, 0.92], [-0.12, 0.64, 1.0], [0.25, 0.62, 1.0], [0.42, 0.56, 0.92], [0.5, 0.34, 0.76]],
		"top": [[-0.15, 0.62], [-0.05, 0.90], [0.08, 1.0], [0.24, 0.95], [0.46, 0.52]]},
	"beetle911": {"low": [[-0.5, 0.36, 0.76], [-0.45, 0.50, 0.90], [-0.30, 0.60, 0.97], [-0.14, 0.64, 0.98], [0.20, 0.68, 1.0], [0.38, 0.62, 1.0], [0.48, 0.52, 0.92], [0.5, 0.42, 0.84]],
		"top": [[-0.15, 0.63], [-0.02, 0.95], [0.07, 1.0], [0.20, 0.93], [0.44, 0.58]]},
	"wedge": {"low": [[-0.5, 0.36, 0.86], [-0.47, 0.46, 0.95], [-0.29, 0.63, 1.0], [-0.12, 0.64, 1.0], [0.20, 0.76, 1.0], [0.44, 0.78, 1.0], [0.5, 0.60, 0.94]],
		"top": [[-0.16, 0.62], [0.0, 0.97], [0.05, 1.0], [0.14, 0.97], [0.36, 0.77]]},
	"pickup": {"low": [[-0.5, 0.46, 0.88], [-0.485, 0.60, 0.97], [-0.30, 0.66, 1.0], [-0.21, 0.69, 1.0], [0.08, 0.70, 1.0], [0.09, 0.66, 1.0], [0.49, 0.66, 1.0], [0.5, 0.42, 0.98]],
		"top": [[-0.22, 0.67], [-0.12, 0.97], [-0.05, 1.0], [0.055, 0.99], [0.08, 0.69]]},
}

func setup(bd: Build, open_bay := false) -> void:
	for c in get_children(): c.queue_free()
	wheels.clear()
	var c := bd.car()
	var size: Vector3 = c.size
	var shape: Dictionary = SHAPES[c.body]
	var r: float = c.wheel
	var wb: float = c.wb
	body = Node3D.new()
	add_child(body)
	_paint = Kit.paint(c.color, 0.45, 0.25)
	if open_bay:
		_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_paint.albedo_color.a = 0.22
		_paint.clearcoat_enabled = false
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.03, 0.04, 0.05, 0.86 if not open_bay else 0.16)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.roughness = 0.04; _glass.metallic = 0.5
	var l := size.x
	var hw := size.y * 0.5
	var y0 := r * 0.55
	var hgt := size.z
	# caisse
	var low: Array = (shape.low as Array).duplicate(true)
	if not c.body in ["beetle", "beetle911"]:
		low[0][1] = maxf(low[0][1], low[1][1] * 0.90)
		low[1][0] = -0.485
	var rings := []
	var n := 26
	for i in n + 1:
		var u := -0.5 + float(i) / n
		var k := 0
		while k < low.size() - 2 and u > low[k + 1][0]: k += 1
		var t := clampf(inverse_lerp(low[k][0], low[k + 1][0], u), 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var h: float = lerpf(low[k][1], low[k + 1][1], t) * hgt
		var w: float = lerpf(low[k][2], low[k + 1][2], t) * hw
		var x := u * l
		var end := 1.0 - 0.16 * pow(absf(u) * 2.0, 14.0)
		var yb := y0 + (hgt * 0.03 * pow(absf(u) * 2.0, 10.0))
		var mid := lerpf(yb, h, 0.55)
		rings.append([Vector3(x, yb, 0), Vector3(x, yb, w * 0.86 * end), Vector3(x, yb + 0.07, w * 0.97 * end), Vector3(x, mid, w), Vector3(x, lerpf(mid, h, 0.7), w * 0.975), Vector3(x, h - 0.012, w * 0.88), Vector3(x, h + 0.012, w * 0.45), Vector3(x, h + 0.018, 0)])
	Kit.add(body, _loft(rings, true), _paint)
	# habitacle
	var top: Array = shape.top
	var gl := []
	var m := 14
	for i in m + 1:
		var u := lerpf(top[0][0], top[top.size() - 1][0], float(i) / m)
		var k := 0
		while k < top.size() - 2 and u > top[k + 1][0]: k += 1
		var t := clampf(inverse_lerp(top[k][0], top[k + 1][0], u), 0.0, 1.0)
		var h: float = lerpf(top[k][1], top[k + 1][1], t) * hgt
		var base := 0.0
		var kk := 0
		while kk < low.size() - 2 and u > low[kk + 1][0]: kk += 1
		base = lerpf(low[kk][1], low[kk + 1][1], clampf(inverse_lerp(low[kk][0], low[kk + 1][0], u), 0, 1)) * hgt - 0.02
		h = maxf(h, base + 0.004)
		var tall := clampf((h - base) / (hgt * 0.36), 0.0, 1.0)
		var x := u * l
		gl.append([Vector3(x, base, 0), Vector3(x, base, hw * 0.90), Vector3(x, lerpf(base, h, 0.5), hw * lerpf(0.89, 0.83, tall)), Vector3(x, h - 0.035 * tall, hw * lerpf(0.88, 0.74, tall)), Vector3(x, h, hw * lerpf(0.86, 0.62, tall)), Vector3(x, h + 0.012 * tall, 0)])
	Kit.add(body, _loft(gl, true), _glass)
	# toit et montants peints
	var roof := []
	for g in gl:
		var a: Array = g
		if (a[5] as Vector3).y > hgt * 0.94: roof.append([a[3] + Vector3(0, 0.004, 0.003), a[4] + Vector3(0, 0.005, 0.0), a[5] + Vector3(0, 0.006, 0)])
	if roof.size() > 1 and c.body != "roadster": Kit.add(body, _loft(roof, false), _paint)
	if c.body != "roadster":
		for sz: float in [-1.0, 1.0]:
			var ix := [0, m]
			for e in 2:
				var pts := []
				for i in m + 1:
					var g: Array = gl[i if e == 0 else m - i]
					var p: Vector3 = g[3]
					pts.append(Vector3(p.x, p.y + 0.004, (p.z + 0.004) * sz))
					if p.y > hgt * 0.92: break
				if pts.size() > 1 and ix.size() == 2: Kit.add(body, Kit.tube(pts, 0.017, 6), _paint)
			var bx := lerpf(top[1][0], top[top.size() - 2][0], 0.52) * l
			Kit.add(body, Kit.box(Vector3(0.07, hgt * 0.33, 0.02), 0.005), _paint, Vector3(bx, hgt * 0.80, hw * 0.835 * sz), Vector3(-0.30 * sz, 0, 0))
	else:
		for sz: float in [-0.34, 0.34]: Kit.add(body, Kit.box(Vector3(0.16, 0.42, 0.40), 0.05), Kit.mat("noir"), Vector3(l * 0.10, hgt * 0.66, sz))
		Kit.add(body, Kit.tube([Vector3(l * 0.15, hgt * 0.62, -0.42), Vector3(l * 0.15, hgt * 0.90, -0.36), Vector3(l * 0.15, hgt * 0.90, 0.36), Vector3(l * 0.15, hgt * 0.62, 0.42)], 0.02, 8), Kit.mat("acier"))
	# bas de caisse, boucliers, optiques
	var blk := Kit.mat("plastique")
	Kit.add(body, Kit.box(Vector3(l * 0.90, 0.10, hw * 1.55), 0.03), blk, Vector3(0, y0 + 0.02, 0))
	var fh: float = low[1][1] * hgt
	var old: bool = c.body in ["beetle"] or int(str(c.name).right(4)) < 1990
	var nose: float = low[0][2]
	for sg: float in [-1.0, 1.0]:
		Kit.add(body, Kit.box(Vector3(0.14, hgt * 0.13, hw * 2.0 * nose * 0.99), 0.05), blk if old else _paint, Vector3(sg * l * 0.493, y0 + hgt * 0.115, 0))
	Kit.add(body, Kit.box(Vector3(0.05, hgt * 0.055, hw * 0.95), 0.012), blk, Vector3(-l * 0.504, y0 + hgt * 0.07, 0))
	Kit.add(body, Kit.box(Vector3(0.05, 0.075, hw * 0.80), 0.01), blk, Vector3(-l * 0.489, fh * 0.80, 0))
	for k in 3: Kit.add(body, Kit.box(Vector3(0.055, 0.004, hw * 0.78), 0.001), Kit.mat("acier"), Vector3(-l * 0.489, fh * 0.80 + (k - 1) * 0.02, 0))
	Kit.add(body, Kit.box(Vector3(0.012, 0.10, 0.50), 0.003), Kit.mat("blanc"), Vector3(l * 0.503 + 0.01, low[0][1] * hgt * 0.95, 0))
	for sz: float in [-1.0, 1.0]:
		# joints de portière et bas de caisse
		for u: float in [lerpf(top[0][0], top[top.size() - 1][0], 0.13), lerpf(top[0][0], top[top.size() - 1][0], 0.56)]:
			Kit.add(body, Kit.box(Vector3(0.006, hgt * 0.30, 0.012), 0.001), blk, Vector3(u * l, hgt * 0.46, hw * 0.992 * sz))
		Kit.add(body, Kit.box(Vector3(wb - r * 2.3, 0.06, 0.05), 0.015), blk, Vector3(0, y0 + 0.03, hw * 0.93 * sz))
	brake_mat = Kit.glow(Color(0.75, 0.02, 0.02), 0.5)
	for sz: float in [-1.0, 1.0]:
		var round_: bool = c.body in ["beetle", "beetle911", "roadster"]
		if round_: Kit.add(body, Kit.sphere(0.095), _lamp(), Vector3(-l * 0.462, fh * 0.96, hw * 0.66 * sz))
		else: Kit.add(body, Kit.box(Vector3(0.07, 0.10, hw * 0.40), 0.02), _lamp(), Vector3(-l * 0.474, fh * 0.86, hw * 0.62 * sz), Vector3(0, 0.12 * sz, 0))
		Kit.add(body, Kit.box(Vector3(0.05, 0.10, hw * 0.36), 0.015), brake_mat, Vector3(l * 0.489, low[low.size() - 2][1] * hgt * 0.80, hw * 0.62 * sz))
		Kit.add(body, Kit.box(Vector3(0.09, 0.09, 0.15), 0.03), _paint, Vector3(top[0][0] * l + 0.22, low[3][1] * hgt + 0.10, (hw + 0.06) * sz))
		Kit.add(body, Kit.box(Vector3(0.09, 0.015, 0.018), 0.004), blk, Vector3(l * 0.04, hgt * 0.56, hw * 0.985 * sz))
	var pipes := 1 if bd.spec().hp < 180 else 2
	if not bd.spec().is_ev():
		for k in pipes: Kit.add(body, Kit.cyl(0.032 if bd.spec().hp < 300 else 0.045, 0.2, 18), Kit.mat("acier"), Vector3(l * 0.49, y0 + 0.02, hw * (0.55 if k == 0 else -0.55)), Vector3(0, 0, PI / 2))
	if bd.wing > 0.05 or c.body == "wedge":
		var wh := hgt * (0.86 if c.body in ["sedan", "coupe", "gt", "beetle911"] else 1.0)
		if c.body in ["hatch", "wagon"]: wh = hgt * 1.04
		if c.body == "pickup": wh = hgt * 0.95
		Kit.add(body, Kit.box(Vector3(0.26, 0.025, hw * 1.7), 0.01), _paint, Vector3(l * 0.44, wh, 0), Vector3(0, 0, 0.12))
		for sz: float in [-1.0, 1.0]: Kit.add(body, Kit.box(Vector3(0.18, hgt * 0.24, 0.02), 0.006), _paint, Vector3(l * 0.44, wh - hgt * 0.11, hw * 0.80 * sz))
	# prises d'air si le moteur ne rentre pas
	var fit := bd.fit()
	engine_yaw = PI / 2 if c.trans else 0.0
	var front_x := -wb * 0.5
	match c.pos:
		0: bay_center = Vector3(front_x + (0.0 if c.trans else 0.18), r * 1.15, 0)
		1: bay_center = Vector3(wb * 0.5 - 0.42, r * 1.10, 0)
		2: bay_center = Vector3(wb * 0.5 + 0.28, r * 1.15, 0)
	if fit.level >= 2 and c.pos == 0:
		Kit.add(body, Kit.box(Vector3(0.75, 0.10 + 0.05 * fit.level, 0.62), 0.05), _paint if not open_bay else _glass, Vector3(front_x + 0.1, low[2][1] * hgt + 0.06, 0))
		Kit.add(body, Kit.box(Vector3(0.03, 0.08, 0.5), 0.01), blk, Vector3(front_x - 0.28, low[2][1] * hgt + 0.07, 0))
	# roues
	var tw: float = 0.185 + clampf((bd.spec().hp - 100.0) / 3500.0, 0.0, 0.1) + {"route": 0.0, "sport": 0.02, "slick": 0.04, "drag": 0.07}[bd.tyres]
	for fr in 2:
		for sz: float in [-1.0, 1.0]:
			var wx := (-wb if fr == 0 else wb) * 0.5
			Kit.add(body, Kit.cyl(r * 1.11, 0.28, 36), blk, Vector3(wx, r * 1.0, (hw - 0.137) * sz), Vector3(PI / 2, 0, 0))
			var piv := Node3D.new()
			piv.position = Vector3(wx, r, (hw - tw * 0.5 + 0.028) * sz)
			add_child(piv)
			var w := Node3D.new()
			piv.add_child(w)
			_wheel_mesh(w, r, tw, sz, c.color)
			wheels.append([piv, w, fr == 0])
	_finish()

static func _lamp() -> StandardMaterial3D:
	var m := Kit.paint(Color(0.75, 0.78, 0.82), 0.9, 0.08)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.97, 0.9)
	m.emission_energy_multiplier = 0.25
	return m

func _finish() -> void:
	Kit.merge(body, [], [])
	for w in wheels: Kit.merge(w[1], [], [])

func _wheel_mesh(w: Node3D, r: float, tw: float, sz: float, _c: Color) -> void:
	var rim := r * 0.68
	var h := tw * 0.5
	Kit.add(w, Kit.lathe([Vector2(rim, -h), Vector2(r * 0.95, -h), Vector2(r, -h * 0.75), Vector2(r, h * 0.75), Vector2(r * 0.95, h), Vector2(rim, h)], 32), Kit.mat("caoutchouc"), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	Kit.add(w, Kit.torus(rim * 0.97, r * 0.045), Kit.mat("acier"), Vector3(0, 0, h * 0.9 * sz), Vector3(PI / 2, 0, 0))
	Kit.add(w, Kit.cyl(rim, 0.01, 28), Kit.mat("noir"), Vector3(0, 0, h * 0.25 * sz), Vector3(PI / 2, 0, 0))
	Kit.add(w, Kit.cyl(rim * 0.72, 0.012, 28), Kit.mat("inox"), Vector3(0, 0, h * 0.4 * sz), Vector3(PI / 2, 0, 0))
	for k in 5:
		var a := TAU * k / 5
		Kit.add(w, Kit.box(Vector3(r * 0.13, rim * 0.98, 0.025), 0.008), Kit.mat("acier"), Vector3(-sin(a), cos(a), 0) * rim * 0.5 + Vector3(0, 0, h * 0.82 * sz), Vector3(0, 0, a))
	Kit.add(w, Kit.cyl(r * 0.16, 0.04, 18), Kit.mat("acier"), Vector3(0, 0, h * 0.84 * sz), Vector3(PI / 2, 0, 0))

## Surface entre sections. Chaque section va de l'axe bas à l'axe haut, côté +Z ; on ajoute le miroir.
static func _loft(rings: Array, caps: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rn := rings.size()
	var pn: int = rings[0].size()
	for sz: float in [1.0, -1.0]:
		var nrm := []
		for i in rn:
			var row := []
			for k in pn:
				var a: Vector3 = rings[maxi(i - 1, 0)][k]
				var b: Vector3 = rings[mini(i + 1, rn - 1)][k]
				var c: Vector3 = rings[i][maxi(k - 1, 0)]
				var d: Vector3 = rings[i][mini(k + 1, pn - 1)]
				var nn := (b - a).cross(d - c).normalized()
				row.append(Vector3(nn.x, nn.y, nn.z * sz))
			nrm.append(row)
		for i in rn - 1:
			for k in pn - 1:
				var q := [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]
				for t in [[0, 1, 2], [0, 2, 3]]:
					var tri: Array = t if sz < 0 else [t[0], t[2], t[1]]
					for j in tri:
						var p: Vector3 = rings[q[j][0]][q[j][1]]
						st.set_normal(nrm[q[j][0]][q[j][1]])
						st.add_vertex(Vector3(p.x, p.y, p.z * sz))
		if caps:
			for e in 2:
				var ring: Array = rings[0 if e == 0 else rn - 1]
				var nn := Vector3(-1 if e == 0 else 1, 0, 0)
				for k in pn - 2:
					var a: Vector3 = ring[0]
					var b: Vector3 = ring[k + 1]
					var c: Vector3 = ring[k + 2]
					Kit._tri(st, Vector3(a.x, a.y, a.z * sz), Vector3(b.x, b.y, b.z * sz), Vector3(c.x, c.y, c.z * sz), nn)
	return st.commit()

func animate(steer: float, wf: float, wr: float, dt: float, pitch: float, roll: float, brake: float) -> void:
	for w in wheels:
		if w[2]: (w[0] as Node3D).rotation.y = steer
		(w[1] as Node3D).rotate_z((wf if w[2] else wr) * dt)
	body.rotation = Vector3(roll, 0, pitch)
	brake_mat.emission_energy_multiplier = 3.5 if brake > 0.05 else 0.5
