extends RefCounted
func run(t) -> void:
	var all := EngineDB.all()
	t.ok(all.size() >= 60, "au moins 60 moteurs")
	var ids := {}
	for s in all:
		t.ok(not ids.has(s.id), "id unique " + s.id)
		ids[s.id] = true
		t.ok(s.year1 >= 1986, "produit depuis 1986 " + s.id)
		for w in s.weak: t.ok(FaultDB.F.has(w) and FaultDB.possible(s, w), "faiblesse %s de %s" % [w, s.id])
		if s.is_ev(): continue
		t.ok(absf(s.geometric_cc() / s.cc - 1.0) < 0.01, "cylindrée " + s.id)
		t.ok(s.watts() / (s.hp_rpm * TAU / 60.0) < s.nm * 1.02, "couple au régime de puissance " + s.id)
		var o := s.order.duplicate()
		o.sort()
		t.ok(o == range(1, s.cyl + 1), "ordre d'allumage " + s.id)
		var d := s.dims()
		t.ok(d.x > 200 and d.x < 1500 and d.y < 1100 and d.z < 1200, "encombrement %s %s" % [s.id, d])
