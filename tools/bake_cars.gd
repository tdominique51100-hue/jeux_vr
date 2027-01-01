extends SceneTree
## Prépare les voitures libres (Objaverse, CC-BY) pour le jeu : échelle réelle, avant vers -X,
## roues séparées et redressées, maillages fusionnés par matière, textures réduites.
## godot --headless --path . -s tools/bake_cars.gd -- <dossier des .glb source> [voiture...]
# voiture : [fichier source, rotation Y en degrés, longueur réelle en m, maillages de roues à désigner]
const SRC := {
	"cita": ["122a22d2", 0, 3.77, []], "deuche": ["d55aefff", -90, 3.87, []], "compacte": ["2e14302c", 0, 4.05, []],
	"drift": ["59a0eaaa", 0, 4.20, []], "roadster": ["d51fcd44", -90, 3.95, []], "berline": ["1baa016f", -90, 4.72, ["object_27", "object_28"]],
	"muscle": ["955edc73", -90, 4.80, []], "gt": ["8810e677", -90, 4.55, []], "rallye": ["97b15b06", 0, 3.90, []],
	"break": ["aa0becb6", 0, 4.75, []], "arriere": ["de1ffd34", -90, 4.29, []], "supercar": ["3ab97705", 0, 4.45, []],
	"pickup": ["67beae18", 0, 5.20, []], "electrique": ["7fd6e157", 0, 4.65, []],
	"p208": ["3d4a1578", -90, 4.055, ["circle_000__0"], {"only": ["circle_000__0", "cube_003__0", "cube_004__0", "plane_000__0", "sphere_001__0"], "hue": 0.135}],
	"c4": ["1d14eaf9", 180, 4.26, [], {"red": ["Material_639262"]}], "c1": ["334053c2", 0, 3.435, [], {"lod": 0.3}]}
# "only" : maillages à garder ; "lod" : part de triangles gardée ; "red" : matières à passer en rouge de feu ; "hue" : teinte de la peinture cuite dans la texture, à rendre repeignable

const BIG := ["body_peinture", "Scene_-_Root"]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for id in SRC:
		if a.size() == 1 or id in a.slice(1): bake(a[0], id)
	quit()

func bake(dir: String, id: String) -> void:
	var c: Array = SRC[id]
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file("%s/%s.glb" % [dir, c[0]], st) != OK:
		printerr(id, " : source illisible"); return
	var root := doc.generate_scene(st)
	var rot := Transform3D(Basis(Vector3.UP, deg_to_rad(c[1])))
	var opt: Dictionary = c[4] if c.size() > 4 else {}
	_lod = opt.get("lod", 1.0)
	_red = opt.get("red", [])
	var items := []      # {name, mat, arrays, box}
	var stack := [[root, rot]]
	while not stack.is_empty():
		var x: Array = stack.pop_back()
		var t: Transform3D = x[1]
		if x[0] is Node3D: t = t * (x[0] as Node3D).transform
		var mesh: Mesh = null
		if x[0] is MeshInstance3D: mesh = x[0].mesh
		elif x[0] is ImporterMeshInstance3D: mesh = x[0].mesh.get_mesh()
		if mesh and opt.has("only") and not str(x[0].name).to_lower() in opt.only: mesh = null
		if mesh and not "shadow" in str(x[0].name).to_lower():
			for s in mesh.get_surface_count():
				if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: continue
				var ar := mesh.surface_get_arrays(s)
				var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
				if v.is_empty(): continue
				var m: Material = mesh.surface_get_material(s)
				var soup := []
				var nn = ar[Mesh.ARRAY_NORMAL]
				var uv = ar[Mesh.ARRAY_TEX_UV]
				var ix = ar[Mesh.ARRAY_INDEX]
				var order: PackedInt32Array = ix if ix != null else PackedInt32Array(range(v.size()))
				var nb := t.basis.inverse().transposed()
				var flip := t.basis.determinant() < 0.0
				var P := PackedVector3Array(); var N := PackedVector3Array(); var U := PackedVector2Array()
				for i in range(0, order.size() - 2, 3):
					for k in ([0, 2, 1] if flip else [0, 1, 2]):
						var j := order[i + k]
						P.append(t * v[j])
						N.append((nb * nn[j]).normalized() if nn != null else Vector3.UP)
						U.append(uv[j] if uv != null else Vector2.ZERO)
				items.append({"name": str(x[0].name).to_lower(), "mat": m, "P": P, "N": N, "U": U, "box": box_of(P)})
		for ch in x[0].get_children(): stack.append([ch, t])
	if items.is_empty(): printerr(id, " : vide"); return
	var bx: AABB = items[0].box
	for it in items: bx = bx.merge(it.box)
	var k: float = c[2] / bx.size.x
	var off := Vector3(bx.get_center().x, bx.position.y, bx.get_center().z)
	for it in items:
		for i in it.P.size(): it.P[i] = (it.P[i] - off) * k
		it.box = box_of(it.P)
	if opt.has("hue"): items = repaint(items, opt.hue)
	# tri : roues, capot, caisse
	var wheels := [[], [], [], []]
	var body := []
	var hood := []
	for it in items:
		var b: AABB = it.box
		var nm: String = it.name + " " + str(it.mat.resource_name if it.mat else "").to_lower()
		var hint := false
		for w in ["wheel", "tire", "tier", "rim_", "_rim", "brake"]: hint = hint or w in nm
		if "steering" in nm or "window" in nm or "trim" in nm: hint = false
		hint = hint or it.name in c[3]
		var round_ := b.size.y > 0.12 and b.size.y < 0.86 and absf(b.size.x - b.size.y) < 0.35 * b.size.y and b.size.z < 0.62 \
			and b.get_center().y < 0.46 and absf(b.get_center().z) > 0.40 and absf(b.get_center().x) > 0.85 and b.end.y < 0.88
		if round_ and (hint or b.size.y > 0.26): wheels[quad(b.get_center())].append(it)
		elif hint and b.size.x > 1.5 and b.end.y < 0.95:
			for q in 4:
				var o := {"mat": it.mat, "P": PackedVector3Array(), "N": PackedVector3Array(), "U": PackedVector2Array()}
				for i in range(0, it.P.size(), 3):
					if quad((it.P[i] + it.P[i + 1] + it.P[i + 2]) / 3.0) == q:
						for j in 3: o.P.append(it.P[i + j]); o.N.append(it.N[i + j]); o.U.append(it.U[i + j])
				if not o.P.is_empty(): wheels[q].append(o)
		elif "hood" in nm or "bonnet" in nm: hood.append(it)
		else: body.append(it)
	var ctr := []
	var rad := 0.0
	for q in 4:
		if wheels[q].is_empty():
			printerr(id, " : roue introuvable ", q)
			for it in items: print("   ", it.name, " ", it.mat.resource_name if it.mat else "", " ", it.box)
			return
		var b := box_of(wheels[q][0].P)
		for it in wheels[q]: b = b.merge(box_of(it.P))
		ctr.append(b.get_center())
		rad = maxf(rad, b.size.y * 0.5)
	var mid: float = (ctr[0].x + ctr[1].x + ctr[2].x + ctr[3].x) / 4.0
	var out := Node3D.new()
	out.name = id
	var tris := 0
	var place := Vector3(mid, 0, 0)
	for g in [["Caisse", body], ["Capot", hood]]:
		if g[1].is_empty(): continue
		var mi := MeshInstance3D.new()
		mi.name = g[0]
		mi.mesh = merge(g[1], place, 0.0)
		out.add_child(mi); mi.owner = out
		for it in g[1]: tris += it.P.size() / 3
	for q in 4:
		# redresse les roues modélisées braquées : l'épaisseur vue de face doit être minimale
		var best := INF
		var yaw := 0.0
		for d in range(-45, 46):
			var cs := cos(deg_to_rad(d)); var sn := sin(deg_to_rad(d))
			var lo := INF; var hi := -INF
			for it in wheels[q]:
				for i in range(0, it.P.size(), 7):
					var z: float = -sn * (it.P[i].x - ctr[q].x) + cs * (it.P[i].z - ctr[q].z)
					lo = minf(lo, z); hi = maxf(hi, z)
			if hi - lo < best - 0.0005: best = hi - lo; yaw = deg_to_rad(d)
		var mi := MeshInstance3D.new()
		mi.name = ["AvG", "AvD", "ArG", "ArD"][q]
		mi.mesh = merge(wheels[q], ctr[q], yaw)
		mi.position = Vector3(ctr[q].x - mid, ctr[q].y, ctr[q].z)
		out.add_child(mi); mi.owner = out
		for it in wheels[q]: tris += it.P.size() / 3
	var od := GLTFDocument.new()
	od.image_format = "Lossy WebP"
	od.lossy_quality = 0.88
	var os := GLTFState.new()
	od.append_from_scene(out, os)
	var e := od.write_to_filesystem(os, "res://assets/cars/%s.glb" % id)
	print("%s ok=%d triangles=%d rayon=%.3f empattement=%.2f voie=%.2f capot=%s h=%.2f" % [id, e, tris, rad, (ctr[2].x - ctr[0].x), absf(ctr[0].z - ctr[1].z), not hood.is_empty(), bx.size.y * k])

## Sépare les triangles peints d'une texture unique : la peinture devient une matière « body » en niveaux de gris, teintée dans le jeu.
func repaint(items: Array, hue: float) -> Array:
	var out := []
	for it in items:
		var im: Image = it.mat.albedo_texture.get_image()
		if im.is_compressed(): im.decompress()
		var w := im.get_width(); var h := im.get_height()
		var painted := func(u: Vector2) -> bool:
			var c := im.get_pixel(posmod(int(u.x * w), w), posmod(int(u.y * h), h))
			return absf(c.h - hue) < 0.05 and c.s > 0.35 and c.v > 0.25
		if not has_meta("grey"):
			var g := im.duplicate() as Image
			g.convert(Image.FORMAT_RGB8)
			for y in h:
				for x in w:
					var c := im.get_pixel(x, y)
					if absf(c.h - hue) < 0.06 and c.s > 0.22: g.set_pixel(x, y, Color.WHITE * clampf(c.v * 1.08, 0.0, 1.0))
			var gm: StandardMaterial3D = it.mat.duplicate()
			gm.resource_name = "body_peinture"
			gm.albedo_texture = ImageTexture.create_from_image(g)
			set_meta("grey", gm)
		var a := {"name": it.name, "mat": get_meta("grey"), "P": PackedVector3Array(), "N": PackedVector3Array(), "U": PackedVector2Array()}
		var b := {"name": it.name, "mat": it.mat, "P": PackedVector3Array(), "N": PackedVector3Array(), "U": PackedVector2Array()}
		for i in range(0, it.P.size(), 3):
			var n := 0
			var m: Vector2 = (it.U[i] + it.U[i + 1] + it.U[i + 2]) / 3.0
			for q in [m, m.lerp(it.U[i], 0.6), m.lerp(it.U[i + 1], 0.6), m.lerp(it.U[i + 2], 0.6)]: n += int(painted.call(q))
			var d: Dictionary = a if n >= 1 else b
			for j in 3: d.P.append(it.P[i + j]); d.N.append(it.N[i + j]); d.U.append(it.U[i + j])
		for d in [a, b]:
			if not d.P.is_empty(): d["box"] = box_of(d.P); out.append(d)
	return out

func quad(p: Vector3) -> int: return (0 if p.x < 0.0 else 2) + (0 if p.z > 0.0 else 1)

func box_of(p: PackedVector3Array) -> AABB:
	var b := AABB(p[0], Vector3.ZERO)
	for x in p: b = b.expand(x)
	return b

var _imgs := {}
func shrink(t: Texture2D, lim: int) -> Texture2D:
	if t == null: return null
	if _imgs.has(t): return _imgs[t]
	var im := t.get_image()
	if im.is_compressed(): im.decompress()
	var k := float(lim) / maxi(im.get_width(), im.get_height())
	if k < 1.0: im.resize(maxi(int(im.get_width() * k), 4), maxi(int(im.get_height() * k), 4), Image.INTERPOLATE_LANCZOS)
	_imgs[t] = ImageTexture.create_from_image(im)
	return _imgs[t]

var _lod := 1.0
var _red := []
var _mats := {}
func mat_of(m: Material) -> Material:
	if not m is BaseMaterial3D: return StandardMaterial3D.new()
	if _mats.has(m): return _mats[m]
	var d: StandardMaterial3D = m.duplicate()
	d.resource_name = m.resource_name
	if m.resource_name in _red: d.resource_name = "tail_red"; d.albedo_color = Color(0.42, 0.01, 0.015); d.roughness = 0.12
	d.albedo_texture = shrink(d.albedo_texture, 2048 if d.albedo_texture and d.resource_name in BIG else 1024)
	for p in ["normal_texture", "metallic_texture", "roughness_texture", "ao_texture", "emission_texture"]: d.set(p, shrink(d.get(p), 512))
	_mats[m] = d
	return d

func merge(list: Array, origin: Vector3, yaw: float) -> ArrayMesh:
	var by := {}
	for it in list:
		if not by.has(it.mat): by[it.mat] = []
		by[it.mat].append(it)
	var am := ArrayMesh.new()
	var rb := Basis(Vector3.UP, yaw)
	for m in by:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in by[m]:
			for i in it.P.size():
				s.set_normal(rb * it.N[i]); s.set_uv(it.U[i]); s.add_vertex(rb * (it.P[i] - origin))
		s.index()
		var mm := mat_of(m)
		if mm.normal_enabled: s.generate_tangents()
		s.set_material(mm)
		if _lod < 1.0:
			# allège les modèles trop denses en gardant la silhouette
			var im := ImporterMesh.new()
			var ar := s.commit_to_arrays()
			var full: int = ar[Mesh.ARRAY_INDEX].size()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar)
			im.generate_lods(50.0, 30.0, [])
			for l in im.get_surface_lod_count(0):
				var ix := im.get_surface_lod_indices(0, l)
				if ix.size() >= full * _lod: ar[Mesh.ARRAY_INDEX] = ix
			s.clear()
			s.create_from_arrays(ar)
			s.optimize_indices_for_cache()
			s.set_material(mm)
			var tmp := s.commit()
			ar = tmp.surface_get_arrays(0)
			var used := {}
			var P := PackedVector3Array(); var N := PackedVector3Array(); var U := PackedVector2Array(); var I := PackedInt32Array()
			for i in ar[Mesh.ARRAY_INDEX]:
				if not used.has(i):
					used[i] = P.size(); P.append(ar[Mesh.ARRAY_VERTEX][i]); N.append(ar[Mesh.ARRAY_NORMAL][i]); U.append(ar[Mesh.ARRAY_TEX_UV][i])
				I.append(used[i])
			var o := []
			o.resize(Mesh.ARRAY_MAX)
			o[Mesh.ARRAY_VERTEX] = P; o[Mesh.ARRAY_NORMAL] = N; o[Mesh.ARRAY_TEX_UV] = U; o[Mesh.ARRAY_INDEX] = I
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o)
			am.surface_set_material(am.get_surface_count() - 1, mm)
			continue
		s.commit(am)
	return am
