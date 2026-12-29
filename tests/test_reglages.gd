extends RefCounted
## Réglages moteur : neutres d'origine, tous utiles, bornés, tolérants aux sauvegardes abîmées.
const DT := EngineSim.DT

## Empreinte d'un moteur : départ à froid, ralenti, coup de gaz, retombée, charge partielle, chauffe, banc.
func trace(s: EngineSpec, tune: Dictionary) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	var e := EngineSim.new(s)
	e.tune = tune
	e.airflow = 0.0; e.heat_speed = 20.0
	e.ignition = true
	var note := func(): for x in [e.rpm, e.lam, e.torque, e.egt, e.t_cool, e.t_oil, e.oil_bar, e.map_kpa, e.smoke.x, e.smoke.y, e.fuel_gps, e.tn.top, e.tn.bottom]: o.append(x)
	for i in 240 * 5:
		e.starter = not e.running and e.glow > 0.6 if s.is_diesel() else not e.running
		e.step(DT)
		if i % 60 == 0: note.call()
	e.warm_up(); e.ignition = true; e.running = true; e.starter = false; e.glow = 1.0; e.fuel_rail = 1.0; e.volts = 13.8
	for ph in [[0.0, 1.0], [1.0, 0.5], [0.0, 1.2], [0.35, 1.0]]:
		e.pedal = ph[0]
		for i in int(ph[1] * 240):
			if ph[0] == 0.35: e.hold_rpm = s.redline * 0.4
			e.step(DT)
			if i % 24 == 0: note.call()
	e.launch_on = true; e.pedal = 1.0; e.hold_rpm = -1.0
	for i in 480:
		e.step(DT)
		if i % 24 == 0: note.call()
	for k in e.wear: o.append(e.wear[k])
	# bouchon : la voiture chauffe à l'arrêt
	e.launch_on = false; e.pedal = 0.1; e.hold_rpm = 2000.0; e.wear_on = false; e.heat_speed = 60.0
	for i in 1200:
		e.step(DT)
		if i % 60 == 0: note.call()
	e.airflow = 14.0
	for p in e.dyno_run(8): o.append_array([p.y, p.z])
	o.append(minf(e.life, 1e6))
	for k in e.worst: o.append(e.worst[k][0])
	return o

func run(t) -> void:
	var ids := ["r_f7p", "n_rb26", "p_dv5"]
	var seen := {}
	var jobs := []
	for s in EngineDB.all():
		var id := s.id
		for k in Tuning.list(s): if not seen.has(k): seen[k] = []
		for k in Tuning.list(s): if (seen[k] as Array).size() < 1 and (id in ids or not ids.any(func(q): return Tuning.applies(EngineDB.get_spec(q), k))): seen[k].append(id); jobs.append([id, k])
	if t.mine(0):
		for k in Tuning.T: t.ok(seen.has(k), "%s concerne au moins un moteur" % k)
		var d := Tuning.defaults()
		t.ok(Tuning.clean(null) == d and Tuning.clean({"adv": "x", "map_ign": [1, 2], "cams": INF, "inconnu": 3}) == d, "sauvegarde abîmée : réglages d'origine")
		t.ok(Tuning.clean({"adv": 999.0}).adv == 12.0 and Tuning.clean({"octane": 100.0}).octane == 98.0, "valeurs ramenées dans leurs bornes")
		var b := Build.new()
		b.tune.adv = 3.0; b.tune.map_ign[5] = 2.0
		var c := Build.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
		t.ok(c.tune.adv == 3.0 and c.tune.map_ign[5] == 2.0, "réglages et cartographies conservés dans la sauvegarde")
		t.ok(c.tune_cost() > 0 and Build.new().tune_cost() == 0, "les réglages se paient, l'origine non")
		# calage automatique : gagne du couple sans cliqueter
		var s: EngineSpec = EngineDB.get_spec("n_rb26")
		var u := Tuning.defaults()
		u.octane = 112.0
		var e0 := EngineSim.new(s); e0.tune = u.duplicate(true); e0.warm_up()
		var p0: Array = load("res://ui/garage.gd").peaks(e0.dyno_run(12))
		Tuning.auto(s, u)
		var e1 := EngineSim.new(s); e1.tune = u; e1.warm_up()
		var p1: Array = load("res://ui/garage.gd").peaks(e1.dyno_run(12))
		t.ok(p1[1].y >= p0[1].y - 0.5 and e1.worst.knock[0] < 0.5, "calage automatique : %d puis %d Nm" % [p0[1].y, p1[1].y])
		var car := CarSim.new(Build.new())
		car.eng.tune.vmax = 60.0
		car.ready_to_go(); car.throttle = 1.0; car.gear = 1
		for i in 240 * 25: car.step(DT)
		t.ok(car.kmh() < 64.0 and car.kmh() > 45.0, "limiteur à 60 : %.0f km/h" % car.kmh())
		var hot := []
		for lim in [75.0, 115.0]:
			var ev := EngineSim.new(EngineDB.get_spec("ev_ec3"))
			ev.tune.ev_temp = lim
			ev.ignition = true; ev.t_cool = 85.0; ev.pedal = 1.0; ev.hold_rpm = 2000.0
			for i in 60: ev.step(DT)
			hot.append(ev.torque)
		t.ok(hot[1] > hot[0] * 1.1, "protection thermique électrique : %d ou %d Nm à 85 °C" % hot)
	# chaque réglage change réellement quelque chose, et rien n'explose aux bornes
	var base := {}
	var n := 0
	for j in jobs:
		n += 1
		if not t.mine(n) or j[1] in ["vmax", "ev_temp"]: continue
		var s: EngineSpec = EngineDB.get_spec(j[0])
		if not base.has(j[0]): base[j[0]] = trace(s, Tuning.defaults())
		var d: Array = Tuning.T[j[1]]
		var moved := false
		for v in ([true] if d[6] == "bool" else ([95.0, 112.0] if j[1] == "octane" else [d[2], d[3]])):
			var u := Tuning.defaults()
			u[j[1]] = v
			# certains effets ne se voient que sur un moteur poussé
			var ref: PackedFloat32Array = base[j[0]]
			if j[1] in ["pump", "inj", "forged", "mls", "balance", "spring", "plug", "knock_k", "dwell"] or j[1] in Tuning.NEED_KIT and not s.is_boosted():
				var hard := {"boost": 0.9, "adv": 8.0, "rev": 700.0, "fuel_p": 1.0, "nitrous": 150.0, "inj": 1.4 if j[1] == "pump" else 1.0, "pump": 1.4 if j[1] == "inj" else 1.0}
				var w := Tuning.defaults()
				w.merge(hard, true)
				if not s.is_boosted() and not s.is_diesel(): w.turbo_kit = 0.8
				ref = trace(s, w)
				w[j[1]] = v
				u = w
			var q := trace(s, u)
			for x in q: if not is_finite(x): t.ok(false, "%s à %s sur %s : valeur infinie" % [j[1], v, j[0]]); break
			for i in mini(q.size(), ref.size()): if absf(q[i] - ref[i]) > 0.004 * maxf(absf(ref[i]), 1.0): moved = true
		t.ok(moved, "%s agit sur %s" % [j[1], j[0]])
	# préparations : elles tiennent et donnent de la puissance
	n = 0
	for id in ["r_f7p", "n_rb26", "p_dv5", "r_c1j", "g_ls3"]:
		n += 1
		if not t.mine(n): continue
		var s: EngineSpec = EngineDB.get_spec(id)
		var pw := []
		for name in Tuning.PRESETS:
			var e := EngineSim.new(s)
			e.tune = Tuning.preset(s, name)
			e.warm_up()
			pw.append(load("res://ui/garage.gd").peaks(e.dyno_run(12))[0].z)
			if name != "Dragster": t.ok(e.life > 120.0, "%s, %s : tient %d s à fond (%s)" % [id, name, minf(e.life, 9999), e.life_of])
		t.ok(pw[2] > pw[0] and pw[3] > pw[2] and pw[4] > pw[3] and pw[1] > pw[0] * 0.95, "%s : préparations %s ch" % [id, str(pw.map(func(x): return int(x)))])
