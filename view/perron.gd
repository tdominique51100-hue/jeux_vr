class_name Perron
extends Node3D
## Devant chaque logement : porte d'entrée, porte de garage et pancarte, posées sur la vraie façade. Sert aussi à savoir si l'on est devant chez soi.
var spots := {}                 ## id -> {n, at: seuil sur le plan, gar: devant le garage, y}
var _night := false

static func tangent(id: String) -> Vector2: return Vector2(-Foyer.LIEUX[id].n.y, Foyer.LIEUX[id].n.x)
static func door(id: String) -> Vector2: return Foyer.LIEUX[id].q + tangent(id) * 2.3
static func gate(id: String) -> Vector2: return Foyer.LIEUX[id].q - tangent(id) * 1.1

func setup(when: String) -> void:
	_night = when in ["nuit", "soir"]
	for id: String in Foyer.LIEUX: _one(id)

func refresh(id: String) -> void:
	spots[id].n.queue_free()
	_one(id)

func _one(id: String) -> void:
	var l: Dictionary = Foyer.LIEUX[id]
	var q: Vector2 = l.q
	var n2: Vector2 = l.n
	var n := Node3D.new()
	add_child(n)
	var y := Relief.h(Ville.plan(q + n2 * 0.8)) + 0.11
	n.position = Vector3(q.x, y, q.y)
	n.rotation.y = atan2(n2.x, n2.y)            # z local vers la rue, x local = tangente
	var own := Foyer.owned(id)
	var tx := tangent(id).dot(Vector2(cos(n.rotation.y), -sin(n.rotation.y)))
	var xd := 2.3 * tx
	var xg := -1.1 * tx
	var add := func(c: Vector3, s: Vector3, m: Material) -> void:
		var b := BoxMesh.new(); b.size = s
		var k := MeshInstance3D.new(); k.mesh = b; k.material_override = m; k.position = c
		k.visibility_range_end = 260.0
		n.add_child(k)
	var pierre := Gfx.flat(Color(0.62, 0.58, 0.50), 0.85)
	var gris := Gfx.flat(Color(0.075, 0.085, 0.095), 0.45)
	var vert := Gfx.flat(Color(0.03, 0.10, 0.09), 0.28)
	var laiton := Gfx.flat(Color(0.75, 0.55, 0.25), 0.25, 1.0)
	# garage : encadrement de pierre, tablier à cassettes
	var gw := 2.9; var gh := 2.35
	for s: float in [-1.0, 1.0]: add.call(Vector3(xg + s * (gw * 0.5 + 0.10), gh * 0.5 - 0.3, 0.05), Vector3(0.20, gh + 0.6, 0.16), pierre)
	add.call(Vector3(xg, gh + 0.11, 0.06), Vector3(gw + 0.44, 0.22, 0.18), pierre)
	add.call(Vector3(xg, gh * 0.5 - 0.3, 0.02), Vector3(gw, gh + 0.6, 0.06), gris)
	for k in 5:
		for c in 4: add.call(Vector3(xg + (c - 1.5) * gw * 0.245, (k + 0.5) * gh / 5.0, 0.055), Vector3(gw * 0.215, gh / 5.0 - 0.11, 0.018), gris)
		add.call(Vector3(xg, k * gh / 5.0, 0.051), Vector3(gw, 0.008, 0.01), Gfx.flat(Color(0.01, 0.01, 0.01), 0.9))
	add.call(Vector3(xg, 0.55, 0.075), Vector3(0.14, 0.03, 0.03), laiton)
	# entrée : chambranle, imposte vitrée, heurtoir, marche, numéro
	for s: float in [-1.0, 1.0]: add.call(Vector3(xd + s * 0.60, 1.05, 0.05), Vector3(0.18, 2.9, 0.16), pierre)
	add.call(Vector3(xd, 2.58, 0.06), Vector3(1.44, 0.20, 0.18), pierre)
	add.call(Vector3(xd, 0.9, 0.03), Vector3(1.02, 2.4, 0.06), vert)
	for s: float in [-1.0, 1.0]:
		for z in [[0.48, 0.62], [1.42, 0.86]]: add.call(Vector3(xd + s * 0.24, z[0], 0.065), Vector3(0.38, z[1], 0.02), vert)
	add.call(Vector3(xd, 2.28, 0.05), Vector3(0.98, 0.34, 0.04), Logis._brille(Color(1.0, 0.72, 0.40), 2.2 if _night and own else 0.02) if own else Gfx.flat(Color(0.04, 0.05, 0.06), 0.06))
	add.call(Vector3(xd + 0.40, 1.02, 0.10), Vector3(0.05, 0.14, 0.05), laiton); add.call(Vector3(xd, 1.5, 0.09), Vector3(0.07, 0.10, 0.04), laiton)
	add.call(Vector3(xd, -0.14, 0.22), Vector3(1.30, 0.34, 0.44), pierre)
	# applique, allumée le soir quand c'est chez soi
	add.call(Vector3(xd - 0.92, 2.05, 0.12), Vector3(0.12, 0.26, 0.12), Logis._brille(Color(1.0, 0.75, 0.45), 4.0) if _night and own else Gfx.flat(Color(0.05, 0.05, 0.055), 0.4, 0.4))
	if _night and own:
		var o := OmniLight3D.new()
		o.position = Vector3(xd - 0.92, 2.0, 0.5); o.omni_range = 7.0; o.light_energy = 2.2; o.light_color = Color(1, 0.76, 0.48); n.add_child(o)
	# pancarte
	var px := xd + 1.12 if absf(xd + 1.12) < l.l * 0.5 else xd - 1.35
	if not own:
		add.call(Vector3(px, 2.15, 0.10), Vector3(0.92, 0.66, 0.04), Gfx.flat(Color(0.85, 0.10, 0.08), 0.5)); add.call(Vector3(px, 2.15, 0.123), Vector3(0.86, 0.60, 0.006), Gfx.flat(Color(0.93, 0.93, 0.92), 0.5))
		_txt(n, "À VENDRE", Vector3(px, 2.28, 0.13), 0.0030, Color(0.75, 0.06, 0.05)); _txt(n, UI.money(l.prix), Vector3(px, 2.09, 0.13), 0.0022, Color(0.08, 0.08, 0.09)); _txt(n, "%d m²  garage" % Foyer.plan_of(id).m2, Vector3(px, 1.95, 0.13), 0.0016, Color(0.2, 0.2, 0.22))
	else:
		add.call(Vector3(xd + 0.80, 1.62, 0.09), Vector3(0.22, 0.15, 0.015), laiton); _txt(n, "CHEZ TOI", Vector3(xd + 0.80, 1.62, 0.10), 0.0007, Color(0.06, 0.04, 0.02))
	spots[id] = {"n": n, "at": door(id) + n2 * 0.75, "gar": gate(id) + n2 * 2.6, "y": y}

func _txt(n: Node3D, t: String, p: Vector3, s: float, c: Color) -> void:
	var l := Label3D.new()
	l.text = t; l.position = p; l.pixel_size = s; l.font_size = 64; l.outline_size = 0; l.modulate = c
	l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	l.visibility_range_end = 90.0; l.double_sided = false
	n.add_child(l)

## Logement devant lequel on se tient ; r : portée.
func near(q: Vector2, y: float, car: bool) -> String:
	for id in spots:
		var s: Dictionary = spots[id]
		if absf(s.y - y) > 3.0: continue
		if car and (q.distance_to(s.gar) < 7.5 or q.distance_to(s.at) < 7.5) or not car and (q.distance_to(s.at) < 1.7 or q.distance_to(s.gar) < 3.2): return id
	return ""
