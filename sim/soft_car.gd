class_name SoftCar
extends CarSim
## Voiture à structure souple : moteur et boîte de CarSim, châssis, suspension, pneus et tôle calculés par la bibliothèque native.
## Les grandeurs planes de CarSim (pos, yaw, vx...) sont relues dans la structure, pour les écrans qui s'en servent.
var world: RefCounted     ## MondeSouple
var id := -1
var y := 0.0
var flipped := false
var crush := PackedFloat32Array([0, 0, 0, 0, 0])
var hits: Array = []
var lost := [false, false, false, false]
## Ouvrants : {id, k (indice dans la structure), state 0 fermé, 1 battant, 2 arraché}
var panels: Array = []
var steer_angle := 0.0
## Sol sous chaque roue : reçoit une position en plan, rend [adhérence, rugosité, traînée, vibreur]. Sans lui, bitume partout.
var under := Callable()
var wheels: Array = [{}, {}, {}, {}]  ## dernier état lu de chaque roue
var ground: Array = [[1.0, 1.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]]  ## sol lu sous chaque roue
var abs_live := false     ## l'antiblocage travaille en ce moment
var aligning := 0.0       ## couple ressenti dans le volant, en Nm
var _self := 0.0
## Relevé du dernier choc : comme l'enregistreur d'un crash-test, accélération filtrée sur 3 ms.
var rec := {}
var _felt := Vector3.ZERO
var _quiet := 9.0

func _init(b: Build) -> void:
	super(b)
	hurt["toit"] = 0.0
	abs_on = b.year() >= 1998

func _record(dt: float, v: Vector3, a: Vector3, news: Array) -> void:
	_felt = _felt.lerp(a, clampf(dt / 0.003 * 0.5, 0.0, 1.0))
	var dv := 0.0
	for x in news: dv += x.dv
	_quiet = 0.0 if dv > 0.25 else _quiet + dt
	if dv > 0.25 and (rec.is_empty() or rec.done):
		rec = {"v0": v - a * dt, "t": 0.0, "g": 0.0, "dv": 0.0, "len": 0.0, "kj": 0.0, "done": false}
	if rec.is_empty() or rec.done: return
	rec.t += dt
	if dv > 0.25:
		rec.len = rec.t
		rec.kj = maxf(rec.kj, 0.5 * m * ((rec.v0 as Vector3).length_squared() - v.length_squared()) / 1000.0)
	rec.g = maxf(rec.g, _felt.length() / 9.81)
	rec.dv = maxf(rec.dv, (v - rec.v0 as Vector3).length())
	if _quiet > 0.12: rec.done = true

static func available() -> bool: return ClassDB.class_exists("MondeSouple")
static func new_world() -> RefCounted: return ClassDB.instantiate("MondeSouple")

## verts : sommets de la caisse dans le repère de la voiture ; hubs : centre des quatre roues (avant gauche, avant droite, arrière gauche, arrière droite).
func attach(w: RefCounted, verts: PackedVector3Array, raw: Array, prop := false) -> void:
	world = w
	# trains symétriques : un écart de quelques millimètres dans le modèle suffirait à faire tirer la voiture
	var hubs := []
	for i in 4:
		var p: Vector3 = raw[i]
		var q: Vector3 = raw[i ^ 1]
		hubs.append(Vector3((p.x + q.x) * 0.5, (p.y + q.y) * 0.5, signf(p.z) * (absf(p.z) + absf(q.z)) * 0.5))
	var fs := build.front_share()
	var x0: float = hubs[0].x
	var x1: float = hubs[2].x
	var wm := 21.0
	var ms := m - wm * 4.0
	id = w.corps(verts, {"masse": ms, "avant": fs, "h": h - build.ride() + 0.02, "x_avant": x0, "x_arriere": x1, "figurant": prop})
	var sport := 1.0 if build.tyres == "route" else 1.35
	# antiroulis : une traction de série est réglée sous-vireuse, une propulsion plus neutre
	var bars: Array = [0.85, 0.15] if drv == "FWD" else [0.62, 0.32]
	var stiff: float = Build.SUSP[build.susp][1]
	var su := build.setup
	for i in 4:
		var front := i < 2
		var e := "_f" if front else "_r"
		var load := ms * 9.81 * (fs if front else 1.0 - fs) * 0.5
		var f := (1.45 if front else 1.6) * (1.0 if sport == 1.0 else 1.2)   # fréquence propre de caisse, en Hz
		var k := load / 9.81 * pow(TAU * f, 2.0) * stiff * (su["spring" + e] as float)
		world.roue(id, {"pos": hubs[i] - Vector3(0, (Build.SUSP[build.susp][2] as float) + su["ride" + e] * 0.001, 0), "rayon": radius_of(hubs[i]), "largeur": 0.2, "masse": wm, "ressort": k, "amorti": (su["damp" + e] as float) * 2.0 * 0.38 * sqrt(k * load / 9.81), "course": 0.11,
			"pneu": 2.1e5, "mu": mu, "barre": (su["bar" + e] as float) * k * bars[0 if front else 1] * sport, "avant": front, "charge": load})
	for i in 4: world.adherence(id, i, (0.99 if i < 2 else 1.05) * axle_grip(i < 2))
	# un pneu de dragster a des flancs mous : il tient en long, peu en travers. Et une gomme trop tendre
	# coucherait une voiture haute : la carcasse cède avant, à une part de la limite de renversement.
	var tip := absf(hubs[0].z) / (h + 0.02)
	lat = minf(0.68 if build.tyres == "drag" else 1.0, 0.80 * tip / mu)
	world.travers(id, lat)
	_rubber()

## Gomme : une semi-slick froide glisse, un pneu de route s'accommode de tout.
func _rubber() -> void:
	var q: Array = {"route": [50.0, 70.0], "sport": [50.0, 85.0], "slick": [62.0, 98.0], "drag": [88.0, 100.0]}.get(build.tyres, [50.0, 70.0])
	world.gomme(id, q[0], q[1])

## Réglage des trains vu du pneu : carrossage et pression.
func axle_grip(front: bool) -> float:
	var e := "_f" if front else "_r"
	return lerpf(Style.hold(build.setup["camber" + e], build.setup["press" + e]), Style.bite(build.setup["camber" + e], build.setup["press" + e]), 0.7)

func repair() -> void:
	world.repare(id)
	_rubber()
	brake_t = [80.0, 70.0]
	wheel_off = false
	dead = false
	align = 0.0
	hits.clear()
	rec = {}
	_quiet = 9.0
	for k in hurt: hurt[k] = 0.0
	for p in panels: p.state = 0

func radius_of(p: Vector3) -> float: return p.y

func place(t: Transform3D, v := Vector3.ZERO) -> void:
	world.place(id, t, v)
	for i in 4: lost[i] = false
	_read(DT, false)

func step(dt: float) -> void:
	var driven := wf if drv == "FWD" else (wr if drv == "RWD" else wf * 0.4 + wr * 0.6)
	var t := _drive(dt, driven)
	var g := 9.81
	# chasse : quand l'arrière décroche, les roues avant se tournent d'elles-mêmes vers la trajectoire
	var drift := atan2(vy, maxf(vx, 1.0)) if vx > 6.0 else 0.0
	_self = lerpf(_self, clampf(signf(drift) * maxf(absf(drift) - 0.05, 0.0) * 0.65, -0.42, 0.42), clampf(dt * 14.0, 0.0, 1.0))
	steer_angle = clampf(wheel_angle() + _self, -0.62, 0.62)
	var tn := tan(steer_angle)
	world.antiblocage(id, abs_on)
	var bk := brake if not launch_hold else 1.0
	var brk := bk * m * g * 1.65 * radius * (Build.BRAKES[build.brakes][1] as float)
	var soak: float = Build.BRAKES[build.brakes][2]
	var stop := hand
	for i in 4:
		var front := i < 2
		var tq := (t.x if front else t.y) * 0.5
		# différentiel à glissement limité : la roue qui s'emballe rend du couple à l'autre
		var me: float = _w[i]
		var mate: float = _w[i ^ 1]
		var lsd := 500.0 if drv != "FWD" or build.gearbox != "origine" else 90.0
		lsd += 1500.0 * build.setup.lock
		if tq != 0.0: tq -= clampf((me - mate) * 45.0, -lsd, lsd)
		var bt: float = brk * (0.31 * build.setup.bias / 62.0 if front else 0.19 * (100.0 - build.setup.bias) / 38.0)
		if not front and vx > 3.0: bt *= 0.85
		# les plaquettes perdent leur mordant au-delà de 450 °C
		var ax_i := 0 if front else 1
		bt *= 1.0 - clampf((brake_t[ax_i] - 450.0) / 500.0, 0.0, 0.55)
		brake_t[ax_i] += dt * (bt * absf(me) * 0.5 / ((3100.0 if front else 2300.0) * soak) - (brake_t[ax_i] - 25.0) * (0.006 + absf(vx) * 0.0009) * 0.5)
		if roll_extra > 0.0 and absf(vx) > 0.3: bt += roll_extra * m * g * radius * 0.25
		# épure de Jeantaud : la roue intérieure braque davantage
		var sa := atan(tn / (1.0 - tn * (0.42 if i % 2 == 0 else -0.42) * 0.7)) if front else 0.0
		if under.is_valid():
			var p: Vector2 = pos + Vector2(a if front else -b, 0.75 if i % 2 == 0 else -0.75).rotated(yaw)
			var q: Array = under.call(p)
			ground[i] = q
			world.sol_roue(id, i, q[0], q[1], q[2], q[3])
		world.commande(id, i, tq, bt, sa, stop and not front)
	var yawt := 0.0
	if stability and vx > 5.0 and absf(steer) < 1.01 and not hand:
		var want := clampf(vx * steer_angle / ((a + b) * (1.0 + vx * vx * 0.0022)), -mu * surface * g / vx, mu * surface * g / vx)
		if absf(yaw_rate) > absf(want) or yaw_rate * want < 0.0:
			var cap := mu * surface * m * g * (a + b) * 0.20
			yawt = -clampf((yaw_rate - want) * 5.0 * iz, -cap, cap)
	world.lacet(id, yawt)
	var c := build.car()
	var df := 0.5 * 1.2 * build.wing * 1.1
	world.aero(id, 0.5 * 1.2 * (c.cx + build.wing * 0.09) * c.s, df * 0.35, df * 0.65)
	world.sol(surface)
	world.avance(dt)
	_read(dt, true)
	dist += vx * dt
	if auto_shift: _auto()

var _w := [0.0, 0.0, 0.0, 0.0]

func _read(dt: float, live: bool) -> void:
	var f: Transform3D = world.repere(id)
	var e: Dictionary = world.etat(id)
	var fwd := -f.basis.x
	var flat := Vector2(-fwd.x, fwd.z)
	if flat.length() > 0.15: yaw += wrapf(flat.angle() - yaw, -PI, PI)
	pos = Vector2(-f.origin.x, f.origin.z)
	y = f.origin.y
	flipped = f.basis.y.y < 0.25
	var v: Vector3 = e.v
	vx = v.dot(fwd)
	vy = v.dot(f.basis.z)
	yaw_rate = (e.om as Vector3).dot(f.basis.y)
	if live:
		var ac: Vector3 = e.a
		ax = lerpf(ax, ac.dot(fwd), clampf(dt * 30.0, 0.0, 1.0))
		ay = lerpf(ay, ac.dot(f.basis.z), clampf(dt * 30.0, 0.0, 1.0))
	var sl := [0.0, 0.0, 0.0, 0.0]
	_eff_i = 0.0
	for i in 4:
		var r: Dictionary = world.roue_etat(id, i)
		_w[i] = r.w
		wheels[i] = r
		sl[i] = r.glisse
		var front := i < 2
		if drv == "AWD" or (drv == "FWD") == front: _eff_i += 1.3 + float(r.pente) * radius * dt
		if r.arrachee and not lost[i]:
			lost[i] = true
			wheel_off = true
			event.emit("Roue %s arrachée." % ["avant gauche", "avant droite", "arrière gauche", "arrière droite"][i])
	aligning = float(wheels[0].auto) + float(wheels[1].auto)
	abs_live = brake > 0.05 and vx > 2.0 and wheels.any(func(q): return q.abs)
	for p in panels:
		if p.state == 2: continue
		var now: int = world.ouvrant_etat(id, p.k)[0]
		if now == p.state: continue
		p.state = now
		var nm: String = PanelDB.NAMES[p.id]
		var fem := nm.begins_with("Porte")
		event.emit("%s %s." % [nm, ("arrachée" if fem else "arraché") if now == 2 else ("ouverte par le choc" if fem else "ouvert par le choc")])
	wf = (_w[0] + _w[1]) * 0.5
	wr = (_w[2] + _w[3]) * 0.5
	slip_f = sl[0] if absf(sl[0]) > absf(sl[1]) else sl[1]
	slip_r = sl[2] if absf(sl[2]) > absf(sl[3]) else sl[3]
	if live:
		var news: Array = world.chocs(id)
		hits.append_array(news)
		_record(dt, v, e.a, news)
