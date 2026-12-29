extends RefCounted
func tools_bad(e: EngineSim) -> Array:
	var bad := []
	for id in Diagnostics.TOOLS:
		if not Diagnostics.available(e.spec, id): continue
		for l in Diagnostics.run(e, id):
			if l.s == 2: bad.append("%s/%s=%s" % [id, l.t, l.v])
	return bad

func cyclic(s: EngineSpec, id: String, path: Array) -> bool:
	if id in path: return true
	for n in Parts.needs(s, id):
		if cyclic(s, n, path + [id]): return true
	return false

func run(t) -> void:
	var idx := -1
	for s in EngineDB.all():
		idx += 1
		if not t.mine(idx): continue
		for p in Parts.list(s):
			t.ok(not cyclic(s, p, []), "dépose sans cycle %s %s" % [s.id, p])
			t.ok(Parts.price(s, p) > 0, "prix " + p)
		var h := EngineSim.new(s)
		var b := tools_bad(h)
		t.ok(b.is_empty(), "%s sain mais outils : %s" % [s.id, b])
		t.ok(Diagnostics.validate(h).ok, "%s sain validé" % s.id)
		# pannes typiques partout, toutes les pannes sur quelques moteurs
		var list: Array = Array(s.weak)
		if s.id in ["r_f4rt", "r_c1j", "b_m57", "m_156", "z_13b", "ev_tesla", "p_tu5", "c_6bt", "o_m64"]: list = FaultDB.possible_for(s)
		for id in list:
			t.ok(Parts.exists(s, FaultDB.part(id)), "%s : pièce de %s" % [s.id, id])
			var e := EngineSim.new(s)
			e.add_fault(id, mini(1, s.cyl - 1), 1.0)
			b = tools_bad(e)
			t.ok(not b.is_empty(), "%s : %s indétectable" % [s.id, id])
			var txt := str(b).to_lower()
			t.ok(not txt.contains(FaultDB.label(id).to_lower()), "%s : un outil nomme %s" % [s.id, id])
			t.ok(e.replace_part(FaultDB.part(id)) >= 1 and e.faults.is_empty(), "réparation " + id)
			var v := Diagnostics.validate(e)
			t.ok(v.ok, "%s validé après réparation de %s : %s" % [s.id, id, v.lines])
	if t.shard != 0: return
	# casse par abus
	var s := EngineDB.get_spec("r_c1j")
	var e := EngineSim.new(s)
	e.warm_up()
	e.ignition = true; e.running = true; e.pedal = 1.0; e.fuel_rail = 1.0
	e.tune.boost = 1.6; e.tune.adv = 12.0
	e.hold_rpm = 5000
	for i in 240 * 90: e.step(EngineSim.DT)
	t.ok(not e.faults.is_empty(), "un moteur maltraité casse")
	# carter percé dans un choc : le moteur se vide, puis casse si on insiste
	var cs := CarSim.new(Build.new())
	cs.eng.warm_up()
	Crash.pierce(cs)
	t.ok(cs.eng.faults.any(func(f): return f.id == "carter_perce"), "le carter se perce")
	cs.eng.running = true; cs.eng.ignition = true; cs.eng.hold_rpm = 3500; cs.eng.pedal = 0.4; cs.eng.fuel_rail = 1.0
	for i in 240 * 150: cs.eng.step(EngineSim.DT)
	t.ok(cs.eng.oil_l < 0.1 and cs.eng.faults.any(func(f): return f.id == "coussinets"), "moteur vidé de son huile : %.2f" % cs.eng.oil_l)
	# batterie à plat
	e = EngineSim.new(s)
	e.add_fault("batterie")
	e.ignition = true; e.starter = true
	for i in 960: e.step(EngineSim.DT)
	t.ok(not e.running and e.clicking, "batterie à plat : ne démarre pas")
	# pièce déposée
	e = EngineSim.new(s)
	e.removed["culasse"] = true
	e.ignition = true; e.starter = true
	for i in 960: e.step(EngineSim.DT)
	t.ok(not e.running and e.can_run() != "", "pièce déposée : refus expliqué")
