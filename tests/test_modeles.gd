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
		v.free()
	print("moteur 3D le plus lourd : %d triangles" % heavy)
