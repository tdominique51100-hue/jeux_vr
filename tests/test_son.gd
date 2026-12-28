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
	print("  rendu le plus long d'une boucle : %d ms" % worst)
