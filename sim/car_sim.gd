class_name CarSim
extends RefCounted
## Dynamique plane de la voiture : deux essieux, pneus à saturation, transfert de charge,
## embrayage, boîte, moteur complet. Repère : x vers l'avant, y vers la gauche.
const DT := EngineSim.DT
signal event(text: String)

var build: Build
var eng: EngineSim
var pos := Vector2.ZERO
var yaw := 0.0
var vx := 0.0
var vy := 0.0
var yaw_rate := 0.0
var wf := 0.0
var wr := 0.0
var gear := 1             ## 0 point mort, -1 marche arrière
var throttle := 0.0
var brake := 0.0
var steer := 0.0          ## -1 à 1, positif à gauche
var auto_shift := true
var traction := false
var stability := false   ## correcteur de trajectoire
var shift_t := 0.0
var gear_damage := 0.0
var gear_broken := false
var surface := 1.0        ## adhérence du sol
var roll_extra := 0.0
var grade := 0.0          ## pente dans le sens de la marche, positive en montée
var ax := 0.0
var ay := 0.0
var slip_f := 0.0
var slip_r := 0.0
var dist := 0.0
var launch_hold := false  ## frein de ligne

# dégâts
var hurt := {"avant": 0.0, "arriere": 0.0, "gauche": 0.0, "droite": 0.0}
var align := 0.0          ## train faussé, tire d'un côté
var wheel_off := false
var dead := false         ## moteur hors d'usage après un choc
var hand := false         ## frein à main
var abs_on := true        ## antiblocage : d'origine sur les voitures récentes, imposé par les aides
var box := "man"          ## man : embrayage piloté, conv : convertisseur de couple, dct : double embrayage
var brake_t := [80.0, 70.0]  ## température des disques avant et arrière, en °C
var _lock := 0.0          ## pontage du convertisseur
var _amp := 1.0           ## multiplication de couple du convertisseur

var m := 1000.0
var iz := 1500.0
var a := 1.2
var b := 1.2
var h := 0.5
var mu := 1.0
var lat := 1.0            ## part de l'adhérence disponible en virage
var radius := 0.3
var ratios: Array = []
var final := 4.0
var drv := "FWD"
var limit := 300.0
var shift_time := 0.25
var _acc := 0.0
var _axf := 0.0
var _shift_lock := 0.0
var _tc_mem := 0.0        ## couple d'embrayage mémorisé
var _eff_i := 5.0         ## inertie apparente des roues motrices, pneu compris
var _slope := 0.0
var _bite := Vector2.ONE   ## tenue latérale de chaque train, selon ses réglages

func _init(bd: Build) -> void:
	build = bd
	eng = bd.make_engine()
	var c := bd.car()
	m = bd.mass()
	var wb: float = c.wb
	var fs := bd.front_share()
	b = wb * fs
	a = wb - b
	h = c.h + bd.ride()
	iz = m * wb * wb * 0.24
	mu = bd.grip()
	var su := bd.setup
	# raidir un train lui retire de la tenue au profit de l'autre
	var bal: float = clampf((su.bar_f * su.spring_f - su.bar_r * su.spring_r) * 0.02, -0.05, 0.05)
	_bite = Vector2(Style.bite(su.camber_f, su.press_f) - bal, Style.bite(su.camber_r, su.press_r) + bal)
	radius = c.wheel
	ratios = bd.gears()
	final = bd.final_ratio()
	drv = bd.drivetrain()
	limit = bd.gear_limit()
	shift_time = Build.GEARBOXES[bd.gearbox][4]
	if bd.gearbox == "origine" and not eng.spec.is_ev(): box = c.get("box", "man")
	elif not eng.spec.is_ev(): box = Build.BOX.get(bd.gearbox, "man")
	if box != "man": shift_time = 0.16 if box == "conv" else 0.09
	eng.broke.connect(func(_id, t): event.emit(t))

func ready_to_go() -> void:
	eng.warm_up()
	eng.heat_speed = 1.5
	eng.ignition = true
	eng.fuel_rail = 1.0
	eng.glow = 1.0
	eng.volts = 13.8
	eng.rpm = 0.0 if eng.spec.is_ev() else eng.spec.idle * 1.1
	eng.running = true

func kmh() -> float: return vx * 3.6
## Angle de braquage demandé. Au volant complet, les pneus avant arrivent juste à leur limite, comme sous la main d'un bon conducteur.
func wheel_angle() -> float:
	var v := maxf(absf(vx), 0.0)
	return steer * clampf(build.setup.steer, 0.7, 1.4) * minf(0.60, atan((a + b) * mu * lat * surface * 9.81 / maxf(v * v, 1.0)) + 0.13)

func total_ratio() -> float:
	if gear == 0: return 0.0
	if gear < 0: return -(ratios[0] as float) * final
	return (ratios[gear - 1] as float) * final

func shift(to: int) -> void:
	to = clampi(to, -1 if not eng.spec.is_ev() or true else 0, ratios.size())
	if to == gear or shift_t > 0.0: return
	if to < 0 and vx > 2.0: return
	gear = to
	shift_t = shift_time

func advance(dt: float) -> void:
	_acc = minf(_acc + dt, 0.1)
	while _acc >= DT:
		_acc -= DT
		step(DT)

## Moteur, embrayage et boîte sur un pas. driven : vitesse des roues motrices. Rend le couple aux essieux avant et arrière.
func _drive(dt: float, driven: float) -> Vector2:
	# --- moteur et transmission
	var ratio := total_ratio()
	shift_t = maxf(shift_t - dt, 0.0)
	_shift_lock = maxf(_shift_lock - dt, 0.0)
	var ped := throttle
	if traction and vx < 80.0:
		var sl := maxf(slip_f if drv != "RWD" else 0.0, slip_r if drv != "FWD" else 0.0)
		ped *= clampf(1.0 - (sl - 0.09) * 5.0, 0.04, 1.0)
	if stability and vx > 5.0: ped *= clampf(1.0 - (absf(vy - b * yaw_rate) / vx - 0.14) * 7.0, 0.0, 1.0)
	if shift_t > 0.0 and gear > 1: ped *= 0.15 if box == "man" else 0.75
	if eng.tune.vmax > 0.0: ped *= clampf((eng.tune.vmax - kmh()) * 0.25, 0.0, 1.0)
	eng.pedal = ped
	eng.launch_on = launch_hold or throttle > 0.5 and brake > 0.5 and absf(vx) < 1.0
	eng.airflow = maxf(vx, 0.0)
	var we := eng.rpm * TAU / 60.0
	var wg := driven * ratio
	var tc := 0.0
	if eng.spec.is_ev(): we = eng.rpm * TAU / 60.0
	_amp = 1.0
	if box == "conv" and ratio != 0.0 and not gear_broken: tc = _converter(dt, we, wg, ratio)
	elif ratio != 0.0 and not gear_broken and (shift_t <= shift_time * 0.35 or box == "dct"):
		var cap := maxf(eng.spec.nm * (1.0 + eng.boost_bar) * 1.7, 200.0) * (1.0 - shift_t / shift_time * (1.0 if box == "man" else 0.4))
		if not eng.spec.is_ev():
			# embrayage automatique : patine sous le régime de ralenti
			var w_idle := eng.spec.idle * TAU / 60.0
			var bite := clampf((we - w_idle * 1.12) / (w_idle * (1.2 + throttle * 0.9)), 0.0, 1.0)
			if wg < w_idle * 1.05:
				cap *= bite * clampf(throttle * 2.0, 0.0, 1.0)
				# double embrayage : l'embrayage lèche au ralenti, la voiture rampe
				if box == "dct" and we > w_idle * 0.85: cap = maxf(cap, eng.spec.nm * 0.09 * (1.0 - clampf(brake * 1.5, 0.0, 0.8)))
			if launch_hold: cap = 0.0
		var jg := maxf(_eff_i / (ratio * ratio), 0.002)
		var je := eng.inertia
		var jeq := je * jg / (je + jg)
		# couple mémorisé + correction : annule le glissement résiduel une fois l'embrayage collé
		tc = clampf(_tc_mem + (we - wg) * 0.5 * jeq / dt, -cap, cap)
		_tc_mem = lerpf(_tc_mem, tc, 0.35)
	else: _tc_mem = 0.0
	eng.load_torque = tc
	if dead: eng.running = false
	eng.step(dt)
	if absf(tc) > limit * 1.05 and shift_t <= 0.0 and not eng.spec.is_ev():
		gear_damage += (absf(tc) / limit - 1.0) * dt * 0.55
		if gear_damage >= 1.0 and not gear_broken:
			gear_broken = true
			event.emit("Boîte cassée : %d Nm pour une limite de %d." % [absf(tc), limit])
	var assist := 0.0
	if eng.spec.assist_kw > 0.0 and throttle > 0.3 and gear > 0:
		assist = minf(eng.spec.assist_nm, eng.spec.assist_kw * 1000.0 / maxf(we, 30.0)) * throttle
	var t_wheels := (tc * _amp + assist) * ratio * 0.92
	var tf := 0.0
	var trr := 0.0
	match drv:
		"FWD": tf = t_wheels
		"RWD": trr = t_wheels
		_:
			tf = t_wheels * 0.4
			trr = t_wheels * 0.6
			var visc := clampf((wf - wr) * 600.0, -1500.0, 1500.0)
			tf -= visc; trr += visc
	return Vector2(tf, trr)

## Convertisseur : couple transmis selon le carré du régime, multiplié au démarrage, ponté dès que la voiture roule.
func _converter(dt: float, we: float, wg: float, ratio: float) -> float:
	var stall := clampf(eng.spec.nm_rpm * 1.25, 1900.0, 2900.0) * TAU / 60.0
	var sr := clampf(wg / maxf(we, 20.0), -0.5, 1.5)
	var fluid := eng.spec.nm * pow(we / stall, 2.0) * clampf((1.0 - sr) / 0.18, -0.6, 1.0)
	if launch_hold: fluid *= 0.15
	var on := sr > 0.80 and wg > 1150.0 * TAU / 60.0 and not launch_hold
	_lock = move_toward(_lock, 1.0 if on else 0.0, dt * (3.5 if on else 9.0))
	if shift_t > 0.0: _lock = minf(_lock, 0.45)
	var cap := maxf(eng.spec.nm * (1.0 + eng.boost_bar) * 1.7, 200.0) * _lock
	var jg := maxf(_eff_i / (ratio * ratio), 0.002)
	var jeq := eng.inertia * jg / (eng.inertia + jg)
	var tc := clampf(_tc_mem + (we - wg) * 0.5 * jeq / dt, -cap, cap)
	_tc_mem = lerpf(_tc_mem, tc, 0.35)
	_amp = lerpf(lerpf(1.85, 1.0, clampf(sr / 0.85, 0.0, 1.0)), 1.0, _lock)
	return tc + fluid * (1.0 - _lock)

func step(dt: float) -> void:
	var g := 9.81
	var wb := a + b
	var df := 0.5 * 1.2 * vx * vx * build.wing * 1.1
	_axf = lerpf(_axf, ax, dt * 9.0)
	var tr := m * _axf * h / wb
	var fzf := maxf(m * g * b / wb - tr + df * 0.35, 60.0)
	var fzr := maxf(m * g * a / wb + tr + df * 0.65, 60.0)
	var driven := wf if drv == "FWD" else (wr if drv == "RWD" else wf * 0.4 + wr * 0.6)

	var tq := _drive(dt, driven)

	# --- pneus
	var delta := wheel_angle() + align * 0.07
	var spd := maxf(absf(vx), 2.5)
	var alf := atan2(vy + a * yaw_rate, spd) - delta * signf(vx + 0.001)
	var alr := atan2(vy - b * yaw_rate, spd)
	var muz := mu * surface * (1.0 - 0.25 * absf(align))
	var tf := tq.x
	var trr := tq.y
	var bk := brake if not launch_hold else 1.0
	var brk := bk * m * g * 1.25 * radius * (Build.BRAKES[build.brakes][1] as float)
	_eff_i = 0.0
	var ra := _wheel(dt, wf, tf, brk * (build.setup.bias / 62.0) * clampf(fzf / (m * g), 0.3, 0.8), fzf, muz)
	if drv != "RWD": _eff_i += 2.6 + _slope * radius * dt
	var rb := _wheel(dt, wr, trr, brk * ((100.0 - build.setup.bias) / 38.0) * clampf(fzr / (m * g), 0.2, 0.7) * 0.9, fzr, muz)
	if drv != "FWD": _eff_i += 2.6 + _slope * radius * dt
	wf = ra.x; wr = rb.x
	slip_f = ra.z; slip_r = rb.z
	var fxf := ra.y
	var fxr := rb.y
	var lf := sqrt(maxf(1.0 - pow(fxf / (muz * fzf), 2.0), 0.04))
	var lr := sqrt(maxf(1.0 - pow(fxr / (muz * fzr), 2.0), 0.04))
	var low := clampf(absf(vx) / 2.5, 0.0, 1.0)
	var fyf := -muz * fzf * _bite.x * sin(1.47 * atan(12.5 * alf)) * lf * low
	var fyr := -muz * 1.03 * fzr * _bite.y * sin(1.47 * atan(13.0 * alr)) * lr * low

	if hand and absf(vx) > 0.2:
		# roues arrière bloquées : elles glissent sans guider
		wr = lerpf(wr, 0.0, clampf(dt * 18.0, 0.0, 1.0))
		fxr = -signf(vx) * muz * fzr * 0.62
		fyr *= 0.38
	# --- châssis
	var c := build.car()
	var drag: float = 0.5 * 1.2 * (c.cx + build.wing * 0.09) * c.s * vx * absf(vx)
	var roll := (0.012 + roll_extra + (0.05 if wheel_off else 0.0)) * m * g * clampf(vx * 2.0, -1.0, 1.0)
	var fx_t := fxf * cos(delta) + fxr - fyf * sin(delta) - drag - roll - m * g * grade
	var fy_t := fyf * cos(delta) + fyr + fxf * sin(delta)
	ax = fx_t / m
	ay = fy_t / m
	vx += (ax + vy * yaw_rate) * dt
	vy += (ay - vx * yaw_rate) * dt
	yaw_rate += (a * (fyf * cos(delta) + fxf * sin(delta)) - b * fyr) / iz * dt
	if stability and vx > 4.0:
		# freine le lacet au-delà de ce que demande le volant, dans la limite de ce que des freins peuvent faire
		var want := clampf(vx * delta / (wb * (1.0 + vx * vx * 0.0022)), -muz * g / vx, muz * g / vx)
		var over := yaw_rate - want
		if absf(yaw_rate) > absf(want) or yaw_rate * want < 0.0:
			var cap := muz * m * g * wb * 0.22 / iz
			yaw_rate -= clampf(over * 9.0, -cap, cap) * dt
	if absf(vx) < 2.5:
		var k := clampf(dt * 8.0, 0.0, 1.0)
		vy = lerpf(vy, 0.0, k)
		yaw_rate = lerpf(yaw_rate, vx * tan(delta) / wb, k)
	if bk > 0.3 and absf(vx) < 0.25 and throttle < 0.05 or launch_hold:
		vx = 0.0; vy = 0.0; yaw_rate = 0.0; wf = 0.0; wr = 0.0
	yaw += yaw_rate * dt
	pos += Vector2(cos(yaw) * vx - sin(yaw) * vy, sin(yaw) * vx + cos(yaw) * vy) * dt
	dist += vx * dt
	if auto_shift: _auto()

## Rend (vitesse de roue, force longitudinale, glissement).
func _wheel(dt: float, w: float, drive_t: float, brake_t: float, fz: float, muz: float) -> Vector3:
	var inertia := 2.6
	var den := maxf(absf(vx), 3.0)
	var s := (w * radius - vx) / den
	var peak := muz * fz
	var f := peak * sin(1.5 * atan(11.0 * s))
	var slope := peak * 16.5 / (1.0 + 121.0 * s * s) * radius / den
	_slope = slope
	var t := drive_t - f * radius
	var nw := w + t * dt / (inertia + slope * radius * dt)
	if brake_t > 0.0:
		# freinage avec antiblocage : le glissement reste proche de l'optimum
		var dw := brake_t * dt / (inertia + slope * radius * dt)
		var floor_w := vx * 0.92 / radius if vx > 2.0 else 0.0
		nw = maxf(nw - dw, minf(nw, floor_w)) if nw > 0.0 else minf(nw + dw, 0.0)
	s = (nw * radius - vx) / den
	return Vector3(nw, peak * sin(1.5 * atan(11.0 * s)), s)

func _auto() -> void:
	if gear < 1 or ratios.size() < 2 or shift_t > 0.0 or _shift_lock > 0.0: return
	var driven := wf if drv == "FWD" else (wr if drv == "RWD" else wf * 0.4 + wr * 0.6)
	var n_ground := vx / radius * total_ratio() * 60.0 / TAU
	var top: float = eng.spec.redline + eng.tune.rev
	var best := top * 0.965 if eng.tune.turbo_kit > 0.0 or eng.tune.cams > 0.0 else minf(top * 0.965, eng.spec.hp_rpm * 1.13)
	# une boîte automatique d'origine monte les rapports bien plus tôt en conduite douce
	var soft_box := box != "man"
	var up := lerpf(top * (0.38 if soft_box else 0.5), best, clampf(throttle * 1.2, 0.0, 1.0))
	var ne := driven * total_ratio() * 60.0 / TAU
	if gear < ratios.size() and ne > up and n_ground > top * (0.33 if soft_box else 0.42):
		shift(gear + 1); _shift_lock = 0.45
	elif gear > 1:
		var after := n_ground * (ratios[gear - 2] as float) / (ratios[gear - 1] as float)
		if after < lerpf(top * (0.21 if soft_box else 0.36), best * 0.76, throttle):
			shift(gear - 1); _shift_lock = 0.35

## Départ arrêté complet, sans affichage. Rend 0-100, 400 m, vitesse au 400 m, vitesse atteinte.
static func drag_run(bd: Build, metres := 400.0, limit_s := 40.0) -> Dictionary:
	var c := CarSim.new(bd)
	c.ready_to_go()
	c.traction = true
	c.launch_hold = true
	c.throttle = 0.6
	var hold := 0.8
	var out := {"t100": -1.0, "t400": -1.0, "v400": 0.0, "vmax": 0.0, "broken": "", "car": c}
	c.event.connect(func(t): out.broken = t)
	for i in int(hold / DT): c.step(DT)
	c.launch_hold = false
	c.throttle = 1.0
	var t := 0.0
	while t < limit_s:
		c.step(DT)
		t += DT
		out.vmax = maxf(out.vmax, c.kmh())
		if out.t100 < 0.0 and c.kmh() >= 100.0: out.t100 = t
		if c.dist >= metres:
			out.t400 = t; out.v400 = c.kmh()
			break
	return out
