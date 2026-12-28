extends RefCounted
func start(e: EngineSim, secs := 6.0) -> bool:
	e.ignition = true
	for i in int(240 * 2.5): e.step(EngineSim.DT)
	e.starter = true
	for i in int(240 * secs):
		e.step(EngineSim.DT)
		if e.running and e.rpm > e.spec.idle * 0.8: break
	e.starter = false
	return e.running

func run(t) -> void:
	var idx := -1
	for s in EngineDB.all():
		idx += 1
		if not t.mine(idx): continue
		var e := EngineSim.new(s)
		e.warm_up()
		var best_p := Vector3.ZERO
		var best_t := Vector3.ZERO
		for p in e.dyno_run(18):
			if p.z > best_p.z: best_p = p
			if p.y > best_t.y: best_t = p
		t.ok(absf(best_p.z / s.hp - 1.0) < 0.03, "%s puissance %.0f ch à %.0f, attendu %.0f à %.0f" % [s.id, best_p.z, best_p.x, s.hp, s.hp_rpm])
		t.ok(absf(best_t.y / s.nm - 1.0) < 0.03, "%s couple %.0f Nm à %.0f, attendu %.0f à %.0f" % [s.id, best_t.y, best_t.x, s.nm, s.nm_rpm])
		if s.is_ev():
			e = EngineSim.new(s)
			e.ignition = true
			e.pedal = 0.3
			for i in 480: e.step(EngineSim.DT)
			t.ok(e.rpm > 100, s.id + " électrique tourne")
			continue
		for i in e.ve_t.size():
			var n := e._rpm_at(i)
			if n > 1500 and n < s.redline: t.ok(e.ve_t[i] > 0.4 and e.ve_t[i] < 1.4, "%s remplissage %.2f à %.0f" % [s.id, e.ve_t[i], n])
		# démarrage à froid, ralenti, coup de gaz, coupure
		e = EngineSim.new(s)
		t.ok(start(e), "%s démarre à froid (régime %.0f)" % [s.id, e.rpm])
		for i in 240 * 6: e.step(EngineSim.DT)
		var lo := 1e9
		var hi := 0.0
		e.t_cool = 90; e.t_oil = 90
		for i in 240 * 6: e.step(EngineSim.DT)
		for i in 240 * 2:
			e.step(EngineSim.DT)
			lo = minf(lo, e.rpm); hi = maxf(hi, e.rpm)
		t.ok(e.running and lo > s.idle * 0.7 and hi < s.idle * 1.35, "%s ralenti %.0f à %.0f, attendu %.0f" % [s.id, lo, hi, s.idle])
		t.ok(e.oil_bar > 0.8, "%s huile au ralenti %.1f bar" % [s.id, e.oil_bar])
		e.pedal = 1.0
		for i in 240 * 3: e.step(EngineSim.DT)
		t.ok(e.rpm > s.redline * 0.85 and e.rpm < s.redline * 1.06, "%s à fond %.0f / %.0f" % [s.id, e.rpm, s.redline])
		e.pedal = 0.0
		for i in 240 * 6: e.step(EngineSim.DT)
		t.ok(e.running, "%s ne cale pas au lâcher (%.0f)" % [s.id, e.rpm])
		e.ignition = false
		for i in 240 * 4: e.step(EngineSim.DT)
		t.ok(e.rpm == 0.0, "%s s'arrête (%.0f)" % [s.id, e.rpm])
		t.ok(e.faults.is_empty(), s.id + " reste sain")
