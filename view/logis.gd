class_name Logis
extends Node3D
## Intérieur d'un logement : murs percés, menuiseries, meubles, éclairage et voitures du garage. Décrit par Foyer.
const COUCHE := 1 << 18         ## couche de collision réservée à la visée
const METRO := """shader_type spatial;
uniform vec3 tint : source_color; uniform int mode;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 u = abs(wn.y) > 0.5 ? wp.xz : vec2(abs(wn.x) > 0.5 ? wp.z : wp.x, wp.y);
	vec3 c = tint; float r = 0.75; vec3 nn = vec3(0.5, 0.5, 1.0);
	float px = length(fwidth(u));
	if (mode == 0) {
		vec2 k = u / vec2(0.20, 0.10); float row = floor(k.y); k.x += mod(row, 2.0) * 0.5; vec2 id = floor(k); vec2 f = fract(k);
		vec2 e = min(f, 1.0 - f) * vec2(0.20, 0.10); float d = min(e.x, e.y);
		float j = 1.0 - smoothstep(0.0012, 0.0012 + max(px, 0.0008), d);
		float b = smoothstep(0.014, 0.003, d) * (1.0 - smoothstep(0.003, 0.010, px));
		vec2 g = (e.x < e.y ? vec2(f.x < 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, f.y < 0.5 ? -1.0 : 1.0)) * b * 0.30 + (vec2(h2(id), h2(id + 7.0)) - 0.5) * 0.03;
		nn = vec3(g * 0.5 + 0.5, 1.0);
		c = mix(tint * (0.94 + 0.09 * h2(id)), vec3(0.50, 0.49, 0.47), j); r = mix(0.09, 0.9, j);
	} else if (mode == 1) {
		float s = smoothstep(-0.02, 0.02, sin(u.x * 52.36)); c = mix(tint, tint * vec3(0.66, 0.70, 0.74), s); r = 0.9;
	} else {
		vec2 k = u / 0.40; vec2 id = floor(k); vec2 f = fract(k); vec2 e = min(f, 1.0 - f) * 0.40; float d = min(e.x, e.y);
		float q = mod(id.x + id.y, 2.0); c = mix(vec3(0.035), tint, q); c *= 0.95 + 0.08 * h2(id);
		float j = 1.0 - smoothstep(0.001, 0.001 + max(px, 0.001), d); c = mix(c, vec3(0.02), j * 0.7); r = 0.22 + j * 0.5;
	}
	ALBEDO = c; ROUGHNESS = r; NORMAL_MAP = nn; SPECULAR = 0.5;
}"""
static var _sh: Shader
static var _cache := {}
var id := ""
var plan: Dictionary
var deco: Dictionary
var when := "jour"
var walls := {}                 ## pièce -> [MeshInstance3D]
var floors := {}
var objs: Array = []            ## {n, rec, box: AABB local, body}
var portes: Array = []          ## battants : {n, p, ang, sens}
var cars: Array = []            ## {n, uid, rect}
var probes: Array = []
var env: Environment

func setup(home: String, w: String) -> void:
	id = home; when = w
	plan = Foyer.plan_of(id)
	deco = Foyer.deco(id)
	_sky()
	for i in plan.pieces.size(): _room(i)
	for t in plan.trous: _trou(t)
	for o in deco.objs: spawn(o)
	_garage()
	for i in plan.pieces.size(): _probe(i)

# --- matières

static func cover(spec: Array) -> Material:
	var key := str(spec)
	if _cache.has(key): return _cache[key]
	var m: Material
	var t: String = spec[2]
	if t.begins_with("@"):
		if _sh == null: _sh = Shader.new(); _sh.code = METRO
		var s := ShaderMaterial.new()
		s.shader = _sh
		s.set_shader_parameter("tint", Color(spec[3]))
		s.set_shader_parameter("mode", ["@metro", "@rayures", "@damier"].find(t))
		m = s
	elif t == "":
		# peinture veloutée : un léger grain d'enduit
		var p: StandardMaterial3D = Gfx.mat("concrete_wall_008", 0.55, Color(spec[3]), 0.9, 0.0, 0.10).duplicate()
		p.albedo_texture = null
		m = p
	else: m = Gfx.mat(t, spec[4], Color(spec[3]), spec[5], 0.0, 0.16 if t == "brushed_concrete" else 1.0)
	_cache[key] = m
	return m

func _mur(i: int) -> Material: return cover(Foyer.MURS[deco.murs.get(str(i), plan.pieces[i][6])])
func _sol(i: int) -> Material: return cover(Foyer.SOLS[deco.sols.get(str(i), plan.pieces[i][7])])

func paint(i: int, what: String, sol: bool) -> void:
	(deco.sols if sol else deco.murs)[str(i)] = what
	for m: MeshInstance3D in (floors if sol else walls)[i]: m.material_override = _sol(i) if sol else _mur(i)
	refresh()

func _slab(c: Vector3, s: Vector3, m: Material, solid := true) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = s
	var n := MeshInstance3D.new()
	n.mesh = b; n.material_override = m; n.position = c
	add_child(n)
	if solid: _body(n, AABB(-s * 0.5, s))
	return n

static func _body(n: Node3D, b: AABB) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = COUCHE; sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = b.size.max(Vector3.ONE * 0.01)
	cs.shape = bs; cs.position = b.get_center()
	sb.add_child(cs); n.add_child(sb)
	return sb

# --- gros œuvre

const EP := 0.08
func _room(i: int) -> void:
	var p: Array = plan.pieces[i]
	var x0: float = p[1]; var z0: float = p[2]; var x1: float = p[3]; var z1: float = p[4]; var h: float = p[5]
	walls[i] = []; floors[i] = []
	var mm := _mur(i)
	floors[i].append(_slab(Vector3((x0 + x1) * 0.5, -0.05, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.16, 0.10, z1 - z0 + 0.16), _sol(i)))
	var top := _slab(Vector3((x0 + x1) * 0.5, h + 0.06, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.5, 0.12, z1 - z0 + 0.5), Gfx.flat(Color(0.86, 0.86, 0.84), 0.92))
	top.set_meta("haut", true)
	var pl := Gfx.flat(Color(0.80, 0.80, 0.78), 0.45) if p[0] != "Garage" else Gfx.flat(Color(0.08, 0.085, 0.09), 0.5)
	for side in 4:
		var ax := "z" if side < 2 else "x"            # axe de la normale
		var c: float = [z0, z1, x0, x1][side]
		var out: float = [-1.0, 1.0, -1.0, 1.0][side]
		var a0: float = x0 if side < 2 else z0
		var a1: float = x1 if side < 2 else z1
		var holes := []
		for t in plan.trous:
			var u: float = t[1] if ax == "z" else t[2]
			var w: float = t[2] if ax == "z" else t[1]
			if t[3] == ax and absf(w - c) < 0.2 and u > a0 and u < a1: holes.append([u - t[4] * 0.5, u + t[4] * 0.5, t[5], t[6]])
		holes.sort_custom(func(q, r): return q[0] < r[0])
		var put := func(u0: float, u1: float, y0: float, y1: float, m: Material, dp: float, e: float) -> void:
			if u1 - u0 < 0.005 or y1 - y0 < 0.005: return
			var uu := (u0 + u1) * 0.5
			var s := Vector3(u1 - u0, y1 - y0, e)
			var q := Vector3(uu, (y0 + y1) * 0.5, c + out * dp)
			if ax == "x": s = Vector3(e, y1 - y0, u1 - u0); q = Vector3(c + out * dp, (y0 + y1) * 0.5, uu)
			var n := _slab(q, s, m, m == mm)
			if m == mm: walls[i].append(n)
		var at := a0 - EP
		for o in holes + [[a1 + EP, a1 + EP, 0.0, 0.0]]:
			put.call(at, o[0], 0.0, h, mm, EP * 0.5, EP)
			put.call(maxf(at, a0), minf(o[0], a1), 0.0, 0.09, pl, -0.006, 0.012)
			if o[2] > 0.0:
				put.call(o[0], o[1], o[2], h, mm, EP * 0.5, EP)
				if o[3] > 0.0: put.call(o[0], o[1], 0.0, o[3], mm, EP * 0.5, EP); put.call(o[0], o[1], 0.0, 0.09, pl, -0.006, 0.012)
			at = o[1]

func _trou(t: Array) -> void:
	var g := Node3D.new()
	g.position = Vector3(t[1], 0, t[2])
	if t[3] == "x": g.rotation.y = PI * 0.5
	add_child(g)
	var w: float = t[4]; var h: float = t[5]; var y0: float = t[6]
	var add := func(c: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
		var b := BoxMesh.new(); b.size = s
		var n := MeshInstance3D.new(); n.mesh = b; n.material_override = m; n.position = c
		g.add_child(n); return n
	var blanc := Gfx.flat(Color(0.82, 0.82, 0.80), 0.38)
	var noir := Gfx.flat(Color(0.035, 0.037, 0.04), 0.4, 0.3)
	var bati: Material = blanc if t[0] != "garage" else noir
	# huisserie et chambranles des deux côtés
	for s: float in [-1.0, 1.0]:
		add.call(Vector3(s * (w * 0.5 - 0.012), (y0 + h) * 0.5, 0), Vector3(0.024, h - y0, 0.17), bati)
		for f: float in [-1.0, 1.0]: add.call(Vector3(s * (w * 0.5 + 0.03), (y0 + h) * 0.5 + 0.02, f * 0.087), Vector3(0.07, h - y0 + 0.04, 0.014), bati)
	add.call(Vector3(0, h - 0.012, 0), Vector3(w, 0.024, 0.17), bati)
	for f: float in [-1.0, 1.0]: add.call(Vector3(0, h + 0.03, f * 0.087), Vector3(w + 0.13, 0.07, 0.014), bati)
	# vers l'extérieur : +1 si la pièce est du côté négatif
	var ext := 1.0
	var prof := 5.0
	for p in plan.pieces:
		if t[1] > p[1] - 0.2 and t[1] < p[3] + 0.2 and t[2] > p[2] - 0.2 and t[2] < p[4] + 0.2: prof = (p[4] - p[2] if t[3] == "z" else p[3] - p[1]) + 0.3
		if t[3] == "z" and t[1] > p[1] and t[1] < p[3]: ext = 1.0 if t[2] > p[4] - 0.05 and absf(t[2] - p[4]) < 0.2 else ext; if absf(t[2] - p[2]) < 0.2: ext = -1.0
		if t[3] == "x" and t[2] > p[2] and t[2] < p[4]: ext = 1.0 if absf(t[1] - p[3]) < 0.2 else ext; if absf(t[1] - p[1]) < 0.2: ext = -1.0
	match t[0]:
		"porte":
			var piv := Node3D.new()
			piv.position = Vector3(-w * 0.5 + 0.03, 0, 0)
			g.add_child(piv)
			_leaf(piv, w - 0.06, h - 0.035, Gfx.flat(Color(0.80, 0.80, 0.78), 0.35))
			portes.append({"n": piv, "p": Vector2(t[1], t[2]), "a": 0.0})
		"entree":
			var piv := Node3D.new()
			piv.position = Vector3(-w * 0.5 + 0.03, 0, 0.03)
			g.add_child(piv)
			_leaf(piv, w - 0.06, h - 0.03, Gfx.flat(Color(0.10, 0.20, 0.22), 0.42))
		"garage":
			for k in 5:
				var hh := h / 5.0
				add.call(Vector3(0, (k + 0.5) * hh, 0.03 * ext), Vector3(w - 0.05, hh - 0.008, 0.04), Gfx.flat(Color(0.62, 0.63, 0.64), 0.5))
				for m: float in [-0.25, 0.25]: add.call(Vector3(0, (k + 0.5 + m * 1.3) * hh, 0.03 * ext - ext * 0.021), Vector3(w - 0.12, 0.012, 0.006), Gfx.flat(Color(0.42, 0.43, 0.44), 0.5))
			for s: float in [-1.0, 1.0]: add.call(Vector3(s * (w * 0.5 + 0.05), h * 0.5, -ext * 0.10), Vector3(0.05, h, 0.05), Gfx.flat(Color(0.5, 0.5, 0.5), 0.35, 0.9))
			add.call(Vector3(0, h + 0.18, -ext * 0.25), Vector3(0.32, 0.16, 0.40), noir)
		"fenetre":
			var zf := 0.045 * ext
			for s: float in [-1.0, 1.0]:
				var cx := s * w * 0.25
				for q in [[Vector3(cx, y0 + 0.055, zf), Vector3(w * 0.5 - 0.03, 0.06, 0.05)], [Vector3(cx, h - 0.055, zf), Vector3(w * 0.5 - 0.03, 0.06, 0.05)], [Vector3(s * (w * 0.5 - 0.055), (y0 + h) * 0.5, zf), Vector3(0.06, h - y0 - 0.05, 0.05)], [Vector3(s * 0.03, (y0 + h) * 0.5, zf), Vector3(0.055, h - y0 - 0.05, 0.05)]]: add.call(q[0], q[1], blanc)
			add.call(Vector3(0.0, (y0 + h) * 0.5 - 0.05, zf - ext * 0.045), Vector3(0.02, 0.12, 0.03), Gfx.flat(Color(0.6, 0.6, 0.6), 0.25, 1.0))
			var v := StandardMaterial3D.new()
			v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			v.albedo_color = Color(0.85, 0.93, 0.95, 0.07); v.roughness = 0.02; v.metallic_specular = 0.6
			var gl: MeshInstance3D = add.call(Vector3(0, (y0 + h) * 0.5, zf), Vector3(w - 0.1, h - y0 - 0.1, 0.006), v)
			gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add.call(Vector3(0, y0 - 0.015, -ext * 0.10), Vector3(w + 0.10, 0.03, 0.09), blanc)
			_dehors(g, ext, w, y0, h, prof)

func _leaf(piv: Node3D, w: float, h: float, m: Material) -> void:
	var add := func(c: Vector3, s: Vector3, mt: Material) -> void:
		var b := BoxMesh.new(); b.size = s
		var n := MeshInstance3D.new(); n.mesh = b; n.material_override = mt; n.position = c; piv.add_child(n)
	add.call(Vector3(w * 0.5, h * 0.5 + 0.008, 0), Vector3(w, h, 0.038), m)
	for f: float in [-1.0, 1.0]:
		for q in [[0.28, 0.52], [0.70, 0.60]]:
			var y: float = q[0] * h; var hh: float = q[1] * h * 0.62
			for s: float in [-1.0, 1.0]:
				add.call(Vector3(w * 0.5, y + s * hh * 0.5, f * 0.021), Vector3(w * 0.68, 0.016, 0.008), m)
				add.call(Vector3(w * 0.5 + s * w * 0.34, y, f * 0.021), Vector3(0.016, hh, 0.008), m)
		var c := Gfx.flat(Color(0.7, 0.68, 0.64), 0.22, 1.0)
		add.call(Vector3(w - 0.06, 1.02, f * 0.028), Vector3(0.045, 0.20, 0.012), c)
		add.call(Vector3(w - 0.06, 1.05, f * 0.048), Vector3(0.018, 0.018, 0.04), c)
		add.call(Vector3(w - 0.115, 1.05, f * 0.066), Vector3(0.13, 0.018, 0.014), c)

const VUE := "res://assets/pc/chez/vue_%s.jpg"
## Ce que l'on voit par la fenêtre : la vraie rue, photographiée dans la ville du jeu, et la lumière du ciel qui entre.
func _dehors(g: Node3D, ext: float, w: float, y0: float, h: float, prof: float) -> void:
	var d := 9.0
	var q := QuadMesh.new()
	q.size = Vector2(d * 2.9, d * 1.63)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var p := VUE % id
	if ResourceLoader.exists(p): m.albedo_texture = load(p)
	m.albedo_color = {"jour": Color(1.5, 1.5, 1.5), "soir": Color(1.1, 0.72, 0.48), "pluie": Color(0.75, 0.80, 0.86), "nuit": Color(0.05, 0.06, 0.10)}[when]
	var n := MeshInstance3D.new()
	n.mesh = q; n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = Vector3(0, 1.75, ext * d)
	if ext > 0.0: n.rotation.y = PI
	n.layers = 2
	g.add_child(n)
	var l := SpotLight3D.new()
	l.position = Vector3(0, (y0 + h) * 0.5 + 0.3, ext * 0.35)
	l.rotation = Vector3(-0.25, 0.0 if ext > 0.0 else PI, 0)
	l.spot_angle = 75.0; l.spot_range = 9.0; l.spot_attenuation = 0.8; l.light_size = 0.6
	l.light_color = {"jour": Color(0.80, 0.89, 1.0), "soir": Color(1.0, 0.66, 0.42), "pluie": Color(0.72, 0.80, 0.92), "nuit": Color(0.35, 0.45, 0.8)}[when]
	l.light_energy = {"jour": 2.6, "soir": 1.3, "pluie": 1.2, "nuit": 0.12}[when] * w * (h - y0) * 0.5
	l.light_specular = 0.0          # les vitres se reflètent déjà par les sondes
	# lumière diffuse du ciel : sans ombre dure, arrêtée au fond de la pièce
	l.shadow_enabled = false
	l.spot_range = prof
	g.add_child(l)

func _sky() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = {"jour": Color(0.62, 0.74, 0.90), "soir": Color(0.80, 0.48, 0.30), "pluie": Color(0.42, 0.46, 0.50), "nuit": Color(0.01, 0.013, 0.03)}[when]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = {"jour": Color(0.92, 0.93, 0.96), "soir": Color(1.0, 0.86, 0.74), "pluie": Color(0.84, 0.90, 1.0), "nuit": Color(1.0, 0.86, 0.70)}[when]
	env.ambient_light_energy = {"jour": 0.42, "soir": 0.30, "pluie": 0.30, "nuit": 0.20}[when]
	Gfx.effects(env, true)
	env.sdfgi_enabled = false
	env.tonemap_exposure = 1.25
	if when in ["jour", "soir"]:
		var s := DirectionalLight3D.new()
		s.rotation_degrees = Vector3(-34, 24, 0) if when == "jour" else Vector3(-13, 30, 0)
		s.light_color = Color(1, 0.93, 0.82) if when == "jour" else Color(1, 0.58, 0.30)
		s.light_energy = 2.6 if when == "jour" else 2.0
		s.shadow_enabled = true
		s.light_angular_distance = 0.5
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		s.directional_shadow_max_distance = 26.0
		s.shadow_bias = 0.03
		add_child(s)

func _probe(i: int) -> void:
	var p: Array = plan.pieces[i]
	var r := ReflectionProbe.new()
	r.size = Vector3(p[3] - p[1] + 0.1, p[5] + 0.1, p[4] - p[2] + 0.1)
	r.position = Vector3((p[1] + p[3]) * 0.5, p[5] * 0.5, (p[2] + p[4]) * 0.5)
	r.box_projection = true; r.interior = true
	r.enable_shadows = Gfx.level > 2
	r.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	r.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(r); probes.append(r)

## Les reflets suivent la décoration.
func refresh() -> void: for r: ReflectionProbe in probes: r.position.y += 0.0005 if r.position.y < 2.0 and fmod(r.position.y * 1000.0, 1.0) < 0.5 else -0.0005

func room_at(p: Vector3) -> int:
	for i in plan.pieces.size():
		var q: Array = plan.pieces[i]
		if p.x >= q[1] and p.x <= q[3] and p.z >= q[2] and p.z <= q[4]: return i
	return -1

# --- meubles

const AFFICHES := {"hanging_picture_frame_01": ["res://assets/pc/chez/affiche_1.jpg", 0.90, 0.93], "hanging_picture_frame_02": ["res://assets/pc/chez/affiche_2.jpg", 0.80, 0.70]}
static func file(m: String) -> String:
	for e in ["gltf", "glb"]:
		var p := "res://assets/pc/models/%s/%s.%s" % [m, m, e]
		if ResourceLoader.exists(p): return p
	return ""

static func model(m: String, teinte := 0) -> Node3D:
	var n: Node3D
	var f := file(m)
	if f != "":
		var inner: Node3D = (load(f) as PackedScene).instantiate()
		n = Node3D.new(); n.add_child(inner)
		for q: MeshInstance3D in inner.find_children("*", "MeshInstance3D", true, false):
			for s in q.mesh.get_surface_count():
				var sm := q.mesh.surface_get_material(s)
				if sm == null: continue
				var r := _habille(sm.resource_name, teinte)
				if r: q.set_surface_override_material(s, r)
		# photos du jeu dans les cadres livrés vides, cadre à poser tourné vers la pièce
		if AFFICHES.has(m) and ResourceLoader.exists(AFFICHES[m][0]):
			var b := bounds(n)
			var q := QuadMesh.new(); q.size = Vector2(b.size.x * AFFICHES[m][1], b.size.y * AFFICHES[m][2])
			var pm := StandardMaterial3D.new()
			pm.albedo_texture = load(AFFICHES[m][0]); pm.roughness = 0.35
			var k := MeshInstance3D.new(); k.mesh = q; k.material_override = pm
			k.position = Vector3(b.get_center().x, b.get_center().y, b.end.z + 0.001)
			n.add_child(k)
		if m == "standing_picture_frame_01": inner.rotation.y = PI
	else: n = _maison(m, teinte)
	# recentré : milieu du meuble, dessous à zéro
	var b := bounds(n)
	for c in n.get_children(): (c as Node3D).position -= Vector3(b.get_center().x, b.position.y, b.get_center().z)
	return n

static func bounds(n: Node3D) -> AABB:
	var b := AABB(); var first := true
	for q: VisualInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var k: Node3D = q
		while k != n: t = k.transform * t; k = k.get_parent()
		var a := t * (q as MeshInstance3D).get_aabb()
		b = a if first else b.merge(a); first = false
	return b

## Matières fines des meubles maison, reconnues à leur nom.
static func _habille(nom: String, teinte: int) -> Material:
	var k := nom + str(teinte)
	if _cache.has(k): return _cache[k]
	var c: Color = Color(Foyer.TEINTES[teinte]) if teinte > 0 else Color.WHITE
	var m: Material
	var local := func(t: String, sc: float, tint: Color, ro: float, no := 1.0) -> Material:
		var q: StandardMaterial3D = Gfx.mat(t, sc, tint, ro, 0.0, no).duplicate()
		q.uv1_world_triplanar = false
		return q
	match nom:
		"chene": m = local.call("laminate_floor_02", 0.7, Color(1.15, 1.0, 0.86), 0.75)
		"tissu": m = local.call("poly_wool_herringbone", 2.2, c if teinte else Color(0.95, 0.94, 0.92), 1.0)
		"couette": m = local.call("rough_linen", 1.6, (c * 1.3) if teinte else Color(0.75, 0.72, 0.68), 1.0, 0.7)
		"drap": m = local.call("rough_linen", 2.0, Color(1.5, 1.28, 1.08), 1.0, 0.5)
		"plan": m = local.call("white_plaster_02", 1.3, Color(0.26, 0.26, 0.27), 0.45, 0.3)
		"cuir": m = Gfx.flat(Color(0.30, 0.13, 0.05), 0.42)
		"miroir": m = Gfx.flat(Color(0.93, 0.94, 0.94), 0.02, 1.0)
		"verre":
			var v := StandardMaterial3D.new()
			v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; v.albedo_color = Color(0.8, 0.92, 0.92, 0.13); v.roughness = 0.03
			m = v
		"led", "led_bleue", "tube", "image":
			var e := StandardMaterial3D.new()
			e.albedo_color = Color.BLACK; e.emission_enabled = true
			e.emission = {"led": Color(1, 0.84, 0.62), "led_bleue": Color(0.1, 0.35, 1), "tube": Color(0.95, 1, 1), "image": Color(0.06, 0.16, 0.26)}[nom]
			e.emission_energy_multiplier = {"led": 3.0, "led_bleue": 2.0, "tube": 5.0, "image": 1.0}[nom]
			m = e
	_cache[k] = m
	return m

static func _boite(n: Node3D, c: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new(); b.size = s
	var q := MeshInstance3D.new(); q.mesh = b; q.material_override = m; q.position = c; n.add_child(q); return q

static func _rond(n: Node3D, c: Vector3, r: float, h: float, m: Material, r2 := -1.0) -> MeshInstance3D:
	var b := CylinderMesh.new(); b.bottom_radius = r; b.top_radius = r if r2 < 0.0 else r2; b.height = h; b.radial_segments = 48
	var q := MeshInstance3D.new(); q.mesh = b; q.material_override = m; q.position = c; n.add_child(q); return q

static func _brille(c: Color, k: float) -> StandardMaterial3D:
	var e := StandardMaterial3D.new()
	e.albedo_color = c; e.emission_enabled = true; e.emission = c; e.emission_energy_multiplier = k
	return e

## Pièces faites de quelques volumes : tapis, cloisons, luminaires simples.
static func _maison(m: String, teinte: int) -> Node3D:
	var n := Node3D.new()
	var c: Color = Color(Foyer.TEINTES[teinte]) if teinte > 0 else Color("e9e6de")
	match m:
		"tapis", "tapis_grand", "tapis_rond":
			var t: StandardMaterial3D = Gfx.mat("curly_teddy_natural", 1.6, c.lightened(0.15) if teinte else Color(0.95, 0.93, 0.9), 1.0)
			var bord: StandardMaterial3D = Gfx.mat("curly_teddy_natural", 1.6, c.darkened(0.45), 1.0)
			if m == "tapis_rond": _rond(n, Vector3(0, 0.006, 0), 1.0, 0.012, bord); _rond(n, Vector3(0, 0.0075, 0), 0.93, 0.013, t)
			else:
				var s := Vector3(2.3, 0.012, 1.6) if m == "tapis" else Vector3(3.2, 0.012, 2.3)
				_boite(n, Vector3(0, 0.006, 0), s, bord); _boite(n, Vector3(0, 0.0075, 0), s - Vector3(0.14, -0.001, 0.14), t)
		"cloison": _boite(n, Vector3(0, 1.3, 0), Vector3(1.0, 2.6, 0.10), cover(["", 0, "", c.to_html(false)]))
		"cloison_basse":
			_boite(n, Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 0.14), cover(["", 0, "", c.to_html(false)])); _boite(n, Vector3(0, 1.015, 0), Vector3(1.0, 0.03, 0.18), _habille("chene", 0))
		"verriere":
			var f := Gfx.flat(Color(0.02, 0.021, 0.023), 0.45, 0.4)
			_boite(n, Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.10), cover(["", 0, "", c.to_html(false)]))
			for x: float in [-0.485, -0.165, 0.165, 0.485]: _boite(n, Vector3(x, 1.75, 0), Vector3(0.03, 1.7, 0.045), f)
			for y: float in [0.915, 1.75, 2.585]: _boite(n, Vector3(0, y, 0), Vector3(1.0, 0.03, 0.045), f)
			_boite(n, Vector3(0, 1.75, 0), Vector3(0.96, 1.66, 0.006), _habille("verre", 0))
		"plafonnier":
			_rond(n, Vector3(0, 0.045, 0), 0.20, 0.03, Gfx.flat(Color(0.8, 0.8, 0.8), 0.3, 0.6)); _rond(n, Vector3(0, 0.02, 0), 0.19, 0.04, _brille(Color(1, 0.93, 0.82), 3.2))
		"lampadaire":
			var k := Gfx.flat(Color(0.03, 0.03, 0.032), 0.4, 0.5)
			_rond(n, Vector3(0, 0.0125, 0), 0.15, 0.025, k); _rond(n, Vector3(0, 0.75, 0), 0.011, 1.5, k)
			var ab := _brille(Color(0.95, 0.80, 0.58), 1.4)
			ab.cull_mode = BaseMaterial3D.CULL_DISABLED
			_rond(n, Vector3(0, 1.52, 0), 0.22, 0.30, ab, 0.15)
		"neon_bleu", "neon_rouge":
			var q := _rond(n, Vector3(0, 0.03, 0.03), 0.013, 1.5, _brille(Color(0.10, 0.35, 1.0) if m == "neon_bleu" else Color(1.0, 0.06, 0.04), 7.0))
			q.rotation.z = PI * 0.5
			_boite(n, Vector3(0, 0.03, 0.008), Vector3(1.56, 0.05, 0.016), Gfx.flat(Color(0.05, 0.05, 0.055), 0.4))
	return n

const LAMPES := {"plafonnier": [-0.10, 2.1, 7.0, "fff0d8"], "modern_ceiling_lamp_01": [0.10, 2.0, 7.0, "ffdcae"], "hanging_industrial_lamp": [-0.05, 1.7, 5.5, "ffd9a6"], "Chandelier_03": [-0.12, 2.4, 8.0, "ffd09a"], "lantern_chandelier_01": [-0.08, 1.6, 6.0, "ffcf96"], "industrial_wall_lamp": [0.15, 0.8, 4.0, "ffd2a0"],
	"industrial_pipe_lamp": [0.30, 0.7, 3.5, "ffcb92"], "lampadaire": [1.55, 1.2, 5.0, "ffcf9c"], "desk_lamp_arm_01": [0.6, 0.6, 2.5, "ffe2bd"], "neon_bleu": [0.0, 1.0, 5.0, "3a6cff"], "neon_rouge": [0.0, 1.0, 5.0, "ff2a1c"]}

func spawn(rec: Array) -> Dictionary:
	if not Foyer.MEUBLES.has(rec[0]): return {}
	var n := model(rec[0], int(rec[5]))
	add_child(n)
	var o := {"n": n, "rec": rec, "box": bounds(n)}
	if Foyer.MEUBLES[rec[0]][3] == "p" and rec[2] < 0.0:
		var i := room_at(Vector3(rec[1], 0, rec[3]))
		rec[2] = (plan.pieces[i][5] if i >= 0 else 2.6) - o.box.size.y
	if LAMPES.has(rec[0]):
		var s: Array = LAMPES[rec[0]]
		var l := OmniLight3D.new()
		l.position = Vector3(0, s[0], 0.12 if Foyer.MEUBLES[rec[0]][3] == "m" else 0.0)
		l.light_energy = s[1] * {"jour": 0.45, "soir": 0.8, "pluie": 0.75, "nuit": 1.0}[when]; l.omni_range = s[2]; l.light_color = Color(s[3]); l.omni_attenuation = 1.1
		# un garage s'éclaire fort : dalles de néon, sol sombre
		var at := room_at(Vector3(rec[1], 0, rec[3]))
		if rec[0] == "plafonnier" and at >= 0 and plan.pieces[at][0] == "Garage": l.light_energy = maxf(l.light_energy, 1.5) * 1.9; l.omni_range = 10.0; l.light_color = Color(0.94, 0.97, 1.0)
		l.light_size = 0.12; l.light_specular = 0.45
		l.shadow_enabled = Gfx.level > 0 and s[1] >= 1.0
		l.shadow_bias = 0.04
		n.add_child(l)
	place(o)
	o.body = _body(n, o.box)
	o.body.set_meta("obj", o)
	objs.append(o)
	return o

func place(o: Dictionary) -> void:
	o.n.position = Vector3(o.rec[1], o.rec[2], o.rec[3])
	o.n.rotation.y = o.rec[4]

func remove(o: Dictionary) -> void:
	objs.erase(o)
	deco.objs.erase(o.rec)
	o.n.queue_free()

static func flat_item(m: String) -> bool: return m.begins_with("tapis")
## Emprise au sol [centre, demi-taille, cap] ; vide pour ce qui n'arrête pas le pas.
static func print_of(o: Dictionary) -> Array:
	var p: String = Foyer.MEUBLES[o.rec[0]][3]
	if p != "s" or flat_item(o.rec[0]) or o.rec[0] == "rideaux": return []
	return [Vector2(o.rec[1], o.rec[3]), Vector2(o.box.size.x, o.box.size.z) * 0.5, float(o.rec[4])]

static func _dans(q: Vector2, e: Array, r: float) -> bool:
	var l := (q - (e[0] as Vector2)).rotated(e[2])
	return absf(l.x) < e[1].x + r and absf(l.y) < e[1].y + r

## Peut-on se tenir là ?
func libre(p: Vector3, r := 0.24) -> bool:
	var q := Vector2(p.x, p.z)
	var ok := false
	for s in plan.pieces:
		if q.x > s[1] + r and q.x < s[3] - r and q.y > s[2] + r and q.y < s[4] - r: ok = true; break
	if not ok:
		for t in plan.trous:
			if not t[0] in ["porte", "baie"]: continue
			var u := absf(q.x - t[1]) if t[3] == "z" else absf(q.y - t[2])
			var v := absf(q.y - t[2]) if t[3] == "z" else absf(q.x - t[1])
			if u < t[4] * 0.5 - 0.17 and v < 0.08 + r + 0.02: ok = true; break
	if not ok: return false
	for o in objs:
		var e := print_of(o)
		if not e.is_empty() and _dans(q, e, r * 0.8): return false
	for c in cars: if _dans(q, c.rect, r): return false
	return true

## Un meuble tient-il à sa place ? Rend la gêne, ou "".
func gene(o: Dictionary) -> String:
	var c := Vector3(o.rec[1], 0, o.rec[3])
	if room_at(c) < 0: return "Hors de la pièce"
	var e := print_of(o)
	if e.is_empty(): return ""
	var i := room_at(c)
	var p: Array = plan.pieces[i]
	var pts := _coins(e, -0.03)
	for q in pts: if q.x < p[1] - 0.02 or q.x > p[3] + 0.02 or q.y < p[2] - 0.02 or q.y > p[4] + 0.02: return "Le meuble traverse le mur"
	for t in plan.trous:
		if t[0] in ["fenetre", "garage"]: continue
		if _dans(Vector2(t[1], t[2]), e, 0.45): return "Devant une porte"
	for x in objs:
		if x == o: continue
		var f := print_of(x)
		if not f.is_empty() and _croise(pts, _coins(f, -0.03)): return "Place déjà prise"
	for x in cars: if _croise(pts, _coins(x.rect, -0.05)): return "La voiture est là"
	return ""

static func _coins(e: Array, g: float) -> PackedVector2Array:
	var h: Vector2 = (e[1] as Vector2) + Vector2.ONE * g
	var o := PackedVector2Array()
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: o.append((e[0] as Vector2) + (h * s).rotated(-e[2]))
	return o

static func _croise(a: PackedVector2Array, b: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(a, b).is_empty()

# --- garage

func _garage() -> void:
	for c in cars: c.n.queue_free()
	cars.clear()
	var k := 0
	for e in Foyer.cars(id):
		if k >= plan.places.size(): break
		var s: Array = plan.places[k]
		var b := Build.from_dict(e.build)
		var v := CarView.new()
		add_child(v)
		v.setup(b)
		v.position = Vector3(s[0], 0, s[1])
		v.rotation.y = PI * 0.5 + s[2]      # le nez vers la porte du garage
		var h := Vector2(b.car().size.y, b.car().size.x) * 0.5
		for l: Light3D in v.find_children("*", "Light3D", true, false): l.visible = false
		cars.append({"n": v, "uid": e.uid, "nom": e.nom, "build": b, "rect": [Vector2(s[0], s[1]), h, 0.0]})
		k += 1

func tick(dt: float, p: Vector3) -> void:
	for d in portes:
		var near := Vector2(p.x, p.z).distance_to(d.p) < 1.25
		if near and d.a == 0.0:
			# le battant s'ouvre en s'éloignant de celui qui arrive
			var l: Vector3 = (d.n.get_parent() as Node3D).to_local(p)
			d.sens = 1.0 if l.z > 0.0 else -1.0
		d.a = move_toward(d.a, 1.0 if near else 0.0, dt * 2.6)
		d.n.rotation.y = smoothstep(0.0, 1.0, d.a) * 1.50 * d.get("sens", 1.0)
