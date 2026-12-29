class_name SoftView
extends RefCounted
## Affiche une voiture souple : place la caisse et les roues, et déforme la tôle dès qu'elle a travaillé.
var car: CarView
var world: RefCounted
var id: int
var _skins: Array = []     ## [instance, [surface, peau, sommets]]
var _made := false
var _glass: Array = []
var cracked := false

static func vertices(c: CarView) -> PackedVector3Array:
	var out := PackedVector3Array()
	for m: MeshInstance3D in _meshes(c):
		for s in m.mesh.get_surface_count():
			out.append_array(m.transform * (m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	return out

static func hubs(c: CarView) -> Array: return c.wheels.map(func(w): return (w[0] as Node3D).position)

static func _meshes(c: CarView) -> Array: return c.body.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh)

func _init(c: CarView, w: RefCounted, i: int) -> void:
	car = c; world = w; id = i
	for m: MeshInstance3D in _meshes(c):
		for s in m.mesh.get_surface_count():
			var g := m.get_surface_override_material(s) as StandardMaterial3D
			if g and g.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: _glass.append([g, g.albedo_color, g.roughness])

## Au premier choc, le modèle d'origine laisse place à une tôle redécoupée, dont les sommets suivent la structure.
func _make() -> void:
	_made = true
	for m: MeshInstance3D in _meshes(car):
		var mesh := ArrayMesh.new()
		var parts := []
		for s in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = m.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var n: PackedVector3Array = Transform3D(m.transform.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			var r: Array = world.decoupe([v, n, uv, ix], 0.11 if Gfx.level > 1 else 0.17)
			var o := []
			o.resize(Mesh.ARRAY_MAX)
			o[Mesh.ARRAY_VERTEX] = r[0]
			o[Mesh.ARRAY_NORMAL] = r[1]
			var t := PackedFloat32Array()
			t.resize((r[0] as PackedVector3Array).size() * 4)
			for k in range(0, t.size(), 4): t[k] = 1.0; t[k + 3] = 1.0
			o[Mesh.ARRAY_TANGENT] = t
			if uv.size() > 0: o[Mesh.ARRAY_TEX_UV] = r[2]
			o[Mesh.ARRAY_INDEX] = r[3]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			parts.append([s, world.peau(id, r[0], r[1])])
		var mats := []
		for s in m.mesh.get_surface_count(): mats.append(m.get_surface_override_material(s))
		m.transform = Transform3D()
		m.mesh = mesh
		m.custom_aabb = AABB(Vector3(-4, -1, -2.5), Vector3(8, 4, 5))
		for s in mats.size(): m.set_surface_override_material(s, mats[s])
		_skins.append([m, parts])

func update() -> void:
	var f: Transform3D = world.repere(id)
	car.global_transform = f
	car.body.rotation = Vector3.ZERO
	for i in 4:
		(car.wheels[i][0] as Node3D).global_transform = world.roue_place(id, i)
		(car.wheels[i][1] as Node3D).rotation = Vector3.ZERO
	if world.sale(id):
		if not _made: _make()
		for k in _skins:
			for p in k[1]: (k[0].mesh as ArrayMesh).surface_update_vertex_region(p[0], 0, world.peau_octets(id, p[1]))

func crack() -> void:
	if cracked: return
	cracked = true
	for g in _glass:
		g[0].albedo_color = Color(0.78, 0.84, 0.86, 0.60)
		g[0].roughness = 0.7

func mend() -> void:
	cracked = false
	for g in _glass: g[0].albedo_color = g[1]; g[0].roughness = g[2]
