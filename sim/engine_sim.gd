class_name EngineSim
extends RefCounted
## Simulation d'un moteur, sans aucun lien avec l'affichage.
## Modèle à valeurs moyennes : remplissage, combustion par cylindre, frottements, turbo,
## thermique, huile, électricité, usure. Calé pour retrouver la courbe constructeur.

const P0 := 101.3          ## kPa
const RGAS := 0.287        ## kPa.m3/(kg.K)
const DT := 1.0 / 240.0
const NPT := 110            ## points des tables de calage

signal broke(fault_id: String, text: String)

var spec: EngineSpec
var fx: Fx
var faults: Array[Dictionary] = []

# Commandes
var ignition := false
var starter := false
var pedal := 0.0
var load_torque := 0.0     ## couple résistant extérieur en Nm
var ext_inertia := 0.0
var hold_rpm := -1.0       ## régime imposé (banc)
var removed := {}          ## pièces déposées

# Réglages
var tune := Tuning.defaults()
var tn: Tuning.Mods        ## effets calculés des réglages
var u := {}                ## réglages valables pour ce moteur, les autres remis d'origine
var launch_on := false     ## voiture tenue sur la ligne de départ
var _vd0 := 0.0
var _inertia0 := 0.0
var _hash := 0
var _tick := 0
var _ped := 0.0
var knock_margin := 9.0    ## degrés avant cliquetis
var egt_t := 20.0          ## température d'échappement stabilisée
var starved := 1.0         ## carburant délivré / demandé

# Environnement
var t_amb := 20.0
var airflow := 0.0         ## vitesse de l'air sur le radiateur en m/s
var heat_speed := 1.0      ## accélération du temps thermique
var wear_on := true

# État
var rpm := 0.0
var theta := 0.0           ## angle vilebrequin 0 à 720
var running := false
var map_kpa := P0
var boost_bar := 0.0
var spool := 0.0
var lam := 1.0
var trim := 0.0
var t_cool := 20.0
var t_oil := 20.0
var t_charge := 30.0
var oil_l := 1.0           ## niveau relatif
var cool_l := 1.0
var oil_bar := 0.0
var volts := 12.6
var soc := 0.95
var fuel_rail := 0.0       ## pression relative
var glow := 0.0
var torque := 0.0          ## couple net au vilebrequin
var knock := 0.0
var knock_ret := 0.0
var egt := 20.0
var load_frac := 0.0
var fuel_gps := 0.0
var air_gps := 0.0
var smoke := Vector3.ZERO  ## noire, bleue, blanche
var misfire := PackedFloat32Array()
var wear := {"coussinets": 0.0, "pistons": 0.0, "joint": 0.0, "turbo": 0.0, "soupapes": 0.0, "bobines": 0.0, "pompe": 0.0}
var cut := false
var clicking := false

# Calage
var vd := 0.0
var tq_ref := PackedFloat32Array()
var ve_t := PackedFloat32Array()
var bst_t := PackedFloat32Array()
var x_max := 9000.0
var a_max := 0.0
var a_idle := 0.0
var flow_ref := 1.0
var fuel_ref := 1.0
var starter_t0 := 100.0
var inertia := 0.15
var idle_int := 0.0
var gov_int := 0.0
var angles := PackedFloat32Array()
var heat_max := 1.0
var lam_fl := 1.0
var _acc := 0.0

static var _cache := {}

## Oublie le calage d'un moteur dont la fiche a changé.
static func forget(id: String) -> void:
	_cache.erase(id)
	_turbo_refs.erase(id)

func _init(s: EngineSpec) -> void:
	spec = s
	fx = Fx.new(s.cyl)
	misfire.resize(s.cyl)
	angles = s.firing_angles()
	vd = s.swept_720()
	inertia = 0.05 if s.is_ev() else (0.03 + vd * 1000.0 * (0.032 if s.redline > 6000 else 0.055))
	if s.id == "u_1340": inertia = 0.03
	_vd0 = vd; _inertia0 = inertia
	tn = Tuning.Mods.new(s, tune); u = tune
	heat_max = s.watts() * 0.75
	lam_fl = 1.32 if s.is_diesel() else 0.88
	if not s.is_ev(): _calibrate()

## Relit les réglages s'ils ont changé.
func retune() -> void:
	var h := tune.hash()
	if h == _hash: return
	_hash = h
	u = Tuning.only(spec, tune)
	tn = Tuning.Mods.new(spec, u)
	vd = _vd0 * tn.vd
	inertia = _inertia0 * tn.inertia

# ------------------------------------------------------------------ calage

## Interpolation cubique monotone (Fritsch-Carlson).
static func pchip(xs: PackedFloat64Array, ys: PackedFloat64Array, x: float) -> float:
	var n := xs.size()
	if x <= xs[0]: return ys[0]
	if x >= xs[n - 1]: return ys[n - 1]
	var i := 0
	while x > xs[i + 1]: i += 1
	var slope := func(k: int) -> float:
		if k == 0 or k == n - 1: return 0.0 if k == 0 else (ys[n - 1] - ys[n - 2]) / (xs[n - 1] - xs[n - 2])
		var d0 := (ys[k] - ys[k - 1]) / (xs[k] - xs[k - 1])
		var d1 := (ys[k + 1] - ys[k]) / (xs[k + 1] - xs[k])
		if d0 * d1 <= 0.0: return 0.0
		return 2.0 * d0 * d1 / (d0 + d1)
	var h := xs[i + 1] - xs[i]
	var t := (x - xs[i]) / h
	var m0: float = slope.call(i) * h
	var m1: float = slope.call(i + 1) * h
	var t2 := t * t
	var t3 := t2 * t
	return (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * m1

func _target_curve() -> void:
	var s := spec
	var tp := s.watts() / (s.hp_rpm * TAU / 60.0)
	tp = minf(tp, s.nm * 1.01)
	var low := 0.74 if s.valves > 2 else 0.82
	if s.is_boosted() and s.induction != "compresseur":
		low = clampf(1.05 / (1.0 + s.boost * 0.85), 0.42, 0.85)
	var lo_rpm := minf(1000.0, s.nm_rpm * 0.6)
	var red := maxf(s.redline, s.hp_rpm * 1.04)
	var t_red := tp * (s.hp_rpm / red) * maxf(1.0 - 1.4 * (red / s.hp_rpm - 1.0), 0.45)
	var xs := PackedFloat64Array([lo_rpm * 0.3, lo_rpm, s.nm_rpm, s.hp_rpm, red, red * 1.25])
	var ys := PackedFloat64Array([s.nm * low * 0.7, s.nm * low, s.nm, tp, t_red, t_red * 0.35])
	x_max = red * 1.25
	tq_ref.resize(NPT)
	for i in NPT: tq_ref[i] = pchip(xs, ys, _rpm_at(i))

func _rpm_at(i: int) -> float: return x_max * float(i) / (NPT - 1)

func _lut(t: PackedFloat32Array, n: float) -> float:
	var f := clampf(n / x_max * (NPT - 1), 0.0, NPT - 1.001)
	var i := int(f)
	return lerpf(t[i], t[i + 1], f - i)

func _eta() -> float:
	if spec.is_diesel(): return 0.74 * (1.0 - pow(spec.cr + tn.cr, -0.35))
	return 0.71 * (1.0 - pow(spec.cr + tn.cr, -0.35)) * (0.9 if spec.is_rotary() else 1.0)

## Énergie libérée par kg d'air selon la richesse (J).
func _q_air(l: float) -> float:
	if spec.is_diesel(): return 2.95e6 / maxf(l, 1.1)
	return 2.96e6 * _k_lambda(l)

func _k_lambda(l: float) -> float:
	if l < 0.55 or l > 1.75: return 0.0
	if l < 1.0:
		var d := (0.88 - l) / 0.12
		return 1.04 - 0.04 * d * d if l >= 0.88 else maxf(1.04 - 0.055 * d * d, 0.0)
	var k := 1.0 / l
	if l > 1.25: k *= clampf(1.0 - (l - 1.25) * 2.0, 0.0, 1.0)
	return k

func _visc(t: float) -> float: return clampf(exp((90.0 - t) * 0.0165), 0.75, 5.0)

## Pression moyenne de frottement en kPa.
func _fmep(n: float, m: float, visc: float) -> float:
	var sp := 2.0 * spec.stroke * 0.001 * n / 60.0
	var pmax := m * 0.01 * pow(spec.cr, 1.25) * 2.4
	var f := (0.33 + 0.0035 * pmax + 0.05 * sp + 0.0016 * sp * sp) * (0.72 + 0.28 * visc) * tn.fric
	if spec.is_rotary(): f *= 0.75
	return (f + 0.6 * exp(-n / 150.0)) * 100.0

func _p_exh(flow_frac: float, b: float) -> float:
	return P0 + 14.0 * flow_frac * flow_frac * tn.exk + b * 100.0 * (0.9 * tn.bpk if spec.has_turbo() or u.turbo_kit > 0.0 else 0.0)

func _ret_nom(m: float) -> float:
	return (5.0 if spec.is_boosted() else 2.5) * clampf(m / P0 - 0.3, 0.0, 1.0)

func _ign_eff(ret: float) -> float: return clampf(1.0 - 0.0006 * ret * ret, 0.0, 1.0)

func _low_loss(n: float) -> float: return 1.0 - 0.16 * exp(-n / 900.0)

func _residual(m: float) -> float:
	var d := clampf(1.0 - m / P0, 0.0, 1.0)
	return 1.0 - 0.4 * d * d * d

func _t_charge_at(b: float) -> float: return 30.0 + 20.0 * b

## Couple net pour une masse d'air par cycle (kg), une pression d'admission et un régime donnés, à chaud.
func _net(air: float, m: float, n: float, b: float, visc: float) -> float:
	var q := air * _q_air(lam_fl) * _eta() * _low_loss(n) * _residual(m)
	if not spec.is_diesel(): q *= _ign_eff(_ret_nom(m))
	var ff := air * n / (flow_ref * maxf(spec.hp_rpm, 1.0))
	var pump := (_p_exh(ff, b) - m) * vd * 1000.0
	var sc := 0.09 * b * 100.0 * vd * 1000.0 * 4.0 if spec.induction == "compresseur" else 0.0
	return (q - pump - sc - _fmep(n, m, visc) * vd * 1000.0) / (4.0 * PI)

func _calibrate() -> void:
	if _cache.has(spec.id):
		var c: Array = _cache[spec.id]
		tq_ref = c[0]; ve_t = c[1]; bst_t = c[2]; x_max = c[3]; a_max = c[4]; a_idle = c[5]
		flow_ref = c[6]; fuel_ref = c[7]; starter_t0 = c[8]
		return
	_target_curve()
	ve_t.resize(NPT); bst_t.resize(NPT)
	flow_ref = vd * 1.2 * (1.0 + spec.boost)
	for pass_i in 4:
		var ref_turbo := 1.0
		var a_ref := _solve_air(spec.nm_rpm, spec.boost)
		ref_turbo = a_ref * spec.nm_rpm
		for i in NPT:
			var n := maxf(_rpm_at(i), 200.0)
			var b := spec.boost
			var air := _solve_air(n, b)
			if spec.has_turbo(): b = minf(b, _boost_avail(air * n / ref_turbo, spec.boost))
			elif spec.induction == "compresseur": b *= clampf(n / spec.nm_rpm, 0.0, 1.0)
			air = _solve_air(n, b)
			var mp := P0 * 0.985 + b * 100.0
			var ve := air / (vd * mp / (RGAS * (_t_charge_at(b) + 273.0)))
			if spec.is_boosted() and ve < 0.82:
				b = maxf(b - (0.82 - ve) * (1.0 + b), 0.0)
				air = _solve_air(n, b)
				mp = P0 * 0.985 + b * 100.0
				ve = air / (vd * mp / (RGAS * (_t_charge_at(b) + 273.0)))
			ve_t[i] = ve
			bst_t[i] = b
		_turbo_ref = ref_turbo
		flow_ref = _solve_air(spec.hp_rpm, _lut(bst_t, spec.hp_rpm))
	# Papillon : 1,5 % de perte de charge à puissance maxi
	var mdot := flow_ref * spec.hp_rpm / 120.0
	a_max = mdot / _throttle_flux(P0 + _lut(bst_t, spec.hp_rpm) * 100.0, 0.985)
	fuel_ref = flow_ref * spec.hp_rpm / 120.0 / (14.5 * lam_fl)
	# Section de ralenti : équilibre du couple à chaud
	var lo := 8.0
	var hi := P0
	for k in 24:
		var mid := (lo + hi) * 0.5
		var air := _lut(ve_t, spec.idle) * vd * mid / (RGAS * 303.0)
		var q := air * 2.96e6 * _eta() * _low_loss(spec.idle) * _residual(mid) * _ign_eff(12.0)
		var net := q - (P0 - mid) * vd * 1000.0 - _fmep(spec.idle, mid, 1.0) * vd * 1000.0
		if net > 0.0: hi = mid
		else: lo = mid
	var air_i := _lut(ve_t, spec.idle) * vd * hi / (RGAS * 303.0)
	a_idle = air_i * spec.idle / 120.0 / _throttle_flux(P0, hi / P0)
	starter_t0 = 3.1 * _fmep(200.0, P0, 1.6) * vd * 1000.0 / (4.0 * PI) + 6.0
	_cache[spec.id] = [tq_ref, ve_t, bst_t, x_max, a_max, a_idle, flow_ref, fuel_ref, starter_t0]
	_turbo_refs[spec.id] = _turbo_ref

var _turbo_ref := 1.0
static var _turbo_refs := {}

func _solve_air(n: float, b: float) -> float:
	var target := _lut(tq_ref, n)
	var m := P0 * 0.985 + b * 100.0
	var lo := 0.0
	var hi := vd * 12.0
	for k in 30:
		var mid := (lo + hi) * 0.5
		if _net(mid, m, n, b, 1.0) > target: hi = mid
		else: lo = mid
	return hi

func _boost_avail(ratio: float, bmax: float) -> float:
	return bmax * pow(maxf(ratio * 1.18, 0.0), 1.35)

## Débit massique par m2 (kg/s) à travers un orifice, pression amont en kPa.
func _throttle_flux(p_up: float, pr: float) -> float:
	pr = clampf(pr, 0.0, 1.0)
	var c := p_up * 1000.0 / sqrt(287.0 * 303.0) * 0.85
	if pr < 0.5283: return c * 0.6847
	return c * sqrt(maxf(7.0 * (pow(pr, 1.42857) - pow(pr, 1.71429)), 0.0))

# ------------------------------------------------------------------ pannes

func add_fault(id: String, cyl := 0, sev := 1.0) -> void:
	for f in faults:
		if f.id == id and (f.cyl == cyl or not FaultDB.per_cyl(id)):
			f.sev = maxf(f.sev, sev)
			refresh_faults()
			return
	faults.append({"id": id, "cyl": cyl, "sev": sev})
	if id == "batterie": soc = minf(soc, 0.25)
	if id == "alternateur": soc = minf(soc, 0.3)
	if id == "fuite_huile": oil_l = minf(oil_l, 0.62)
	if id == "carter_perce": oil_l = minf(oil_l, 0.45)
	if id == "fuite_ldr": cool_l = minf(cool_l, 0.7)
	refresh_faults()

func refresh_faults() -> void:
	fx = Fx.new(spec.cyl)
	for f in faults: FaultDB.apply(fx, f, spec)

## Remplacer une pièce supprime toutes les pannes qui y sont liées. Rend le nombre de pannes levées.
func replace_part(part: String) -> int:
	var before := faults.size()
	faults.assign(faults.filter(func(f): return FaultDB.part(f.id) != part))
	match part:
		"batterie": soc = 0.95
		"carter_huile", "coussinets", "pompe_huile": oil_l = 1.0
		"durites", "radiateur", "pompe_eau", "thermostat", "joint_culasse": cool_l = 1.0
	if part == "coussinets": wear.coussinets = 0.0
	if part == "pistons": wear.pistons = 0.0
	if part == "turbo": wear.turbo = 0.0
	if part == "joint_culasse": wear.joint = 0.0
	if part == "culasse": wear.soupapes = 0.0
	if part == "alternateur": soc = maxf(soc, 0.7)
	refresh_faults()
	return before - faults.size()

func can_run() -> String:
	if not removed.is_empty(): return "Il reste %d pièce(s) à remonter." % removed.size()
	return ""

func warm_up() -> void:
	t_cool = 45.0 if spec.is_ev() else 90.0
	t_oil = t_cool + 2.0
	trim = 0.0

# ------------------------------------------------------------------ simulation

## Avance la simulation de dt secondes, en pas fixes.
func advance(dt: float) -> void:
	_acc = minf(_acc + dt, 0.1)
	while _acc >= DT:
		_acc -= DT
		step(DT)

func step(dt: float) -> void:
	if _tick <= 0: retune(); _tick = 12
	_tick -= 1
	_ped = pedal if u.pedal == 1.0 else pow(clampf(pedal, 0.0, 1.0), u.pedal)
	if spec.is_ev():
		_step_ev(dt)
		return
	var n := rpm if hold_rpm < 0.0 else hold_rpm
	var omega := n * TAU / 60.0
	_electrics(dt, n)

	# --- alimentation électrique et carburant
	var powered := ignition and volts > 7.5
	var need_ecu := spec.has_ecu()
	var fuel_on := powered and (fx.crank_signal or not need_ecu)
	var rail_target := fx.fuel_p if powered or (spec.feed == "pompe" and ignition) else 0.0
	fuel_rail = move_toward(fuel_rail, rail_target, dt * (2.5 if rail_target > fuel_rail else 0.05))
	if spec.is_diesel():
		glow = move_toward(glow, fx.glow if ignition else 0.0, dt * 0.45 * u.glow_k)

	var rev: float = spec.redline + u.rev
	if launch_on and u.launch > 0.0: rev = minf(rev, maxf(u.launch, spec.idle * 1.6))
	if n > rev: cut = true
	elif n < rev - u.rev_hys: cut = false
	var idle0: float = maxf(spec.idle + u.idle, 250.0)

	# --- air
	var turbo: bool = spec.has_turbo() or u.turbo_kit > 0.0
	var p_up := P0 + boost_bar * 100.0
	var ped := minf(_ped, fx.throttle_max)
	var idle_t := idle0 * (1.0 + 0.4 * clampf((55.0 - t_cool) / 50.0, 0.0, 1.0))
	var area := a_max
	var closed := _ped < 0.03
	if not spec.is_diesel():
		area = a_max * u.thr * u.thr * pow(ped, 1.7)
		var ff_i := a_idle * (1.0 + 1.1 * clampf((85.0 - t_cool) / 70.0, 0.0, 1.0))
		if not need_ecu:
			if idle0 != spec.idle: ff_i *= pow(idle0 / spec.idle, 1.6)
			ff_i *= 1.0 + 0.5 * u.choke
		var ia := ff_i
		if need_ecu and running:
			if closed and n < idle_t * 1.6:
				idle_int = clampf(idle_int + (idle_t - n) / idle_t * dt * 1.1, -0.75, 1.6)
			ia = ff_i * maxf(1.0 + idle_int + (idle_t - n) / idle_t * 1.2 * float(closed), 0.12)
		elif not running: ia = ff_i * 3.0
		area += minf(ia, a_idle * 6.0) * (1.0 - fx.idle_block * 0.92)
		area += a_idle * fx.air_leak
	var ve := _lut(ve_t, n)
	ve *= tn.ve(n)
	if u.cams != 0.0: ve *= 1.0 + 0.2 * u.cams * (n / spec.redline - 0.5)
	if u.exhaust: ve *= 1.0 + 0.045 * n / spec.redline
	ve *= 1.0 - 0.012 * absf(fx.cam_offset)
	if fx.vvt_dead: ve *= 1.0 - 0.16 * absf(n / spec.redline * 2.0 - 0.9)
	if fx.swirl > 0.0: ve *= 1.0 - 0.18 * fx.swirl * clampf(1.4 - n / spec.nm_rpm, 0.0, 1.0)
	var ff := air_gps / 1000.0 / maxf(flow_ref * spec.hp_rpm / 120.0, 1e-6)
	var p_ex := _p_exh(ff, boost_bar)
	if fx.exh_block > 0.0:
		var back := fx.exh_block * 260.0 * ff * ff + fx.exh_block * 12.0
		p_ex += back
		ve *= clampf(1.0 - back * 0.005, 0.25, 1.0)
	var tk := t_charge + 273.0
	var k_eng := ve * vd * n / 120.0 / (RGAS * tk)   # kg/s par kPa
	var target_map := p_up
	if n > 20.0:
		if spec.is_diesel(): target_map = P0 * 0.985 + boost_bar * 100.0
		else:
			var a := 3.0
			var b := p_up
			for k in 13:
				var mid := (a + b) * 0.5
				if area * _throttle_flux(p_up, mid / p_up) > k_eng * mid: a = mid
				else: b = mid
			target_map = (a + b) * 0.5
	else: target_map = P0
	map_kpa += (target_map - map_kpa) * clampf(dt * (n / 120.0 / 1.4 + 6.0), 0.0, 1.0)
	var air_cyc := ve * vd * map_kpa / (RGAS * tk)
	var mdot := air_cyc * n / 120.0
	air_gps = mdot * 1000.0
	var egr := fx.egr * (1.0 if n < spec.redline * 0.7 else 0.5)
	# recyclage commandé, seulement à charge partielle ; croisement des soupapes à basse pression
	if u.egr_k != 1.0 and _ped > 0.05 and _ped < 0.6: egr = clampf(egr + 0.08 * (u.egr_k - 1.0), 0.0, 0.5)
	if not spec.is_diesel():
		var ov: float = maxf(u.cam_in + u.cam_ex, 0.0) + u.cams * 6.0
		if ov > 0.0: egr += ov * 0.008 * clampf((70.0 - map_kpa) / 40.0, 0.0, 1.0)
	var o2_air := air_cyc * (1.0 - egr)

	# --- turbo
	_boost(dt, n, mdot, turbo)
	t_charge += (_charge_goal() + (t_amb - 20.0) + clampf(t_cool - 90.0, 0.0, 60.0) * 0.2 - t_charge) * dt * 2.0
	var load: float = 100.0 * map_kpa / (P0 + _lut(bst_t, n) * 100.0)
	if spec.is_diesel(): load = 100.0 * _ped

	# --- richesse et combustion
	var q_total := 0.0
	var dfco: bool = u.dfco and closed and running and n > idle_t * 1.7
	var can_fire := fuel_on and not cut and not dfco and not fx.valves_dead and n > 60.0 and fuel_rail > 0.3 and removed.is_empty()
	var sum_w := 0.0
	smoke = Vector3.ZERO
	var ret := 0.0
	if spec.is_diesel():
		q_total = _diesel(dt, n, o2_air, idle_t, can_fire)
		for i in spec.cyl: sum_w += 1.0 - misfire[i]
	else:
		var warm := t_cool > 45.0
		var wot := _ped > 0.75 or (map_kpa > P0 * 0.93 and _ped > 0.3)
		var l_cmd: float = u.lambda if wot else (u.l_cold if not warm else u.l_cruise)
		if tn.maps: l_cmd /= 1.0 + tn.at(tn.fuel, n, load) * 0.01
		var meas := 1.0
		if spec.feed == "carbu":
			lam = l_cmd / maxf(fx.carb_mix, 0.2)
			var open := clampf(area / maxf(a_idle * 6.0, 1e-9), 0.0, 1.0)
			lam /= lerpf(u.pilot_jet, u.jet, open) * 0.01 * (1.0 + 0.022 * u.float) * (1.0 + 0.45 * u.choke)
			_dped = lerpf(_dped, maxf((_ped - _ped0) / dt, 0.0), clampf(dt * 5.0, 0.0, 1.0)); _ped0 = _ped
			if u.accel != 1.0: lam *= clampf(1.0 + (1.0 - u.accel) * minf(_dped, 4.0) * 0.25, 0.6, 1.8)
			lam *= 1.0 + 0.32 * fx.air_leak * clampf(a_idle / maxf(area, 1e-9), 0.0, 1.0)
		else:
			meas = fx.maf * tn.fp * (1.0 - clampf(fx.air_leak * a_idle / maxf(area, 1e-9) * 0.55, 0.0, 0.6))
			var err := 1.0 / maxf(meas * _supply(n, air_cyc), 0.05)
			if fx.o2_dead: trim = move_toward(trim, 0.24, dt * 0.08)
			elif warm and not wot and running:
				trim = move_toward(trim, clampf(err - 1.0, -0.25, 0.25), dt * 0.06 * heat_speed)
			lam = l_cmd * err / (1.0 + trim)
			if u.inj > 1.4 and closed: lam /= 1.0 + (u.inj - 1.4) * 0.16
		if spec.feed == "carbu": lam /= maxf(_supply(n, air_cyc), 0.05)
		# avance
		#   ret : retard par rapport à l'optimum, en degrés
		ret = _ret_nom(map_kpa) - u.adv - fx.ign_offset
		if tn.maps: ret -= tn.at(tn.ign, n, load)
		if closed and running and n < idle_t * 1.7:
			ret += clampf(12.0 + (n - idle_t) * 0.06, 0.0, 26.0)
		if fx.knock_deaf: ret += 6.0
		_knock(dt, ret)
		ret_cmd = ret
		ret += knock_ret
		var q0 := o2_air * 2.96e6 * _eta() * _low_loss(n) * _residual(map_kpa) * _ign_eff(ret)
		if u.octane >= 110.0: q0 *= 1.03
		var weak := _spark_loss(dt, n)
		for i in spec.cyl:
			var w := 0.0
			if can_fire:
				var li := lam / fx.inj[i]
				var sp := fx.spark[i] - weak
				# une étincelle faible rate surtout en charge
				if sp > 0.0 and sp < 0.98: sp = clampf(1.0 - (1.0 - sp) * (0.5 + map_kpa / P0), 0.0, 1.0)
				w = _k_lambda(li) * sp * pow(fx.comp[i] * tn.comp, 1.3) if fx.comp[i] > 0.35 else 0.0
			misfire[i] = 1.0 - clampf(w, 0.0, 1.0)
			sum_w += w
		q_total = q0 * sum_w / spec.cyl
		if n < 95.0: q_total = 0.0
		smoke.x = clampf((0.8 - lam) * 3.0, 0.0, 1.0)
		for i in spec.cyl:
			if fx.inj[i] > 1.4: smoke.x = maxf(smoke.x, 0.4)
		fuel_gps = mdot * 1000.0 / (14.7 * maxf(lam, 0.5)) if fuel_on and not cut and not dfco else 0.0

	# protoxyde : à fond seulement, au-dessus de 2 500 tr/min
	nos = 0.0
	if u.nitrous > 0.0 and can_fire and pedal > 0.92 and n > 2500.0:
		nos = minf(u.nitrous * 735.5 / omega, spec.nm * 0.9)
		q_total += nos * 4.0 * PI * sum_w / spec.cyl

	# --- frottements et couple
	var visc := _visc(t_oil) * tn.visc
	var fm: float = _fmep(n, map_kpa, visc) * (1.0 + 0.5 * wear.coussinets)
	if oil_bar < 0.3 and n > 400.0: fm *= 1.8
	var pump := (p_ex - map_kpa)
	var sc := 0.36 * boost_bar * 100.0 if spec.induction == "compresseur" else 0.0
	var loss: float = (fm + pump + sc) * vd * 1000.0 / (4.0 * PI)
	var ind := q_total / (4.0 * PI)
	torque = ind - loss
	load_frac = clampf(o2_air / maxf(_lut(ve_t, n) * vd * (P0 + _lut(bst_t, n) * 100.0) / (RGAS * 303.0), 1e-9), 0.0, 1.5)
	if spec.is_diesel(): load_frac = clampf(fuel_gps / maxf(fuel_ref * 1000.0 * n / spec.hp_rpm, 1e-6), 0.0, 1.5)

	# --- rotation
	theta = fmod(theta + n * 6.0 * dt, 720.0)
	if hold_rpm < 0.0:
		var st := _starter_torque(n)
		if n < 1400.0 and (n > 1.0 or st > 0.0):
			_rotate_fine(dt, ind, loss, st)
		else:
			rpm = maxf(rpm + (torque + st - load_torque) / (inertia + ext_inertia) * dt * 60.0 / TAU, 0.0)
	else: rpm = hold_rpm
	if sum_w > 0.2 and rpm > 380.0: running = true
	if rpm < 180.0 or not fuel_on: running = false
	if not ignition and rpm < 1.0: idle_int = 0.0
	_thermal(dt, n, q_total * n / 120.0, omega * loss)
	_oil(dt, n, visc)
	egt_t = t_cool
	if running:
		egt_t = 330.0 + 470.0 * load_frac + maxf(ret, 0.0) * 8.0 + boost_bar * 40.0
		if spec.is_diesel(): egt_t += -soi * 9.0 + maxf(1.12 - lam, 0.0) * 1400.0
		else: egt_t += clampf(lam - 0.88, -0.2, 0.14) * 420.0 * clampf(load_frac, 0.0, 1.0)
		if u.antilag and closed and n > spec.redline * 0.4 and (spec.has_turbo() or u.turbo_kit > 0.0): egt_t += 380.0
	egt = lerpf(egt, egt_t, dt * 1.5)
	if wear_on and running:
		_wear(dt, n)
		_wear_break()

## Rapport entre le carburant délivré et demandé.
func _supply(n: float, air_cyc: float) -> float:
	var need := air_cyc * n / 120.0 / (14.5 * 0.88) / fuel_ref
	var cap := fx.fuel_flow * fuel_rail * tn.flow
	var p := sqrt(clampf(fuel_rail, 0.01, 1.0)) if spec.feed != "carbu" else 1.0
	starved = minf(1.0, cap / maxf(need, 1e-6))
	return p * starved

## Température visée après l'échangeur.
func _charge_goal() -> float:
	var c: float = 30.0 + 20.0 * boost_bar / u.ic
	if u.filter > 1.5: c += 7.0
	if u.water > 0.0 and pedal > 0.7: c -= u.water * 0.018
	return c

var ret_cmd := 0.0       ## retard demandé par rapport au meilleur couple
var nos := 0.0           ## couple du protoxyde
var _dped := 0.0
var _ped0 := 0.0

## Énergie d'étincelle manquante : écartement, pression au point d'allumage, charge des bobines, encrassement.
func _spark_loss(dt: float, n: float) -> float:
	var w := 0.0
	var design := P0 + _lut(bst_t, n) * 100.0
	var need: float = u.gap / 0.8 * map_kpa / design * (spec.cr + tn.cr) / spec.cr
	var have: float = 1.6 + 0.7 * u.turbo_kit
	if u.dwell < 3.0: have *= 1.0 - (3.0 - u.dwell) * 0.28 * (0.4 + n / spec.redline)
	elif u.dwell > 3.0: have *= 1.0 + minf(u.dwell - 3.0, 1.5) * 0.10
	w += maxf(need - have, 0.0) * 1.1
	if u.gap < 0.65: w += (0.65 - u.gap) * 1.6 * clampf((55.0 - map_kpa) / 25.0, 0.0, 1.0)
	if u.plug > 2.0: w += (u.plug - 2.0) * 0.07 * clampf((55.0 - t_cool) / 30.0, 0.0, 1.0)
	if wear_on and u.dwell > 4.5 and running:
		wear.bobines += dt * (u.dwell - 4.5) * n / spec.redline * 0.05
		if wear.bobines >= 1.0: _break("bobine_hs", "Bobine grillée : temps de charge trop long.")
	return clampf(w, 0.0, 1.0)

func _diesel(dt: float, n: float, air: float, idle_t: float, can_fire: bool) -> float:
	var full := _lut(ve_t, n) * vd * (P0 * 0.985 + _lut(bst_t, n) * 100.0) / (RGAS * (_t_charge_at(_lut(bst_t, n)) + 273.0)) / (14.5 * lam_fl)
	full *= 1.0 + 0.22 * maxf(float(u.boost), 0.0) / maxf(spec.boost, 0.3)
	full *= 1.0 + u.fuel_max * 0.01
	if tn.maps: full *= 1.0 + tn.at(tn.fuel, n, 100.0 * _ped) * 0.01
	if running and _ped < 0.03 and n < idle_t * 1.4:
		gov_int = clampf(gov_int + (idle_t - n) / idle_t * dt * 0.8, 0.0, 0.6)
	var gov := clampf(gov_int + (idle_t - n) / idle_t * 1.1, 0.0, 0.8) if n < idle_t * 1.5 else 0.0
	if not running: gov = 0.55
	var frac := maxf(minf(_ped, fx.throttle_max), gov)
	var fuel := full * frac
	if fx.maf < 1.0: fuel = minf(fuel, full * fx.maf)
	fuel = minf(fuel, air / (14.5 * u.smoke_l))
	var need := fuel * n / 120.0 / fuel_ref
	fuel *= minf(1.0, fx.fuel_flow * fuel_rail * tn.flow / maxf(need, 1e-6)) * clampf(fuel_rail * 1.02, 0.0, 1.0)
	if not can_fire: fuel = 0.0
	lam = clampf(air / maxf(fuel * 14.5, 1e-9), 0.0, 9.0)
	# auto-inflammation : la température de fin de compression dépend de l'étanchéité et du préchauffage
	var heat := clampf((t_cool - 5.0) / 40.0, 0.0, 1.0)
	var hot := clampf(maxf(glow, heat) + (u.pilot - 2.0) * 0.06, 0.0, 1.0)
	if running and n > 600.0: hot = maxf(hot, 0.8)
	var ok := 0.0
	for i in spec.cyl:
		var c := fx.comp[i] * tn.comp * (1.0 + tn.cr * 0.02)
		var w := 1.0 if c * lerpf(0.72, 1.0, hot) > (0.84 if n < 500.0 else 0.62) else 0.0
		if n < 120.0: w = 0.0
		if fx.inj[i] < 0.35: w = 0.0
		misfire[i] = 1.0 - w * minf(fx.inj[i], 1.0) * pow(c, 1.2)
		ok += (w * minf(fx.inj[i], 1.15) * pow(c, 1.2)) if fuel > 0.0 else 0.0
	if fuel <= 0.0: misfire.fill(0.0)
	fuel_gps = fuel * n / 120.0 * 1000.0
	knock = 0.0
	smoke.x = clampf((1.32 - lam) * 3.2 * (1.0 - (u.rail_p - 1.0) * 1.5) + maxf(u.pilot - 2.5, 0.0) * 0.08, 0.0, 1.0) if fuel > 0.0 and lam > 0.0 else 0.0
	for i in spec.cyl:
		if fx.inj[i] > 1.4: smoke.x = maxf(smoke.x, 0.5)
	soi = u.soi + (tn.at(tn.ign, n, 100.0 * _ped) if tn.maps else 0.0)
	var k: float = 1.0 + (0.0030 * soi - 0.00075 * soi * soi) + (u.rail_p - 1.0) * 0.10
	# sous 1,12 la combustion manque d'air : le surplus part surtout en fumée
	if lam < 1.12: k *= 1.0 - (1.12 - lam) * 0.7
	return fuel * 14.5 * 2.95e6 * k * _eta() * _low_loss(n) * ok / spec.cyl

var soi := 0.0           ## avance à l'injection effective

func _boost(dt: float, n: float, mdot: float, turbo: bool) -> void:
	var tgt := 0.0
	if turbo:
		if not _turbo_refs.has(spec.id): _turbo_refs[spec.id] = 1.0
		var ref: float = _turbo_refs[spec.id]
		var bm := spec.boost
		var lim := _lut(bst_t, n) if spec.has_turbo() else 0.0
		var ratio := 0.0
		if u.turbo_kit > 0.0:
			bm = maxf(bm, 0.0) + u.turbo_kit
			lim += u.turbo_kit
			ref = flow_ref * spec.redline * 0.42 * (1.0 + bm)
			ratio = mdot * 120.0 / ref
			bm = maxf(bm, 0.2)
		else:
			ratio = mdot * 120.0 / maxf(ref, 1e-9)
		var sz: float = u.turbo_size
		if sz != 1.0:
			# petit : souffle tôt puis s'étouffe ; gros : l'inverse
			ratio *= pow(sz, -0.8)
			lim *= pow(sz, -1.2) if n < spec.nm_rpm and sz > 1.0 else 1.0
			if sz > 1.0 and n > spec.nm_rpm: lim = lerpf(lim, maxf(lim, bm), clampf((sz - 1.0) * 1.5, 0.0, 1.0))
			if sz < 1.0:
				if n < spec.nm_rpm: lim = lerpf(lim, maxf(lim, bm), 1.0 - sz)
				else: lim *= 1.0 - (1.0 - sz) * 0.9 * clampf((n - spec.nm_rpm) / maxf(spec.redline - spec.nm_rpm, 1.0), 0.0, 1.0)
		if u.cam_ex > 0.0: ratio *= 1.0 + u.cam_ex * 0.006
		lim += u.boost
		if tn.bmap: lim += tn.boost_at(n)
		var open := 1.0 if spec.is_diesel() else clampf(_ped * 1.35, 0.0, 1.0)
		if spec.is_diesel(): ratio *= 0.35 + 0.65 * clampf(maxf(_ped, 0.0) * 1.3, 0.0, 1.0)
		if not running and hold_rpm < 0.0: ratio = 0.0
		if u.antilag and running and _ped < 0.1 and n > spec.redline * 0.4:
			open = 0.6; ratio = maxf(ratio, 0.8)
		var avail := _boost_avail(ratio, bm) * fx.turbo_eff * (1.0 - 0.75 * fx.wg_leak)
		tgt = clampf(minf(avail, maxf(lim, 0.0) * open), 0.0, 4.0)
		var tau := 0.22 + 0.75 * clampf(1.0 - ratio, 0.0, 1.0)
		if u.wg_gain != 1.0:
			tau /= u.wg_gain
			if tgt - spool > 0.12: tgt *= 1.0 + maxf(u.wg_gain - 1.0, 0.0) * 0.22
		if sz != 1.0: tau *= sz
		if tgt < spool: tau = 0.18
		spool += (tgt - spool) * clampf(dt / tau, 0.0, 1.0)
		boost_bar = spool * (1.0 - fx.boost_leak)
	elif spec.induction == "compresseur":
		tgt = (_lut(bst_t, n) * pow(u.pulley, 1.5) + u.boost + (tn.boost_at(n) if tn.bmap else 0.0)) * clampf(_ped * 1.3, 0.0, 1.0)
		spool += (tgt - spool) * clampf(dt / 0.06, 0.0, 1.0)
		boost_bar = spool * (1.0 - fx.boost_leak)
	else:
		boost_bar = 0.0

## Marge au cliquetis en degrés. L'électronique retire de l'avance si elle entend cliqueter.
func _knock(dt: float, ret: float) -> void:
	var design := P0 + _lut(bst_t, rpm if hold_rpm < 0.0 else hold_rpm) * 100.0
	var margin := 4.0 + (ret - _ret_nom(map_kpa)) + knock_ret
	margin -= maxf(map_kpa - design, 0.0) * 0.12 * ((spec.cr + tn.cr) / 9.5)
	margin -= tn.cr * 2.6
	margin -= maxf(t_cool - 102.0, 0.0) * 0.3
	margin -= maxf(t_charge - _t_charge_at(boost_bar) - 12.0, 0.0) * 0.12
	margin -= maxf(lam - 0.92, 0.0) * 22.0
	margin += (u.octane - 98.0) * 0.9 + (u.plug - 2.0) * 1.3
	if u.water > 0.0 and pedal > 0.7: margin += u.water * 0.011
	if nos > 0.0: margin -= nos / spec.nm * 14.0
	var load_k := clampf((map_kpa - 65.0) / 30.0, 0.0, 1.0)
	knock = maxf(-margin, 0.0) * load_k if running else 0.0
	knock_margin = margin if load_k > 0.0 else 9.0
	if spec.has_ecu() and spec.year1 >= 1990 and not fx.knock_deaf and u.knock_k > 0.05:
		if knock > 0.2 / u.knock_k: knock_ret = minf(knock_ret + dt * 25.0 * u.knock_k, 10.0 * minf(u.knock_k, 1.4))
		else: knock_ret = maxf(knock_ret - dt * 1.2, 0.0)
	else: knock_ret = 0.0

func _starter_torque(n: float) -> float:
	if not starter or not ignition or not removed.is_empty(): return 0.0
	if clicking or n > 420.0: return 0.0
	return starter_t0 * clampf(volts / 10.8, 0.0, 1.15) * maxf(1.0 - n / 380.0, 0.0) * fx.starter

func _electrics(dt: float, n: float) -> void:
	var ocv := 11.55 + 1.2 * soc
	var r := 0.011 / maxf(fx.battery, 0.08)
	var amps := 0.0
	clicking = false
	if starter and ignition and n < 420.0:
		var pull := 90.0 + clampf(starter_t0 * 1.4, 60.0, 420.0) * maxf(1.0 - n / 450.0, 0.2)
		if ocv - pull * r < 8.6: clicking = true
		amps = 30.0 if clicking else pull * (1.3 if fx.starter < 0.6 else 1.0)
	if ignition: amps += 12.0 + 25.0 * float(glow > 0.05 and not running and spec.is_diesel())
	var alt := clampf((n - 500.0) / 400.0, 0.0, 1.0) * fx.alt if running else 0.0
	if alt > 0.3:
		volts = lerpf(volts, 13.1 + 1.2 * alt, clampf(dt * 6.0, 0.0, 1.0))
		soc = minf(soc + 40.0 * alt * dt / 216000.0 * heat_speed, 1.0 if fx.battery > 0.5 else 0.3)
	else:
		volts = lerpf(volts, ocv - amps * r, clampf(dt * 25.0, 0.0, 1.0))
		soc = maxf(soc - amps * dt / 216000.0 * minf(heat_speed, 6.0), 0.0)

## Rotation fine à bas régime : on sent les compressions et les ratés.
func _rotate_fine(dt: float, ind: float, loss: float, st: float) -> void:
	var sub := 6
	var h := dt / sub
	var j := inertia + ext_inertia
	var nc := spec.cyl
	var span := 720.0 if not spec.is_rotary() else 360.0
	var per := vd / nc * 1e5 * pow(spec.cr, 1.1) * 0.05
	var w_sum := 0.0
	for i in nc: w_sum += 1.0 - misfire[i]
	var th := theta - rpm * 6.0 * dt
	for s in sub:
		var t := 0.0
		for i in nc:
			var a := fposmod(th - angles[i], span)
			if a < 180.0 and w_sum > 0.0:
				t += ind * (1.0 - misfire[i]) / w_sum * (span / 180.0) * 1.5708 * sin(deg_to_rad(a))
			# travail de compression puis de détente
			var ac := fposmod(th - angles[i] + 180.0, span)
			if ac < 360.0: t -= per * fx.comp[i] * clampf(map_kpa / P0, 0.1, 1.0) * sin(deg_to_rad(ac)) * exp(-rpm / 700.0)
		var net := t - loss - load_torque + st
		if rpm < 2.0 and st <= 0.0: net = minf(net, 0.0)
		rpm = maxf(rpm + net / j * h * 60.0 / TAU, 0.0)
		th += rpm * 6.0 * h
	if rpm < 25.0 and st <= 0.0: rpm = 0.0

func _thermal(dt: float, n: float, power_ind: float, p_fric: float) -> void:
	var d := dt * heat_speed
	var cool_k: float = tune.cooling * (1.0 - 0.09 * u.rebore)
	var q_cool := power_ind * 0.55 + p_fric * 0.35
	if knock > 1.0: q_cool *= 1.25
	if fx.gasket > 0.0: q_cool += power_ind * 0.25 * fx.gasket
	var c_block := spec.mass * 480.0 * 0.45 + 24000.0
	var amb := t_amb
	var out := (t_cool - amb) * (6.0 + airflow * 0.5)
	if spec.cooling == "eau":
		var th := smoothstep(u.therm, u.therm + 11.0, t_cool) if fx.thermostat < 0.0 else fx.thermostat
		var fan := 0.4 * fx.fan if t_cool > u.fan_t or (t_cool > u.fan_t - 5.0 and airflow < 3.0) else 0.0
		var air := maxf(fan, clampf(airflow / 32.0, 0.0, 1.3)) + 0.015
		var flow: float = clampf(n / 2200.0, 0.12, 1.0) * u.water_p * fx.cool_pump * clampf((cool_l - 0.25) / 0.5, 0.0, 1.0)
		out += heat_max / 62.0 * th * air * flow * fx.rad * cool_k * (t_cool - amb)
	else:
		out += heat_max / 85.0 * clampf(n / spec.redline * 1.2 + airflow / 60.0, 0.05, 1.3) * cool_k * maxf(t_cool - amb - 40.0, 0.0)
	t_cool += (q_cool - out) / c_block * d
	t_cool = clampf(t_cool, amb, 190.0)
	var c_oil := 9000.0 + spec.mass * 40.0
	t_oil += (p_fric * 0.5 + power_ind * 0.03 + (t_cool + 6.0 - t_oil) * (60.0 + spec.hp * 0.9) - (maxf(t_oil - 80.0, 0.0) * spec.hp * 0.8 if u.oil_cool else 0.0)) / c_oil * d
	t_oil = clampf(t_oil, amb, 200.0)
	# pertes de liquide
	if running:
		cool_l = maxf(cool_l - fx.cool_leak * d / 3600.0 / 6.0 * 4.0 * clampf((t_cool - 60.0) / 40.0, 0.0, 1.5), 0.0)
		if t_cool > 118.0: cool_l = maxf(cool_l - 0.004 * d, 0.0)
		oil_l = maxf(oil_l - fx.oil_leak * d / 3600.0 / 5.0 * 2.0, 0.0)
	smoke.z = fx.gasket * float(running)
	smoke.y = clampf(fx.oil_burn + maxf(u.ring - 0.6, 0.0) * 1.5 + maxf(oil_l * u.oil_fill - 1.15, 0.0) * 1.6, 0.0, 1.0) * float(running) * clampf(0.35 + n / spec.redline, 0.0, 1.0)

func _oil(dt: float, n: float, visc: float) -> void:
	var fill: float = oil_l * u.oil_fill
	var lvl := clampf((fill - 0.2) / 0.25, 0.0, 1.0) * (1.0 - clampf((fill - 1.12) * 1.8, 0.0, 0.6))
	var clr: float = fx.oil_clear * tn.clr + wear.coussinets * 2.5
	var p: float = 5.2 * u.oil_rel * (1.0 - exp(-(n / 1500.0) * visc / clr * fx.oil_pump)) * lvl * (0.35 + 0.65 * fx.oil_pump)
	oil_bar += (p - oil_bar) * clampf(dt * 5.0, 0.0, 1.0)

func _wear(dt: float, n: float) -> void:
	var tough := 0.3 if u.forged else 1.0
	var over := maxf(n - spec.redline * (1.03 + (u.spring - 1.0) * 0.28 + 0.02 * float(u.balance)), 0.0) / spec.redline
	if u.forged: over = maxf(over - 0.08, 0.0)
	if oil_bar < 0.12 + n / 4500.0: wear.coussinets += dt * 0.03 * (n / 2500.0) * tough
	if spec.frail > 1.0 and load_frac > 0.6:
		# création trop poussée : usure proportionnelle au dépassement
		var hot := (spec.frail - 1.0) * load_frac * pow(n / spec.redline, 2.0) * tough
		wear.coussinets += dt * hot * 0.22
		wear.pistons += dt * hot * 0.12
	var press := maxf(map_kpa / (P0 + spec.boost * 100.0) - (1.9 if u.forged else 1.4), 0.0)
	if nos > 0.0: press += nos / spec.nm * 0.25
	wear.coussinets += dt * press * 0.12
	if u.bearing < 0.032 and load_frac > 0.7: wear.coussinets += dt * (0.032 - u.bearing) * 3.0 * n / spec.redline * tn.visc
	if u.bearing > 0.075: wear.coussinets += dt * (u.bearing - 0.075) * 0.9 * n / spec.redline * maxf(load_frac, 0.2) / tn.visc
	if u.ring < 0.27 and load_frac > 0.7: wear.pistons += dt * (0.27 - u.ring) * (0.25 + maxf(boost_bar, 0.0) * 0.5) * n / spec.redline
	if tn.burn > 0.0: wear.soupapes += dt * tn.burn * 0.12 * maxf(load_frac, 0.1)
	if spec.is_diesel():
		if soi > 3.0: wear.coussinets += dt * (soi - 3.0) * 0.006 * load_frac * tough
		if u.rail_p > 1.12: wear.pompe += dt * (u.rail_p - 1.12) * 0.09 * n / spec.redline
		# charge thermique : ce que le moteur donne au-delà de sa courbe d'origine
		var heat := maxf(torque / maxf(_lut(tq_ref, n), 1.0) - 1.22, 0.0) + maxf(1.12 - lam, 0.0) * 1.5 * load_frac + maxf(-soi - 4.0, 0.0) * 0.05
		wear.pistons += dt * heat * 0.06 * tough
	wear.joint += dt * (maxf(t_cool - 122.0, 0.0) * 0.0022 + press * 0.18 * tough + maxf(knock - 4.0, 0.0) * 0.004) * (0.3 if u.mls else 1.0)
	wear.pistons += dt * (maxf(knock - 1.5, 0.0) * 0.011 * tough + maxf(t_cool - 132.0, 0.0) * 0.002)
	if lam > 1.12 and load_frac > 0.8 and not spec.is_diesel(): wear.pistons += dt * 0.03
	wear.soupapes += dt * over * 9.0
	if spec.has_turbo() or u.turbo_kit > 0.0:
		wear.turbo += dt * maxf(spool - (spec.boost + u.turbo_kit) * 1.3 - 0.25, 0.0) * 0.12
		if u.antilag and pedal < 0.1 and n > spec.redline * 0.4: wear.turbo += dt * 0.012

## Une pièce usée jusqu'au bout casse.
func _wear_break() -> void:
	if wear.pompe >= 1.0: _break("pompe_hp", "Pompe haute pression détruite : pression d'injection excessive.")
	if wear.coussinets >= 1.0: _break("coussinets", "Coussinets de bielle fondus : manque d'huile ou effort excessif.")
	if wear.joint >= 1.0: _break("joint_culasse", "Joint de culasse claqué : surchauffe ou pression excessive.")
	if wear.pistons >= 1.0: _break("segments", "Piston percé et segments cassés : cliquetis ou mélange trop pauvre.")
	if wear.soupapes >= 1.0:
		_break("distribution_rompue" if FaultDB.possible(spec, "distribution_rompue") else "segments", "Surrégime : soupapes affolées, elles ont touché les pistons.")
	if wear.turbo >= 1.0: _break("turbo_hs", "Turbo détruit : vitesse de rotation excessive.")

const _WEAR_OF := {"coussinets": "coussinets", "joint_culasse": "joint", "segments": "pistons", "distribution_rompue": "soupapes", "turbo_hs": "turbo", "bobine_hs": "bobines", "pompe_hp": "pompe"}

func _break(id: String, text: String) -> void:
	wear[_WEAR_OF[id]] = 0.0
	if id == "segments" and spec.is_rotary(): wear.soupapes = 0.0
	if not FaultDB.possible(spec, id): return
	for f in faults:
		if f.id == id and f.sev >= 1.0: return
	add_fault(id, randi() % maxi(spec.cyl, 1), 1.0)
	broke.emit(id, text)

# ------------------------------------------------------------------ électrique

func _step_ev(dt: float) -> void:
	_electrics_ev(dt)
	running = ignition and volts > 9.0 and removed.is_empty() and fx.isolation > 500.0 and fx.resolver
	var n := rpm if hold_rpm < 0.0 else hold_rpm
	var omega := maxf(n * TAU / 60.0, 1.0)
	var derate := clampf((u.ev_temp - t_cool) / 25.0, 0.1, 1.0) * fx.inverter
	var base := spec.watts() / spec.nm
	var pw: float = spec.watts() * (1.0 + 0.15 * u.ev_power)
	var top: float = spec.redline + u.rev
	var fade := clampf((top - n) / (spec.redline * 0.04), 0.0, 1.0)
	var weak := lerpf(1.0, 0.72, clampf((omega - base * 1.25) / (spec.redline * TAU / 60.0 - base * 1.25), 0.0, 1.0))
	var tq := minf(spec.nm * (1.0 + 0.15 * u.ev_power), pw / omega * weak) * _ped * derate * fade if running else 0.0
	var drag := 1.2 + n * 0.0002 + fx.ev_bearing * 6.0
	if running and _ped < 0.03: drag += spec.nm * 0.14 * u.regen * clampf(n / 1500.0, 0.0, 1.0)
	torque = tq - drag
	load_frac = tq / spec.nm
	if hold_rpm < 0.0: rpm = maxf(rpm + (torque - load_torque) / (inertia + ext_inertia) * dt * 60.0 / TAU, 0.0)
	theta = fmod(theta + rpm * 6.0 * dt, 720.0)
	var d := dt * heat_speed
	var q := absf(tq) * omega * 0.08 + 60.0 * float(running) + tq * tq * 0.012
	var out: float = (t_cool - t_amb) * (4.0 + spec.watts() * 0.0022 * u.ev_cool * fx.cool_pump * fx.rad * maxf(0.35 * fx.fan, clampf(airflow / 30.0, 0.0, 1.0)))
	t_cool = clampf(t_cool + (q - out) / (spec.mass * 420.0) * d, t_amb, 160.0)
	t_oil = t_cool
	air_gps = 0.0
	oil_bar = 0.0

func _electrics_ev(dt: float) -> void:
	var ocv := 11.55 + 1.2 * soc
	volts = lerpf(volts, 13.9 if running else ocv - 0.12 / maxf(fx.battery, 0.08) * 3.0 * float(ignition), clampf(dt * 6.0, 0.0, 1.0))
	if fx.battery < 0.5 and not running: volts = minf(volts, 8.4)

# ------------------------------------------------------------------ banc

## Mesure la courbe à pleine charge : tableau de Vector3(régime, couple Nm, puissance ch).
func dyno_run(points := 24) -> Array[Vector3]:
	var save := [hold_rpm, pedal, ignition, wear_on, rpm, heat_speed, airflow]
	var out: Array[Vector3] = []
	hold_rpm = 1000.0; pedal = 1.0; ignition = true; wear_on = false
	fuel_rail = fx.fuel_p; volts = 13.8; running = true
	heat_speed = 0.0
	var lo := maxf(minf(1000.0, spec.nm_rpm * 0.75), 600.0)
	if spec.is_ev(): lo = 200.0
	retune()
	life = 1e9; worst.clear()
	var top: float = spec.redline + u.rev
	var probes: Array[float] = []
	for i in points: probes.append(lerpf(lo, top - 5.0, float(i) / (points - 1)))
	for x in [spec.nm_rpm, spec.hp_rpm]:
		if x > lo and x < top: probes.append(x)
	probes.sort()
	for n in probes:
		hold_rpm = n
		running = true
		for k in (240 if out.is_empty() else 100):
			running = true
			t_charge = (_charge_goal() if not spec.is_ev() else 30.0) + t_amb - 20.0  # échangeur stabilisé
			step(DT)
		_watch(n)
		out.append(Vector3(n, torque, torque * n * TAU / 60.0 / 735.49875))
	hold_rpm = save[0]; pedal = save[1]; ignition = save[2]; wear_on = save[3]; rpm = save[4]
	heat_speed = save[5]; airflow = save[6]
	return out

## Relevé des points critiques du dernier passage au banc.
var life := 1e9          ## secondes à fond avant la première casse
var life_of := ""
var worst := {}          ## grandeur -> [valeur, régime]

func _watch(n: float) -> void:
	if spec.is_ev(): return
	for x in [["knock", knock + knock_ret * 0.6, 1.0], ["lam", lam, 1.0], ["lam_min", -lam, 1.0], ["egt", egt_t, 1.0], ["boost", boost_bar, 1.0], ["starved", 1.0 - starved, 1.0], ["miss", misfire[0], 1.0], ["smoke", smoke.x, 1.0], ["map", map_kpa, 1.0]]:
		if not worst.has(x[0]) or x[1] > worst[x[0]][0]: worst[x[0]] = [x[1], n]
	if n > minf(spec.redline, spec.redline + u.rev) * 0.98 and u.rev <= 0.0 and n < spec.nm_rpm: return
	var keep := wear.duplicate()
	var bar := oil_bar
	var visc := _visc(t_oil) * tn.visc
	for i in 60: _oil(0.1, n, visc)
	_wear(1.0, n)
	for k in wear:
		var rate: float = wear[k] - keep[k]
		if rate > 0.0 and 1.0 / rate < life: life = 1.0 / rate; life_of = k
	wear = keep
	oil_bar = bar
