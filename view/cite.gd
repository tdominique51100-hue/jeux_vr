class_name Cite
extends Node3D
## Reims affichée autour de la voiture : tuiles chargées en tâche de fond, mobilier, éclairage, voitures garées et circulation.
var v: Ville
var when := "jour"
var reach := 420.0
var tiles := {}               ## Vector2i -> {node, walls, objs, ground, o}
var jobs := {}                ## Vector2i -> {task, box}
var cars: Array = []          ## circulation
var parked: Array = []        ## réserve de voitures garées : {car, at, yaw}
var clock := 0.0
var knocked := {}             ## objets de rue fauchés
var here := Vector2.ZERO      ## position du joueur, repère du plan
var dehors: Array = []         ## voitures laissées dehors par le joueur
var mine := {}                ## sa voiture, quand il marche à côté
var walker := false           ## le joueur est à pied
var here_y := 0.0             ## son altitude : au-dessus ou au-dessous d'un pont
var me_v := 0.0
var me_yaw := 0.0
var quiet := false            ## sans circulation (essais)
var _sol: ShaderMaterial
var _mur: ShaderMaterial
var _loin: ShaderMaterial
var _fer: ShaderMaterial
var bois: Arbres              ## arbres en volume, édition PC
var reflets: Reflets
var gazon: Gazon
var nef: Cathedrale
var rue: Rue                  ## enseignes, tramway, passants
var _tick := 0.0
var _slots: Array = []
var _bulbs: Array = []
var _lampm: Array = []
var _rng := RandomNumberGenerator.new()
var _queue: Array = []
const IDS := ["p208", "compacte", "electrique", "c4", "c1", "break", "berline", "p5008", "cmax2"]
const TINTS := ["d8d8d4", "1a1c1f", "7c8085", "b9bcc0", "6d1015", "16304f", "3a4048", "e8e6df", "2e4a3b"]

func setup(w: String) -> void:
	v = Ville.get_()
	when = w
	reach = [420.0, 420.0, 520.0][clampi(int(Game.data.quality), 0, 2)] if not Gfx.on else [500.0, 700.0, 900.0, 1200.0][Gfx.level]
	v.relief()
	Relief.tenant = get_instance_id()
	var hd := Gfx.on
	_sol = ShaderMaterial.new()
	_sol.shader = load("res://view/ville_sol_pc.gdshader" if hd else "res://view/ville_sol.gdshader")
	if hd:
		for k in [["bit", "bitume", "cna"], ["fis", "fissures", "cn"], ["dal", "dalles", "cna"], ["pav", "paves", "cna"], ["car", "carreaux", "cn"], ["enr", "enrobe", "cn"]]:
			for m in k[2]: _sol.set_shader_parameter(k[0] + "_" + m, load("res://assets/pc/ville/%s_%s.jpg" % [k[1], {"c": "col", "n": "nor", "a": "arm"}[m]]))
		_sol.set_shader_parameter("pav_h", load("res://assets/pc/ville/paves_haut.jpg"))
		_sol.set_shader_parameter("grass_n", load("res://assets/pc/tex/leafy_grass_nor.jpg"))
	var base := "res://assets/pc/tex/" if hd else "res://assets/tex/"
	_sol.set_shader_parameter("asphalt", load(base + "asphalt_track_col.jpg"))
	_sol.set_shader_parameter("asphalt_n", load(base + "asphalt_track_nor.jpg"))
	_sol.set_shader_parameter("grass", load(base + ("leafy_grass_col.jpg" if hd else "grass_ground_col.jpg")))
	_sol.set_shader_parameter("vert", v.green())
	if hd: _sol.set_shader_parameter("herbe", Vector3(0.50, 0.50, 0.44))
	_mur = ShaderMaterial.new()
	_mur.shader = load("res://view/ville_murs.gdshader")
	if hd:
		var sh := Shader.new()
		sh.code = (_mur.shader as Shader).code.replace("render_mode cull_disabled;", "render_mode cull_disabled;\n#define HD")
		_mur.shader = sh
		for k in [["tui", "tuiles"], ["ard", "ardoises"], ["tai", "taille"], ["bri", "briques"], ["cre", "crepi"], ["end", "enduit"]]:
			for m in [["_c", "col"], ["_n", "nor"]]: _mur.set_shader_parameter(k[0] + m[0], load("res://assets/pc/ville/%s_%s.jpg" % [k[1], m[1]]))
		for m in [["_c", "col"], ["_n", "nor"]]: _mur.set_shader_parameter("bet" + m[0], load("res://assets/pc/tex/concrete_wall_008_%s.jpg" % m[1]))
		_mur.set_shader_parameter("hai_n", load("res://assets/pc/tex/leafy_grass_nor.jpg"))
	for k in [["brick", "brique"], ["tiles", "tuiles"], ["slate", "ardoises"], ["plaster", "enduit"]]: _mur.set_shader_parameter(k[0], load("res://assets/reims/%s.jpg" % k[1]))
	_mur.set_shader_parameter("grass", load("res://assets/tex/grass_ground_col.jpg"))
	for m in [_sol, _mur]: m.set_shader_parameter("wet", 1.0 if when == "pluie" else 0.0)
	_mur.set_shader_parameter("night", {"nuit": 1.0, "soir": 0.25}.get(when, 0.0))
	var far := MeshInstance3D.new()
	far.mesh = v.far_mesh()
	var fm := _mur.duplicate() as ShaderMaterial
	fm.set_shader_parameter("clip", reach - 60.0)
	far.material_override = fm
	_loin = fm
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.custom_aabb = AABB(Vector3(-4600, -600, -4600), Vector3(9200, 900, 9200))
	add_child(far)
	_ground_far()
	for c in [Color(0.05, 1.0, 0.35), Color(1.0, 0.55, 0.05), Color(1.0, 0.06, 0.03)]: _lampm.append(Kit.glow(c, 5.0))
	_lampm.append(Gfx.flat(Color(0.03, 0.03, 0.03), 0.4))
	if when == "nuit":
		for i in (14 if Gfx.on else 5):
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.80, 0.55)
			l.light_energy = 7.0
			l.omni_range = 19.0
			l.omni_attenuation = 1.1
			l.position = Vector3(0, -200, 0)
			add_child(l)
			_bulbs.append(l)
	_fer = ShaderMaterial.new()
	_fer.shader = load("res://view/ville_fer.gdshader")
	if Arbres.ready_():
		bois = Arbres.new()
		add_child(bois)
		bois.setup(self)
	if Gfx.on and Gfx.level > 0:
		reflets = Reflets.new()
		add_child(reflets)
		gazon = Gazon.new()
		add_child(gazon)
		gazon.setup(self)
	if Cathedrale.prete():
		nef = Cathedrale.new()
		add_child(nef)
		nef.setup(when, Vector3.UP)
		for m in [_mur, _loin]: m.set_shader_parameter("nef", 1.0)
	rue = Rue.new()
	add_child(rue)
	rue.setup(self)
	_rng.seed = 11

## Terrain lointain, juste sous la ville : l'horizon ne s'arrête pas au bord des tuiles.
func _ground_far() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 60
	for j in n + 1:
		for i in n + 1:
			var x := -9000.0 + 18000.0 * i / n
			var z := -9000.0 + 18000.0 * j / n
			st.set_uv(Vector2(9 if absf(x) > 4000 or absf(z) > 4000 else 8, 0))
			st.add_vertex(Vector3(x, Relief.h(Vector2(-x, z)) - 5.0, z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]: st.add_index(k)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _sol
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

# --- tuiles

func _need(q: Vector2, r: float) -> Array:
	var o := []
	var t: float = v.head.t
	var c := v.key(q)
	var n := ceili(r / t)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var k := c + Vector2i(i, j)
			if k.x < 0 or k.y < 0 or k.x >= int(v.head.nx) or k.y >= int(v.head.nz): continue
			var b := Rect2(v.head.x0 + k.x * t, v.head.z0 + k.y * t, t, t)
			var d := q.distance_to(q.clamp(b.position, b.end))
			if d < r: o.append([d, k])
	o.sort_custom(func(a, b): return a[0] < b[0])
	return o

## Charge tout de suite les tuiles voisines : au départ, la rue est déjà là.
func prime(q: Vector2, r := 210.0) -> void:
	here = q
	for x in _need(q, r):
		if not tiles.has(x[1]):
			if jobs.has(x[1]): WorkerThreadPool.wait_for_task_completion(jobs[x[1]].task); _place(jobs[x[1]].box[0]); jobs.erase(x[1])
			else: _place(v.tile(x[1]))
	_refresh_near()

func stream(q: Vector2) -> void:
	for k in jobs.keys():
		if WorkerThreadPool.is_task_completed(jobs[k].task):
			WorkerThreadPool.wait_for_task_completion(jobs[k].task)
			var t: Dictionary = jobs[k].box[0]
			jobs.erase(k)
			_place(t)
			return            # une tuile par image : pas d'à-coup
	for x in _need(q, reach):
		if jobs.size() >= (3 if Gfx.on else 2): break
		if tiles.has(x[1]) or jobs.has(x[1]): continue
		var bx := [{}]
		var key: Vector2i = x[1]
		jobs[key] = {"box": bx, "task": WorkerThreadPool.add_task(func(): bx[0] = v.tile(key), false, "ville")}
	for k in tiles.keys():
		var o: Vector3 = tiles[k].o
		if Vector2(o.x, o.z).distance_to(q) > reach + 320.0:
			tiles[k].node.queue_free()
			tiles.erase(k)

func _exit_tree() -> void:
	for k in jobs: WorkerThreadPool.wait_for_task_completion(jobs[k].task)
	jobs.clear()
	# la ville qui s'ouvre peut précéder la fermeture de celle-ci : ne lui retirer ni son relief ni ses données
	if Relief.tenant != get_instance_id(): return
	Relief.off()
	Ville.drop()

func _place(t: Dictionary) -> void:
	if t.is_empty() or tiles.has(t.k): return
	var n := Node3D.new()
	n.position = t.o
	add_child(n)
	var g := MeshInstance3D.new()
	g.mesh = t.sol
	g.material_override = _sol
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(g)
	if t.has("bati"):
		var b := MeshInstance3D.new()
		b.mesh = t.bati
		b.material_override = _mur
		if Gfx.on: b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		n.add_child(b)
	if t.has("fer"):
		var b := MeshInstance3D.new()
		b.mesh = t.fer
		b.material_override = _fer
		b.visibility_range_end = reach if Gfx.on else 260.0
		if not Gfx.on: b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(b)
	t.node = n
	_things(n, t)
	rue.place(n, t)
	t.erase("sol"); t.erase("bati"); t.erase("fer")
	tiles[t.k] = t

static var _kit := {}
func _part(id: String) -> Array:
	if _kit.has(id) and is_instance_valid(_kit[id][0]): return _kit[id]
	var fin := Mobilier.maille(id, when)
	if fin: _kit[id] = [fin, null]; return _kit[id]
	var st := SurfaceTool.new()
	var grey := Gfx.flat(Color(0.30, 0.33, 0.35), 0.45, 0.5)
	var out := []
	var put := func(parts: Array, mat: Material):
		st.clear()
		for p in parts: st.append_from(p[0], 0, p[1])
		out.append_array([st.commit(), mat])
	var T := func(x: float, y: float, z: float, b := Basis()) -> Transform3D: return Transform3D(b, Vector3(x, y, z))
	match id:
		"lampe":
			put.call([[Geo.cyl(0.075, 7.6, 8, 0.045), T.call(0, 3.8, 0)], [Kit.box(Vector3(1.5, 0.06, 0.06), 0.0), T.call(-0.7, 7.55, 0)], [Kit.box(Vector3(0.62, 0.09, 0.26), 0.0), T.call(-1.45, 7.55, 0)]], grey)
			put.call([[Kit.box(Vector3(0.50, 0.03, 0.20), 0.0), T.call(-1.45, 7.49, 0)]], Kit.glow(Color(1.0, 0.82, 0.56), 7.0) if when in ["nuit", "soir"] else Gfx.flat(Color(0.8, 0.8, 0.76), 0.3))
		"feu":
			put.call([[Geo.cyl(0.055, 2.5, 8), T.call(0, 1.25, 0)], [Kit.box(Vector3(0.20, 0.92, 0.28), 0.0), T.call(0, 2.75, 0)]], Gfx.flat(Color(0.05, 0.07, 0.06), 0.5, 0.2))
		"borne": put.call([[Geo.cyl(0.06, 1.0, 8), T.call(0, 0.5, 0)], [Geo.sphere(0.075), T.call(0, 1.0, 0)]], Gfx.flat(Color(0.10, 0.11, 0.12), 0.45, 0.3))
		"banc":
			put.call([[Kit.box(Vector3(0.45, 0.05, 1.7), 0.0), T.call(0, 0.45, 0)], [Kit.box(Vector3(0.05, 0.35, 1.7), 0.0), T.call(0.22, 0.75, 0)]], Gfx.flat(Color(0.32, 0.20, 0.10), 0.7))
			put.call([[Kit.box(Vector3(0.4, 0.45, 0.06), 0.0), T.call(0, 0.22, 0.7)], [Kit.box(Vector3(0.4, 0.45, 0.06), 0.0), T.call(0, 0.22, -0.7)]], grey)
		"abri":
			put.call([[Kit.box(Vector3(1.5, 0.08, 3.6), 0.0), T.call(0.2, 2.45, 0)], [Kit.box(Vector3(0.07, 2.4, 0.07), 0.0), T.call(0.8, 1.2, 1.7)], [Kit.box(Vector3(0.07, 2.4, 0.07), 0.0), T.call(0.8, 1.2, -1.7)], [Kit.box(Vector3(0.35, 0.05, 2.4), 0.0), T.call(0.5, 0.5, 0)]], grey)
			var gl := StandardMaterial3D.new()
			gl.albedo_color = Color(0.55, 0.65, 0.66, 0.28); gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gl.roughness = 0.08
			put.call([[Kit.box(Vector3(0.02, 1.9, 3.3), 0.0), T.call(0.8, 1.3, 0)]], gl)
		"mat": put.call([[Geo.cyl(0.14, 8.0, 8, 0.10), T.call(0, 4.0, 0)], [Kit.box(Vector3(3.0, 0.08, 0.08), 0.0), T.call(0, 7.0, 0)]], grey)
	if out.is_empty(): out = Rue.part(id)
	_kit[id] = out
	return out

static var _panels := {}
## Panneau photographique d'un arbre lointain : il s'efface quand l'arbre en volume prend sa place.
func _panel(mesh: Mesh) -> ShaderMaterial:
	var tex: Texture2D = (mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture
	if not _panels.has(tex.resource_path):
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode cull_back;
uniform sampler2D img : source_color, filter_linear_mipmap_anisotropic;
uniform float clip;
void vertex() { if (distance(MODEL_MATRIX[3].xz, CAMERA_POSITION_WORLD.xz) < clip) VERTEX = vec3(0.0); }
void fragment() { vec4 c = texture(img, UV); ALBEDO = c.rgb * COLOR.rgb; ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.28; ROUGHNESS = 1.0; SPECULAR = 0.1; }"""
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("img", tex)
		_panels[tex.resource_path] = m
	_panels[tex.resource_path].set_shader_parameter("clip", bois.far - 4.0)
	return _panels[tex.resource_path]

const KIND := {0: "lampe", 1: "feu", 2: "panneau8", 3: "panneau9", 7: "borne", 8: "banc", 9: "abri", 10: "mat", 11: "poubelle", 12: "incendie", 13: "arceaux", 14: "lettres", 15: "tri", 16: "recharge", 18: "bloc", 19: "terrasse", 20: "lanterne"}
func _things(n: Node3D, t: Dictionary) -> void:
	var lots := {}
	t.signs = []
	for oi: int in t.objs.size():
		var q: Vector4 = t.objs[oi]
		var k := int(q.x)
		if k == 4: continue
		if k == 0 and Vector2(q.y, q.z).length() < 650.0: k = 20
		if k == 5 and bois: t.get_or_add("trees", []).append([q, t.oy[oi]])
		if k == 5: k = 50 + int(absf(q.y * 7.0 + q.z * 3.0)) % 7 % 3
		if not lots.has(k): lots[k] = []
		lots[k].append([q, t.oy[oi]])
	for k in lots:
		var tree: bool = k >= 50
		var parts: Array = [Scenery.tree_mesh(["feuillu", "grand", "feuillu"][k - 50]), null] if tree else _part(KIND[k] if k < 30 else "panneau%d" % (k - 30))
		for i in range(0, parts.size(), 2):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = tree
			mm.mesh = parts[i]
			mm.instance_count = lots[k].size()
			for j in mm.instance_count:
				var q: Vector4 = lots[k][j][0]
				var p := Vector3(q.y, lots[k][j][1], q.z) - (t.o as Vector3)
				if tree:
					var s := q.w
					mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, q.y * 3.0).scaled(Vector3(s, s, s)), p))
					var g := 0.68 + 0.25 * fposmod(q.y * 0.71 + q.z * 0.37, 1.0)
					mm.set_instance_color(j, Color(g * 0.9, g, g * 0.72))
				else: mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, -q.w), p + Vector3(0, 0.1, 0)))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			if parts[i + 1]: mi.material_override = parts[i + 1]
			if tree and bois:
				mi.material_override = _panel(parts[i])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif tree: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Gfx.on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visibility_range_end = 330.0 if k < 11 or k == 20 else (90.0 if k in [13, 19] else 190.0) if Gfx.on else 120.0
				if not Gfx.on: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(mi)
	# lanternes des feux : trois disques dont la matière suit le cycle
	for lq: Array in lots.get(1, []):
		var q: Vector4 = lq[0]
		var best := -1
		var bd := 12.0
		for i in v.lights.size():
			var l := v.lights[i]
			var d := Vector2(l.x - q.y, l.y - q.z).length() + absf(angle_difference(l.z, q.w)) * 20.0
			if d < bd: bd = d; best = i
		if best < 0: continue
		var h := Node3D.new()
		h.position = Vector3(q.y, lq[1] + 0.1, q.z) - (t.o as Vector3)
		h.rotation.y = -q.w
		n.add_child(h)
		var set_ := []
		for i in 3: set_.append(Kit.add(h, Geo.cyl(0.095, 0.03, 14), _lampm[3], Vector3(0.11, 2.47 + i * 0.28, 0), Vector3(0, 0, PI / 2)))
		t.signs.append([best, set_, -1])

# --- sol et obstacles

## Nature du sol en un point du plan ; UR hors de la ville.
func ground(q: Vector2) -> int:
	var k := v.key(q)
	if not tiles.has(k): return Ville.UR
	var t: Dictionary = tiles[k]
	var i := clampi(int((q.x - t.o.x + 100.0) * 2.0), 0, 399)
	var j := clampi(int((q.y - t.o.z + 100.0) * 2.0), 0, 399)
	return (t.ground as PackedByteArray)[j * 400 + i]
static func raised(c: int) -> bool: return not c in [Ville.AS, Ville.PK, Ville.GV]

## Vrai si quelqu'un à l'altitude y se tient sur un tablier, bien au-dessus du sol.
static func aloft(q: Vector2, y: float) -> bool:
	if y <= -Relief.HAUT or Relief._cell.is_empty(): return false
	var p := Vector2(-q.x, q.y)
	var d := Relief.tablier(p, y)
	return not d.is_empty() and d[0] > y - 2.5 and d[0] - Relief.h(p) > 1.5

## Murs à moins de r mètres : [a, b, distance, point le plus proche]. Avec y, altitude de celui qui demande, seuls comptent les murs de son niveau.
func walls(q: Vector2, r: float, y := -Relief.HAUT) -> Array:
	var o := []
	var air := aloft(q, y)
	var c := v.key(q)
	for i in range(-1, 2):
		for j in range(-1, 2):
			var t: Dictionary = tiles.get(c + Vector2i(i, j), {})
			if t.is_empty() or q.distance_to(q.clamp(Vector2(t.o.x - 125, t.o.z - 125), Vector2(t.o.x + 125, t.o.z + 125))) > r: continue
			var wb: Array = t.wb
			var ws: PackedVector4Array = t.walls
			var x0 := Ville._sq(q.x - r - t.o.x + 100.0)
			var x1 := Ville._sq(q.x + r - t.o.x + 100.0)
			var z0 := Ville._sq(q.y - r - t.o.z + 100.0)
			var z1 := Ville._sq(q.y + r - t.o.z + 100.0)
			var ids: PackedInt32Array = wb[z0 * 8 + x0]
			if x1 > x0 or z1 > z0:
				var seen := {}
				for zz in range(z0, z1 + 1): for xx in range(x0, x1 + 1): for k in wb[zz * 8 + xx]: seen[k] = true
				ids = PackedInt32Array(seen.keys())
			for k in ids:
				var w := ws[k]
				var wy: float = t.wy[k]
				if wy > -900.0 and absf(wy - y) > 2.5 or wy < -900.0 and air: continue
				if minf(w.x, w.z) - q.x > r or q.x - maxf(w.x, w.z) > r or minf(w.y, w.w) - q.y > r or q.y - maxf(w.y, w.w) > r: continue
				var a := Vector2(w.x, w.y)
				var b := Vector2(w.z, w.w)
				var p := Geometry2D.get_closest_point_to_segment(q, a, b)
				var d := p.distance_to(q)
				if d < r: o.append([a, b, d, p, wy])
	return o

## Mobilier et troncs proches : [centre, rayon].
func posts(q: Vector2, r: float, y := -Relief.HAUT) -> Array:
	var o := []
	var c := v.key(q)
	for i in range(-1, 2):
		for j in range(-1, 2):
			var t: Dictionary = tiles.get(c + Vector2i(i, j), {})
			if t.is_empty() or absf(t.o.x - q.x) > 100.0 + r or absf(t.o.z - q.y) > 100.0 + r: continue
			for wi: int in t.objs.size():
				var w: Vector4 = t.objs[wi]
				if absf(w.y - q.x) > r or absf(w.z - q.y) > r or w.x == 4.0: continue
				if y > -Relief.HAUT and absf(t.oy[wi] - y) > 3.0: continue
				o.append([Vector2(w.y, w.z), {5: 0.22, 0: 0.10, 10: 0.16, 8: 0.5, 9: 0.6, 11: 0.22, 12: 0.12, 13: 0.8, 14: 0.28, 15: 1.3, 16: 0.24, 18: 0.5, 19: 0.35}.get(int(w.x), 0.07), int(w.x), t.oy[wi]])
	return o

## Voitures garées et en circulation : [centre, cap (repère de jeu), demi-taille, vitesse, dictionnaire].
func hulls(q: Vector2, r: float, y := -Relief.HAUT) -> Array:
	var o := []
	for c in parked + cars + dehors:
		if c.at.distance_to(q) < r and (y <= -Relief.HAUT or absf(c.y - y) < 2.5): o.append([c.at, c.yaw, c.half, c.get("vel", Vector2.ZERO), c])
	return o + rue.hulls(q, r).filter(func(h): return y <= -Relief.HAUT or absf(h[4].y - y) < 2.5)

# --- voitures

func _make(i: int) -> Dictionary:
	var b := Build.new()
	b.car_id = IDS[i % IDS.size()]
	b.engine_id = CarDB.C[b.car_id].engine
	b.paint = TINTS[(i * 5 + i / 9) % TINTS.size()]
	var c := CarView.new()
	add_child(c)
	c.setup(b)
	for m: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 170.0
		if not Gfx.on: m.lod_bias = 0.35; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.position.y = -300
	var s: Vector3 = b.car().size
	return {"car": c, "at": Vector2(1e6, 1e6), "yaw": 0.0, "half": Vector2(s.x, s.y) * 0.5, "home": Vector2.INF, "id": b.car_id, "build": b, "y": -300.0, "lv": -Relief.HAUT, "wheel": b.car().wheel}

func _pose(c: Dictionary, lift := 0.0) -> void:
	var p := Vector2(-c.at.x, c.at.y)
	c.y = Relief.h(p, c.lv)
	c.car.transform = Transform3D(Relief.seat(p, c.yaw, c.lv), Vector3(c.at.x, c.y + lift, c.at.y))

## Réaffecte la réserve aux places occupées les plus proches ; allume les lampadaires voisins.
func _refresh_near() -> void:
	var want := 60 if Gfx.on else 14
	if Gfx.on: want = [24, 40, 60, 80][Gfx.level]
	var near := []
	var lamps := []
	var c := v.key(here)
	for i in range(-1, 2):
		for j in range(-1, 2):
			var t: Dictionary = tiles.get(c + Vector2i(i, j), {})
			if t.is_empty(): continue
			for wi: int in t.objs.size():
				var w: Vector4 = t.objs[wi]
				var q := Vector2(w.y, w.z)
				if w.x == 4.0 and not knocked.has(q): near.append([q.distance_squared_to(here), q, w.w])
				elif w.x == 0.0 and not _bulbs.is_empty(): lamps.append([q.distance_squared_to(here), q, w.w, t.oy[wi]])
	near.sort_custom(func(a, b): return a[0] < b[0])
	near.resize(mini(near.size(), want))
	var keep := {}
	for x in near: keep[x[1]] = x
	var idle := []
	for p in parked:
		if keep.has(p.at): keep.erase(p.at)
		elif knocked.has(p.home) and p.at.distance_to(here) < 170.0: pass      # percutée : elle reste où le choc l'a laissée
		else: idle.append(p)
	rue.near()
	_slots = keep.values()
	for p in idle:
		if _slots.is_empty():
			if p.at.distance_to(here) > 150.0: p.at = Vector2(1e6, 1e6); p.car.position.y = -300
			continue
		var x: Array = _slots.pop_front()
		_park(p, x)
	_queue = _slots.duplicate() if parked.size() < want else []
	lamps.sort_custom(func(a, b): return a[0] < b[0])
	for i in _bulbs.size():
		if i < lamps.size():
			var q: Vector2 = lamps[i][1]
			var old := q.length() < 650.0
			_bulbs[i].position = Vector3(q.x, lamps[i][3] + (4.9 if old else 7.2), q.y) - Vector3(cos(lamps[i][2]), 0, sin(lamps[i][2])) * (0.0 if old else 1.45)

func _park(p: Dictionary, x: Array) -> void:
	p.lv = -Relief.HAUT
	p.at = x[1]; p.home = x[1]; p.vel = Vector2.ZERO; p.hit = 0.0
	# repère de jeu : l'avant de la voiture regarde vers -x du modèle
	p.yaw = x[2] * -1.0
	_pose(p)

func tick(dt: float, q: Vector2, yaw: float, speed: float, y := 0.0) -> void:
	clock += dt
	here = q; here_y = y; me_yaw = yaw; me_v = speed
	stream(q + Vector2(-cos(yaw), sin(yaw)) * minf(speed * 3.0, 120.0))
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.6
		_refresh_near()
	elif not _queue.is_empty():
		var p := _make(parked.size())
		parked.append(p)
		_park(p, _queue.pop_front())
	for k in tiles:
		for s in tiles[k].signs:
			var st := v.light(s[0], clock)
			if st == s[2]: continue
			s[2] = st
			for i in 3: s[1][i].material_override = _lampm[i if i == st else 3]
	if bois: bois.near()
	if reflets: reflets.follow(Vector3(here.x, here_y, here.y), dt); gazon.near()
	for p in parked: _slide(p, dt)
	_left(dt)
	if not quiet: _traffic(dt)
	rue.tick(dt)

## Voitures laissées : poussées par un choc, elles disent à la ville où elles sont.
func _left(dt: float) -> void:
	for c in dehors:
		if not c.get("soft", false): _slide(c, dt); continue
		if c.sim.world.etat(c.id_).dort: continue
		var t: Transform3D = c.sim.world.repere(c.id_)
		c.at = Vector2(t.origin.x, t.origin.z); c.y = t.origin.y
		c.yaw = _yaw(Vector2(-t.basis.x.x, -t.basis.x.z))

# --- circulation : chacun suit sa rue à droite, respecte les feux et la voiture de devant

func _traffic(dt: float) -> void:
	var want: int = [8, 12, 18, 24][Gfx.level] if Gfx.on else 6
	if cars.size() < want and _queue.is_empty() and Engine.get_process_frames() % 7 == 0:
		var c := _make(cars.size() * 2 + 1)
		c.merge({"e": -1, "v": 0.0, "vel": Vector2.ZERO, "stuck": 0.0, "hit": 0.0})
		cars.append(c)
	for c in cars:
		if c.e < 0 or c.at.distance_to(here) > 300.0:
			_spawn(c)
			continue
		_steer(c, minf(dt, 0.05))

func _spawn(c: Dictionary) -> void:
	c.e = -1; c.at = Vector2(1e6, 1e6); c.car.position.y = -300
	var q := here + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(110.0, 240.0)
	var n := v.nearest(q, v.drivable, 40.0)
	if n.is_empty() or v.len_[n.e] < 15.0: return
	var dir := 1 if v.one_way(n.e) or _rng.randf() < 0.5 else -1
	if _dead(n.e, dir): return
	var s: float = n.s if dir > 0 else v.len_[n.e] - n.s
	var a := v.along(n.e, s, dir)
	var p: Vector2 = a[0] + _side(v, n.e, a[1])
	if p.distance_to(here) < 95.0 or not tiles.has(v.key(p)): return
	for o in cars: if o.at.distance_to(p) < 14.0: return
	c.e = n.e; c.dir = dir; c.s = s; c.at = p
	c.yaw = _yaw(a[1])
	c.lv = v.level(n.e, s, dir)
	c.v = 7.0; c.stuck = 0.0; c.hit = 0.0; c.next = _choose(n.e, dir)

static func _yaw(d: Vector2) -> float: return Vector2(-d.x, d.y).angle()
static func _side(v: Ville, e: int, d: Vector2) -> Vector2: return Vector2(-d.y, d.x) * (0.0 if v.one_way(e) else v.width(e) * 0.25)

## Impasse : la circulation n'y entre pas, elle ne saurait pas y faire demi-tour.
func _dead(e: int, dir: int) -> bool:
	if v.name_(e).begins_with("Impasse"): return true
	for q in v.out_[v.e_i[e * 7 + (1 if dir > 0 else 0)]]: if q[0] != e and v.drivable(q[0]): return false
	return true

func _choose(e: int, dir: int) -> Array:
	var n: int = v.e_i[e * 7 + (1 if dir > 0 else 0)]
	var opt := []
	var out: Vector2 = v.along(e, v.len_[e] - 1.0, dir)[1]
	for q in v.out_[n]:
		if q[0] == e or not v.drivable(q[0]): continue
		if not _dead(q[0], q[1]) and absf(out.angle_to(v.along(q[0], minf(4.0, v.len_[q[0]] * 0.5), q[1])[1])) < 1.75: opt.append(q)
	if opt.is_empty(): return [-1, 1]
	# la grande rue attire plus que la ruelle
	opt.sort_custom(func(a, b): return v.speed(a[0]) > v.speed(b[0]))
	return opt[0] if _rng.randf() < 0.45 else opt[_rng.randi() % opt.size()]

## Le joueur, vu des autres conducteurs : sa voiture, ou lui et sa voiture vide.
func _me() -> Array:
	if walker: return [{"at": here, "half": Vector2(0.5, 0.5), "yaw": me_yaw, "y": here_y}, mine]
	return [{"at": here, "half": Vector2(2.1, 0.9), "yaw": me_yaw, "y": here_y}]

func _steer(c: Dictionary, dt: float) -> void:
	if _slide(c, dt):
		# percutée : elle glisse, tourne sur elle-même, puis reste là un moment
		c.v = 0.0
		if c.hit <= 0.0:
			var n := v.nearest(c.at, v.drivable, 30.0)
			if n.is_empty(): c.e = -1; return
			c.e = n.e; c.dir = 1 if v.one_way(n.e) or Vector2(-cos(c.yaw), sin(c.yaw)).dot(n.dir) > 0.0 else -1
			c.s = n.s if c.dir > 0 else v.len_[n.e] - n.s
			c.next = _choose(c.e, c.dir)
		return
	var left: float = v.len_[c.e] - c.s
	var lead: float = 3.5 + c.v * 0.45
	var tgt: Vector2
	var bend := 0.0
	var f := Vector2(-cos(c.yaw), sin(c.yaw))
	if lead <= left or c.next[0] < 0:
		var a := v.along(c.e, c.s + lead, c.dir)
		tgt = a[0] + _side(v, c.e, a[1])
	else:
		var a := v.along(c.next[0], lead - left, c.next[1])
		tgt = a[0] + _side(v, c.next[0], a[1])
	if c.next[0] >= 0 and left < 28.0: bend = absf(f.angle_to(v.along(c.next[0], 4.0, c.next[1])[1])) * smoothstep(28.0, 6.0, left)
	var turn := f.angle_to(tgt - c.at)
	var want: float = minf(v.speed(c.e) / 3.6 * 0.92, 25.0) / (1.0 + bend * 1.6 + absf(turn) * 1.5)
	# feux
	for i in v.on_edge.get(c.e, []):
		var l := v.lights[i]
		var p := Vector2(l.x, l.y)
		if Vector2(-cos(l.z), -sin(l.z)).dot(f) < 0.5: continue
		var d: float = (p - c.at).dot(f) - c.half.x - 0.8
		if d > -1.0 and d < 45.0 and v.light(i, clock) > (0 if d > c.v * 1.2 else 1): want = minf(want, sqrt(maxf(2.0 * 2.6 * (d - 0.6), 0.0)))
	# devant : le joueur et les autres
	var gap := 60.0
	var block := false
	for o in cars + rue.around(c.at) + dehors + _me():
		if o == c: continue
		var r: Vector2 = (o.at - c.at)
		if r.length_squared() > 2500.0 or absf(o.y - c.y) > 3.0: continue
		var x := r.dot(f)
		var y := absf(r.cross(f))
		var same := absf(angle_difference(o.yaw, c.yaw)) < 2.2
		if x > 0.0 and y < 1.75 + (0.0 if same else -0.45):
			var g: float = x - c.half.x - o.half.x
			if g < gap: gap = g; block = true
	if block: want = minf(want, sqrt(maxf(2.0 * 3.5 * (gap - 1.8), 0.0)))
	if c.v < 0.4 and block: c.stuck += dt
	else: c.stuck = maxf(c.stuck - dt * 2.0, 0.0)
	if c.stuck > 14.0: c.e = -1; return
	c.v = move_toward(c.v, want, (2.2 if want > c.v else 7.0) * dt)
	var step: float = c.v * dt
	var wb := 2.6
	var k := clampf(2.0 * sin(turn) / maxf(c.at.distance_to(tgt), 2.5), -0.27, 0.27)
	c.yaw -= k * step
	f = Vector2(-cos(c.yaw), sin(c.yaw))
	c.vel = f * c.v
	c.at += f * step
	c.s += step
	if c.s >= v.len_[c.e]:
		if c.next[0] < 0: c.e = -1; return
		c.s -= v.len_[c.e]
		c.e = c.next[0]; c.dir = c.next[1]
		c.next = _choose(c.e, c.dir)
	# recale l'abscisse sur la position réelle
	var a := v.along(c.e, c.s, c.dir)
	c.s += clampf((c.at - a[0]).dot(a[1]), -1.0, 1.0) * dt * 2.0
	if c.at.distance_to(a[0]) > 14.0: c.e = -1; return
	if (Engine.get_process_frames() + int(c.half.x * 1000.0)) % 9 == 0:
		# trop serré dans un virage : la voiture s'écarte de la façade
		for x in walls(c.at, 1.0, c.y): c.at += (c.at - x[3]).normalized() * (1.0 - x[2])
	c.lv = v.level(c.e, c.s, c.dir)
	_pose(c)
	var w: float = c.v / c.wheel
	c.car.animate(clampf(-k * wb, -0.5, 0.5), w, w, dt, 0.0, 0.0, 1.0 if want < c.v - 0.3 or c.v < 0.2 else 0.0)

## Une voiture de la ville est touchée : push en m/s, repère du plan.
func strike(c: Dictionary, push: Vector2, spin: float) -> void:
	if c.has("tram"): return          # quarante tonnes : il ne bouge pas
	if not c.has("e") and not c.has("left"): knocked[c.home] = true
	c.vel = push; c.spin = clampf(spin, -4.0, 4.0); c.hit = 9.0

## Voiture percutée qui glisse, freinée par ses pneus et arrêtée par les façades.
func _slide(c: Dictionary, dt: float) -> bool:
	if c.get("hit", 0.0) <= 0.0: return false
	c.hit -= dt
	c.at += c.vel * dt
	c.yaw += c.spin * dt
	c.vel = c.vel.move_toward(Vector2.ZERO, 7.0 * dt)
	c.spin = move_toward(c.spin, 0.0, 3.0 * dt)
	for w in walls(c.at, 1.1, c.y):
		var n: Vector2 = (c.at - w[3]).normalized()
		c.at += n * (1.1 - w[2])
		c.vel -= n * minf(c.vel.dot(n), 0.0)
	_pose(c)
	return true
