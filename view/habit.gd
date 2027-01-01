class_name Habit
## Habillage d'une CarView : peinture et livrée, vitres, kit de carrosserie, éclairage sous caisse. Lit Build.look.

## Coupe de la caisse à la hauteur y : pour chaque tranche le long de `axis` (0 : x, 2 : z), l'extrémité de la tôle dans la direction `sg` de l'autre axe.
static func rim(tris: PackedVector3Array, y: float, along: int, sg: float, a0: float, a1: float, n: int) -> PackedFloat32Array:
	var o := PackedFloat32Array(); o.resize(n); o.fill(-INF)
	var other := 2 - along
	for i in range(0, tris.size() - 2, 3):
		var hit := []
		for k in 3:
			var p := tris[i + k]
			var q := tris[i + (k + 1) % 3]
			if (p.y < y) != (q.y < y): hit.append(p.lerp(q, (y - p.y) / (q.y - p.y)))
		if hit.size() < 2: continue
		var u: Vector3 = hit[0]; var v: Vector3 = hit[1]
		if u[along] > v[along]: var t := u; u = v; v = t
		var i0 := maxi(ceili((u[along] - a0) / (a1 - a0) * (n - 1)), 0)
		var i1 := mini(floori((v[along] - a0) / (a1 - a0) * (n - 1)), n - 1)
		for k in range(i0, i1 + 1):
			var s := a0 + (a1 - a0) * k / (n - 1)
			var f := 0.0 if v[along] - u[along] < 1e-5 else (s - u[along]) / (v[along] - u[along])
			o[k] = maxf(o[k], lerpf(u[other], v[other], f) * sg)
	return o

static func tris_of(m: MeshInstance3D) -> PackedVector3Array:
	var o := PackedVector3Array()
	for s in m.mesh.get_surface_count():
		var a := m.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if a[Mesh.ARRAY_INDEX] == null: o.append_array(v); continue
		for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array): o.append(v[i])
	return o

static func paint(m: StandardMaterial3D, l: Dictionary, c: Color) -> void:
	m.metallic = 0.4; m.roughness = 0.28
	match l.finish:
		"metal": m.metallic = 0.72; m.roughness = 0.30
		"nacre": m.metallic = 0.55; m.roughness = 0.24
		"satin": m.metallic = 0.45; m.roughness = 0.42
		"mat": m.metallic = 0.10; m.roughness = 0.66
		"chrome": m.metallic = 1.0; m.roughness = 0.05; m.albedo_color = Color(c.lerp(Color.WHITE, 0.35), m.albedo_color.a)
	var coat: bool = not l.finish in ["satin", "mat", "chrome"]
	m.clearcoat_enabled = coat
	m.clearcoat = 1.0 if Gfx.on else 0.7
	m.clearcoat_roughness = 0.03 if Gfx.on else 0.06

static func _c(h: String) -> Color: return Color(Color.html(h), 1.0) if h != "" else Color(0, 0, 0, 0)

## Décor commun à toutes les tôles peintes, nul si la voiture n'en porte aucun.
static func livery(l: Dictionary, bx: AABB, hood_x: float, like: StandardMaterial3D, only_roof := false, fix := Color(0, 0, 0, 0)) -> ShaderMaterial:
	var kind := Style.STRIPES.keys().find(l.stripe)
	if l.roof == "" and l.hood == "" and l.flip == "" and kind == 0 and not l.finish in ["metal", "nacre"] and fix.a == 0.0: return null
	var m := ShaderMaterial.new()
	m.shader = load("res://view/livree.gdshader")
	for k in ["roof", "hood", "flip"]: m.set_shader_parameter(k, _c(l[k]))
	if l.finish == "nacre" and l.flip == "": m.set_shader_parameter("flip", Color(0.92, 0.94, 1.0, 0.55))
	m.set_shader_parameter("band", _c(l.stripe_c) if kind > 0 else Color(0, 0, 0, 0))
	m.set_shader_parameter("kind", kind)
	if fix.a > 0.0: m.set_shader_parameter("fix", fix); m.set_shader_parameter("tex", like.albedo_texture)
	m.set_shader_parameter("lo", bx.position)
	m.set_shader_parameter("hi", bx.end)
	m.set_shader_parameter("roof_y", bx.end.y - 0.19)
	m.set_shader_parameter("hood_x", hood_x)
	m.set_shader_parameter("flakes", 1.0 if l.finish in ["metal", "nacre"] else 0.0)
	m.set_shader_parameter("only_roof", only_roof)
	m.set_shader_parameter("rough", like.roughness if not only_roof else 0.28)
	m.set_shader_parameter("metal", like.metallic if not only_roof else 0.4)
	m.set_shader_parameter("coat", like.clearcoat if like.clearcoat_enabled else 0.0)
	return m

## Pied du pare-brise : là où la tôle quitte le capot pour monter au toit.
static func scuttle(t: PackedVector3Array, bx: AABB) -> float:
	var y := bx.position.y + bx.size.y * 0.72
	var x := rim(t, y, 2, -1.0, -0.3, 0.3, 7)
	return -x[3] - 0.16 if x[3] > -INF else bx.position.x + bx.size.x * 0.3

static func stuff(l: Dictionary, c: Color) -> StandardMaterial3D:
	match l.kit:
		"caisse":
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			paint(m, l, c)
			return m
		"carbone": return carbon()
	return Gfx.flat(Color(0.018, 0.018, 0.02), 0.34)

static var _carbon: StandardMaterial3D
## Carbone verni : sergé 2x2 dessiné dans une petite image.
static func carbon() -> StandardMaterial3D:
	if _carbon: return _carbon
	var im := Image.create(64, 64, true, Image.FORMAT_RGB8)
	var nr := Image.create(64, 64, true, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var warp := ((x / 8 + y / 8) % 4) < 2
			var u := (x % 8 if warp else y % 8) / 7.0 * 2.0 - 1.0
			var v := (0.030 if warp else 0.060) * (1.0 - 0.45 * u * u)
			im.set_pixel(x, y, Color(v, v, v * 1.06))
			nr.set_pixel(x, y, Color(0.5 + (0.32 * u if warp else 0.0), 0.5 + (0.0 if warp else 0.32 * u), 0.92))
	im.generate_mipmaps(); nr.generate_mipmaps(true)
	_carbon = StandardMaterial3D.new()
	_carbon.albedo_texture = ImageTexture.create_from_image(im)
	_carbon.normal_enabled = true
	_carbon.normal_texture = ImageTexture.create_from_image(nr)
	_carbon.normal_scale = 0.6
	_carbon.metallic = 0.35; _carbon.roughness = 0.38
	_carbon.clearcoat_enabled = true; _carbon.clearcoat = 1.0; _carbon.clearcoat_roughness = 0.03
	_carbon.uv1_triplanar = true
	_carbon.uv1_scale = Vector3.ONE * 22.0
	_carbon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _carbon

## Lame : section en goutte tendue le long du bord de la tôle. pts : [position, direction sortante].
static func _blade(pts: Array, out: float, thick: float, rise: float) -> ArrayMesh:
	var rings := []
	for i in pts.size():
		var p: Vector3 = pts[i][0]
		var d: Vector3 = pts[i][1]
		var k: float = pts[i][2] if pts[i].size() > 2 else 1.0
		var q := PackedVector3Array()
		for w in [Vector2(-0.05, 0.0), Vector2(0.0, -thick * 0.5), Vector2(out * 0.7, -thick * 0.5), Vector2(out, -thick * 0.1), Vector2(out, thick * 0.3), Vector2(out * 0.6, thick * 0.5), Vector2(0.004, rise), Vector2(-0.05, rise)]:
			q.append(p + d * (w.x * (k if w.x > 0.0 else 1.0)) + Vector3(0, w.y, 0))
		rings.append(q)
	return Jantes.loft(rings)

## Bouclier avant, bas de caisse et diffuseur, taillés sur le contour réel de la tôle.
static func kit(n: Node3D, t: PackedVector3Array, bx: AABB, axle: Vector2, r: float, l: Dictionary, c: Color) -> void:
	var m := stuff(l, c)
	var y := bx.position.y + 0.065
	for job in [["lip", -1.0], ["diff", 1.0]]:
		if not l[job[0]]: continue
		var sg: float = job[1]
		var hw := bx.size.z * 0.5
		var N := 41
		# plus proche hauteur où la tôle forme un contour continu
		var e := PackedFloat32Array()
		var yy := y
		for k in 6:
			e = rim(t, yy, 2, sg, -hw * 0.86, hw * 0.86, N)
			if Array(e.slice(8, N - 8)).filter(func(v): return v == -INF or v < bx.size.x * 0.33).size() <= 2: break
			yy += 0.03
		var far := -INF
		for v in e: far = maxf(far, v)
		for i in N: if e[i] == -INF or e[i] < far - 0.45: e[i] = far - 0.45
		# le contour est lissé : une prise d'air ne doit pas creuser la lame
		var s := PackedFloat32Array(e)
		for pass_ in 3:
			var q := s.duplicate()
			for i in range(1, N - 1): q[i] = maxf(s[i], (s[i - 1] + s[i + 1]) * 0.5)
			s = q
		var pts := []
		for i in N:
			var z := lerpf(-hw * 0.86, hw * 0.86, float(i) / (N - 1))
			var tg := Vector2(s[mini(i + 1, N - 1)] - s[maxi(i - 1, 0)], hw * 1.72 / (N - 1) * (2.0 if i > 0 and i < N - 1 else 1.0)).normalized()
			pts.append([Vector3(s[i] * sg, yy - 0.030, z), Vector3(tg.y * sg, 0, -tg.x).normalized(), 1.0])
		if job[0] == "lip":
			Kit.add(n, _blade(pts, 0.055, 0.014, 0.030), m)
			for zs: float in [-1.0, 1.0]:
				var q: Array = pts[3 if zs < 0.0 else N - 4]
				Kit.add(n, Kit.box(Vector3(0.15, 0.085, 0.010), 0.004), m, (q[0] as Vector3) + Vector3(0.03, 0.045, zs * 0.008), Vector3(0, zs * 0.12, 0))
				# haubans de lame
				var h: Array = pts[13 if zs < 0.0 else N - 14]
				Kit.add(n, Geo.tube([(h[0] as Vector3) + Vector3(-0.045, 0.004, 0), (h[0] as Vector3) + Vector3(-0.004, 0.10, 0)], 0.0035, 8), Kit.mat("acier"))
		else:
			var mid := pts.slice(7, N - 7)
			Kit.add(n, _blade(mid, 0.030, 0.016, 0.050), m)
			for k in 5:
				var q: Array = mid[2 + k * (mid.size() - 5) / 4]
				Kit.add(n, Geo.extr(PackedVector2Array([Vector2(0.045, 0.03), Vector2(0.045, -0.045), Vector2(0.02, -0.055), Vector2(-0.30, -0.01), Vector2(-0.30, 0.03)]), 0.008, 0.002), m, (q[0] as Vector3) + Vector3(-0.03, 0.012, 0), Vector3(0, PI / 2, 0))
			Kit.add(n, Kit.box(Vector3(0.08, 0.030, 0.05), 0.010), Kit.glow(Color(0.9, 0.02, 0.01), 0.5), (pts[N / 2][0] as Vector3) + Vector3(0.0, 0.028, 0))
	if l.skirt:
		var x0 := axle.x + r * 1.22
		var x1 := axle.y - r * 1.22
		for sg: float in [-1.0, 1.0]:
			var N := 15
			var yy := y
			var e := PackedFloat32Array()
			for k in 6:
				e = rim(t, yy, 0, sg, x0, x1, N)
				if not e.has(-INF): break
				yy += 0.03
			var far := -INF
			for v in e: far = maxf(far, v)
			if far == -INF: continue
			var pts := []
			for i in N: pts.append([Vector3(lerpf(x0, x1, float(i) / (N - 1)), yy - 0.028, maxf(e[i], far - 0.05) * sg), Vector3(0, 0, sg), 0.7 + 0.5 * i / (N - 1)])
			Kit.add(n, _blade(pts, 0.050, 0.014, 0.045), m)
			Kit.add(n, Kit.box(Vector3(0.22, 0.095, 0.010), 0.004), m, (pts[N - 2][0] as Vector3) + Vector3(0, 0.045, sg * 0.055))

## Aileron posé sur l'arête arrière : becquet rapporté ou queue de canard.
static func ducktail(n: Node3D, t: PackedVector3Array, bx: AABB, l: Dictionary, c: Color, k: float) -> void:
	var hw := bx.size.z * 0.5
	# arête de malle : plus haute ligne encore proche de l'extrémité arrière
	var N := 21
	var y := bx.position.y + bx.size.y * 0.50
	var best := y
	for i in 22:
		var yy := y + i * 0.03
		var e := rim(t, yy, 2, 1.0, -0.2, 0.2, 5)
		if e[2] == -INF or e[2] < bx.end.x - 0.32: break
		best = yy
	var e := rim(t, best - 0.01, 2, 1.0, -hw * 0.74, hw * 0.74, N)
	var far := -INF
	for v in e: far = maxf(far, v)
	if far == -INF: return
	var up := (0.030 if l.wing_s == "becquet" else 0.075) + 0.05 * k
	var len_ := 0.10 if l.wing_s == "becquet" else 0.17
	var rings := []
	for i in N:
		var s := float(i) / (N - 1) * 2.0 - 1.0
		var x := maxf(e[i], far - 0.20)
		var h := up * (1.0 - pow(absf(s), 5.0) * 0.75)
		var p := Vector3(x, best, s * hw * 0.74)
		var q := PackedVector3Array()
		for w in [Vector2(-len_, -0.012), Vector2(-len_ * 0.55, h * 0.30), Vector2(-len_ * 0.2, h * 0.78), Vector2(0.012, h), Vector2(0.020, h - 0.008), Vector2(-0.002, h * 0.35), Vector2(-0.004, -0.03), Vector2(-len_ * 0.6, -0.04)]: q.append(p + Vector3(w.x, w.y, 0))
		rings.append(q)
	Kit.add(n, Jantes.loft(rings), stuff(l, c))

## Tubes lumineux sous la caisse, avec leur halo au sol.
static func neon(n: Node3D, bx: AABB, axle: Vector2, r: float, c: Color) -> void:
	var g := Kit.glow(c, 7.0)
	var y := bx.position.y + 0.02
	var hw := bx.size.z * 0.5 - 0.14
	for sg: float in [-1.0, 1.0]: Kit.add(n, Geo.tube([Vector3(axle.x + r * 1.3, y, sg * hw), Vector3(axle.y - r * 1.3, y, sg * hw)], 0.008, 8), g)
	for x: float in [bx.position.x + 0.24, bx.end.x - 0.24]: Kit.add(n, Geo.tube([Vector3(x, y, -hw * 0.7), Vector3(x, y, hw * 0.7)], 0.008, 8), g)
	for x: float in [axle.x * 0.95, 0.0, axle.y * 0.95]:
		for sg: float in [-0.55, 0.55]:
			var o := OmniLight3D.new()
			o.position = Vector3(x, 0.10, sg * hw)
			o.light_color = c
			o.light_energy = 1.5
			o.omni_range = 1.9
			o.omni_attenuation = 1.2
			o.light_specular = 0.6
			o.shadow_enabled = false
			n.add_child(o)
