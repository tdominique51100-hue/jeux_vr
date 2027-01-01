class_name RoadAudio
extends Node
## Bruits de roulage : pneus selon le sol et la vitesse, crissement par train, suspension, vibreurs, antiblocage, pignons, vent.
const BUS := "Route"
var _p := {}
var _load := [0.0, 0.0, 0.0, 0.0]
var _wait := 0.0
var _lp: AudioEffectLowPassFilter
var levels := {}             ## derniers niveaux demandés, pour les tests

func _init() -> void:
	var b := AudioServer.get_bus_index(BUS)
	if b < 0:
		AudioServer.add_bus()
		b = AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, BUS)
		_lp = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(b, _lp)
	else: _lp = AudioServer.get_bus_effect(b, 0)
	var src := {"roll": Snd.roll(), "gravel": Snd.gravel(), "kerb": Snd.kerb(), "sq_f": Snd.screech(), "sq_r": Snd.screech(), "abs": Snd.abs_pump(), "whine": Snd.whine(), "wind": Snd.wind(), "thump": Snd.thump()}
	for k in src:
		var a := AudioStreamPlayer.new()
		a.stream = src[k]
		a.bus = BUS
		a.volume_db = -80.0
		add_child(a)
		_p[k] = a

func _level(k: String, vol: float, pitch := 1.0) -> void:
	var a: AudioStreamPlayer = _p[k]
	levels[k] = vol
	a.volume_db = linear_to_db(maxf(vol, 0.0001))
	a.pitch_scale = clampf(pitch, 0.05, 4.0)
	if vol > 0.002 and not a.playing: a.play(randf() * 0.8)
	elif vol <= 0.002 and a.playing: a.stop()

func update(s: CarSim, cabin: float, wet: bool, dt: float) -> void:
	_lp.cutoff_hz = lerpf(18000.0, 1500.0, cabin)
	var v := Vector2(s.vx, s.vy).length()
	var k := clampf(v / 55.0, 0.0, 1.3)
	var soft := s as SoftCar
	var on := [1.0, 1.0, 1.0, 1.0]
	var loose := 0.0
	var kerb := 0.0
	var sl := [0.0, 0.0]
	if soft and not soft.wheels[0].is_empty():
		var hard := 0.0
		for i in 4:
			var w: Dictionary = soft.wheels[i]
			on[i] = 1.0 if w.contact and not w.arrachee else 0.0
			var g: Array = soft.ground[i]
			if g[1] > 2.0: loose += 0.25 * on[i]
			if g[3] > 0.002: kerb = maxf(kerb, on[i])
			if g[1] < 2.0: sl[0 if i < 2 else 1] = maxf(sl[0 if i < 2 else 1], float(w.glissade) * on[i] * clampf(w.fz / 3000.0, 0.2, 1.3))
			hard = maxf(hard, absf(w.fz - _load[i]) / 3500.0 if v > 1.0 else 0.0)
			_load[i] = lerpf(_load[i], w.fz, clampf(dt * 14.0, 0.0, 1.0))
		_wait -= dt
		if hard > 0.55 and _wait <= 0.0 and kerb < 0.5:
			_wait = 0.11
			var a: AudioStreamPlayer = _p.thump
			a.volume_db = clampf(-27.0 + hard * 11.0, -27.0, -4.0)
			a.pitch_scale = randf_range(0.85, 1.15)
			a.play()
	else:
		sl = [absf(s.slip_f) * v + absf(s.vy + s.a * s.yaw_rate) * 0.8, absf(s.slip_r) * maxf(v, s.wr * s.radius * 0.6) + absf(s.vy - s.b * s.yaw_rate) * 0.8]
		if s.surface < 0.6: loose = 1.0; sl = [0.0, 0.0]
	var touch: float = (on[0] + on[1] + on[2] + on[3]) * 0.25
	_level("roll", pow(k, 1.15) * 0.50 * (1.0 - loose) * touch * lerpf(1.0, 1.5, cabin), 0.62 + k * 0.75)
	_level("gravel", clampf(v / 9.0, 0.0, 1.0) * loose * 0.65 + (clampf(v / 30.0, 0.0, 1.0) * 0.30 * touch if wet else 0.0), 0.7 + k * 0.6)
	_level("kerb", kerb * clampf(v / 12.0, 0.0, 1.0) * 0.75, v * 0.223)
	for a in 2:
		# le pneu chante avant de crier : léger au seuil, franc en pleine glisse
		var q := clampf((sl[a] - 0.9) / 5.0, 0.0, 1.0) * (0.12 if wet else 1.0)
		_level(["sq_f", "sq_r"][a], pow(q, 0.8) * 0.26, [1.08, 0.93][a] * (0.86 + q * 0.26))
	_level("abs", 0.34 if soft and soft.abs_live else 0.0)
	var r := absf(s.total_ratio())
	var n := (s.wf if s.drv == "FWD" else s.wr) * r / TAU            # tours d'arbre primaire par seconde
	var str8 := s.build.gearbox == "sequentielle" or s.gear < 0
	_level("whine", clampf(absf(n) / 60.0, 0.0, 1.0) * clampf(absf(s.throttle) * 0.7 + 0.3, 0.0, 1.0) * (0.17 if str8 else 0.020), absf(n) * 23.0 / 400.0 * 0.45)
	_level("wind", k * k * 0.42 * lerpf(1.0, 0.75, cabin), 0.75 + k * 0.6)
