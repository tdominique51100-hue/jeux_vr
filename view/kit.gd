class_name Kit
extends RefCounted
## Géométrie procédurale et matériaux partagés. Unités : mètre.
static var _mats := {}

static func mat(name: String) -> StandardMaterial3D:
	if _mats.has(name): return _mats[name]
	var m := StandardMaterial3D.new()
	var d: Array = {
		"alu": [Color(0.56, 0.57, 0.59), 0.7, 0.46], "fonte": [Color(0.23, 0.24, 0.26), 0.55, 0.62],
		"acier": [Color(0.80, 0.81, 0.83), 0.95, 0.22], "inox": [Color(0.62, 0.56, 0.50), 0.9, 0.32],
		"rouille": [Color(0.36, 0.22, 0.15), 0.45, 0.75], "noir": [Color(0.045, 0.047, 0.05), 0.1, 0.55],
		"caoutchouc": [Color(0.03, 0.03, 0.032), 0.0, 0.85], "plastique": [Color(0.09, 0.09, 0.10), 0.0, 0.48],
		"rouge": [Color(0.62, 0.04, 0.04), 0.25, 0.45], "bleu": [Color(0.05, 0.17, 0.48), 0.25, 0.4],
		"or": [Color(0.80, 0.58, 0.22), 0.9, 0.3], "cuivre": [Color(0.72, 0.38, 0.20), 0.95, 0.3],
		"orange": [Color(0.95, 0.38, 0.03), 0.0, 0.5], "blanc": [Color(0.88, 0.88, 0.86), 0.0, 0.35],
		"vert": [Color(0.10, 0.36, 0.16), 0.2, 0.45], "piston": [Color(0.74, 0.74, 0.75), 0.8, 0.3],
	}.get(name, [Color.MAGENTA, 0.0, 0.5])
	m.albedo_color = d[0]; m.metallic = d[1]; m.roughness = d[2]
	# grain de fonderie, de plastique et rouille : photos de matières réelles
	var tx: Array = {"alu": ["grey_plaster", 5.0, 0.55], "fonte": ["grey_plaster", 3.5, 0.9], "rouille": ["rust_coarse_01", 3.0, 0.8],
		"plastique": ["beige_wall_001", 7.0, 0.5], "noir": ["beige_wall_001", 7.0, 0.4], "caoutchouc": ["beige_wall_001", 9.0, 0.7],
		"rouge": ["beige_wall_001", 6.0, 0.8], "bleu": ["beige_wall_001", 6.0, 0.8], "inox": ["beige_wall_001", 5.0, 0.3]}.get(name, [])
	if not tx.is_empty():
		m.normal_enabled = true
		m.normal_texture = load("res://assets/tex/%s_nor.jpg" % tx[0])
		m.normal_scale = tx[2]
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * (tx[1] as float)
		if name in ["alu", "fonte"]:
			m.roughness_texture = load("res://assets/tex/grey_plaster_rough.jpg")
			m.roughness = d[2] * 1.45
		if name == "rouille":
			m.albedo_texture = load("res://assets/tex/rust_coarse_01_col.jpg")
			m.albedo_color = Color(0.85, 0.80, 0.78)
	_mats[name] = m
	return m

static func paint(c: Color, metallic := 0.35, rough := 0.28) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metallic; m.roughness = rough
	m.clearcoat_enabled = true
	m.clearcoat = 0.8
	m.clearcoat_roughness = 0.08
	return m

static func glow(c: Color, e := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e
	return m

static func add(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = material
	i.position = pos
	i.rotation = rot
	parent.add_child(i)
	return i

static func box(s: Vector3, bevel := -1.0) -> Mesh:
	if bevel < 0.0: bevel = minf(s.x, minf(s.y, s.z)) * 0.12
	var h := s * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.98)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var hv := [h.x, h.y, h.z]
	# faces
	for i in 3:
		for sg: float in [-1.0, 1.0]:
			var u: int = (i + 1) % 3
			var v: int = (i + 2) % 3
			var c: Vector3 = ax[i] * sg * hv[i]
			var uu: Vector3 = ax[u] * (hv[u] - b)
			var vv: Vector3 = ax[v] * (hv[v] - b)
			_quad(st, [c - uu - vv, c + uu - vv, c + uu + vv, c - uu + vv], ax[i] * sg)
	# arêtes
	for i in 3:
		var u: int = (i + 1) % 3
		var v: int = (i + 2) % 3
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var l: Vector3 = ax[i] * (hv[i] - b)
				var p1: Vector3 = ax[u] * su * hv[u] + ax[v] * sv * (hv[v] - b)
				var p2: Vector3 = ax[u] * su * (hv[u] - b) + ax[v] * sv * hv[v]
				_quad_n(st, [p1 - l, p1 + l, p2 + l, p2 - l], [ax[u] * su, ax[u] * su, ax[v] * sv, ax[v] * sv])
	# coins
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var n := Vector3(sx, sy, sz).normalized()
				var p := [Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b)), Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b)), Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)]
				_tri_n(st, p, [Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz)], n)
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)

static func _tri_n(st: SurfaceTool, p: Array, n: Array, face: Vector3) -> void:
	var o := [0, 1, 2]
	if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(face) > 0.0: o = [0, 2, 1]
	for i in o:
		st.set_normal(n[i])
		st.add_vertex(p[i])

static func _quad_n(st: SurfaceTool, p: Array, n: Array) -> void:
	var f: Vector3 = n[0] + n[2]
	_tri_n(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], f)
	_tri_n(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], f)

static func _quad(st: SurfaceTool, p: Array, n: Vector3) -> void:
	_tri(st, p[0], p[1], p[2], n)
	_tri(st, p[0], p[2], p[3], n)

static func cyl(r: float, len_: float, seg := 20, r2 := -1.0) -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = r if r2 < 0.0 else r2
	c.bottom_radius = r
	c.height = len_
	c.radial_segments = seg
	c.rings = 1
	return c

static func torus(r: float, t: float) -> Mesh:
	var m := TorusMesh.new()
	m.inner_radius = r - t
	m.outer_radius = r + t
	m.rings = 24
	m.ring_segments = 10
	return m

static func sphere(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r; m.height = r * 2.0
	m.radial_segments = 16; m.rings = 8
	return m

## Solide de révolution autour de Y. Profil : points (rayon, hauteur).
static func lathe(profile: Array, seg := 24) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var d := b - a
		var nr := Vector2(d.y, -d.x).normalized()
		if nr == Vector2.ZERO: continue
		for k in seg:
			var t0 := TAU * k / seg
			var t1 := TAU * (k + 1) / seg
			var c0 := Vector3(cos(t0), 0, sin(t0))
			var c1 := Vector3(cos(t1), 0, sin(t1))
			var up := Vector3.UP
			var v := [c0 * a.x + up * a.y, c1 * a.x + up * a.y, c1 * b.x + up * b.y, c0 * b.x + up * b.y]
			var n0 := c0 * nr.x + up * nr.y
			var n1 := c1 * nr.x + up * nr.y
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n0 if idx in [0, 3] else n1)
				st.add_vertex(v[idx])
	var m := st.commit()
	return m

## Tube lissé passant par des points.
static func tube(points: Array, r: float, seg := 10, r_end := -1.0) -> Mesh:
	var c := Curve3D.new()
	for i in points.size():
		var p: Vector3 = points[i]
		var prev: Vector3 = points[maxi(i - 1, 0)]
		var next: Vector3 = points[mini(i + 1, points.size() - 1)]
		var t := (next - prev) * 0.22
		c.add_point(p, -t, t)
	var n := maxi(points.size() * 5, 6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var l := c.get_baked_length()
	var rings := []
	var up := Vector3.UP
	for i in n + 1:
		var o := l * i / n
		var p := c.sample_baked(o, true)
		var q := c.sample_baked(minf(o + l * 0.01, l), true) - c.sample_baked(maxf(o - l * 0.01, 0.0), true)
		var dir := q.normalized() if q.length() > 1e-6 else Vector3.RIGHT
		if absf(dir.dot(up)) > 0.95: up = Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK
		var s := dir.cross(up).normalized()
		var u := s.cross(dir).normalized()
		up = u
		var rr := r if r_end < 0.0 else lerpf(r, r_end, float(i) / n)
		var ring := []
		for k in seg:
			var a := TAU * k / seg
			var nn := s * cos(a) + u * sin(a)
			ring.append([p + nn * rr, nn])
		rings.append(ring)
	for i in n:
		for k in seg:
			var k2 := (k + 1) % seg
			for w in [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i][k], rings[i + 1][k2], rings[i + 1][k]]:
				st.set_normal(w[1])
				st.add_vertex(w[0])
	return st.commit()

## Prisme extrudé selon X à partir d'un contour (Vector2 : z, y) convexe ou étoilé autour de 0.
static func prism(outline: PackedVector2Array, len_: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outline.size()
	var h := len_ * 0.5
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var A := Vector3(0, a.y, a.x)
		var B := Vector3(0, b.y, b.x)
		var X := Vector3(h, 0, 0)
		var nn := Vector3(0, (a.y + b.y), (a.x + b.x)).normalized()
		_quad(st, [A - X, B - X, B + X, A + X], nn)
		_tri(st, X, A + X, B + X, Vector3.RIGHT)
		_tri(st, -X, A - X, B - X, Vector3.LEFT)
	return st.commit()

## Environnement : photo HDR d'un vrai garage, ou ciel de jour pour la piste.
static func studio(parent: Node3D, dark := true) -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/hdri/%s.hdr" % ("autoshop_01" if dark else "kloofendal_48d_partly_cloudy_puresky"))
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.5 if dark else 1.7
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.tonemap_exposure = 1.25 if dark else 0.9
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_bloom = 0.02
	e.glow_hdr_threshold = 1.2
	we.environment = e
	parent.add_child(we)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-62, 32, 0) if dark else Vector3(-48, 60, 0)
	l.light_energy = 0.75 if dark else 1.5
	l.light_color = Color(1.0, 0.97, 0.92)
	l.shadow_enabled = true
	l.shadow_blur = 2.0
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	l.directional_shadow_max_distance = 9.0 if dark else 60.0
	parent.add_child(l)
	if dark:
		var f := DirectionalLight3D.new()
		f.rotation_degrees = Vector3(-18, -28, 0)
		f.light_energy = 0.4
		f.light_color = Color(0.85, 0.92, 1.0)
		parent.add_child(f)

const FLOOR_SHADER := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rou : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wp.xz * 0.42;
	ALBEDO = texture(col, uv).rgb * vec3(0.78, 0.82, 0.80);
	NORMAL_MAP = texture(nor, uv).rgb;
	ROUGHNESS = texture(rou, uv).g * 0.75;
	SPECULAR = 0.5;
	ALPHA = 1.0 - smoothstep(3.2, 6.5, length(wp.xz));
}"""

static func scan(parent: Node3D, id: String, pos: Vector3, yaw := 0.0, k := 1.0) -> Node3D:
	var n: Node3D = (load("res://assets/models/%s/%s_1k.gltf" % [id, id]) as PackedScene).instantiate()
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * k
	parent.add_child(n)
	return n

## Sol béton fondu dans la photo du garage, et matériel d'atelier scanné.
static func garage(parent: Node3D) -> void:
	var sh := Shader.new()
	sh.code = FLOOR_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", load("res://assets/tex/hangar_concrete_floor_col.jpg"))
	m.set_shader_parameter("nor", load("res://assets/tex/hangar_concrete_floor_nor.jpg"))
	m.set_shader_parameter("rou", load("res://assets/tex/hangar_concrete_floor_rough.jpg"))
	var pl := PlaneMesh.new()
	pl.size = Vector2(14, 14)
	add(parent, pl, m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scan(parent, "metal_tool_chest", Vector3(-2.9, 0, -2.7), 0.35)
	scan(parent, "metal_toolbox", Vector3(-1.75, 0, -2.75), 0.9)
	scan(parent, "portable_welding_cart", Vector3(2.9, 0, -2.6), -0.7)
	scan(parent, "drill_press_01", Vector3(1.75, 0, -3.3), -0.2)
	scan(parent, "old_tyre", Vector3(3.7, 0, -1.3), 0.4)
	scan(parent, "korean_fire_extinguisher_01", Vector3(-3.9, 0, -1.7), 0.5)

## Fusionne les maillages fixes d'un nœud par matériau, pour limiter les appels de dessin.
## `keep` : maillages animés à laisser seuls ; `shell` : liste à tenir à jour.
static func merge(n: Node3D, keep: Array, shell: Array) -> void:
	var groups := {}
	for c in n.get_children():
		if not c is MeshInstance3D or c in keep or c.get_child_count() > 0 or c.has_meta("solo"): continue
		var k := [c.material_override, c in shell]
		if not groups.has(k): groups[k] = []
		groups[k].append(c)
	for k in groups:
		var g: Array = groups[k]
		if g.size() < 2: continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c: MeshInstance3D in g:
			for s in c.mesh.get_surface_count(): _append(st, c.mesh, s, c.transform)
			shell.erase(c)
			n.remove_child(c)
			c.free()
		var i := add(n, st.commit(), k[0])
		if k[1]: shell.append(i)

## Ajoute seulement positions et normales : les formats de sommets diffèrent selon les maillages.
static func _append(st: SurfaceTool, mesh: Mesh, s: int, t: Transform3D) -> void:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx = a[Mesh.ARRAY_INDEX]
	var nb := t.basis.inverse().transposed()
	if idx == null or idx.is_empty():
		for i in v.size():
			st.set_normal((nb * n[i]).normalized())
			st.add_vertex(t * v[i])
	else:
		for i in idx:
			st.set_normal((nb * n[i]).normalized())
			st.add_vertex(t * v[i])

## Support de moteur sur roulettes, hauteur donnée sous l'axe du vilebrequin.
static func stand(parent: Node3D, length: float, height: float) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	var x := length * 0.5 + 0.10
	add(n, box(Vector3(0.09, height + 0.1, 0.09), 0.012), mat("rouge"), Vector3(x + 0.09, (height + 0.1) * 0.5, 0))
	add(n, box(Vector3(0.05, 0.22, 0.22), 0.012), mat("noir"), Vector3(x + 0.02, height, 0))
	for z: float in [-0.32, 0.32]:
		add(n, box(Vector3(length + 0.75, 0.06, 0.07), 0.01), mat("rouge"), Vector3(-0.05, 0.09, z))
		for xx: float in [-length * 0.5 - 0.35, length * 0.5 + 0.25]: add(n, cyl(0.045, 0.03, 18), mat("noir"), Vector3(xx, 0.045, z), Vector3(PI / 2, 0, 0))
	add(n, box(Vector3(0.08, 0.06, 0.70), 0.01), mat("rouge"), Vector3(x + 0.09, 0.09, 0))
	return n

