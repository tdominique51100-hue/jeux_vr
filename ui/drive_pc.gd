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

func _init(s: Control) -> void: d = s

func build() -> void:
	var when: String = Game.data.when if WHEN.has(Game.data.when) else "jour"
	Gfx.outdoor(d.world, when)
	sc = Scenery.new(d.world, when)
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
	dmg = Damage.new(d.car)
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
	if d.mode == "zone": t = "1, 2, 3 : crash-test à 50, 80 et 120 km/h   " + t
	Pc.hint(d, t).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.lbl_info.offset_top += 74; d.lbl_info.offset_bottom += 74
	for q in d.pads.values(): q.hide()

func restart() -> void:
	if cluster: cluster.sim = d.sim
	worst = 0.0
	_auto = 0.0
	d.sim.surface = grip()

func grip() -> float: return 0.70 if sc.wet() else 1.0

## Remplace les pédales tactiles.
func controls() -> Vector2:
	if d.veil: return Vector2(0, 0.4)
	return Vector2(Keys.gas(), Keys.brake())

func drive_zone(dt: float, gas: float, brk: float) -> void:
	var s: CarSim = d.sim
	steer(dt)
	s.throttle = gas; s.brake = brk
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
	dmg.update()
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
			var at := Scenery.to3(s.pos - f * (5.3 + v * 0.9), 1.65 + look.y * 2.0)
			cam.look_at_from_position(at + jit, Scenery.to3(s.pos + f * 2.6, 0.80))
			cam.fov = 56.0 + v * 20.0
		1: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + look.x) * Basis(Vector3.RIGHT, -0.06 + look.y), Vector3(-half.x * 0.42, sz.z * 0.80, 0)), jit, 68.0 + v * 12.0)
		2: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + look.x) * Basis(Vector3.RIGHT, -0.05 + look.y), Vector3(half.x * 0.09, sz.z * 0.83, half.y * 0.42)), jit * 0.6, 70.0)
		3: _mount(cam, bt * Transform3D(Basis(Vector3.UP, PI / 2 + 0.30 + look.x) * Basis(Vector3.RIGHT, -0.10 + look.y), Vector3(half.x * 0.05, 0.55, half.y + 0.55)), jit, 62.0)
		4:
			var me := Scenery.to3(s.pos, 0.6)
			if tv == Vector3.ZERO or tv.distance_to(me) > 75.0:
				var f := Vector2.from_angle(s.yaw)
				tv = Scenery.to3(s.pos + f * 45.0 + f.orthogonal() * (9.5 if randf() < 0.5 else -9.5), randf_range(1.0, 4.5))
			cam.look_at_from_position(tv, me)
			cam.fov = clampf(rad_to_deg(2.0 * atan(4.2 / maxf(tv.distance_to(me), 4.0))), 7.0, 65.0)
		_:
			var me := Scenery.to3(s.pos, 0.7)
			var dir := Vector3(sin(free[0]) * cos(free[1]), sin(free[1]), cos(free[0]) * cos(free[1]))
			var at: Vector3 = me + dir * free[2]
			# un obstacle entre la voiture et l'œil : la caméra passe devant
			var q := PhysicsRayQueryParameters3D.create(me, at)
			if body: q.exclude = [body.get_rid()]
			var h := (d.world as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
			if h and h.collider is StaticBody3D: at = me + dir * maxf(me.distance_to(h.position) - 0.25, 1.2)
			cam.look_at_from_position(at + jit, me)
			cam.fov = 45.0
	if rain: rain.position = cam.position + Vector3(0, 6.5, 0) + Scenery.to3(Vector2.from_angle(s.yaw) * s.vx * 0.35)
	snd_wind.volume_db = linear_to_db(maxf(v * v * 0.5, 0.0001))
	_skids()

func _mount(cam: Camera3D, t: Transform3D, jit: Vector3, fov: float) -> void:
	cam.global_transform = Transform3D(t.basis.orthonormalized(), t.origin + jit * 0.5)
	cam.fov = fov

## Dépose de gomme sous chaque roue qui glisse.
func _skids() -> void:
	var s: CarSim = d.sim
	var ff := absf(s.slip_f) > 0.17 or absf(s.vy + s.a * s.yaw_rate) > 3.2
	var rr := absf(s.slip_r) > 0.17 or absf(s.vy - s.b * s.yaw_rate) > 2.4 or s.hand and s.vx > 1.5
	for i in 4:
		var front := i < 2
		var p: Vector2 = s.pos + Vector2(s.a if front else -s.b, half.y * (0.84 if i % 2 == 0 else -0.84)).rotated(s.yaw)
		var old: Vector2 = _skp[i]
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
