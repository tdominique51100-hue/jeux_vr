class_name Scenery
extends RefCounted
## Décors extérieurs de l'édition PC : circuit, piste d'accélération, aire d'essais.
var world: Node3D
var when := "jour"
var boxes: Array = []       ## obstacles fixes : {c, a, h, r (demi-largeur d'écrasement)}
var ramps: Array = []       ## boîtes inclinées de la physique souple : {t, h}
var rails: Array = []       ## tronçons de glissière : [a, b] en plan
var press: Node3D
var soft := false
var rng := RandomNumberGenerator.new()
var _w := {}

static func to3(p: Vector2, y := 0.0) -> Vector3: return Vector3(-p.x, y, p.y)

func _init(w: Node3D, t: String) -> void:
	world = w; when = t
	rng.seed = 3

func wet() -> bool: return when == "pluie"

func road() -> StandardMaterial3D:
	if _w.has("road"): return _w.road
	var m := Gfx.mat("asphalt_track", 0.22, Color(0.62, 0.62, 0.64) if not wet() else Color(0.30, 0.31, 0.33)).duplicate() as StandardMaterial3D
	if wet():
		m.roughness = 0.42
		m.metallic_specular = 0.75
		m.normal_scale = 0.35
	_w.road = m
	return m

func ground() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(3200, 3200)
	Kit.add(world, p, Gfx.mat("leafy_grass", 0.17, Color(0.50, 0.78, 0.40) if not wet() else Color(0.36, 0.52, 0.30)), Vector3(-200, -0.04, 100))

func _paint(c: Color) -> StandardMaterial3D: return Gfx.flat(c, 0.55 if not wet() else 0.2)

## Disperse un modèle en gardant ses niveaux de détail : une instance par exemplaire, coupée au-delà de « far ».
func scatter(id: String, pts: Array, lo: float, hi: float, far: float, shadow := true) -> void:
	var src: Node3D = (load("res://assets/pc/models/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	var ms := src.find_children("*", "MeshInstance3D", true, false)
	for p: Vector3 in pts:
		var s := rng.randf_range(lo, hi)
		var m: MeshInstance3D = ms[rng.randi() % ms.size()] if ms.size() > 1 and id.begins_with("shrub") else ms[0]
		var i := MeshInstance3D.new()
		i.mesh = m.mesh
		i.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p)
		i.visibility_range_end = far
		i.visibility_range_end_margin = 12.0
		i.lod_bias = 0.7 if Gfx.level < 3 else 1.5
		if not shadow: i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(i)
	src.free()

## Touffes d'herbe en semis serré le long de la chaussée.
func tufts(pts: Array) -> void:
	if Gfx.level < 1 or pts.is_empty(): return
	var src: Node3D = (load("res://assets/pc/models/grass_medium_02/grass_medium_02.gltf") as PackedScene).instantiate()
	var small: MeshInstance3D = null
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if small == null or m.mesh.get_faces().size() < small.mesh.get_faces().size(): small = m
	# paquets de 40 mètres : ceux qui sont loin ne se dessinent pas
	var cells := {}
	for p: Vector3 in pts:
		var k := Vector2i(int(floor(p.x / 40.0)), int(floor(p.z / 40.0)))
		if not cells.has(k): cells[k] = []
		cells[k].append(p)
	for k in cells:
		var o := Vector3(k.x * 40.0 + 20.0, 0, k.y * 40.0 + 20.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = small.mesh
		mm.instance_count = cells[k].size()
		for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.7)), cells[k][i] - o))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = o
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 70.0 if Gfx.level < 3 else 130.0
		world.add_child(mi)
	src.free()

## Arbre photographié sur trois plans croisés, haut d'un mètre.
static func tree_mesh(id: String) -> Mesh:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/pc/models/bois/%s.png" % id)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.28
	m.roughness = 1.0
	m.metallic_specular = 0.1
	m.vertex_color_use_as_albedo = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asp := 0.5 if id == "sapin" else 1.0
	for k in 3:
		var d := Vector3(cos(k * PI / 3), 0, sin(k * PI / 3)) * 0.5 * asp
		for side: float in [1.0, -1.0]:
			# les deux faces sont dessinées, normales vers le ciel : pas de face noire à contre-jour
			var q := [[-d, 0, 1], [d, 1, 1], [d + Vector3.UP, 1, 0], [-d + Vector3.UP, 0, 0]]
			for i in ([0, 1, 2, 0, 2, 3] if side > 0 else [2, 1, 0, 3, 2, 0]):
				st.set_normal((Vector3.UP + d.cross(Vector3.UP).normalized() * side * 0.5).normalized())
				st.set_uv(Vector2(q[i][1], q[i][2]))
				st.add_vertex(q[i][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	return mesh

## Bois lointains : trois essences, regroupées par massifs, une planche photographique par arbre.
func forest(places: PackedVector3Array) -> void:
	var grove := FastNoiseLite.new()
	grove.seed = 9; grove.frequency = 0.011
	var lots := {"sapin": [], "feuillu": [], "grand": []}
	for p in places:
		var k := grove.get_noise_2d(p.x, p.z) + rng.randf_range(-0.18, 0.18)
		lots["sapin" if k > 0.10 else ("grand" if k < -0.16 else "feuillu")].append(p)
	for id in lots:
		if lots[id].is_empty(): continue
		var mesh := tree_mesh(id)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = lots[id].size()
		for i in mm.instance_count:
			var s: float = {"sapin": rng.randf_range(13.0, 21.0), "feuillu": rng.randf_range(7.5, 12.0), "grand": rng.randf_range(10.0, 16.0)}[id]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.15), s, s)), lots[id][i] - Vector3(0, s * 0.015, 0)))
			var g := rng.randf_range(0.62, 0.95)
			mm.set_instance_color(i, Color(g * rng.randf_range(0.80, 0.98), g, g * 0.72))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mi)

func block(c: Vector2, a: float, h: Vector2, height: float, m: Material, crush := 1.2) -> void:
	Kit.add(world, Kit.box(Vector3(h.x * 2.0, height, h.y * 2.0), 0.02), m, to3(c, height * 0.5), Vector3(0, a, 0))
	boxes.append({"c": c, "a": a, "h": h, "r": crush, "y": height})

func barrier(c: Vector2, a: float) -> void:
	Gfx.prop(world, "concrete_road_barrier", to3(c), a)
	boxes.append({"c": c, "a": a, "h": Vector2(0.78, 0.32), "r": 0.8, "y": 0.83})

func pole(c: Vector2, r := 0.16, height := 5.0) -> void:
	Kit.add(world, Geo.cyl(r, height, 24), Gfx.flat(Color(0.75, 0.55, 0.05), 0.5, 0.3), to3(c, height * 0.5))
	boxes.append({"c": c, "a": 0.0, "h": Vector2(r, r), "r": r, "y": height})

## Objet mobile : il s'envole au passage de la voiture.
func toy(id: String, c: Vector2, y: float, size: Vector3, kg: float, yaw := 0.0) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = kg
	b.position = to3(c, y + size.y * 0.5)
	b.rotation.y = yaw
	var s := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	s.shape = bx
	b.add_child(s)
	if id == "plot":
		var o := Gfx.flat(Color(1.0, 0.22, 0.02), 0.5)
		Kit.add(b, Geo.lathe(PackedVector2Array([Vector2(0.17, -0.33), Vector2(0.145, -0.31), Vector2(0.03, 0.36), Vector2(0, 0.365)]), 28), o)
		Kit.add(b, Kit.box(Vector3(0.42, 0.035, 0.42), 0.012), Gfx.flat(Color(0.05, 0.05, 0.05), 0.8), Vector3(0, -0.34, 0))
		Kit.add(b, Geo.cyl(0.101, 0.11, 28, 0.079), Gfx.flat(Color(0.92, 0.92, 0.9), 0.35), Vector3(0, 0.0, 0))
	else: Gfx.prop(b, id, Vector3(0, -size.y * 0.5, 0))
	b.sleeping = true
	world.add_child(b)
	return b

## Rampe : c est le bas de la pente, a le sens de montée.
func ramp(c: Vector2, a: float, length: float, width: float, height: float, m: Material) -> void:
	var slope := atan2(height, length)
	var hyp := length / cos(slope)
	var th := 0.5
	# repère : -x vers l'avant de la montée
	var b := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), -slope)
	var d := Vector2.from_angle(a)
	var mid := to3(c + d * length * 0.5, height * 0.5) - b.y * th * 0.5
	ramps.append({"t": Transform3D(b, mid), "h": Vector3(hyp, th, width) * 0.5})
	var p := PrismMesh.new()
	p.left_to_right = 0.0
	p.size = Vector3(length, height, width)
	Kit.add(world, p, m, to3(c + d * length * 0.5, height * 0.5), Vector3(0, a, 0))
	for z: float in [-0.5, 0.5]:
		var s := Kit.add(world, Kit.box(Vector3(hyp, 0.03, 0.12), 0.004), _paint(Color(0.92, 0.60, 0.03)), Vector3.ZERO)
		s.transform = Transform3D(b, to3(c + d * length * 0.5, height * 0.5) + b.z * (width * z - 0.08 * signf(z)) + b.y * 0.012)

## Terrain de cascade de la physique souple : tremplin, rampe à tonneau, ralentisseurs, presse hydraulique.
func _stunts(con: Material, yel: Material) -> void:
	var st := Gfx.mat("box_profile_metal_sheet", 0.6, Color(0.42, 0.44, 0.47), 0.7, 0.6)
	ramp(Vector2(20, -84), 0.0, 13.0, 5.0, 2.1, st)
	ramp(Vector2(76, -84), PI, 17.0, 7.0, 2.1, st)
	ramp(Vector2(10, 40), 0.0, 8.0, 1.0, 1.35, st)
	for k in 6:
		var c := Vector2(-20.0 + k * 5.0, -10.0)
		Kit.add(world, Kit.box(Vector3(0.7, 0.10, 6.0), 0.045), yel if k % 2 == 0 else Gfx.flat(Color(0.03, 0.03, 0.03), 0.6), to3(c, 0.03))
		ramps.append({"t": Transform3D(Basis(Vector3(0, 0, 1), 0.22), to3(c - Vector2(0.16, 0), 0.0)), "h": Vector3(0.18, 0.075, 3.0)})
		ramps.append({"t": Transform3D(Basis(Vector3(0, 0, 1), -0.22), to3(c + Vector2(0.16, 0), 0.0)), "h": Vector3(0.18, 0.075, 3.0)})
	# presse : quatre colonnes et un plateau de fonte
	var o := PRESS
	for x: float in [-3.1, 3.1]:
		for y: float in [-1.75, 1.75]: Kit.add(world, Geo.cyl(0.14, 4.6, 24), Gfx.flat(Color(0.75, 0.77, 0.80), 0.18, 0.95), to3(o + Vector2(x, y), 2.3))
	Kit.add(world, Kit.box(Vector3(7.0, 0.5, 4.1), 0.06), yel, to3(o, 4.7))
	press = Node3D.new()
	world.add_child(press)
	Kit.add(press, Kit.box(Vector3(5.8, 0.42, 3.0), 0.04), Gfx.flat(Color(0.20, 0.21, 0.23), 0.35, 0.8), Vector3(0, 0.21, 0))
	Kit.add(press, Geo.cyl(0.32, 3.4, 32), Gfx.flat(Color(0.85, 0.87, 0.9), 0.12, 1.0), Vector3(0, 2.1, 0))
	press.position = to3(o, 3.6)

const PRESS := Vector2(-70, 62)

func mast(c: Vector2, a: float) -> void:
	Kit.add(world, Geo.cyl(0.16, 14.0, 16, 0.09), Gfx.flat(Color(0.5, 0.52, 0.55), 0.4, 0.8), to3(c, 7.0))
	for k in 3: Kit.add(world, Kit.box(Vector3(0.18, 0.34, 0.5), 0.03), Kit.glow(Color(1, 0.96, 0.86), 9.0 if when == "nuit" else 0.4), to3(c, 13.8) + Vector3(0, 0, (k - 1) * 0.6).rotated(Vector3.UP, a), Vector3(0, a, 0.5))
	if when != "nuit": return
	var s := SpotLight3D.new()
	s.position = to3(c, 13.6)
	s.light_color = Color(1.0, 0.95, 0.86)
	s.light_energy = 70.0
	s.spot_range = 62.0
	s.spot_angle = 58.0
	s.shadow_enabled = false
	s.distance_fade_enabled = true
	s.distance_fade_begin = 170.0
	world.add_child(s)
	s.look_at_from_position(s.position, to3(c + Vector2.from_angle(a) * 16.0))

## Point posé sur le terrain.
static func on(p: Vector2, y := 0.0, ref := -Relief.HAUT) -> Vector3: return Vector3(-p.x, y + Relief.h(p, ref), p.y)

func _shader(path: String, tex: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	for k in [["col", "col"], ["nor", "nor"], ["rough", "rough"]]:
		if k[0] == "rough" and tex == "leafy_grass": continue
		m.set_shader_parameter(k[0], load("res://assets/pc/tex/%s_%s.jpg" % [tex, k[1]]))
	m.set_shader_parameter("wet", 1.0 if wet() else 0.0)
	return m

func _asphalt(side: bool) -> ShaderMaterial:
	var k := "bord" if side else "piste"
	if not _w.has(k):
		_w[k] = _shader("res://view/chaussee.gdshader", "asphalt_track")
		_w[k].set_shader_parameter("shoulder", 1.0 if side else 0.0)
	return _w[k]

func _turf() -> ShaderMaterial:
	if not _w.has("herbe"): _w.herbe = _shader("res://view/herbe.gdshader", "leafy_grass")
	return _w.herbe

func _line() -> StandardMaterial3D: return Gfx.flat(Color(0.66, 0.66, 0.63), 0.6 if not wet() else 0.25)

## Trajectoire idéale : large à l'entrée, corde, large à la sortie. Écart à l'axe pour chaque échantillon, et zones de freinage.
var line := PackedFloat32Array()
var braking := PackedFloat32Array()

func _racing(t: Track) -> void:
	if not line.is_empty(): return
	var n := t.pts.size()
	var c := PackedFloat32Array()
	for i in n: c.append(clampf(t.curvature(i) * 110.0, -1.0, 1.0))
	var blur := func(a: PackedFloat32Array, r: int) -> PackedFloat32Array:
		var o := PackedFloat32Array()
		for i in n:
			var s := 0.0; var w := 0.0
			for k in range(-r, r + 1): var q := 1.0 - absf(k) / (r + 1.0); s += a[posmod(i + k, n)] * q; w += q
			o.append(s / w)
		return o
	var near: PackedFloat32Array = blur.call(c, 4)
	var wide: PackedFloat32Array = blur.call(c, 16)
	for i in n:
		line.append(clampf(near[i] * 8.0 - wide[i] * 6.0, -4.3, 4.3))
		var ahead := 0.0
		for k in range(3, 16): ahead = maxf(ahead, absf(near[posmod(i + k, n)]))
		braking.append(clampf(ahead * 1.6 - absf(near[i]) * 1.8, 0.0, 1.0))

## Ruban drapé sur le relief, avec coordonnées le long et en travers de la piste.
func _ribbon(t: Track, o0: float, o1: float, y: float, m: Material, cuts := 1, pick := Callable(), lift := Callable()) -> void:
	_racing(t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := t.pts.size()
	var flip := o1 < o0
	for i in n:
		if pick.is_valid() and not pick.call(i): continue
		for step in 2:
			# un pas de 2 mètres : le ruban suit les crêtes
			var row := []
			for e in 2:
				var f := (step + e) * 0.5
				var j := (i + 1) % n
				var p := t.pts[i].lerp(t.pts[j], f)
				var d := t.dirs[i].lerp(t.dirs[j], f).normalized()
				var c := Color(lerpf(line[i], line[j], f) / 16.0 + 0.5, lerpf(braking[i], braking[j], f), 0)
				for k in cuts + 1:
					var o := lerpf(o0, o1, float(k) / cuts)
					var q := p - d.orthogonal() * o
					var up: float = y + (lift.call(float(k) / cuts, i + f) if lift.is_valid() else 0.0)
					row.append([Vector3(-q.x, Relief.h(q) + up, q.y), Vector2(o, (i + f) * Track.STEP), c if absf(o) < 7.4 else Color(absf(o) / 40.0, 0, 0), Relief.normal(q)])
			for k in cuts:
				var a: int = k; var b: int = k + cuts + 1
				for x in ([a, b + 1, b, a, a + 1, b + 1] if not flip else [a, b, b + 1, a, b + 1, a + 1]):
					st.set_uv(row[x][1]); st.set_color(row[x][2]); st.set_normal(row[x][3]); st.add_vertex(row[x][0])
	if lift.is_valid(): st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

## Vibreur bombé, peint par tronçons de deux mètres.
func _kerb(t: Track, sg: float, col: int, m: Material) -> void:
	_ribbon(t, sg * Track.HALF, sg * (Track.HALF + 1.1), 0.004, m, 5, func(i): return absf(t.curvature(i)) > 0.009 and i % 2 == col, func(k: float, _s: float) -> float: return 0.032 * sin(k * PI * 0.85))

## Terrain : grille de 6 mètres au loin, creusée sous la piste que recouvrent les rubans.
func _land(t: Track) -> void:
	var g := Relief.grid()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := Relief.NX / 2 - 1
	var nz := Relief.NZ / 2 - 1
	var close := {}
	for p in t.pts:
		for dx in range(-3, 4): for dz in range(-3, 4):
			var k := Vector2i(int((-p.x - Relief.X0) / 6.0) + dx, int((p.y - Relief.Z0) / 6.0) + dz)
			var w := Vector2(-(Relief.X0 + k.x * 6.0), Relief.Z0 + k.y * 6.0)
			close[k] = minf(close.get(k, 99.0), w.distance_to(p))
	for j in nz:
		for i in nx:
			var p := Vector2(-(Relief.X0 + i * 6.0), Relief.Z0 + j * 6.0)
			var d: float = close.get(Vector2i(i, j), 99.0)
			var q := (j * 2) * Relief.NX + i * 2
			var y: float = g[q] if i in range(1, nx - 1) and j in range(1, nz - 1) else -0.04
			st.set_color(Color(minf(d / 40.0, 1.0), 0, 0))
			st.set_uv(Vector2(0, p.x))
			st.add_vertex(Vector3(-p.x, y - 0.03 - 0.45 * (1.0 - smoothstep(8.0, 14.5, d)), p.y))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			for x in [a, a + 1, a + nx, a + 1, a + nx + 1, a + nx]: st.add_index(x)
	st.generate_normals()
	Kit.add(world, st.commit(), _turf())
	# au-delà de la grille, prairie plate
	var m := _turf()
	var x1 := Relief.X0 + (nx - 1) * 6.0
	var z1 := Relief.Z0 + (nz - 1) * 6.0
	for r in [Rect2(-3000, -3000, 6000, 3000 + Relief.Z0), Rect2(-3000, z1, 6000, 3000 - z1), Rect2(-3000, Relief.Z0, 3000 + Relief.X0, z1 - Relief.Z0), Rect2(x1, Relief.Z0, 3000 - x1, z1 - Relief.Z0)]:
		var pm := PlaneMesh.new()
		pm.size = r.size
		Kit.add(world, pm, m, Vector3(r.position.x + r.size.x * 0.5, -0.07, r.position.y + r.size.y * 0.5))

## Panneaux de freinage à 150, 100 et 50 mètres des gros virages, postes de commissaires, réclames sur les glissières.
func _signs(t: Track) -> void:
	var n := t.pts.size()
	var steel := Gfx.flat(Color(0.52, 0.54, 0.56), 0.42, 0.85)
	var font: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	var sheet := Gfx.flat(Color(0.88, 0.88, 0.86), 0.5)
	var last := -99
	for i in n:
		var c := absf(t.curvature(i))
		if c < 0.014 or absf(t.curvature(i - 4)) > 0.012 or i - last < 26 or i < 6: continue
		last = i
		var sg := signf(t.curvature(i))
		for k in 3:
			var j := posmod(i - [37, 25, 12][k], n)
			var side := t.dirs[j].orthogonal() * sg
			var p := t.pts[j] + side * 11.2
			var a := t.dirs[j].angle()
			for z: float in [-0.35, 0.35]: Kit.add(world, Geo.cyl(0.025, 1.9, 8), steel, on(p + side * z, 0.95))
			Kit.add(world, Kit.box(Vector3(0.03, 0.85, 1.05), 0.01), sheet, on(p, 1.55), Vector3(0, a, 0))
			var l := Label3D.new()
			l.text = ["150", "100", "50"][k]
			l.font = font; l.font_size = 150; l.pixel_size = 0.0048
			l.modulate = Color(0.02, 0.02, 0.02); l.outline_size = 0; l.shaded = true
			l.position = on(p, 1.55) + to3(-t.dirs[j]) * 0.022
			l.rotation.y = a + PI / 2
			world.add_child(l)
		# poste de commissaires à la corde, côté extérieur
		var q := t.pts[i] + t.dirs[i].orthogonal() * sg * 18.6
		var hut := Node3D.new()
		hut.position = on(q)
		hut.rotation.y = t.dirs[i].angle()
		world.add_child(hut)
		var or_ := _paint(Color(0.85, 0.25, 0.02))
		for x: float in [-1.1, 1.1]:
			for z: float in [-0.8, 0.8]: Kit.add(hut, Kit.box(Vector3(0.09, 2.5, 0.09), 0.01), steel, Vector3(x, 1.25, z))
		Kit.add(hut, Kit.box(Vector3(2.5, 0.08, 1.9), 0.02), or_, Vector3(0, 2.52, 0))
		Kit.add(hut, Kit.box(Vector3(2.3, 0.95, 0.04), 0.01), or_, Vector3(0, 0.62, 0.8 * -signf(sg)))
	var ads := [["MÉCANO", Color(0.92, 0.42, 0.03), Color(0.03, 0.03, 0.04)], ["HUILES DURANCE", Color(0.02, 0.10, 0.32), Color(0.95, 0.85, 0.1)], ["PNEUS VELAY", Color(0.86, 0.80, 0.05), Color(0.02, 0.02, 0.02)], ["FREINS KORBA", Color(0.55, 0.02, 0.03), Color(0.95, 0.95, 0.95)], ["OUTILLAGE RIVOL", Color(0.03, 0.25, 0.12), Color(0.95, 0.95, 0.95)]]
	for i in range(4, rails.size(), 9):
		var a: Vector2 = rails[i][0]
		var b: Vector2 = rails[i][1]
		var j := 0
		var best := INF
		for k in n: if t.pts[k].distance_squared_to(a) < best: best = t.pts[k].distance_squared_to(a); j = k
		var inw := (t.pts[j] - a).normalized()
		var ad: Array = ads[(i / 9) % ads.size()]
		var mid := (a + b) * 0.5 + inw * 0.10
		var ang := (b - a).angle()
		var pz := atan2(Relief.h(b) - Relief.h(a), a.distance_to(b))
		var pan := Kit.add(world, Kit.box(Vector3(a.distance_to(b) * 0.96, 0.62, 0.02), 0.005), _paint(ad[1]), Vector3.ZERO)
		pan.transform = Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3(0, 0, 1), -pz), on(mid, 0.62))
		var l := Label3D.new()
		l.text = ad[0]; l.font = font; l.font_size = 110; l.pixel_size = 0.0045; l.modulate = ad[2]; l.outline_size = 0; l.shaded = true
		l.transform = Transform3D(Basis.looking_at(-to3(inw)), on(mid + inw * 0.016, 0.62))
		l.visibility_range_end = 160.0
		world.add_child(l)

func track(t: Track, ribbon: Callable, billboards: Callable) -> void:
	_land(t)
	var lane := _asphalt(false)
	var grass_m := _turf()
	_ribbon(t, -Track.HALF - 1.2, Track.HALF + 1.2, 0.0, lane, 10)
	for sg: float in [-1.0, 1.0]:
		_ribbon(t, sg * (Track.HALF + 1.2), sg * (Track.HALF + 2.6), -0.004, _asphalt(true), 2)
		_ribbon(t, sg * (Track.HALF + 2.6), sg * 15.2, -0.02, grass_m, 4)
	var white := _paint(Color(0.88, 0.88, 0.86))
	_ribbon(t, -Track.HALF + 0.05, -Track.HALF + 0.20, 0.006, _line())
	_ribbon(t, Track.HALF - 0.20, Track.HALF - 0.05, 0.006, _line())
	var red := _paint(Color(0.68, 0.03, 0.025))
	for sg: float in [-1.0, 1.0]:
		for col in 2: _kerb(t, sg, col, red if col == 0 else white)
	var clear := func(p: Vector2, d: float) -> bool:
		for q in t.pts: if q.distance_squared_to(p) < d * d: return false
		return true
	var near := []
	var far := PackedVector3Array()
	var bush := []
	var grass := []
	var n := t.pts.size()
	# glissières à profil ondulé, poteaux, piles de pneus à l'extérieur des virages
	var prof := [Vector2(0, 0.46), Vector2(0.055, 0.52), Vector2(0.055, 0.56), Vector2(0, 0.62), Vector2(0, 0.66), Vector2(0.055, 0.72), Vector2(0.055, 0.76), Vector2(0, 0.82)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts := []
	var tyres := []
	for i in n:
		var j := (i + 1) % n
		for sg: float in [-1.0, 1.0]:
			var na := t.dirs[i].orthogonal() * -sg
			var nb := t.dirs[j].orthogonal() * -sg
			var a := t.pts[i] + na * 16.0
			var b := t.pts[j] + nb * 16.0
			if clear.call(a, 15.0) and clear.call(b, 15.0):
				for k in prof.size() - 1:
					var q: Vector2 = prof[k]
					var r: Vector2 = prof[k + 1]
					var v := [on(a - na * q.x, q.y), on(b - nb * q.x, q.y), on(b - nb * r.x, r.y), on(a - na * r.x, r.y)]
					var nr := (to3(-na) * (r.y - q.y) + Vector3.UP * (q.x - r.x)).normalized()
					for x in [0, 1, 2, 0, 2, 3]: st.set_normal(nr); st.add_vertex(v[x])
				posts.append(on(a + na * 0.06, 0.4))
				rails.append([a, b])
				if t.curvature(i) * sg < -0.011:
					for q in 5: tyres.append(on(a.lerp(b, q / 5.0) - na * 0.55, 0.0))
			for q in 7:
				var g := t.pts[i] + na * rng.randf_range(8.9, 15.0) + t.dirs[i] * rng.randf_range(-2.0, 2.0)
				if clear.call(g, 8.7): grass.append(on(g, -0.03))
			var d := rng.randf_range(20.0, 95.0)
			var p := t.pts[i] + na * d + t.dirs[i] * rng.randf_range(-3.0, 3.0)
			if clear.call(p, 20.0):
				if d < 46.0 and rng.randf() < 0.42: near.append(on(p, -0.1))
				elif d >= 46.0: far.append(on(p))
			var u := t.pts[i] + na * rng.randf_range(17.5, 27.0)
			if rng.randf() < 0.5 and clear.call(u, 17.0): bush.append(on(u, -0.05))
	var steel := Gfx.flat(Color(0.52, 0.54, 0.56), 0.42, 0.85).duplicate() as StandardMaterial3D
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	Kit.add(world, st.commit(), steel)
	_many(Kit.box(Vector3(0.08, 0.95, 0.12), 0.01), steel, posts, 0.0)
	var ty := Geo.torus(0.24, 0.10, 14, 6)
	for h in 4:
		var c: Array = tyres.map(func(p): return p + Vector3(0, 0.1 + h * 0.19, 0))
		_many(ty, Gfx.flat(Color(0.030, 0.030, 0.032), 0.85) if h != 2 else _paint(Color(0.82, 0.82, 0.8)), c, 0.0, false)
	scatter("island_tree_02", near.slice(0, 130), 1.7, 2.9, 170.0)
	scatter("shrub_03", bush, 2.2, 4.2, 90.0, false)
	# massifs forestiers sur les collines
	for i in 2600:
		var p := Vector2(rng.randf_range(-370, 760), rng.randf_range(-220, 600))
		if clear.call(p, 48.0) and absf(sin(p.x * 0.021) + sin(p.y * 0.017 + 1.0)) < 1.15: far.append(on(p))
	billboards.call(far)
	tufts(grass)
	_signs(t)
	# portique, muret des stands, tribune
	var s := t.pts[2]
	var d := t.dirs[2]
	var o := d.orthogonal()
	var g := Node3D.new()
	g.position = on(s)
	g.rotation.y = d.angle()
	world.add_child(g)
	var dk := Gfx.flat(Color(0.05, 0.055, 0.065), 0.45, 0.4)
	for z: float in [-8.7, 8.7]:
		for q in [[-0.4, -0.4], [0.4, -0.4], [-0.4, 0.4], [0.4, 0.4]]: Kit.add(g, Geo.cyl(0.05, 6.6, 12), steel, Vector3(q[0], 3.3, z + q[1]))
		for k in 7: Kit.add(g, Geo.cyl(0.025, 1.25, 8), steel, Vector3(0, 0.5 + k * 0.95, z - 0.4), Vector3(0, 0, 0.9 if k % 2 else -0.9))
	Kit.add(g, Kit.box(Vector3(0.9, 1.3, 18.2), 0.05), dk, Vector3(0, 6.2, 0))
	for sg: float in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = "MÉCANO   DÉPART"
		l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		l.font_size = 190
		l.pixel_size = 0.0055
		l.modulate = Color(1.0, 0.55, 0.08) * 1.8
		l.position = Vector3(0.47 * sg, 6.2, 0)
		l.rotation.y = PI / 2 * sg
		g.add_child(l)
	for k in 12:
		for r in 2: Kit.add(world, Kit.box(Vector3(0.5, 0.004, 1.0), 0.0005), white if (k + r) % 2 == 0 else dk, on(s + d * (r * 0.5) + o * (k - 5.5), 0.016)).rotation.y = d.angle()
	var con := Gfx.mat("concrete_wall_008", 0.35, Color(0.72, 0.72, 0.72))
	for k in 9: Kit.add(world, Kit.box(Vector3(60.0, 0.42, 0.85), 0.02), con, on(s + d * 40.0 + o * -(22.0 + k * 0.85), 0.21 + k * 0.42), Vector3(0, d.angle(), 0))
	var seats := []
	for k in 9: for x in 96: seats.append(on(s + d * (10.8 + x * 0.61) + o * -(22.05 + k * 0.85), 0.62 + k * 0.42))
	_many(Kit.box(Vector3(0.42, 0.42, 0.40), 0.05), Gfx.flat(Color(0.75, 0.22, 0.02), 0.5), seats, d.angle())
	Kit.add(world, Kit.box(Vector3(62.0, 0.12, 11.0), 0.03), dk, on(s + d * 40.0 + o * -26.5, 7.8), Vector3(0.09, d.angle(), 0))
	for k in 7: Kit.add(world, Geo.cyl(0.12, 7.8, 14), steel, on(s + d * (11.0 + k * 9.6) + o * -30.6, 3.9))
	for i in range(0, n, 14): mast(t.pts[i] + t.dirs[i].orthogonal() * 14.2, (t.dirs[i].orthogonal() * -1.0).angle())

func _many(mesh: Mesh, m: Material, pts: Array, yaw: float, shadow := true) -> void:
	if pts.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for i in pts.size(): mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), pts[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

func strip(billboards: Callable) -> void:
	ground()
	var p := PlaneMesh.new()
	p.size = Vector2(1400, 19.6)
	Kit.add(world, p, road(), Vector3(-560, 0, 0))
	# deux couloirs noircis par la gomme
	var rub := Gfx.mat("asphalt_track", 0.22, Color(0.16, 0.16, 0.17), 1.4)
	for z: float in [-0.75, 0.75, -5.4, -3.9]: Kit.add(world, Kit.box(Vector3(260, 0.004, 0.42), 0.0005), rub, Vector3(-125, 0.004, z))
	var con := Gfx.mat("concrete_wall_008", 0.35, Color(0.80, 0.80, 0.80))
	for z: float in [-10.6, 10.6]:
		Kit.add(world, Kit.box(Vector3(1400, 0.95, 0.35), 0.03), con, Vector3(-560, 0.47, z))
	for i in 16: mast(Vector2(-10.0 + i * 32.0, 11.6), -PI / 2)
	var steel := Gfx.flat(Color(0.52, 0.54, 0.56), 0.42, 0.85)
	var seats := []
	for k in 8:
		Kit.add(world, Kit.box(Vector3(90.0, 0.42, 0.85), 0.02), con, Vector3(-60, 0.21 + k * 0.42, 14.5 + k * 0.85))
		for x in 144: seats.append(Vector3(-104.0 + x * 0.61, 0.62 + k * 0.42, 14.5 + k * 0.85))
	_many(Kit.box(Vector3(0.42, 0.42, 0.40), 0.05), Gfx.flat(Color(0.05, 0.16, 0.42), 0.5), seats, 0.0)
	for k in 8: Kit.add(world, Geo.cyl(0.10, 6.0, 14), steel, Vector3(-104.0 + k * 12.6, 3.0, 21.6))
	Kit.add(world, Kit.box(Vector3(92.0, 0.1, 9.0), 0.03), Gfx.flat(Color(0.05, 0.055, 0.065), 0.45, 0.4), Vector3(-60, 6.1, 18.4), Vector3(-0.08, 0, 0))
	var near := []
	var far := PackedVector3Array()
	var grass := []
	for i in 260:
		var q := Vector3(40.0 - i * 4.2, 0, (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(26.0, 85.0))
		if absf(q.z) < 44.0 and i % 3 == 0: near.append(q - Vector3(0, 0.1, 0))
		else: far.append(q)
	for i in 2600: grass.append(Vector3(30.0 - rng.randf() * 430.0, -0.04, (1.0 if i % 3 else -1.0) * rng.randf_range(11.3, 13.8)))
	scatter("island_tree_02", near, 1.7, 2.9, 170.0)
	billboards.call(far)
	tufts(grass)

## Aire d'essais : grande dalle, murs de choc, poteaux, chicanes, objets à percuter.
func zone(billboards: Callable) -> void:
	ground()
	var p := PlaneMesh.new()
	p.size = Vector2(420, 300)
	Kit.add(world, p, road(), Vector3(-90, 0, 0))
	var white := _paint(Color(0.88, 0.88, 0.86))
	var yel := _paint(Color(0.92, 0.60, 0.03))
	# couloir de crash-test
	for k in 14: Kit.add(world, Kit.box(Vector3(6.0, 0.004, 0.16), 0.0005), yel, Vector3(-k * 10.0 + 4.0, 0.01, 0))
	for z: float in [-3.2, 3.2]: Kit.add(world, Kit.box(Vector3(136.0, 0.004, 0.16), 0.0005), white, Vector3(-60, 0.01, z))
	var con := Gfx.mat("concrete_wall_008", 0.35, Color(0.76, 0.76, 0.75))
	block(Vector2(130, 0), 0.0, Vector2(1.2, 4.5), 2.6, con, 1.4)
	for k in 8: Kit.add(world, Kit.box(Vector3(0.02, 0.5, 0.56), 0.002), yel if k % 2 == 0 else Gfx.flat(Color(0.03, 0.03, 0.03), 0.6), to3(Vector2(128.79, -3.94 + k * 1.125), 1.9))
	# choc décalé, poteaux, murs obliques
	block(Vector2(130, 26), 0.0, Vector2(1.2, 1.6), 2.0, con, 0.8)
	for k in 5: pole(Vector2(128, -22 - k * 9.0))
	block(Vector2(70, 52), 0.6, Vector2(9.0, 0.5), 1.6, con, 1.2)
	block(Vector2(20, 60), -0.4, Vector2(9.0, 0.5), 1.6, con, 1.2)
	for k in 16: barrier(Vector2(-20.0 + k * 1.6, -42.0 + sin(k * 0.45) * 2.0), cos(k * 0.45) * 0.5)
	for k in 12: barrier(Vector2(40.0 + k * 1.6, -62.0), 0.0)
	# slalom, cercle d'adhérence, piles de cartons et fûts
	for k in 16: toy("plot", Vector2(-60.0 + k * 9.0, 22.0), 0.0, Vector3(0.40, 0.72, 0.40), 3.0)
	for k in 28: toy("plot", Vector2(-20, 105) + Vector2.from_angle(TAU * k / 28.0) * 22.0, 0.0, Vector3(0.40, 0.72, 0.40), 3.0)
	for k in 3: Kit.add(world, Geo.torus(22.0 + k * 7.0 - 3.5, 0.08, 96, 4), white, to3(Vector2(-20, 105), -0.07))
	for r in 4: for k in 5 - r: toy("cardboard_box_01", Vector2(60, 10.6 + k * 0.62 + r * 0.31), r * 0.34, Vector3(0.39, 0.33, 0.52), 2.0)
	for r in 3: for k in 4 - r: toy("Barrel_01", Vector2(86, -13.0 + k * 0.72 + r * 0.36), r * 0.89, Vector3(0.58, 0.88, 0.58), 14.0)
	for r in 3: for k in 4: toy("wooden_crate_02", Vector2(30, -20.0 + k * 0.62), r * 0.49, Vector3(0.53, 0.49, 1.17), 9.0, PI / 2)
	if soft: _stunts(con, yel)
	# clôture et éclairage
	for k in 9:
		mast(Vector2(-110 + k * 50.0, 146), -PI / 2)
		mast(Vector2(-110 + k * 50.0, -146), PI / 2)
	var far := PackedVector3Array()
	var near := []
	for k in 320:
		var a := rng.randf() * TAU
		var q := Vector2(90, 0) + Vector2(cos(a) * rng.randf_range(255, 380), sin(a) * rng.randf_range(195, 320))
		if k % 6 == 0: near.append(to3(q, -0.1))
		else: far.append(to3(q))
	scatter("island_tree_02", near, 1.7, 2.9, 260.0)
	billboards.call(far)
	var fl := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	fs.shape = WorldBoundaryShape3D.new()
	fl.add_child(fs)
	world.add_child(fl)
	for b in boxes:
		var sb := StaticBody3D.new()
		var s := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(b.h.x * 2.0, 2.4, b.h.y * 2.0)
		s.shape = bx
		sb.add_child(s)
		sb.position = to3(b.c, 1.2)
		sb.rotation.y = b.a
		world.add_child(sb)
