class_name CarView
extends Node3D
## Voiture : modèle préparé par tools/bake_cars.gd. L'avant regarde vers -X ;
## origine au sol, au milieu de l'empattement.
var wheels: Array = []       ## [pivot de direction, roue, avant]
var body: Node3D
var hood: MeshInstance3D
var engine: EngineView       ## moteur visible quand il dépasse du capot
var bay_center := Vector3.ZERO
var wing: Node3D
var engine_at := Vector3.ZERO
var engine_yaw := 0.0
var length := 4.0
const PAINT := ["body", "car_paint", "red_paint", "corr_doorshut", "material_1818", "material_1741", "material_1763", "material_1807", "material_1730", "peinture_c4", "brightredtricoat"]
var _color := Color.WHITE
var _m2 := false           ## la peinture s'appelle Material_002 sur ces modèles
var _brake: Array[StandardMaterial3D] = []
var look := {}
var camber := [0.0, 0.0]    ## carrossage de chaque train, en radians : négatif, le haut penche vers l'intérieur
var calipers: Array = []    ## étriers des roues forgées : ils braquent sans tourner
var _rake := 0.0
var _bx := AABB()
var _hx := -9.0

func setup(bd: Build, open_bay := false) -> void:
	for c in get_children(): c.queue_free()
	wheels.clear()
	_brake.clear()
	engine = null
	set_meta("car_id", bd.car_id)
	set_meta("spec", bd.spec())
	_color = bd.paint_color()
	look = bd.look
	calipers = [null, null, null, null]
	camber = [deg_to_rad(bd.setup.camber_f), deg_to_rad(bd.setup.camber_r)]
	_rake = bd.rake()
	_m2 = bd.car_id in ["roadster", "arriere"]
	var c := bd.car()
	body = Node3D.new()
	add_child(body)
	var src: Node3D = (load("res://assets/cars/%s.glb" % bd.car_id) as PackedScene).instantiate()
	var axle := Vector2(-1.2, 1.2)
	var r := 0.3
	var wide: float = {"route": 1.0, "sport": 1.08, "slick": 1.18, "drag": 1.3}[bd.tyres]
	var plate: MeshInstance3D = src.find_child("Caisse", true, false)
	_bx = plate.get_aabb()
	var tris := PackedVector3Array()
	if look.hood != "" or look.lip or look.skirt or look.diff or bd.wing > 0.05 and look.wing_s != "gt":
		tris = Habit.tris_of(plate)
		_hx = Habit.scuttle(tris, _bx)
	for id in ["AvG", "AvD", "ArG", "ArD"]:
		var w: MeshInstance3D = src.find_child(id, true, false)
		var front: bool = id.begins_with("Av")
		if front: axle.x = w.position.x
		else: axle.y = w.position.x
		r = w.position.y
		var piv := Node3D.new()
		piv.position = w.position
		add_child(piv)
		w.owner = null
		w.reparent(piv, false)
		w.position = Vector3.ZERO
		w.scale.z = wide if not front or bd.tyres != "drag" else 0.8
		_materials(w, false)
		piv.position.z += signf(piv.position.z) * (bd.setup.track_f if front else bd.setup.track_r) * 0.001
		if look.rim != "origine": _forged(w, piv, bd, front, wheels.size())
		elif bd.rims != "": _rim(w, Color.html(bd.rims), r)
		wheels.append([piv, w, front])
		lean(wheels.size() - 1, 0.0)
	hood = null
	wing = null
	var shell: MeshInstance3D
	for id in ["Caisse", "Capot"]:
		var m: MeshInstance3D = src.find_child(id, true, false)
		if m == null: continue
		m.owner = null
		m.reparent(body, false)
		_materials(m, open_bay)
		if id == "Capot": hood = m
		else: shell = m
	src.free()
	body.position.y = bd.ride()
	body.rotation.z = _rake
	var bx := shell.get_aabb()
	length = bx.size.x
	engine_yaw = PI / 2 if c.trans else 0.0
	match c.pos:
		0: bay_center = Vector3(axle.x + (0.02 if c.trans else 0.20), r * 1.35, 0)
		1: bay_center = Vector3(axle.y - 0.42, r * 1.25, 0)
		2: bay_center = Vector3(axle.y + 0.28, r * 1.25, 0)
	engine_at = bay_center
	_bd_level = bd.fit().level
	if bd.fit().level >= 2 and not bd.spec().is_ev():
		# trop gros pour la baie : on découpe, et le haut du moteur sort de la carrosserie
		var top := 0.0
		for m in ([shell, hood] if hood else [shell]):
			for s in m.mesh.get_surface_count():
				for v in (m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					if absf(v.z) < 0.3 and absf(v.x - bay_center.x) < 0.2: top = maxf(top, v.y)
		engine_at.y = top + 0.12 - bd.spec().dims().z * 0.001 * 0.62
	engine_at.y += bd.ride()
	if bd.fit().level >= 2 and not open_bay and not bd.spec().is_ev():
		# le moteur dépasse : on le voit sortir du capot
		if hood: hood.visible = false
		engine = mount(bd.spec())
	if bd.wing > 0.05:
		if look.wing_s == "gt": _wing(shell, bx, bd.wing)
		else:
			wing = Node3D.new()
			body.add_child(wing)
			Habit.ducktail(wing, tris, bx, look, _color, bd.wing)
	if look.lip or look.skirt or look.diff or look.neon != "":
		var h := Node3D.new()
		body.add_child(h)
		Habit.kit(h, tris, bx, axle, r, look, _color)
		if look.neon != "": Habit.neon(h, bx, axle, r, Color.html(look.neon))
		Kit.merge(h, [], [])
	if Gfx.on and not open_bay: _exhaust(bd, bx, axle)

## Ligne d'échappement du moteur monté : un swap change aussi le pot et ses sorties.
var pot: Node3D
func _exhaust(bd: Build, bx: AABB, axle: Vector2) -> void:
	# ces modèles ont déjà les sorties d'origine sculptées : la nôtre n'arrive qu'avec un autre moteur
	if bd.spec().is_ev() or bd.engine_id == CarDB.C[bd.car_id].engine and bd.car_id in ["supercar", "muscle", "rallye", "berline", "arriere", "pickup"]: return
	var low := 9.0
	var rear := -9.0
	for m: MeshInstance3D in body.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh):
		for s in m.mesh.get_surface_count():
			for q in (m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				if absf(q.z) < bx.size.z * 0.36 and q.x > bx.end.x - 0.22 and q.y < 0.75:
					low = minf(low, q.y)
					if q.y < 0.60: rear = maxf(rear, q.x)
	if low > 5.0 or rear < 0.0: return
	pot = Node3D.new()
	body.add_child(pot)
	var v := EngineView.new()
	v.spec = bd.spec()
	v.look = EngineLook.of(v.spec.id)
	var y := maxf(low + (0.050 if v.look.line in ["transverse", "scr"] else 0.022), 0.165)
	var x0 := bay_center.x + (0.30 if CarDB.C[bd.car_id].pos == 0 else 0.22)
	var two: bool = v.spec.banks() > 1 and not (v.spec.layout == "V" and v.spec.angle < 20.0) and v.spec.cyl > 4
	var st: Array = [Vector3(x0, y + 0.05, 0.16), Vector3(x0, y + 0.05, -0.16)] if two else [Vector3(x0, y + 0.05, 0.12)]
	EngineSkin.line(v, pot, st, rear + 0.012, y, bx.size.z * 0.40)
	v.free()
	Kit.merge(pot, [], [])

## Pose un moteur dans la baie ; les organes déportés de l'établi restent cachés.
var _bd_level := 0

func mount(s: EngineSpec) -> EngineView:
	var e := EngineView.new()
	add_child(e)
	e.setup(s)
	engine_at.y = maxf(engine_at.y, e.ground_offset() + 0.10)
	e.position = engine_at
	e.rotation.y = engine_yaw
	e.off = ["radiateur", "ventilateur", "durites", "pompe_carburant", "filtre_carburant", "batterie"]
	# moteur en travers ou sorti du capot : l'échangeur frontal ne tomberait plus en face
	if absf(engine_yaw) > 0.1 or _bd_level >= 2: e.off.append("durite_turbo")
	for h in e.off:
		if e.parts.has(h): e.parts[h].hide()
	return e

## Matières du jeu : vernis sur la peinture, verre teinté, ou caisse translucide pour voir la baie.
func _materials(mi: MeshInstance3D, ghost: bool) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s).duplicate() as StandardMaterial3D
		var nm := m.resource_name.to_lower()
		var glass := m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		if m.metallic > 0.7 and m.roughness < 0.05: m.roughness = 0.12
		if nm == "scene_-_root" and m.roughness < 0.05: m.roughness = 0.13; m.metallic = 0.0; m.metallic_specular = 0.35       # vitres et plastiques sur une seule image : des miroirs parfaits blanchissaient les passages de roue
		if (m.albedo_texture == null or "body_peinture" in nm) and not "secondary" in nm and (PAINT.any(func(x): return x in nm) or _m2 and nm == "material_002"):
			m.albedo_color = Color(_color, m.albedo_color.a)
			Habit.paint(m, look, _color)
			if not ghost: m.next_pass = Habit.livery(look, _bx, _hx, m)
		elif nm == "scene_-_root" and not ghost: m.next_pass = Habit.livery(look, _bx, _hx, m, true, _color)
		if glass:
			m.roughness = minf(m.roughness, 0.08)
			m.metallic_specular = 0.8
			# film teinté : jamais sur les optiques
			if look.tint > 0.0 and not ["light", "red", "orange", "clear", "plate", "shield", "coil", "headl", "tail", "optique", "badge"].any(func(x): return x in nm):
				m.albedo_color = Color(m.albedo_color.lerp(Color(0.008, 0.009, 0.011), look.tint), lerpf(m.albedo_color.a, 0.97, look.tint * 0.9))
		if look.trim != "" and ["interior", "interieur", "sellerie", "seats", "siege"].any(func(x): return x in nm):
			var k := Color.html(look.trim)
			m.albedo_color = Color(k * (1.9 if m.albedo_texture else 1.0), m.albedo_color.a)
		# verres de feux livrés incolores par certains modèles : teinte dans la masse
		if "red_glass" in nm: m.albedo_color = Color(0.50, 0.012, 0.015, 0.80)
		elif "orange_glass" in nm: m.albedo_color = Color(0.85, 0.28, 0.02, 0.70)
		if "red_glass" in nm or "tail" in nm or "backlight" in nm: _brake.append(m)
		if ghost:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = minf(m.albedo_color.a, 0.20)
			m.cull_mode = BaseMaterial3D.CULL_BACK
			m.normal_enabled = false
			m.clearcoat_enabled = false
			m.metallic = 0.0
			m.metallic_specular = 0.2
			m.roughness = 0.6
		mi.set_surface_override_material(s, m)
	if ghost: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Carrossage dans le repère de la voiture : le haut de la roue penche vers l'intérieur quand il est négatif.
func _tilt(w: Array, steer: float) -> Basis: return Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, (camber[0 if w[2] else 1] as float) * signf((w[0] as Node3D).position.z))
func lean(i: int, steer: float) -> void: (wheels[i][0] as Node3D).basis = _tilt(wheels[i], steer)

## Roue forgée à la place de celle du modèle : même rayon de roulement, flanc plus bas quand la jante grandit.
func _forged(w: MeshInstance3D, piv: Node3D, bd: Build, front: bool, i: int) -> void:
	var bb := w.mesh.get_aabb()
	var rt := bb.size.x * 0.5
	var wd := clampf(bb.size.z, 0.15, 0.32) * w.scale.z
	w.scale.z = 1.0
	var rr := clampf(rt * 0.66 + look.rim_d * 0.0127, 0.15, rt - 0.045)
	var q := Jantes.make(look.rim, rt, wd, rr, look, Color.html(bd.rims) if bd.rims != "" else Color(0.72, 0.73, 0.75), front, bd.brakes, bd.tyres in ["slick", "drag"])
	w.mesh = ArrayMesh.new()
	var sg := signf(piv.position.z)
	(q[0] as Node3D).rotation.y = 0.0 if sg > 0.0 else PI
	w.add_child(q[0])
	var cal: Node3D = q[1]
	# étrier en arrière du moyeu à l'avant, en avant à l'arrière
	cal.basis = (Basis() if sg > 0.0 else Basis(Vector3.UP, PI)) * Basis(Vector3.BACK, (0.35 if front else PI - 0.35) if sg > 0.0 else (PI - 0.35 if front else 0.35))
	var hold := Node3D.new()
	piv.add_child(hold)
	hold.add_child(cal)
	calipers[i] = hold

## Jantes peintes : tout ce qui n'est ni pneu ni frein, dans le rayon de la jante.
func _rim(w: MeshInstance3D, c: Color, r: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://view/jante.gdshader")
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("radius", r * 0.70)
	for s in w.mesh.get_surface_count():
		var g := w.get_surface_override_material(s)
		var nm := g.resource_name.to_lower()
		if not ["tire", "tier", "pneu", "rubber", "brake", "disque", "joint"].any(func(x): return x in nm) or w.mesh.get_surface_count() == 1: g.next_pass = m

func _wing(shell: MeshInstance3D, bx: AABB, k: float) -> void:
	var top := 0.6
	for s in shell.mesh.get_surface_count():
		for v in (shell.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if v.x > bx.end.x - 0.45 and v.x < bx.end.x - 0.15: top = maxf(top, v.y)
	var carbon := Kit.paint(Color(0.035, 0.037, 0.04), 0.3, 0.3)
	var hw := bx.size.z * 0.44
	var h := 0.14 + 0.14 * k
	var x := bx.end.x - 0.22
	var n := Node3D.new()
	body.add_child(n)
	wing = n
	Kit.add(n, Kit.box(Vector3(0.27, 0.022, hw * 2.0), 0.008), carbon, Vector3(x, top + h, 0), Vector3(0, 0, 0.10 + 0.12 * k))
	for sz: float in [-1.0, 1.0]:
		Kit.add(n, Kit.box(Vector3(0.12, h + 0.06, 0.012), 0.004), Kit.mat("acier"), Vector3(x - 0.02, top + h * 0.5 - 0.03, hw * 0.55 * sz))
		Kit.add(n, Kit.box(Vector3(0.30, 0.13, 0.012), 0.004), carbon, Vector3(x, top + h - 0.01, hw * sz))
	Kit.merge(n, [], [])

## Usure visible : vernis terni, poussière et rouille selon l'état, de 0 (épave) à 1 (neuve).
var _worn := []
func wear(state: float, clean: float, seed_: int) -> void:
	for i in _worn: if is_instance_valid(i): i.material_overlay = null
	_worn = []
	if state > 0.98 and clean > 0.98: return
	var sh: Shader = load("res://view/crasse.gdshader")
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("rust", clampf((0.92 - state) * 1.15, 0.0, 0.9))
	m.set_shader_parameter("dust", clampf(1.0 - clean, 0.0, 1.0))
	m.set_shader_parameter("shift", float(seed_ % 97))
	m.set_shader_parameter("noise", load("res://assets/tex/grey_plaster_rough.jpg"))
	m.set_shader_parameter("rust_tex", load("res://assets/tex/rust_coarse_01_col.jpg"))
	for i: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false): i.material_overlay = m; _worn.append(i)

func animate(steer: float, wf: float, wr: float, dt: float, pitch: float, roll: float, brake: float) -> void:
	for w in wheels:
		(w[0] as Node3D).basis = _tilt(w, steer if w[2] else 0.0)
		(w[1] as Node3D).rotate_z((wf if w[2] else wr) * dt)
	body.rotation = Vector3(roll, 0, pitch + _rake)
	for m in _brake:
		m.emission_enabled = brake > 0.05
		m.emission = Color(1.0, 0.05, 0.03)
		m.emission_energy_multiplier = 2.0
