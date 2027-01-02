class_name DrivePc
extends Node
## Conduite de l'édition PC : décors, météo, commandes clavier et manette, caméras, chocs, traces de pneus.
const CAMS := ["Poursuite", "Capot", "Volant", "Roue avant", "Bord de piste", "Libre"]
const WHEN := {"jour": "Après-midi", "soir": "Coucher de soleil", "pluie": "Pluie", "nuit": "Nuit"}
var d: Control                ## écran de conduite
var sc: Scenery
var dmg: Damage
var cluster: Cluster
var half := Vector2(2.0, 0.85)
var crush := Vector2.ZERO     ## longueur perdue à l'avant et à l'arrière
var body: AnimatableBody3D
var look := Vector2.ZERO
var free := [0.6, 0.22, 6.0]
var slow := false
var rain: CPUParticles3D
var bits: CPUParticles3D
var sparks: CPUParticles3D
var skid: MultiMesh
var oil: MultiMesh            ## gouttes laissées derrière la voiture
var _oi := 0
var _eth := 0.0
var _oil_at := Vector2.INF
var _oil_run := 0.0
var _still := 0.0
var _pool: MeshInstance3D
var _pool_a := 0.0
var _pools: Array = []
var _sk := 0
var _skp := [Vector2.INF, Vector2.INF, Vector2.INF, Vector2.INF]
var snd_hit: AudioStreamPlayer
var snd_rain: AudioStreamPlayer
var shake := 0.0
var tv := Vector3.ZERO
var _cool := 0.0
var _auto := 0.0             ## crash-test en cours : vitesse tenue
var worst := 0.0
var soft := false           ## structure souple active
var wd: RefCounted          ## MondeSouple
var view: SoftView
var me: SoftCar
var road: RoadAudio
var pit: Cockpit             ## poste de conduite
var _ped := Vector2.ZERO     ## course des pédales, filtrée comme un vrai pied
var _head := Vector3.ZERO    ## balancement de la tête, en mètres dans le repère de la voiture
var _headv := Vector3.ZERO
var _av := Vector3.ZERO      ## accélération ressentie, lissée
var _lag := Vector3.ZERO     ## retard de la caméra de poursuite
var _lagv := Vector3.ZERO
var _gazd := 0.0             ## direction du regard dans les virages
var _cy := 0.0
var _roll := 0.0
var gas_test := -1.0         ## pédale imposée par les essais
var props: Array = []        ## figurants : {car, view, id, home}
var _press := -1
var _press_y := 3.6
var _press_on := false
var _film := false
var card: Control            ## rapport de choc
var vp: PanelContainer       ## réglage de la vue

func _init(s: Control) -> void: d = s

func build() -> void:
	var when: String = Game.data.when if WHEN.has(Game.data.when) else "jour"
	Gfx.outdoor(d.world, when)
	sc = Scenery.new(d.world, when)
	soft = d.mode in ["track", "zone", "ville"] and Game.data.soft and SoftCar.available()
	sc.soft = soft
	if d.mode != "ville": Relief.on = d.mode == "track"
	match d.mode:
		"track": sc.track(d.track, d._ribbon, sc.forest)
		"zone": sc.zone(sc.forest)
		"ville": pass
		_:
			sc.strip(sc.forest)
			d._tree_lights()

func ready_car() -> void:
	var s: Vector3 = Game.build.car().size
	half = Vector2(s.x * 0.5, s.y * 0.5)
	crush = Vector2.ZERO
	pit = Cockpit.new(d.car, sc.when == "nuit")
	if soft: _soft_world()
	else: dmg = Damage.new(d.car)
	if d.mode == "zone":
		body = AnimatableBody3D.new()
		body.sync_to_physics = false
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(s.x, s.z * 0.8, s.y)
		c.shape = b
		c.position.y = s.z * 0.45
		body.add_child(c)
		d.world.add_child(body)
	if sc.when != "jour":
		for z: float in [-0.6, 0.6]:
			var l := SpotLight3D.new()
			l.position = Vector3(-half.x + 0.1, 0.62, z * half.y)
			l.rotation = Vector3(-0.055, PI / 2 - z * 0.05, 0)
			l.light_color = {"blanc": Color(0.93, 0.97, 1.0), "jaune": Color(1.0, 0.78, 0.30), "xenon": Color(0.74, 0.86, 1.0)}.get(Game.build.look.lamp, Color(1.0, 0.94, 0.82))
			l.light_energy = (95.0 if not d.town else 38.0) if sc.when == "nuit" else 14.0
			l.spot_range = 95.0
			l.spot_angle = 27.0
			l.spot_attenuation = 0.55
			l.shadow_enabled = Gfx.level > 1
			l.light_volumetric_fog_energy = 0.4
			d.car.body.add_child(l)
		var r := OmniLight3D.new()
		r.position = Vector3(half.x + 0.35, 0.62, 0)
		r.light_color = Color(1.0, 0.06, 0.03)
		r.light_energy = 0.9
		r.omni_range = 3.2
		r.shadow_enabled = false
		d.car.body.add_child(r)

func fx() -> void:
	snd_hit = _player(Snd.crash(), 0.0, false)
	road = RoadAudio.new()
	add_child(road)
	if Game.data.blur and Gfx.level > 0:
		var cp := Compositor.new()
		cp.compositor_effects = [Flou.new()]
		d.cam.compositor = cp
	if sc.wet():
		snd_rain = _player(Snd.rain(), -14.0, true)
		rain = CPUParticles3D.new()
		rain.amount = 1400 if Gfx.level > 1 else 600
		rain.lifetime = 0.55
		rain.preprocess = 0.5
		rain.local_coords = false
		rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rain.emission_box_extents = Vector3(13, 0.5, 13)
		rain.direction = Vector3(0.06, -1, 0)
		rain.spread = 1.0
		rain.initial_velocity_min = 15.0; rain.initial_velocity_max = 19.0
		rain.gravity = Vector3.ZERO
		rain.particle_flag_align_y = true
		var q := BoxMesh.new()
		q.size = Vector3(0.006, 0.55, 0.006)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.82, 0.88, 0.95, 0.20)
		q.material = m
		rain.mesh = q
		rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.world.add_child(rain)
	bits = _burst(70, 2.4, Vector3(0, -9.8, 0), 2.0, 8.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.012, 0.04)
	bm.material = Gfx.flat(Color(0.06, 0.065, 0.07), 0.4, 0.3)
	bits.mesh = bm
	sparks = _burst(90, 0.6, Vector3(0, -7, 0), 4.0, 13.0)
	var sm := BoxMesh.new()
	sm.size = Vector3(0.008, 0.09, 0.008)
	sm.material = Kit.glow(Color(1.0, 0.62, 0.2), 9.0)
	sparks.mesh = sm
	sparks.particle_flag_align_y = true
	# traces de gomme
	skid = MultiMesh.new()
	skid.transform_format = MultiMesh.TRANSFORM_3D
	skid.use_colors = true
	var pq := PlaneMesh.new()
	pq.size = Vector2(1, 1)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.012, 0.012, 0.013, 1.0)
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.roughness = 0.7
	pq.material = pm
	skid.mesh = pq
	skid.instance_count = 2400
	for i in 2400: skid.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -5, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = skid
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-4500, -80, -4500), Vector3(9000, 200, 9000))
	d.world.add_child(mi)
	oil = MultiMesh.new()
	oil.transform_format = MultiMesh.TRANSFORM_3D
	oil.use_colors = true
	oil.mesh = _blob()
	oil.instance_count = 2400
	for i in 2400: oil.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -5, 0)))
	var om := MultiMeshInstance3D.new()
	om.multimesh = oil
	om.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	om.custom_aabb = mi.custom_aabb
	d.world.add_child(om)

## Tache aplatie au contour irrégulier.
static func _blob() -> Mesh:
	var v := PackedVector3Array(); var n := PackedVector3Array()
	var r := func(k: int) -> Vector3:
		var a := TAU * k / 18
		return Vector3(cos(a), 0, sin(a)) * 0.5 * (0.80 + 0.14 * sin(a * 3.0 + 0.7) + 0.09 * sin(a * 5.0))
	for k in 18: v.append_array([Vector3.ZERO, r.call(k), r.call(k + 1)])
	for q in v: n.append(Vector3.UP)
	var m := Geo.make(v, n)
	var mt := StandardMaterial3D.new()
	mt.vertex_color_use_as_albedo = true
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.roughness = 0.08
	mt.metallic_specular = 0.35
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mt)
	return m

## Débits de fuite : [genre, gouttes par seconde].
func _leak() -> Array:
	var e: EngineSim = d.sim.eng
	if e.spec.is_ev(): return []
	if e.fx.oil_leak > 1.0 and e.oil_l > 0.02: return [Leaks.OIL, clampf(e.fx.oil_leak * 0.30, 0.5, 40.0)]
	if e.fx.cool_leak > 5.0 and e.cool_l > 0.03: return [Leaks.COOLANT, clampf(e.fx.cool_leak * 0.06, 0.6, 5.0)]
	return []

## Traînée derrière la voiture qui roule, flaque sous celle qui s'arrête.
func _drip(dt: float) -> void:
	var s: CarSim = d.sim
	var q := _leak()
	if q.is_empty() or soft and s.y > 0.4: _oil_at = Vector2.INF; return
	var where: int = s.build.car().pos
	var at := s.pos + Vector2.from_angle(s.yaw) * half.x * (0.60 if where == 0 else (-0.25 if where == 1 else -0.70))
	var v := Vector2(s.vx, s.vy).length()
	if v > 0.8:
		_still = 0.0
		if _pool: _pools.append(_pool); _pool = null
		while _pools.size() > 8: (_pools.pop_front() as Node).queue_free()
		if _oil_at == Vector2.INF: _oil_at = at
		_oil_run += dt * float(q[1])
		if _oil_run < 1.0: return
		_oil_run = fmod(_oil_run, 1.0)
		if v > 30.0 and randf() < 0.4: _oil_at = at; return
		# à vitesse élevée la goutte s'étire dans le sens de la marche
		var w := randf_range(0.03, 0.09) * (1.4 if float(q[1]) > 5.0 else 1.0)
		var p := at + Vector2(randf_range(-0.10, 0.10), randf_range(-0.10, 0.10))
		var b := Relief.seat(p, Vector2(s.vx, s.vy).rotated(s.yaw).angle() + randf_range(-0.15, 0.15), Relief.moi).scaled_local(Vector3(w * (1.0 + v * 0.18), 1, w))
		oil.set_instance_transform(_oi, Transform3D(b, Scenery.on(p, 0.009 + (_oi % 5) * 0.0004, Relief.moi)))
		oil.set_instance_color(_oi, Color(0.012, 0.008, 0.004, 0.92) if q[0] == Leaks.OIL else Color(0.40, 0.05, 0.14, 0.55))
		_oi = (_oi + 1) % oil.instance_count
		return
	_still += dt
	if _still < 0.6: return
	if _pool == null:
		_pool = Leaks.pool(q[0], 1.9)
		_pool_a = 0.02
		d.world.add_child(_pool)
		_pool.position = Scenery.on(at, 0.012, Relief.moi)
		_pool.rotation.y = randf() * TAU
	_pool_a = minf(_pool_a + dt * 0.006 * minf(float(q[1]), 12.0) * (1.0 if s.eng.running else 0.5), 0.75)
	(_pool.material_override as ShaderMaterial).set_shader_parameter("amount", _pool_a)

func _player(s: AudioStream, db: float, play: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	add_child(p)
	if play: p.play()
	return p

func _burst(n: int, life: float, g: Vector3, v0: float, v1: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n; p.lifetime = life; p.one_shot = true; p.explosiveness = 0.95; p.emitting = false
	p.local_coords = false
	p.direction = Vector3(0, 0.6, 0); p.spread = 75.0
	p.initial_velocity_min = v0; p.initial_velocity_max = v1
	p.angular_velocity_min = -600; p.angular_velocity_max = 600
	p.gravity = g
	p.scale_amount_min = 0.4; p.scale_amount_max = 1.6
	d.world.add_child(p)
	return p

func hud() -> void:
	var h := UI.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(UI.place(h, [0, 0, 0, 0], [24, 66, 640, 108]))
	for w in WHEN:
		var b := UI.toggle(WHEN[w], w == sc.when, func(_on): Game.data.when = w; Game.go("drive", d.get_meta("args", {})), 42)
		b.focus_mode = Control.FOCUS_NONE
		h.add_child(b)
	var b := UI.button("Vue", _view_panel, false, 42)
	h.add_child(b)
	UI.solid(h)
	# la barre espace et le bouton A valident le bouton sélectionné : en conduite, rien ne garde la sélection
	# les boutons ne la prennent pas du tout : la leur retirer pendant l'appui annulerait le clic de la souris
	for q in d.find_children("*", "BaseButton", true, false): q.focus_mode = Control.FOCUS_NONE
	d.get_tree().node_added.connect(_deaf)
	d.get_viewport().gui_focus_changed.connect(_no_focus)
	cluster = Cluster.new()
	cluster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.add_child(cluster)
	var s := Game.build.spec()
	cluster.red = s.redline + Game.build.tune.rev
	cluster.top = ceilf(cluster.red * 1.1 / 1000.0) * 1000.0
	var t := "Z/S gaz et frein   Q/D direction   Espace frein à main   Maj/Ctrl rapports   C caméra   V vue   H affichage   T ralenti   R redresser   P réparer   Retour arrière recommencer   F12 photo"
	if d.mode == "zone" and not soft: t = "1, 2, 3 : crash-test à 50, 80 et 120 km/h   " + t
	if d.town: t = "F descendre ou monter   G catalogue   M plan   " + t
	if d.mode == "zone" and soft: _menu()
	Pc.hint(d, t).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.lbl_info.offset_top += 74; d.lbl_info.offset_bottom += 74
	for q in d.pads.values(): q.hide()

func restart() -> void:
	if cluster: cluster.sim = d.sim
	worst = 0.0
	_auto = 0.0
	_oil_at = Vector2.INF
	if _pool: _pools.append(_pool); _pool = null
	d.sim.surface = grip()
	if soft: _soft_restart()

func grip() -> float: return 0.70 if sc.wet() else 1.0

## Remplace les pédales tactiles.
func controls() -> Vector2:
	if d.veil: return Vector2(0, 0.4)
	var want := Vector2(Keys.gas(), Keys.brake()) if gas_test < 0.0 else Vector2(gas_test, 0)
	if Keys.analog_pedals(): _ped = want; return want
	# au clavier, le pied met un quart de seconde à enfoncer la pédale et la relâche plus vite
	var dt := get_process_delta_time()
	_ped.x = move_toward(_ped.x, want.x, dt * (3.8 if want.x > _ped.x else 9.0))
	_ped.y = move_toward(_ped.y, want.y, dt * (4.5 if want.y > _ped.y else 10.0))
	return _ped

func road_noise(dt: float, q: float) -> float:
	road.update(d.sim, d.audio.cabin, sc.wet(), dt)
	if soft and not me.wheels[0].is_empty():
		q = 0.0
		for w in me.wheels: q = maxf(q, clampf((float(w.glissade) - 2.2) / 5.0, 0.0, 1.0) if w.contact else 0.0)
	return q

func drive_zone(dt: float, gas: float, brk: float) -> void:
	var s: CarSim = d.sim
	steer(dt)
	s.throttle = gas; s.brake = brk
	if _film:
		s.throttle = 0.0; s.brake = 0.0; s.steer = 0.0
	if soft: _machines(dt)
	if _auto > 0.0:
		s.throttle = 0.0; s.brake = 0.0; s.steer = 0.0
		s.vx = _auto; s.vy = 0.0; s.yaw_rate = 0.0
		for w in ["wf", "wr"]: s.set(w, _auto / s.radius)
		if s.pos.x > 116.0 and not slow: _slow(true)
	reverse(gas, brk)
	s.surface = grip() if soft or absf(s.pos.x - 90.0) < 210.0 and absf(s.pos.y) < 150.0 else 0.5
	s.advance(dt)
	d.lbl_time.text = ""
	d.lbl_info.text = "Choc le plus fort : %d km/h" % (worst * 3.6) if worst > 2.0 else ""

func steer(dt: float) -> void:
	var s: CarSim = d.sim
	var t := Keys.steer()
	if Keys.analog(): d.steer = lerpf(d.steer, t, clampf(dt * 12.0, 0.0, 1.0))
	else:
		# la main ralentit en approchant de la butée ; le couple d'auto-alignement ramène le volant plus vite
		var back: bool = absf(t) < absf(d.steer) or t * d.steer < 0.0
		var rate := (6.0 if back else 3.0 * (1.15 - absf(d.steer) * 0.6)) / (1.0 + absf(s.vx) * (0.010 if back else 0.018))
		d.steer = move_toward(d.steer, t, rate * dt)
	s.steer = d.steer
	s.hand = Keys.hand()

func reverse(gas: float, brk: float) -> void:
	var s: CarSim = d.sim
	if s.vx < 0.6 and brk > 0.3 and gas < 0.05 or s.gear < 0 and brk > 0.3:
		s.gear = -1; s.throttle = brk * 0.5; s.brake = 0.0
	elif s.gear < 0 and gas > 0.05:
		s.brake = 1.0 if s.vx < -0.5 else 0.0
		if s.vx > -0.5: s.gear = 1

## Tous les contacts de l'image ; à appeler après l'avance de la simulation.
func collide(dt: float) -> void:
	_cool = maxf(_cool - dt, 0.0)
	var s: CarSim = d.sim
	if d.town: d.town.collide(dt)
	if soft: _soft_hits(); return
	if d.town: return
	for b in sc.boxes:
		var o := Crash.overlap(s.pos + Vector2((crush.y - crush.x) * 0.5, 0).rotated(s.yaw), s.yaw, half - Vector2((crush.x + crush.y) * 0.5, 0), b.c, b.a, b.h)
		if not o.is_empty(): _hit(o.n, o.p, o.depth, b.r)
	if d.mode == "track":
		var t: Track = d.track
		var n := t.dirs[t.idx].orthogonal() * signf(t.offset(s.pos))
		# normale dirigée vers la piste
		if (t.pts[t.idx] - s.pos).dot(n) < 0.0: n = -n
		_plane(n, t.pts[t.idx] - n * 15.92)
	elif d.mode == "drag":
		_plane(Vector2(0, 1), Vector2(0, -10.4)); _plane(Vector2(0, -1), Vector2(0, 10.4))

func _plane(n: Vector2, p: Vector2) -> void:
	var s: CarSim = d.sim
	var deep := 0.0
	var at := Vector2.ZERO
	var cnt := 0.0
	for c in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var q: Vector2 = s.pos + (half * c - Vector2(crush.x if c.x > 0 else -crush.y, 0)).rotated(s.yaw)
		var o := (p - q).dot(n)
		if o > 0.0: at += q * o; cnt += o; deep = maxf(deep, o)
	if deep > 0.0 and deep < 6.0: _hit(n, at / cnt, deep, 0.7)

func _hit(n: Vector2, p: Vector2, depth: float, r: float) -> void:
	var s: CarSim = d.sim
	s.pos += n * minf(depth + 0.002, 0.8)
	var dv := Crash.bounce(s, n, p)
	if dv >= 0.8: crash_marks(n, p, dv, r)

## Tôle, mécanique, bruit et étincelles d'un choc de dv m/s.
func crash_marks(n: Vector2, p: Vector2, dv: float, r: float) -> void:
	var s: CarSim = d.sim
	var kmh := dv * 3.6
	worst = maxf(worst, dv)
	if _auto > 0.0:
		_auto = 0.0
		d.lbl_info.text = ""
	var q := (p - s.pos).rotated(-s.yaw)
	var to := n.rotated(-s.yaw)
	Crash.damage(s, dv, q, half)
	var lp := Vector3(-q.x, 0.52, q.y)
	if dv > 1.8:
		# énergie dissipée : la tôle cède d'environ un centimètre par km/h
		var deep := clampf(pow(kmh / 100.0, 1.25), 0.015, 1.1)
		dmg.hit(lp, Vector3(-to.x, 0, to.y), deep, clampf(r, 0.16, 1.4))
		# la caisse raccourcit et avance d'autant : le nez reste au contact du mur
		if absf(to.x) > 0.7:
			var side := 0 if to.x < 0.0 else 1
			var was := crush[side]
			crush[side] = minf(was + deep * 0.85, half.x * 0.55)
			s.pos -= n * (crush[side] - was)
	shake = minf(shake + dv * 0.02, 0.35)
	var w := Scenery.on(p, 0.5, Relief.moi)
	if _cool <= 0.0:
		_cool = 0.09
		snd_hit.volume_db = clampf(-26.0 + dv * 2.4, -26.0, 3.0)
		snd_hit.pitch_scale = clampf(1.35 - dv * 0.03, 0.7, 1.4) * randf_range(0.94, 1.06)
		snd_hit.play()
		sparks.position = w; sparks.restart()
		if dv > 4.0: bits.position = w; bits.restart()

func _slow(on: bool) -> void:
	slow = on
	Engine.time_scale = 0.22 if on else 1.0
	AudioServer.playback_speed_scale = 0.5 if on else 1.0

func _exit_tree() -> void:
	if d.mode != "ville" and Relief.tenant == 0: Relief.on = false
	_slow(false)
	if dmg: dmg.finish()
	save_own(d.sim, (d.get_meta("args", {}) as Dictionary).get("own", ""))

## Les dégâts d'une voiture du parc sont réels.
func save_own(s: CarSim, uid: String) -> void:
	var o := Game.car_of(uid)
	if o.is_empty(): return
	o.body = clampf(o.body - Crash.total(s) * 0.9, 0.08, 1.0)
	for f in s.eng.faults:
		if not o.faults.any(func(x): return x.id == f.id): o.faults.append(f.duplicate()); o.known.append(f.id)
	Game.save()

# --- changer de voiture en ville

## Détache la voiture conduite : elle garde sa structure, ses bosses et son moteur.
func unhook() -> Dictionary:
	var o := {"car": d.car, "sim": d.sim, "build": Game.build, "pc": {"half": half, "crush": crush, "pit": pit, "dmg": dmg, "me": me, "view": view}, "soft": soft}
	if soft:
		o.view = view; o.id_ = me.id
		props.append(o)
		wd.dort(me.id, true)
	else: d.sim.vx = 0.0; d.sim.vy = 0.0; d.sim.yaw_rate = 0.0
	d.sim.throttle = 0.0; d.sim.eng.running = false
	return o

func hook(o: Dictionary) -> void:
	props.erase(o)
	d.car = o.car; d.sim = o.sim
	half = o.pc.half; crush = o.pc.crush; pit = o.pc.pit; dmg = o.pc.dmg; me = o.pc.me; view = o.pc.view
	if soft: wd.dort(me.id, false)
	else: d.sim.pos = Ville.plan(o.at); d.sim.yaw = o.yaw
	_taken_over()

## Monte une voiture neuve, décrite par Game.build, sans toucher au monde souple ni aux autres.
func fresh() -> void:
	d.car = CarView.new()
	d.world.add_child(d.car)
	d.car.setup(Game.build)
	ready_car()
	d._own_look()
	d.sim = new_sim() if soft else CarSim.new(Game.build)
	d.tune_sim()
	if soft: me.repair()
	_taken_over()

func _taken_over() -> void:
	d.town.half = half
	_skp = [Vector2.INF, Vector2.INF, Vector2.INF, Vector2.INF]
	_oil_at = Vector2.INF; _still = 0.0
	if _pool: _pools.append(_pool); _pool = null
	if card: card.queue_free(); card = null
	d.sim.surface = grip()
	var s := Game.build.spec()
	cluster.sim = d.sim
	cluster.red = s.redline + Game.build.tune.rev
	cluster.top = ceilf(cluster.red * 1.1 / 1000.0) * 1000.0
	d.audio.queue_free()
	d.audio = EngineAudio.new()
	d.add_child(d.audio)
	d.audio.setup(s)
	d.fell = ""
	d.lbl_info.text = ""

## Voiture abandonnée depuis longtemps : la fourrière passe.
func scrap(o: Dictionary) -> void:
	props.erase(o)
	if soft: wd.place(o.pc.me.id, Transform3D(Basis(), Vector3(0, -800, 0)), Vector3.ZERO); wd.dort(o.pc.me.id, true)
	elif o.pc.dmg: o.pc.dmg.finish()
	o.car.queue_free()

func on_foot(yes: bool) -> void:
	cluster.visible = not yes
	_slow(false)
	look = Vector2.ZERO

func test(kmh: float) -> void:
	if soft: play("mur%d" % kmh); return
	d.restart()
	d.rebuild_car()
	var s: CarSim = d.sim
	var v := kmh / 3.6
	s.pos = Vector2(128.8 - half.x - v * 1.9, 0)
	s.yaw = 0.0
	d.cam_yaw = 0.0
	_auto = v
	s.gear = 1 if s.eng.spec.is_ev() else 0
	Game.data.camera = 5
	free = [0.15, 0.17, 6.3]

func input(e: InputEvent) -> void:
	if d.foot and d.foot.input(e): d.get_viewport().set_input_as_handled(); return
	if e is InputEventMouseMotion and e.button_mask != 0:
		if Game.data.camera == 5: free[0] -= e.relative.x * 0.005; free[1] = clampf(free[1] + e.relative.y * 0.004, 0.02, 1.4)
		else: look = (look - e.relative * 0.004).clamp(Vector2(-2.6, -0.6), Vector2(2.6, 0.6))
	if e is InputEventMouseButton and e.pressed:
		var z := int(e.button_index == MOUSE_BUTTON_WHEEL_DOWN) - int(e.button_index == MOUSE_BUTTON_WHEEL_UP)
		var cm := int(Game.data.camera)
		if z != 0:
			if cm == 5: free[2] = clampf(free[2] * (1.1 if z > 0 else 0.9), 2.5, 25.0)
			else:
				var k := "dist" if cm == 0 else "fov"
				ViewPanel.set_v(cm, k, ViewPanel.get_v(cm, k) + z * (0.4 if cm == 0 else 2.0))
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_RIGHT_SHOULDER: _shift(1)
			JOY_BUTTON_LEFT_SHOULDER: _shift(-1)
			JOY_BUTTON_Y: _next_cam()
			JOY_BUTTON_BACK: d.restart()
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
				var cm := int(Game.data.camera)
				var k := "dist" if cm == 0 else "fov"
				ViewPanel.set_v(cm, k, ViewPanel.get_v(cm, k) + (0.4 if cm == 0 else 2.0) * (1.0 if e.button_index == JOY_BUTTON_DPAD_DOWN else -1.0))
			JOY_BUTTON_X: d._rescue_any()
			JOY_BUTTON_B: _slow(not slow)
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_C: _next_cam()
		KEY_V: _view_panel()
		KEY_M: if d.town: d.town.close_map() if d.town.big else d.town.open_map()
		KEY_BACKSPACE: d.restart()
		KEY_T: _slow(not slow)
		KEY_R: d._rescue_any()
		KEY_P: d.repair()
		KEY_H:
			Game.data.hud = (int(Game.data.hud) + 1) % 3
			UI.toast(d, "Affichage : " + ["masqué", "léger", "télémétrie"][Game.data.hud], UI.TXT, 1.0)
		KEY_SHIFT: _shift(1)
		KEY_CTRL: _shift(-1)
	if d.mode == "zone":
		match e.physical_keycode:
			KEY_1, KEY_KP_1: test(50)
			KEY_2, KEY_KP_2: test(80)
			KEY_3, KEY_KP_3: test(120)
			KEY_4, KEY_KP_4: play("poteau")
			KEY_5, KEY_KP_5: play("face")
			KEY_6, KEY_KP_6: play("tonneau")
			KEY_7, KEY_KP_7: play("tremplin")
			KEY_8, KEY_KP_8: play("chute")
			KEY_9, KEY_KP_9: play("presse")

func _shift(by: int) -> void:
	if not Game.data.auto: d.sim.shift(clampi(d.sim.gear + by, 1, 9))

func _next_cam() -> void:
	Game.data.camera = (Game.data.camera + 1) % CAMS.size()
	look = Vector2.ZERO
	if vp: _view_panel(); _view_panel()
	UI.toast(d, "Caméra : " + CAMS[Game.data.camera], UI.TXT, 1.0)

func _physics_process(_dt: float) -> void:
	if body: body.global_transform = (d.car as Node3D).global_transform

## Image du monde quand le conducteur est descendu : la pluie, le moteur et les fuites continuent sans lui.
func show_left(dt: float) -> void:
	if dmg: dmg.update()
	if rain: rain.position = d.cam.position + Vector3(0, 6.5, 0)
	_drip(dt)
	d.audio.cabin = move_toward(d.audio.cabin, 0.0, dt * 5.0)

func show(dt: float) -> void:
	var s: CarSim = d.sim
	if dmg: dmg.update()
	var h: float = s.y if soft else 0.0
	shake = lerpf(shake, 0.0, clampf(dt * 5.0, 0.0, 1.0))
	if Game.data.recenter and Input.get_mouse_button_mask() == 0 and s.vx > 3.0: look = look.lerp(Vector2.ZERO, clampf(dt * 2.0, 0.0, 1.0))
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.2: look = look.lerp(Vector2(-rs.x * 2.4, -rs.y * 0.5), clampf(dt * 8.0, 0.0, 1.0))
	var cam: Camera3D = d.cam
	var car: CarView = d.car
	var v := clampf(s.vx / 60.0, 0.0, 1.0)
	var jit := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake
	cam.near = 0.05
	var bt := car.global_transform * car.body.transform
	var sz: Vector3 = Game.build.car().size
	_feel(dt)
	var mode := int(Game.data.camera)
	var vv := func(k: String) -> float: return ViewPanel.get_v(mode, k)
	var tl := deg_to_rad(vv.call("tilt"))
	var fw: float = vv.call("fov")
	var off := Vector3(-vv.call("fwd"), vv.call("up"), vv.call("side") * -1.0)
	match mode:
		0:
			# suiveuse sur ressort : elle prend du retard à l'accélération, se tasse au freinage, glisse vers l'extérieur en virage
			var f := Vector2.from_angle(d.cam_yaw + look.x)
			var ground := maxf(Relief.h(s.pos, Relief.moi), h - 0.3)
			var long := maxf(sz.x, 3.8)
			var lg: Vector3 = _lag * vv.call("lag")
			var dd := maxf(3.1 + vv.call("dist"), 0.9)
			var at := Scenery.to3(s.pos - f * (long * 0.5 + dd + v * 0.7 + lg.x), ground + sz.z * 0.95 + 0.12 + look.y * 2.0 + lg.y + off.y) + Scenery.to3(f.orthogonal()) * (lg.z - off.z)
			at.y = maxf(at.y, Relief.h(Vector2(-at.x, at.z), Relief.moi) + 0.45)
			_cy = lerpf(_cy, ground, clampf(dt * 9.0, 0.0, 1.0)) if absf(_cy - ground) < 3.0 else ground
			if d.town: at = d.town.clear(Scenery.on(s.pos, 1.2, Relief.moi), at)
			cam.look_at_from_position(at + jit, Scenery.to3(s.pos + f * 3.0, _cy + sz.z * 0.62) + Scenery.to3(f.orthogonal()) * -off.z, Vector3.UP)
			cam.rotate_object_local(Vector3.RIGHT, tl)
			cam.rotate_object_local(Vector3.BACK, _roll)
			cam.fov = clampf(47.0 + v * 15.0 + fw, 15.0, 110.0)
		1: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + look.x) * Basis(Vector3.RIGHT, -0.06 + look.y + tl), Vector3(-half.x * 0.42, sz.z * 0.80, 0) + off), jit, 60.0 + v * 8.0 + fw)
		2:
			# l'œil est tenu par le cou : il s'enfonce, part en avant au freinage et de côté en virage ; le regard cherche la corde
			var hb := Basis(Vector3.UP, PI / 2 + look.x + _gazd) * Basis(Vector3.RIGHT, -0.085 + look.y + tl)
			var m := bt * Transform3D(hb, pit.eye + _head + off)
			# la tête garde l'horizon à moitié
			var e := m.basis.orthonormalized()
			var lvl := Basis.looking_at(-e.z, Vector3.UP)
			_mount(cam, Transform3D(e.slerp(lvl, 0.45), m.origin), jit * 0.6, 58.0 + fw)
		3: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + 0.30 + look.x) * Basis(Vector3.RIGHT, -0.10 + look.y + tl), Vector3(half.x * 0.05, 0.55, half.y + 0.55) + off), jit, 58.0 + fw)
		4:
			var tgt := Scenery.to3(s.pos, 0.6 + maxf(h, Relief.h(s.pos, Relief.moi)))
			if tv == Vector3.ZERO or tv.distance_to(tgt) > 75.0:
				var f := Vector2.from_angle(s.yaw)
				tv = Scenery.on(s.pos + f * 45.0 + f.orthogonal() * (9.5 if randf() < 0.5 else -9.5), randf_range(1.0, 4.5), Relief.moi)
			cam.look_at_from_position(tv, tgt)
			cam.fov = clampf(rad_to_deg(2.0 * atan(4.2 / maxf(tv.distance_to(tgt), 4.0))) + fw * 0.6, 5.0, 85.0)
		_:
			var tgt := Scenery.to3(s.pos, 0.7 + maxf(h, Relief.h(s.pos, Relief.moi)))
			var dir := Vector3(sin(free[0]) * cos(free[1]), sin(free[1]), cos(free[0]) * cos(free[1]))
			tgt.y += off.y
			var at: Vector3 = tgt + dir * free[2]
			# un obstacle entre la voiture et l'œil : la caméra passe devant
			var q := PhysicsRayQueryParameters3D.create(tgt, at)
			if body: q.exclude = [body.get_rid()]
			var hit := (d.world as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
			if d.town: at = d.town.clear(tgt, at)
			if hit and hit.collider is StaticBody3D: at = tgt + dir * maxf(tgt.distance_to(hit.position) - 0.25, 1.2)
			at.y = maxf(at.y, Relief.h(Vector2(-at.x, at.z), Relief.moi) + 0.2)
			cam.look_at_from_position(at + jit, tgt)
			cam.fov = 45.0 + fw
	pit.update(s, me.steer_angle if soft else s.wheel_angle(), mode == 2, dt)
	if cluster: cluster.inside = mode == 2
	if rain: rain.position = cam.position + Vector3(0, 6.5, 0) + Scenery.to3(Vector2.from_angle(s.yaw) * s.vx * 0.35)
	_skids()
	_drip(dt)
	d.audio.cabin = move_toward(d.audio.cabin, 1.0 if int(Game.data.camera) == 2 else 0.0, dt * 5.0)

## Accélérations ressenties par la tête et par la caméra suiveuse, chacune sur son ressort amorti.
func _feel(dt: float) -> void:
	var s: CarSim = d.sim
	var a := Vector3(s.ax, 0, s.ay)
	if soft: a.y = clampf((wd.etat(me.id).a as Vector3).y, -25.0, 25.0)
	_av = _av.lerp(a, clampf(dt * 22.0, 0.0, 1.0))
	dt = minf(dt, 0.05)
	# repère voiture : +x arrière, +y haut, +z gauche. La tête part à l'opposé de l'accélération.
	var want := Vector3(_av.x * 0.0065, -_av.y * 0.0030, -_av.z * 0.0055)
	_headv += ((want - _head) * 260.0 - _headv * 20.0) * dt
	_head = (_head + _headv * dt).clamp(Vector3(-0.09, -0.05, -0.08), Vector3(0.06, 0.05, 0.08))
	var w2 := Vector3(_av.x * 0.085, -_av.y * 0.006, _av.z * 0.040)
	_lagv += ((w2 - _lag) * 38.0 - _lagv * 9.5) * dt
	_lag = (_lag + _lagv * dt).clamp(Vector3(-0.9, -0.15, -0.6), Vector3(1.1, 0.15, 0.6))
	_roll = lerpf(_roll, clampf(_av.z * 0.0022, -0.025, 0.025), clampf(dt * 4.0, 0.0, 1.0))
	var st: float = me.steer_angle if soft else s.wheel_angle()
	_gazd = lerpf(_gazd, clampf(st * 0.9 + s.yaw_rate * 0.16, -0.32, 0.32) if s.vx > 2.0 else 0.0, clampf(dt * 3.5, 0.0, 1.0))

func _mount(cam: Camera3D, t: Transform3D, jit: Vector3, fov: float) -> void:
	cam.global_transform = Transform3D(t.basis.orthonormalized(), t.origin + jit * 0.5)
	cam.fov = fov

# --- structure souple

func _box(t: Transform3D, h: Vector3, mu := 0.35) -> int: return wd.boite(t, h, mu)

func _soft_world() -> void:
	if wd and d.town: _soft_car(); return      # nouvelle voiture dans le même monde
	wd = SoftCar.new_world()
	wd.asperites(1.0)
	if Relief.on: wd.relief(Relief.grid(), Relief.nx, Relief.x0, Relief.z0, Relief.pas); wd.ponts(Relief.deck)
	for b in sc.boxes:
		var y: float = b.get("y", 2.0)
		_box(Transform3D(Basis(Vector3.UP, b.a), Scenery.to3(b.c, y * 0.5)), Vector3(b.h.x, y * 0.5, b.h.y))
	for r in sc.ramps: _box(r.t, r.h, 0.8)
	for r in sc.rails:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var out: Vector2 = (b - a).orthogonal().normalized()
		var mid := (a + b) * 0.5
		# l'épaisseur part vers l'extérieur de la piste
		if (d.track.pts[_near(mid)] - mid).dot(out) > 0.0: out = -out
		# le tronçon suit la pente
		var pz := atan2(Relief.h(b, Relief.moi) - Relief.h(a, Relief.moi), a.distance_to(b))
		_box(Transform3D(Basis(Vector3.UP, (b - a).angle()) * Basis(Vector3(0, 0, 1), -pz), Scenery.on(mid + out * 0.22, 0.41, Relief.moi)), Vector3(a.distance_to(b) * 0.5 + 0.05, 0.42, 0.24), 0.22)
	if sc.press:
		_press = _box(Transform3D(Basis(), sc.press.position + Vector3(0, 0.5, 0)), Vector3(2.9, 0.5, 1.5), 0.6)
	_soft_car()
	if d.mode == "zone":
		for p in [["break", Vector2(96, 34), 1.35], ["cita", Vector2(99, 34.2), 1.42], ["berline", Vector2(102.2, 34), 1.30], ["compacte", Vector2(46, -84), 1.57], ["electrique", Vector2(42.6, -84), 1.57], ["berline", Vector2(170, 70), PI]]: _prop(p[0], p[1], p[2])

func _soft_car() -> void:
	me = SoftCar.new(Game.build)
	me.attach(wd, SoftView.vertices(d.car), SoftView.hubs(d.car))
	view = SoftView.new(d.car, wd, me.id)
	me.panels = view.panels
	me.under = under

func _near(p: Vector2) -> int:
	var bi := 0
	var bd := INF
	for i in d.track.pts.size():
		var q: float = p.distance_squared_to(d.track.pts[i])
		if q < bd: bd = q; bi = i
	return bi

func _prop(cid: String, p: Vector2, yaw: float) -> void:
	var b := Build.new()
	b.car_id = cid
	b.engine_id = CarDB.C[cid].engine
	b.paint = ["7a7d80", "a31515", "e8e6df", "1b3a5c", "2c2f33", "c98a12"][props.size() % 6]
	var c := CarView.new()
	d.world.add_child(c)
	c.setup(b)
	c.wear(0.55, 0.4, props.size() + 3)
	var s := SoftCar.new(b)
	s.attach(wd, SoftView.vertices(c), SoftView.hubs(c), true)
	var o := {"car": c, "view": SoftView.new(c, wd, s.id, false), "id": s.id, "home": Transform3D(Basis(Vector3.UP, yaw), Scenery.to3(p))}
	props.append(o)
	_home(o)

## Numéro de corps d'un figurant, ou d'une voiture laissée dehors.
static func _pid(o: Dictionary) -> int: return o.id_ if o.has("id_") else o.id

func _home(o: Dictionary) -> void:
	wd.repare(o.id)
	wd.place(o.id, o.home, Vector3.ZERO)
	wd.dort(o.id, true)
	o.view.mend()

func new_sim() -> SoftCar:
	# le moteur repart à neuf, la structure est réparée sans être recréée
	var s := SoftCar.new(Game.build)
	s.world = wd
	s.id = me.id
	s.panels = me.panels
	s.under = under
	me = s
	return s

## Remet la voiture à neuf sur place : tôle, vitrages, portes, roues et moteur. Le décor et les autres voitures gardent leurs dégâts.
func mend() -> void:
	cluster.sim = d.sim
	worst = 0.0
	_auto = 0.0
	_oil_at = Vector2.INF; _still = 0.0
	if _pool: _pools.append(_pool); _pool = null
	d.sim.surface = grip()
	_slow(false)
	if not soft: return
	if card: card.queue_free(); card = null
	me.repair()
	view.mend()
	_film = false

func _soft_restart() -> void:
	if card: card.queue_free(); card = null
	me.repair()
	view.mend()
	for o in props: if o.has("home") and o.home is Transform3D: _home(o)
	_film = false
	_slow(false)
	_press_on = false
	_press_y = 3.6
	put(me.pos, me.yaw)

## Sol sous une roue : [adhérence, rugosité, traînée, vibreur].
func under(p: Vector2) -> Array:
	# pluie : au-delà de 80 km/h, le pneu n'évacue plus toute l'eau
	var aqua := 1.0 - clampf((me.vx - 22.0) / 70.0, 0.0, 0.30) if sc.wet() else 1.0
	if d.town:
		var g: Array = d.town.under(p)
		return [g[0] * aqua, g[1], g[2], g[3]]
	if d.mode != "track": return [aqua, 0.55, 0.0, 0.0] if absf(p.x - 90.0) < 210.0 and absf(p.y) < 150.0 else [0.55 * aqua, 5.0, 0.09, 0.0]
	var t: Track = d.track
	var o := t.offset(p)
	var w := absf(o)
	if w < Track.HALF:
		# hors trajectoire, la poussière coûte un peu d'adhérence
		var dirt := clampf((absf(o - sc.line[t.idx]) - 2.2) * 0.02, 0.0, 0.06) if not sc.line.is_empty() else 0.0
		return [(1.0 - dirt) * aqua, 1.0, 0.0, 0.0]
	if w < Track.HALF + 1.1 and absf(t.curvature(t.idx)) > 0.009: return [(0.94 if not sc.wet() else 0.72) * aqua, 1.0, 0.0, 0.032 * sin((w - Track.HALF) / 1.1 * PI * 0.85)]
	if w < Track.HALF + 1.2: return [0.95 * aqua, 1.1, 0.0, 0.0]
	if w < Track.HALF + 2.6: return [0.74, 2.2, 0.02, 0.0]
	return [0.54, 5.5, 0.10, 0.0]

## Pose la voiture sur ses roues, à l'arrêt ou lancée.
func put(p: Vector2, yaw: float, v := 0.0, y := 0.0, b := Basis()) -> void:
	me.yaw = yaw
	var seat := Relief.seat(p, yaw, Relief.moi)
	me.place(Transform3D(seat * b, Scenery.on(p, y, Relief.moi)), seat * Vector3(-v, 0, 0))
	d.cam_yaw = yaw
	_lag = Vector3.ZERO; _lagv = Vector3.ZERO; _head = Vector3.ZERO; _headv = Vector3.ZERO; _av = Vector3.ZERO

func show_soft() -> void:
	view.update()
	# capot ouvert : le moteur tourne, coule ou reste figé comme au banc
	var e: EngineView = d.car.engine
	if e and e.visible:
		var n: float = d.sim.eng.rpm
		_eth = fmod(_eth + (n if n < 300.0 else 300.0 + (n - 300.0) * 0.07) * 6.0 * get_process_delta_time(), 720.0)
		e.animate(_eth, d.sim.eng, get_process_delta_time())
	for o in props:
		if not wd.etat(_pid(o)).dort or o.get("fresh", true): o.view.update(); o.fresh = false

func _no_focus(c: Control) -> void:
	if is_instance_valid(c) and not c is LineEdit and not c is BaseButton and d.is_ancestor_of(c): c.release_focus.call_deferred()

func _deaf(n: Node) -> void:
	if n is BaseButton and d.is_ancestor_of(n): n.focus_mode = Control.FOCUS_NONE

func _view_panel() -> void:
	if vp: vp.queue_free(); vp = null; Game.save(); return
	var v := Pc.panel(d, [1, 0, 1, 0], [-364, 172, -20, 180], 6)
	vp = v.get_parent()
	ViewPanel.fill(v, CAMS, func(i): Game.data.camera = i; look = Vector2.ZERO, _view_panel)

const PLAYS := {"mur50": ["1", "Mur 50"], "mur80": ["2", "Mur 80"], "mur120": ["3", "Mur 120"], "poteau": ["4", "Poteau"], "face": ["5", "Face-à-face"], "tonneau": ["6", "Tonneau"], "tremplin": ["7", "Tremplin"], "chute": ["8", "Chute 12 m"], "presse": ["9", "Presse"]}

func _menu() -> void:
	var h := UI.hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(UI.place(h, [0, 0, 1, 0], [24, 116, -24, 156]))
	d.set_meta("toast_y", 172.0)
	for k in PLAYS:
		var b := UI.button("%s  %s" % PLAYS[k], play.bind(k), false, 38)
		b.focus_mode = Control.FOCUS_NONE
		h.add_child(b)
	UI.solid(h)

## Scénarios : la voiture part toute seule, le ralenti s'enclenche au moment du choc.
func play(what: String) -> void:
	d.restart()
	me.gear = 0
	_film = true
	Game.data.camera = 5
	free = [0.15, 0.17, 6.3]
	match what:
		"poteau": put(Vector2(126, -22) - Vector2(80 / 3.6 * 1.5, 0), 0.0, 80 / 3.6)
		"tonneau":
			free = [0.9, 0.22, 8.5]
			put(Vector2(-12, 39.15), 0.0, 85 / 3.6)
		"tremplin":
			free = [0.35, 0.10, 9.0]
			put(Vector2(-14, -84), 0.0, 78 / 3.6)
		"chute":
			free = [0.4, 0.12, 8.0]
			put(Vector2(0, -20), 0.0, 0.0, 12.0, Basis(Vector3(0, 0, 1), 0.55))
		"presse":
			free = [0.5, 0.22, 7.5]
			put(Scenery.PRESS, 0.0)
			_press_on = true
		"face":
			var o: Dictionary = props[5]
			var v := 60 / 3.6
			put(Vector2(40, 74) - Vector2(v * 1.5, 0.35), 0.0, v)
			wd.repare(o.id)
			wd.place(o.id, Transform3D(Basis(Vector3.UP, PI), Scenery.to3(Vector2(44, 74.35) + Vector2(v * 1.5, 0))), Vector3(v, 0, 0))
		_:
			var v := float(what.trim_prefix("mur")) / 3.6
			put(Vector2(128.8 - half.x - v * 1.5, 0), 0.0, v)
	if what != "presse": _slow_at = {"chute": 1.35, "tonneau": 1.0, "tremplin": 2.05}.get(what, 1.32)

var _slow_at := -1.0

## Rapport affiché après un choc sérieux.
func _report(r: Dictionary) -> void:
	if card: card.queue_free()
	var c: PackedFloat32Array = wd.ecrasement(me.id)
	var side := 0
	for i in 5: if c[i] > c[side]: side = i
	var lost := me.lost.count(true)
	var rows := [["Vitesse d'impact", "%d km/h" % ((r.v0 as Vector3).length() * 3.6)], ["Variation de vitesse", "%d km/h" % (r.dv * 3.6)], ["Décélération maximale", "%d g" % r.g], ["Durée du choc", "%d ms" % (r.len * 1000.0)],
		["Énergie absorbée", "%d kJ" % r.kj], ["Enfoncement %s" % ["avant", "arrière", "gauche", "droit", "du toit"][side], "%d cm" % (c[side] * 100.0)]]
	if lost > 0: rows.append(["Roues arrachées", str(lost)])
	var off := me.panels.filter(func(x): return x.state == 2).map(func(x): return PanelDB.NAMES[x.id].to_lower())
	if off: rows.append(["Arraché", ", ".join(off)])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.035, 0.045, 0.90), 10, Color(1, 1, 1, 0.10), 16))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UI.vbox(6)
	p.add_child(v)
	v.add_child(UI.label("Rapport de choc", 24, UI.ACC))
	for x in rows:
		var h := UI.hbox(18)
		var l := UI.label(x[0], 19, UI.DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UI.label(x[1], 20, UI.TXT))
		v.add_child(h)
	d.add_child(UI.place(p, [0, 0, 0, 0], [24, 172, 380, 172]))
	card = p

func _machines(dt: float) -> void:
	if _slow_at > 0.0:
		_slow_at -= dt
		if _slow_at <= 0.0: _slow(true)
	if _film and (Keys.gas() > 0.1 or Keys.brake() > 0.1):
		# le joueur reprend la main
		_film = false
		_slow(false)
		if me.gear == 0: me.gear = 1
	if sc.press == null: return
	var v := 0.0
	if _press_on and _press_y > 0.55: v = -0.32
	elif not _press_on and _press_y < 3.6: v = 0.6
	_press_y = clampf(_press_y + v * dt, 0.5, 3.6)
	if _press_on and _press_y <= 0.56: _press_on = false
	sc.press.position.y = _press_y
	wd.bouge_boite(_press, Transform3D(Basis(), sc.press.position + Vector3(0, 0.5, 0)), Vector3(0, v, 0))

func _soft_hits() -> void:
	var s := me
	if not s.rec.is_empty():
		worst = maxf(worst, s.rec.dv)
		if s.rec.done and not s.rec.has("shown"):
			s.rec.shown = true
			if s.rec.dv > 4.0: _report(s.rec)
	var dv := 0.0
	var at := Vector3.ZERO
	for h in s.hits:
		dv += h.dv
		at += h.p * h.dv
	s.hits.clear()
	if dv > 0.4:
		at /= dv
		shake = minf(shake + dv * 0.03, 0.35)
		if _cool <= 0.0:
			_cool = 0.10
			snd_hit.volume_db = clampf(-24.0 + dv * 5.0, -24.0, 3.0)
			snd_hit.pitch_scale = clampf(1.35 - dv * 0.06, 0.7, 1.4) * randf_range(0.94, 1.06)
			snd_hit.play()
			sparks.position = at; sparks.restart()
			if dv > 1.4: bits.position = at; bits.restart()
	for o in props: wd.chocs(_pid(o))
	# talonnage : un choc franc sous la caisse perce le carter
	if dv > 5.5 and not me.flipped:
		var q: Vector3 = wd.repere(me.id).affine_inverse() * at
		if q.y < 0.22 and absf(q.z) < half.y * 0.75 and (q.x < half.x * 0.2) == (me.build.car().pos == 0): Crash.pierce(me)
	# dégâts lus dans la structure elle-même
	var c: PackedFloat32Array = wd.ecrasement(s.id)
	crush = Vector2(c[0], c[1])
	var i := 0
	for k in ["avant", "arriere", "gauche", "droite"]:
		var now := clampf(c[i] / (0.55 if i < 2 else 0.30), 0.0, 1.0)
		if now > s.hurt[k] + 0.04:
			s.hurt[k] = now
			Crash.effects(s, k)
		i += 1
	s.hurt.toit = maxf(s.hurt.toit, clampf(c[4] / 0.40, 0.0, 1.0))
	if maxf(maxf(c[0], c[1]) * 0.6, maxf(maxf(c[2], c[3]), c[4]) * 1.6) > 0.14: view.crack()
	for o in props:
		var q: Dictionary = wd.etat(_pid(o))
		if not q.dort and q.plastique > 45.0: o.view.crack()

## Dépose de gomme sous chaque roue qui glisse.
func _skids() -> void:
	var s: CarSim = d.sim
	var ff := absf(s.slip_f) > 0.17 or absf(s.vy + s.a * s.yaw_rate) > 3.2
	var rr := absf(s.slip_r) > 0.17 or absf(s.vy - s.b * s.yaw_rate) > 2.4 or s.hand and s.vx > 1.5
	for i in 4:
		var front := i < 2
		var p: Vector2 = s.pos + Vector2(s.a if front else -s.b, half.y * (0.84 if i % 2 == 0 else -0.84)).rotated(s.yaw)
		var old: Vector2 = _skp[i]
		var amt := 0.62
		if soft and not me.wheels[i].is_empty():
			var w: Dictionary = me.wheels[i]
			amt = clampf((float(w.glissade) - 1.3) * 0.22, 0.0, 0.8) if me.ground[i][1] < 2.0 else 0.0
			ff = amt > 0.03; rr = ff
		if soft and not wd.roue_etat(me.id, i).contact: _skp[i] = Vector2.INF; continue
		if not (ff if front else rr) or s.surface < 0.6 or absf(s.vx) < 0.8: _skp[i] = Vector2.INF; continue
		if old == Vector2.INF: _skp[i] = p; continue
		var g := p - old
		if g.length() < 0.28: continue
		_skp[i] = p
		if g.length() > 6.0: continue
		var b := Relief.seat(p, g.angle(), Relief.moi).scaled_local(Vector3(g.length() * 1.03, 1, 0.17))
		skid.set_instance_transform(_sk, Transform3D(b, Scenery.on((p + old) * 0.5, 0.008 + (_sk % 7) * 0.0004, Relief.moi)))
		skid.set_instance_color(_sk, Color(1, 1, 1, amt if not sc.wet() else amt * 0.3))
		_sk = (_sk + 1) % skid.instance_count
