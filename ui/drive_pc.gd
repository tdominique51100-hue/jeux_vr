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
var snd_wind: AudioStreamPlayer
var shake := 0.0
var tv := Vector3.ZERO
var _cool := 0.0
var _auto := 0.0             ## crash-test en cours : vitesse tenue
var worst := 0.0
var soft := false           ## structure souple active
var wd: RefCounted          ## MondeSouple
var view: SoftView
var me: SoftCar
var props: Array = []        ## figurants : {car, view, id, home}
var _press := -1
var _press_y := 3.6
var _press_on := false
var _film := false
var card: Control            ## rapport de choc

func _init(s: Control) -> void: d = s

func build() -> void:
	var when: String = Game.data.when if WHEN.has(Game.data.when) else "jour"
	Gfx.outdoor(d.world, when)
	sc = Scenery.new(d.world, when)
	soft = d.mode in ["track", "zone"] and Game.data.soft and SoftCar.available()
	sc.soft = soft
	match d.mode:
		"track": sc.track(d.track, d._ribbon, d._trees)
		"zone": sc.zone(d._trees)
		_:
			sc.strip(d._trees)
			d._tree_lights()

func ready_car() -> void:
	var s: Vector3 = Game.build.car().size
	half = Vector2(s.x * 0.5, s.y * 0.5)
	crush = Vector2.ZERO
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
			l.light_color = Color(1.0, 0.94, 0.82)
			l.light_energy = 95.0 if sc.when == "nuit" else 14.0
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
	snd_wind = _player(Snd.wind(), -80.0, true)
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
	mi.custom_aabb = AABB(Vector3(-700, -1, -500), Vector3(1400, 3, 1000))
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
		var b := Basis(Vector3.UP, Vector2(s.vx, s.vy).rotated(s.yaw).angle() + randf_range(-0.15, 0.15)).scaled_local(Vector3(w * (1.0 + v * 0.18), 1, w))
		oil.set_instance_transform(_oi, Transform3D(b, Scenery.to3(p, 0.009 + (_oi % 5) * 0.0004)))
		oil.set_instance_color(_oi, Color(0.012, 0.008, 0.004, 0.92) if q[0] == Leaks.OIL else Color(0.40, 0.05, 0.14, 0.55))
		_oi = (_oi + 1) % oil.instance_count
		return
	_still += dt
	if _still < 0.6: return
	if _pool == null:
		_pool = Leaks.pool(q[0], 1.9)
		_pool_a = 0.02
		d.world.add_child(_pool)
		_pool.position = Scenery.to3(at, 0.012)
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
	UI.solid(h)
	cluster = Cluster.new()
	cluster.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.add_child(cluster)
	var s := Game.build.spec()
	cluster.red = s.redline + Game.build.tune.rev
	cluster.top = ceilf(cluster.red * 1.1 / 1000.0) * 1000.0
	var t := "Z/S gaz et frein   Q/D direction   Espace frein à main   Maj/Ctrl rapports   C caméra   T ralenti   R redresser   F12 photo"
	if d.mode == "zone" and not soft: t = "1, 2, 3 : crash-test à 50, 80 et 120 km/h   " + t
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
	return Vector2(Keys.gas(), Keys.brake())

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
	s.surface = grip() if absf(s.pos.x - 90.0) < 210.0 and absf(s.pos.y) < 150.0 else 0.5
	s.advance(dt)
	d.lbl_time.text = ""
	d.lbl_info.text = "Choc le plus fort : %d km/h" % (worst * 3.6) if worst > 2.0 else ""

func steer(dt: float) -> void:
	var s: CarSim = d.sim
	var t := Keys.steer()
	if Keys.analog(): d.steer = lerpf(d.steer, t, clampf(dt * 12.0, 0.0, 1.0))
	else:
		var rate := (2.9 if absf(t) > absf(d.steer) and t * d.steer >= 0.0 else 6.5) / (1.0 + s.vx * 0.022)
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
	if soft: _soft_hits(); return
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
	if dv < 0.8: return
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
	var w := Scenery.to3(p, 0.5)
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
	_slow(false)
	if dmg: dmg.finish()
	# les dégâts d'une voiture du parc sont réels
	var o := Game.car_of((d.get_meta("args", {}) as Dictionary).get("own", ""))
	if not o.is_empty():
		o.body = clampf(o.body - Crash.total(d.sim) * 0.9, 0.08, 1.0)
		for f in d.sim.eng.faults:
			if not o.faults.any(func(x): return x.id == f.id): o.faults.append(f.duplicate()); o.known.append(f.id)
		Game.save()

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
	if e is InputEventMouseMotion and e.button_mask != 0:
		if Game.data.camera == 5: free[0] -= e.relative.x * 0.005; free[1] = clampf(free[1] + e.relative.y * 0.004, 0.02, 1.4)
		else: look = (look - e.relative * 0.004).clamp(Vector2(-2.6, -0.6), Vector2(2.6, 0.6))
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: free[2] = maxf(free[2] * 0.9, 2.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: free[2] = minf(free[2] * 1.1, 25.0)
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_RIGHT_SHOULDER: _shift(1)
			JOY_BUTTON_LEFT_SHOULDER: _shift(-1)
			JOY_BUTTON_Y: _next_cam()
			JOY_BUTTON_X: d._rescue_any()
			JOY_BUTTON_B: _slow(not slow)
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_C: _next_cam()
		KEY_T: _slow(not slow)
		KEY_R: d._rescue_any()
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
	UI.toast(d, "Caméra : " + CAMS[Game.data.camera], UI.TXT, 1.0)

func _physics_process(_dt: float) -> void:
	if body: body.global_transform = (d.car as Node3D).global_transform

func show(dt: float) -> void:
	var s: CarSim = d.sim
	if dmg: dmg.update()
	var h: float = s.y if soft else 0.0
	shake = lerpf(shake, 0.0, clampf(dt * 5.0, 0.0, 1.0))
	if Input.get_mouse_button_mask() == 0 and s.vx > 3.0: look = look.lerp(Vector2.ZERO, clampf(dt * 2.0, 0.0, 1.0))
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.2: look = look.lerp(Vector2(-rs.x * 2.4, -rs.y * 0.5), clampf(dt * 8.0, 0.0, 1.0))
	var cam: Camera3D = d.cam
	var car: CarView = d.car
	var v := clampf(s.vx / 60.0, 0.0, 1.0)
	var jit := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * (shake + v * v * 0.006)
	cam.near = 0.05
	var bt := car.global_transform * car.body.transform
	var sz: Vector3 = Game.build.car().size
	match int(Game.data.camera):
		0:
			var f := Vector2.from_angle(d.cam_yaw + look.x)
			var at := Scenery.to3(s.pos - f * (5.3 + v * 0.9), 1.65 + look.y * 2.0 + maxf(h, 0.0))
			cam.look_at_from_position(at + jit, Scenery.to3(s.pos + f * 2.6, 0.80 + h))
			cam.fov = 56.0 + v * 20.0
		1: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + look.x) * Basis(Vector3.RIGHT, -0.06 + look.y), Vector3(-half.x * 0.42, sz.z * 0.80, 0)), jit, 68.0 + v * 12.0)
		2: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + look.x) * Basis(Vector3.RIGHT, -0.05 + look.y), Vector3(half.x * 0.09, sz.z * 0.83, half.y * 0.42)), jit * 0.6, 70.0)
		3: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + 0.30 + look.x) * Basis(Vector3.RIGHT, -0.10 + look.y), Vector3(half.x * 0.05, 0.55, half.y + 0.55)), jit, 62.0)
		4:
			var me := Scenery.to3(s.pos, 0.6 + h)
			if tv == Vector3.ZERO or tv.distance_to(me) > 75.0:
				var f := Vector2.from_angle(s.yaw)
				tv = Scenery.to3(s.pos + f * 45.0 + f.orthogonal() * (9.5 if randf() < 0.5 else -9.5), randf_range(1.0, 4.5))
			cam.look_at_from_position(tv, me)
			cam.fov = clampf(rad_to_deg(2.0 * atan(4.2 / maxf(tv.distance_to(me), 4.0))), 7.0, 65.0)
		_:
			var me := Scenery.to3(s.pos, 0.7 + h)
			var dir := Vector3(sin(free[0]) * cos(free[1]), sin(free[1]), cos(free[0]) * cos(free[1]))
			var at: Vector3 = me + dir * free[2]
			# un obstacle entre la voiture et l'œil : la caméra passe devant
			var q := PhysicsRayQueryParameters3D.create(me, at)
			if body: q.exclude = [body.get_rid()]
			var hit := (d.world as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
			if hit and hit.collider is StaticBody3D: at = me + dir * maxf(me.distance_to(hit.position) - 0.25, 1.2)
			cam.look_at_from_position(at + jit, me)
			cam.fov = 45.0
	if rain: rain.position = cam.position + Vector3(0, 6.5, 0) + Scenery.to3(Vector2.from_angle(s.yaw) * s.vx * 0.35)
	snd_wind.volume_db = linear_to_db(maxf(v * v * 0.5, 0.0001))
	_skids()
	_drip(dt)
	d.audio.cabin = move_toward(d.audio.cabin, 1.0 if int(Game.data.camera) == 2 else 0.0, dt * 5.0)

func _mount(cam: Camera3D, t: Transform3D, jit: Vector3, fov: float) -> void:
	cam.global_transform = Transform3D(t.basis.orthonormalized(), t.origin + jit * 0.5)
	cam.fov = fov

# --- structure souple

func _box(t: Transform3D, h: Vector3, mu := 0.35) -> int: return wd.boite(t, h, mu)

func _soft_world() -> void:
	wd = SoftCar.new_world()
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
		_box(Transform3D(Basis(Vector3.UP, (b - a).angle()), Scenery.to3(mid + out * 0.22, 0.41)), Vector3(a.distance_to(b) * 0.5 + 0.05, 0.42, 0.24), 0.22)
	if sc.press:
		_press = _box(Transform3D(Basis(), sc.press.position + Vector3(0, 0.5, 0)), Vector3(2.9, 0.5, 1.5), 0.6)
	me = SoftCar.new(Game.build)
	me.attach(wd, SoftView.vertices(d.car), SoftView.hubs(d.car))
	view = SoftView.new(d.car, wd, me.id)
	me.panels = view.panels
	if d.mode == "zone":
		for p in [["break", Vector2(96, 34), 1.35], ["cita", Vector2(99, 34.2), 1.42], ["berline", Vector2(102.2, 34), 1.30], ["compacte", Vector2(46, -84), 1.57], ["electrique", Vector2(42.6, -84), 1.57], ["berline", Vector2(170, 70), PI]]: _prop(p[0], p[1], p[2])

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
	me = s
	return s

func _soft_restart() -> void:
	if card: card.queue_free(); card = null
	me.repair()
	view.mend()
	for o in props: _home(o)
	_film = false
	_slow(false)
	_press_on = false
	_press_y = 3.6
	put(me.pos, me.yaw)

## Pose la voiture sur ses roues, à l'arrêt ou lancée.
func put(p: Vector2, yaw: float, v := 0.0, y := 0.0, b := Basis()) -> void:
	me.yaw = yaw
	var f := Vector2.from_angle(yaw) * v
	me.place(Transform3D(Basis(Vector3.UP, yaw) * b, Scenery.to3(p, y)), Vector3(-f.x, 0, f.y))
	d.cam_yaw = yaw

func show_soft() -> void:
	view.update()
	# capot ouvert : le moteur tourne, coule ou reste figé comme au banc
	var e: EngineView = d.car.engine
	if e and e.visible:
		var n: float = d.sim.eng.rpm
		_eth = fmod(_eth + (n if n < 300.0 else 300.0 + (n - 300.0) * 0.07) * 6.0 * get_process_delta_time(), 720.0)
		e.animate(_eth, d.sim.eng, get_process_delta_time())
	for o in props:
		if not wd.etat(o.id).dort or o.get("fresh", true): o.view.update(); o.fresh = false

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
	for o in props: wd.chocs(o.id)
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
		var q: Dictionary = wd.etat(o.id)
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
		if soft and not wd.roue_etat(me.id, i).contact: _skp[i] = Vector2.INF; continue
		if not (ff if front else rr) or s.surface < 0.6 or absf(s.vx) < 0.8: _skp[i] = Vector2.INF; continue
		if old == Vector2.INF: _skp[i] = p; continue
		var g := p - old
		if g.length() < 0.28: continue
		_skp[i] = p
		if g.length() > 6.0: continue
		var b := Basis(Vector3.UP, g.angle()).scaled_local(Vector3(g.length() * 1.03, 1, 0.17))
		skid.set_instance_transform(_sk, Transform3D(b, Scenery.to3((p + old) * 0.5, 0.006 + (_sk % 7) * 0.0004)))
		skid.set_instance_color(_sk, Color(1, 1, 1, 0.62 if not sc.wet() else 0.18))
		_sk = (_sk + 1) % skid.instance_count
