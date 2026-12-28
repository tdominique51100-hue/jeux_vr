extends SceneTree
## Occlusion ambiante des moteurs : un petit volume 3D par moteur, lu par `piece.gdshader`.
## À relancer après toute modification de la géométrie :
##   godot --headless --path . -s tools/bake_ao.gd -- <tranche> <nombre de tranches>
const SKIP := ["batterie", "radiateur", "ventilateur", "pompe_carburant", "filtre_carburant"]
const REACH := 0.13

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var shard := int(a[0]) if a.size() > 0 else 0
	var of := int(a[1]) if a.size() > 1 else 1
	DirAccess.make_dir_recursive_absolute("res://assets/ao")
	var i := 0
	for s in EngineDB.all():
		if i % of == shard: bake(s.id)
		i += 1
	quit()

func bake(id: String) -> void:
	var v := EngineView.new()
	root.add_child(v)
	v.setup(EngineDB.get_spec(id), true)
	v.animate(40.0, null, 0.0)
	var pts := PackedVector3Array()
	var box := AABB()
	var first := true
	var cell := 0.014
	for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if not m.visible: continue
		var t := m.transform
		var n := m.get_parent()
		var skip := false
		while n != v:
			if n.name in SKIP or n.name == "durite_turbo": skip = true
			t = (n as Node3D).transform * t
			n = n.get_parent()
		if skip: continue
		for s in m.mesh.get_surface_count():
			var ar := m.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = t * (ar[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var ix = ar[Mesh.ARRAY_INDEX]
			var c: int = ix.size() if ix else vs.size()
			for k in range(0, c, 3):
				var A := vs[ix[k] if ix else k]
				var u := vs[ix[k + 1] if ix else k + 1] - A
				var w := vs[ix[k + 2] if ix else k + 2] - A
				var nu := int(u.length() / cell * 1.4) + 1
				var nw := int(w.length() / cell * 1.4) + 1
				if nu + nw == 2: pts.append(A); continue
				for p in nu + 1:
					for q in nw + 1:
						var fu := float(p) / nu; var fw := float(q) / nw
						if fu + fw <= 1.0001: pts.append(A + u * fu + w * fw)
	for p in pts:
		if first: box = AABB(p, Vector3.ZERO); first = false
		else: box = box.expand(p)
	box = box.grow(cell * 2.0)
	var nx := int(box.size.x / cell) + 1
	var ny := int(box.size.y / cell) + 1
	var nz := int(box.size.z / cell) + 1
	box.size = Vector3(nx, ny, nz) * cell
	var occ := PackedByteArray()
	occ.resize(nx * ny * nz)
	for p in pts:
		var g := (p - box.position) / cell
		occ[int(g.x) + nx * (int(g.y) + ny * int(g.z))] = 1
	var dirs := []
	for k in 18:
		var y := 1.0 - 2.0 * (k + 0.5) / 18.0
		var r := sqrt(1.0 - y * y)
		dirs.append(Vector3(cos(k * 2.39996) * r, y, sin(k * 2.39996) * r))
	var steps := int(REACH / cell)
	# seules les cases proches d'une surface comptent ; les autres prennent la valeur dégagée
	var near := PackedByteArray()
	near.resize(occ.size())
	for z in range(1, nz - 1):
		for y in range(1, ny - 1):
			for x in range(1, nx - 1):
				if occ[x + nx * (y + ny * z)]:
					for dz in [-1, 0, 1]:
						for dy in [-1, 0, 1]:
							var b: int = nx * (y + dy + ny * (z + dz))
							near[x - 1 + b] = 1; near[x + b] = 1; near[x + 1 + b] = 1
	var out := PackedByteArray()
	out.resize(occ.size())
	out.fill(255)
	for z in nz:
		for y in ny:
			for x in nx:
				var o := x + nx * (y + ny * z)
				if not near[o]: continue
				var sum := 0.0
				var c := Vector3(x + 0.5, y + 0.5, z + 0.5)
				for d: Vector3 in dirs:
					for k in range(1, steps + 1):
						var p := c + d * (k + 0.3)
						var i := int(p.x); var j := int(p.y); var l := int(p.z)
						if p.x < 0.0 or p.y < 0.0 or p.z < 0.0 or i >= nx or j >= ny or l >= nz: break
						if occ[i + nx * (j + ny * l)]:
							sum += 1.0 - float(k - 1) / steps
							break
				# une surface plane voit déjà la moitié du ciel bouchée
				out[o] = int(clampf(1.18 - 1.22 * maxf(sum / dirs.size() - 0.24, 0.0) / 0.56, 0.0, 1.0) * 255.0)
	var tex := AOVolume.new()
	tex.box = box
	tex.size = Vector3i(nx, ny, nz)
	tex.data = out
	tex.tris = v.triangles()
	ResourceSaver.save(tex, "res://assets/ao/%s.res" % id, ResourceSaver.FLAG_COMPRESS)
	print(id, " ", Vector3i(nx, ny, nz))
	v.free()
