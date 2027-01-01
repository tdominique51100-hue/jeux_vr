class_name Cockpit
extends RefCounted
## Poste de conduite : volant qui tourne, compteurs vivants, rétroviseur, place de l'œil du conducteur.
## Le volant d'origine, soudé au modèle, est retiré ; le nôtre prend sa place et suit la direction.

## Moyeu du volant dans le repère de la voiture, inclinaison en degrés, rayon ; rétroviseur ; plafond au-dessus de l'œil.
const AT := {
	"cita": [Vector3(-0.332, 0.816, 0.322), 20.0, 0.180, Vector3(-0.275, 1.240, 0.0), 1.35],
	"deuche": [Vector3(-0.290, 0.960, 0.310), 28.0, 0.195, Vector3(-0.200, 1.364, 0.0), 1.46],
	"compacte": [Vector3(-0.455, 0.720, 0.360), 26.0, 0.180, Vector3(-0.205, 1.075, 0.0), 1.16],
	"drift": [Vector3(-0.380, 0.673, -0.365), 16.0, 0.180, Vector3(-0.074, 1.093, 0.0), 1.18],
	"roadster": [Vector3(-0.100, 0.742, 0.399), 14.0, 0.180, Vector3(-0.020, 1.120, 0.0), 1.24],
	"berline": [Vector3(-0.297, 0.904, 0.364), 24.0, 0.190, Vector3(-0.261, 1.253, 0.0), 1.40],
	"muscle": [Vector3(0.061, 0.785, 0.364), 30.0, 0.180, Vector3(0.089, 1.194, 0.0), 1.26],
	"gt": [Vector3(-0.266, 0.812, -0.349), 22.0, 0.182, Vector3(-0.200, 1.165, 0.0), 1.27],
	"rallye": [Vector3(-0.330, 0.800, 0.360), 24.0, 0.185, Vector3(-0.217, 1.259, 0.0), 1.32],
	"break": [Vector3(-0.298, 0.814, 0.330), 26.0, 0.180, Vector3(-0.198, 1.164, 0.0), 1.25],
	"arriere": [Vector3(-0.215, 0.860, 0.350), 20.0, 0.188, Vector3(-0.260, 1.130, 0.0), 1.24],
	"supercar": [Vector3(-0.743, 0.759, 0.369), 20.0, 0.178, Vector3(-0.404, 1.090, 0.0), 1.12],
	"pickup": [Vector3(-0.457, 1.201, 0.400), 24.0, 0.180, Vector3(-0.500, 1.649, 0.0), 1.75],
	"electrique": [Vector3(-0.517, 1.014, 0.452), 30.0, 0.180, Vector3(-0.265, 1.336, 0.0), 1.45],
	"p208": [Vector3(-0.450, 0.900, 0.360), 24.0, 0.165, Vector3(-0.330, 1.270, 0.0), 1.42],
	"c4": [Vector3(-0.478, 0.886, 0.348), 16.0, 0.185, Vector3(-0.330, 1.290, 0.0), 1.42],
	"c1": [Vector3(-0.420, 0.940, 0.330), 24.0, 0.180, Vector3(-0.330, 1.300, 0.0), 1.44],
	"p5008": [Vector3(-0.545, 0.955, 0.370), 24.0, 0.160, Vector3(-0.350, 1.400, 0.0), 1.55],
	"cmax2": [Vector3(-0.560, 0.982, 0.370), 24.0, 0.182, Vector3(-0.420, 1.415, 0.0), 1.53]}
const BARE := ["p208", "c1"]     ## modèles sans habitacle : la planche de bord est construite ici
const LAYER := 2                             ## calque de la voiture du joueur : le rétroviseur ne la dessine pas
var car: CarView
var eye := Vector3.ZERO
var root: Node3D
var wheel: Node3D
var dash: Dash
var _dv: SubViewport
var _mv: SubViewport
var _mc: Camera3D
var _mir: Node3D
var _light: OmniLight3D
var _turn := 0.0
var _odd := false
var _glass: MeshInstance3D   ## pare-brise opaque du modèle, masqué depuis l'habitacle
var _rest := Basis()
var _ciel: Array = []        ## montants et garniture de pavillon ajoutés : ils affleurent la tôle, on ne les montre que de l'intérieur

## Combiné d'instruments, dessiné selon l'époque de la voiture.
class Dash extends Control:
	var sim: CarSim
	var top := 8000.0
	var red := 7000.0
	var vmax := 240.0
	var year := 1990
	var _r := 0.0
	var _v := 0.0
	var _go := 0.0           ## balayage des aiguilles au contact
	var on_beam := false
	func tick(dt: float) -> void:
		_go += dt
		_r = lerpf(_r, sim.eng.rpm, clampf(dt * 14.0, 0.0, 1.0))
		_v = lerpf(_v, absf(sim.kmh()), clampf(dt * 10.0, 0.0, 1.0))
		queue_redraw()
	func dial(c: Vector2, r: float, f: float, n: int, k: float, warn: float, sub := 2) -> void:
		var fb: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		var a0 := deg_to_rad(140.0)
		var sw := deg_to_rad(260.0)
		var ink := Color(0.93, 0.95, 0.96) if year < 2002 else Color(0.80, 0.90, 1.0)
		draw_circle(c, r, Color(0.012, 0.013, 0.015))
		draw_arc(c, r, 0, TAU, 72, Color(0.35, 0.36, 0.38) if year > 1996 else Color(0.09, 0.09, 0.10), 3.0, true)
		if warn < 1.0: draw_arc(c, r * 0.90, a0 + sw * warn, a0 + sw, 24, Color(0.95, 0.10, 0.05), r * 0.07, true)
		for i in n * sub + 1:
			var d := Vector2.from_angle(a0 + sw * i / float(n * sub))
			var big := i % sub == 0
			draw_line(c + d * r * 0.93, c + d * r * (0.80 if big else 0.87), ink, 3.0 if big else 1.5, true)
			if big: draw_string(fb, c + d * r * 0.63 + Vector2(-22, 9), str(int(round(i / sub * k))), HORIZONTAL_ALIGNMENT_CENTER, 44, int(r * 0.21), ink)
		var q := Vector2.from_angle(a0 + sw * clampf(f, 0.0, 1.04))
		draw_line(c - q * r * 0.16, c + q * r * 0.86, Color(1.0, 0.28, 0.06), 5.0, true)
		draw_circle(c, r * 0.13, Color(0.03, 0.03, 0.035))
	func _draw() -> void:
		if sim == null: return
		var fb: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		var s := size
		var ev := sim.eng.spec.is_ev()
		var sweep := 1.0 - absf(_go - 0.7) / 0.7 if _go < 1.4 and year > 2005 else 0.0
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.004, 0.005, 0.006))
		var g := "N" if sim.gear == 0 else ("R" if sim.gear < 0 else ("D" if ev else ("D%d" % sim.gear if sim.box != "man" else str(sim.gear))))
		if year >= 2014:
			# dalle numérique
			draw_rect(Rect2(8, 8, s.x - 16, s.y - 16), Color(0.012, 0.03, 0.055))
			var c := s * 0.5
			draw_string(fb, c + Vector2(-110, 28), str(int(_v)), HORIZONTAL_ALIGNMENT_CENTER, 220, 96, Color(0.95, 0.98, 1))
			draw_string(fb, c + Vector2(-60, 58), "km/h", HORIZONTAL_ALIGNMENT_CENTER, 120, 24, Color(0.55, 0.70, 0.85))
			draw_string(fb, c + Vector2(-60, 98), g, HORIZONTAL_ALIGNMENT_CENTER, 120, 36, Color(0.3, 0.8, 1))
			for sd: float in [-1.0, 1.0]:
				var o := c + Vector2(sd * s.x * 0.33, 0)
				var f := clampf(_r / top, 0, 1) if sd < 0 else clampf(_v / vmax, 0, 1)
				f = maxf(f, sweep)
				draw_arc(o, 84, deg_to_rad(140), deg_to_rad(400), 48, Color(0.10, 0.20, 0.30), 9, true)
				if sd < 0: draw_arc(o, 84, deg_to_rad(140) + deg_to_rad(260) * red / top, deg_to_rad(400), 16, Color(0.8, 0.1, 0.05), 9, true)
				draw_arc(o, 84, deg_to_rad(140), deg_to_rad(140) + deg_to_rad(260) * f + 0.01, 48, Color(0.15, 0.65, 1.0), 9, true)
				draw_string(fb, o + Vector2(-50, 12), UI.num(_r / 1000.0) if sd < 0 else "%d °C" % sim.eng.t_cool, HORIZONTAL_ALIGNMENT_CENTER, 100, 34, Color(0.9, 0.95, 1))
				draw_string(fb, o + Vector2(-60, 38), "x1000 tr/min" if sd < 0 else "eau", HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Color(0.5, 0.65, 0.8))
		else:
			var r := s.y * 0.46
			var kt := int(round(top / 1000.0))
			var a := Vector2(s.x * 0.27, s.y * 0.5)
			var b := Vector2(s.x * 0.73, s.y * 0.5)
			dial(a, r, maxf(_r / top, sweep), kt, 1.0, red / top)
			dial(b, r, maxf(_v / vmax, sweep), int(vmax / 20.0), 20.0, 2.0)
			draw_string(fb, a + Vector2(-60, r * 0.62), "tr/min x1000", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color(0.6, 0.62, 0.65))
			draw_string(fb, b + Vector2(-60, r * 0.62), "km/h", HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Color(0.6, 0.62, 0.65))
			# jauges d'eau et d'huile
			for k in 2:
				var o := Vector2(s.x * 0.5, s.y * (0.30 + k * 0.36))
				var f := clampf((sim.eng.t_cool - 50.0) / 80.0, 0, 1) if k == 0 else clampf(sim.eng.oil_bar / 6.0, 0, 1)
				draw_arc(o, 26, deg_to_rad(200), deg_to_rad(340), 16, Color(0.85, 0.87, 0.88), 2.0, true)
				draw_line(o, o + Vector2.from_angle(deg_to_rad(200 + 140 * f)) * 25, Color(1, 0.28, 0.06), 3.0, true)
				draw_string(fb, o + Vector2(-30, 16), ["EAU", "HUILE"][k], HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(0.6, 0.62, 0.65))
			if year > 1998 or sim.box != "man": draw_string(fb, Vector2(s.x * 0.5 - 30, s.y - 14), g, HORIZONTAL_ALIGNMENT_CENTER, 60, 28, Color(1, 0.6, 0.15))
		# témoins
		var lamps := []
		if sim.eng.oil_bar < 0.6: lamps.append(["HUILE", Color(1, 0.08, 0.04)])
		if not sim.eng.running and not ev: lamps.append(["BATT", Color(1, 0.08, 0.04)])
		if not sim.eng.faults.is_empty(): lamps.append(["MOTEUR", Color(1, 0.6, 0.0)])
		if sim.hand: lamps.append(["FREIN", Color(1, 0.08, 0.04)])
		if sim.abs_on and (_go < 2.0 or sim is SoftCar and (sim as SoftCar).abs_live): lamps.append(["ABS", Color(1, 0.6, 0.0)])
		if on_beam: lamps.append(["FEUX", Color(0.1, 0.9, 0.3)])
		for i in lamps.size(): draw_string(fb, Vector2(s.x * 0.5 - lamps.size() * 32 + i * 64, 24), lamps[i][0], HORIZONTAL_ALIGNMENT_CENTER, 62, 19, lamps[i][1])

func _init(c: CarView, night: bool) -> void:
	car = c
	var id: String = c.get_meta("car_id")
	var q: Array = AT[id]
	var hub: Vector3 = q[0]
	var tilt := deg_to_rad(q[1])
	var rad: float = q[2]
	var n := Vector3(cos(tilt), sin(tilt), 0)
	var up := Vector3(-sin(tilt), cos(tilt), 0)
	eye = Vector3(hub.x + 0.60, minf(hub.y + 0.36, float(q[4]) - 0.10), hub.z * 0.97)
	if id == "deuche":
		# volant d'origine plus au centre que le nôtre
		var k := deg_to_rad(18.0)
		for sg: float in [-1.0, 1.0]: _strip(Vector3(-0.378, 0.958, 0.184), Vector3(cos(k), sg * sin(k), 0), 0.16)
	else: _strip(hub, n, maxf(rad, 0.178))
	# i-Cockpit : petit volant bas, compteurs lus par-dessus la jante
	if id == "p5008": hub.y -= 0.055; eye.y = 1.345
	root = Node3D.new()
	c.body.add_child(root)
	for m: MeshInstance3D in SoftView._meshes(c):
		for s in m.mesh.get_surface_count():
			var g := m.get_surface_override_material(s) as StandardMaterial3D
			if g and g.resource_name == "ecran": g.albedo_color = Color(0.05, 0.10, 0.14); g.emission_energy_multiplier = 0.12
			if g and id == "c4" and g.resource_name == "Material_63926": g.albedo_color = Color(0.40, 0.40, 0.39)  # garniture de pavillon livrée orange
	var year: int = Market.YEAR.get(id, 2000)
	if id == "c4": Kit.add(root, Kit.box(Vector3(1.5, 0.012, 1.02), 0.005), Gfx.flat(Color(0.42, 0.42, 0.41), 0.95), Vector3(hub.x + 0.98, float(q[4]) + 0.012, 0))
	if id in ["p5008", "cmax2"]:
		# tablier entre planche de bord et pare-brise
		var hi := 1.085 if id == "p5008" else 1.045
		var cowl := Kit.add(root, Kit.box(Vector3(0.40, 0.008, 1.30), 0.003), Gfx.flat(Color(0.020, 0.021, 0.023), 0.8), Vector3(-1.01, (hi + 1.035) * 0.5, 0))
		cowl.rotation.z = -atan2(hi - 1.035, 0.40)
	if id == "p208": _shield(hub)
	if id in BARE: _board(hub, q[4], float(c.get_meta("width", 0.70)))
	wheel = Node3D.new()
	root.add_child(wheel)
	_rest = Basis(Vector3(0, 0, -1), n, -up)
	wheel.transform = Transform3D(_rest, hub)
	_make_wheel(rad, year, id)
	# colonne, commodos
	var blk := Gfx.flat(Color(0.022, 0.023, 0.025), 0.62)
	var col := Kit.add(root, Geo.cyl(0.043, 0.20, 24, 0.052), blk, hub - n * 0.135)
	col.basis = _rest
	for sg: float in [-1.0, 1.0]:
		var a := hub - n * 0.055
		Kit.add(root, Geo.tube([a, a + Vector3(0, 0.006, sg * 0.07), a + Vector3(-0.004, 0.018, sg * 0.135)], [0.0085, 0.0075, 0.010], 10), blk)
	_instruments(hub, n, up, year)
	if Gfx.level > 0: _mirror(q[3])
	_light = OmniLight3D.new()
	_light.position = eye + Vector3(-0.10, 0.02, -signf(hub.z) * 0.35)
	_light.omni_range = 1.7
	_light.light_energy = 0.55 if not night else 0.05
	_light.light_color = Color(0.86, 0.92, 1.0) if not night else Color(1.0, 0.75, 0.5)
	_light.light_specular = 0.2
	if Game.build.look.glow != "": _light.light_color = Color.html(Game.build.look.glow); _light.light_energy = 0.75 if not night else 0.30
	_light.light_cull_mask = LAYER
	_light.visible = false
	root.add_child(_light)
	for m: VisualInstance3D in c.find_children("*", "VisualInstance3D", true, false): if not m is Light3D: m.layers = LAYER

## Retire du modèle les triangles du volant d'origine.
func _strip(hub: Vector3, n: Vector3, rad: float) -> void:
	for m: MeshInstance3D in SoftView._meshes(car):
		var out := ArrayMesh.new()
		var cut := false
		var mats := []
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			var bad := PackedByteArray()
			bad.resize(v.size())
			var some := false
			for i in v.size():
				var p := m.transform * v[i] - hub
				if absf(p.x) > 0.3 or absf(p.z) > 0.3: continue
				var h := p.dot(n)
				if h > -0.075 and h < 0.10 and (p - n * h).length() < rad * 1.18: bad[i] = 1; some = true
			if some:
				var keep := PackedInt32Array()
				for i in range(0, ix.size(), 3):
					if bad[ix[i]] and bad[ix[i + 1]] and bad[ix[i + 2]]: continue
					keep.append(ix[i]); keep.append(ix[i + 1]); keep.append(ix[i + 2])
				if keep.size() < ix.size() and not keep.is_empty(): a[Mesh.ARRAY_INDEX] = keep; cut = true
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_material(s, m.mesh.surface_get_material(s))
			mats.append(m.get_surface_override_material(s))
		if not cut: continue
		m.mesh = out
		for s in mats.size(): m.set_surface_override_material(s, mats[s])

## Sépare le pare-brise d'un modèle à vitres peintes.
func _shield(hub: Vector3) -> void:
	for m: MeshInstance3D in SoftView._meshes(car):
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			var keep := PackedInt32Array()
			var cut := PackedInt32Array()
			for i in range(0, ix.size(), 3):
				var p := m.transform * v[ix[i]]
				var q := m.transform * v[ix[i + 1]]
				var r := m.transform * v[ix[i + 2]]
				var c := (p + q + r) / 3.0
				var n := (q - p).cross(r - p).normalized()
				var into := c.x > hub.x - 0.75 and c.x < hub.x + 0.36 and c.y > hub.y + 0.06 and c.y < 1.40 and absf(c.z) < 0.60 and absf(n.x) > 0.25 and absf(n.y) > 0.35
				for k in 3: (cut if into else keep).append(ix[i + k])
			if cut.is_empty() or keep.is_empty() or m.mesh.get_surface_count() > 3 and s > 3: continue
			var g := ArrayMesh.new()
			var b := a.duplicate()
			b[Mesh.ARRAY_INDEX] = cut
			g.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
			_glass = MeshInstance3D.new()
			_glass.mesh = g
			_glass.transform = m.transform
			var mats := []
			var out := ArrayMesh.new()
			for k in m.mesh.get_surface_count():
				var e: Array = m.mesh.surface_get_arrays(k)
				if k == s: e[Mesh.ARRAY_INDEX] = keep
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e)
				out.surface_set_material(k, m.mesh.surface_get_material(k))
				mats.append(m.get_surface_override_material(k))
			m.mesh = out
			for k in mats.size(): m.set_surface_override_material(k, mats[k])
			g.surface_set_material(0, mats[s])
			car.body.add_child(_glass)
			_glass.set_surface_override_material(0, mats[s])
			return

func _make_wheel(rad: float, year: int, id: String) -> void:
	var skin := Gfx.flat(Color(0.030, 0.030, 0.032), 0.55)
	var alu := Gfx.flat(Color(0.55, 0.56, 0.58), 0.35, 0.9)
	var hard := Gfx.flat(Color(0.020, 0.021, 0.023), 0.68)
	Kit.add(wheel, Geo.torus(rad, 0.0145 if year < 1990 else 0.0170, 72, 16), skin)
	if id == "deuche":
		# monobranche du quai de Javel, à deux tubes
		Kit.add(wheel, Geo.tube([Vector3(0.0, -0.05, 0.0), Vector3(0.02, -0.045, 0.08), Vector3(0.03, 0, rad)], 0.011, 12), hard)
		Kit.add(wheel, Geo.tube([Vector3(0.0, -0.05, 0.0), Vector3(-0.02, -0.045, 0.08), Vector3(-0.03, 0, rad)], 0.011, 12), hard)
		Kit.add(wheel, Geo.cyl(0.045, 0.05, 32, 0.036), hard, Vector3(0, -0.04, 0))
		return
	var sport := id in ["gt", "supercar", "roadster", "arriere", "drift", "rallye", "muscle"]
	var arms := [Vector2(-1, 0.10), Vector2(1, 0.10), Vector2(0, 1)] if sport or year > 2003 else [Vector2(-1, -0.16), Vector2(1, -0.16), Vector2(-0.72, 0.70), Vector2(0.72, 0.70)]
	for a: Vector2 in arms:
		var d := a.normalized()
		var e := Vector3(d.x, 0, d.y)
		var w := 0.030 if sport and year < 2003 else 0.040
		var arm := Kit.add(wheel, Kit.box(Vector3(w, 0.013, rad - 0.045), 0.005), alu if sport and year < 1999 else hard, e * (rad * 0.5 + 0.018) + Vector3(0, -0.016, 0))
		arm.rotation.y = atan2(e.x, e.z)
		arm.rotate_object_local(Vector3.RIGHT, -0.13)
		if year > 2003:
			# inserts satinés et touches
			var k := Kit.add(wheel, Kit.box(Vector3(w * 0.32, 0.004, rad * 0.42), 0.0015), alu, e * (rad * 0.62) + Vector3(0, -0.004, 0))
			k.rotation.y = atan2(e.x, e.z)
			if absf(d.x) > 0.5:
				for b in 3: Kit.add(wheel, Kit.box(Vector3(0.017, 0.005, 0.010), 0.002), Gfx.flat(Color(0.10, 0.105, 0.11), 0.4), Vector3(d.x * rad * 0.60, 0.002, -0.022 + b * 0.014 + d.y * rad * 0.6))
	if sport and year < 1996:
		Kit.add(wheel, Geo.cyl(0.040, 0.030, 40, 0.034), hard, Vector3(0, -0.012, 0))
		Kit.add(wheel, Geo.cyl(0.024, 0.006, 32), alu, Vector3(0, 0.005, 0))
		for k in 6: Kit.add(wheel, Geo.cyl(0.0032, 0.006, 6), alu, Vector3(cos(k * TAU / 6) * 0.034, 0.003, sin(k * TAU / 6) * 0.034))
	else:
		# coussin gonflable : dôme à coins ronds
		var w := 0.185 if year < 2008 else 0.155
		var pad := Kit.add(wheel, Geo.extr(Geo.rect(w, w * 0.80, 0.030, 8), 0.046, 0.014, 6), Gfx.flat(Color(0.026, 0.027, 0.029), 0.72), Vector3(0, -0.018, 0.006))
		pad.rotation.x = -PI / 2
		Kit.add(wheel, Geo.torus(0.0165, 0.0018, 40, 8), alu, Vector3(0, 0.0065, 0.004))

func _instruments(hub: Vector3, n: Vector3, up: Vector3, year: int) -> void:
	_dv = SubViewport.new()
	_dv.size = Vector2i(768, 288) * (1 if Gfx.level == 0 else 2)
	_dv.disable_3d = true
	_dv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(_dv)
	dash = Dash.new()
	_dv.size_2d_override = Vector2i(768, 288)
	_dv.size_2d_override_stretch = true
	dash.size = Vector2(768, 288)
	dash.year = year
	_dv.add_child(dash)
	# le combiné se pose juste devant la planche de bord du modèle, dans l'axe du regard au-dessus du moyeu
	var aim := hub - n * 0.20 + up * 0.095
	var dir := (aim - eye).normalized()
	var far := _hit(eye, dir)
	var d := clampf(far - 0.014, (aim - eye).length() - 0.10, (aim - eye).length() + 0.12)
	var at := eye + dir * d
	var w := 0.285 * d / 0.80
	var id: String = car.get_meta("car_id")
	var own := id in ["p5008", "cmax2"]        # le modèle a déjà son écran : on l'allume à sa place, en haut de planche sur la Peugeot
	if id in BARE: at = hub + Vector3(-0.130, 0.088, 0); w = 0.25
	if own: at = hub + (Vector3(-0.090, 0.186, 0) if id == "p5008" else Vector3(-0.090, 0.118, 0)); w = 0.262
	var quad := QuadMesh.new()
	quad.size = Vector2(w, w * 0.375)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _dv.get_texture()
	m.albedo_color = Color(0.75, 0.75, 0.75)
	var mi := Kit.add(root, quad, m, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = Basis(Vector3(0, 0, -1), up, n).orthonormalized()
	if own:
		quad.size = Vector2(w, w * 0.33)
		mi.basis = Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, -0.10)
		return
	# casquette
	var blk := Gfx.flat(Color(0.024, 0.025, 0.027), 0.78)
	var hood := Kit.add(root, Kit.box(Vector3(0.15, 0.012, w * 1.12), 0.005), blk, at + up * (w * 0.215) + n * 0.045)
	hood.rotation.z = -0.10
	for sg: float in [-1.0, 1.0]:
		var side := Kit.add(root, Kit.box(Vector3(0.12, w * 0.44, 0.012), 0.005), blk, at + Vector3(0, 0, sg * w * 0.555) + n * 0.030)
		side.rotation.z = -deg_to_rad(14.0)
	var back := Kit.add(root, Kit.box(Vector3(0.020, w * 0.44, w * 1.12), 0.006), blk, at - n * 0.014)
	back.basis = Basis(n, up, n.cross(up))

## Distance jusqu'à la planche de bord du modèle.
func _hit(from: Vector3, dir: Vector3) -> float:
	var best := 9.0
	for m: MeshInstance3D in SoftView._meshes(car):
		for s in m.mesh.get_surface_count():
			var g := m.get_surface_override_material(s) as StandardMaterial3D
			if g and g.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: continue
			var a := SoftView._arrays(m, s)
			var v: PackedVector3Array = a[0]
			var ix: PackedInt32Array = a[3]
			for i in range(0, ix.size(), 3):
				var p := v[ix[i]]
				if absf(p.z - from.z) > 1.2 or absf(p.x - from.x) > 1.8: continue
				var h = Geometry3D.ray_intersects_triangle(from, dir, p, v[ix[i + 1]], v[ix[i + 2]])
				if h != null: best = minf(best, from.distance_to(h))
	return best

## Planche de bord des modèles livrés sans habitacle.
func _board(hub: Vector3, roof: float, hw: float) -> void:
	var soft := Gfx.flat(Color(0.030, 0.031, 0.034), 0.85)
	var gloss := Gfx.flat(Color(0.012, 0.012, 0.014), 0.25)
	var y := hub.y
	var x := hub.x - 0.26
	Kit.add(root, Kit.box(Vector3(0.42, 0.26, hw * 2.0), 0.06), soft, Vector3(x - 0.10, y - 0.10, 0), Vector3(0, 0, -0.12))
	Kit.add(root, Kit.box(Vector3(0.60, 0.05, hw * 2.0), 0.02), soft, Vector3(x - 0.26, y + 0.035, 0), Vector3(0, 0, 0.05))
	Kit.add(root, Kit.box(Vector3(0.36, 0.34, 0.26), 0.04), soft, Vector3(x + 0.10, y - 0.24, 0), Vector3(0, 0, -0.35))
	Kit.add(root, Kit.box(Vector3(0.012, 0.12, 0.20), 0.004), gloss, Vector3(x + 0.13, y - 0.04, 0), Vector3(0, 0, -0.20))
	for z: float in [-0.52, -0.16, 0.16]: Kit.add(root, Kit.box(Vector3(0.012, 0.055, 0.12), 0.004), gloss, Vector3(x + 0.12, y + 0.0, z * hw / 0.6), Vector3(0, 0, -0.15))
	for sg: float in [-1.0, 1.0]:
		Kit.add(root, Kit.box(Vector3(1.10, 0.36, 0.05), 0.02), soft, Vector3(hub.x + 0.45, y - 0.14, sg * (hw + 0.02)))
		_ciel.append(Kit.add(root, Geo.tube([Vector3(hub.x - 0.62, y + 0.05, sg * hw), Vector3(hub.x - 0.22, (y + roof) * 0.5 + 0.06, sg * (hw - 0.05)), Vector3(hub.x + 0.20, roof - 0.01, sg * (hw - 0.13))], 0.034, 12), soft))
	_ciel.append(Kit.add(root, Kit.box(Vector3(1.3, 0.03, hw * 1.72), 0.012), Gfx.flat(Color(0.42, 0.42, 0.41), 0.95), Vector3(hub.x + 0.84, roof + 0.005, 0)))
	for z: float in [hub.z, -hub.z]:
		Kit.add(root, Kit.box(Vector3(0.50, 0.15, 0.48), 0.05), soft, Vector3(hub.x + 0.62, y - 0.42, z))
		Kit.add(root, Kit.box(Vector3(0.14, 0.60, 0.46), 0.05), soft, Vector3(hub.x + 0.93, y - 0.10, z), Vector3(0, 0, -0.25))

func _mirror(at: Vector3) -> void:
	_mv = SubViewport.new()
	_mv.size = [Vector2i(256, 72), Vector2i(384, 108), Vector2i(896, 252), Vector2i(1344, 378)][Gfx.level]
	_mv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mv.positional_shadow_atlas_size = 0
	root.add_child(_mv)
	_mc = Camera3D.new()
	_mc.fov = 13.5
	_mc.far = 600.0
	_mc.cull_mask = 0xFFFFF ^ LAYER
	_mv.add_child(_mc)
	_mir = Node3D.new()
	_mir.position = at
	root.add_child(_mir)
	# tourné vers l'œil du conducteur
	var to := (eye - at).normalized()
	var mid := (to + Vector3(1, 0.02, 0)).normalized()
	_mir.basis = Basis.looking_at(-mid)
	Kit.add(_mir, Kit.box(Vector3(0.244, 0.072, 0.024), 0.010), Gfx.flat(Color(0.018, 0.018, 0.02), 0.5), Vector3(0, 0, -0.013))
	Kit.add(_mir, Geo.tube([Vector3(0, 0.0, -0.02), Vector3(0, 0.045, -0.05), Vector3(0, 0.075, -0.055)], 0.008, 10), Gfx.flat(Color(0.018, 0.018, 0.02), 0.5))
	var q := QuadMesh.new()
	q.size = Vector2(-0.228, 0.060)      # largeur négative : image retournée, comme dans un miroir
	q.flip_faces = true
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _mv.get_texture()
	m.albedo_color = Color(0.82, 0.86, 0.88)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	Kit.add(_mir, q, m, Vector3(0, 0, 0.0005))

## inside : la caméra est dans l'habitacle, sinon les écrans ne sont pas redessinés.
func update(sim: CarSim, angle: float, inside: bool, dt: float) -> void:
	_turn = lerpf(_turn, angle * 14.5, clampf(dt * 25.0, 0.0, 1.0))
	wheel.basis = _rest * Basis(Vector3.UP, _turn)
	_light.visible = inside
	if _glass: _glass.visible = not inside
	for m: Node3D in _ciel: m.visible = inside
	dash.sim = sim
	if _mir: _mir.visible = inside or not Gfx.on
	if not inside or not dash.visible: return
	dash.tick(dt)
	_dv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_odd = not _odd
	if _mv and (_odd or Gfx.level > 2):
		var g := car.body.global_transform
		var b := g.basis.orthonormalized()
		_mc.look_at_from_position(g * Vector3(car.length * 0.5 + 0.15, _mir.position.y - 0.05, 0), g * Vector3(20, _mir.position.y - 0.75, 0), b.y)
		_mv.render_target_update_mode = SubViewport.UPDATE_ONCE
