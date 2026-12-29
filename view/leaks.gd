class_name Leaks
extends Node3D
## Fuites visibles : coulures sur le moteur, gouttes, flaques au sol. Tout part des pannes de la simulation.
const MAX := 6
const OIL := 0
const PETROL := 1
const DIESEL := 2
const COOLANT := 3
var v: EngineView
var spots := {}            ## clé -> {at, k (genre, x, z, coulure), a (quantité), want, rate, drip}
var pools := {}            ## genre -> {node, mat, a}
var _drops: Array = []     ## gouttes en vol : [nœud, clé, temps]
var _late := 0.0
var _seen := false
var _own := false
var _bits: Node3D

func _init(e: EngineView) -> void:
	v = e
	name = "fuites"

## Points de fuite d'une panne : [clé, position, genre, demi-largeur x, demi-largeur z, coulure, vitesse, débit de goutte]
func _sources(f: Dictionary, sim: EngineSim) -> Array:
	var s := v.spec
	var cw := v._cw
	var y := -v._r * 1.3 if not s.is_rotary() else -0.156
	var side := cw * 0.5 if not s.is_rotary() else 0.112
	var l := v.length
	match f.id:
		"fuite_huile":
			return [["h1", Vector3(l * 0.10, y - 0.004, side), OIL, l * 0.34, 0.05, 0.16, 0.012, 0.5], ["h2", Vector3(-l * 0.22, y - 0.004, -side), OIL, l * 0.24, 0.05, 0.14, 0.010, 0.35]]
		"carter_perce": return [["h3", Vector3(l * 0.16, y - 0.060, cw * 0.47), OIL, 0.075, 0.10, 0.14, 0.12, 3.0]]
		"segments": return [["h4", Vector3(0, y + 0.02, side), OIL, l * 0.22, 0.05, 0.12, 0.008, 0.15]]
		"injecteur_fuit":
			var p: Vector3 = v._inj_at.get(int(f.cyl), Vector3.INF)
			if p == Vector3.INF: return []
			return [["i%d" % f.cyl, p, DIESEL if s.is_diesel() else PETROL, 0.050, 0.060, 0.24, 0.020, 0.4]]
		"joint_culasse":
			var w := s.bore * 0.001 * 0.70
			var x := -l * 0.5 + (int(f.cyl) % maxi(s.cyl / maxi(v._bank.size(), 1), 1) + 0.5) * l / maxf(s.cyl / maxi(v._bank.size(), 1), 1)
			var b := v._bank[0].transform.basis if not v._bank.is_empty() else Basis()
			return [["j%d" % f.cyl, b * Vector3(x, v.deck, w), COOLANT if s.cooling == "eau" else OIL, 0.055, 0.04, 0.20, 0.010, 0.2]]
		"fuite_ldr", "pompe_eau":
			if s.cooling != "eau" or s.is_ev(): return []
			return [["l1", Vector3(-l * 0.5 - 0.03, minf(v.deck * 0.6, 0.18), 0.05), COOLANT, 0.09, 0.07, 0.22, 0.012, 0.5]]
		"turbo_hs":
			if v._turbo_out.is_empty(): return []
			var p: Vector3 = v._turbo_out[0][0]
			return [["t1", p + Vector3(-0.10, -0.01, 0), OIL, 0.09, 0.07, 0.16, 0.012, 0.3]]
	return []

func update(sim: EngineSim, dt: float) -> void:
	for k in spots: spots[k].want = 0.0
	for f in sim.faults:
		for q in _sources(f, sim):
			if not spots.has(q[0]):
				if spots.size() >= MAX: continue
				# une panne déjà là quand la voiture arrive a eu le temps de couler
				spots[q[0]] = {"at": q[1], "k": Vector4(q[2], q[3], q[4], q[5]), "a": 0.62 * float(f.sev) if not _seen else 0.04, "want": 1.0, "rate": q[6], "drip": q[7], "wait": randf() * 2.0}
			spots[q[0]].want = 0.55 + 0.45 * float(f.sev)
	_seen = true
	if v._hole: v._hole.visible = sim.faults.any(func(f): return f.id == "carter_perce")
	var run := 1.0 if sim.running else (0.35 if sim.rpm > 60.0 else 0.12)
	for k in spots.keys():
		var s: Dictionary = spots[k]
		# réparé : la pièce neuve est propre, le bloc est nettoyé
		if s.want <= 0.0: s.a = move_toward(s.a, 0.0, dt * 0.8)
		else: s.a = move_toward(s.a, s.want, dt * s.rate * 2.5 * run)
		if s.a <= 0.0 and s.want <= 0.0: spots.erase(k)
	_late -= dt
	if _late <= 0.0:
		_late = 0.12
		_paint()
	if not is_nan(v.floor_y): _floor(sim, dt, run)

func _paint() -> void:
	if spots.is_empty() and not _own: return
	if not _own:
		_own = true
		# les organes déportés ont leur propre repère : ils ne portent pas les coulures du bloc
		for id in v.parts:
			if (v.home[id] as Vector3).length() < 0.01: continue
			for m: MeshInstance3D in (v.parts[id] as Node).find_children("*", "MeshInstance3D", true, false):
				if m.material_override is ShaderMaterial: m.material_override = m.material_override.duplicate()
	var p := []
	var k := []
	for q in spots.values():
		p.append(Vector4(q.at.x, q.at.y, q.at.z, q.a)); k.append(q.k)
	while p.size() < MAX: p.append(Vector4.ZERO); k.append(Vector4(0, 1, 1, 1))
	for n: String in v._mats:
		if n.ends_with("*"): continue
		var m: ShaderMaterial = v._mats[n]
		m.set_shader_parameter("stain_p", p)
		m.set_shader_parameter("stain_k", k)
		m.set_shader_parameter("stain_n", spots.size())

static func pool(kind: int, size: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	m.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = load("res://view/flaque.gdshader")
	mat.set_shader_parameter("noise_tex", load("res://assets/tex/grey_plaster_rough.jpg"))
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("seed", kind * 0.37 + 0.11)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

func _floor(sim: EngineSim, dt: float, run: float) -> void:
	var flow := {}
	for k in spots:
		var s: Dictionary = spots[k]
		if s.want <= 0.0 or s.a < 0.30: continue
		var kind := int(s.k.x)
		if kind == OIL and sim.oil_l < 0.02: continue
		flow[kind] = [maxf(flow[kind][0] if flow.has(kind) else 0.0, s.drip), s.at, k]
		s.wait -= dt * s.drip * maxf(run, 0.5)
		if s.wait <= 0.0:
			s.wait = 1.0
			_drop(kind, s.at)
	for kind in flow:
		if not pools.has(kind):
			var m := pool(kind, 1.5)
			add_child(m)
			var at: Vector3 = flow[kind][1]
			var here := Vector3(at.x, v.floor_y + 0.0015 + 0.0008 * kind, at.z)
			m.top_level = true   # la flaque ne tremble pas avec le moteur
			m.global_position = v.global_transform * here if v.is_inside_tree() else here
			pools[kind] = {"node": m, "a": 0.16 if spots[flow[kind][2]].a > 0.55 else 0.0}
		pools[kind].a = minf(pools[kind].a + dt * 0.0022 * flow[kind][0] * maxf(run, 0.3) * (6.0 if flow[kind][0] > 2.0 else 1.0), 0.62)
	for kind in pools.keys():
		var p: Dictionary = pools[kind]
		# réparé : on passe la serpillière
		if not flow.has(kind) and not spots.values().any(func(s): return int(s.k.x) == kind): p.a = maxf(p.a - dt * 0.25, 0.0)
		(p.node as MeshInstance3D).material_override.set_shader_parameter("amount", p.a)
		if p.a <= 0.0 and not flow.has(kind): p.node.queue_free(); pools.erase(kind)
	for d in _drops:
		if d[2] < 0.0: continue
		d[2] += dt
		var y: float = d[3].y - 0.5 * 9.81 * d[2] * d[2]
		(d[0] as Node3D).position = Vector3(d[3].x, y, d[3].z)
		if y < v.floor_y + 0.004: d[2] = -1.0; (d[0] as Node3D).hide()
	if v.broken_drive() and _bits == null: _debris()
	if _bits and not v.broken_drive(): _bits.queue_free(); _bits = null

func _drop(kind: int, at: Vector3) -> void:
	var d = null
	for q in _drops: if q[2] < 0.0: d = q; break
	if d == null:
		if _drops.size() > 5: return
		var m := MeshInstance3D.new()
		m.mesh = Geo.lathe(Pieces.P([0, -0.0045, 0.0030, -0.003, 0.0038, 0.0, 0.0024, 0.004, 0.0008, 0.009, 0, 0.011]), 10)
		add_child(m)
		d = [m, kind, -1.0, Vector3.ZERO]
		_drops.append(d)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = [Color(0.015, 0.01, 0.005), Color(0.45, 0.34, 0.15), Color(0.30, 0.18, 0.04), Color(0.65, 0.12, 0.25)][kind]
	mt.roughness = 0.05
	(d[0] as MeshInstance3D).material_override = mt
	(d[0] as Node3D).show()
	# elle se détache du point le plus bas, sous le carter
	d[2] = 0.0
	d[3] = Vector3(at.x + randf_range(-0.015, 0.015), minf(at.y - 0.05, -v._r * 1.3 - 0.13), at.z)

## Crans et fibres de courroie tombés au pied du moteur.
func _debris() -> void:
	_bits = Node3D.new()
	add_child(_bits)
	if v.spec.drive == "chaine": return
	for k in 14:
		var b := MeshInstance3D.new()
		b.mesh = Kit.box(Vector3(0.018, 0.003, 0.0045 + 0.012 * float(k % 4 == 0)), 0.0008)
		b.material_override = Kit.mat("caoutchouc")
		b.position = Vector3(-v.length * 0.5 - 0.05 + 0.16 * sin(k * 2.3), v.floor_y + 0.003, 0.20 * sin(k * 1.37 + 0.6))
		b.rotation.y = k * 1.9
		_bits.add_child(b)
