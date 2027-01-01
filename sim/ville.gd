class_name Ville
extends RefCounted
## Reims d'après OpenStreetMap : rues, bâtiments par tuiles de 200 m, relief, itinéraires. Fabriquée par tools/reims.py.
## Repère du fichier : x vers l'est, z vers le sud. Repère de jeu : position = (-x, z).
const FILE := "res://assets/reims/ville.bin"
const FILE2 := "res://assets/reims/ville2.bin"      ## seconde moitié des tuiles
enum { AS, SW, GR, PL, GV, BA, PK, WA, UR, FA, WH, ST, KE, SP, BT }
static var _one: Ville
var head := {}
var data := PackedByteArray()
var data2 := PackedByteArray()
var at := 0
var nodes := PackedVector2Array()
var e_i := PackedInt32Array()       ## par arête : début, fin, sens unique, vitesse, classe, largeur en cm, nom
var start := PackedInt32Array()
var pts := PackedVector2Array()
var high := PackedFloat32Array()     ## altitude du tablier en chaque point de tracé ; -999 au sol
var lights := PackedVector4Array()   ## x, z, sens de marche, arête
var light_at := PackedVector2Array() ## décalage de cycle, orientation de référence du carrefour
var cell_d := PackedInt32Array()
var cell := PackedInt32Array()
var out_ := []                       ## noeud -> [[arête, sens]]
var len_ := PackedFloat32Array()
var _star: AStar2D
var on_edge := {}                    ## arête -> [feux]

static func ready_() -> bool: return FileAccess.file_exists(FILE)
static func get_() -> Ville:
	if _one == null: _one = Ville.new()
	return _one
## Libère la mémoire en quittant la ville.
static func drop() -> void: _one = null

func _init() -> void:
	data = FileAccess.get_file_as_bytes(FILE)
	var n := data.decode_s32(4)
	head = JSON.parse_string(data.slice(8, 8 + n).get_string_from_utf8())
	at = 8 + n
	if head.has("cut"): data2 = FileAccess.get_file_as_bytes(FILE2)
	nodes = blob("noeuds").to_vector2_array()
	e_i = blob("aretes").to_int32_array()
	start = blob("debut").to_int32_array()
	pts = blob("traces").to_vector2_array()
	high = blob("hauts").to_float32_array()
	lights = blob("feux").to_vector4_array()
	cell_d = blob("case_d").to_int32_array()
	cell = blob("case").to_int32_array()
	for i in nodes.size(): out_.append([])
	len_.resize(edges())
	for e in edges():
		out_[e_i[e * 7]].append([e, 1])
		if e_i[e * 7 + 2] == 0: out_[e_i[e * 7 + 1]].append([e, -1])
		var l := 0.0
		for k in range(start[e] + 1, start[e + 1]): l += pts[k].distance_to(pts[k - 1])
		len_[e] = l
	# un carrefour : tous ses feux partagent le même cycle
	for i in lights.size():
		var a := lights[i]
		var ref := Vector2(fmod(absf(a.x * 0.37 + a.y * 0.11), 50.0), a.z)
		for j in i:
			if Vector2(a.x - lights[j].x, a.y - lights[j].y).length() < 45.0: ref = light_at[j]; break
		light_at.append(ref)
		var e := int(a.w)
		if not on_edge.has(e): on_edge[e] = []
		on_edge[e].append(i)

func blob(k: String) -> PackedByteArray:
	if not head.idx.has(k): return PackedByteArray()
	var q: Array = head.idx[k]
	if head.has("cut") and q[0] >= head.cut:
		var o := int(q[0]) - int(head.cut)
		return data2.slice(o, o + int(q[1])).decompress(int(q[2]), FileAccess.COMPRESSION_ZSTD)
	return data.slice(at + int(q[0]), at + int(q[0]) + int(q[1])).decompress(int(q[2]), FileAccess.COMPRESSION_ZSTD)

func edges() -> int: return e_i.size() / 7
func speed(e: int) -> int: return e_i[e * 7 + 3]
func kind(e: int) -> String: return head.classes[e_i[e * 7 + 4]]
func width(e: int) -> float: return e_i[e * 7 + 5] * 0.01
func name_(e: int) -> String: return head.names[e_i[e * 7 + 6]]
func one_way(e: int) -> bool: return e_i[e * 7 + 2] == 1
static func plan(p: Vector2) -> Vector2: return Vector2(-p.x, p.y)

## Table écrite par l'outil : enseignes et plaques rangées par tuile, arrêts de tramway.
func table(k: String) -> Variant: return JSON.parse_string(blob(k).get_string_from_utf8())

func relief() -> void:
	Relief.use(blob("relief").to_float32_array(), int(head.rx), head.rx0, head.rs)
	Relief.ponts(blob("ponts").to_float32_array())

## Végétation au sol (un octet par carré de 4 m), lue sur la photo aérienne infrarouge de l'IGN.
func green() -> ImageTexture:
	var b := blob("vert")
	var n := int(sqrt(float(b.size())))
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_L8, b))

## Couleur d'un feu : 0 vert, 1 orange, 2 rouge.
func light(i: int, t: float) -> int:
	var c := light_at[i]
	var second := absf(cos(lights[i].z - c.y)) < 0.707
	var u := fposmod(t + c.x - (25.0 if second else 0.0), 50.0)
	return 0 if u < 20.0 else (1 if u < 23.0 else 2)

func around(q: Vector2) -> PackedInt32Array:
	var n := int(head.t * head.nx / head.cs)
	var i := int((q.x - head.x0) / head.cs)
	var j := int((q.y - head.z0) / head.cs)
	if i < 0 or j < 0 or i >= n or j >= n: return PackedInt32Array()
	return cell.slice(cell_d[j * n + i], cell_d[j * n + i + 1])

## Rue la plus proche d'un point du plan : {e, d, s, dir, p} ou {}.
func nearest(q: Vector2, ok := Callable(), reach := 60.0) -> Dictionary:
	var best := {}
	var bd := reach
	var seen := {}
	for dx in ([0] if reach <= 12.0 else [0, -1, 1]):
		for dz in ([0] if reach <= 12.0 else [0, -1, 1]):
			for e in around(q + Vector2(dx, dz) * float(head.cs)):
				if seen.has(e): continue
				seen[e] = true
				if ok.is_valid() and not ok.call(e): continue
				var s := 0.0
				for k in range(start[e] + 1, start[e + 1]):
					var a := pts[k - 1]
					var b := pts[k]
					var c := Geometry2D.get_closest_point_to_segment(q, a, b)
					var d := c.distance_to(q)
					if d < bd: bd = d; best = {"e": e, "d": d, "s": s + a.distance_to(c), "dir": (b - a).normalized(), "p": c}
					s += a.distance_to(b)
	return best

func drivable(e: int) -> bool: return not kind(e) in ["service", "track", "pedestrian"]

## Point et direction à la distance s d'une arête parcourue dans le sens dir.
func along(e: int, s: float, dir := 1) -> Array:
	if dir < 0: s = len_[e] - s
	s = clampf(s, 0.0, len_[e])
	for k in range(start[e] + 1, start[e + 1]):
		var l := pts[k].distance_to(pts[k - 1])
		if s <= l or k == start[e + 1] - 1: return [pts[k - 1].lerp(pts[k], clampf(s / maxf(l, 0.001), 0.0, 1.0)), (pts[k] - pts[k - 1]).normalized() * dir]
		s -= l
	return [pts[start[e]], Vector2.RIGHT]

## Repère d'altitude d'une arête pour Relief.h : celle du tablier sur un pont, -Relief.HAUT au sol.
func level(e: int, s: float, dir := 1) -> float:
	if dir < 0: s = len_[e] - s
	s = clampf(s, 0.0, len_[e])
	for k in range(start[e] + 1, start[e + 1]):
		var l := pts[k].distance_to(pts[k - 1])
		if s <= l or k == start[e + 1] - 1:
			if high[k] < -900.0 or high[k - 1] < -900.0: return -Relief.HAUT
			return lerpf(high[k - 1], high[k], clampf(s / maxf(l, 0.001), 0.0, 1.0))
		s -= l
	return -Relief.HAUT

func _graph() -> AStar2D:
	if _star: return _star
	_star = AStar2D.new()
	_star.reserve_space(nodes.size())
	var w := PackedFloat32Array(); w.resize(nodes.size()); w.fill(4.0)
	for e in edges():
		var k: float = {"motorway": 1.0, "trunk": 1.0, "primary": 1.1, "secondary": 1.15, "tertiary": 1.3, "unclassified": 1.5, "residential": 1.7}.get(kind(e), 4.0)
		for n in [e_i[e * 7], e_i[e * 7 + 1]]: w[n] = minf(w[n], k)
	for i in nodes.size(): _star.add_point(i, nodes[i], w[i])
	for e in edges():
		if kind(e) in ["pedestrian", "track"] or e_i[e * 7] == e_i[e * 7 + 1]: continue
		_star.connect_points(e_i[e * 7], e_i[e * 7 + 1], e_i[e * 7 + 2] == 0)
	return _star

## Itinéraire : {line, turns: [[distance, texte]], length} ; vide si inaccessible.
func route(a: Vector2, b: Vector2, heading := Vector2.ZERO) -> Dictionary:
	var g := _graph()
	var car := func(e: int) -> bool: return not kind(e) in ["pedestrian", "track"]
	var na := nearest(a, car, 150.0)
	var nb := nearest(b, drivable, 180.0)
	if na.is_empty() or nb.is_empty(): return {}
	var from: int = e_i[na.e * 7 + 1]
	if not one_way(na.e) and heading.dot(na.dir) < 0.0: from = e_i[na.e * 7]
	var best := PackedInt64Array()
	for to in [e_i[nb.e * 7], e_i[nb.e * 7 + 1]]:
		var p := g.get_id_path(from, to)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()): best = p
	if best.is_empty(): return {}
	var line := PackedVector2Array([na.p])
	var turns := []
	var run := (na.p as Vector2).distance_to(nodes[from])
	var last: Vector2 = (nodes[from] - na.p).normalized()
	var road := name_(na.e)
	line.append(nodes[from])
	for i in range(1, best.size()):
		var e := -1
		var dir := 1
		for q in out_[best[i - 1]]:
			if e_i[q[0] * 7 + (1 if q[1] > 0 else 0)] == best[i] and (e < 0 or len_[q[0]] < len_[e]): e = q[0]; dir = q[1]
		if e < 0: continue
		var first: Vector2 = along(e, 1.0, dir)[1]
		var ang := last.angle_to(first)
		var nm := name_(e)
		if absf(ang) > 0.6 and out_[best[i - 1]].size() > 1 or nm != road and nm != "" and absf(ang) > 0.35:
			turns.append([run, ("À droite" if ang > 0.0 else "À gauche") if absf(ang) < 2.6 else "Demi-tour", nm])
		if nm != "": road = nm
		var ks := range(start[e], start[e + 1])
		if dir < 0: ks.reverse()
		for k in ks:
			if line[line.size() - 1].distance_squared_to(pts[k]) > 0.04: line.append(pts[k])
		run += len_[e]
		last = along(e, len_[e] - 1.0, dir)[1]
	return {"line": line, "turns": turns, "length": run}

## Tuile prête à afficher ; appelable depuis un autre fil.
func tile(k: Vector2i) -> Dictionary:
	var b := blob("%d_%d" % [k.x, k.y])
	if b.is_empty(): return {}
	var h := b.slice(0, 36).to_int32_array()
	var o := 36
	var cut := [h[0] * 12, h[0] * 8, h[1] * 4, h[2] * 12, h[2] * 8, h[2] * 8, h[2] * 4, h[3] * 4, h[4] * 16, h[5] * 16, 160000, h[6] * 12, h[6] * 8, h[6] * 8, h[7] * 4, h[8] * 20]
	var r := []
	for n: int in cut:
		r.append(b.slice(o, o + n))
		o += n
	var out := {"k": k, "o": Vector3(head.x0 + (k.x + 0.5) * head.t, 0, head.z0 + (k.y + 0.5) * head.t), "walls": r[8].to_vector4_array(), "objs": r[9].to_vector4_array(), "ground": r[10]}
	# objets posés sur un pont (genre + 100), garde-corps des tabliers : altitude notée à part
	var ob: PackedVector4Array = out.objs
	var oy := PackedFloat32Array(); oy.resize(ob.size())
	for i in ob.size():
		var up := ob[i].x >= 100.0
		if up: ob[i].x -= 100.0
		oy[i] = Relief.h(Vector2(-ob[i].y, ob[i].z), Relief.HAUT if up else -Relief.HAUT)
	out.objs = ob; out.oy = oy
	var wy := PackedFloat32Array(); wy.resize(out.walls.size()); wy.fill(-999.0)
	var wd: PackedFloat32Array = r[15].to_float32_array()
	for i in range(0, wd.size(), 5): out.walls.append(Vector4(wd[i], wd[i + 1], wd[i + 2], wd[i + 3])); wy.append(wd[i + 4])
	out.wy = wy
	# murs rangés par carrés de 25 m : les collisions ne regardent que les voisins
	var wb := []
	for i in 64: wb.append(PackedInt32Array())
	var ws: PackedVector4Array = out.walls
	var q := Vector2(out.o.x - 100.0, out.o.z - 100.0)
	for i in ws.size():
		var w := ws[i]
		for a in range(_sq(minf(w.x, w.z) - q.x), _sq(maxf(w.x, w.z) - q.x) + 1):
			for c in range(_sq(minf(w.y, w.w) - q.y), _sq(maxf(w.y, w.w) - q.y) + 1): wb[c * 8 + a].append(i)
	out.wb = wb
	out.sol = mesh(r[0].to_vector3_array(), r[1].to_vector2_array(), PackedVector2Array(), r[2].to_int32_array())
	if h[2] > 0: out.bati = mesh(r[3].to_vector3_array(), r[4].to_vector2_array(), r[5].to_vector2_array(), r[7].to_int32_array(), PackedFloat32Array(), r[6])
	if h[6] > 0: out.fer = mesh(r[11].to_vector3_array(), r[12].to_vector2_array(), r[13].to_vector2_array(), r[14].to_int32_array())
	return out

static func _sq(x: float) -> int: return clampi(int(x / 25.0), 0, 7)

static func mesh(v: PackedVector3Array, u: PackedVector2Array, u2: PackedVector2Array, ix: PackedInt32Array, c := PackedFloat32Array(), nor := PackedByteArray()) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = u
	if not u2.is_empty(): a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_INDEX] = ix
	var f := 0
	if not c.is_empty():
		a[Mesh.ARRAY_CUSTOM0] = c
		f = Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not nor.is_empty():
		a[Mesh.ARRAY_CUSTOM1] = nor
		f |= Mesh.ARRAY_CUSTOM_RGBA8_SNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, f)
	return m

func far_mesh() -> ArrayMesh: return mesh(blob("loin_v").to_vector3_array(), blob("loin_uv").to_vector2_array(), blob("loin_uv2").to_vector2_array(), blob("loin_i").to_int32_array(), blob("loin_c").to_float32_array())
func key(q: Vector2) -> Vector2i: return Vector2i(floori((q.x - head.x0) / head.t), floori((q.y - head.z0) / head.t))
