class_name Damage
extends RefCounted
## Déformation de carrosserie : la tôle s'écrase devant l'obstacle, se plisse et le vitrage éclate.
## Le calcul se fait sur les sommets du modèle, dans un fil séparé ; la forme abîmée se cumule choc après choc.
var car: CarView
var _m: Array = []          ## {node, arr: [arrays par surface], fmt}
var _task := -1
var _todo: Array = []
var _busy: Array = []
var _wait := 0

func _init(c: CarView) -> void:
	car = c
	for i: MeshInstance3D in c.body.find_children("*", "MeshInstance3D", true, false):
		if not i.mesh is ArrayMesh: continue
		var a := []
		for s in i.mesh.get_surface_count(): a.append(i.mesh.surface_get_arrays(s))
		_m.append({"node": i, "arr": a, "xf": _to_body(i), "out": null})

func _to_body(n: Node3D) -> Transform3D:
	var t := Transform3D()
	var q: Node = n
	while q != car.body: t = (q as Node3D).transform * t; q = q.get_parent()
	return t

## p : point de choc, n : sens d'enfoncement (vers l'intérieur), depth : écrasement en mètres,
## r : demi-largeur touchée (petite pour un poteau, grande pour un mur).
func hit(p: Vector3, n: Vector3, depth: float, r: float) -> void:
	_todo.append([p, n.normalized(), clampf(depth, 0.0, 1.1), r])
	# roues proches : elles reculent et prennent du carrossage
	for w in car.wheels:
		var piv: Node3D = w[0]
		var k := clampf(1.0 - (piv.position - p).length() / (r + 0.9), 0.0, 1.0) * depth
		if k < 0.03: continue
		piv.position += n * k * 0.75
		piv.rotation.x += k * 0.55 * signf(piv.position.z)
		piv.rotation.z += k * 0.2

## À appeler chaque image : lance le calcul et pose le résultat dès qu'il est prêt.
func update() -> void:
	if _task >= 0:
		# trois images au plus : au-delà on attend la fin, pour que la tôle plie au moment du choc
		_wait += 1
		if _wait < 3 and not WorkerThreadPool.is_task_completed(_task): return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_apply()
	if not _todo.is_empty():
		_busy = _todo
		_todo = []
		_wait = 0
		_task = WorkerThreadPool.add_task(_run, true)

func finish() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func _run() -> void:
	for h in _busy:
		for m in _m: for a in m.arr: _crush(a, m.xf, h[0], h[1], h[2], h[3])

static func _crush(a: Array, xf: Transform3D, p: Vector3, n: Vector3, depth: float, r: float) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var inv := xf.affine_inverse()
	var reach := depth * 3.2 + 0.12
	var up := Vector3.UP if absf(n.y) < 0.8 else Vector3.RIGHT
	var s := n.cross(up).normalized()
	for i in v.size():
		var q := xf * v[i]
		var d := q - p
		var u := d.dot(n)
		if u > reach or u < -0.9: continue
		var lat := absf(d.dot(s))
		var w := 1.0 if lat < r else exp(-pow((lat - r) / 0.32, 2.0))
		# vers le toit, la caisse résiste davantage
		w *= 1.0 - 0.45 * smoothstep(0.25, 0.95, q.y - p.y)
		if w < 0.01: continue
		var k := clampf(1.0 - maxf(u, 0.0) / reach, 0.0, 1.0)
		var fold := sin(q.y * 23.0 + q.z * 9.0 + u * 31.0) * 0.5 + sin(q.z * 17.0 - q.y * 11.0 + 1.7) * 0.5
		var move := depth * w * k * k * (1.0 + 0.22 * fold)
		var puff := depth * w * k * (1.0 - k) * 0.42
		q += n * move + Vector3(0, puff * (0.65 + 0.6 * fold), 0) + s * fold * puff * 0.55
		v[i] = inv * q
		if nn.size() > i:
			var bend := (Vector3(0, cos(q.y * 23.0 + q.z * 9.0), 0) + s * cos(q.z * 17.0 - q.y * 11.0)) * depth * w * k * 1.5
			nn[i] = (xf.basis.inverse() * (xf.basis * nn[i] - bend)).normalized()
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nn

func _apply() -> void:
	for m in _m:
		if not is_instance_valid(m.node): continue
		var o := ArrayMesh.new()
		for a in m.arr: o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var node: MeshInstance3D = m.node
		var mats := []
		for s in o.get_surface_count(): mats.append(node.get_surface_override_material(s))
		node.mesh = o
		for s in mats.size():
			node.set_surface_override_material(s, mats[s])
			# vitrage proche d'un gros choc : il blanchit
			var g := mats[s] as StandardMaterial3D
			if g and g.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				var b := AABB(m.arr[s][Mesh.ARRAY_VERTEX][0], Vector3.ZERO)
				for v in m.arr[s][Mesh.ARRAY_VERTEX]: b = b.expand(v)
				for h in _busy:
					if h[2] > 0.22 and b.grow(0.35 + h[2]).has_point(h[0]):
						g.albedo_color = Color(0.80, 0.86, 0.88, 0.62)
						g.roughness = 0.75
						g.normal_enabled = true
						g.normal_texture = load("res://assets/tex/grey_plaster_nor.jpg")
						g.uv1_triplanar = true
						g.uv1_scale = Vector3.ONE * 9.0
						g.normal_scale = 3.0
