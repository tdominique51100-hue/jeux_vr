class_name Signals
extends RefCounted
## Signaux d'oscilloscope reconstruits à partir de l'état simulé du moteur, en fonction de l'angle vilebrequin (0 à 720°).
const LIST := {"pression": ["Pression cylindre 1", "bar"], "pmh": ["Capteur de régime (60-2 dents)", "V"], "aac": ["Capteur d'arbre à cames", "V"],
	"bobine": ["Primaire de bobine 1", "V"], "inj": ["Injecteur 1", "V"], "courant": ["Courant de démarreur", "A"], "volts": ["Tension batterie", "V"], "map": ["Pression d'admission", "kPa"]}

## Volume du cylindre rapporté au volume mort.
static func volume(s: EngineSpec, deg: float) -> float:
	var a := deg_to_rad(deg)
	var l := 3.4
	return 1.0 + (s.cr - 1.0) * 0.5 * (1.0 - cos(a) + l - sqrt(l * l - pow(sin(a), 2.0)))

## Pression dans le cylindre c (0 = premier) en bar : compression polytropique, combustion de Wiebe, détente, échappement.
static func pressure(e: EngineSim, c: int, theta: float) -> float:
	var s := e.spec
	if s.is_ev() or s.cyl == 0: return 0.0
	var a := fposmod(theta - e.angles[c] + 360.0, 720.0) - 360.0   # 0 = point mort haut combustion
	var p0 := maxf(e.map_kpa, 8.0) * 0.01
	var pe := 1.03 + e.boost_bar * 0.8 * float(s.has_turbo())
	var turn := clampf(e.rpm / 60.0, 0.0, 1.0)
	if turn <= 0.0: return 1.013
	if a < -180.0: return p0
	if a > 180.0: return pe
	var cp: float = e.fx.comp[c]
	var vbdc := volume(s, 180.0)
	var v := volume(s, a)
	var tight := lerpf(0.35, 1.0, clampf(cp, 0.0, 1.0))
	var comp := p0 * pow(vbdc / v, 1.33 * tight)
	var fire: float = (1.0 - e.misfire[c]) * float(e.running)
	var adv := -10.0 if not s.is_diesel() else -3.0
	var dur := 55.0
	var x := 1.0 - exp(-5.0 * pow(clampf((a - adv) / dur, 0.0, 1.0), 3.0)) if a > adv else 0.0
	# apport de chaleur ramené au volume mort
	var rise := fire * x * p0 * s.cr * (3.0 if not s.is_diesel() else 1.9 * clampf(e.load_frac + 0.15, 0.1, 1.2)) * (1.0 - 0.02 * e.knock_ret)
	var p := comp + rise * pow(1.15 / v, 1.28) * 1.2
	if e.knock > 1.0 and a > 8.0 and a < 50.0: p += sin(a * 2.6) * exp(-(a - 8.0) * 0.09) * minf(e.knock, 8.0) * 1.1
	if a > 140.0: p = lerpf(p, pe, smoothstep(140.0, 180.0, a))
	return p

static func value(e: EngineSim, id: String, theta: float) -> float:
	var s := e.spec
	var on := e.ignition
	var turning := e.rpm > 20.0
	match id:
		"pression": return pressure(e, 0, theta)
		"pmh":
			if not turning or not e.fx.crank_signal: return 0.0
			var t := fposmod(theta, 360.0) / 6.0
			var amp := clampf(e.rpm / 1500.0, 0.08, 1.0) * 12.0
			var k := fposmod(t, 60.0)
			if k > 57.6 and k < 59.6: return amp * 0.10 * sin((k - 57.6) * PI)
			return amp * sin(t * TAU) * (1.35 if k < 0.8 or k > 59.6 else 1.0)
		"aac":
			if not on: return 0.0
			var t := fposmod(theta + e.fx.cam_offset, 720.0)
			for w in [[20, 80], [200, 230], [380, 440], [560, 650]]: if t > w[0] and t < w[1]: return 0.2
			return 5.0
		"bobine":
			if s.is_diesel() or s.is_ev() or not on: return 0.0
			if not turning: return e.volts
			var a := fposmod(theta - e.angles[0] + 360.0, 720.0) - 360.0
			var dwell := clampf(e.rpm * 6.0 * 0.0028, 12.0, 110.0)
			var spk := -14.0
			if e.fx.spark[0] < 0.05: return e.volts
			if a > spk - dwell and a < spk: return 0.9
			var ms := (a - spk) / maxf(e.rpm * 0.006, 0.1)
			if ms >= 0.0 and ms < 0.06: return 340.0 * lerpf(0.55, 1.0, e.fx.spark[0])
			if ms >= 0.06 and ms < 1.4: return e.volts + 24.0 + 4.0 * sin(ms * 40.0) * exp(-ms * 3.0)
			if ms >= 1.4 and ms < 3.0: return e.volts + 22.0 * cos((ms - 1.4) * 14.0) * exp(-(ms - 1.4) * 2.2)
			return e.volts
		"inj":
			if s.feed in ["carbu", "pompe", "ev"] or not on: return 0.0
			if not turning or e.cut: return e.volts
			var a := fposmod(theta - e.angles[0] - 330.0, 720.0)
			var ms := a / maxf(e.rpm * 0.006, 0.1)
			var open := 0.8 + 9.0 * e.fuel_gps / maxf(e.fuel_ref * 1000.0, 1e-6) * e.spec.hp_rpm / maxf(e.rpm, 200.0) / 1.2
			if ms < open: return 0.6
			if ms < open + 0.12: return 68.0
			if ms < open + 1.2: return e.volts + 26.0 * exp(-(ms - open) * 4.0) + (3.0 if absf(ms - open - 0.55) < 0.08 else 0.0)
			return e.volts
		"courant":
			if not e.starter or e.clicking or e.rpm > 420.0 or not e.ignition: return 0.0
			var sum := 0.0
			for c in s.cyl:
				var a := fposmod(theta - e.angles[c] + 360.0, 720.0) - 360.0
				if a > -120.0 and a < 0.0: sum += e.fx.comp[c] * sin((a + 120.0) / 120.0 * PI)
			return 95.0 + s.geometric_cc() * 0.018 * (0.8 + sum * 1.6)
		"volts": return e.volts + (0.12 * absf(sin(deg_to_rad(theta * 6.0))) if e.running and e.fx.alt > 0.3 else 0.0)
		"map":
			var w := 0.0
			if turning: w = sin(deg_to_rad(theta) * s.cyl * 0.5) * clampf(1500.0 / maxf(e.rpm, 300.0), 0.1, 2.0) * 2.2
			return e.map_kpa + w
	return 0.0
