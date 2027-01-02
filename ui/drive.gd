extends Control
## Essai sur piste d'accélération ou circuit.
var mode := "drag"
var sim: CarSim
var car: CarView
var world: Node3D
var cam: Camera3D
var audio: EngineAudio
var track: Track
var pads := {}
var rpm: Gauge
var lbl_speed: Label
var lbl_gear: Label
var lbl_time: Label
var lbl_info: Label
var lights: Array = []
var steer := 0.0
var phase := "stage"       ## stage, count, run, done
var clock := 0.0
var res := {}
var react := 0.0
var smoke: CPUParticles3D
var squeal: AudioStreamPlayer
var cam_yaw := 0.0
var fell := ""
var map_view: Control
var veil: Control
var town: Town               ## Reims
var shake := 0.0
var foot: Pied                ## le joueur descendu de voiture, à Reims
var pc: DrivePc              ## habillage et commandes de l'édition PC, nul sur téléphone

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	mode = (get_meta("args", {}) as Dictionary).get("mode", "drag")
	world = Node3D.new()
	add_child(world)
	if Gfx.on:
		pc = DrivePc.new(self)
		add_child(pc)
	else: Kit.studio(world, false)
	if mode == "track": track = Track.new()
	if pc: pc.build()
	if mode == "ville":
		town = Town.new(self)
		add_child(town)
		town.build()
	elif pc: pass
	elif mode == "track": _build_track()
	else: _build_strip()
	car = CarView.new()
	world.add_child(car)
	car.setup(Game.build)
	if pc: pc.ready_car()
	if town: town.ready_car()
	_own_look()
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 1200 if not pc else 2500
	if town: cam.far = 2600 if not pc else 5000
	world.add_child(cam)
	cam.make_current()
	audio = EngineAudio.new()
	add_child(audio)
	audio.setup(Game.build.spec())
	_make_fx()
	_hud()
	if pc:
		pc.fx(); pc.hud()
		if town:
			foot = Pied.new(self)
			add_child(foot)
		rpm.hide(); lbl_speed.get_parent().get_parent().hide()
	restart()

static func to3(p: Vector2, y := 0.0) -> Vector3: return Vector3(-p.x, y, p.y)

## Voiture du parc : elle roule avec son usure et ses pannes.
func _own_look() -> void:
	var o := Game.car_of((get_meta("args", {}) as Dictionary).get("own", ""))
	if not o.is_empty(): car.wear(o.body, o.clean, hash(o.uid))

func rebuild_car() -> void:
	pc.dmg.finish()
	car.queue_free()
	car = CarView.new()
	world.add_child(car)
	car.setup(Game.build)
	if pc.body: pc.body.queue_free(); pc.body = null
	pc.ready_car(); _own_look()
	if town: town.ready_car()

func _rescue_any() -> void:
	if town: town.rescue()
	elif mode == "track": _rescue()
	elif mode == "zone":
		for k in ["vx", "vy", "yaw_rate", "wf", "wr"]: sim.set(k, 0.0)
		if pc.soft: pc.put(sim.pos, sim.yaw)
		sim.gear = 1
	else: restart()

func _tree_lights() -> void: _tree()

## Règle la voiture neuve d'après les préférences du joueur.
func tune_sim() -> void:
	sim.ready_to_go()
	sim.traction = Game.data.tc
	sim.stability = Game.data.tc
	if Game.data.tc: sim.abs_on = true
	sim.auto_shift = Game.data.auto
	sim.event.connect(func(t): fell = t; UI.toast(self, t, UI.BAD, 5.0))
	var o := Game.car_of((get_meta("args", {}) as Dictionary).get("own", ""))
	if not o.is_empty():
		for f in o.faults: if f.id != "distribution_rompue": sim.eng.add_fault(f.id, int(f.cyl), f.sev)

func restart() -> void:
	if foot: foot.back_in()
	if pc and not pc.soft and car and sim and Crash.total(sim) > 0.0: rebuild_car()
	if veil: veil.queue_free(); veil = null
	sim = pc.new_sim() if pc and pc.soft else CarSim.new(Game.build)
	tune_sim()
	fell = ""
	res = {"t100": -1.0, "t400": -1.0, "v400": 0.0, "vmax": 0.0}
	clock = 0.0
	react = 0.0
	steer = 0.0
	if mode == "drag":
		phase = "stage"
		sim.launch_hold = true
		lbl_info.text = "Maintiens les gaz pour lancer le compte à rebours."
	elif mode in ["zone", "ville"]: phase = "run"
	else:
		phase = "run"
		track.idx = track.pts.size() - 6
		track.lap_t = 0.0
		sim.pos = track.pts[track.idx]
		sim.yaw = track.dirs[track.idx].angle()
		track.idx = 0
		sim.pos = track.pts[0]
		sim.yaw = track.dirs[0].angle()
	if pc:
		if mode == "zone": sim.pos = Vector2(-60, -10); sim.yaw = 0.0
		pc.restart()
	if town: town.restart()
	cam_yaw = sim.yaw
	_lamps(0)

## Répare la voiture là où elle se trouve. Une voiture du parc se paie : le devis s'affiche d'abord. Les autres sont remises à neuf sans frais.
func repair() -> void:
	if veil or foot and (foot.on or foot.menu): return
	var o := Game.car_of((get_meta("args", {}) as Dictionary).get("own", ""))
	if o.is_empty():
		if Crash.total(sim) < 0.005 and sim.eng.faults.is_empty() and not sim.dead and not sim.wheel_off and sim.eng.can_run() == "" and (not pc or not pc.soft or not sim.lost.has(true)):
			UI.toast(self, "Rien à réparer.", UI.DIM, 1.6)
			if pc and pc.soft: _mend()      # les petites bosses partent quand même
			return
		_mend()
		UI.toast(self, "Voiture réparée.", UI.OK, 1.8)
		return
	var q := Market.bill(o, Crash.total(sim), sim.eng.faults)
	if q.total <= 0: _mend(); UI.toast(self, "Rien à réparer.", UI.DIM, 1.6); return
	_bill = Market.bill_dialog(self, o, q, func(): _mend(); UI.toast(self, "Voiture réparée.", UI.OK, 1.8))

var _bill: Control

func _mend() -> void:
	var p := sim.pos
	var yaw := sim.yaw
	var lvl: float = town.alt() + 0.3 if town else 0.0
	if mode == "drag": restart(); return
	if not (pc and pc.soft) and (pc and Crash.total(sim) > 0.0): rebuild_car()
	elif Game.car_of((get_meta("args", {}) as Dictionary).get("own", "")).size() > 0: _own_look()
	sim = pc.new_sim() if pc and pc.soft else CarSim.new(Game.build)
	tune_sim()
	fell = ""
	lbl_info.text = ""
	sim.pos = p; sim.yaw = yaw
	if pc: pc.mend()
	if town: town._put(p, yaw, lvl)
	elif pc and pc.soft: pc.put(p, yaw)
	sim.gear = 1
	cam_yaw = yaw

# --- décor

static func ground_mat(tex: String, scale: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/%s_col.jpg" % tex)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://assets/tex/%s_nor.jpg" % tex)
	m.roughness_texture = load("res://assets/tex/%s_rough.jpg" % tex)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _grass() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(3000, 3000)
	Kit.add(world, p, ground_mat("grass_ground", 0.13, Color(0.52, 0.64, 0.40)), Vector3(-200, -0.03, 100))

## Ruban plat le long du tracé, entre deux écarts latéraux.
func _ribbon(o0: float, o1: float, y: float, m: Material, pick := Callable()) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := track.pts.size()
	for i in n:
		if pick.is_valid() and not pick.call(i): continue
		var j := (i + 1) % n
		var a := track.pts[i]
		var b := track.pts[j]
		var na := track.dirs[i].orthogonal() * -1.0
		var nb := track.dirs[j].orthogonal() * -1.0
		var q := [to3(a + na * o0, y), to3(b + nb * o0, y), to3(b + nb * o1, y), to3(a + na * o1, y)]
		for k in ([0, 2, 1, 0, 3, 2] if o1 > o0 else [0, 1, 2, 0, 2, 3]): st.add_vertex(q[k])
	var mm: StandardMaterial3D = m
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mm
	world.add_child(mi)

func _trees(places: PackedVector3Array) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/arbre.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.roughness = 1.0
	m.albedo_color = Color(0.50, 0.55, 0.42) if pc == null else Color(0.33, 0.47, 0.20)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var d := Vector3(cos(k * PI / 3), 0, sin(k * PI / 3)) * 0.5
		var quad := []
		for v in [[-d, 0, 1], [d, 1, 1], [d + Vector3.UP, 1, 0], [-d, 0, 1], [d + Vector3.UP, 1, 0], [-d + Vector3.UP, 0, 0]]:
			quad.append(v)
		# les deux faces sont dessinées : une face arrière automatique aurait sa normale retournée, donc noire
		for i in [0, 1, 2, 3, 4, 5, 2, 1, 0, 5, 4, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(quad[i][1], quad[i][2]))
			st.add_vertex(quad[i][0])
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = places.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in places.size():
		var s := rng.randf_range(7.0, 12.5)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), places[i] - Vector3(0, s * 0.02, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

func _rail_mat() -> StandardMaterial3D:
	var m := Kit.paint(Color(0.62, 0.64, 0.66), 0.8, 0.45)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _build_track() -> void:
	_grass()
	var asphalt := ground_mat("asphalt_track", 0.16, Color(0.72, 0.72, 0.74))
	_ribbon(-Track.HALF - 1.2, Track.HALF + 1.2, 0.0, asphalt)
	var white := Kit.paint(Color(0.9, 0.9, 0.88), 0.0, 0.7)
	_ribbon(-Track.HALF + 0.05, -Track.HALF + 0.25, 0.012, white)
	_ribbon(Track.HALF - 0.25, Track.HALF - 0.05, 0.012, white)
	var red := Kit.paint(Color(0.72, 0.05, 0.04), 0.0, 0.6)
	for sg: float in [-1.0, 1.0]:
		for col in 2:
			var f := func(i): return absf(track.curvature(i)) > 0.009 and i % 2 == col
			_ribbon(sg * Track.HALF, sg * (Track.HALF + 1.1), 0.03, red if col == 0 else white.duplicate(), f)
	# glissières et arbres, tenus à distance de toute portion de piste
	var clear_of := func(p: Vector2, d: float) -> bool:
		for q in track.pts: if q.distance_squared_to(p) < d * d: return false
		return true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trees := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := track.pts.size()
	for i in n:
		for sg: float in [-1.0, 1.0]:
			var nn := track.dirs[i].orthogonal() * -sg
			var p := track.pts[i] + nn * 16.0
			var j := (i + 1) % n
			var p2 := track.pts[j] + track.dirs[j].orthogonal() * -sg * 16.0
			if clear_of.call(p, 15.0) and clear_of.call(p2, 15.0):
				var o := to3(nn).normalized() * -1.0
				for y: float in [0.45, 0.80]:
					var q := [to3(p, y), to3(p2, y), to3(p2, y + 0.26), to3(p, y + 0.26)]
					for k in [0, 1, 2, 0, 2, 3]:
						st.set_normal(o)
						st.add_vertex(q[k])
			if rng.randf() < 0.75:
				var t := track.pts[i] + nn * rng.randf_range(24.0, 90.0) + track.dirs[i] * rng.randf_range(-3.0, 3.0)
				if clear_of.call(t, 21.0): trees.append(to3(t))
	Kit.add(world, st.commit(), _rail_mat())
	_trees(trees)
	# portique de départ
	var s := track.pts[2]
	var g := Node3D.new()
	g.position = to3(s)
	g.rotation.y = track.dirs[2].angle()
	world.add_child(g)
	for z: float in [-8.5, 8.5]: Kit.add(g, Kit.box(Vector3(0.35, 6.0, 0.35), 0.03), Kit.mat("acier"), Vector3(0, 3.0, z))
	Kit.add(g, Kit.box(Vector3(0.5, 1.1, 17.6), 0.04), Kit.paint(Color(0.08, 0.09, 0.11), 0.2, 0.5), Vector3(0, 5.7, 0))
	var lt := Label3D.new()
	lt.text = "DÉPART"
	lt.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	lt.font_size = 160
	lt.pixel_size = 0.006
	lt.position = Vector3(0.27, 5.7, 0)
	lt.rotation.y = PI / 2
	g.add_child(lt)
	for k in 12:
		for r in 2: Kit.add(world, Kit.box(Vector3(0.5, 0.004, 1.0), 0.0005), white if (k + r) % 2 == 0 else Kit.mat("plastique"), to3(track.pts[2] + track.dirs[2] * (r * 0.5) + track.dirs[2].orthogonal() * (k - 5.5), 0.016)).rotation.y = track.dirs[2].angle()

func _build_strip() -> void:
	_grass()
	var p := PlaneMesh.new()
	p.size = Vector2(1400, 18)
	Kit.add(world, p, ground_mat("asphalt_track", 0.16, Color(0.62, 0.62, 0.64)), Vector3(-560, 0, 0))
	var white := Kit.paint(Color(0.9, 0.9, 0.88), 0.0, 0.7)
	for z: float in [-8.4, 3.6 + 2.0, -5.6 + 0.0]:
		Kit.add(world, Kit.box(Vector3(1400, 0.004, 0.16), 0.0005), white, Vector3(-560, 0.012, z))
	for d in [0, 100, 200, 300, 400]:
		Kit.add(world, Kit.box(Vector3(0.3, 0.004, 11.0), 0.0005), white, Vector3(-d - 1.9, 0.013, 0))
		if d == 0: continue
		for z: float in [-9.6, 9.6]:
			Kit.add(world, Kit.box(Vector3(0.12, 2.2, 0.12), 0.01), Kit.mat("acier"), Vector3(-d - 1.9, 1.1, z))
			Kit.add(world, Kit.box(Vector3(0.08, 0.9, 1.7), 0.01), Kit.paint(Color(0.06, 0.10, 0.2) if d < 400 else Color(0.65, 0.05, 0.04), 0.1, 0.5), Vector3(-d - 1.9, 2.4, z))
			var l := Label3D.new()
			l.text = "%d m" % d
			l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
			l.font_size = 120
			l.pixel_size = 0.0055
			l.position = Vector3(-d - 1.9 + 0.06, 2.4, z)
			l.rotation.y = PI / 2
			world.add_child(l)
	var wall := ground_mat("hangar_concrete_floor", 0.3, Color(0.9, 0.9, 0.9))
	for z: float in [-10.6, 10.6]: Kit.add(world, Kit.box(Vector3(1400, 0.95, 0.35), 0.03), wall, Vector3(-560, 0.47, z))
	_tree()
	var tr := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 260: tr.append(Vector3(40.0 - i * 4.2, 0, (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(20.0, 75.0)))
	_trees(tr)

## Arbre de Noël : trois feux orange, un vert.
func _tree() -> void:
	var pole := Vector3(-7.0, 0, -4.0)
	Kit.add(world, Kit.box(Vector3(0.12, 2.6, 0.12), 0.01), Kit.mat("acier"), pole + Vector3(0, 1.3, 0))
	Kit.add(world, Kit.box(Vector3(0.18, 1.5, 0.5), 0.03), Kit.mat("plastique"), pole + Vector3(0, 2.0, 0))
	for i in 4:
		var c: Color = [Color(1, 0.65, 0.1), Color(1, 0.65, 0.1), Color(1, 0.65, 0.1), Color(0.1, 1.0, 0.3)][i]
		var m := Kit.glow(c, 0.05)
		m.albedo_color = c.darkened(0.75)
		Kit.add(world, Kit.sphere(0.13), m, pole + Vector3(0.10, 2.55 - i * 0.34, 0))
		lights.append(m)

func _lamps(n: int) -> void:
	for i in lights.size(): lights[i].emission_energy_multiplier = 5.0 if (i < n and n < 4) or (n == 4 and i == 3) else 0.05

## Volute de fumée : bruit fractal fondu vers les bords.
static func _puff() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 4
	n.frequency = 0.022
	n.fractal_octaves = 4
	var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var r := Vector2(x - 63.5, y - 63.5).length() / 63.5
			var k := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := smoothstep(1.0, 0.15, r + (0.5 - k) * 0.9) * smoothstep(1.0, 0.75, r)
			im.set_pixel(x, y, Color(1, 1, 1, a * 0.5).lerp(Color(0.8, 0.8, 0.8, a * 0.5), k))
	return ImageTexture.create_from_image(im)

func _make_fx() -> void:
	smoke = CPUParticles3D.new()
	smoke.amount = 40
	smoke.lifetime = 1.3
	smoke.emitting = false
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.2, 0.05, 0.75)
	smoke.direction = Vector3(0.6, 0.7, 0)
	smoke.spread = 35
	smoke.initial_velocity_min = 0.6; smoke.initial_velocity_max = 1.8
	smoke.gravity = Vector3(0, 0.7, 0)
	smoke.scale_amount_min = 0.8; smoke.scale_amount_max = 1.8
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if pc:
		# fondu au contact du sol, et fumée éclairée par la scène : elle reste sombre la nuit
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.45
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		smoke.amount = 110
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.4)); g.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = g
	m.albedo_texture = gt if not pc else _puff()
	q.material = m
	smoke.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.86, 0.88, 0.7)); ramp.set_color(1, Color(0.9, 0.9, 0.92, 0))
	smoke.color_ramp = ramp
	world.add_child(smoke)
	# crissement : bruit filtré autour de quelques fréquences de gomme
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var y1 := [0.0, 0.0, 0.0]
	var y2 := [0.0, 0.0, 0.0]
	var fr := [820.0, 1130.0, 1720.0]
	for i in n + 4000:
		var x := rng.randf_range(-1.0, 1.0) * 0.02
		var o := 0.0
		for k in 3:
			var r := 0.995
			var y: float = x + 2.0 * r * cos(TAU * fr[k] / 22050.0) * y1[k] - r * r * y2[k]
			y2[k] = y1[k]; y1[k] = y
			o += y * [0.5, 0.35, 0.15][k]
		if i >= 4000: data.encode_s16((i - 4000) * 2, int(clampf(o * 1.5, -0.9, 0.9) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	squeal = AudioStreamPlayer.new()
	squeal.stream = w
	add_child(squeal)

# --- commandes et affichage

func _hud() -> void:
	var top := UI.hbox(8)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(UI.place(top, [0, 0, 0, 0], [UI.MARGIN, 12, UI.MARGIN + 420, 60]))
	top.add_child(UI.button("Retour", back, false, 46))
	top.add_child(UI.button("Recommencer", restart, false, 46))
	top.add_child(UI.button("Réparer", repair, false, 46))
	if mode == "track": top.add_child(UI.button("Remettre en piste", _rescue, false, 46))
	if town:
		top.add_child(UI.button("Remettre sur la route", town.rescue, false, 46))
		top.add_child(UI.button("Plan", town.open_map, false, 46))
		town.hud()
	lbl_time = UI.title("", 40)
	lbl_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_info = UI.label("", 22, UI.TXT)
	lbl_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for l in [lbl_time, lbl_info]:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("outline_size", 6)
	add_child(UI.place(lbl_time, [0.5, 0, 0.5, 0], [-220, 8, 220, 56]))
	add_child(UI.place(lbl_info, [0.5, 0, 0.5, 0], [-330, 56, 330, 86]))
	rpm = Gauge.new(0, 8000, 7000, "tr/min", 1000.0, 8)
	var s := Game.build.spec()
	rpm.hi = ceilf((s.redline + maxf(Game.build.tune.rev, 0)) * 1.12 / 1000.0) * 1000.0
	rpm.red = s.redline + Game.build.tune.rev
	rpm.steps = int(rpm.hi / 1000.0)
	add_child(UI.place(rpm, [0.5, 1, 0.5, 1], [-96, -202, 96, -10]))
	var bx := PanelContainer.new()
	bx.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(UI.place(bx, [0.5, 1, 0.5, 1], [106, -106, 216, -10]))
	var vb := UI.vbox(-6)
	bx.add_child(vb)
	lbl_speed = UI.title("0", 38)
	lbl_gear = UI.label("1", 21, UI.ACC)
	for l in [lbl_speed, lbl_gear]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(l)
	var add_pad := func(id: String, p: TouchPad, a: Array, o: Array):
		pads[id] = p
		add_child(UI.place(p, a, o))
	add_pad.call("gas", TouchPad.new("slide", "Gaz", KEY_UP), [1, 1, 1, 1], [-UI.MARGIN - 116, -262, -UI.MARGIN, -14])
	add_pad.call("brake", TouchPad.new("slide", "Frein", KEY_DOWN, UI.BAD), [1, 1, 1, 1], [-UI.MARGIN - 242, -200, -UI.MARGIN - 126, -14])
	if mode in ["track", "ville"]:
		if not Game.data.tilt:
			add_pad.call("left", TouchPad.new("hold", "Gauche", KEY_LEFT), [0, 1, 0, 1], [UI.MARGIN, -154, UI.MARGIN + 132, -14])
			add_pad.call("right", TouchPad.new("hold", "Droite", KEY_RIGHT), [0, 1, 0, 1], [UI.MARGIN + 142, -154, UI.MARGIN + 274, -14])
		if mode == "track":
			map_view = Control.new()
			map_view.mouse_filter = MOUSE_FILTER_IGNORE
			map_view.draw.connect(_draw_map)
			add_child(UI.place(map_view, [1, 0, 1, 0], [-UI.MARGIN - 190, 14, -UI.MARGIN, 134]))
	if not Game.data.auto and not s.is_ev():
		var x0 := UI.MARGIN if mode == "drag" else UI.MARGIN
		var y0 := -14 if mode == "drag" else -164
		var dn := TouchPad.new("hold", "Rapport -", KEY_A)
		var up := TouchPad.new("hold", "Rapport +", KEY_E)
		dn.pressed_changed.connect(func(on): if on: sim.shift(maxi(sim.gear - 1, 1)))
		up.pressed_changed.connect(func(on): if on: sim.shift(sim.gear + 1))
		add_pad.call("down", dn, [0, 1, 0, 1], [x0, y0 - 84, x0 + 132, y0])
		add_pad.call("up", up, [0, 1, 0, 1], [x0 + 142, y0 - 84, x0 + 274, y0])

func _draw_map() -> void:
	var r := Rect2(track.pts[0], Vector2.ZERO)
	for p in track.pts: r = r.expand(p)
	var k := minf(map_view.size.x / r.size.x, map_view.size.y / r.size.y) * 0.92
	var f := func(p: Vector2) -> Vector2: return Vector2((p.x - r.position.x) * k, map_view.size.y - (p.y - r.position.y) * k - 6.0)
	var pl := PackedVector2Array()
	for p in track.pts: pl.append(f.call(p))
	pl.append(pl[0])
	map_view.draw_polyline(pl, Color(0, 0, 0, 0.55), 9.0, true)
	map_view.draw_polyline(pl, Color(1, 1, 1, 0.9), 3.5, true)
	map_view.draw_circle(f.call(sim.pos), 6.0, UI.ACC)

func _rescue() -> void:
	sim.pos = track.pts[track.idx]
	sim.yaw = track.dirs[track.idx].angle()
	cam_yaw = sim.yaw
	for k in ["vx", "vy", "yaw_rate", "wf", "wr"]: sim.set(k, 0.0)
	if pc and pc.soft: pc.put(sim.pos, sim.yaw)
	sim.gear = 1
	if not sim.eng.running and sim.eng.can_run() == "":
		sim.eng.rpm = sim.eng.spec.idle
		sim.eng.running = true

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	if foot and foot.on: foot.walk(dt); pc.collide(dt); _show(dt); return
	var gas: float = pads.gas.value
	var brk: float = pads.brake.value
	if pc:
		var g := pc.controls()
		gas = g.x; brk = g.y
	if mode == "drag": _drag(dt, gas, brk)
	elif mode == "zone": pc.drive_zone(dt, gas, brk)
	elif town:
		_helm(dt, gas, brk)
		town.drive(dt)
		if pc == null: town.collide(dt)
	else: _lap(dt, gas, brk)
	if pc: pc.collide(dt)
	_show(dt)

func _drag(dt: float, gas: float, brk: float) -> void:
	match phase:
		"stage":
			sim.throttle = gas
			lbl_time.text = "Prêt ?"
			if gas > 0.3:
				phase = "count"
				clock = 0.0
				lbl_info.text = "Dose les gaz pour le meilleur départ."
			sim.advance(dt)
		"count":
			sim.throttle = gas * 0.8
			clock += dt
			var n := clampi(int((clock - 0.6) / 0.5) + 1, 0, 4) if clock > 0.6 else 0
			_lamps(n)
			lbl_time.text = ["Prêt", "3", "2", "1", "Go !"][n]
			sim.advance(dt)
			if n == 4:
				phase = "run"
				clock = 0.0
				sim.launch_hold = false
				lbl_info.text = ""
		"run":
			sim.throttle = gas
			sim.brake = brk
			# chronométrage au pas de simulation
			var left := dt
			while left > 0.0:
				var d := minf(left, 0.005)
				left -= d
				sim.advance(d)
				clock += d
				res.vmax = maxf(res.vmax, sim.kmh())
				if res.t100 < 0.0 and sim.kmh() >= 100.0: res.t100 = clock
				if sim.dist >= 400.0:
					res.t400 = clock; res.v400 = sim.kmh()
					phase = "done"
					break
			lbl_time.text = UI.num(clock, 2)
			if phase == "done" or clock > 60.0: _drag_end()
		"done":
			sim.throttle = 0.0
			sim.brake = 0.7 if sim.vx > 0.5 else 1.0
			sim.advance(dt)

func _drag_end() -> void:
	phase = "done"
	var v := UI.vbox(6)
	var fm := func(x: float) -> String: return "non atteint" if x < 0.0 else UI.num(x, 2) + " s"
	v.add_child(UI.row("0 à 100 km/h", fm.call(res.t100), UI.TXT, 24))
	v.add_child(UI.row("400 m départ arrêté", fm.call(res.t400), UI.ACC, 28))
	v.add_child(UI.row("Vitesse au 400 m", "%d km/h" % res.v400, UI.TXT, 24))
	if fell != "": v.add_child(UI.label(fell, 20, UI.BAD, true))
	var key := "%s+%s" % [Game.build.car_id, Game.build.engine_id]
	var b: Dictionary = Game.data.best
	if res.t400 > 0.0:
		var old := float(b.get("400", {}).get("t", 0.0)) if b.get("400", {}) is Dictionary else 0.0
		if old == 0.0 or res.t400 < old:
			b["400"] = {"t": res.t400, "what": key}
			v.add_child(UI.label("Record du garage !", 24, UI.OK))
		else: v.add_child(UI.row("Record du garage", UI.num(old, 2) + " s", UI.DIM, 21))
	var z := Game.challenge
	if not z.is_empty() and z.kind != "hp":
		var t: float = res[z.kind]
		var ok: bool = t > 0.0 and t <= z.value
		if ok: Game.win_challenge()
		v.add_child(UI.label("Défi réussi !" if ok else "Défi manqué : l'objectif est %s s." % UI.num(z.value), 24, UI.OK if ok else UI.WARN))
	Game.save()
	veil = UI.dialog(self, "Résultat", v, [["Garage", func(): veil = null; Game.go("garage")], ["Refaire", func(): veil = null; restart(), true]], 560)

## Volant, pédales et marche arrière.
func _helm(dt: float, gas: float, brk: float) -> void:
	var tgt := 0.0
	if pc: tgt = Keys.steer()
	elif Game.data.tilt:
		var g := Input.get_accelerometer()
		if g == Vector3.ZERO: g = Input.get_gravity()
		tgt = clampf(-g.x / 4.5, -1.0, 1.0)
		if absf(tgt) < 0.05: tgt = 0.0
	else: tgt = float(pads.left.held()) - float(pads.right.held())
	var rate := (3.2 if absf(tgt) > absf(steer) and tgt * steer >= 0.0 else 6.0) / (1.0 + sim.vx * 0.02)
	steer = move_toward(steer, tgt, rate * dt)
	sim.steer = steer
	if pc: pc.steer(dt)
	sim.throttle = gas
	sim.brake = brk
	if town and town.big:
		# plan ouvert : la voiture freine et reste arrêtée, sans passer la marche arrière
		sim.throttle = 0.0; sim.brake = 0.6
		if sim.gear < 0 and sim.vx > -0.5: sim.gear = 1
		return
	# marche arrière : frein maintenu à l'arrêt
	if sim.vx < 0.6 and brk > 0.3 and gas < 0.05 or sim.gear < 0 and brk > 0.3:
		sim.gear = -1
		sim.throttle = brk * 0.5
		sim.brake = 0.0
	elif sim.gear < 0 and gas > 0.05:
		sim.brake = 1.0 if sim.vx < -0.5 else 0.0
		if sim.vx > -0.5: sim.gear = 1

func _lap(dt: float, gas: float, brk: float) -> void:
	_helm(dt, gas, brk)
	var off := absf(track.offset(sim.pos))
	var on_road := off < Track.HALF + 1.2 or pc != null and pc.soft          # structure souple : le sol est lu roue par roue
	sim.surface = (pc.grip() if pc else 1.0) if on_road else 0.52
	sim.roll_extra = 0.0 if on_road else 0.12
	sim.advance(dt)
	if pc == null and off > 15.2 and track.pts[track.idx].distance_to(sim.pos) > 15.2:
		# glissière : on perd presque toute la vitesse
		var nn := track.dirs[track.idx].orthogonal() * -signf(track.offset(sim.pos))
		sim.pos = track.pts[track.idx] + nn * 15.0
		sim.vx *= 0.90; sim.vy *= 0.5
		if sim.vx > 14.0: UI.toast(self, "Glissière !", UI.WARN, 0.8)
	if track.update(sim.pos, dt):
		var b: Dictionary = Game.data.best
		var old := float(b.get("tour", {}).get("t", 0.0)) if b.get("tour", {}) is Dictionary else 0.0
		var rec := old == 0.0 or track.last < old
		if rec:
			b["tour"] = {"t": track.last, "what": "%s+%s" % [Game.build.car_id, Game.build.engine_id]}
			Game.save()
		UI.toast(self, "Tour : %s%s" % [lap_text(track.last), "\nRecord du garage !" if rec else ""], UI.OK if rec else UI.TXT)
	lbl_time.text = lap_text(track.lap_t)
	lbl_info.text = "" if track.best == 0.0 else "Meilleur tour : " + lap_text(track.best)
	map_view.queue_redraw()

static func lap_text(t: float) -> String: return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]

func _show(dt: float) -> void:
	car.transform = Transform3D(Relief.seat(sim.pos, sim.yaw, Relief.moi), Scenery.on(sim.pos, 0.0, Relief.moi) if town == null else to3(sim.pos, town.height(dt)))
	var st := sim.wheel_angle()
	car.animate(st, sim.wf, sim.wr, dt, clampf(sim.ax * 0.0035, -0.045, 0.045), clampf(sim.ay * 0.0045, -0.06, 0.06), sim.brake)
	if pc and pc.soft: pc.show_soft()
	cam_yaw = lerp_angle(cam_yaw, sim.yaw + clampf(sim.vy * 0.015, -0.2, 0.2), clampf(dt * 5.0, 0.0, 1.0))
	var k := clampf(sim.vx / 60.0, 0.0, 1.0)
	var d := Vector2.from_angle(cam_yaw)
	var side := d.orthogonal() * (0.0 if mode != "drag" else -1.6 * (1.0 - k))
	if foot and foot.on: foot.look(dt); pc.show_left(dt)
	elif pc: pc.show(dt)
	else:
		var y := car.position.y
		var at := to3(sim.pos - d * (5.6 + k * 0.8) + side, 1.85 + y)
		if town:
			at.y = maxf(at.y, Relief.h(Vector2(-at.x, at.z), Relief.moi) + 0.9)
			at = town.clear(to3(sim.pos, y + 1.3), at)
			shake = lerpf(shake, 0.0, clampf(dt * 5.0, 0.0, 1.0))
			at += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake
		cam.look_at_from_position(at, to3(sim.pos + d * 3.0, 0.75 + y))
	if pc == null: cam.fov = 58.0 + k * 16.0
	audio.update(sim.eng, dt)
	var slip := maxf(absf(sim.slip_f), absf(sim.slip_r))
	var slide := absf(sim.vy) / maxf(sim.vx, 4.0)
	var q := clampf(maxf(slip - 0.16, slide * 2.0 - 0.16) * 2.0, 0.0, 1.0) if sim.vx > 1.0 or slip > 0.3 else 0.0
	if sim.surface < 0.65: q *= 0.2
	if pc: q = pc.road_noise(dt, q)
	squeal.volume_db = linear_to_db(maxf(q * 0.28 if pc == null else 0.0, 0.0001))
	squeal.pitch_scale = 0.85 + q * 0.3
	if q > 0.02 and not squeal.playing: squeal.play()
	elif q <= 0.02 and squeal.playing: squeal.stop()
	var back_ := absf(sim.slip_r) >= absf(sim.slip_f)
	var wb: float = Game.build.car().wb
	smoke.position = Scenery.on(sim.pos + Vector2.from_angle(sim.yaw) * (-0.5 if back_ else 0.5) * wb, 0.12, Relief.moi)
	smoke.rotation.y = sim.yaw
	smoke.emitting = q > 0.35 and sim.surface > 0.65
	rpm.set_value(sim.eng.rpm)
	lbl_speed.text = str(int(absf(sim.kmh())))
	lbl_gear.text = "km/h   " + ("cassée" if sim.gear_broken else ("R" if sim.gear < 0 else ("D" if sim.eng.spec.is_ev() else str(sim.gear))))
	if sim.eng.t_cool > 114.0 and mode in ["track", "ville"]: lbl_info.text = "Surchauffe : %d °C, lève le pied !" % sim.eng.t_cool

func _unhandled_input(e: InputEvent) -> void:
	if pc: pc.input(e)

func back() -> void:
	if foot and foot.menu: foot._close(); return
	if is_instance_valid(_bill) and not _bill.is_queued_for_deletion(): _bill.queue_free(); return
	if town and town.big: town.close_map(); return
	load("res://ui/garage.gd").slot = (get_meta("args", {}) as Dictionary).get("gar", "")
	if (get_meta("args", {}) as Dictionary).get("own", "") != "": Game.go("market", {"tab": "Mon parc"})
	else: Game.go("garage" if not Game.walking or not Gfx.on else "atelier")
