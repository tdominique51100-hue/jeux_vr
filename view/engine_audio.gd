class_name EngineAudio
extends Node
## Son de moteur synthétisé depuis l'ordre d'allumage : une impulsion d'échappement par explosion,
## retardée et dosée selon le banc, puis filtrée par la ligne. Aucun enregistrement.
## Des boucles sont calculées à plusieurs régimes, en charge et en décélération, puis mélangées.
const SR := 22050
const BANDS := 5

var spec: EngineSpec
var _players: Array = []       ## [bande][charge]
var _rpms := PackedFloat32Array()
var _whistle: AudioStreamPlayer
var _starter: AudioStreamPlayer
var _noise: AudioStreamPlayer
var _task := -1
var _result: Array = []
var _mutex := Mutex.new()
var _key := ""
var _want := ""
var _gain := 0.0
var _last_spool := 0.0
var _pop := 0.0
var volume := 1.0
var cabin := 0.0          ## 0 dehors, 1 dans l'habitacle
var _live: Object          ## SonMoteur (PC) : synthèse continue, échantillon par échantillon
var _out: AudioStreamPlayer
var _dead := false
var _sim_seen := 0
var _snap := 0.0           ## coup de fouet au moment où la distribution lâche
var _alive := true

func setup(s: EngineSpec) -> void:
	spec = s
	if _native(s): return
	if _players.is_empty():
		for b in BANDS:
			var pair := []
			for l in 2: pair.append(_player())
			_players.append(pair)
		_whistle = _player(); _starter = _player(); _noise = _player()
		_whistle.stream = _tone([1.0, 0.25, 0.1], 900.0, 0.02)
		_starter.stream = _tone([0.6, 0.5, 0.45, 0.3, 0.2], 210.0, 0.12)
		_noise.stream = _hiss()
	_rpms.resize(BANDS)
	for b in BANDS: _rpms[b] = lerpf(maxf(s.idle, 600.0), s.redline, pow(b / float(BANDS - 1), 1.25))
	_key = ""
	_request(_state_key(null), null)

## Vrai si la synthèse native est là (PC) ; sinon les boucles pré-calculées prennent le relais.
static func has_live() -> bool:
	return ClassDB.class_exists("SonMoteur")

static func sheet(s: EngineSpec) -> Dictionary:
	var ang := PackedFloat32Array()
	var bk := PackedInt32Array()
	var sl := PackedInt32Array()
	var a := s.firing_angles()
	var banks := 1
	for c in s.cyl:
		ang.append(a[c] if c < a.size() else 0.0)
		bk.append(s.bank_of(c + 1)); sl.append(s.slot_of(c + 1))
		banks = maxi(banks, bk[c] + 1)
	return {"angles": ang, "bancs": bk, "rangs": sl, "nb_bancs": banks, "cm3": float(maxi(s.cc, 600)), "rapport": maxf(s.cr, 7.0), "ch": float(s.hp), "ralenti": maxf(s.idle, 500.0), "rupteur": float(s.redline),
		"soupapes": float(s.valves), "diesel": s.is_diesel(), "turbo": s.has_turbo(), "compresseur": s.induction == "compresseur", "rotatif": s.is_rotary(), "electrique": s.is_ev(),
		"directe": s.feed in ["di", "rail", "pompe"], "plat": s.layout == "F", "chaine": s.drive in ["chaine", "cascade"], "culbute": s.valvetrain == "Culbuté", "graine": hash(s.id) & 0x7fffffff}

func _native(s: EngineSpec) -> bool:
	if not has_live(): return false
	if _out == null:
		_live = ClassDB.instantiate("SonMoteur")
		_out = AudioStreamPlayer.new()
		_out.stream = _live
		add_child(_out)
	_out.stop()
	_live.fiche(sheet(s))
	_out.play()
	return true

## Réglages envoyés au synthétiseur, dans l'ordre attendu par SonMoteur.regle.
static func controls(sim: EngineSim, vol: float, cab: float, speed := 1.0) -> PackedFloat32Array:
	var s := sim.spec
	var full := maxf(s.boost + float(sim.tune.turbo_kit), 0.3)
	var turn := sim.starter and sim.ignition and not sim.running and not sim.clicking and sim.removed.is_empty() and not s.is_ev()
	# courroie ou chaîne rompue : les soupapes cognent les pistons, puis des débris claquent dans le carter
	var wreck := clampf(sim.rpm / 200.0, 0.0, 1.0) if sim.fx.valves_dead else 0.0
	var cold := clampf((60.0 - sim.t_cool) / 80.0, 0.0, 1.0)
	return PackedFloat32Array([sim.rpm, clampf(sim.load_frac, 0.0, 1.0), clampf(sim.boost_bar, 0.0, 3.0), clampf(sim.spool / full, 0.0, 1.8), clampf(sim.pedal, 0.04, 1.0), cold,
		clampf(maxf(sim.fx.bottom_noise, sim.tn.bottom), 0.0, 1.5), clampf(maxf(sim.fx.top_noise, sim.tn.top), 0.0, 1.5), clampf(sim.fx.turbo_noise, 0.0, 1.5), clampf(sim.fx.boost_leak * sim.boost_bar * 0.4 + sim.fx.air_leak * 0.05, 0.0, 1.0),
		1.0 if sim.tune.exhaust else clampf((1.0 - sim.tn.exk) * 0.45, 0.0, 0.4), cab, vol if sim.rpm > 25.0 or turn else 0.0, speed, 1.0 if turn else 0.0, 1.0 if sim.running else 0.0, 0.85 if sim.cut else 0.0, wreck])

func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = -80.0
	add_child(p)
	return p

static func _wav(buf: PackedFloat32Array, gain := 1.0) -> AudioStreamWAV:
	var by := PackedByteArray()
	by.resize(buf.size() * 2)
	for i in buf.size(): by.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.data = by
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = buf.size()
	return w

static func _tone(harm: Array, f: float, rough: float) -> AudioStreamWAV:
	var n := int(SR / f) * 24
	var out := PackedFloat32Array()
	out.resize(n)
	var w := TAU * 24.0 / n
	for i in n:
		var v := 0.0
		for h in harm.size(): v += harm[h] * sin(w * i * (h + 1))
		out[i] = v * 0.4 + (randf() - 0.5) * rough
	return _wav(out)

static func _hiss() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(SR)
	var y := 0.0
	for i in SR:
		y += (randf_range(-1, 1) - y) * 0.45
		out[i] = y * 0.7
	return _wav(out)

func _state_key(sim: EngineSim) -> String:
	if sim == null: return "sain"
	var k := ""
	for m in sim.misfire: k += str(int(m * 3.0 + 0.2))
	return "%s|%d|%d|%d" % [k, int(sim.fx.bottom_noise * 2.9), int(sim.fx.top_noise * 2.9), int(sim.tune.exhaust)]

func _request(key: String, sim: EngineSim) -> void:
	_want = key
	if _task >= 0: return
	_key = key
	var mf := PackedFloat32Array()
	mf.resize(spec.cyl)
	if sim: mf = sim.misfire.duplicate()
	var low := sim.fx.bottom_noise if sim else 0.0
	var top := sim.fx.top_noise if sim else 0.0
	var open: bool = sim.tune.exhaust if sim else false
	_task = WorkerThreadPool.add_task(_render_all.bind(spec, _rpms.duplicate(), mf, low, top, open))

func _render_all(s: EngineSpec, rpms: PackedFloat32Array, mf: PackedFloat32Array, low: float, top: float, open: bool) -> void:
	var out := []
	for b in rpms.size():
		var pair := []
		for l in 2:
			if not _alive: return
			pair.append(_wav(render(s, rpms[b], float(l), mf, low, top, open)))
		out.append(pair)
	_mutex.lock()
	_result = out
	_mutex.unlock()

## Une boucle au régime n, en charge (1) ou au lâcher (0).
static func render(s: EngineSpec, n: float, load_k: float, mf: PackedFloat32Array, low: float, top: float, open := false) -> PackedFloat32Array:
	if s.is_ev(): return _render_ev(s, n, load_k)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.id) + int(n)
	var cyc := int(SR * 120.0 / n)
	var reps := maxi(int(ceil(SR * 0.42 / cyc)), 2)
	var total := cyc * reps
	var x := PackedFloat32Array()
	x.resize(total)
	var ang := s.firing_angles()
	var fires := []
	for c in s.cyl:
		fires.append([ang[c], c])
		if s.is_rotary(): fires.append([ang[c] + 360.0, c])
	# forme de l'impulsion d'échappement
	var dur := int(clampf(cyc * 0.30, 24.0, SR * 0.022))
	var pulse := PackedFloat32Array()
	pulse.resize(dur)
	var sharp := 5.5 if s.is_diesel() else (3.0 + 2.5 * load_k)
	for i in dur:
		var u := float(i) / dur
		pulse[i] = exp(-sharp * u) * sin(TAU * u * 1.15) * (1.0 - u) * 1.9
	var amp := lerpf(0.42, 1.0, load_k)
	var bank_gain := [1.0, 0.78, 0.9, 0.7]
	var rough := 0.10 + 0.10 * (1.0 - load_k)
	for r in reps:
		for f in fires:
			var c: int = f[1]
			var bk := s.bank_of(c + 1)
			var delay := bk * 0.0021 * SR + s.slot_of(c + 1) * 0.00022 * SR
			var at := int(r * cyc + float(f[0]) / 720.0 * cyc + delay + rng.randf_range(-0.004, 0.004) * cyc)
			var g: float = amp * (bank_gain[bk] as float) * (1.0 - mf[c]) * rng.randf_range(1.0 - rough, 1.0 + rough)
			g += mf[c] * 0.12
			for i in dur: x[(at + i) % total] += pulse[i] * g * (1.0 + rng.randf_range(-0.22, 0.22) * load_k)
			if s.is_diesel():
				# claquement de combustion
				for i in 70: x[(at + i) % total] += rng.randf_range(-1, 1) * exp(-i * 0.07) * 0.34 * lerpf(0.75, 1.0, load_k) * (1.0 - mf[c])
	# ligne d'échappement : tuyau accordé + silencieux
	var pipe := int(SR * clampf(0.0062 + s.cc * 0.0000005, 0.006, 0.0105))
	var pipe2 := int(pipe * 0.41)
	var fb := -0.46 if s.hp > 180 else -0.34
	var cut := lerpf(0.13, 0.42, load_k) * (1.35 if open or s.hp > 400 else 1.0)
	if s.has_turbo(): cut *= 0.72
	if s.is_rotary(): cut *= 1.5
	cut = minf(cut, 0.8)
	var y := PackedFloat32Array()
	y.resize(total)
	var lp := 0.0
	var lp2 := 0.0
	var hp := 0.0
	for pass_i in 2:
		for i in total:
			var v := x[i] + fb * y[(i - pipe + total) % total] + 0.16 * y[(i - pipe2 + total) % total]
			lp += (v - lp) * cut
			y[i] = lp
	var out := PackedFloat32Array()
	out.resize(total)
	for i in total * 2:
		var j := i % total
		lp2 += (y[j] - lp2) * 0.06
		hp += (y[j] - hp) * 0.006
		out[j] = y[j] * 0.75 + lp2 * 1.1 - hp * 1.6
	# bruits mécaniques : soupapes, coussinets
	var ev := s.cyl * 2
	var tick := (0.030 if s.valvetrain != "Culbuté" else 0.05) + top * 0.30
	for r in reps:
		for k in ev:
			var at := int((r + float(k) / ev) * cyc)
			var g := tick * rng.randf_range(0.6, 1.0)
			for i in 40: out[(at + i) % total] += sin(i * 1.55) * exp(-i * 0.13) * g
		if low > 0.2:
			for f in fires:
				var at := int((r + float(f[0]) / 720.0) * cyc)
				for i in 260: out[(at + i) % total] += sin(i * 0.105) * exp(-i * 0.018) * low * 0.55
	var peak := 0.05
	for v in out: peak = maxf(peak, absf(v))
	for i in total:
		var v := out[i] / peak * 1.5
		out[i] = v / (1.0 + absf(v)) * 1.35
	return out

static func _render_ev(s: EngineSpec, n: float, load_k: float) -> PackedFloat32Array:
	var f := maxf(n / 60.0 * 4.0, 40.0)
	var per := int(SR / f)
	var total := per * maxi(int(SR * 0.4 / per), 4)
	var turns := roundf(total * f / SR)
	var out := PackedFloat32Array()
	out.resize(total)
	for i in total:
		var a := TAU * turns * i / total
		out[i] = (sin(a) * 0.32 + sin(a * 3.0) * 0.12 + sin(a * 6.0) * 0.16 * load_k + sin(a * 11.0) * 0.05) * lerpf(0.4, 0.9, load_k)
	return out

func update(sim: EngineSim, dt: float) -> void:
	if spec == null: return
	if _live:
		if not _out.playing: _out.play()
		var c := controls(sim, volume * 0.85, cabin, Engine.time_scale)
		if sim.fx.valves_dead and not _dead: _snap = 0.45 if _sim_seen == sim.get_instance_id() else 0.0
		_dead = sim.fx.valves_dead
		_sim_seen = sim.get_instance_id()
		_snap = maxf(_snap - dt, 0.0)
		if _snap > 0.0: c[17] = 9.0
		_live.regle(c, sim.misfire)
		return
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_mutex.lock()
		var res := _result
		_result = []
		_mutex.unlock()
		for b in res.size():
			for l in 2:
				var p: AudioStreamPlayer = _players[b][l]
				p.stream = res[b][l]
	_check -= dt
	if _check <= 0.0 and sim.running:
		_check = 0.7
		var k := _state_key(sim)
		if k != _key: _request(k, sim)
	var n := sim.rpm
	var on := n > 40.0
	var tgt := (0.55 if sim.running else 0.28) if on else 0.0
	if spec.is_ev(): tgt = clampf(n / 3000.0, 0.0, 0.35) if sim.running else 0.0
	_gain = lerpf(_gain, tgt * (0.75 + 0.45 * clampf(sim.load_frac, 0.0, 1.0)), clampf(dt * 12.0, 0.0, 1.0))
	var ld := clampf(sim.load_frac * 1.25 - 0.1, 0.0, 1.0)
	if sim.cut: ld *= 0.3
	var hi := BANDS - 1
	var lo := 0
	for b in BANDS - 1:
		if n >= _rpms[b]: lo = b
	hi = mini(lo + 1, BANDS - 1)
	var t := clampf((n - _rpms[lo]) / maxf(_rpms[hi] - _rpms[lo], 1.0), 0.0, 1.0)
	for b in BANDS:
		var wb := (cos(t * PI * 0.5) if b == lo else (sin(t * PI * 0.5) if b == hi and hi != lo else 0.0))
		for l in 2:
			var wl := sqrt(ld) if l == 1 else sqrt(1.0 - ld)
			_mix(_players[b][l], _gain * wb * wl * volume, clampf(n / _rpms[b], 0.12, 3.5))
	var st := sim.starter and sim.ignition and not sim.running and not sim.clicking and sim.removed.is_empty() and not spec.is_ev()
	_mix(_starter, (0.20 if st else 0.0) * volume, clampf(0.45 + n / 420.0, 0.3, 1.8))
	var bst := sim.boost_bar
	var spd := clampf(sim.spool / maxf(spec.boost + float(sim.tune.turbo_kit), 0.3), 0.0, 1.6)
	var wh := 0.0
	if spec.is_boosted() or sim.tune.turbo_kit > 0.0: wh = spd * 0.045 + sim.fx.turbo_noise * 0.16 * float(sim.running)
	_mix(_whistle, wh * volume * float(on), clampf(1.0 + spd * 4.5 + sim.fx.turbo_noise * 0.8, 0.4, 7.0) if spec.induction != "compresseur" else clampf(n / 1500.0, 0.3, 5.0))
	if _last_spool - sim.spool > 0.02 and sim.pedal < 0.2 and sim.spool > 0.25: _pop = 0.25
	_last_spool = sim.spool
	_pop = maxf(_pop - dt * 0.6, 0.0)
	var leak := maxf(sim.fx.boost_leak * bst * 0.4, sim.fx.air_leak * 0.05) * float(sim.running)
	_mix(_noise, (_pop + leak + sim.air_gps * 0.00012) * volume, 0.8 + _pop * 1.5)

var _check := 0.5

func _mix(p: AudioStreamPlayer, g: float, pitch: float) -> void:
	if p.stream == null: return
	if g < 0.002:
		if p.playing: p.stop()
		return
	p.volume_db = linear_to_db(g)
	p.pitch_scale = pitch
	if not p.playing: p.play()

func silence() -> void:
	if _out: _out.stop()
	if _live: return
	for pr in _players:
		for p in pr: p.stop()
	for p in [_whistle, _starter, _noise]:
		if p: p.stop()

func _exit_tree() -> void:
	_alive = false
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
