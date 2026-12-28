class_name EngineView
extends Node3D
## Moteur 3D construit à partir de sa fiche : cotes, bancs, ordre d'allumage et cinématique exacts,
## accessoires simplifiés. Chaque pièce démontable est un nœud de `parts`.
var spec: EngineSpec
var parts := {}            ## id -> Node3D
var dirs := {}             ## id -> direction d'éclaté
var home := {}             ## id -> position d'origine
var removed := {}          ## id -> avancement 0 à 1 de la dépose
var explode := 0.0
var xray := false
var highlight := ""
var _bank: Array[Node3D] = []
var _pist: Array = []      ## [piston, bielle, manivelle, éclair, soupapes, banc, came]
var _spin: Array = []      ## [nœud, axe, rapport]
var _shell: Array[MeshInstance3D] = []
var _ghost: StandardMaterial3D
var _hl: StandardMaterial3D
var _r := 0.04
var _rod := 0.14
var _fire := PackedFloat32Array()
var _last_hl := ""
var _rotors: Array = []
var length := 0.5
var deck := 0.2

func setup(s: EngineSpec) -> void:
	spec = s
	for c in get_children(): c.free()
	_ghost = StandardMaterial3D.new()
	_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost.albedo_color = Color(0.55, 0.75, 0.95, 0.13)
	_ghost.roughness = 0.1
	_ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hl = StandardMaterial3D.new()
	_hl.albedo_color = Color(1.0, 0.62, 0.08, 0.45)
	_hl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fire = s.firing_angles()
	if s.is_ev(): _build_ev()
	elif s.is_rotary(): _build_rotary()
	else: _build_piston()
	for id in Parts.list(s):
		if not parts.has(id): _part(id, Vector3(0, 0, 0.4))
	_details()
	var keep := []
	for e in _spin: keep.append(e[0])
	for p in _pist:
		keep.append(p[0]); keep.append(p[3])
		for v in p[4]: keep.append(v[0])
	for r in _rotors: keep.append(r[2])
	for id in parts:
		home[id] = (parts[id] as Node3D).position
		Kit.merge(parts[id], keep, _shell)
	for b in _bank: Kit.merge(b, keep, _shell)
	for p in _pist:
		Kit.merge(p[1], keep, _shell)
		Kit.merge(p[2], keep, _shell)
	Kit.merge(self, keep, _shell)

## Boulonnerie, colliers et faisceau électrique.
func _details() -> void:
	if spec.is_ev(): return
	var ac := _m("acier")
	var bolt := Kit.lathe([Vector2(0.0085, 0), Vector2(0.0085, 0.002), Vector2(0.0058, 0.002), Vector2(0.0058, 0.0075), Vector2(0, 0.0075)], 6)
	if parts.has("carter_huile") and not spec.is_rotary():
		var cw := maxf(_r * 3.8, spec.bore * 0.00135)
		var n := maxi(int(length / 0.055), 4)
		for i in n + 1:
			for sg: float in [-1.0, 1.0]:
				Kit.add(parts["carter_huile"], bolt, ac, Vector3(lerpf(-length * 0.47, length * 0.47, float(i) / n), -_r * 1.3 - 0.03, sg * cw * 0.525), Vector3(sg * PI / 2, 0, 0))
	if parts.has("couvre_culasse") and not spec.is_rotary():
		var hh := deck + (0.115 if spec.valvetrain == "DACT" else 0.08)
		for b in _bank:
			var ba := b.transform.basis
			for i in 5:
				for sg: float in [-1.0, 1.0]:
					Kit.add(parts["couvre_culasse"], bolt, ac, ba * Vector3(lerpf(-length * 0.44, length * 0.44, i / 4.0), hh + (0.052 if spec.valvetrain == "DACT" else 0.062), sg * spec.bore * 0.00118 * (0.52 if spec.valvetrain == "DACT" else 0.42)), b.rotation)
	if parts.has("distribution") and not spec.drive in ["courroie", "humide"]:
		for b in _bank:
			for i in 6:
				for sg: float in [-1.0, 1.0]:
					Kit.add(parts["distribution"], bolt, ac, b.transform.basis * Vector3(0, lerpf(0.03, deck + 0.08, i / 5.0), sg * spec.bore * 0.00057) + Vector3(-length * 0.5 - 0.037, 0, 0), Vector3(0, 0, PI / 2))
	# faisceau d'injection et d'allumage, avec une dérivation par cylindre
	if spec.has_ecu() and parts.has("injecteurs"):
		var h: Node3D = parts["injecteurs"]
		var y := deck + 0.15 if _bank.size() == 1 else (_bank[0].transform.basis * Vector3(0, deck + 0.13, 0)).y
		var z := -spec.bore * 0.0006
		if _bank.size() > 1: z = 0.10
		Kit.add(h, Kit.tube([Vector3(-length * 0.45, y, z), Vector3(-length * 0.1, y + 0.012, z - 0.006), Vector3(length * 0.2, y, z), Vector3(length * 0.48, y + 0.004, z), Vector3(length * 0.5 + 0.09, y - 0.08, z - 0.03), Vector3(length * 0.5 + 0.14, y - 0.25, z - 0.05)], 0.0095, 8), _m("noir"))
		for i in spec.cyl / _bank.size():
			var x := lerpf(-length * 0.42, length * 0.42, (i + 0.5) / float(spec.cyl / _bank.size()))
			Kit.add(h, Kit.tube([Vector3(x, y, z), Vector3(x + 0.01, y + 0.02, z + 0.02), Vector3(x + 0.012, y - 0.01, z + 0.045)], 0.0035, 6), _m("noir"))

func _part(id: String, dir: Vector3, pos := Vector3.ZERO) -> Node3D:
	if parts.has(id): return parts[id]
	var n := Node3D.new()
	n.name = id
	n.position = pos
	add_child(n)
	parts[id] = n
	dirs[id] = dir
	return n

func _has(id: String) -> bool: return Parts.exists(spec, id)
func _m(n: String) -> StandardMaterial3D: return Kit.mat(n)

func _body_mat() -> String:
	return "fonte" if spec.mass / maxf(spec.cc, 1.0) > 0.075 or spec.maker in ["Cummins"] else "alu"

func _cover_mat() -> Material:
	match spec.maker:
		"Honda": return _m("rouge") if spec.id != "h_b16" else _m("noir")
		"Ferrari", "Alfa Romeo": return _m("rouge") if spec.id != "a_bus" else _m("acier")
		"Subaru", "Mitsubishi": return _m("rouge") if spec.id == "i_4g63" else _m("noir")
		"Dodge": return _m("orange") if spec.id == "d_hel" else _m("rouge")
		"Ford-Cosworth": return _m("rouge")
		"Ford": return _m("bleu")
		"Volkswagen", "Peugeot", "PSA-BMW": return _m("noir")
		"Nissan": return _m("noir") if spec.id != "n_vr38" else _m("rouge")
		"Lancia": return _m("rouge")
	return _m("alu")

func _build_piston() -> void:
	var s := spec
	var bore := s.bore * 0.001
	var stroke := s.stroke * 0.001
	_r = stroke * 0.5
	_rod = stroke * 1.62
	deck = _r + _rod + bore * 0.42
	var nb := s.banks()
	var per := s.cyl / nb
	var pitch := bore * 1.13 + 0.002
	var narrow := s.layout == "V" and s.angle < 20.0
	if narrow:
		nb = 1; per = s.cyl; pitch = bore * 0.66
	if s.layout == "W": pitch = bore * 0.62
	if s.layout == "W": nb = 2; per = 8
	length = pitch * per + 0.03
	var x0 := -length * 0.5 + 0.015 + pitch * 0.5
	var ang := deg_to_rad(s.angle * 0.5) if s.layout in ["V", "W"] and not narrow else (PI * 0.5 if s.layout == "F" else 0.0)
	var body := _body_mat()
	var wide := bore * 1.32 if not (narrow or s.layout == "W") else bore * 1.95
	var low := Node3D.new()
	add_child(low)
	# carter moteur
	var cw := maxf(stroke * 1.9, bore * 1.35)
	_shell.append(Kit.add(low, Kit.box(Vector3(length, _r * 2.6, cw), 0.012), _m(body), Vector3(0, 0, 0)))
	for i in per + 1:
		_shell.append(Kit.add(low, Kit.box(Vector3(0.008, _r * 2.2, cw + 0.012), 0.003), _m(body), Vector3(-length * 0.5 + 0.008 + (length - 0.016) * i / per, 0, 0)))
	# volant moteur et poulie
	var fly := Kit.add(self, Kit.cyl(stroke * 1.55 + 0.05, 0.022, 40), _m("acier"), Vector3(length * 0.5 + 0.03, 0, 0), Vector3(0, 0, PI / 2))
	_spin.append([fly, 1.0])
	var ringg := Kit.add(self, Kit.cyl(stroke * 1.55 + 0.056, 0.01, 60), _m("fonte"), Vector3(length * 0.5 + 0.03, 0, 0), Vector3(0, 0, PI / 2))
	_spin.append([ringg, 1.0])
	var head_h := 0.115 if s.valvetrain == "DACT" else (0.09 if s.valvetrain == "SACT" else 0.075)
	if s.cooling == "air": head_h *= 0.9
	var bank_n: Array[Node3D] = []
	for bk in nb:
		var node := Node3D.new()
		node.rotation.x = (ang if bk == 0 else -ang) if nb > 1 else 0.0
		add_child(node)
		bank_n.append(node)
	_bank = bank_n
	var head := _part("culasse", Vector3(0, 0.42, 0)) if _has("culasse") else Node3D.new()
	if not head.is_inside_tree() and head.get_parent() == null: add_child(head)
	var gasket := _part("joint_culasse", Vector3(0, 0.22, 0)) if _has("joint_culasse") else null
	var cover := _part("couvre_culasse", Vector3(0, 0.62, 0))
	var cache := _part("cache", Vector3(0, 0.95, 0))
	var intake := _part("admission", Vector3(0, 0.30, -0.38 if nb == 1 else 0.0) + (Vector3(0, 0.45, 0) if nb > 1 else Vector3.ZERO))
	var exh := _part("echappement", Vector3(0, -0.05, 0.55 if nb == 1 else 0.0) + (Vector3(0, -0.45, 0) if nb > 1 else Vector3.ZERO))
	var pist := _part("pistons", Vector3(0, 0, 0))
	var bear := _part("coussinets", Vector3(0, -0.25, 0))
	var sump := _part("carter_huile", Vector3(0, -0.4, 0))
	Kit.add(sump, Kit.box(Vector3(length * 0.98, 0.05, cw * 1.05), 0.008), _m("alu"), Vector3(0, -_r * 1.3 - 0.028, 0))
	Kit.add(sump, Kit.box(Vector3(length * 0.55, 0.075, cw * 0.85), 0.02), _m("fonte"), Vector3(length * 0.16, -_r * 1.3 - 0.085, 0))
	var filt := Kit.add(sump, Kit.cyl(0.036, 0.085), _m("blanc"), Vector3(-length * 0.2, -_r * 1.2, cw * 0.5 + 0.045), Vector3(PI / 2, 0, 0))
	filt.name = "filtre"
	var pump := _part("pompe_huile", Vector3(-0.2, -0.3, 0))
	Kit.add(pump, Kit.cyl(0.042, 0.035), _m("acier"), Vector3(-length * 0.38, -_r * 1.0, 0), Vector3(0, 0, PI / 2))
	var plugs := _part("bougies", Vector3(0, 0.55, 0)) if _has("bougies") else (_part("bougies_prechauffage", Vector3(0, 0.55, 0.15)) if _has("bougies_prechauffage") else null)
	var coils := _part("bobines", Vector3(0, 0.75, 0)) if _has("bobines") else null
	var injs := _part("injecteurs", Vector3(0, 0.45, -0.25)) if _has("injecteurs") else null
	var runners: Array = []
	for bk in nb:
		var node := bank_n[bk]
		var bas := node.transform.basis
		var side := 1.0 if bk == 0 else -1.0
		# côté échappement : vers l'extérieur du V
		var out_z := 1.0 if nb == 1 else side
		var y0 := _r * 0.9
		var cylb := Kit.add(node, Kit.box(Vector3(length, deck - y0, wide), 0.01), _m(body), Vector3(0, (deck + y0) * 0.5, 0))
		_shell.append(cylb)
		if s.cooling == "air":
			for k in 9: _shell.append(Kit.add(node, Kit.box(Vector3(length + 0.012, 0.004, wide + 0.05), 0.001), _m("alu"), Vector3(0, lerpf(y0 + 0.03, deck - 0.004, k / 8.0), 0)))
		else:
			for k in 3: _shell.append(Kit.add(node, Kit.box(Vector3(length + 0.004, 0.007, wide + 0.012), 0.002), _m(body), Vector3(0, lerpf(y0 + 0.02, deck - 0.02, k / 2.0), 0)))
		if gasket: Kit.add(gasket, Kit.box(Vector3(length, 0.003, wide * 0.99), 0.0008), _m("cuivre"), bas * Vector3(0, deck + 0.001, 0), node.rotation)
		_shell.append(Kit.add(head, Kit.box(Vector3(length, head_h, wide * 1.08), 0.01), _m("alu"), bas * Vector3(0, deck + 0.003 + head_h * 0.5, 0), node.rotation))
		for k in per * 2: _shell.append(Kit.add(head, Kit.cyl(0.006, 0.012, 6), _m("acier"), bas * Vector3(-length * 0.5 + 0.02 + (length - 0.04) * k / maxf(per * 2 - 1, 1), deck + head_h * 0.55, wide * 0.55 * out_z), node.rotation + Vector3(PI / 2, 0, 0)))
		var ytop := deck + head_h
		var dual := s.valvetrain == "DACT"
		var cm := _cover_mat()
		if dual:
			for sg: float in [-1.0, 1.0]:
				_shell.append(Kit.add(cover, Kit.box(Vector3(length * 0.98, 0.052, wide * 0.44), 0.018), cm, bas * Vector3(0, ytop + 0.026, sg * wide * 0.29), node.rotation))
			_shell.append(Kit.add(cover, Kit.box(Vector3(length * 0.96, 0.03, wide * 0.3), 0.006), cm, bas * Vector3(0, ytop + 0.015, 0), node.rotation))
		else:
			_shell.append(Kit.add(cover, Kit.box(Vector3(length * 0.97, 0.062, wide * 0.8), 0.02), cm, bas * Vector3(0, ytop + 0.031, 0), node.rotation))
		if bk == 0: Kit.add(cover, Kit.cyl(0.022, 0.02, 16), _m("noir"), bas * Vector3(length * 0.36, ytop + 0.062, wide * 0.28), node.rotation)
		var txt := TextMesh.new()
		txt.text = s.maker.to_upper()
		txt.font_size = 16
		txt.pixel_size = minf(length * 0.75 / maxf(txt.text.length() * 10.0, 1.0), 0.0028)
		txt.depth = 0.003
		Kit.add(cover, txt, _m("acier" if cm != _m("acier") and cm != _m("alu") else "noir"), bas * Vector3(0, ytop + (0.055 if dual else 0.064), wide * (0.29 if dual else 0.0)), node.rotation + Vector3(-PI / 2, 0, 0))
		# arbres à cames
		var cams: Array = []
		for sg: float in ([-1.0, 1.0] if dual else [0.0]):
			if s.valvetrain == "Culbuté": continue
			var ca := Kit.add(node, Kit.cyl(0.011, length * 0.96, 10), _m("acier"), Vector3(0, deck + head_h * 0.86, sg * wide * 0.29), Vector3(0, 0, PI / 2))
			for k in per:
				var lob := Kit.add(ca, Kit.box(Vector3(0.026, 0.012, 0.040), 0.005), _m("acier"), Vector3(0, -(x0 + pitch * k), 0))
				lob.rotation.y = deg_to_rad(_fire[mini(k, s.cyl - 1)] * 0.5)
			_spin.append([ca, 0.5])
			cams.append(ca)
		for k in per:
			var c := _cyl_at(bk, k, nb, per)
			var x := x0 + pitch * k + (0.009 * side if nb > 1 else 0.0)
			var zoff := 0.0
			if narrow: zoff = bore * 0.24 * (1.0 if k % 2 == 0 else -1.0)
			if s.layout == "W": zoff = bore * 0.24 * (1.0 if k % 2 == 0 else -1.0)
			var g := Node3D.new()
			g.position = Vector3(x, 0, zoff)
			node.add_child(g)
			_make_piston(g, c, bore, pist, bear)
			var top := Vector3(x, deck + head_h, zoff)
			if plugs: Kit.add(plugs, Kit.lathe([Vector2(0.0, -0.05), Vector2(0.006, -0.05), Vector2(0.006, -0.02), Vector2(0.011, -0.02), Vector2(0.011, -0.004), Vector2(0.007, 0.0), Vector2(0.006, 0.03), Vector2(0.0, 0.032)], 10), _m("blanc") if _has("bougies") else _m("acier"), bas * (top + Vector3(0, -0.01, 0)), node.rotation)
			if coils:
				Kit.add(coils, Kit.box(Vector3(0.03, 0.05, 0.044), 0.006), _m("noir"), bas * (top + Vector3(0, 0.05, 0)), node.rotation)
			var iz := -out_z * wide * 0.55
			if injs: Kit.add(injs, Kit.cyl(0.009, 0.07, 10), _m("vert" if s.year0 < 2000 else "noir"), bas * Vector3(x, deck + head_h * 0.75, iz * 1.12), node.rotation + Vector3(-0.7 * out_z, 0, 0))
			var port_i := bas * Vector3(x, deck + head_h * 0.45, iz)
			var port_e := bas * Vector3(x, deck + head_h * 0.4, out_z * wide * 0.54)
			runners.append([port_i, bas, bk, x, out_z])
			var rad := clampf(bore * 0.21, 0.014, 0.026)
			var ex_mat := _m("rouille" if s.year0 < 2000 and not s.maker in ["Ferrari", "Honda", "BMW-McLaren", "Lexus"] else "inox")
			var dn := (bas * Vector3(0, -0.12, out_z * 0.10))
			var colx := lerpf(x, length * 0.12, 0.62)
			var o1 := port_e + bas * Vector3(0, 0.0, out_z * 0.055)
			var end := Vector3(colx, port_e.y - (0.17 if nb == 1 else 0.10), port_e.z + out_z * (0.095 if nb == 1 else 0.045))
			if s.layout == "F": end = Vector3(colx, port_e.y - 0.13, port_e.z - out_z * 0.05)
			Kit.add(exh, Kit.tube([port_e, o1, (o1 + end) * 0.5 + dn * 0.25, end], rad, 9), ex_mat)
			Kit.add(exh, Kit.box(Vector3(rad * 3.0, rad * 3.0, 0.008), 0.002), _m("acier"), port_e, node.rotation)
			if k == per - 1: Kit.add(exh, Kit.tube([end + Vector3(-0.05, 0, 0), end + Vector3(0.05, -0.02, 0), end + Vector3(0.12, -0.10, 0)], rad * 1.5, 10), ex_mat)
	_build_intake(intake, injs, runners, nb, wide, head_h)
	if s.is_boosted(): _build_boost(nb, wide, head_h, runners)
	_accessories(nb, wide, head_h, cw)
	if s.year0 >= 1996 and s.hp > 60 and nb == 1:
		var cb := Kit.add(cache, Kit.box(Vector3(length * 0.92, 0.022, wide * 0.95), 0.01), _m("plastique"), Vector3(0, deck + head_h + 0.105, 0))
		cb.name = "capot"
		var tx := TextMesh.new()
		tx.text = s.name.left(16)
		tx.font_size = 16; tx.pixel_size = minf(length * 0.8 / (tx.text.length() * 10.0), 0.0025); tx.depth = 0.003
		Kit.add(cache, tx, _m("acier"), Vector3(0, deck + head_h + 0.117, 0), Vector3(-PI / 2, 0, 0))
	elif s.year0 >= 1996 and nb > 1 and s.layout != "F":
		var y := (bank_n[0].transform.basis * Vector3(0, deck + head_h, 0)).y
		Kit.add(cache, Kit.box(Vector3(length * 0.7, 0.025, 0.24), 0.012), _m("plastique"), Vector3(0, y + 0.19, 0))
		var tx := TextMesh.new()
		tx.text = s.name.left(16)
		tx.font_size = 16; tx.pixel_size = minf(length * 0.6 / (tx.text.length() * 10.0), 0.003); tx.depth = 0.003
		Kit.add(cache, tx, _m("acier"), Vector3(0, y + 0.204, 0), Vector3(-PI / 2, 0, 0))
	else:
		# filtre à air rond des moteurs anciens
		var y2 := (bank_n[0].transform.basis * Vector3(0, deck + head_h, 0)).y + (0.10 if nb == 1 else 0.17)
		if s.feed == "carbu" or s.valvetrain == "Culbuté":
			Kit.add(cache, Kit.cyl(minf(0.15, length * 0.4), 0.05, 32), _m("noir"), Vector3(0, y2 + 0.05, 0))
			Kit.add(cache, Kit.cyl(0.012, 0.02, 8), _m("acier"), Vector3(0, y2 + 0.085, 0))
		else: Kit.add(cache, Kit.box(Vector3(length * 0.8, 0.008, 0.05), 0.003), _m("noir"), Vector3(0, y2 - 0.02, 0))

func _cyl_at(bk: int, k: int, nb: int, per: int) -> int:
	if spec.layout == "W": return bk * 8 + k
	if nb == 1: return k
	if spec.odd_even: return k * nb + bk
	return bk * per + k

func _make_piston(g: Node3D, c: int, bore: float, pist: Node3D, bear: Node3D) -> void:
	var r := bore * 0.5 * 0.97
	var hh := bore * 0.62
	var pr := [Vector2(0, hh * 0.45), Vector2(r * 0.96, hh * 0.45), Vector2(r, hh * 0.40)]
	for k in 3:
		var y := hh * (0.30 - k * 0.11)
		pr.append_array([Vector2(r, y + 0.002), Vector2(r * 0.93, y + 0.002), Vector2(r * 0.93, y - 0.002), Vector2(r, y - 0.002)])
	pr.append_array([Vector2(r, -hh * 0.5), Vector2(r * 0.85, -hh * 0.5), Vector2(0.0, -hh * 0.1)])
	pr.reverse()
	var p := Kit.add(g, Kit.lathe(pr, 24), _m("piston"))
	var rod := Node3D.new()
	g.add_child(rod)
	Kit.add(rod, Kit.box(Vector3(0.014, _rod * 0.82, bore * 0.20), 0.004), _m("acier"), Vector3(0, _rod * 0.5, 0))
	Kit.add(rod, Kit.cyl(_r * 0.62, 0.02, 20), _m("acier"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	Kit.add(rod, Kit.cyl(bore * 0.17, 0.022, 14), _m("acier"), Vector3(0, _rod, 0), Vector3(0, 0, PI / 2))
	Kit.add(rod, Kit.cyl(_r * 0.52, 0.0215, 20), _m("cuivre"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	var throw_n := Node3D.new()
	g.add_child(throw_n)
	Kit.add(throw_n, Kit.cyl(_r * 0.48, 0.034, 16), _m("acier"), Vector3(0, _r, 0), Vector3(0, 0, PI / 2))
	for sg: float in [-1.0, 1.0]:
		Kit.add(throw_n, Kit.box(Vector3(0.010, _r * 2.1, _r * 1.0), 0.004), _m("fonte"), Vector3(sg * 0.019, _r * 0.3, 0))
		Kit.add(throw_n, Kit.cyl(_r * 0.95, 0.010, 20), _m("fonte"), Vector3(sg * 0.019, -_r * 0.38, 0), Vector3(0, 0, PI / 2))
	Kit.add(throw_n, Kit.cyl(_r * 0.55, minf(bore, 0.075), 16), _m("acier"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	var fl := Kit.add(g, Kit.cyl(bore * 0.40, 0.02, 16), Kit.glow(Color(1.0, 0.55, 0.12), 3.0), Vector3(0, deck - 0.012, 0))
	fl.visible = false
	var valves: Array = []
	if spec.valvetrain != "Lumières":
		for sg: float in [-1.0, 1.0]:
			for q: float in ([-0.22, 0.22] if spec.valves >= 4 else [0.0]):
				var v := Kit.add(g, Kit.lathe([Vector2(0, 0), Vector2(bore * 0.17, 0), Vector2(bore * 0.17, 0.003), Vector2(0.004, 0.018), Vector2(0.004, 0.09), Vector2(0, 0.09)], 12), _m("acier"), Vector3(bore * q, deck, sg * bore * 0.23), Vector3(sg * 0.18, 0, 0))
				valves.append([v, sg])
	_pist.append([p, rod, throw_n, fl, valves, c])

func _build_intake(intake: Node3D, injs: Node3D, runners: Array, nb: int, wide: float, head_h: float) -> void:
	var s := spec
	var bore := s.bore * 0.001
	var rad := clampf(bore * 0.22, 0.014, 0.027)
	var mt := _m("plastique" if s.year0 >= 1998 and s.hp < 330 else "alu")
	var thr := _part("papillon", Vector3(-0.35, 0.2, -0.2)) if _has("papillon") else null
	var maf := _part("debitmetre", Vector3(-0.6, 0.15, -0.25)) if _has("debitmetre") else null
	var ral := _part("ralenti", Vector3(-0.3, 0.35, -0.3)) if _has("ralenti") else null
	var tb := Vector3.ZERO
	if nb == 1:
		var y := deck + head_h * 0.6
		var z := -(wide * 0.55 + 0.17)
		if s.feed == "carbu": z = -(wide * 0.55 + 0.10)
		for r in runners:
			var p: Vector3 = r[0]
			Kit.add(intake, Kit.tube([p, p + Vector3(0, 0.02, -0.06), Vector3(p.x, y + 0.06, z + 0.03), Vector3(p.x, y + 0.02, z)], rad, 9), mt)
		if s.feed != "carbu" or s.has_turbo(): Kit.add(intake, Kit.box(Vector3(length * 0.94, 0.095, 0.095), 0.035), mt, Vector3(0, y, z))
		tb = Vector3(-length * 0.5 - 0.02, y, z)
		if injs: Kit.add(injs, Kit.cyl(0.009, length * 0.9, 10), _m("acier"), Vector3(0, deck + head_h * 0.98, -(wide * 0.55 + 0.055)), Vector3(0, 0, PI / 2))
	elif s.layout == "F":
		var y := deck * 0.95
		Kit.add(intake, Kit.box(Vector3(length * 0.75, 0.08, 0.2), 0.03), mt, Vector3(0, y, 0))
		for r in runners:
			var p: Vector3 = r[0]
			Kit.add(intake, Kit.tube([p, p + Vector3(0, 0.06, 0), Vector3(p.x, y, p.z * 0.5), Vector3(p.x * 0.8, y, 0.06 * signf(p.z))], rad, 9), mt)
		tb = Vector3(-length * 0.42, y, 0)
	else:
		var y: float = runners[0][0].y + 0.13
		Kit.add(intake, Kit.box(Vector3(length * 0.86, 0.085, 0.16), 0.03), mt, Vector3(0, y, 0))
		for r in runners:
			var p: Vector3 = r[0]
			var sg := signf(p.z) if absf(p.z) > 0.001 else (1.0 if r[2] == 0 else -1.0)
			Kit.add(intake, Kit.tube([p, p + Vector3(0, 0.05, -0.01 * sg), Vector3(p.x, y - 0.01, sg * 0.10), Vector3(p.x, y, sg * 0.05)], rad, 9), mt)
		tb = Vector3(-length * 0.43 - 0.02, y, 0)
		if injs:
			for sg: float in [-1.0, 1.0]: Kit.add(injs, Kit.cyl(0.009, length * 0.85, 10), _m("acier"), Vector3(0, y - 0.03, sg * 0.13), Vector3(0, 0, PI / 2))
	if _has("carburateur"):
		var ca := _part("carburateur", Vector3(0, 0.5, -0.3))
		var cp := Vector3(0, deck + head_h * 0.6 + 0.09, -(wide * 0.55 + 0.10)) if nb == 1 else Vector3(0, deck * 0.95 + 0.10, 0)
		Kit.add(ca, Kit.box(Vector3(0.085, 0.09, 0.075), 0.012), _m("alu"), cp)
		Kit.add(ca, Kit.cyl(0.032, 0.05, 20), _m("or"), cp + Vector3(0, 0.065, 0))
		Kit.add(ca, Kit.box(Vector3(0.05, 0.05, 0.05), 0.01), _m("or"), cp + Vector3(0.06, 0.0, 0))
	if thr:
		Kit.add(thr, Kit.cyl(0.036, 0.055, 24), _m("alu"), tb + Vector3(-0.02, 0, 0), Vector3(0, 0, PI / 2))
		Kit.add(thr, Kit.box(Vector3(0.04, 0.06, 0.05), 0.01), _m("noir"), tb + Vector3(-0.02, 0.04, 0.04))
	if ral: Kit.add(ral, Kit.cyl(0.016, 0.07, 14), _m("acier"), tb + Vector3(0.05, 0.075, 0), Vector3(0, 0, PI / 2))
	if maf:
		Kit.add(maf, Kit.cyl(0.036, 0.09, 24), _m("noir"), tb + Vector3(-0.16, 0, 0), Vector3(0, 0, PI / 2))
		Kit.add(maf, Kit.box(Vector3(0.03, 0.03, 0.03), 0.005), _m("blanc"), tb + Vector3(-0.16, 0.045, 0))
		Kit.add(maf, Kit.tube([tb + Vector3(-0.05, 0, 0), tb + Vector3(-0.12, 0, 0)], 0.034, 12), _m("caoutchouc"))
		Kit.add(maf, Kit.cyl(0.062, 0.12, 24, 0.045), _m("rouge" if s.hp > 250 else "noir"), tb + Vector3(-0.27, 0, 0), Vector3(0, 0, -PI / 2))

func _turbo(n: Node3D, p: Vector3, size: float) -> void:
	Kit.add(n, Kit.torus(0.042 * size, 0.021 * size), _m("rouille"), p + Vector3(0.05 * size, 0, 0), Vector3(0, 0, PI / 2))
	Kit.add(n, Kit.torus(0.044 * size, 0.022 * size), _m("alu"), p + Vector3(-0.05 * size, 0, 0), Vector3(0, 0, PI / 2))
	Kit.add(n, Kit.cyl(0.03 * size, 0.1 * size, 18), _m("fonte"), p, Vector3(0, 0, PI / 2))
	Kit.add(n, Kit.cyl(0.028 * size, 0.06 * size, 20), _m("alu"), p + Vector3(-0.09 * size, 0, 0), Vector3(0, 0, PI / 2))
	Kit.add(n, Kit.cyl(0.028 * size, 0.05 * size, 20), _m("rouille"), p + Vector3(0.09 * size, 0, 0), Vector3(0, 0, PI / 2))
	var w := Kit.add(n, Kit.box(Vector3(0.004, 0.044 * size, 0.012 * size), 0.001), _m("acier"), p + Vector3(-0.122 * size, 0, 0))
	_spin.append([w, 7.0])

func _build_boost(nb: int, wide: float, head_h: float, _runners: Array) -> void:
	var s := spec
	if s.induction == "compresseur":
		var y := deck * cos(deg_to_rad(s.angle * 0.5)) + 0.22
		var n := parts["admission"] as Node3D
		Kit.add(n, Kit.box(Vector3(length * 0.72, 0.12, 0.2), 0.04), _m("noir"), Vector3(0, y + 0.02, 0))
		for k in 7: Kit.add(n, Kit.box(Vector3(0.008, 0.13, 0.205), 0.002), _m("alu"), Vector3(-length * 0.3 + k * length * 0.1, y + 0.02, 0))
		var pu := Kit.add(n, Kit.cyl(0.045, 0.04, 28), _m("acier"), Vector3(-length * 0.5 - 0.05, y, 0), Vector3(0, 0, PI / 2))
		_spin.append([pu, 2.4])
		return
	var t := _part("turbo", Vector3(0.1, -0.1, 0.85))
	var wg := _part("wastegate", Vector3(0.3, 0.05, 1.05))
	var hose := _part("durite_turbo", Vector3(-0.45, 0.1, 0.65))
	var size := clampf(0.75 + s.hp / float(maxi(nb, 1)) / 500.0, 0.8, 1.35)
	var twin := s.induction == "biturbo"
	var spots: Array = []
	if nb == 1:
		var z := wide * 0.54 + 0.19
		var y := deck - 0.10
		if twin: spots = [Vector3(-length * 0.22, y, z), Vector3(length * 0.24, y, z)]
		else: spots = [Vector3(length * 0.12, y, z)]
	else:
		var e := _bank[0].transform.basis * Vector3(0, deck * 0.65, wide * 0.54)
		spots = [Vector3(length * 0.25, e.y - 0.11, absf(e.z) + 0.11)]
		if twin: spots.append(Vector3(length * 0.25, e.y - 0.11, -absf(e.z) - 0.11))
		if s.layout == "W": spots.append_array([Vector3(-length * 0.3, e.y - 0.11, absf(e.z) + 0.11), Vector3(-length * 0.3, e.y - 0.11, -absf(e.z) - 0.11)])
		if s.layout == "F" and not twin: spots = [Vector3(length * 0.35, deck * 0.95 + 0.05, -0.19)]
	for p: Vector3 in spots:
		_turbo(t, p, size)
		var sg := signf(p.z)
		Kit.add(wg, Kit.cyl(0.024, 0.05, 18), _m("or"), p + Vector3(-0.02, 0.085 * size, 0.03 * sg))
		Kit.add(wg, Kit.cyl(0.003, 0.09, 8), _m("acier"), p + Vector3(0.03, 0.07 * size, 0.04 * sg), Vector3(0, 0, PI / 2))
		Kit.add(hose, Kit.tube([p + Vector3(-0.05 * size, 0.045, 0.0), p + Vector3(-0.12, 0.09, 0.05 * sg), Vector3(-length * 0.5 - 0.10, p.y + 0.04, p.z), Vector3(-length * 0.5 - 0.17, p.y + 0.02, p.z * 0.4)], 0.027 * size, 12), _m("bleu" if s.hp > 250 else "caoutchouc"))

func _accessories(nb: int, wide: float, head_h: float, cw: float) -> void:
	var s := spec
	var fx_ := -length * 0.5
	var topy := deck + head_h if nb == 1 else (_bank[0].transform.basis * Vector3(0, deck + head_h, 0)).y
	var sidez := cw * 0.5 + 0.075
	# distribution
	if _has("distribution"):
		var d := _part("distribution", Vector3(-0.5, 0.1, 0))
		for bk in _bank.size():
			var ba := _bank[bk].transform.basis
			var h := deck + head_h * 0.9
			if s.drive in ["courroie", "humide"]:
				for sg: float in ([-1.0, 1.0] if s.valvetrain == "DACT" else [0.0]):
					var pu := Kit.add(d, Kit.cyl(0.05, 0.022, 32), _m("acier"), ba * Vector3(0, h, sg * wide * 0.29) + Vector3(fx_ - 0.018, 0, 0), Vector3(0, 0, PI / 2))
					_spin.append([pu, 0.5])
				for sg: float in [-1.0, 1.0]:
					var a := ba * Vector3(0, h, sg * (wide * (0.29 if s.valvetrain == "DACT" else 0.0) + 0.05))
					var b := Vector3(0, 0, 0) + ba * Vector3(0, 0, sg * 0.03)
					var mid := (a + b) * 0.5
					var bl := Kit.add(d, Kit.box(Vector3(0.02, (a - b).length(), 0.004), 0.001), _m("caoutchouc"), mid + Vector3(fx_ - 0.018, 0, 0))
					bl.rotation.x = atan2((a - b).z, (a - b).y)
			else:
				_shell.append(Kit.add(d, Kit.box(Vector3(0.035, deck + head_h * 0.9, wide * 0.95), 0.012), _m("alu"), ba * Vector3(0, (deck + head_h) * 0.5, 0) + Vector3(fx_ - 0.02, 0, 0), _bank[bk].rotation))
	if _has("vvt"):
		var v := _part("vvt", Vector3(-0.65, 0.35, 0))
		for bk in _bank.size():
			var ba := _bank[bk].transform.basis
			Kit.add(v, Kit.cyl(0.036, 0.026, 28), _m("or"), ba * Vector3(0, deck + head_h * 0.86, -wide * 0.29) + Vector3(fx_ - 0.05, 0, 0), Vector3(0, 0, PI / 2))
	# façade accessoires
	var crank_p := Vector3(fx_ - 0.062, 0, 0)
	var damper := Kit.add(self, Kit.cyl(0.068, 0.034, 32), _m("fonte"), crank_p, Vector3(0, 0, PI / 2))
	_spin.append([damper, 1.0])
	var alt_p := Vector3(fx_ + 0.06, _r * 1.4 + 0.05, sidez + 0.035)
	var alt := _part("alternateur", Vector3(-0.25, 0.05, 0.5))
	Kit.add(alt, Kit.cyl(0.062, 0.10, 28), _m("alu"), alt_p, Vector3(0, 0, PI / 2))
	for k in 6:
		var an := TAU * k / 6
		Kit.add(alt, Kit.box(Vector3(0.102, 0.016, 0.006), 0.002), _m("noir"), alt_p + Vector3(0, cos(an), sin(an)) * 0.058, Vector3(an, 0, 0))
	var ap := Kit.add(alt, Kit.cyl(0.028, 0.03, 20), _m("acier"), Vector3(crank_p.x, alt_p.y, alt_p.z), Vector3(0, 0, PI / 2))
	_spin.append([ap, 2.4])
	var wp_p := Vector3(crank_p.x, minf(deck * 0.6, 0.18), 0.0 if nb == 1 else 0.0)
	if _has("pompe_eau"):
		var wp := _part("pompe_eau", Vector3(-0.4, -0.05, -0.2))
		Kit.add(wp, Kit.cyl(0.05, 0.035, 24), _m("alu"), wp_p + Vector3(0.025, 0, 0), Vector3(0, 0, PI / 2))
		var pu := Kit.add(wp, Kit.cyl(0.046, 0.022, 28), _m("acier"), wp_p, Vector3(0, 0, PI / 2))
		_spin.append([pu, 1.3])
	var belt := _part("courroie_acc", Vector3(-0.75, 0, 0))
	var bp := [[crank_p, 0.069], [Vector3(crank_p.x, alt_p.y, alt_p.z), 0.029], [wp_p, 0.047]]
	for i in 3:
		var p1: Vector3 = bp[i][0]
		var p2: Vector3 = bp[(i + 1) % 3][0]
		var dd := (p2 - p1).normalized()
		var nn := Vector3(0, -dd.z, dd.y) * -1.0
		var cen: Vector3 = (crank_p + wp_p + Vector3(crank_p.x, alt_p.y, alt_p.z)) / 3.0
		if nn.dot((p1 + p2) * 0.5 - cen) < 0.0: nn = -nn
		var q1: Vector3 = p1 + nn * (bp[i][1] as float)
		var q2: Vector3 = p2 + nn * (bp[(i + 1) % 3][1] as float)
		var bl := Kit.add(belt, Kit.box(Vector3(0.018, (q2 - q1).length() + 0.01, 0.004), 0.001), _m("caoutchouc"), (q1 + q2) * 0.5)
		bl.rotation.x = atan2((q2 - q1).z, (q2 - q1).y)
	var st := _part("demarreur", Vector3(0.45, -0.1, -0.35))
	Kit.add(st, Kit.cyl(0.038, 0.15, 22), _m("noir"), Vector3(length * 0.5 - 0.09, -_r * 0.6, -sidez - 0.02), Vector3(0, 0, PI / 2))
	Kit.add(st, Kit.cyl(0.021, 0.09, 16), _m("cuivre"), Vector3(length * 0.5 - 0.09, -_r * 0.6 + 0.055, -sidez - 0.02), Vector3(0, 0, PI / 2))
	var bat := _part("batterie", Vector3(0.25, 0, -0.5), Vector3(length * 0.5 + 0.22, deck * 0.5, -0.32))
	Kit.add(bat, Kit.box(Vector3(0.17, 0.17, 0.24), 0.01), _m("noir"))
	for z: float in [-0.08, 0.08]: Kit.add(bat, Kit.cyl(0.011, 0.025, 12), _m("rouge" if z > 0 else "acier"), Vector3(0.04, 0.095, z))
	# refroidissement
	if _has("radiateur"):
		var hw := clampf(0.22 + s.hp / 2200.0, 0.24, 0.42)
		var rx := fx_ - 0.36
		var ra := _part("radiateur", Vector3(-0.75, 0, 0), Vector3(rx, deck * 0.45, 0))
		Kit.add(ra, Kit.box(Vector3(0.04, 0.38, hw * 2.0), 0.004), _m("noir"))
		for k in 9: Kit.add(ra, Kit.box(Vector3(0.043, 0.004, hw * 2.0), 0.001), _m("alu"), Vector3(0, -0.17 + k * 0.0425, 0))
		for sg: float in [-1.0, 1.0]: Kit.add(ra, Kit.box(Vector3(0.05, 0.39, 0.035), 0.01), _m("alu"), Vector3(0, 0, sg * hw))
		var fa := _part("ventilateur", Vector3(-0.35, 0, 0), Vector3(rx + 0.055, deck * 0.45, 0))
		Kit.add(fa, Kit.torus(0.165, 0.012), _m("plastique"), Vector3.ZERO, Vector3(0, 0, PI / 2))
		var hub := Kit.add(fa, Kit.cyl(0.04, 0.03, 20), _m("plastique"), Vector3.ZERO, Vector3(0, 0, PI / 2))
		for k in 7:
			var bl := Kit.add(hub, Kit.box(Vector3(0.045, 0.004, 0.12), 0.001), _m("plastique"), Vector3(sin(TAU * k / 7), 0, cos(TAU * k / 7)) * 0.095)
			bl.rotation = Vector3(0, TAU * k / 7, 0.5)
		_spin.append([hub, -0.6])
		var du := _part("durites", Vector3(-0.2, 0.35, -0.3))
		var yb := deck * 0.45
		Kit.add(du, Kit.tube([Vector3(rx + 0.02, yb + 0.16, -hw * 0.75), Vector3(rx + 0.12, yb + 0.2, -hw * 0.7), Vector3(fx_ - 0.10, deck + 0.02, -wide * 0.45), Vector3(fx_ + 0.03, deck + 0.02, -wide * 0.40)], 0.019, 10), _m("caoutchouc"))
		Kit.add(du, Kit.tube([Vector3(rx + 0.02, yb - 0.16, hw * 0.75), Vector3(rx + 0.12, yb - 0.17, hw * 0.6), Vector3(fx_ - 0.12, wp_p.y - 0.07, 0.10), Vector3(wp_p.x + 0.03, wp_p.y - 0.02, 0.05)], 0.019, 10), _m("caoutchouc"))
		var th := _part("thermostat", Vector3(-0.3, 0.5, -0.35))
		Kit.add(th, Kit.cyl(0.028, 0.04, 20), _m("alu"), Vector3(fx_ + 0.02, deck + 0.02, -wide * 0.42 if nb == 1 else -0.03), Vector3(0, 0, PI / 2))
	# allumage et capteurs
	if _has("allumeur"):
		var di := _part("allumeur", Vector3(0.45, 0.4, 0))
		var p := Vector3(length * 0.5 + 0.05, topy - 0.03, -wide * 0.2) if nb == 1 else Vector3(length * 0.42, topy + 0.02, 0)
		Kit.add(di, Kit.cyl(0.036, 0.05, 20, 0.028), _m("noir"), p + Vector3(0, 0.02, 0))
		Kit.add(di, Kit.cyl(0.018, 0.07, 14), _m("alu"), p - Vector3(0, 0.035, 0))
		var k := 0
		for ps in _pist:
			var gp: Node3D = (ps[0] as Node3D).get_parent()
			var e: Vector3 = (gp.get_parent() as Node3D).transform * (gp.position + Vector3(0, deck + head_h + 0.03, 0))
			Kit.add(di, Kit.tube([p + Vector3(cos(k) * 0.02, 0.05, sin(k) * 0.02), p + Vector3(-0.03, 0.09, 0), e + Vector3(0.02, 0.05, 0), e], 0.0042, 6), _m("rouge" if s.hp > 180 else "caoutchouc"))
			k += 1
	if _has("capteur_pmh"): Kit.add(_part("capteur_pmh", Vector3(0.25, 0.1, 0.55)), Kit.cyl(0.011, 0.06, 12), _m("noir"), Vector3(length * 0.5 - 0.005, _r * 1.0, sidez - 0.03), Vector3(0.9, 0, 0))
	if _has("capteur_cliquetis"): Kit.add(_part("capteur_cliquetis", Vector3(0, 0.05, -0.6)), Kit.cyl(0.015, 0.02, 12), _m("noir"), Vector3(length * 0.1, _r * 1.5, -(wide * 0.5 + 0.012) if nb == 1 else 0.0), Vector3(PI / 2, 0, 0))
	# échappement
	var ez := wide * 0.54 + 0.20 if nb == 1 else absf((_bank[0].transform.basis * Vector3(0, deck * 0.6, wide * 0.54)).z) + 0.05
	var cat_p := Vector3(length * 0.5 + 0.16, -_r * 0.6, ez)
	if _has("catalyseur"):
		var ca := _part("catalyseur", Vector3(0.45, -0.2, 0.45))
		for sg: float in ([1.0] if nb == 1 else [1.0, -1.0]):
			Kit.add(ca, Kit.lathe([Vector2(0.024, -0.14), Vector2(0.056, -0.09), Vector2(0.056, 0.09), Vector2(0.024, 0.14)], 24), _m("inox"), Vector3(cat_p.x, cat_p.y, cat_p.z * sg), Vector3(0, 0, PI / 2))
	if _has("sonde_lambda"): Kit.add(_part("sonde_lambda", Vector3(0.45, 0.15, 0.7)), Kit.cyl(0.009, 0.07, 12), _m("acier"), cat_p + Vector3(-0.13, 0.05, 0.0), Vector3(0.4, 0, 0))
	if _has("egr"):
		var eg := _part("egr", Vector3(0.3, 0.5, 0.1))
		Kit.add(eg, Kit.cyl(0.03, 0.05, 20), _m("alu"), Vector3(length * 0.5 + 0.04, deck + head_h * 0.7, -0.03))
		Kit.add(eg, Kit.tube([Vector3(length * 0.5 + 0.04, deck + head_h * 0.6, 0), Vector3(length * 0.5 + 0.08, deck, 0.10), Vector3(length * 0.4, deck - 0.04, wide * 0.7)], 0.012, 8), _m("inox"))
	# carburant
	if _has("pompe_hp"):
		var hp := _part("pompe_hp", Vector3(-0.15, 0.15, -0.6))
		var p := Vector3(-length * 0.28, _r * 1.9, -(cw * 0.5 + 0.08)) if s.is_diesel() else Vector3(length * 0.5 + 0.02, topy - 0.04, wide * 0.25 if nb == 1 else 0.06)
		Kit.add(hp, Kit.cyl(0.045, 0.09, 22), _m("alu"), p, Vector3(0, 0, PI / 2))
		Kit.add(hp, Kit.box(Vector3(0.05, 0.04, 0.05), 0.008), _m("noir"), p + Vector3(0.0, 0.05, 0))
	var far := Vector3(length * 0.5 + 0.22, -_r, 0.05)
	Kit.add(_part("pompe_carburant", Vector3(0.7, -0.05, -0.05)), Kit.cyl(0.026, 0.13, 18), _m("acier"), far, Vector3(0, 0, PI / 2))
	var ff := _part("filtre_carburant", Vector3(0.55, 0.0, -0.15))
	Kit.add(ff, Kit.cyl(0.032, 0.09, 20), _m("blanc"), far + Vector3(0, 0.09, 0))

func _build_rotary() -> void:
	var s := spec
	var R := 0.105
	var e := 0.015
	var w := 0.08
	_r = e
	length = s.cyl * (w + 0.05) + 0.05
	deck = 0.15
	var pist := _part("pistons", Vector3.ZERO)
	pist.name = "pistons"
	var hs := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72
		hs.append(Vector2(e * cos(3 * a) + R * cos(a), e * sin(3 * a) + R * sin(a)) * 1.27)
	var hv := PackedVector2Array()
	for p in hs: hv.append(Vector2(p.y, p.x))
	var tri := PackedVector2Array()
	for i in 60:
		var a := TAU * i / 60
		var q := fposmod(a, TAU / 3.0) - PI / 3.0
		var flat := R * 0.62 / cos(q)
		tri.append(Vector2(sin(a), cos(a)) * minf(lerpf(flat, R * 0.93, 0.62), R * 0.99))
	for i in s.cyl:
		var x := -length * 0.5 + 0.07 + i * (w + 0.05)
		_shell.append(Kit.add(self, Kit.prism(hv, w), _m("alu"), Vector3(x, 0, 0)))
		for sg: float in [-1.0, 1.0]: _shell.append(Kit.add(self, Kit.prism(hv, 0.018), _m("fonte"), Vector3(x + sg * (w * 0.5 + 0.012), 0, 0)))
		var rot := Node3D.new()
		add_child(rot)
		rot.position.x = x
		var ro := Kit.add(rot, Kit.prism(tri, w * 0.96), _m("piston"))
		Kit.add(rot, Kit.cyl(0.045, w * 1.0, 24), _m("cuivre"), Vector3.ZERO, Vector3(0, 0, PI / 2))
		ro.name = "rotor"
		var fl := Kit.add(self, Kit.sphere(0.03), Kit.glow(Color(1, 0.55, 0.12), 3.0), Vector3(x, 0.0, R * 1.05))
		fl.visible = false
		_rotors.append([rot, i, fl])
	var sh := Kit.add(self, Kit.cyl(0.025, length + 0.1, 20), _m("acier"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	_spin.append([sh, 1.0])
	var fly := Kit.add(self, Kit.cyl(0.14, 0.022, 40), _m("acier"), Vector3(length * 0.5 + 0.03, 0, 0), Vector3(0, 0, PI / 2))
	_spin.append([fly, 1.0])
	var dummy := Node3D.new()
	add_child(dummy)
	_bank = [dummy]
	var sump := _part("carter_huile", Vector3(0, -0.4, 0))
	Kit.add(sump, Kit.box(Vector3(length, 0.07, 0.2), 0.02), _m("fonte"), Vector3(0, -0.19, 0))
	Kit.add(_part("pompe_huile", Vector3(-0.2, -0.3, 0)), Kit.cyl(0.04, 0.03), _m("acier"), Vector3(-length * 0.5, -0.09, 0), Vector3(0, 0, PI / 2))
	Kit.add(_part("coussinets", Vector3(-0.35, -0.2, 0)), Kit.cyl(0.032, 0.03), _m("cuivre"), Vector3(-length * 0.5 + 0.02, 0, 0), Vector3(0, 0, PI / 2))
	var plugs := _part("bougies", Vector3(0, 0, 0.45))
	var coils := _part("bobines", Vector3(0, 0.4, 0.3))
	var injs := _part("injecteurs", Vector3(0, 0.45, -0.25))
	var intake := _part("admission", Vector3(0, 0.35, -0.4))
	var exh := _part("echappement", Vector3(0, -0.1, -0.5))
	_part("cache", Vector3(0, 0.8, 0))
	Kit.add(parts["cache"], Kit.box(Vector3(length * 0.8, 0.02, 0.2), 0.008), _m("plastique"), Vector3(0, 0.26, 0.02))
	var runners := []
	for i in s.cyl:
		var x := -length * 0.5 + 0.07 + i * (w + 0.05)
		for dy: float in [-0.025, 0.025]: Kit.add(plugs, Kit.cyl(0.007, 0.06, 10), _m("blanc"), Vector3(x, dy, 0.145), Vector3(PI / 2, 0, 0))
		Kit.add(coils, Kit.box(Vector3(0.05, 0.04, 0.05), 0.006), _m("noir"), Vector3(x, 0.19, 0.08))
		Kit.add(injs, Kit.cyl(0.009, 0.06, 10), _m("vert"), Vector3(x, 0.13, -0.13), Vector3(0.7, 0, 0))
		var p := Vector3(x, 0.05, -0.13)
		Kit.add(exh, Kit.tube([Vector3(x, -0.07, -0.13), Vector3(x, -0.09, -0.19), Vector3(0.05, -0.06, -0.24)], 0.026, 10), _m("rouille"))
		runners.append([p, Basis.IDENTITY, 0, x, 1.0])
	_build_intake(intake, injs, runners, 1, 0.24, 0.06)
	var t := _part("turbo", Vector3(0.1, -0.1, -0.75))
	var wg := _part("wastegate", Vector3(0.3, 0.05, -0.9))
	var ho := _part("durite_turbo", Vector3(-0.45, 0.1, -0.6))
	for k in 2:
		var p := Vector3(-0.07 + k * 0.2, -0.03, -0.32)
		_turbo(t, p, 0.95)
		Kit.add(wg, Kit.cyl(0.024, 0.05, 18), _m("or"), p + Vector3(0, 0.09, 0))
		Kit.add(ho, Kit.tube([p + Vector3(-0.05, 0.05, 0), p + Vector3(-0.15, 0.1, 0), Vector3(-length * 0.5 - 0.2, 0.05, -0.25)], 0.026, 10), _m("bleu"))
	_accessories(1, 0.24, 0.05, 0.2)

func _build_ev() -> void:
	var s := spec
	length = 0.34 if s.hp > 200 else 0.27
	deck = 0.15
	_shell.append(Kit.add(self, Kit.cyl(0.15, length, 40), _m("alu"), Vector3.ZERO, Vector3(0, 0, PI / 2)))
	for k in 24:
		var a := TAU * k / 24
		_shell.append(Kit.add(self, Kit.box(Vector3(length * 0.92, 0.012, 0.005), 0.001), _m("alu"), Vector3(0, cos(a), sin(a)) * 0.154, Vector3(a, 0, 0)))
	for sg: float in [-1.0, 1.0]: _shell.append(Kit.add(self, Kit.cyl(0.162, 0.014, 40), _m("alu"), Vector3(sg * length * 0.5, 0, 0), Vector3(0, 0, PI / 2)))
	var rotor := Kit.add(self, Kit.cyl(0.075, length * 0.75, 32), _m("fonte"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	for k in 12:
		var a := TAU * k / 12
		Kit.add(rotor, Kit.box(Vector3(0.012, length * 0.75, 0.006), 0.001), _m("cuivre"), Vector3(cos(a), 0, sin(a)) * 0.075, Vector3(0, -a, 0))
		Kit.add(self, Kit.tube([Vector3(-length * 0.42, cos(a) * 0.09, sin(a) * 0.09), Vector3(-length * 0.45, cos(a) * 0.115, sin(a) * 0.115), Vector3(-length * 0.40, cos(a + 0.4) * 0.125, sin(a + 0.4) * 0.125)], 0.008, 6), _m("cuivre"))
	_spin.append([rotor, 1.0])
	var shaft := Kit.add(self, Kit.cyl(0.02, length + 0.16, 20), _m("acier"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	_spin.append([shaft, 1.0])
	Kit.add(self, Kit.box(Vector3(0.11, 0.24, 0.34), 0.04), _m("alu"), Vector3(length * 0.5 + 0.08, -0.03, 0.06))
	var inv := _part("onduleur", Vector3(0, 0.45, 0))
	Kit.add(inv, Kit.box(Vector3(length, 0.09, 0.26), 0.015), _m("noir"), Vector3(0, 0.21, 0))
	for k in 6: Kit.add(inv, Kit.box(Vector3(length * 0.9, 0.012, 0.008), 0.002), _m("alu"), Vector3(0, 0.26, -0.1 + k * 0.04))
	var ht := _part("cable_ht", Vector3(-0.3, 0.3, 0.2))
	for k in 3: Kit.add(ht, Kit.tube([Vector3(-0.06 + k * 0.05, 0.2, 0.13), Vector3(-0.06 + k * 0.05, 0.19, 0.2), Vector3(-0.06 + k * 0.05, 0.05, 0.2), Vector3(-0.06 + k * 0.05, 0.02, 0.15)], 0.010, 10), _m("orange"))
	Kit.add(_part("resolveur", Vector3(-0.35, 0, 0)), Kit.cyl(0.05, 0.03, 28), _m("cuivre"), Vector3(-length * 0.5 - 0.03, 0, 0), Vector3(0, 0, PI / 2))
	var ro := _part("roulement_ev", Vector3(-0.55, 0, 0))
	Kit.add(ro, Kit.torus(0.034, 0.012), _m("acier"), Vector3(-length * 0.5 - 0.06, 0, 0), Vector3(0, 0, PI / 2))
	var bat := _part("batterie", Vector3(0.25, 0, -0.5), Vector3(length * 0.5 + 0.25, 0.05, -0.32))
	Kit.add(bat, Kit.box(Vector3(0.16, 0.16, 0.2), 0.01), _m("noir"))
	var wp := _part("pompe_eau", Vector3(-0.2, -0.3, 0.3))
	Kit.add(wp, Kit.cyl(0.035, 0.08, 20), _m("noir"), Vector3(-0.05, -0.19, 0.12), Vector3(0, 0, PI / 2))
	var ra := _part("radiateur", Vector3(-0.75, 0, 0), Vector3(-length * 0.5 - 0.42, 0.05, 0))
	Kit.add(ra, Kit.box(Vector3(0.035, 0.34, 0.5), 0.004), _m("noir"))
	for k in 8: Kit.add(ra, Kit.box(Vector3(0.038, 0.004, 0.5), 0.001), _m("alu"), Vector3(0, -0.15 + k * 0.043, 0))
	var fa := _part("ventilateur", Vector3(-0.35, 0, 0), Vector3(-length * 0.5 - 0.36, 0.05, 0))
	Kit.add(fa, Kit.torus(0.14, 0.012), _m("plastique"), Vector3.ZERO, Vector3(0, 0, PI / 2))
	Kit.add(_part("durites", Vector3(-0.2, -0.2, -0.3)), Kit.tube([Vector3(-0.05, -0.19, 0.12), Vector3(-0.2, -0.18, 0.15), Vector3(-length * 0.5 - 0.40, -0.08, 0.2)], 0.014, 10), _m("bleu"))

# ------------------------------------------------------------------ animation

## Met à jour la cinématique. theta : angle vilebrequin (0 à 720°).
func animate(theta: float, sim: EngineSim, dt: float) -> void:
	var th := deg_to_rad(theta)
	for s in _spin: (s[0] as Node3D).transform = _spun(s[0], th * (s[1] as float))
	var hot := sim != null and sim.running
	for p in _pist:
		var c: int = p[5]
		var a := deg_to_rad(theta - _fire[c])
		var y := _r * cos(a) + sqrt(_rod * _rod - pow(_r * sin(a), 2.0))
		var piston: Node3D = p[0]
		piston.position.y = y + spec.bore * 0.001 * 0.12
		var rod: Node3D = p[1]
		var pin := Vector3(0, _r * cos(a), _r * sin(a))
		rod.position = pin
		rod.rotation.x = atan2(-pin.z, y - pin.y)
		(p[2] as Node3D).rotation.x = a
		var cy := fposmod(theta - _fire[c], 720.0)
		(p[3] as Node3D).visible = xray and hot and cy < 70.0 and sim.misfire[c] < 0.5
		for v in p[4]:
			# échappement centré à 250°, admission à 470° après l'explosion
			var cen := 250.0 if v[1] > 0.0 else 470.0
			var o := clampf(1.0 - absf(cy - cen) / 120.0, 0.0, 1.0)
			(v[0] as Node3D).position.y = deck - 0.011 * sin(o * PI * 0.5)
	for r in _rotors:
		var n: Node3D = r[0]
		var a: float = th + PI * (r[1] as int)
		n.position.y = 0.015 * cos(a)
		n.position.z = 0.015 * sin(a)
		n.rotation.x = a / 3.0
		(r[2] as Node3D).visible = xray and hot and fposmod(rad_to_deg(a), 360.0) < 60.0
	for id in parts:
		var target := 1.0 if removed.has(id) else 0.0
		var cur: float = (parts[id] as Node3D).get_meta("out", 0.0)
		cur = move_toward(cur, target, dt * 2.2)
		var n := parts[id] as Node3D
		n.set_meta("out", cur)
		var e := cur * cur * (3.0 - 2.0 * cur)
		n.position = (home[id] as Vector3) + (dirs[id] as Vector3) * (explode + e * 1.6)
		n.visible = cur < 0.98 or explode > 0.05
	if highlight != _last_hl:
		_mark(_last_hl, null)
		_mark(highlight, _hl)
		_last_hl = highlight

func _spun(n: Node3D, a: float) -> Transform3D:
	if not n.has_meta("t0"): n.set_meta("t0", n.transform)
	var t: Transform3D = n.get_meta("t0")
	return Transform3D(Basis(Vector3.RIGHT, a) * t.basis, t.origin)

func _mark(id: String, m: Material) -> void:
	if not parts.has(id): return
	for i in (parts[id] as Node).find_children("*", "MeshInstance3D", true, false): (i as MeshInstance3D).material_overlay = m

func set_xray(on: bool) -> void:
	xray = on
	for i in _shell:
		if on:
			if not i.has_meta("mat"): i.set_meta("mat", i.material_override)
			i.material_override = _ghost
			i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif i.has_meta("mat"):
			i.material_override = i.get_meta("mat")
			i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Pièce touchée par un rayon (coordonnées monde), ou "".
func pick(from: Vector3, dir: Vector3) -> String:
	var best := 1e9
	var hit := ""
	for id in parts:
		if removed.has(id) or not (parts[id] as Node3D).visible: continue
		for i: MeshInstance3D in (parts[id] as Node).find_children("*", "MeshInstance3D", true, false):
			var inv := i.global_transform.affine_inverse()
			var o := inv * from
			var d := inv.basis * dir
			var box := i.mesh.get_aabb().grow(0.006)
			var p = box.intersects_ray(o, d)
			if p != null:
				var dist := from.distance_to(i.global_transform * (p as Vector3))
				if dist < best:
					best = dist; hit = id
	return hit

## Hauteur entre le dessous du moteur et l'axe du vilebrequin.
func ground_offset() -> float: return _r * 1.3 + 0.16 if not spec.is_ev() else 0.24
