class_name Arbres
extends Node3D
## Arbres de la ville en volume, édition PC : trois finesses selon la distance, panneaux photographiques au-delà.
const KINDS := 3
static var _m: Array = []        ## [essence][finesse] -> ArrayMesh
static var _wet := -1.0
var c: Cite
var lots: Array = []             ## MultiMesh, même rangement
var far := 260.0
var _at := Vector2(1e6, 1e6)
var _n := -1

static func ready_() -> bool: return Gfx.on and FileAccess.file_exists("res://assets/pc/ville/arbres.bin")

static func meshes(wet: float) -> Array:
	if not _m.is_empty() and _wet == wet: return _m
	_m = []; _wet = wet
	var f := FileAccess.get_file_as_bytes("res://assets/pc/ville/arbres.bin")
	var n := f.decode_s32(0)
	var h: Dictionary = JSON.parse_string(f.slice(4, 4 + n).get_string_from_utf8())
	var get_ := func(i) -> PackedByteArray:
		var q: Array = h.blobs[int(i)]
		return f.slice(4 + n + int(q[0]), 4 + n + int(q[0]) + int(q[1])).decompress(int(q[2]), FileAccess.COMPRESSION_ZSTD)
	for k in h.arbres.size():
		var leaf := ShaderMaterial.new()
		leaf.shader = load("res://view/feuillage.gdshader")
		leaf.set_shader_parameter("feuille", load("res://assets/pc/ville/feuilles%d.png" % k))
		leaf.set_shader_parameter("teinte", [Vector3(0.75, 0.95, 0.62), Vector3(0.85, 1.0, 0.65), Vector3(0.80, 1.0, 0.70)][k])
		leaf.set_shader_parameter("wet", wet)
		var bark := []
		for x: String in ["tronc", "branche"]:
			var m := StandardMaterial3D.new()
			m.albedo_texture = load("res://assets/pc/ville/%s%d_col.jpg" % [x, k])
			m.normal_enabled = true
			m.normal_texture = load("res://assets/pc/ville/%s%d_nor.jpg" % [x, k])
			m.normal_scale = 1.3
			m.roughness = 0.95 - wet * 0.35
			m.albedo_color = Color(0.82, 0.80, 0.78).darkened(wet * 0.3)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			bark.append(m)
		var row := []
		for l in h.arbres[k].niv:
			var mesh := ArrayMesh.new()
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = get_.call(l.f[0]).to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = get_.call(l.f[1]).to_vector3_array()
			a[Mesh.ARRAY_TEX_UV] = get_.call(l.f[2]).to_vector2_array()
			a[Mesh.ARRAY_TEX_UV2] = get_.call(l.f[3]).to_vector2_array()
			a[Mesh.ARRAY_INDEX] = get_.call(l.f[4]).to_int32_array()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(0, leaf)
			for j in l.b.size():
				var b := []
				b.resize(Mesh.ARRAY_MAX)
				b[Mesh.ARRAY_VERTEX] = get_.call(l.b[j][0]).to_vector3_array()
				b[Mesh.ARRAY_NORMAL] = get_.call(l.b[j][1]).to_vector3_array()
				b[Mesh.ARRAY_TEX_UV] = get_.call(l.b[j][2]).to_vector2_array()
				# les faces du modèle tournent dans le sens du glTF, à l'inverse de celui de Godot
				var ix: PackedInt32Array = get_.call(l.b[j][3]).to_int32_array()
				for q in range(0, ix.size(), 3): var t := ix[q + 1]; ix[q + 1] = ix[q + 2]; ix[q + 2] = t
				b[Mesh.ARRAY_INDEX] = ix
				var st := SurfaceTool.new()
				st.create_from_arrays(b)
				st.generate_tangents()
				st.commit(mesh)
				mesh.surface_set_material(mesh.get_surface_count() - 1, bark[mini(j, 1)])
			row.append(mesh)
		_m.append(row)
	return _m

func setup(city: Cite) -> void:
	c = city
	far = [120.0, 180.0, 260.0, 340.0][Gfx.level]
	var ms := meshes(1.0 if c.when == "pluie" else 0.0)
	for k in KINDS:
		var row := []
		for l in 3:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = ms[k][l]
			mm.instance_count = [64, 400, 1600][l]
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			if l == 2 and Gfx.level < 3: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			row.append(mm)
		lots.append(row)

static func kind_of(q: Vector4) -> int: return int(absf(q.y * 7.0 + q.z * 3.0)) % 7 % 3

## Range les arbres voisins par finesse ; refait tous les quelques mètres.
func near(force := false) -> void:
	if not force and _at.distance_to(c.here) < 6.0 and _n == c.tiles.size(): return
	_at = c.here; _n = c.tiles.size()
	var d0: float = [14.0, 26.0, 42.0, 60.0][Gfx.level]
	var d1: float = [45.0, 75.0, 120.0, 170.0][Gfx.level]
	var n := [[0, 0, 0], [0, 0, 0], [0, 0, 0]]
	for key in c.tiles:
		var t: Dictionary = c.tiles[key]
		if Vector2(t.o.x, t.o.z).distance_to(_at) > far + 150.0: continue
		for x: Array in t.get("trees", []):
			var q: Vector4 = x[0]
			var d := Vector2(q.y, q.z).distance_to(_at)
			if d > far: continue
			var l := 0 if d < d0 else 1 if d < d1 else 2
			var k := kind_of(q)
			var mm: MultiMesh = lots[k][l]
			while l < 2 and n[k][l] >= mm.instance_count: l += 1; mm = lots[k][l]
			if n[k][l] >= mm.instance_count: continue
			var g := fposmod(q.y * 0.71 + q.z * 0.37, 1.0)
			var s := q.w * (0.94 + 0.12 * g)
			mm.set_instance_transform(n[k][l], Transform3D(Basis(Vector3.UP, q.y * 3.0).scaled(Vector3(s, s, s)), Vector3(q.y, x[1] - 0.05, q.z)))
			mm.set_instance_color(n[k][l], Color(0.82 + 0.34 * g, 0.88 + 0.22 * fposmod(g * 7.0, 1.0), 0.80 + 0.25 * fposmod(g * 13.0, 1.0)))
			n[k][l] += 1
	for k in KINDS: for l in 3:
		lots[k][l].visible_instance_count = n[k][l]
		Passants.autour(get_child(k * 3 + l), _at, c.here_y, far + 15.0, 60.0)
