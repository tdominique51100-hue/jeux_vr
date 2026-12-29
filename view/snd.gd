class_name Snd
extends RefCounted
## Bruitages de synthèse : pas, cliquet, déclic de clé dynamométrique, tôle froissée, pluie.
static var _c := {}

static func _wav(name: String, secs: float, f: Callable, loop := false) -> AudioStreamWAV:
	if _c.has(name): return _c[name]
	var n := int(secs * 22050)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n: d.encode_s16(i * 2, int(clampf(f.call(i / 22050.0), -0.98, 0.98) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = d
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	_c[name] = w
	return w

static func step() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("pas", 0.16, func(t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.22
		return lp[0] * exp(-t * 34.0) * 0.9 + sin(t * TAU * 82.0) * exp(-t * 42.0) * 0.5)

static func ratchet() -> AudioStreamWAV:
	return _wav("cliquet", 0.045, func(t): return (randf_range(-1, 1) * 0.35 + sin(t * TAU * 3150.0) * 0.4 + sin(t * TAU * 5230.0) * 0.25) * exp(-t * 190.0))

static func click() -> AudioStreamWAV:
	return _wav("clac", 0.12, func(t): return (sin(t * TAU * 1480.0) * 0.5 + sin(t * TAU * 2710.0) * 0.35 + randf_range(-1, 1) * 0.25 * exp(-t * 300.0)) * exp(-t * 70.0))

static func crash() -> AudioStreamWAV:
	var lp := [0.0, 0.0]
	return _wav("choc", 1.1, func(t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.35
		var grain := 1.0 if fmod(t * 47.0 + sin(t * 90.0), 1.0) < 0.45 else 0.35
		return lp[0] * grain * exp(-t * 5.0) * 1.1 + sin(t * TAU * (64.0 - t * 22.0)) * exp(-t * 11.0) * 0.8 + (sin(t * TAU * 910.0) + sin(t * TAU * 1370.0)) * 0.10 * exp(-t * 7.0))

static func rain() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("pluie", 2.0, func(_t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.55
		return lp[0] * 0.30 + (randf_range(-0.5, 0.5) if randf() < 0.004 else 0.0), true)

static func wind() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("vent", 2.0, func(_t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.06
		return lp[0] * 1.6, true)
