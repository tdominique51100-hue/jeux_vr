class_name Rue
extends Node3D
## Vie de la rue : enseignes et plaques écrites, mobilier urbain, tramway et passants.
var c: Cite
var v: Ville
var signs: Dictionary
var plates: Dictionary
var tex: Texture2D
var labels: Array = []
var fonts: Array = []
var trams: Array = []          ## {line, s, v, wait, next, rake}
var rakes: Array = []          ## rames affichées : {node, mods, mat, car}
var lines: Array = []          ## {p, cum, stops}
var peds: Array = []
var flock: Array = []          ## un MultiMesh par silhouette
var _night := false
var far := 72.0               ## rayon peuplé de passants
const HUES := ["c4122f", "1d5fa8", "e07a12", "5a2d82", "0e8a5f", "d3a511", "b0267a", "2a9fb8"]
const MOD := 6.5
const WALK := {"primary": 2.6, "secondary": 2.4, "tertiary": 2.1, "unclassified": 1.8, "residential": 1.7, "living_street": 1.2, "pedestrian": 0.0}
const TXT := {1: "ffffff", 2: "ffffff", 3: "f6e3b4", 4: "f4ead2"}
const DEV := ["101113", "12301f", "4a0c10", "0f1d3c", "c9c2b2", "3a2415", "47494c", "173c41", "b8ab90", "2c1020"]

func setup(city: Cite) -> void:
	c = city; v = c.v; c_when = c.when
	_night = c.when in ["nuit", "soir"]
	signs = v.table("enseignes"); plates = v.table("plaques")
	tex = load("res://assets/reims/panneaux.png")
	var f: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	for k in [[0.0, 0.0, 0], [0.5, 0.0, 2], [0.0, 0.22, 0], [-0.3, 0.0, 6], [0.9, 0.0, 0]]:
		var g := FontVariation.new()
		g.base_font = f; g.variation_embolden = k[0]
		g.variation_transform = Transform2D(Vector2(1, 0), Vector2(k[1], 1), Vector2.ZERO)
		g.spacing_glyph = k[2]
		fonts.append(g)
	for i in (80 if Gfx.on else 26):
		var l := Label3D.new()
		l.visible = false; l.shaded = not _night; l.double_sided = false
		l.font_size = 64; l.outline_size = 0
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		add_child(l); labels.append(l)
	_trams(); _people()

# --- enseignes et plaques

func _hue(s: Array) -> Color:
	var h: int = absi(hash(s[6]))
	return Color({1: "0b6b35", 2: "12305e"}.get(int(s[7]), DEV[h % DEV.size()]))

## Caissons et plaques émaillées d'une tuile : un seul MultiMesh, teinté par instance.
func place(n: Node3D, t: Dictionary) -> void:
	var key := "%d_%d" % [t.k.x, t.k.y]
	var a: Array = signs.get(key, [])
	var b: Array = plates.get(key, [])
	if a.is_empty() and b.is_empty(): return
	t.texts = []
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Kit.box(Vector3.ONE, 0.0)
	var cross := a.filter(func(s): return int(s[7]) == 1)
	mm.instance_count = a.size() + b.size()
	var i := 0
	for s: Array in a:
		var w := Vector3(s[0], Relief.h(Vector2(-s[0], s[1])) + s[2], s[1])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, s[3]).scaled_local(Vector3(s[4], s[5], 0.16)), w - t.o))
		var hue := _hue(s)
		mm.set_instance_color(i, hue)
		var ink := Color(TXT.get(int(s[7]), "ffffff")) if hue.get_luminance() < 0.45 else Color("1c1a18")
		t.texts.append([Vector2(s[0], s[1]), w + Basis(Vector3.UP, s[3]) * Vector3(0, 0, 0.09), s[3], s[6], s[4] * 0.93, s[5] * 0.66, ink, 0 if int(s[7]) in [1, 2] else absi(hash(s[6])) % 5])
		i += 1
	for s: Array in b:
		var stop: bool = (s[4] as String).begins_with("#")
		var nm: String = (s[4] as String).trim_prefix("#")
		var wd := clampf(nm.length() * 0.052 + 0.16, 0.42, 1.25) * (1.6 if stop else 1.0)
		var w := Vector3(s[0], Relief.h(Vector2(-s[0], s[1])) + s[2], s[1])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, s[3]).scaled_local(Vector3(wd, 0.34 if not stop else 0.30, 0.03)), w - t.o))
		mm.set_instance_color(i, Color(0.02, 0.075, 0.26) if not stop else Color(0.10, 0.10, 0.11))
		t.texts.append([Vector2(s[0], s[1]), w + Basis(Vector3.UP, s[3]) * Vector3(0, 0, 0.022), s[3], nm, wd * 0.90, 0.17, Color.WHITE, 0])
		i += 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.35
	if _night: m.emission_enabled = true; m.emission = Color(1.0, 0.85, 0.65); m.emission_energy_multiplier = 0.10
	mi.material_override = m
	mi.visibility_range_end = 260.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	for s: Array in cross:       # croix de pharmacie en drapeau
		var q := MeshInstance3D.new()
		q.mesh = plate(11, 0.85)
		q.material_override = ink_mat(true)
		q.position = Vector3(s[0], Relief.h(Vector2(-s[0], s[1])) + s[2] + 0.95, s[1]) - t.o + Basis(Vector3.UP, s[3]) * Vector3(s[4] * 0.5 - 0.2, 0, 0.55)
		q.rotation.y = s[3]
		q.visibility_range_end = 220.0
		n.add_child(q)

static var c_when := "jour"
static var _ink := {}
static func ink_mat(lit := false) -> StandardMaterial3D:
	if _ink.has(lit): return _ink[lit]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/reims/panneaux.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.4
	if lit:
		m.emission_enabled = true; m.emission_texture = m.albedo_texture; m.emission_energy_multiplier = 1.2; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink[lit] = m
	return m

## Face imprimée d'un panneau, tournée vers +x.
static func plate(k: int, s: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := Vector2(k % 4, k / 4) / Vector2(4, 3)
	var d := Vector2(0.25, 1.0 / 3.0)
	for q in [[-1, -1], [-1, 1], [1, 1], [-1, -1], [1, 1], [1, -1]]:
		st.set_normal(Vector3.RIGHT)
		st.set_uv(u + d * (Vector2(-q[0], -q[1]) * 0.496 + Vector2(0.5, 0.5)))
		st.add_vertex(Vector3(0, q[1], q[0]) * s * 0.5)
	return st.commit()

func near() -> void:
	var o := []
	var q := c.here
	var r := 110.0 if Gfx.on else 62.0
	var k := v.key(q)
	for i in range(-1, 2):
		for j in range(-1, 2):
			for x: Array in c.tiles.get(k + Vector2i(i, j), {}).get("texts", []):
				var d: float = x[0].distance_to(q)
				if d < r: o.append([d, x])
	o.sort_custom(func(a, b): return a[0] < b[0])
	o.resize(mini(o.size(), labels.size()))
	var keep := {}
	for x in o: keep[x[1][1]] = x[1]
	var idle := []
	for l: Label3D in labels:
		if l.visible and keep.has(l.position): keep.erase(l.position)
		else: l.visible = false; idle.append(l)
	for p in keep:
		var x: Array = keep[p]
		var l: Label3D = idle.pop_back()
		var f: Font = fonts[x[7]]
		var w := f.get_string_size(x[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		l.font = f; l.text = x[3]; l.position = x[1]; l.rotation.y = x[2]; l.modulate = x[6]
		l.pixel_size = minf(x[5] / 46.0, x[4] / maxf(w, 1.0))
		l.visible = true

# --- mobilier

static func part(id: String) -> Array:
	var st := SurfaceTool.new()
	var out := []
	var put := func(parts: Array, mat: Material):
		st.clear()
		for p in parts: st.append_from(p[0], 0, p[1])
		out.append_array([st.commit(), mat])
	var T := func(x: float, y: float, z: float, b := Basis()) -> Transform3D: return Transform3D(b, Vector3(x, y, z))
	var B := func(x: float, y: float, z: float) -> Mesh: return Kit.box(Vector3(x, y, z), 0.0)
	var steel := Gfx.flat(Color(0.42, 0.44, 0.45), 0.4, 0.7)
	var dark := Gfx.flat(Color(0.055, 0.06, 0.065), 0.5, 0.2)
	if id.begins_with("panneau"):
		var k := int(id.trim_prefix("panneau"))
		var s: float = {0: 0.95, 3: 0.70, 2: 0.60, 4: 0.60, 8: 0.80, 9: 0.95}.get(k, 0.72)
		var y := 2.45 if k != 0 else 2.55
		put.call([[Geo.cyl(0.03, y + 0.1, 6), T.call(-0.05, (y + 0.1) * 0.5, 0)]], steel)
		put.call([[plate(k, s), T.call(0.0, y, 0)]], ink_mat())
		var back := [[Geo.cyl(s * 0.46, 0.015, 3 if k == 9 else 14), T.call(-0.012, y + (0.10 if k == 9 else 0.0), 0, Basis(Vector3(0, 0, 1), PI / 2) * Basis(Vector3.UP, PI if k == 9 else 0.0))]] if k in [1, 5, 6, 8, 9] else [[B.call(0.015, s * 0.94, s * 0.94), T.call(-0.012, y, 0)]]
		put.call(back, steel)
		return out
	match id:
		"lanterne":      # candélabre à lanterne du centre ancien
			put.call([[Geo.lathe(PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.17, 0.18), Vector2(0.12, 0.26), Vector2(0.13, 0.75), Vector2(0.075, 0.90), Vector2(0.055, 2.2), Vector2(0.075, 2.26), Vector2(0.05, 2.34), Vector2(0.042, 3.75), Vector2(0.10, 3.85), Vector2(0.16, 3.92)]), 12), T.call(0, 0, 0)], [Geo.cyl(0.27, 0.05, 6, 0.27), T.call(0, 4.46, 0)], [Geo.cyl(0.26, 0.20, 6, 0.05), T.call(0, 4.57, 0)], [Geo.sphere(0.04), T.call(0, 4.72, 0)], [B.call(0.5, 0.03, 0.03), T.call(0, 3.5, 0)]], Gfx.flat(Color(0.035, 0.05, 0.045), 0.45, 0.3))
			put.call([[Geo.cyl(0.14, 0.50, 6, 0.24), T.call(0, 4.18, 0)]], Kit.glow(Color(1.0, 0.78, 0.50), 5.0) if c_when in ["nuit", "soir"] else Gfx.flat(Color(0.66, 0.67, 0.64), 0.15))
		"poubelle":
			put.call([[Geo.cyl(0.21, 0.72, 14, 0.24), T.call(0, 0.52, 0)], [Geo.cyl(0.03, 1.1, 6), T.call(0.24, 0.55, 0)]], Gfx.flat(Color(0.09, 0.13, 0.12), 0.5, 0.3))
			put.call([[Geo.torus(0.235, 0.022, 16, 6), T.call(0, 0.89, 0)]], steel)
		"incendie": put.call([[Geo.cyl(0.085, 0.72, 12), T.call(0, 0.36, 0)], [Geo.sphere(0.10), T.call(0, 0.74, 0)], [Geo.cyl(0.06, 0.30, 10), T.call(0, 0.50, 0, Basis(Vector3.RIGHT, PI / 2))], [Geo.cyl(0.13, 0.05, 12), T.call(0, 0.03, 0)]], Gfx.flat(Color(0.58, 0.02, 0.025), 0.4))
		"arceaux":
			var arc := []
			for i in 3:
				var z := (i - 1) * 0.9
				arc.append([Geo.tube([Vector3(-0.38, 0, z), Vector3(-0.38, 0.70, z), Vector3(-0.28, 0.80, z), Vector3(0.28, 0.80, z), Vector3(0.38, 0.70, z), Vector3(0.38, 0, z)], 0.024, 6), T.call(0, 0, 0)])
			put.call(arc, steel)
			var bike := []
			var tyre := []
			for z: float in [-0.78, 0.22]:
				var P := func(x: float, y: float) -> Vector3: return Vector3(x, y, z + 0.1)
				for e in [[-0.52, 0.34, -0.38, 0.86], [-0.40, 0.76, 0.14, 0.80], [-0.42, 0.68, 0.02, 0.30], [0.02, 0.30, 0.17, 0.92], [0.02, 0.30, 0.50, 0.34], [0.50, 0.34, 0.13, 0.78]]:
					var a: Vector3 = P.call(e[0], e[1])
					var b: Vector3 = P.call(e[2], e[3])
					bike.append([Geo.cyl(0.015, a.distance_to(b), 5), Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5)])
				tyre.append([B.call(0.24, 0.05, 0.13), Transform3D(Basis(), P.call(0.18, 0.95))])
				tyre.append([B.call(0.04, 0.03, 0.52), Transform3D(Basis(), P.call(-0.36, 0.98))])
				for x in [-0.52, 0.50]: tyre.append([Geo.torus(0.325, 0.020, 20, 5), Transform3D(Basis(Vector3.RIGHT, PI / 2), P.call(x, 0.34))])
			put.call(bike, Gfx.flat(Color(0.10, 0.22, 0.30), 0.3, 0.4))
			put.call(tyre, dark)
		"lettres":
			put.call([[B.call(0.38, 0.62, 0.52), T.call(0, 1.12, 0)], [B.call(0.30, 0.82, 0.10), T.call(0, 0.41, 0)]], Gfx.flat(Color(0.86, 0.58, 0.01), 0.35))
			put.call([[B.call(0.02, 0.05, 0.36), T.call(-0.19, 1.27, 0)], [B.call(0.012, 0.20, 0.24), T.call(-0.192, 1.02, 0)]], Gfx.flat(Color(0.03, 0.06, 0.20), 0.4))
		"tri":
			for i in 3: put.call([[Geo.cyl(0.62, 1.35, 16, 0.56), T.call(0, 0.70, (i - 1) * 1.45)], [Geo.cyl(0.56, 0.28, 16, 0.22), T.call(0, 1.50, (i - 1) * 1.45)], [B.call(0.05, 0.16, 0.34), T.call(-0.58, 1.20, (i - 1) * 1.45)]], Gfx.flat([Color(0.04, 0.20, 0.10), Color(0.62, 0.46, 0.03), Color(0.05, 0.12, 0.28)][i], 0.6))
		"recharge":
			put.call([[B.call(0.30, 1.55, 0.42), T.call(0, 0.78, 0)]], Gfx.flat(Color(0.80, 0.81, 0.80), 0.35))
			put.call([[B.call(0.02, 0.24, 0.28), T.call(-0.155, 1.30, 0)], [Geo.tube([Vector3(-0.1, 1.0, 0.22), Vector3(-0.15, 0.5, 0.34), Vector3(-0.1, 0.8, 0.26)], 0.018, 5), T.call(0, 0, 0)]], dark)
			put.call([[B.call(0.31, 0.05, 0.43), T.call(0, 1.50, 0)]], Kit.glow(Color(0.1, 0.9, 0.35), 1.5))
		"bloc": put.call([[Kit.box(Vector3(0.55, 0.50, 0.9), 0.04), T.call(0, 0.25, 0)]], Gfx.flat(Color(0.50, 0.48, 0.44), 0.9))
		"terrasse":
			put.call([[Geo.cyl(0.33, 0.025, 18), T.call(0, 0.73, 0)], [Geo.cyl(0.025, 0.72, 6), T.call(0, 0.36, 0)], [Geo.cyl(0.20, 0.02, 12), T.call(0, 0.01, 0)]], dark)
			var ch := []
			var leg := []
			for s in [-1.0, 1.0]:
				ch.append([B.call(0.40, 0.03, 0.40), T.call(0, 0.45, s * 0.58)]); ch.append([B.call(0.38, 0.36, 0.03), T.call(0, 0.70, s * 0.78)])
				for x in [-0.17, 0.17]: for z in [-0.17, 0.19]: leg.append([B.call(0.022, 0.45 if z * s < 0.0 else 0.85, 0.022), T.call(x, 0.22 if z * s < 0.0 else 0.43, s * 0.58 + z * 1.0)])
			put.call(ch, Gfx.flat(Color(0.34, 0.10, 0.06), 0.6))
			put.call(leg, dark)
	return out

# --- tramway

func _trams() -> void:
	for i in 2:
		var p := v.blob("tram%d" % i).to_vector2_array()
		if p.size() < 2: continue
		var cum := PackedFloat32Array([0.0])
		for k in range(1, p.size()): cum.append(cum[k - 1] + p[k].distance_to(p[k - 1]))
		var l := {"p": p, "cum": cum, "stops": v.table("arrets%d" % i), "len": cum[cum.size() - 1]}
		lines.append(l)
		var n := int(l.len / 1000.0)
		for k in n: trams.append({"l": l, "s": 60.0 + (l.len - 80.0) * k / n, "v": 8.0, "wait": 0.0, "done": -1.0, "rake": null})
	for i in (3 if Gfx.on else 2): rakes.append(_rake())

func _rake() -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	n.visible = false
	var m := ShaderMaterial.new()
	m.shader = load("res://view/tram.gdshader")
	m.set_shader_parameter("night", {"nuit": 1.0, "soir": 0.6}.get(c.when, 0.0))
	var mods := []
	for i in 5:
		var g := Node3D.new()
		n.add_child(g)
		var b := Kit.add(g, _hull(i == 0 or i == 4), m)
		if i == 4: b.rotation.y = PI
		Kit.add(g, Kit.box(Vector3(3.4, 0.32, 1.7), 0.05), Gfx.flat(Color(0.62, 0.63, 0.62), 0.5), Vector3(0.4, 3.36, 0))
		if i < 4: Kit.add(g, Kit.box(Vector3(0.5, 2.7, 2.1), 0.0), Gfx.flat(Color(0.03, 0.03, 0.03), 0.9), Vector3(MOD * 0.5, 1.75, 0))
		if i in [0, 2, 4]: for x in [-0.9, 0.9]: for z in [-0.72, 0.72]: Kit.add(g, Geo.cyl(0.29, 0.13, 16), Gfx.flat(Color(0.10, 0.10, 0.10), 0.5, 0.6), Vector3(x, 0.29, z), Vector3(PI / 2, 0, 0))
		mods.append(g)
	return {"node": n, "mods": mods, "mat": m, "tram": null, "cars": mods.map(func(g): return {"car": g, "tram": true, "at": Vector2(1e6, 1e6), "yaw": 0.0, "half": Vector2(MOD * 0.5 - 0.05, 1.2), "vel": Vector2.ZERO})}

static var _shell := {}
## Caisse du tramway ; le nez s'évase vers le haut comme une flûte à champagne.
static func _hull(nose: bool) -> ArrayMesh:
	if _shell.has(nose): return _shell[nose]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := MOD - 0.3
	var xs := [0.0, 0.06, 0.18, 0.38, 0.65, 1.0, 1.4, 1.9, 2.6, 4.0, L] if nose else [0.0, 2.0, 4.0, L]
	var N := 22
	for i in xs.size():
		var x: float = xs[i]
		var k := clampf(x / 1.9, 0.0, 1.0) if nose else 1.0
		var w := 1.2 * (0.60 + 0.40 * sqrt(1.0 - pow(1.0 - k, 2.2)))
		var top := lerpf(1.05, 3.28, pow(k, 0.62))
		for j in N + 1:
			var a := PI * j / N             # d'un bas de caisse à l'autre en passant par le toit
			var z := -cos(a)
			var y := sin(a)
			var e := 0.34
			var P := Vector2(signf(z) * pow(absf(z), e), pow(y, e))
			var yy := 0.28 + (top - 0.28) * P.y
			st.set_smooth_group(0)
			st.set_uv(Vector2(x, yy)); st.set_uv2(Vector2(0.0 if nose else 1.0, 0))
			st.add_vertex(Vector3(x - L * 0.5, yy, P.x * w * (0.93 + 0.07 * smoothstep(0.28, 1.1, yy))))
	for i in xs.size() - 1:
		for j in N:
			var a := i * (N + 1) + j
			for q in [a, a + N + 1, a + 1, a + 1, a + N + 1, a + N + 2]: st.add_index(q)
	for j in range(1, N - 1): for q in [0, j, j + 1]: st.add_index(q)
	st.generate_normals()
	_shell[nose] = st.commit()
	return _shell[nose]

static func _at(l: Dictionary, s: float) -> Vector2:
	s = clampf(s, 0.0, l.len)
	var k := clampi((l.cum as PackedFloat32Array).bsearch(s), 1, l.p.size() - 1)
	return (l.p[k - 1] as Vector2).lerp(l.p[k], (s - l.cum[k - 1]) / maxf(l.cum[k] - l.cum[k - 1], 0.001))

func _run(dt: float) -> void:
	for t in trams:
		var l: Dictionary = t.l
		var want := 11.0
		if t.wait > 0.0: t.wait -= dt; want = 0.0
		else:
			for q: Array in l.stops:
				var d: float = q[0] + 14.0 - t.s
				if d < -2.0 or d > 90.0 or t.done == q[0]: continue
				want = minf(want, sqrt(maxf(2.0 * 1.1 * (d - 0.3), 0.0)))
				if d < 0.6: t.wait = 14.0; t.done = q[0]
		var head := _at(l, t.s)
		var away := head.distance_to(c.here)
		if away < 220.0:
			var f := (_at(l, t.s + 2.0) - head).normalized()
			# la courbe se prend au pas ; le rail est partagé avec les voitures
			want = minf(want, 11.0 / (1.0 + 9.0 * absf(f.angle_to((_at(l, t.s + 16.0) - _at(l, t.s + 14.0)).normalized()))))
			for o in c.cars + c.parked.filter(func(p): return p.get("hit", 0.0) > 0.0 or c.knocked.has(p.get("home", Vector2.INF))) + [{"at": c.here, "half": Vector2(2.1, 0.9)}]:
				if o.at.distance_squared_to(head) > 1600.0: continue
				for g in range(0, 32, 3):
					if _at(l, t.s + g).distance_to(o.at) < 2.3: want = minf(want, sqrt(maxf(2.0 * 2.2 * (g - 4.0), 0.0))); break
		for o in trams: if o != t and o.l == l and o.s > t.s and o.s - t.s < 75.0: want = minf(want, sqrt(maxf(2.2 * (o.s - t.s - 45.0), 0.0)))
		t.v = move_toward(t.v, want, (1.1 if want > t.v else 2.6) * dt)
		t.s += t.v * dt
		if t.s > l.len - 2.0: t.s = 36.0; t.done = -1.0
		if t.rake != null and away > 420.0: t.rake.tram = null; t.rake.node.visible = false; t.rake = null
		elif t.rake == null and away < 380.0:
			for r in rakes:
				if r.tram != null: continue
				r.tram = t; t.rake = r; r.node.visible = true
				r.mat.set_shader_parameter("teinte", Color(HUES[trams.find(t) % HUES.size()]))
				break
		if t.rake != null: _pose(t)

func _pose(t: Dictionary) -> void:
	var s: float = t.s
	for i in 5:
		var a := _at(t.l, s - 1.0 - i * MOD)
		var b := _at(t.l, s - MOD + 1.0 - i * MOD)
		var m := (a + b) * 0.5
		var d := (a - b).normalized()
		var ya := Relief.h(Vector2(-a.x, a.y))
		var yb := Relief.h(Vector2(-b.x, b.y))
		var x := Vector3(-d.x, (yb - ya) / maxf(a.distance_to(b), 0.1), -d.y).normalized()
		var z := x.cross(Vector3.UP).normalized()
		t.rake.mods[i].transform = Transform3D(Basis(x, z.cross(x), z), Vector3(m.x, (ya + yb) * 0.5 + 0.12, m.y))
		var o: Dictionary = t.rake.cars[i]
		o.at = m; o.yaw = Cite._yaw(d); o.vel = d * t.v

func hulls(q: Vector2, r: float) -> Array:
	var o := []
	for k in rakes:
		if k.tram == null: continue
		for x in k.cars: if x.at.distance_to(q) < r + 2.0: o.append([x.at, x.yaw, x.half, x.vel, x])
	return o

## Ce que la circulation doit éviter : rames et passants descendus sur la chaussée.
func around(q: Vector2) -> Array:
	var o := []
	for h in hulls(q, 40.0): o.append(h[4])
	for p in peds: if p.low and p.at.distance_squared_to(q) < 900.0: o.append(p)
	return o

# --- passants

func _people() -> void:
	var raw := FileAccess.get_file_as_bytes("res://assets/reims/pietons.bin")
	if raw.size() < 8: return
	var b := raw.slice(4).decompress(raw.decode_s32(0), FileAccess.COMPRESSION_ZSTD)
	var at := 4
	var want := 24
	far = 110.0 if Gfx.on else 72.0
	if Gfx.on: want = [24, 40, 64, 90][Gfx.level]
	if c.when in ["nuit", "pluie"]: want /= 2
	for i in b.decode_s32(0):
		var nv := b.decode_s32(at)
		var ni := b.decode_s32(at + 4)
		at += 8
		var r := []
		for n: int in [nv * 12, nv * 8, ni * 4, nv * 34 * 8]: r.append(b.slice(at, at + n)); at += n
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Ville.mesh(r[0].to_vector3_array(), r[1].to_vector2_array(), PackedVector2Array(), r[2].to_int32_array())
		mm.instance_count = want
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = load("res://view/pieton.gdshader")
		m.set_shader_parameter("poses", ImageTexture.create_from_image(Image.create_from_data(nv, 34, false, Image.FORMAT_RGBAH, r[3])))
		mi.material_override = m
		mi.custom_aabb = AABB(Vector3(-5000, -400, -5000), Vector3(10000, 800, 10000))
		if not Gfx.on: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		flock.append(mm)
	for i in want: peds.append({"e": -1, "at": Vector2(1e6, 1e6), "half": Vector2(0.3, 0.3), "yaw": 0.0, "f": Vector2.RIGHT, "ph": randf(), "go": 0.0, "k": i % flock.size(), "seed": randf(), "fat": randf_range(0.94, 1.12), "pace": randf_range(1.05, 1.55), "low": false, "flee": 0.0, "y": 0.0})

func _walkable(e: int) -> bool: return WALK.has(v.kind(e))
## Place d'un passant sur le trottoir, du côté side, à la distance s dans le sens dir.
func _foot(e: int, s: float, dir: int, side: float) -> Vector2:
	var a := v.along(e, s, dir)
	var o: float = v.width(e) * 0.5 + WALK[v.kind(e)] * 0.55
	if v.kind(e) == "pedestrian": o = 5.4 if _railed(e) else o * 0.5
	return a[0] + Vector2(-a[1].y, a[1].x) * side * o

func _born(p: Dictionary, first: bool) -> void:
	p.e = -1; p.at = Vector2(1e6, 1e6)
	var q := c.here + Vector2.from_angle(randf() * TAU) * (randf_range(12.0, far) if first else randf_range(far * 0.62, far * 1.05))
	var n := v.nearest(q, _walkable, 25.0)
	if n.is_empty() or v.len_[n.e] < 8.0: return
	p.dir = 1 if randf() < 0.5 else -1
	p.side = 1.0 if randf() < 0.5 else -1.0
	p.s = n.s if p.dir > 0 else v.len_[n.e] - n.s
	var at := _foot(n.e, p.s, p.dir, p.side)
	if at.distance_to(c.here) < 10.0 or not Cite.raised(c.ground(at)) or not c.walls(at, 0.35).is_empty() or not c.posts(at, 0.4).is_empty(): return
	p.e = n.e; p.at = at; p.f = v.along(n.e, p.s, p.dir)[1]; p.flee = 0.0; p.low = false
	p.y = Relief.h(Vector2(-at.x, at.y)) + 0.11

func _turn(p: Dictionary) -> void:
	var node: int = v.e_i[p.e * 7 + (1 if p.dir > 0 else 0)]
	var best := []
	for q in v.out_[node] + _into(node):
		if q[0] == p.e or not _walkable(q[0]) or v.len_[q[0]] < 6.0: continue
		for sd in [-1.0, 1.0]:
			var d := _foot(q[0], minf(v.width(p.e) * 0.5 + 2.0, v.len_[q[0]] * 0.5), q[1], sd).distance_to(p.at) + randf() * 9.0
			if best.is_empty() or d < best[0]: best = [d, q[0], q[1], sd]
	if best.is_empty(): p.dir = -p.dir; p.side = -p.side; p.s = 0.5; return
	p.s = minf(v.width(p.e) * 0.5 + 2.0, v.len_[best[1]] * 0.5); p.e = best[1]; p.dir = best[2]; p.side = best[3]

var _rail := {}
## Rue piétonne parcourue par le tramway : on marche le long des façades.
func _railed(e: int) -> bool:
	if not _rail.has(e):
		var q: Vector2 = v.along(e, v.len_[e] * 0.5)[0]
		_rail[e] = lines.any(func(l): return Array(l.p).any(func(p): return p.distance_squared_to(q) < 900.0))
	return _rail[e]

var _in := {}
## Rues à sens unique qui arrivent au carrefour : un piéton peut les remonter.
func _into(node: int) -> Array:
	if _in.is_empty(): for e in v.edges(): if v.one_way(e): _in.get_or_add(v.e_i[e * 7 + 1], []).append([e, -1])
	return _in.get(node, [])

func _stroll(dt: float) -> void:
	var first: bool = peds.size() > 0 and peds[0].e < 0 and peds.all(func(p): return p.e < 0)
	var n := []
	n.resize(flock.size()); n.fill(0)
	var me_f := Vector2(-cos(c.me_yaw), sin(c.me_yaw))
	var tries := 40 if first else 3
	for p in peds:
		if p.e < 0 or p.at.distance_to(c.here) > far * 1.2:
			if tries <= 0: continue
			tries -= 1
			_born(p, first)
			if p.e < 0: continue
		var tgt := _foot(p.e, p.s + 1.3, p.dir, p.side)
		var to: Vector2 = tgt - p.at
		var want: float = p.pace
		var rel: Vector2 = p.at - c.here
		var ahead := rel.dot(me_f)
		# la voiture du joueur : on attend au bord du trottoir, on s'écarte si elle fonce
		if c.me_v > 1.5 and ahead > -2.0 and ahead < c.me_v * 1.6 + 4.0 and absf(rel.cross(me_f)) < 2.6:
			if p.flee <= 0.0: p.esc = me_f.orthogonal() * (1.0 if rel.dot(me_f.orthogonal()) > 0.0 else -1.0)
			p.flee = 0.7
		if p.flee > 0.0: p.flee -= dt; to = p.esc * 2.0; want = 4.4
		elif not p.low and c.me_v > 1.0 and rel.length() < 24.0 and not Cite.raised(c.ground(p.at + to.normalized() * 1.1)): want = 0.0
		elif not p.low and not Cite.raised(c.ground(p.at + to.normalized() * 1.1)):
			for o in c.cars: if o.at.distance_squared_to(p.at) < 200.0 and o.v > 1.0: want = 0.0; break
		if to.length() > 0.05: p.f = p.f.slerp(to.normalized(), minf(dt * (12.0 if p.flee > 0.0 else 5.0), 1.0)) if absf(p.f.angle_to(to)) < 3.0 else to.normalized()
		p.go = move_toward(p.go, want, 4.0 * dt if p.flee <= 0.0 else 20.0 * dt)
		var nxt: Vector2 = p.at + p.f * p.go * dt
		if (Engine.get_process_frames() + int(p.seed * 97.0)) % 5 == 0:
			for w in c.walls(nxt, 0.34): nxt += (nxt - w[3]).normalized() * (0.34 - w[2])
			for w in c.posts(nxt, 0.9): if w[0].distance_to(nxt) < w[1] + 0.3: nxt += (nxt - w[0]).normalized() * (w[1] + 0.3 - w[0].distance_to(nxt)) + p.f.orthogonal() * 0.03
			p.low = not Cite.raised(c.ground(nxt))
		p.at = nxt
		if p.flee <= 0.0:
			p.s += p.go * dt * clampf(1.6 - to.length() * 0.4, 0.0, 1.0)
			if to.length() > 9.0 and p.at.distance_squared_to(c.here) > 1600.0: p.e = -1; continue
			if p.s > v.len_[p.e] - v.width(p.e) * 0.5 - 1.5: _turn(p)
		p.ph += p.go * dt / 1.42
		p.y = move_toward(p.y, Relief.h(Vector2(-p.at.x, p.at.y)) + (0.0 if p.low else 0.11), 0.8 * dt)
		var mm: MultiMesh = flock[p.k]
		var i: int = n[p.k]
		n[p.k] = i + 1
		var h := 0.95 + 0.10 * fposmod(p.seed * 5.3, 1.0)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(p.f.x, p.f.y)).scaled(Vector3(h, h, h)), Vector3(p.at.x, p.y, p.at.y)))
		mm.set_instance_custom_data(i, Color(p.seed, fposmod(p.ph, 1.0), clampf(p.go / 0.8, 0.0, 1.0), p.fat))
	for i in flock.size(): flock[i].visible_instance_count = n[i]

func tick(dt: float) -> void:
	if c.quiet:
		for r in rakes: if r.tram != null: r.tram.rake = null; r.tram = null; r.node.visible = false
		return
	_run(minf(dt, 0.1))
	_stroll(minf(dt, 0.1))
