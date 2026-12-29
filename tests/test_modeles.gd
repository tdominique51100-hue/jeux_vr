extends RefCounted
## Moteurs 3D : chaque pièce démontable a une forme saine, l'ombrage précalculé est à jour, le poids reste supportable.
func run(t) -> void:
	var i := -1
	var heavy := 0
	for s in EngineDB.all():
		i += 1
		if not t.mine(i): continue
		var v := EngineView.new()
		t.root.add_child(v)
		v.setup(s)
		var tri := v.triangles()
		heavy = maxi(heavy, tri)
		t.ok(tri > 30000 and tri < 330000, "%s : %d triangles" % [s.id, tri])
		var f := "res://assets/ao/%s.res" % s.id
		var fresh := ResourceLoader.exists(f) and (load(f) as AOVolume).tris == tri
		t.ok(fresh, s.id + " : ombrage périmé, relancer tools/bake_ao.gd")
		for id in Parts.list(s):
			# pistons et coussinets vivent dans le bloc, animés avec l'attelage
			if id in ["pistons", "coussinets"]: continue
			var ms := (v.parts[id] as Node3D).find_children("*", "MeshInstance3D", true, false)
			t.ok(not ms.is_empty(), "%s : %s sans forme" % [s.id, id])
			for m: MeshInstance3D in ms:
				var b := m.mesh.get_aabb()
				t.ok(b.size.is_finite() and b.size.length() > 0.004 and b.size.length() < 2.2 and b.get_center().length() < 1.6, "%s : %s hors gabarit %s" % [s.id, id, b])
		# les entrailles n'apparaissent que lorsqu'on ouvre
		if not v._inner.is_empty() and s.cooling != "air":
			v.animate(0.0, null, 1.0)
			t.ok(not v._inner[0].visible, s.id + " : attelage dessiné capot fermé")
			v.removed["culasse"] = true
			v.animate(0.0, null, 1.0)
			t.ok(v._inner[-1].visible, s.id + " : pistons invisibles culasse déposée")
			t.ok(v._with_head.is_empty() or not v._with_head[0].visible, s.id + " : arbre à cames resté en l'air")
		_line(t, v, s)
		_failures(t, v, s)
		v.free()
	# des moteurs différents doivent se reconnaître
	if t.mine(0):
		var sil := {}
		var tails := {}
		var n := 0
		for s in EngineDB.all():
			if s.is_ev() or s.is_rotary(): continue
			n += 1
			t.ok(EngineLook.T.has(s.id), s.id + " : aspect non décrit")
			var k := EngineLook.of(s.id)
			sil["%s %s %s %s %s %d %s" % [k.cover, k.cover_mat, k.cap, k.intake, k.exh, s.cyl, s.layout]] = true
			tails[k.line] = true
		t.ok(sil.size() > n * 0.75, "%d silhouettes pour %d moteurs" % [sil.size(), n])
		t.ok(tails.size() >= 18, "%d sortes de lignes d'échappement" % tails.size())
	print("moteur 3D le plus lourd : %d triangles" % heavy)

## Les pannes se voient : distribution rompue, carter percé, injecteur qui coule.
func _failures(t, v: EngineView, s: EngineSpec) -> void:
	v.removed.clear()
	v.floor_y = -0.86
	if FaultDB.possible(s, "distribution_rompue"):
		var e := EngineSim.new(s)
		v.animate(100.0, e, 0.1)
		t.ok(not v.broken_drive(), s.id + " : distribution saine affichée rompue")
		t.ok(not v._cam_drive.is_empty(), s.id + " : ni courroie ni chaîne à montrer")
		e.add_fault("distribution_rompue")
		v.animate(140.0, e, 0.1)
		t.ok(v.broken_drive() and v._cam_drive.all(func(q): return not q[0].visible and q[1].visible), s.id + " : courroie rompue invisible")
		var cams := v._spin.filter(func(q): return q[1] == 0.5)
		if not cams.is_empty():
			var a: Transform3D = (cams[0][0] as Node3D).transform
			v.animate(300.0, e, 0.1)
			t.ok(a.is_equal_approx((cams[0][0] as Node3D).transform), s.id + " : l'arbre à cames tourne sans courroie")
		e.replace_part(FaultDB.part("distribution_rompue"))
		v.animate(150.0, e, 0.1)
		t.ok(not v.broken_drive() and v._cam_drive.all(func(q): return q[0].visible and not q[1].visible), s.id + " : courroie neuve invisible")
	for q in [["carter_perce", 0], ["fuite_huile", 0], ["injecteur_fuit", s.cyl - 1]]:
		if not FaultDB.possible(s, q[0]): continue
		if q[0] == "injecteur_fuit" and not v.parts.has("injecteurs"): continue
		var e := EngineSim.new(s)
		e.add_fault(q[0], q[1], 1.0)
		e.running = true
		for i in 150: v.leaks.update(e, 0.2)
		t.ok(v.leaks.spots.size() > 0 and v.leaks.spots.values().all(func(p): return p.a > 0.2 and (p.at as Vector3).length() < 1.2), "%s : %s sans tache" % [s.id, q[0]])
		t.ok(not v.leaks.pools.is_empty(), "%s : %s sans flaque" % [s.id, q[0]])
		if q[0] == "carter_perce" and v._hole: t.ok(v._hole.visible, s.id + " : trou du carter invisible")
		e.replace_part(FaultDB.part(q[0]))
		for i in 60: v.leaks.update(e, 0.2)
		t.ok(v.leaks.spots.is_empty() and v.leaks.pools.is_empty(), "%s : %s réparé mais encore sale" % [s.id, q[0]])

## Ligne d'échappement : présente, reliée au moteur, sorties à l'arrière.
func _line(t, v: EngineView, s: EngineSpec) -> void:
	if s.is_ev(): return
	t.ok(not v.line_starts.is_empty(), s.id + " : pas de départ de ligne")
	var n := v.add_line()
	if n == null: return
	var b := AABB()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		b = m.transform * m.mesh.get_aabb() if b.size == Vector3.ZERO else b.merge(m.transform * m.mesh.get_aabb())
	t.ok(b.size.is_finite() and b.size.x > 0.8 and b.size.x < 2.6 and b.size.z < 1.3, "%s : ligne hors gabarit %s" % [s.id, b.size])
	t.ok(absf(b.position.x - (v.line_starts[0] as Vector3).x) < 0.12, "%s : ligne détachée du moteur" % s.id)
	n.free()
	v._line = null
