extends RefCounted
## Le son doit porter la fréquence d'allumage réelle du moteur et boucler sans claquement.
static func power(x: PackedFloat32Array, f: float) -> float:
	var a := 0.0
	var b := 0.0
	for i in x.size():
		var w := TAU * f * i / EngineAudio.SR
		a += x[i] * cos(w); b += x[i] * sin(w)
	return (a * a + b * b) / (x.size() * x.size())

## Creux d'énergie le plus profond sur une durée d'explosion, relatif à la moyenne, au ralenti à 900 tr/min.
static func hole(x: PackedFloat32Array, cyl: int) -> float:
	var win := int(EngineAudio.SR * 120.0 / 900.0 / cyl)
	var tot := 0.0
	for v in x: tot += v * v
	var acc := 0.0
	var lo := INF
	for i in x.size() + win:
		acc += x[i % x.size()] * x[i % x.size()]
		if i >= win:
			acc -= x[i - win] * x[i - win]
			lo = minf(lo, acc)
	return lo / win / (tot / x.size())

func run(t) -> void:
	var worst := 0
	var i := -1
	for s in EngineDB.all():
		i += 1
		if not t.mine(i): continue
		var n: float = s.redline * 0.55
		var mf := PackedFloat32Array()
		mf.resize(s.cyl)
		var t0 := Time.get_ticks_msec()
		var x := EngineAudio.render(s, n, 1.0, mf, 0.0, 0.0)
		worst = maxi(worst, Time.get_ticks_msec() - t0)
		var rms := 0.0
		var step := 0.0
		for k in range(1, x.size()):
			rms += x[k] * x[k]
			step = maxf(step, absf(x[k] - x[k - 1]))
		rms = sqrt(rms / x.size())
		t.ok(rms > 0.08 and rms < 0.75, "%s niveau %.2f" % [s.id, rms])
		t.ok(absf(x[0] - x[x.size() - 1]) <= step * 1.05, s.id + " boucle sans claquement")
		if s.is_ev(): continue
		# énergie sur les harmoniques du cycle : tout le signal doit y être, et l'allumage dominer l'ordre 1/2
		var f0 := n / 120.0
		var fires: int = s.cyl * (2 if s.is_rotary() else 1)
		var hf := power(x, f0 * fires) + power(x, f0 * fires * 2.0) + power(x, f0 * fires * 0.5) * float(s.cyl > 2)
		var between := power(x, f0 * (fires + 0.5)) + power(x, f0 * (fires * 2 + 0.5))
		t.ok(hf > between * 8.0, "%s : allumage audible à %.0f Hz (%.5f / %.5f)" % [s.id, f0 * fires, hf, between])
		if s.cyl >= 3 and s.cyl <= 10 and not s.is_rotary():   # au-delà, un seul raté se noie, comme en vrai
			mf[0] = 1.0
			var y := EngineAudio.render(s, 900.0, 0.0, mf, 0.0, 0.0)
			mf[0] = 0.0
			var z := EngineAudio.render(s, 900.0, 0.0, mf, 0.0, 0.0)
			t.ok(hole(y, s.cyl) < hole(z, s.cyl) - 0.03, s.id + " : un raté boite à l'oreille")
	_live(t)
	print("  rendu le plus long d'une boucle : %d ms" % worst)

## Synthèse en temps réel du PC : la hauteur suit le régime, le niveau reste dans les clous, un raté s'entend.
func _live(t) -> void:
	if not EngineAudio.has_live(): return
	var sr := AudioServer.get_mix_rate()
	var i := -1
	var slow := 0
	for s in EngineDB.all():
		i += 1
		if not t.mine(i): continue
		var m = ClassDB.instantiate("SonMoteur")
		m.fiche(EngineAudio.sheet(s))
		var mf := PackedFloat32Array()
		mf.resize(16)
		var n: float = snappedf(s.redline * 0.5, 60.0)
		var v := func(rpm: float, load: float, run: float, st: float): return PackedFloat32Array([rpm, load, 0.3 * load, 0.6 * load, load, 0, 0, 0, 0, 0, 0, 0, 1, 1, st, run, 0, 0])
		m.regle(v.call(n, 0.9, 1.0, 0.0), mf)
		m.rendu(int(sr * 0.4))
		var t0 := Time.get_ticks_msec()
		var lr: PackedFloat32Array = m.rendu(int(sr))
		slow = maxi(slow, Time.get_ticks_msec() - t0)
		var x := PackedFloat32Array()
		x.resize(int(sr))
		var rms := 0.0
		var pk := 0.0
		for k in x.size(): x[k] = lr[k * 2]; rms += x[k] * x[k]; pk = maxf(pk, absf(x[k]))
		rms = sqrt(rms / x.size())
		t.ok(rms > 0.05 and rms < 0.5 and pk < 0.9, "%s synthèse : niveau %.2f, crête %.2f" % [s.id, rms, pk])
		if not s.is_ev():
			var fires: int = s.cyl * (2 if s.is_rotary() else 1)
			var f0 := n / 120.0
			var on := 0.0
			var off := 0.0
			for h in [0.5, 1.0, 1.5, 2.0, 3.0]:
				if fmod(fires * h, 1.0) > 0.01: continue
				on += _band(x, f0 * fires * h, sr)
				off += _band(x, f0 * (floorf(fires * h) + 0.5), sr)
			t.ok(on > off * 4.0, "%s synthèse : allumage audible (%.6f / %.6f)" % [s.id, on, off])
		m.regle(v.call(0.0, 0.0, 0.0, 0.0), mf)
		m.rendu(int(sr))
		lr = m.rendu(int(sr * 0.2))
		pk = 0.0
		for a in lr: pk = maxf(pk, absf(a))
		t.ok(pk < 0.02, "%s synthèse : silence à l'arrêt (%.3f)" % [s.id, pk])
	t.ok(slow < 400, "synthèse assez rapide : %d ms par seconde de son" % slow)

static func _band(x: PackedFloat32Array, f: float, sr: float) -> float:
	var a := 0.0
	var b := 0.0
	var w := TAU * f / sr
	for i in x.size(): a += x[i] * cos(w * i); b += x[i] * sin(w * i)
	return (a * a + b * b) / (float(x.size()) * x.size())
