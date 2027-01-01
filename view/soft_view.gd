class_name SoftView
extends RefCounted
## Affiche une voiture souple : place la caisse, les roues et les ouvrants, et déforme la tôle dès qu'elle a travaillé.
const FINE := [0.17, 0.17, 0.11]
var car: CarView
var world: RefCounted
var id: int
var panels: Array = []     ## {id, k, state, node, home, skins} : portes, capot, coffre
var cracked := false
var _skins: Array = []     ## [instance, [[surface, peau]]]
var _made := false
var _glass: Array = []
var _cut: Array = []       ## [instance, [[surface d'origine, tableaux]]] : tôle de la caisse une fois les ouvrants retirés
var _eng_at := Vector3.ZERO
var _lining: StandardMaterial3D
var _wing_home: Node = null

static func vertices(c: CarView) -> PackedVector3Array:
	var out := PackedVector3Array()
	for m: MeshInstance3D in _meshes(c):
		for s in m.mesh.get_surface_count():
			out.append_array(m.transform * (m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	if out.size() < 9000 and SoftCar.available():
		# modèle peu détaillé : on resserre les points pour que la structure sente toute la tôle
		out.clear()
		var w := SoftCar.new_world()
		for m: MeshInstance3D in _meshes(c):
			for s in m.mesh.get_surface_count(): out.append_array(w.decoupe(_arrays(m, s), 0.12)[0])
	return out

static func hubs(c: CarView) -> Array: return c.wheels.map(func(w): return (w[0] as Node3D).position)

static func _meshes(c: CarView) -> Array: return c.body.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh)

## Sommets, normales, UV et indices d'une surface, dans le repère de la voiture.
static func _arrays(m: MeshInstance3D, s: int) -> Array:
	var a := m.mesh.surface_get_arrays(s)
	var v: PackedVector3Array = m.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var n: PackedVector3Array = Transform3D(m.transform.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	return [v, n, uv, ix]

func _init(c: CarView, w: RefCounted, i: int, detail := true) -> void:
	car = c; world = w; id = i
	# la structure souple tient déjà compte de la hauteur de caisse
	var up := c.body.position.y
	c.body.position.y = 0.0
	c.engine_at.y -= up
	if c.engine: c.engine.position.y -= up
	for m: MeshInstance3D in _meshes(c):
		for s in m.mesh.get_surface_count():
			var g := m.get_surface_override_material(s) as StandardMaterial3D
			if g and is_glass(g) and g.albedo_color.a < 0.95: _glass.append([g, g.albedo_color, g.roughness])
	_lining = StandardMaterial3D.new()
	_lining.albedo_color = Color(0.035, 0.036, 0.04)
	_lining.roughness = 0.85
	_lining.cull_mode = BaseMaterial3D.CULL_DISABLED
	_split()
	# le moteur attend sous le capot : on le découvre quand la tôle s'ouvre
	if detail and Gfx.on and c.engine == null and panels.any(func(p): return p.bay): c.mount(c.get_meta("spec")).hide()
	if c.engine: _eng_at = c.engine.position

func _split() -> void:
	var cid: String = car.get_meta("car_id")
	var lot := []
	var rims := []
	for m: MeshInstance3D in _meshes(car):
		if m == car.hood: continue
		for s in m.mesh.get_surface_count(): lot.append([m, s, _arrays(m, s)])
	var pos: int = CarDB.C[cid].pos
	for pid: String in PanelDB.list(cid, car.hood != null):
		if pid == "capot" and car.hood and not car.hood.visible: continue
		var pl := PanelDB.planes(cid, pid)
		var parts := []          # [matière, tableaux]
		var out: Vector3 = {"capot": Vector3.UP, "coffre": Vector3(0.55, 0.83, 0).normalized()}.get(pid, Vector3(0, 0, 1.0 if pid.ends_with("g") else -1.0))
		if pid == "capot" and car.hood:
			for s in car.hood.mesh.get_surface_count(): parts.append([car.hood.get_surface_override_material(s), _arrays(car.hood, s)])
			pl = PackedFloat32Array()
		else:
			for l in lot:
				var r: Array = world.tranche(l[2], pl)
				if (r[0][3] as PackedInt32Array).is_empty(): continue
				parts.append([(l[0] as MeshInstance3D).get_surface_override_material(l[1]), r[0]])
				l[2] = r[1]
				if is_glass((l[0] as MeshInstance3D).get_surface_override_material(l[1])): continue
				var rim: Array = world.rebord(r[0], pl, -out * 0.035, false)
				if not (rim[3] as PackedInt32Array).is_empty(): rims.append([l[0], -1, rim])
		if parts.is_empty(): continue
		var pts := PackedVector3Array()
		for q in parts: pts.append_array(q[1][0])
		var bx := AABB(pts[0], Vector3.ZERO)
		for v in pts: bx = bx.expand(v)
		var inner := []
		for q in parts:
			var g := q[0] as StandardMaterial3D
			if g and is_glass(g): continue
			var r: Array = world.rebord(q[1], pl, -out * 0.03, true)
			if not (r[3] as PackedInt32Array).is_empty(): inner.append([_lining, r])
		parts.append_array(inner)
		var node := MeshInstance3D.new()
		node.name = "Ouvrant_" + pid
		node.hide()
		car.body.add_child(node)
		var bay: bool = pid == "capot" and pos == 0 or pid == "coffre" and pos > 0
		panels.append({"id": pid, "k": world.ouvrant(id, _spec(pid, bx, pts, out)), "state": 0, "node": node, "parts": parts, "skins": [], "bay": bay, "last": 0})
	_cut = lot + rims

static func _spec(pid: String, bx: AABB, pts: PackedVector3Array, out: Vector3) -> Dictionary:
	# points de contact : les plus éloignés dans quatorze directions
	var dirs := []
	for x: float in [-1.0, 0.0, 1.0]: for y: float in [-1.0, 0.0, 1.0]: for z: float in [-1.0, 0.0, 1.0]:
		if absf(x) + absf(y) + absf(z) != 2.0: dirs.append(Vector3(x, y, z))
	var far := PackedVector3Array()
	var c := bx.get_center()
	var sc := Vector3(1.0 / maxf(bx.size.x, 0.05), 1.0 / maxf(bx.size.y, 0.05), 1.0 / maxf(bx.size.z, 0.05))
	for d: Vector3 in dirs:
		if d == Vector3.ZERO: continue
		var best := pts[0]
		var k := -INF
		for i in range(0, pts.size(), maxi(1, pts.size() / 1500)):
			var e := ((pts[i] - c) * sc).dot(d)
			if e > k: k = e; best = pts[i]
		far.append(best)
	var a := bx.position
	var e := bx.end
	var o := {"points": far, "normale": out}
	match pid:
		"capot":
			o.merge({"charniere_a": Vector3(e.x, e.y - 0.02, -bx.size.z * 0.38), "charniere_b": Vector3(e.x, e.y - 0.02, bx.size.z * 0.38), "serrure": Vector3(a.x + 0.05, a.y + 0.04, 0),
				"masse": clampf(bx.size.x * bx.size.z * 11.0, 8.0, 24.0), "surface": bx.size.x * bx.size.z, "ouverture": 1.15, "tenue_serrure": 19000.0, "tenue_charniere": 17000.0, "jeu": 0.10})
		"coffre":
			o.merge({"charniere_a": Vector3(a.x + 0.02, e.y - 0.03, -bx.size.z * 0.36), "charniere_b": Vector3(a.x + 0.02, e.y - 0.03, bx.size.z * 0.36), "serrure": Vector3(e.x - 0.04, a.y + 0.04, 0),
				"masse": clampf(maxf(bx.size.x, bx.size.y) * bx.size.z * 16.0, 9.0, 26.0), "surface": bx.size.x * bx.size.z, "ouverture": 1.25, "tenue_serrure": 19000.0, "tenue_charniere": 13000.0, "jeu": 0.085})
		_:
			var z := (e.z if out.z > 0.0 else a.z) - out.z * 0.05
			o.merge({"charniere_a": Vector3(a.x + 0.03, a.y + bx.size.y * 0.18, z), "charniere_b": Vector3(a.x + 0.03, a.y + bx.size.y * 0.52, z), "serrure": Vector3(e.x - 0.05, a.y + bx.size.y * 0.42, z),
				"masse": clampf(bx.size.x * bx.size.y * 24.0, 14.0, 34.0), "surface": bx.size.x * bx.size.y, "ouverture": 1.15, "tenue_serrure": 34000.0, "tenue_charniere": 13000.0, "jeu": 0.075})
	return o

func _skin(mesh: ArrayMesh, t: Array) -> int:
	var r: Array = world.decoupe(t, FINE[clampi(Gfx.level, 0, 2)])
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	o[Mesh.ARRAY_VERTEX] = r[0]
	o[Mesh.ARRAY_NORMAL] = r[1]
	var tg := PackedFloat32Array()
	tg.resize((r[0] as PackedVector3Array).size() * 4)
	for k in range(0, tg.size(), 4): tg[k] = 1.0; tg[k + 3] = 1.0
	o[Mesh.ARRAY_TANGENT] = tg
	if (r[2] as PackedVector2Array).size() == (r[0] as PackedVector3Array).size(): o[Mesh.ARRAY_TEX_UV] = r[2]
	o[Mesh.ARRAY_INDEX] = r[3]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	return world.peau(id, r[0], r[1])

## Au premier choc, le modèle d'origine laisse place à une tôle redécoupée, dont les sommets suivent la structure.
func _make() -> void:
	_made = true
	var box := AABB(Vector3(-4, -1, -2.5), Vector3(8, 4, 5))
	for m: MeshInstance3D in _meshes(car):
		if m == car.hood and panels.any(func(p): return p.id == "capot"): m.hide(); continue
		var mesh := ArrayMesh.new()
		var parts := []
		var mats := []
		for l in _cut:
			if l[0] != m or (l[2][3] as PackedInt32Array).is_empty(): continue
			mats.append(_two_sided(m.get_surface_override_material(l[1])) if l[1] >= 0 else _lining)
			parts.append([mesh.get_surface_count(), _skin(mesh, l[2])])
		if m == car.hood:
			for s in m.mesh.get_surface_count():
				mats.append(m.get_surface_override_material(s))
				parts.append([s, _skin(mesh, _arrays(m, s))])
		m.transform = Transform3D()
		m.mesh = mesh
		m.custom_aabb = box
		for s in mats.size(): m.set_surface_override_material(s, mats[s])
		_skins.append([m, parts])
	for p in panels:
		var mesh := ArrayMesh.new()
		var n: MeshInstance3D = p.node
		for q in p.parts: p.skins.append([mesh.get_surface_count(), _skin(mesh, q[1])])
		n.mesh = mesh
		n.custom_aabb = AABB(Vector3(-4, -2, -3), Vector3(8, 6, 6))
		for s in p.parts.size(): n.set_surface_override_material(s, _two_sided(p.parts[s][0]))
		n.material_overlay = (_skins[0][0] as MeshInstance3D).material_overlay
		n.show()
		p.parts = []
	_cut = []

## Vitre ou découpe : ni doublure ni épaisseur de tôle, sinon la fenêtre se bouche.
static func is_glass(m: Material) -> bool: return m is BaseMaterial3D and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED

static func _two_sided(m: Material) -> Material:
	if m is StandardMaterial3D and not is_glass(m): m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _upload(m: MeshInstance3D, parts: Array) -> void:
	for p in parts: (m.mesh as ArrayMesh).surface_update_vertex_region(p[0], 0, world.peau_octets(id, p[1]))

func update() -> void:
	var f: Transform3D = world.repere(id)
	car.global_transform = f
	car.body.rotation = Vector3.ZERO
	for i in 4:
		(car.wheels[i][0] as Node3D).global_transform = world.roue_place(id, i)
		(car.wheels[i][1] as Node3D).rotation = Vector3.ZERO
		var w: Node3D = car.wheels[i][0]
		var t := w.global_transform
		var cb: float = (car.camber[0 if i < 2 else 1] as float) * signf(f.basis.z.dot(t.origin - f.origin))
		if cb != 0.0:
			t.basis = Basis(f.basis.x.normalized(), cb) * t.basis
			w.global_transform = t
		if car.calipers[i]:
			# l'axe de la roue sans sa rotation : l'étrier reste à sa place autour du disque
			var z := t.basis.z.normalized()
			var x := f.basis.y.cross(z).normalized()
			(car.calipers[i] as Node3D).global_basis = Basis(x, z.cross(x), z)
	var moved: bool = world.sale(id)
	if moved:
		if not _made: _make()
		for k in _skins: _upload(k[0], k[1])
	if not _made: return
	for p in panels:
		var e: Array = world.ouvrant_etat(id, p.k)
		var n: MeshInstance3D = p.node
		# une fois ouverte, la tôle garde la forme qu'elle avait à cet instant
		if e[0] == 0 or p.last == 0:
			if moved: _upload(n, p.skins)
		if e[0] != p.last:
			p.last = e[0]
			if p.bay and car.engine: car.engine.show()
			if p.id == "coffre" and car.wing: car.wing.reparent(n if e[0] > 0 else car.body, false)
		if e[0] > 0: n.global_transform = e[1]
		else: n.transform = Transform3D()
	if car.engine and moved: car.engine.position = _eng_at + (world.deplacement(id, _eng_at) as Vector3)

func crack() -> void:
	if cracked: return
	cracked = true
	for g in _glass:
		g[0].albedo_color = Color(0.78, 0.84, 0.86, 0.60)
		g[0].roughness = 0.7

func mend() -> void:
	cracked = false
	for g in _glass: g[0].albedo_color = g[1]; g[0].roughness = g[2]
	if car.engine and panels.any(func(p): return p.bay and p.last > 0): car.engine.hide()
