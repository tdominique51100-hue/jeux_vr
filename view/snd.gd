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

## Portière : déclic de gâche, puis coup sourd de la tôle et du joint.
static func door() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("portiere", 0.42, func(t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.16
		var u: float = t - 0.07
		var o: float = (sin(t * TAU * 1900.0) * 0.4 + randf_range(-1, 1) * 0.5) * exp(-t * 160.0) * 0.5
		if u > 0.0: o += (sin(u * TAU * 74.0) * 0.9 + sin(u * TAU * 121.0) * 0.35) * exp(-u * 19.0) + lp[0] * 1.6 * exp(-u * 26.0) + sin(u * TAU * 640.0) * 0.10 * exp(-u * 34.0)
		return o)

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

## Roulement : grondement de la carcasse et souffle de la sculpture sur l'enrobé.
static func roll() -> AudioStreamWAV:
	var s := [0.0, 0.0, 0.0, 0.0]
	return _wav("roulement", 3.0, func(t):
		var x := randf_range(-1, 1)
		s[0] += (x - s[0]) * 0.045
		s[1] += (x - s[1]) * 0.25; s[2] += (s[1] - s[2]) * 0.10
		s[3] = s[3] * 0.985 + x * 0.02
		return (s[0] * 1.5 + (s[1] - s[2]) * 0.55 + s[3] * sin(t * TAU * 150.0) * 1.6) * 0.55, true)

## Gravier et herbe : souffle granuleux et cailloux sous la caisse.
static func gravel() -> AudioStreamWAV:
	var s := [0.0, 0.0, 0.0]
	return _wav("gravier", 2.5, func(_t):
		s[0] += (randf_range(-1, 1) - s[0]) * 0.30
		s[1] *= 0.986
		if randf() < 0.004: s[1] = randf_range(0.3, 1.0)
		s[2] += (randf_range(-1, 1) * s[1] - s[2]) * 0.5
		return s[0] * 0.28 + s[2] * 1.1, true)

## Vibreur : un coup par cran ; la hauteur suit la vitesse. Dix crans par seconde à vitesse normale.
static func kerb() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("vibreur", 1.0, func(t):
		var u := fmod(t * 10.0, 1.0) / 10.0
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.18
		return sin(u * TAU * 78.0) * exp(-u * 32.0) * 0.8 + lp[0] * exp(-u * 45.0) * 0.8, true)

## Débattement encaissé par la suspension.
static func thump() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("suspension", 0.22, func(t):
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.10
		return sin(t * TAU * (74.0 - t * 110.0)) * exp(-t * 24.0) * 0.9 + lp[0] * exp(-t * 40.0) * 0.9)

## Crissement : la gomme colle et décroche des centaines de fois par seconde, jamais tout à fait à la même cadence.
static func screech() -> AudioStreamWAV:
	var s := [0.0, 0.0, 0.0, 0.0]
	return _wav("crissement", 2.0, func(t):
		s[2] += (randf_range(-1, 1) - s[2]) * 0.004
		var f: float = 760.0 + s[2] * 900.0
		s[0] = fmod(s[0] + f / 22050.0, 1.0)
		s[1] = fmod(s[1] + f * 1.483 / 22050.0, 1.0)
		s[3] += (randf_range(-1, 1) - s[3]) * 0.35
		var a: float = (2.0 * s[0] - 1.0) * 0.30 + sin(s[0] * TAU) * 0.35 + sin(s[1] * TAU) * 0.22
		var edge := minf(minf(t, 2.0 - t) * 40.0, 1.0)
		return (a * (0.75 + s[2] * 2.0) + s[3] * 0.30) * lerpf(0.6, 1.0, edge) * 0.8, true)

## Pompe d'antiblocage : claquements à une douzaine de hertz.
static func abs_pump() -> AudioStreamWAV:
	var lp := [0.0]
	return _wav("abs", 1.0, func(t):
		var u := fmod(t * 13.0, 1.0) / 13.0
		lp[0] += (randf_range(-1, 1) - lp[0]) * 0.28
		return lp[0] * exp(-u * 60.0) * 0.9 + sin(t * TAU * 118.0) * 0.10 + sin(u * TAU * 160.0) * exp(-u * 70.0) * 0.35, true)

## Sifflement des pignons.
static func whine() -> AudioStreamWAV:
	return _wav("pignons", 1.0, func(t): return sin(t * TAU * 400.0) * 0.5 + sin(t * TAU * 800.0) * 0.22 + sin(t * TAU * 1200.0) * 0.10 + sin(t * TAU * 404.0) * 0.12, true)
