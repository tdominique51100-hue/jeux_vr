class_name EngineView
extends Node3D
## Moteur 3D construit à partir de sa fiche : cotes, bancs, ordre d'allumage et cinématique exacts,
## accessoires simplifiés. Chaque pièce démontable est un nœud de `parts`.
var spec: EngineSpec
var parts := {}            ## id -> Node3D
var dirs := {}             ## id -> direction d'éclaté
var home := {}             ## id -> position d'origine
var off: Array = []        ## pièces jamais dessinées (montage en voiture)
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

var _mats := {}
## Visserie réelle de l'édition PC : pièce -> {xf, axis, mm, turn, group}. turn va de 0 (serrée) à 1 (sortie).
var screws := {}
const SCREW_MAX := 12
var _with_head: Array[Node3D] = []  ## ce qui part avec la culasse
var _inner: Array[Node3D] = []     ## pistons, bielles, vilebrequin, soupapes, arbres à cames
var _cam_drive: Array = []         ## [transmission entière, transmission rompue] par banc
var _inj_at := {}                  ## cylindre -> position de l'injecteur
var _covers: Array[Node3D] = []    ## carters de chaîne en fonte d'alu
var _hole: Node3D                  ## carter percé
var _cw := 0.2
var _snap := -1.0                  ## angle d'arrêt des arbres à cames, -1 tant que la distribution tient
var leaks: Leaks
var floor_y := NAN                 ## sol sous le moteur, pour les flaques (repère du moteur)
var _ao: Texture3D
var _ao_box := AABB()

func setup(s: EngineSpec, bake := false) -> void:
	spec = s
	screws.clear()
	for c in get_children(): c.free()
	Geo.trim_cache()
	var f := "res://assets/ao/%s.res" % s.id
	if not bake and ResourceLoader.exists(f):
		var vol: AOVolume = load(f)
		_ao = vol.texture()
		_ao_box = vol.box
	_ghost = StandardMaterial3D.new()
	_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost.albedo_color = Color(0.55, 0.75, 0.95, 0.045)
	_ghost.roughness = 0.1
	_hl = StandardMaterial3D.new()
	_hl.albedo_color = Color(1.0, 0.62, 0.08, 0.45)
	_hl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fire = s.firing_angles()
	if s.is_ev(): _build_ev()
	elif s.is_rotary(): _build_rotary()
	else: _build_piston()
	Details.build(self)
	for id in Parts.list(s):
		if not parts.has(id): _part(id, Vector3(0, 0, 0.4))
	_make_screws()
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
	leaks = Leaks.new(self)
	add_child(leaks)

func _part(id: String, dir: Vector3, pos := Vector3.ZERO) -> Node3D:
	if parts.has(id): return parts[id]
	var n := Node3D.new()
	n.name = id
	n.position = pos
	add_child(n)
	parts[id] = n
	dirs[id] = dir
	return n

func add_screw(n: Node3D, xf: Transform3D) -> bool:
	var q: Node = n
	var t := xf
	while q != null and q != self:
		if parts.values().has(q):
			var id: String = parts.find_key(q)
			if not screws.has(id): screws[id] = {"xf": [], "turn": PackedFloat32Array(), "mm": null}
			screws[id].xf.append(t)
			return true
		t = (q as Node3D).transform * t
		q = q.get_parent()
	return false

func _make_screws() -> void:
	for id in screws:
		var s: Dictionary = screws[id]
		var n: int = s.xf.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Pieces.bolt_mesh()
		mm.instance_count = n
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _m("boulon")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts[id].add_child(mi)
		s.mm = mm
		s.node = mi
		s.turn.resize(mini(n, SCREW_MAX))
		for g in s.turn.size(): set_screw(id, g, 0.0)

func screw_count(id: String) -> int: return screws[id].turn.size() if screws.has(id) else 0
func screw_turn(id: String, g: int) -> float: return screws[id].turn[g]
func _screw_first(id: String, g: int) -> int: return g * (screws[id].xf as Array).size() / screw_count(id)

## Repère monde de la vis pilote d'un groupe.
func screw_at(id: String, g: int) -> Transform3D:
	return (parts[id] as Node3D).global_transform * (screws[id].mm as MultiMesh).get_instance_transform(_screw_first(id, g)).orthonormalized() if screw_turn(id, g) < 1.0 else (parts[id] as Node3D).global_transform * (screws[id].xf[_screw_first(id, g)] as Transform3D).orthonormalized()

func set_screw(id: String, g: int, p: float) -> void:
	var s: Dictionary = screws[id]
	s.turn[g] = p
	for i in range(_screw_first(id, g), _screw_first(id, g + 1)):
		var x: Transform3D = s.xf[i]
		if p >= 1.0: x = x.scaled_local(Vector3.ONE * 0.0001)
		else: x = x * Transform3D(Basis(Vector3.UP, p * TAU * 5.0), Vector3(0, p * 0.024, 0))
		s.mm.set_instance_transform(i, x)

func _has(id: String) -> bool: return Parts.exists(spec, id)

## Matière propre à ce moteur : elle porte son volume d'occlusion.
func _m(n: String) -> Material:
	if not _mats.has(n): _mats[n] = Matter.make(n, _ao, _ao_box)
	return _mats[n]

func _body_mat() -> String:
	return "fonte" if spec.mass / maxf(spec.cc, 1.0) > 0.075 or spec.maker in ["Cummins"] else "alu"

func _cover_mat() -> String:
	match spec.maker:
		"Honda": return "rouge" if spec.id != "h_b16" else "noir_craquele"
		"Ferrari", "Alfa Romeo": return "rouge" if spec.id != "a_bus" else "alu_brut"
		"Subaru", "Mitsubishi": return "rouge" if spec.id == "i_4g63" else "noir_craquele"
		"Dodge": return "orange" if spec.id == "d_hel" else "rouge"
		"Ford-Cosworth", "Lancia": return "rouge"
		"Ford": return "bleu"
		"Volkswagen", "Peugeot", "PSA-BMW": return "noir_craquele"
		"Nissan": return "noir_craquele" if spec.id != "n_vr38" else "rouge"
	return "alu_brut"

## Pose un maillage dans le repère d'un banc de cylindres.
func _on(n: Node3D, mesh: Mesh, m: String, bas: Basis, pos: Vector3, rot := Vector3.ZERO, shell := false) -> MeshInstance3D:
	var i := Kit.add(n, mesh, _m(m))
	i.transform = Transform3D(bas * Basis.from_euler(rot), bas * pos)
	if shell: _shell.append(i)
	return i

## Contour (z, -x) d'un groupe de cylindres : les fûts se devinent sur les flancs.
func _scallop(w: float, l: float, x0: float, pitch: float, per: int, k: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var c := per * 6
	for sg: float in [1.0, -1.0]:
		for i in c + 1:
			var x := lerpf(-l * 0.5, l * 0.5, float(i) / c) * -sg
			var f := absf(cos(PI * (x - x0) / pitch))
			if absf(x) > l * 0.5 - pitch * 0.12: f = 0.35
			o.append(Vector2(sg * w * 0.5 * (1.0 - k * (1.0 - sqrt(f))), -x))
	return o

func _bores(x0: float, pitch: float, per: int, bk: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for k in per: o.append(x0 + pitch * k + ((0.009 if bk == 0 else -0.009) if _bank.size() > 1 else 0.0))
	return o

const UPRIGHT := Vector3(0, 0, PI / 2)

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
	var cw := maxf(stroke * 1.9, bore * 1.35)
	_cw = cw
	var fly_r := stroke * 1.55 + 0.05
	_crankcase(body, cw, wide, nb, per, pitch, fly_r)
	Pieces.flywheel(self, length * 0.5 + 0.03, fly_r)
	var head_h := 0.115 if s.valvetrain == "DACT" else (0.09 if s.valvetrain == "SACT" else 0.075)
	if s.cooling == "air": head_h *= 0.9
	for bk in nb:
		var node := Node3D.new()
		node.rotation.x = (ang if bk == 0 else -ang) if nb > 1 else 0.0
		add_child(node)
		_bank.append(node)
	var head := _part("culasse", Vector3(0, 0.42, 0)) if _has("culasse") else Node3D.new()
	if not head.is_inside_tree() and head.get_parent() == null: add_child(head)
	var gasket := _part("joint_culasse", Vector3(0, 0.22, 0)) if _has("joint_culasse") else null
	var cover := _part("couvre_culasse", Vector3(0, 0.62, 0))
	var cache := _part("cache", Vector3(0, 0.95, 0))
	var intake := _part("admission", Vector3(0, 0.30, -0.38 if nb == 1 else 0.0) + (Vector3(0, 0.45, 0) if nb > 1 else Vector3.ZERO))
	var exh := _part("echappement", Vector3(0, -0.05, 0.55 if nb == 1 else 0.0) + (Vector3(0, -0.45, 0) if nb > 1 else Vector3.ZERO))
	var pist := _part("pistons", Vector3(0, 0, 0))
	var bear := _part("coussinets", Vector3(0, -0.25, 0))
	_sump(_part("carter_huile", Vector3(0, -0.4, 0)), cw)
	var pump := _part("pompe_huile", Vector3(-0.2, -0.3, 0))
	Kit.add(pump, Geo.cyl(0.042, 0.035), _m("alu_brut"), Vector3(-length * 0.38, -_r * 1.0, 0), Pieces.X)
	Kit.add(pump, Geo.tube([Vector3(-length * 0.38, -_r * 1.0, 0), Vector3(-length * 0.2, -_r * 1.5, 0), Vector3(length * 0.1, -_r * 1.3 - 0.08, 0)], 0.010, 10), _m("acier"))
	var plugs := _part("bougies", Vector3(0, 0.55, 0)) if _has("bougies") else (_part("bougies_prechauffage", Vector3(0, 0.55, 0.15)) if _has("bougies_prechauffage") else null)
	var coils := _part("bobines", Vector3(0, 0.75, 0)) if _has("bobines") else null
	var injs := _part("injecteurs", Vector3(0, 0.45, -0.25)) if _has("injecteurs") else null
	var runners: Array = []
	var dual := s.valvetrain == "DACT"
	var iron := s.is_boosted() and s.induction != "compresseur"
	var sporty := s.maker in ["Ferrari", "Honda", "BMW-McLaren", "Lexus", "Porsche", "Lamborghini", "Bugatti"] or s.hp > 300
	var ex_mat := "rouille" if (s.year0 < 2000 and not sporty) or (iron and not sporty) else "inox"
	for bk in nb:
		var bas := _bank[bk].transform.basis
		var side := 1.0 if bk == 0 else -1.0
		var out_z := 1.0 if nb == 1 else side     # côté échappement : vers l'extérieur du V
		_barrel(bk, body, wide, x0, pitch, per, bore, out_z)
		if gasket and pitch > bore: _on(gasket, Geo.deck(length * 1.004, wide * 1.03, _bores(x0, pitch, per, bk), bore * 0.515, 0.0032, 0.0032, true), "acier", bas, Vector3(0, deck + 0.0032, 0))
		elif gasket: _on(gasket, Geo.extr(_scallop(wide * 1.03, length * 1.004, x0, pitch, per, 0.06), 0.0032, 0.0006, 1), "acier", bas, Vector3(0, deck + 0.0016, 0), UPRIGHT)
		_head(head, bas, wide, head_h, per, x0, pitch, bore, out_z)
		_cover(cover, bas, bk, wide, head_h, per, x0, pitch, dual)
		# arbres à cames
		for sg: float in ([-1.0, 1.0] if dual else [0.0]):
			if s.valvetrain == "Culbuté": continue
			var ca := Node3D.new()
			_bank[bk].add_child(ca)
			ca.position = Vector3(0, deck + head_h * 0.86, sg * wide * 0.29)
			ca.rotation = Pieces.X
			Kit.add(ca, Geo.cyl(0.011, length * 0.96, 12), _m("acier*"))
			for k in per:
				var a := deg_to_rad(_fire[mini(k, s.cyl - 1)] * 0.5)
				for q: float in ([-0.2, 0.2] if s.valves >= 4 else [0.0]):
					var lob := Kit.add(ca, Geo.extr(Geo.hull([[Vector2(0, 0), 0.0165], [Vector2(0.0105, 0), 0.008]], 18), 0.012, 0.0008, 1), _m("acier*"))
					lob.transform = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, PI / 2), Vector3(0, x0 + pitch * k + bore * q, 0))
			Kit.merge(ca, [], [])
			_spin.append([ca, 0.5])
			_inner.append(ca)
			_with_head.append(ca)
		if injs:
			var ip := bas * Vector3(0, deck + head_h * 0.80, -out_z * wide * 0.66) + bas * Basis(Vector3.RIGHT, -0.7 * out_z) * Vector3(0, 0.044, 0)
			Pieces.rail(self, injs, ip, length * 0.90, s.is_diesel())
		var log_pts := []
		for k in per:
			var c := _cyl_at(bk, k, nb, per)
			var x := x0 + pitch * k + (0.009 * side if nb > 1 else 0.0)
			var zoff := 0.0
			if narrow or s.layout == "W": zoff = bore * 0.24 * (1.0 if k % 2 == 0 else -1.0)
			var g := Node3D.new()
			g.position = Vector3(x, 0, zoff)
			_bank[bk].add_child(g)
			_make_piston(g, c, bore, pist, bear)
			_inner.append(g)
			var top := Vector3(x, deck + head_h, zoff)
			if plugs: Pieces.spark(self, plugs, Transform3D(bas, bas * (top + Vector3(0, -0.01, 0))))
			if coils: Pieces.coil(self, coils, bas * (top + Vector3(0, 0.046 if dual else 0.062, 0)), bas, "rouge_gaine" if s.maker in ["Audi", "Volkswagen"] and s.hp > 250 else "plastique")
			var iz := -out_z * wide * 0.55
			if injs: _inj_at[c] = bas * Vector3(x, deck + head_h * 0.80, iz * 1.20)
			if injs: Pieces.injector(self, injs, bas * Vector3(x, deck + head_h * 0.80, iz * 1.20), bas * Basis(Vector3.RIGHT, -0.7 * out_z) * Basis(Vector3.UP, 0.0 if out_z > 0 else PI), "vert" if s.year0 < 1995 else ("noir" if s.year0 < 2005 else "orange"))
			var port_i := bas * Vector3(x, deck + head_h * 0.45, iz)
			var port_e := bas * Vector3(x, deck + head_h * 0.4, out_z * wide * 0.565)
			runners.append([port_i, bas, bk, x, out_z])
			var rad := clampf(bore * 0.21, 0.014, 0.026)
			_flange(exh, port_e, bas, out_z, rad)
			var o1 := port_e + bas * Vector3(0, -0.004, out_z * 0.05)
			if iron:
				var l := bas * Vector3(lerpf(x, 0.0, 0.0), deck + head_h * 0.4 - 0.022, out_z * (wide * 0.565 + 0.066))
				log_pts.append(l)
				Kit.add(exh, Geo.tube([port_e, o1, l], [rad * 1.05, rad * 1.0, rad * 1.1], 12), _m(ex_mat))
			else:
				var colx := lerpf(x, length * 0.12, 0.70)
				var fan_ := (float(k) / maxi(per - 1, 1) - 0.5) * rad * 2.0
				var end := Vector3(colx + rad, port_e.y - (0.17 if nb == 1 else 0.10), port_e.z + out_z * ((0.085 if nb == 1 else 0.045) + fan_ * 0.6))
				if s.layout == "F": end = Vector3(colx, port_e.y - 0.13, port_e.z - out_z * 0.05)
				var dn := bas * Vector3(0, -0.12, out_z * 0.10)
				Kit.add(exh, Geo.tube([port_e, o1, (o1 + end) * 0.5 + dn * 0.25, end], rad, 12), _m(ex_mat))
				# cordon de soudure au ras de la bride
				var w := Kit.add(exh, Geo.torus(rad, 0.0022, 18, 6), _m("acier"))
				w.transform = Transform3D(Pieces.axis(bas * Vector3(0, 0, out_z)), port_e + bas * Vector3(0, 0, out_z * 0.010))
				log_pts.append(end)
		_collect(exh, log_pts, bas, out_z, clampf(bore * 0.21, 0.014, 0.026), ex_mat, iron, nb)
	var sidez := wide * 0.54 + 0.19
	_build_intake(intake, injs, runners, nb, wide, head_h)
	if s.is_boosted(): _build_boost(nb, wide, head_h, sidez)
	_accessories(nb, wide, head_h, cw)
	_top_cover(cache, nb, wide, head_h)
	_loom(nb, wide, head_h)

## Bas moteur : carter nervuré, chapeau de volant et supports.
func _crankcase(body: String, cw: float, wide: float, nb: int, per: int, pitch: float, fly_r: float) -> void:
	var top := _r * 1.35 if nb == 1 else _r * 1.75
	var tw := wide * 0.5 if nb == 1 else cw * 0.40
	if spec.layout == "F": top = _r * 1.3; tw = cw * 0.46
	var h := cw * 0.5
	var sec := func(g: float) -> PackedVector2Array: return Geo.fillet([
		Vector3(-h * 0.96 - g, -_r * 1.3, 0.004), Vector3(h * 0.96 + g, -_r * 1.3, 0.004), Vector3(h + g, -_r * 0.55, 0.03), Vector3(h * 0.97 + g, _r * 0.5, 0.03),
		Vector3(tw + g, top, 0.012), Vector3(-tw - g, top, 0.012), Vector3(-h * 0.97 - g, _r * 0.5, 0.03), Vector3(-h - g, -_r * 0.55, 0.03)], 4)
	_shell.append(Kit.add(self, Geo.extr(sec.call(0.0), length, 0.006), _m(body)))
	for i in per + 1:
		var x := -length * 0.5 + 0.006 + (length - 0.012) * i / per
		_shell.append(Kit.add(self, Geo.extr(sec.call(0.0065), 0.009, 0.0025), _m(body), Vector3(x, 0, 0)))
	_shell.append(Kit.add(self, Geo.extr(Geo.rect(cw + 0.022, 0.012, 0.003, 2), length + 0.002, 0.0015), _m(body), Vector3(0, -_r * 1.3 + 0.006, 0)))
	# longeron, bossages, pastilles de dessablage, numéro de fonderie
	for sg: float in [-1.0, 1.0]:
		_shell.append(Kit.add(self, Geo.extr(Geo.rect(0.012, 0.007, 0.003, 2), length * 0.98, 0.002), _m(body), Vector3(0, _r * 0.1, sg * (h + 0.003))))
		for k in 2:
			var c := Vector3(lerpf(-length * 0.20, length * 0.24, k), -_r * 0.55, sg * h)
			_shell.append(Kit.add(self, Geo.lathe(Pieces.P([0.017, -0.004, 0.014, 0.011, 0.012, 0.013, 0.007, 0.013, 0.006, 0.002, 0, 0.002]), 18), _m(body), c, Pieces.Z * sg))
	# carter d'embrayage : plaque arrière à oreilles
	var ears := [[Vector2.ZERO, fly_r + 0.014]]
	for k in 8: ears.append([Vector2.from_angle(TAU * (k + 0.5) / 8) * (fly_r + 0.016), 0.013])
	var o := PackedVector2Array()
	for k in 96:
		var a := TAU * k / 96
		var e := pow(maxf(cos(a * 8.0 + PI), 0.0), 3.0)
		o.append(Vector2.from_angle(a) * (fly_r + 0.010 + e * 0.017))
	_shell.append(Kit.add(self, Geo.extr(o, 0.012, 0.003), _m("alu"), Vector3(length * 0.5 + 0.004, 0, 0)))
	for k in 8:
		var a := TAU * (k + 0.5) / 8
		Pieces.bolt(self, self, Vector3(length * 0.5 - 0.002, sin(a) * (fly_r + 0.014), cos(a) * (fly_r + 0.014)), Basis(Vector3.BACK, PI / 2), 1.15)

func _sump(n: Node3D, cw: float) -> void:
	var y := -_r * 1.3
	Kit.add(n, Geo.extr(Geo.rect(cw + 0.024, 0.008, 0.002, 2), length * 0.995, 0.0015), _m("alu"), Vector3(0, y - 0.005, 0))
	# profil latéral : cuve profonde à l'arrière, remontée à l'avant
	var l := length * 0.49
	var o := Geo.fillet([Vector3(l, y - 0.008, 0.002), Vector3(l * 0.96, y - 0.118, 0.022), Vector3(-l * 0.12, y - 0.118, 0.030), Vector3(-l * 0.42, y - 0.052, 0.035), Vector3(-l, y - 0.046, 0.014), Vector3(-l, y - 0.008, 0.002)], 5)
	var m := "alu" if spec.year0 >= 1995 and spec.hp > 150 else "noir"
	Kit.add(n, Geo.extr(o, cw * 0.93, 0.020, 4), _m(m), Vector3.ZERO, Vector3(0, PI / 2, 0))
	if m == "alu":
		for k in 5: Kit.add(n, Kit.box(Vector3(length * 0.44, 0.006, 0.005), 0.002), _m(m), Vector3(l * 0.42, y - 0.119, lerpf(-cw * 0.34, cw * 0.34, k / 4.0)))
	Kit.add(n, Geo.lathe(Pieces.P([0, 0, 0.015, 0, 0.015, 0.003, 0.010, 0.004, 0.010, 0.012, 0, 0.012]), 6), _m("boulon"), Vector3(l * 0.95, y - 0.088, cw * 0.12), Pieces.X)
	var c := maxi(int(length / 0.05), 5)
	for i in c + 1:
		for sg: float in [-1.0, 1.0]: Pieces.bolt(self, n, Vector3(lerpf(-length * 0.475, length * 0.475, float(i) / c), y - 0.009, sg * (cw * 0.5 + 0.005)), Basis(Vector3.RIGHT, PI), 0.85)
	Pieces.oil_filter(self, n, Vector3(-length * 0.2, -_r * 0.85, cw * 0.5 + 0.062), 1.0, "blanc" if spec.maker in ["Ford", "Chevrolet", "Dodge"] else ("orange" if spec.maker in ["Ferrari", "Alfa Romeo"] else "noir"))
	# carter percé : éclat et fissures, cachés tant que tout va bien
	var o2 := PackedVector2Array()
	for k in 22: o2.append(Vector2.from_angle(-TAU * k / 22) * (0.015 + 0.006 * sin(k * 2.4) + 0.004 * cos(k * 5.1)))
	_hole = Kit.add(n, Geo.extr(o2, 0.0014, 0.0003, 1), _m("trou"), Vector3(length * 0.16, y - 0.070, cw * 0.465 + 0.0004), Vector3(0, PI / 2, 0))
	_hole.set_meta("solo", true)
	for k in 4:
		var a := 0.5 + k * 1.7
		Kit.add(_hole, Geo.tube([Vector3(cos(a) * 0.013, sin(a) * 0.013, 0), Vector3(cos(a + 0.3) * 0.026, sin(a + 0.3) * 0.022, 0), Vector3(cos(a) * 0.040, sin(a) * 0.030, 0)], [0.0014, 0.0010, 0.0003], 5), _m("trou"))
	_hole.hide()
	# jauge
	Kit.add(n, Geo.tube([Vector3(length * 0.30, y, cw * 0.5 + 0.012), Vector3(length * 0.31, y + 0.10, cw * 0.5 + 0.030), Vector3(length * 0.33, deck * 0.9, cw * 0.5 + 0.036)], 0.0045, 8), _m("acier"))
	Kit.add(n, Geo.torus(0.010, 0.0028, 16, 6), _m("jaune"), Vector3(length * 0.33, deck * 0.9 + 0.012, cw * 0.5 + 0.036), Vector3(0, 0, PI / 2))

## Bloc-cylindres d'un banc.
func _barrel(bk: int, body: String, wide: float, x0: float, pitch: float, per: int, bore: float, out_z: float) -> void:
	var node := _bank[bk]
	var bas := node.transform.basis
	var y0 := _r * 0.9
	var h := deck - y0
	if spec.cooling == "air":
		for k in per:
			var pr := PackedVector2Array([Vector2(bore * 0.5, y0)])
			var c := 11
			for i in c:
				var y := lerpf(y0 + 0.010, deck - 0.006, i / float(c - 1))
				pr.append_array(Pieces.P([bore * 0.555, y - 0.0035, minf(pitch * 0.72, bore * 0.80), y - 0.0011, minf(pitch * 0.72, bore * 0.80), y + 0.0011, bore * 0.555, y + 0.0035]))
			pr.append(Vector2(bore * 0.5, deck))
			_shell.append(Kit.add(node, Geo.lathe(pr, 36), _m("alu_brut"), Vector3(x0 + pitch * k, 0, 0)))
			for q in 4: Kit.add(node, Geo.cyl(0.0042, h, 8), _m("acier"), Vector3(x0 + pitch * k + pitch * (0.44 if q % 2 else -0.44), (deck + y0) * 0.5, bore * (0.56 if q < 2 else -0.56)))
		return
	var open_deck := pitch > bore
	_on(self, Geo.extr(_scallop(wide, length, x0, pitch, per, 0.10), h, 0.004, 2, not open_deck), body, bas, Vector3(0, (deck + y0) * 0.5, 0), UPRIGHT, true)
	if open_deck:
		# plan de joint usiné et chemises : visibles culasse déposée
		_on(self, Geo.deck(length, wide * 1.02, _bores(x0, pitch, per, bk), bore * 0.5, 0.012, _rod * 0.72), "alu_usine" if body == "alu" else "fonte", bas, Vector3(0, deck, 0), Vector3.ZERO, true)
		for k in per + 1:
			for sg: float in [-1.0, 1.0]:
				var x := clampf(x0 + pitch * (k - 0.5), -length * 0.5 + 0.010, length * 0.5 - 0.010)
				_on(self, Geo.cyl(0.0052, 0.0012, 10), "trou", bas, Vector3(x, deck + 0.0001, sg * wide * 0.40), Vector3.ZERO, true)
	else: _on(self, Geo.extr(Geo.rect(wide * 1.02, 0.012, 0.002, 2), length, 0.002), body, bas, Vector3(0, deck - 0.007, 0), Vector3.ZERO, true)
	for sg: float in [-1.0, 1.0]:
		_on(self, Geo.extr(Geo.rect(0.010, 0.008, 0.003, 2), length * 0.99, 0.002), body, bas, Vector3(0, lerpf(y0, deck, 0.42), sg * wide * 0.485), Vector3.ZERO, true)
		for k in per + 1:
			var x := clampf(x0 + pitch * (k - 0.5), -length * 0.5 + 0.007, length * 0.5 - 0.007)
			if pitch > 0.07: _on(self, Geo.extr(Geo.fillet([Vector3(0, -h * 0.48, 0.001), Vector3(0.008, -h * 0.46, 0.002), Vector3(0.006, h * 0.42, 0.002), Vector3(0, h * 0.46, 0.001)], 2), 0.008, 0.002), body, bas, Vector3(x, (deck + y0) * 0.5, sg * wide * 0.46), Vector3.ZERO if sg > 0 else Vector3(0, PI, 0), true)
	# pastilles de dessablage
	for k in per:
		if pitch < 0.07 and k % 2: continue
		var c := Kit.add(self, Geo.lathe(Pieces.P([0.0165, 0.0, 0.0165, 0.0025, 0.0135, 0.003, 0.0115, -0.002, 0, -0.002]), 24), _m("zinc"))
		c.transform = Transform3D(bas * Basis(Vector3.RIGHT, PI / 2 * out_z), bas * Vector3(x0 + pitch * k, lerpf(y0, deck, 0.70), out_z * wide * 0.499))
		_shell.append(c)

func _head(n: Node3D, bas: Basis, wide: float, hh: float, per: int, x0: float, pitch: float, bore: float, out_z: float) -> void:
	var w := wide * 0.5
	var y := deck + 0.003
	if spec.cooling == "air":
		for k in per:
			for i in 7: _on(n, Geo.extr(Geo.rect(wide * 1.10, pitch * 0.94, 0.018), 0.0022, 0.0006, 1), "alu_brut", bas, Vector3(x0 + pitch * k, y + 0.006 + i * hh * 0.105, 0), UPRIGHT, true)
			_on(n, Geo.extr(Geo.rect(wide * 0.86, hh * 0.98, 0.012), pitch * 0.80, 0.008), "alu_brut", bas, Vector3(x0 + pitch * k, y + hh * 0.49, 0), Vector3.ZERO, true)
		return
	var sec := Geo.fillet([Vector3(-w * 1.05, 0, 0.002), Vector3(w * 1.05, 0, 0.002), Vector3(w * 1.05, hh * 0.13, 0.004), Vector3(w * 0.99, hh * 0.18, 0.004), Vector3(w * 1.06, hh * 0.30, 0.01), Vector3(w * 1.06, hh * 0.62, 0.014), Vector3(w * 0.98, hh * 0.80, 0.01), Vector3(w * 1.03, hh, 0.002),
		Vector3(-w * 1.03, hh, 0.002), Vector3(-w * 0.98, hh * 0.80, 0.01), Vector3(-w * 1.06, hh * 0.62, 0.014), Vector3(-w * 1.06, hh * 0.30, 0.01), Vector3(-w * 0.99, hh * 0.18, 0.004), Vector3(-w * 1.05, hh * 0.13, 0.004)], 3)
	_on(n, Geo.extr(sec, length, 0.003), "alu", bas, Vector3(0, y, 0), Vector3.ZERO, true)
	for sg: float in [-1.0, 1.0]:
		for k in per + 1:
			var x := clampf(x0 + pitch * (k - 0.5), -length * 0.5 + 0.010, length * 0.5 - 0.010)
			if pitch < 0.07 and k % 2: continue
			_on(n, Geo.lathe(Pieces.P([0.0105, 0.0, 0.0095, hh * 0.70, 0, hh * 0.70]), 14), "alu", bas, Vector3(x, y + hh * 0.14, sg * w * 1.02), Vector3.ZERO, true)
			Pieces.bolt(self, n, bas * Vector3(x, y + hh * 0.84, sg * w * 1.02), bas, 0.95)
		# plan de joint des collecteurs
		_on(n, Geo.extr(Geo.rect(0.006, hh * 0.44, 0.002, 2), length * 0.95, 0.001), "alu_usine", bas, Vector3(0, y + hh * 0.42, sg * w * 1.07), Vector3.ZERO, true)
	for e: float in [-1.0, 1.0]:
		_on(n, Geo.lathe(Pieces.P([0.016, 0, 0.016, 0.0025, 0.013, 0.003, 0.011, -0.001, 0, -0.001]), 22), "zinc", bas, Vector3(e * length * 0.5, y + hh * 0.38, -w * 0.45 * out_z), Vector3(0, 0, -PI / 2 * e))
	# anneau de levage et sonde de température
	_on(n, Geo.extr(Geo.fillet([Vector3(-0.012, 0, 0.002), Vector3(0.012, 0, 0.002), Vector3(0.014, 0.05, 0.012), Vector3(-0.014, 0.05, 0.012)], 4), 0.005, 0.001), "zinc", bas, Vector3(length * 0.5 + 0.004, y + hh * 0.75, w * 0.6 * out_z))
	_on(n, Geo.lathe(Pieces.P([0, 0, 0.009, 0, 0.009, 0.006, 0.006, 0.007, 0.006, 0.024, 0, 0.024]), 6), "or", bas, Vector3(-length * 0.44, y + hh * 0.5, -w * 1.08 * out_z), Vector3(-PI / 2 * out_z, 0, 0))

func _cover(n: Node3D, bas: Basis, bk: int, wide: float, head_h: float, per: int, x0: float, pitch: float, dual: bool) -> void:
	var s := spec
	var y := deck + head_h + 0.003
	var w := wide * 0.5
	var cm := _cover_mat()
	var modern := s.year0 >= 2002 and not s.maker in ["Ferrari", "Honda"]
	var hy := 0.055 if dual else 0.064
	_on(n, Geo.extr(Geo.rect(wide * 1.05, 0.009, 0.003, 2), length * 0.99, 0.002), cm, bas, Vector3(0, y + 0.0045, 0), Vector3.ZERO, true)
	_on(n, Geo.extr(Geo.rect(wide * 1.035, 0.003, 0.001, 1), length * 0.985, 0.0005, 1), "caoutchouc", bas, Vector3(0, y - 0.0005, 0))
	if dual and not modern:
		# deux bosses d'arbres à cames et vallée des bougies
		var o := Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.96, 0.034, 0.016), Vector3(w * 0.78, 0.054, 0.016), Vector3(w * 0.42, 0.054, 0.016), Vector3(w * 0.25, 0.020, 0.010),
			Vector3(-w * 0.25, 0.020, 0.010), Vector3(-w * 0.42, 0.054, 0.016), Vector3(-w * 0.78, 0.054, 0.016), Vector3(-w * 0.96, 0.034, 0.016)], 5)
		_on(n, Geo.extr(o, length * 0.965, 0.010, 4), cm, bas, Vector3(0, y, 0), Vector3.ZERO, true)
		for sg: float in [-1.0, 1.0]:
			for e: float in [-1.0, 1.0]: _on(n, Geo.lathe(Pieces.P([0, 0, w * 0.27, 0, w * 0.26, 0.006, w * 0.19, 0.008, w * 0.18, 0.005, 0, 0.005]), 28), cm, bas, Vector3(e * length * 0.481, y + 0.030, sg * w * 0.60), Vector3(0, 0, -PI / 2 * e))
	elif dual:
		var o := Geo.fillet([Vector3(-w * 0.98, 0, 0.001), Vector3(w * 0.98, 0, 0.001), Vector3(w * 0.94, 0.040, 0.014), Vector3(w * 0.55, 0.050, 0.02), Vector3(-w * 0.55, 0.050, 0.02), Vector3(-w * 0.94, 0.040, 0.014)], 5)
		_on(n, Geo.extr(o, length * 0.965, 0.009, 3), cm, bas, Vector3(0, y, 0), Vector3.ZERO, true)
		for k in per + 1:
			var x := clampf(x0 + pitch * (k - 0.5), -length * 0.47, length * 0.47)
			_on(n, Geo.extr(Geo.rect(w * 0.60, 0.006, 0.0025, 2), 0.005, 0.002), cm, bas, Vector3(x, y + 0.051, -w * 0.52), Vector3.ZERO, true)
		for k in per: _on(n, Geo.lathe(Pieces.P([0.023, 0.0, 0.021, 0.014, 0.018, 0.015]), 22), cm, bas, Vector3(x0 + pitch * k, y + 0.042, 0), Vector3.ZERO, true)
	else:
		var o := Geo.fillet([Vector3(-w * 0.82, 0, 0.001), Vector3(w * 0.82, 0, 0.001), Vector3(w * 0.80, 0.044, 0.018), Vector3(w * 0.60, 0.062, 0.020), Vector3(-w * 0.60, 0.062, 0.020), Vector3(-w * 0.80, 0.044, 0.018)], 5)
		_on(n, Geo.extr(o, length * 0.96, 0.012, 4), cm, bas, Vector3(0, y, 0), Vector3.ZERO, true)
		if s.valvetrain == "Culbuté" and s.maker in ["Ford", "Chevrolet", "Dodge"]:
			for k in 7: _on(n, Geo.extr(Geo.rect(0.0035, 0.007, 0.001, 1), length * 0.80, 0.001, 1), "alu_usine", bas, Vector3(0, y + 0.063, lerpf(-w * 0.52, w * 0.52, k / 6.0) if k != 3 else w * 0.52), Vector3.ZERO, true)
	var c := maxi(int(length / 0.075), 3)
	for i in c + 1:
		for sg: float in [-1.0, 1.0]: Pieces.bolt(self, n, bas * Vector3(lerpf(-length * 0.47, length * 0.47, float(i) / c), y + 0.009, sg * w * 1.0), bas, 0.75)
	if bk == 0:
		_on(n, Geo.lathe(Pieces.P([0.020, 0, 0.020, 0.010, 0.026, 0.011, 0.027, 0.014, 0.027, 0.024, 0.024, 0.027, 0, 0.027]), 48, 12, 0.07), "plastique", bas, Vector3(length * 0.36, y + hy - 0.010, w * 0.58))
		_on(n, Kit.box(Vector3(0.036, 0.008, 0.009), 0.003), "plastique", bas, Vector3(length * 0.36, y + hy + 0.020, w * 0.58))
	# reniflard
	var rz := -w * 0.55
	_on(n, Geo.lathe(Pieces.P([0, 0, 0.012, 0, 0.011, 0.012, 0.0075, 0.014, 0.0075, 0.030, 0, 0.030]), 16), cm, bas, Vector3(-length * 0.36, y + hy - 0.006, rz))
	var a := bas * Vector3(-length * 0.36, y + hy + 0.020, rz)
	# il recycle les vapeurs d'huile dans l'admission
	var to := Vector3(-length * 0.30, deck + head_h * 0.6 + 0.045, -(wide * 0.55 + 0.17))
	if _bank.size() > 1: to = Vector3(-length * 0.30, (deck * 0.95 if s.layout == "F" else (bas * Vector3(0, deck + head_h * 0.45, -wide * 0.55 * (1.0 if bk == 0 else -1.0))).y + 0.13), 0.06 if bk == 0 else -0.06)
	Pieces.hose(self, n, [a, a + bas * Vector3(0.0, 0.026, 0.0), a.lerp(to, 0.45) + Vector3(0, 0.045, 0), to + Vector3(0, 0.02, 0), to], 0.0085, "caoutchouc", false)
	var txt := TextMesh.new()
	txt.text = s.maker.to_upper()
	txt.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf") if ResourceLoader.exists("res://assets/fonts/BarlowCondensed-SemiBold.ttf") else null
	txt.font_size = 16
	txt.pixel_size = minf(length * 0.52 / maxf(txt.text.length() * 7.0, 1.0), wide * (0.30 if dual else 0.55) / 12.0)
	txt.depth = 0.003
	_on(n, txt, "noir" if cm in ["alu", "alu_brut", "acier"] else "alu_usine", bas, Vector3(-length * 0.04, y + (hy if dual else 0.0665) - (0.004 if modern and dual else 0.0), w * (0.60 if dual else 0.0)), Vector3(-PI / 2, 0, 0))

func _flange(n: Node3D, p: Vector3, bas: Basis, out_z: float, rad: float) -> void:
	var o := Geo.hull([[Vector2.ZERO, rad + 0.005], [Vector2(rad + 0.012, rad * 0.55), 0.0085], [Vector2(-rad - 0.012, -rad * 0.55), 0.0085]], 24)
	var i := Kit.add(n, Geo.extr(o, 0.009, 0.0018), _m("fonte"))
	i.transform = Transform3D(bas * Basis(Vector3.UP, PI / 2), p + bas * Vector3(0, 0, out_z * 0.004))
	for q: float in [-1.0, 1.0]:
		var b := bas * Vector3(-q * (rad + 0.012), q * rad * 0.55, out_z * 0.008)
		Pieces.bolt(self, n, p + b, bas * Basis(Vector3.RIGHT, PI / 2 * out_z), 0.85)

var _logs := []       ## sorties de collecteur, une par banc : [position, direction]

## Collecteur : log en fonte côté turbo, quatre-en-un tubulaire sinon.
func _collect(n: Node3D, pts: Array, bas: Basis, out_z: float, rad: float, m: String, iron: bool, nb: int) -> void:
	if iron:
		var a: Vector3 = pts[0] - Vector3(rad * 1.2, 0, 0)
		var b: Vector3 = pts[-1] + Vector3(rad * 1.2, 0, 0)
		var twin1 := nb == 1 and spec.induction == "biturbo"
		for seg in ([[a, pts[pts.size() / 2 - 1] + Vector3(rad * 1.2, 0, 0)], [pts[pts.size() / 2] - Vector3(rad * 1.2, 0, 0), b]] if twin1 else [[a, b]]):
			var A: Vector3 = seg[0]; var B: Vector3 = seg[1]
			Kit.add(n, Geo.tube([A, A.lerp(B, 0.04), A.lerp(B, 0.5), A.lerp(B, 0.96), B], [rad * 0.7, rad * 1.3, rad * 1.55, rad * 1.3, rad * 0.7], 16), _m(m))
			_logs.append(A.lerp(B, 0.5))
		return
	var c := Vector3.ZERO
	for p: Vector3 in pts: c += p
	c /= pts.size()
	var r := rad * (1.15 + 0.22 * pts.size())
	var e := Vector3(length * 0.5 - 0.02, c.y - 0.045, c.z)
	var s := c + Vector3(-rad, 0.006, 0)
	Kit.add(n, Geo.tube([s, c + Vector3(rad * 1.5, -0.012, 0), c.lerp(e, 0.6), e], [r * 0.95, r, rad * 1.7, rad * 1.6], 18), _m(m))
	Kit.add(n, Geo.torus(rad * 1.72, 0.0022, 20, 6), _m("acier"), c.lerp(e, 0.62), Pieces.X)
	Kit.add(n, Geo.extr(Geo.hull([[Vector2.ZERO, rad * 1.9], [Vector2(rad * 2.3, 0), 0.010], [Vector2(-rad * 2.3, 0), 0.010]], 24), 0.010, 0.002), _m("fonte"), e)
	for q: float in [-1.0, 1.0]: Pieces.bolt(self, n, e + Vector3(-0.005, 0, q * rad * 2.3), Basis(Vector3.BACK, PI / 2))
	_logs.append(e)

func _top_cover(n: Node3D, nb: int, wide: float, head_h: float) -> void:
	var s := spec
	var label := func(y: float, w: float) -> void:
		var tx := TextMesh.new()
		tx.text = s.name.left(16)
		tx.font_size = 16
		tx.pixel_size = minf(length * w / (tx.text.length() * 9.0), 0.0024)
		tx.depth = 0.003
		Kit.add(n, tx, _m("alu_usine"), Vector3(0, y, 0), Vector3(-PI / 2, 0, 0))
	if s.year0 >= 1996 and s.hp > 60 and nb == 1:
		var y := deck + head_h + 0.104
		var w := wide * 0.5
		var o := Geo.fillet([Vector3(-w * 0.96, -0.022, 0.002), Vector3(-w * 0.90, -0.022, 0.001), Vector3(-w * 0.86, 0.0, 0.006), Vector3(w * 0.86, 0.0, 0.006), Vector3(w * 0.90, -0.022, 0.001), Vector3(w * 0.96, -0.022, 0.002), Vector3(w * 0.95, 0.004, 0.012), Vector3(w * 0.55, 0.015, 0.02), Vector3(-w * 0.55, 0.015, 0.02), Vector3(-w * 0.95, 0.004, 0.012)], 4)
		Kit.add(n, Geo.extr(o, length * 0.93, 0.008, 3), _m("plastique"), Vector3(0, y, 0)).name = "capot"
		for sg: float in [-1.0, 1.0]:
			for k in 3: Kit.add(n, Geo.extr(Geo.rect(0.004, 0.005, 0.0015, 2), length * 0.86, 0.002), _m("plastique"), Vector3(0, y + 0.013 - k * 0.0025, sg * w * (0.50 + k * 0.11)))
			for e: float in [-1.0, 1.0]: Kit.add(n, Geo.lathe(Pieces.P([0, 0, 0.009, 0, 0.0085, 0.003, 0.004, 0.0035, 0.0035, 0.002, 0, 0.002]), 16), _m("acier"), Vector3(e * length * 0.41, y + 0.013, sg * w * 0.34))
		label.call(y + 0.0155, 0.62)
	elif s.year0 >= 1996 and nb > 1 and s.layout != "F":
		var y := _topy(head_h) + 0.186
		var o := Geo.fillet([Vector3(-0.128, -0.030, 0.002), Vector3(-0.120, -0.030, 0.001), Vector3(-0.112, -0.004, 0.006), Vector3(0.112, -0.004, 0.006), Vector3(0.120, -0.030, 0.001), Vector3(0.128, -0.030, 0.002), Vector3(0.120, 0.004, 0.012), Vector3(0.066, 0.016, 0.02), Vector3(-0.066, 0.016, 0.02), Vector3(-0.120, 0.004, 0.012)], 4)
		Kit.add(n, Geo.extr(o, length * 0.72, 0.009, 3), _m("plastique"), Vector3(0, y, 0))
		for sg: float in [-1.0, 1.0]:
			for k in 4: Kit.add(n, Geo.extr(Geo.rect(0.004, 0.005, 0.0015, 2), length * 0.64, 0.002), _m("plastique"), Vector3(0, y + 0.0145 - k * 0.0028, sg * (0.060 + k * 0.012)))
		label.call(y + 0.0165, 0.5)
	elif s.feed == "carbu" and s.has_turbo():
		# carburateur soufflé : boîte à air sous pression
		Kit.add(n, Geo.extr(Geo.rect(0.085, 0.060, 0.022, 5), 0.11, 0.014, 3), _m("alu_brut"), _carb + Vector3(0.0, 0.092, 0))
		for e: float in [-1.0, 1.0]: Pieces.bolt(self, n, _carb + Vector3(e * 0.03, 0.122, 0), Basis.IDENTITY, 0.9)
	elif s.feed == "carbu":
		Pieces.round_filter(self, n, _carb + Vector3(0, 0.098, 0), clampf(length * 0.4, 0.085, 0.15), nb > 1 and s.cyl >= 8)
	elif nb > 1 and s.layout != "F":
		# plaque de collecteur gravée
		Kit.add(n, Geo.extr(Geo.rect(0.10, 0.008, 0.003, 2), length * 0.62, 0.003), _m("noir_craquele"), Vector3(0, _tb.y + 0.050, 0))
		for k in 4: Pieces.bolt(self, n, Vector3(length * (-0.28 if k < 2 else 0.28), _tb.y + 0.053, 0.040 if k % 2 else -0.040), Basis.IDENTITY, 0.8)
		label.call(_tb.y + 0.0545, 0.42)
	else:
		var y2 := _topy(head_h) + (0.10 if nb == 1 else 0.17)
		Kit.add(n, Geo.extr(Geo.rect(0.05, 0.008, 0.003, 2), length * 0.8, 0.003), _m("noir"), Vector3(0, y2 - 0.02, 0))

func _topy(head_h: float) -> float: return (_bank[0].transform.basis * Vector3(0, deck + head_h, 0)).y

## Faisceau sous gaine annelée, avec une dérivation par cylindre.
func _loom(nb: int, wide: float, head_h: float) -> void:
	if not (spec.has_ecu() and parts.has("injecteurs")): return
	var h: Node3D = parts["injecteurs"]
	var y := deck + head_h * 0.98 + 0.058 if nb == 1 else _topy(head_h) + 0.045
	var z := -(wide * 0.55 + 0.062) if nb == 1 else 0.165
	if spec.layout == "F": y = deck * 0.95 + 0.075; z = 0.12
	Kit.add(h, Geo.tube([Vector3(-length * 0.46, y - 0.01, z), Vector3(-length * 0.1, y + 0.008, z - 0.004), Vector3(length * 0.2, y, z), Vector3(length * 0.48, y + 0.004, z), Vector3(length * 0.5 + 0.09, y - 0.08, z - 0.03), Vector3(length * 0.5 + 0.14, y - 0.25, z - 0.05)], 0.0085, 10, 0.0055), _m("plastique"))
	var c := spec.cyl / nb
	for i in c:
		var x := lerpf(-length * 0.42, length * 0.42, (i + 0.5) / float(c))
		Kit.add(h, Geo.tube([Vector3(x, y, z), Vector3(x + 0.012, y + 0.012, z + 0.018), Vector3(x + 0.006, y - 0.006, z + 0.040)], 0.0034, 6), _m("caoutchouc"))
		if i % 2: Kit.add(h, Geo.lathe(Pieces.P([0.0095, -0.006, 0.0098, 0.0, 0.0095, 0.006]), 12), _m("noir"), Vector3(x + 0.02, y + 0.002, z - 0.001), Pieces.X)

func _cyl_at(bk: int, k: int, nb: int, per: int) -> int:
	if spec.layout == "W": return bk * 8 + k
	if nb == 1: return k
	if spec.odd_even: return k * nb + bk
	return bk * per + k

func _make_piston(g: Node3D, c: int, bore: float, _pn: Node3D, _bn: Node3D) -> void:
	var r := bore * 0.5 * 0.97
	var hh := bore * 0.62
	var pr := PackedVector2Array([Vector2(0.0, -hh * 0.1), Vector2(r * 0.85, -hh * 0.5), Vector2(r * 0.985, -hh * 0.5)])
	for k in [2, 1, 0]:
		var y: float = hh * (0.30 - k * 0.11)
		pr.append_array([Vector2(r, y - 0.002), Vector2(r * 0.93, y - 0.0018), Vector2(r * 0.93, y - 0.0012), Vector2(r * 0.997, y - 0.0011), Vector2(r * 0.997, y + 0.0011), Vector2(r * 0.93, y + 0.0012), Vector2(r * 0.93, y + 0.0018), Vector2(r, y + 0.002)])
	pr.append_array([Vector2(r, hh * 0.43), Vector2(r * 0.97, hh * 0.45), Vector2(r * 0.72, hh * 0.45), Vector2(r * 0.62, hh * 0.40), Vector2(0, hh * 0.39)])
	var p := Kit.add(g, Geo.lathe(pr, 28), _m("piston*"))
	var rod := Node3D.new()
	g.add_child(rod)
	# bielle en I, chapeau et vis
	var o := Geo.fillet([Vector3(-_r * 0.62, 0.0, 0.004), Vector3(_r * 0.62, 0.0, 0.004), Vector3(_r * 0.60, _r * 0.45, 0.01), Vector3(bore * 0.085, _r * 1.1, 0.02), Vector3(bore * 0.068, _rod - bore * 0.13, 0.01), Vector3(-bore * 0.068, _rod - bore * 0.13, 0.01), Vector3(-bore * 0.085, _r * 1.1, 0.02), Vector3(-_r * 0.60, _r * 0.45, 0.01)], 3)
	Kit.add(rod, Geo.extr(o, 0.007, 0.001, 1), _m("fonte*"))
	for sg: float in [-1.0, 1.0]:
		var e := Kit.add(rod, Kit.box(Vector3(0.018, _rod - _r * 1.1 - bore * 0.12, 0.004), 0.001), _m("fonte*"), Vector3(0, (_rod + _r * 1.1 - bore * 0.12) * 0.5, sg * bore * 0.074))
		e.rotation.x = -sg * 0.012
		Kit.add(rod, Geo.cyl(0.0048, _r * 0.95, 8), _m("acier*"), Vector3(0, -_r * 0.12, sg * _r * 0.56))
	Kit.add(rod, Geo.lathe(PackedVector2Array([Vector2(_r * 0.50, -0.0105), Vector2(_r * 0.68, -0.0105), Vector2(_r * 0.68, 0.0105), Vector2(_r * 0.50, 0.0105)]), 26), _m("fonte*"), Vector3.ZERO, Pieces.X)
	Kit.add(rod, Geo.cyl(bore * 0.165, 0.024, 18), _m("fonte*"), Vector3(0, _rod, 0), Pieces.X)
	Kit.add(rod, Geo.cyl(_r * 0.52, 0.0225, 22), _m("cuivre*"), Vector3.ZERO, Pieces.X)
	Kit.add(rod, Geo.cyl(bore * 0.115, bore * 0.78, 16), _m("acier*"), Vector3(0, _rod, 0), Pieces.X)
	var throw_n := Node3D.new()
	g.add_child(throw_n)
	Kit.add(throw_n, Geo.cyl(_r * 0.48, 0.034, 20), _m("acier*"), Vector3(0, _r, 0), Pieces.X)
	var web := PackedVector2Array()
	for k in 13: web.append(Vector2.from_angle(PI + PI * k / 12.0) * _r * 1.32)
	web.append_array(PackedVector2Array([Vector2(_r * 0.62, _r * 0.35), Vector2(_r * 0.52, _r * 1.35), Vector2(0.0, _r * 1.52), Vector2(-_r * 0.52, _r * 1.35), Vector2(-_r * 0.62, _r * 0.35)]))
	for sg: float in [-1.0, 1.0]: Kit.add(throw_n, Geo.extr(web, 0.010, 0.0025), _m("fonte*"), Vector3(sg * 0.0195, 0, 0))
	Kit.add(throw_n, Geo.cyl(_r * 0.55, minf(bore, 0.075), 20), _m("acier*"), Vector3.ZERO, Pieces.X)
	var fl := Kit.add(g, Geo.cyl(bore * 0.40, 0.02, 16), Kit.glow(Color(1.0, 0.55, 0.12), 3.0), Vector3(0, deck - 0.012, 0))
	fl.visible = false
	var valves: Array = []
	if spec.valvetrain != "Lumières":
		for sg: float in [-1.0, 1.0]:
			for q: float in ([-0.22, 0.22] if spec.valves >= 4 else [0.0]):
				var v := Kit.add(g, Geo.lathe(Pieces.P([0, 0, bore * 0.17, 0, bore * 0.17, 0.002, bore * 0.10, 0.007, 0.0045, 0.018, 0.0035, 0.024, 0.0035, 0.055, 0.011, 0.056, 0.011, 0.082, 0.0035, 0.084, 0.0035, 0.09, 0, 0.09]), 16), _m("acier*"), Vector3(bore * q, deck, sg * bore * 0.23), Vector3(sg * 0.18, 0, 0))
				valves.append([v, sg])
				_with_head.append(v)
	_pist.append([p, rod, throw_n, fl, valves, c])

func _build_intake(intake: Node3D, injs: Node3D, runners: Array, nb: int, wide: float, head_h: float) -> void:
	var s := spec
	var bore := s.bore * 0.001
	var rad := clampf(bore * 0.22, 0.014, 0.027)
	var mt := "plastique" if s.year0 >= 1998 and s.hp < 330 else "alu_brut"
	var turbo := s.is_boosted() and s.induction != "compresseur"
	var thr := _part("papillon", Vector3(-0.35, 0.2, -0.2)) if _has("papillon") else null
	var maf := _part("debitmetre", Vector3(-0.6, 0.15, -0.25)) if _has("debitmetre") else null
	var ral := _part("ralenti", Vector3(-0.3, 0.35, -0.3)) if _has("ralenti") else null
	var tb := Vector3.ZERO
	var plenum := func(c: Vector3, l: float, w: float, h: float) -> void:
		Kit.add(intake, Geo.extr(Geo.rect(w, h, minf(w, h) * 0.42, 6), l, minf(w, h) * 0.24, 4), _m(mt), c)
		if mt == "plastique":
			Kit.add(intake, Geo.extr(Geo.rect(w + 0.012, 0.007, 0.002, 2), l * 0.94, 0.002), _m(mt), c)
			for k in 7: Kit.add(intake, Geo.extr(Geo.rect(w + 0.004, h + 0.005, minf(w, h) * 0.42, 5), 0.004, 0.0015, 1), _m(mt), c + Vector3(lerpf(-l * 0.40, l * 0.40, k / 6.0), 0, 0))
		else:
			Kit.add(intake, Geo.extr(Geo.rect(w * 0.40, 0.004, 0.001, 2), l * 0.72, 0.001, 1), _m("alu_usine"), c + Vector3(0, h * 0.5 + 0.001, 0))
			for k in 4: Pieces.bolt(self, intake, c + Vector3(lerpf(-l * 0.33, l * 0.33, k / 3.0), h * 0.5 + 0.002, 0), Basis.IDENTITY, 0.7)
	var foot := func(r: Array) -> void:
		var b: Basis = r[1]
		var o: float = -r[4]
		var i := Kit.add(intake, Geo.extr(Geo.rect(rad * 3.4, rad * 2.8, rad * 0.8), 0.009, 0.002), _m("alu_brut" if mt != "plastique" else mt))
		i.transform = Transform3D(b * Basis(Vector3.UP, PI / 2), (r[0] as Vector3) + b * Vector3(0, 0, o * 0.006))
		for q: float in [-1.0, 1.0]: Pieces.bolt(self, intake, (r[0] as Vector3) + b * Vector3(q * rad * 1.35, q * rad * 1.0, o * 0.010), b * Basis(Vector3.RIGHT, PI / 2 * o), 0.75)
	for r in runners: foot.call(r)
	if nb == 1:
		var y := deck + head_h * 0.6
		var z := -(wide * 0.55 + 0.17)
		if s.feed == "carbu": z = -(wide * 0.55 + 0.10)
		for r in runners:
			var p: Vector3 = r[0]
			var px := lerpf(p.x, 0.0, 0.35) if s.feed == "carbu" else p.x * 0.96
			Kit.add(intake, Geo.tube([p, p + Vector3(0, 0.012, -0.05), Vector3(px, y + 0.058, z + 0.045), Vector3(px, y + 0.02, z)], [rad, rad, rad * 1.02, rad * 1.2], 14), _m(mt))
		if s.feed != "carbu" or s.has_turbo(): plenum.call(Vector3(0, y, z), length * 0.96, 0.098, 0.100)
		tb = Vector3(-length * 0.5 - 0.02, y, z)
		if injs and s.is_rotary(): Pieces.rail(self, injs, Vector3(0, 0.166, -0.154), length * 0.80, false)
	elif s.layout == "F":
		var y := deck * 0.95
		plenum.call(Vector3(0, y, 0), length * 0.78, 0.2, 0.085)
		for r in runners:
			var p: Vector3 = r[0]
			Kit.add(intake, Geo.tube([p, p + Vector3(0, 0.06, 0), Vector3(p.x, y, p.z * 0.5), Vector3(p.x * 0.8, y, 0.06 * signf(p.z))], rad, 14), _m(mt))
		tb = Vector3(-length * 0.42, y, 0)
	else:
		var y: float = runners[0][0].y + 0.13
		if s.induction != "compresseur": plenum.call(Vector3(0, y, 0), length * 0.88, 0.17, 0.090)
		for r in runners:
			var p: Vector3 = r[0]
			var sg := signf(p.z) if absf(p.z) > 0.001 else (1.0 if r[2] == 0 else -1.0)
			Kit.add(intake, Geo.tube([p, p + Vector3(0, 0.05, -0.01 * sg), Vector3(p.x, y - 0.005, sg * 0.112), Vector3(p.x, y, sg * 0.05)], [rad, rad, rad, rad * 1.15], 14), _m(mt))
		tb = Vector3(-length * 0.43 - 0.02, y, 0)
	_tb = tb
	if _has("carburateur"):
		var ca := _part("carburateur", Vector3(0, 0.5, -0.3))
		var cp := Vector3(0, deck + head_h * 0.6 + 0.09, -(wide * 0.55 + 0.10)) if nb == 1 else Vector3(0, deck * 0.95 + 0.10, 0)
		_carb = cp
		if s.has_turbo(): _tb = cp + Vector3(-0.030, 0.092, 0)
		Kit.add(intake, Geo.extr(Geo.rect(0.075, 0.075, 0.02), 0.09, 0.008), _m("alu_brut"), cp + Vector3(0, -0.092, 0), UPRIGHT)
		Pieces.carb(self, ca, cp)
	if thr: Pieces.throttle(self, thr, tb + Vector3(-0.02, 0, 0), 0.036, s.year0 >= 2000)
	if ral:
		Kit.add(ral, Geo.lathe(Pieces.P([0, -0.03, 0.012, -0.03, 0.016, -0.026, 0.016, 0.012, 0.013, 0.014, 0.013, 0.030, 0, 0.030]), 20), _m("acier"), tb + Vector3(0.05, 0.075, 0), Pieces.X)
		Pieces.plug(self, ral, tb + Vector3(0.085, 0.075, 0), Basis(Vector3.BACK, -PI / 2))
	if maf and not turbo: Pieces.inlet(self, maf, tb + Vector3(-0.055, 0, 0), 0.036, s.hp > 250)

var _tb := Vector3.ZERO     ## papillon
var _carb := Vector3.ZERO

func _build_boost(nb: int, wide: float, head_h: float, sidez: float) -> void:
	var s := spec
	var maf: Node3D = parts.get("debitmetre")
	if s.induction == "compresseur":
		var y := _topy(head_h) * 0.0 + deck * cos(deg_to_rad(s.angle * 0.5)) + 0.22
		var n := parts["admission"] as Node3D
		var c := Vector3(0, y + 0.02, 0)
		Kit.add(n, Geo.extr(Geo.fillet([Vector3(-0.105, -0.06, 0.012), Vector3(0.105, -0.06, 0.012), Vector3(0.100, 0.035, 0.045), Vector3(0.055, 0.062, 0.03), Vector3(-0.055, 0.062, 0.03), Vector3(-0.100, 0.035, 0.045)], 6), length * 0.74, 0.012, 3), _m("noir_craquele"), c)
		for k in 9: Kit.add(n, Geo.extr(Geo.fillet([Vector3(-0.108, -0.056, 0.012), Vector3(0.108, -0.056, 0.012), Vector3(0.104, 0.036, 0.045), Vector3(0.057, 0.066, 0.03), Vector3(-0.057, 0.066, 0.03), Vector3(-0.104, 0.036, 0.045)], 6), 0.006, 0.002, 1), _m("noir_craquele"), c + Vector3(lerpf(-length * 0.33, length * 0.33, k / 8.0), 0, 0))
		for e: float in [-1.0, 1.0]: Kit.add(n, Geo.extr(Geo.rect(0.222, 0.132, 0.03), 0.012, 0.003), _m("alu_usine"), c + Vector3(e * length * 0.375, 0, 0))
		Kit.add(n, Geo.lathe(Pieces.P([0, -0.06, 0.030, -0.06, 0.055, -0.05, 0.058, 0]), 32), _m("alu_brut"), Vector3(-length * 0.375, y, 0), Pieces.X)
		for k in 8:
			var a := TAU * k / 8
			Pieces.bolt(self, n, Vector3(-length * 0.375 - 0.006, y + 0.02 + sin(a) * 0.052, cos(a) * 0.095), Basis(Vector3.BACK, PI / 2), 0.8)
		Pieces.pulley(self, n, Vector3(-length * 0.5 - 0.05, y, 0), 0.045, 0.036, 2.4, 5)
		return
	var t := _part("turbo", Vector3(0.1, -0.1, 0.85))
	var wg := _part("wastegate", Vector3(0.3, 0.05, 1.05))
	var hose := _part("durite_turbo", Vector3(-0.45, 0.1, 0.65))
	var size := clampf(0.75 + s.hp / float(maxi(nb, 1)) / 500.0, 0.8, 1.35)
	var twin := s.induction == "biturbo"
	var spots: Array = []
	if nb == 1:
		var y := deck - 0.055
		if twin: spots = [Vector3(-length * 0.20, y, sidez), Vector3(length * 0.26, y, sidez)]
		else: spots = [Vector3(length * 0.12, y, sidez)]
	else:
		var e := _bank[0].transform.basis * Vector3(0, deck * 0.65, wide * 0.54)
		spots = [Vector3(length * 0.25, e.y - 0.11, absf(e.z) + 0.11)]
		if twin: spots.append(Vector3(length * 0.25, e.y - 0.11, -absf(e.z) - 0.11))
		if s.layout == "W": spots.append_array([Vector3(-length * 0.3, e.y - 0.11, absf(e.z) + 0.11), Vector3(-length * 0.3, e.y - 0.11, -absf(e.z) - 0.11)])
		if s.layout == "F" and not twin: spots = [Vector3(length * 0.35, deck * 0.95 + 0.05, -0.19)]
	_place_turbos(t, wg, hose, maf, spots, size, nb)

func _place_turbos(t: Node3D, wg: Node3D, hose: Node3D, maf: Node3D, spots: Array, size: float, nb: int) -> void:
	var s := spec
	var exh: Node3D = parts["echappement"]
	var hm := "bleu_silicone" if s.hp > 250 and s.year0 < 2005 else "caoutchouc"
	var front := -length * 0.5
	var i := 0
	for p: Vector3 in spots:
		var sg := signf(p.z)
		var q := Pieces.turbo(self, t, p, size, sg)
		Pieces.actuator(self, wg, p, size, sg)
		# gaz : du collecteur le plus proche à la turbine
		if not _logs.is_empty():
			var l: Vector3 = _logs[0]
			for e: Vector3 in _logs:
				if absf(e.z - p.z) + absf(e.x - p.x) * 0.5 < absf(l.z - p.z) + absf(l.x - p.x) * 0.5: l = e
			var g: Vector3 = q[2]
			var a := Vector3(clampf(g.x, l.x - length * 0.4, l.x + length * 0.4), l.y, l.z)
			if spec.is_rotary(): a = l
			Kit.add(exh, Geo.tube([a, a.lerp(g, 0.45) + Vector3(0, minf(a.y - g.y, 0.0) * 0.2, 0), g + Vector3(0, 0, -sg * 0.018), g], 0.024 * size, 14), _m("rouille" if s.hp < 300 or s.year0 < 2000 else "inox"))
		# air : compresseur, échangeur, papillon
		var o: Vector3 = q[1]
		var r := (0.025 if nb == 1 else 0.020) * size
		var low := Vector3(front - 0.09, minf(o.y - 0.05, _r * 2.0) - 0.02 * (i % 2), p.z + 0.035 * sg)
		if nb == 1 and not s.is_rotary() and _has("radiateur"):
			var cx := front - 0.46
			if i == 0:
				var w := clampf(0.36 + s.hp / 1500.0, 0.4, 0.62)
				Pieces.cooler(self, hose, Vector3(cx, deck * 0.12, 0), w, 0.16)
				Pieces.hose(self, hose, [o, o + Vector3(-0.02, -0.035, 0.0), Vector3(lerpf(o.x, low.x, 0.5), low.y, low.z), low, Vector3(cx + 0.10, deck * 0.12, w * 0.5 + 0.10), Vector3(cx + 0.02, deck * 0.12, w * 0.5 + 0.045)], r, hm)
				Pieces.hose(self, hose, [Vector3(cx + 0.02, deck * 0.12, -w * 0.5 - 0.045), Vector3(cx + 0.10, deck * 0.14, -w * 0.5 - 0.10), Vector3(front - 0.16, _tb.y - 0.03, _tb.z - 0.03), _tb + Vector3(-0.09, 0, 0), _tb + Vector3(-0.045, 0, 0)], 0.034, hm)
			else: Pieces.hose(self, hose, [o, o + Vector3(-0.02, -0.03, 0.0), Vector3(lerpf(o.x, spots[0].x, 0.5), low.y - 0.03, low.z), Vector3(spots[0].x - 0.10, low.y - 0.005, low.z)], r, hm)
		else:
			var up := _tb + Vector3(-0.11, 0.0, 0.055 * sg)
			var ox := front - 0.075 - 0.0 * i
			if i < 2: Pieces.hose(self, hose, [o, o + Vector3(-0.03, -0.03 if nb > 1 else 0.02, 0.01 * sg), Vector3(ox + 0.03, p.y - 0.01, p.z + 0.02 * sg), Vector3(ox - 0.040, lerpf(p.y, up.y, 0.55), p.z * 0.58), up + Vector3(0.0, -0.035, 0.035 * sg), up, _tb + Vector3(-0.05, 0, 0.012 * sg)], r, hm)
			else: Pieces.hose(self, hose, [o, o + Vector3(0.02, -0.04, 0.0), Vector3(p.x + 0.12, o.y - 0.04, o.z), Vector3(spots[i - 2].x - 0.05, o.y - 0.02, o.z)], r, hm)
		if maf and i == (0 if spots.size() < 3 else 2): Pieces.inlet(self, maf, (q[0] as Vector3) + Vector3(-0.004, 0, 0), 0.0295 * size, s.hp > 250)
		elif i == 0 and not maf: Pieces.inlet(self, hose, (q[0] as Vector3) + Vector3(-0.004, 0, 0), 0.0295 * size, false)
		elif i > 0: Pieces.hose(self, hose, [q[0], q[0] + Vector3(-0.03, 0, 0), q[0] + Vector3(-0.07, 0.03, 0), q[0] + Vector3(-0.09, 0.09, -0.02 * sg)], 0.0295 * size, "caoutchouc")
		_turbo_out.append([q[3], sg])
		i += 1

var _turbo_out := []

## Transmission rompue : le brin pend de la poulie d'arbre à cames et s'est tassé autour du vilebrequin.
func _torn(n: Node3D, c: Vector2, pr: float, x: float, link: bool) -> Node3D:
	var d := c.normalized()
	var out := Vector2(d.y, -d.x)
	var g := pr + 0.0035
	var pts := []
	for q in [[c - out * (g + 0.003) - d * 0.060, 0.004], [c - out * g, 0.0], [c + (d - out) * g * 0.72, 0.0], [c + d * g, 0.0], [c + (d + out) * g * 0.72, 0.0], [c + out * (g + 0.002), 0.0],
		[c * 0.76 + out * (g + 0.020), -0.012], [c * 0.50 + out * (g + 0.030), -0.055], [c * 0.22 + out * (g + 0.018), -0.092], [Vector2(0.050, -0.035), -0.104], [Vector2(0.030, -0.120), -0.100],
		[Vector2(0.062, -0.185), -0.088], [Vector2(0.040, -0.245), -0.094]]:
		var p: Vector2 = q[0]
		pts.append(Vector3(x + (q[1] as float) * (0.6 if link else 1.0), p.y, p.x))
	var t := Kit.add(n, Geo.ribbon(pts, 0.012 if link else 0.018, 0.0032, Vector3(x, c.y, c.x), Vector2(0.60, 0.74), 1.5, link), _m("acier" if link else "caoutchouc"))
	t.set_meta("solo", true)
	t.hide()
	if not link:
		# fibres de verre arrachées aux deux bouts
		var v := PackedVector3Array(); var nn := PackedVector3Array()
		for e in [[pts[0], (pts[0] - pts[1]).normalized()], [pts[-1], (pts[-1] - pts[-2]).normalized()]]:
			for k in 9:
				var a: Vector3 = e[0] + Vector3((k - 4) * 0.0019, 0, 0)
				var l := 0.012 + 0.016 * absf(sin(k * 2.7))
				var b: Vector3 = a + e[1] * l + Vector3(sin(k * 3.1) * 0.008, -l * 0.35, cos(k * 4.3) * 0.007)
				var q := Geo.arrays(Geo.tube([a - e[1] * 0.004, a.lerp(b, 0.5) + e[1] * 0.003, b], 0.00055, 5))
				v.append_array(q[0]); nn.append_array(q[1])
		var f := MeshInstance3D.new()
		f.mesh = Geo.make(v, nn)
		f.material_override = _m("papier")
		t.add_child(f)
	return t

## Chaîne, pignons et patins sous le carter coulé : on les voit carter déposé.
func _chain(bk: int, cams: Array, x: float) -> void:
	var n := Node3D.new()
	n.name = "chaine%d" % bk
	add_child(n)
	if spec.valvetrain == "Culbuté":
		if bk > 0: return
		cams = [Vector2(0, _r * 2.0 + 0.035)]
	var ci := [[Vector2.ZERO, 0.026]]
	for c: Vector2 in cams: ci.append([c, 0.040])
	var k := 0
	for q in ci:
		var r: float = q[1]
		var p := Vector3(x, (q[0] as Vector2).y, (q[0] as Vector2).x)
		var pg := Kit.add(n, Geo.lathe(Pieces.P([0, -0.007, r * 0.42, -0.007, r * 0.46, -0.003, r - 0.004, -0.003, r + 0.002, 0.0, r - 0.004, 0.003, 0, 0.004]), int(r * TAU / 0.008) * 3, int(r * TAU / 0.008), 0.05), _m("acier*"), p, Pieces.X)
		_spin.append([pg, 1.0 if k == 0 else 0.5])
		if k > 0:
			Kit.add(pg, Geo.lathe(Pieces.P([0, 0, 0.0095, 0, 0.0095, 0.007, 0, 0.007]), 6), _m("boulon*"), Vector3(0, -0.014, 0))
			if spec.valvetrain != "Culbuté": _with_head.append(pg); _inner.append(pg)
		k += 1
	var whole := Kit.add(n, Geo.chain(ci, 0.012), _m("acier"), Vector3(x, 0, 0))
	whole.set_meta("solo", true)
	# patins de guidage en nylon, le long du brin tendu et du brin mou
	var top: Vector2 = cams[-1]
	var d := top.normalized(); var out := Vector2(d.y, -d.x)
	var span := top.length() - 0.075
	if span > 0.05:
		for sg: float in [-1.0, 1.0]:
			var e: Vector2 = (cams[0] if sg < 0.0 else cams[-1])
			var a := out * 0.026 * sg + d * 0.03; var b := e + out * 0.040 * sg - d * 0.045
			var m := a.lerp(b, 0.5)
			var g := Kit.add(n, Geo.extr(Geo.fillet([Vector3(-0.004, -a.distance_to(b) * 0.46, 0.001), Vector3(0.003, -a.distance_to(b) * 0.46, 0.002), Vector3(0.008, 0, 0.03), Vector3(0.003, a.distance_to(b) * 0.46, 0.002), Vector3(-0.004, a.distance_to(b) * 0.46, 0.001)], 3), 0.014, 0.001), _m("orange" if sg > 0.0 else "noir"), Vector3(x, 0, 0) + Vector3(0, (m + out * 0.012 * sg).y, (m + out * 0.012 * sg).x))
			g.rotation.x = -atan2((b - a).x, (b - a).y) + (PI if sg < 0.0 else 0.0)
	_cam_drive.append([whole, _torn(n, cams[-1], 0.040, x, true)])
	_inner.append(n)
	Kit.merge(n, [], [])

func broken_drive() -> bool: return _snap >= 0.0

func _accessories(nb: int, wide: float, head_h: float, cw: float) -> void:
	var s := spec
	var fx_ := -length * 0.5
	var topy := deck + head_h if nb == 1 else _topy(head_h)
	var sidez := cw * 0.5 + 0.075
	var dual := s.valvetrain == "DACT"
	# distribution
	if _has("distribution"):
		var d := _part("distribution", Vector3(-0.5, 0.1, 0))
		for bk in _bank.size():
			var ba := _bank[bk].transform.basis
			var h := deck + head_h * 0.86
			var cams := []
			for sg: float in ([-1.0, 1.0] if dual else [0.0]):
				var c := ba * Vector3(0, h, sg * wide * 0.29)
				cams.append(Vector2(c.z, c.y))
			if s.drive in ["courroie", "humide"]:
				# tôle arrière, poulies crantées, galet tendeur et courroie
				var pr := minf(0.05, wide * 0.29 - 0.004) if dual else 0.05
				var ci := [[Vector2.ZERO, 0.027]]
				var bp := [[Vector2.ZERO, 0.045]]
				for c: Vector2 in cams:
					ci.append([c, pr]); bp.append([c, pr + 0.014])
					var pu := Kit.add(d, Geo.lathe(Pieces.P([0, -0.008, pr * 0.30, -0.008, pr * 0.32, -0.003, pr * 0.78, -0.003, pr * 0.82, -0.010, pr, -0.010, pr, 0.010, 0, 0.010]), 112, 28, 0.035), _m("alu_usine*"), Vector3(fx_ - 0.020, c.y, c.x), Pieces.X)
					for k in 5: Kit.add(pu, Geo.cyl(pr * 0.13, 0.003, 12), _m("trou"), Vector3(cos(TAU * k / 5), 0, sin(TAU * k / 5)) * pr * 0.55 + Vector3(0, -0.0035, 0))
					Kit.add(pu, Geo.lathe(Pieces.P([0, 0, 0.009, 0, 0.009, 0.008, 0, 0.008]), 6), _m("boulon*"), Vector3(0, -0.016, 0))
					_spin.append([pu, 0.5])
				var tp := ba * Vector3(0, deck * 0.52, wide * 0.30)
				ci.append([Vector2(tp.z, tp.y), 0.026])
				Kit.add(d, Geo.lathe(Pieces.P([0, -0.013, 0.010, -0.013, 0.011, -0.008, 0.024, -0.008, 0.026, -0.011, 0.026, 0.011, 0, 0.011]), 28), _m("acier"), Vector3(fx_ - 0.020, tp.y, tp.z), Pieces.X)
				_shell.append(Kit.add(d, Geo.extr(Geo.hull(bp, 32), 0.004, 0.001, 1), _m("zinc"), Vector3(fx_ - 0.004, 0, 0)))
				var whole := Kit.add(d, Geo.belt(ci, 0.018, 0.0032, true), _m("caoutchouc"), Vector3(fx_ - 0.020, 0, 0))
				whole.set_meta("solo", true)
				_cam_drive.append([whole, _torn(d, cams[-1], pr, fx_ - 0.020, false)])
			else:
				var ci := [[Vector2.ZERO, 0.052]]
				for c: Vector2 in cams: ci.append([c, 0.046])
				var cov := Node3D.new()
				cov.name = "carter_chaine"
				d.add_child(cov)
				_covers.append(cov)
				var o := Geo.hull(ci, 32)
				_shell.append(Kit.add(cov, Geo.extr(o, 0.030, 0.007, 4), _m("alu_brut"), Vector3(fx_ - 0.018, 0, 0)))
				var fl := []
				for c in ci: fl.append([c[0], c[1] + 0.009])
				_shell.append(Kit.add(cov, Geo.extr(Geo.hull(fl, 32), 0.007, 0.002), _m("alu_brut"), Vector3(fx_ - 0.006, 0, 0)))
				# vis réparties sur le pourtour, nervures
				var poly := Geo.hull(fl, 32)
				var acc := 0.0
				for i in poly.size():
					var a := poly[i]; var b := poly[(i + 1) % poly.size()]
					var l := a.distance_to(b)
					while acc < l:
						var q := a.lerp(b, acc / l) * 1.0
						Pieces.bolt(self, d, Vector3(fx_ - 0.009, q.y, q.x), Basis(Vector3.BACK, PI / 2), 0.78)
						acc += 0.062
					acc -= l
				var up := (ba * Vector3.UP)
				for k in 3:
					var c0 := Vector2(up.z, up.y) * lerpf(0.10, deck * 0.92, k / 2.0)
					var rb := Kit.add(cov, Geo.extr(Geo.rect(wide * 0.62, 0.006, 0.002, 2), 0.006, 0.002), _m("alu_brut"), Vector3(fx_ - 0.034, c0.y, c0.x))
					rb.rotation.x = _bank[bk].rotation.x
					_shell.append(rb)
				Kit.merge(cov, [], _shell)
				if s.drive == "chaine": _chain(bk, cams, fx_ - 0.019)
	if _has("vvt"):
		var v := _part("vvt", Vector3(-0.65, 0.35, 0))
		for bk in _bank.size():
			var c := _bank[bk].transform.basis * Vector3(0, deck + head_h * 0.86, -wide * 0.29) + Vector3(fx_ - 0.050, 0, 0)
			Kit.add(v, Geo.lathe(Pieces.P([0, -0.012, 0.012, -0.012, 0.013, -0.006, 0.030, -0.006, 0.036, 0.0, 0.036, 0.014, 0, 0.014]), 30), _m("alu_usine"), c, Pieces.X)
			for k in 5: Pieces.bolt(self, v, c + Vector3(-0.005, cos(TAU * k / 5) * 0.022, sin(TAU * k / 5) * 0.022), Basis(Vector3.BACK, PI / 2), 0.6)
			Kit.add(v, Geo.lathe(Pieces.P([0, 0, 0.010, 0, 0.010, 0.026, 0.007, 0.030, 0, 0.030]), 16), _m("plastique"), c + Vector3(-0.01, 0.034, 0.0))
	# façade accessoires
	var crank_p := Vector3(fx_ - 0.062, 0, 0)
	Pieces.pulley(self, self, crank_p, 0.068, 0.030, 1.0, 6, "fonte*")
	var ring := Kit.add(self, Geo.lathe(Pieces.P([0.049, -0.002, 0.054, -0.002]), 32), _m("caoutchouc"), crank_p + Vector3(-0.012, 0, 0), Pieces.X)
	_spin.append([ring, 1.0])
	var alt_p := Vector3(fx_ + 0.06, _r * 1.4 + 0.05, sidez + 0.035)
	var alt := _part("alternateur", Vector3(-0.25, 0.05, 0.5))
	Pieces.alternator(self, alt, alt_p)
	Kit.add(alt, Geo.extr(Geo.hull([[Vector2(alt_p.z - 0.030, alt_p.y - 0.072), 0.013], [Vector2(cw * 0.42, -_r * 0.3), 0.016]], 16), 0.010, 0.002), _m("fonte"), Vector3(fx_ + 0.008, 0, 0))
	Kit.add(alt, Geo.cyl(0.012, 0.05, 14), _m("acier"), Vector3(fx_ - 0.03, alt_p.y, alt_p.z), Pieces.X)
	Pieces.pulley(self, alt, Vector3(crank_p.x, alt_p.y, alt_p.z), 0.028, 0.026, 2.4)
	var wp_p := Vector3(crank_p.x, minf(deck * 0.6, 0.18), 0.0)
	var belt := _part("courroie_acc", Vector3(-0.75, 0, 0))
	var bc := [[Vector2.ZERO, 0.068], [Vector2(alt_p.z, alt_p.y), 0.028], [Vector2(wp_p.z, wp_p.y), 0.046 if _has("pompe_eau") else 0.02]]
	if _has("pompe_eau"):
		var wp := _part("pompe_eau", Vector3(-0.4, -0.05, -0.2))
		Pieces.volute(self, wp, wp_p + Vector3(0.030, 0, 0), 0.82, PI * 0.35, -1.0, "alu_brut", 0.03)
		Kit.add(wp, Geo.lathe(Pieces.P([0, -0.016, 0.014, -0.016, 0.015, -0.004, 0.038, 0.0, 0.048, 0.006, 0.050, 0.022, 0, 0.022]), 30), _m("alu_brut"), wp_p + Vector3(0.024, 0, 0), Pieces.X)
		for k in 6: Pieces.bolt(self, wp, wp_p + Vector3(0.028, cos(TAU * k / 6) * 0.044, sin(TAU * k / 6) * 0.044), Basis(Vector3.BACK, PI / 2), 0.7)
		Pieces.pulley(self, wp, wp_p, 0.046, 0.026, 1.3, 4)
	# compresseur de climatisation, à partir de sa généralisation
	var pump_side := s.year0 >= 1993 and s.hp > 80 and nb == 1 and not s.is_rotary() and not (s.maker in ["Ferrari"])
	if pump_side:
		var ac := Vector3(fx_ + 0.055, -_r * 0.35, -sidez - 0.018)
		Pieces.compressor(self, self, ac)
		Kit.add(self, Geo.extr(Geo.hull([[Vector2(ac.z, ac.y), 0.03], [Vector2(-cw * 0.40, _r * 0.4), 0.02], [Vector2(-cw * 0.40, -_r * 0.9), 0.02]], 18), 0.012, 0.002), _m("alu_brut"), Vector3(fx_ + 0.030, 0, 0))
		Pieces.pulley(self, self, Vector3(crank_p.x, ac.y, ac.z), 0.052, 0.026, 1.25, 3)
		bc.append([Vector2(ac.z, ac.y), 0.052])
	Kit.add(belt, Geo.belt(bc, 0.021, 0.0040), _m("caoutchouc"), Vector3(crank_p.x, 0, 0))
	# galet tendeur, à l'extérieur du brin alternateur
	var t0 := Vector2(alt_p.z, alt_p.y); var td := t0.normalized(); var tn := Vector2(td.y, -td.x)
	var tc := t0 * 0.52 + tn * (0.068 * 0.48 + 0.028 * 0.52 + 0.004 + 0.027)
	Kit.add(belt, Geo.lathe(Pieces.P([0, -0.013, 0.010, -0.013, 0.011, -0.007, 0.022, -0.006, 0.0245, -0.012, 0.0265, -0.012, 0.0265, 0.012, 0, 0.012]), 28), _m("plastique"), Vector3(crank_p.x, tc.y, tc.x), Pieces.X)
	Pieces.bolt(self, belt, Vector3(crank_p.x - 0.011, tc.y, tc.x), Basis(Vector3.BACK, PI / 2), 1.1)
	Kit.add(belt, Geo.extr(Geo.hull([[tc, 0.013], [Vector2(cw * 0.44, -_r * 0.2), 0.020]], 18), 0.014, 0.003), _m("alu_brut"), Vector3(crank_p.x + 0.022, 0, 0))
	Pieces.starter(self, _part("demarreur", Vector3(0.45, -0.1, -0.35)), Vector3(length * 0.5 - 0.075, -_r * 0.6, -sidez - 0.02))
	Pieces.battery(self, _part("batterie", Vector3(0.25, 0, -0.5), Vector3(length * 0.5 + 0.22, deck * 0.5, -0.32)))
	# refroidissement
	if _has("radiateur"):
		var hw := clampf(0.22 + s.hp / 2200.0, 0.24, 0.42)
		var rx := fx_ - 0.36
		Pieces.radiator(self, _part("radiateur", Vector3(-0.75, 0, 0), Vector3(rx, deck * 0.45, 0)), 0.40, hw * 2.0)
		Pieces.fan(self, _part("ventilateur", Vector3(-0.35, 0, 0), Vector3(rx + 0.055, deck * 0.45, 0)), 0.165, 0.37, hw * 1.72)
		var du := _part("durites", Vector3(-0.2, 0.35, -0.3))
		var yb := deck * 0.45
		var tz := -wide * 0.42 if nb == 1 else -0.03
		Pieces.hose(self, du, [Vector3(rx + 0.034, yb + 0.168, -hw * 0.75), Vector3(rx + 0.10, yb + 0.175, -hw * 0.75), Vector3(rx + 0.20, yb + 0.20, -hw * 0.6), Vector3(fx_ - 0.10, deck + 0.02, tz - 0.02), Vector3(fx_ - 0.042, deck + 0.02, tz)], 0.0205, "caoutchouc")
		Pieces.hose(self, du, [Vector3(rx + 0.034, yb - 0.168, hw * 0.75), Vector3(rx + 0.12, yb - 0.172, hw * 0.72), Vector3(fx_ - 0.14, wp_p.y - 0.10, 0.13), Vector3(wp_p.x + 0.005, wp_p.y - 0.04, 0.115), Vector3(wp_p.x + 0.045, wp_p.y - 0.005, 0.075)], 0.0205, "caoutchouc")
		var th := _part("thermostat", Vector3(-0.3, 0.5, -0.35))
		Kit.add(th, Geo.lathe(Pieces.P([0.016, -0.055, 0.019, -0.055, 0.0195, -0.050, 0.018, -0.046, 0.018, -0.020, 0.030, -0.006, 0.032, 0.004, 0.032, 0.012, 0, 0.012]), 26), _m("alu_brut"), Vector3(fx_ - 0.002, deck + 0.02, tz), Pieces.X)
		Kit.add(th, Geo.extr(Geo.hull([[Vector2.ZERO, 0.032], [Vector2(0.040, 0.0), 0.010], [Vector2(-0.040, 0.0), 0.010]], 22), 0.008, 0.002), _m("alu_brut"), Vector3(fx_ + 0.002, deck + 0.02, tz))
		for q: float in [-1.0, 1.0]: Pieces.bolt(self, th, Vector3(fx_ - 0.002, deck + 0.02, tz + q * 0.040), Basis(Vector3.BACK, PI / 2), 0.9)
	# allumage et capteurs
	if _has("allumeur"):
		var di := _part("allumeur", Vector3(0.45, 0.4, 0))
		var p := Vector3(length * 0.5 + 0.05, topy - 0.03, -wide * 0.2) if nb == 1 else Vector3(length * 0.42, topy + 0.02, 0)
		Kit.add(di, Geo.lathe(Pieces.P([0, -0.08, 0.012, -0.08, 0.013, -0.040, 0.026, -0.030, 0.034, -0.022, 0.034, 0.0, 0, 0.0]), 26), _m("alu_brut"), p)
		Kit.add(di, Geo.lathe(Pieces.P([0.036, 0, 0.0365, 0.016, 0.033, 0.026, 0.027, 0.032, 0, 0.033]), 26), _m("noir" if s.year0 < 1990 else "rouge_gaine"), p)
		Kit.add(di, Geo.lathe(Pieces.P([0, 0, 0.012, 0, 0.018, 0.004, 0.018, 0.010, 0.012, 0.014, 0, 0.014]), 20), _m("zinc"), p + Vector3(0.036, -0.012, 0), Pieces.X)
		var cap := func(q: Vector3) -> void: Kit.add(di, Geo.lathe(Pieces.P([0.0068, 0, 0.0068, 0.014, 0.0052, 0.020, 0.0052, 0.028]), 12), _m("caoutchouc"), q)
		cap.call(p + Vector3(0, 0.032, 0))
		var hv := "rouge_gaine" if s.hp > 180 else "caoutchouc"
		var k := 0
		var c := _pist.size()
		for ps in _pist:
			var gp: Node3D = (ps[0] as Node3D).get_parent()
			var bas := (gp.get_parent() as Node3D).transform.basis
			var e: Vector3 = bas * (gp.position + Vector3(0, deck + head_h + 0.012, 0))
			var a := TAU * k / c
			var f := p + Vector3(cos(a) * 0.024, 0.028, sin(a) * 0.024)
			cap.call(f)
			var boot := Kit.add(di, Geo.lathe(Pieces.P([0.0088, 0, 0.0088, 0.045, 0.0062, 0.052, 0.0062, 0.062]), 12), _m("caoutchouc"))
			boot.transform = Transform3D(bas, e)
			var t := e + bas * Vector3(0, 0.060, 0)
			var lift := 0.030 + 0.007 * (k % 3)
			Kit.add(di, Geo.tube([f + Vector3(0, 0.024, 0), f + Vector3(cos(a) * 0.012, 0.050, sin(a) * 0.012), f.lerp(t, 0.45) + Vector3(0, lift, (k - c * 0.5) * 0.005), t + bas * Vector3(0.012, 0.024, 0), t], 0.0040, 7), _m(hv))
			k += 1
		Kit.add(di, Geo.tube([p + Vector3(0, 0.058, 0), p + Vector3(0.02, 0.085, 0.02), p + Vector3(0.035, 0.06, 0.055), p + Vector3(0.035, 0.0, 0.066)], 0.0040, 7), _m(hv))
		Kit.add(di, Geo.lathe(Pieces.P([0, -0.05, 0.024, -0.05, 0.026, -0.046, 0.026, 0.020, 0.020, 0.024, 0.008, 0.034, 0.008, 0.046, 0, 0.046]), 24), _m("noir"), p + Vector3(0.035, -0.045, 0.066))
		Kit.add(di, Kit.box(Vector3(0.012, 0.018, 0.075), 0.003), _m("acier"), p + Vector3(0.020, -0.055, 0.030))
	if _has("capteur_pmh"):
		var cp := _part("capteur_pmh", Vector3(0.25, 0.1, 0.55))
		var c := Vector3(length * 0.5 - 0.020, _r * 1.0, sidez - 0.045)
		Kit.add(cp, Geo.lathe(Pieces.P([0, -0.03, 0.008, -0.03, 0.008, 0.0, 0.012, 0.001, 0.012, 0.020, 0, 0.022]), 16), _m("plastique"), c, Vector3(0.9, 0, 0))
		Pieces.plug(self, cp, c + Vector3(0, 0.012, 0.016), Basis(Vector3.RIGHT, 0.9))
	if _has("capteur_cliquetis"):
		var c := Vector3(length * 0.1, _r * 1.5, -(wide * 0.5 + 0.004) if nb == 1 else 0.0)
		var kn := _part("capteur_cliquetis", Vector3(0, 0.05, -0.6))
		Kit.add(kn, Geo.lathe(Pieces.P([0, 0, 0.0145, 0, 0.0145, 0.012, 0.010, 0.014, 0, 0.014]), 22), _m("plastique"), c, -Pieces.Z)
		Pieces.bolt(self, kn, c + Vector3(0, 0, -0.013), Basis(Vector3.RIGHT, -PI / 2))
		Pieces.plug(self, kn, c + Vector3(0.016, 0, -0.007), Basis(Vector3.BACK, -PI / 2))
	# échappement
	var ez := wide * 0.54 + 0.20 if nb == 1 else absf((_bank[0].transform.basis * Vector3(0, deck * 0.6, wide * 0.54)).z) + 0.05
	var cat_p := Vector3(length * 0.5 + 0.19, -_r * 0.6 - 0.02, ez)
	if _has("catalyseur"):
		var ca := _part("catalyseur", Vector3(0.45, -0.2, 0.45))
		var ends := []
		for e in _turbo_out: ends.append(e[0])
		if ends.is_empty(): ends = _logs
		for sg: float in ([1.0] if nb == 1 else [1.0, -1.0]):
			if s.is_rotary(): sg = -1.0
			var c := Vector3(cat_p.x, cat_p.y, cat_p.z * sg)
			Kit.add(ca, Geo.lathe(Pieces.P([0.024, -0.13, 0.027, -0.12, 0.055, -0.078, 0.058, -0.070, 0.058, 0.070, 0.055, 0.078, 0.027, 0.12, 0.024, 0.13, 0.024, 0.20]), 30), _m("inox"), c, Pieces.X)
			for x: float in [-0.07, 0.07]: Kit.add(ca, Geo.torus(0.058, 0.0022, 30, 6), _m("acier"), c + Vector3(x, 0, 0), Pieces.X)
			var from := c + Vector3(-0.2, 0, 0)
			var bd := INF
			for e: Vector3 in ends:
				if (e.z * sg > 0.0 or nb == 1) and e.distance_to(c) < bd: bd = e.distance_to(c); from = e
			var inl := c + Vector3(-0.125, 0, 0)
			Kit.add(ca, Geo.tube([from, from + Vector3(0.022, -0.002, 0), from.lerp(inl, 0.6) + Vector3(0.02, 0, 0), inl + Vector3(-0.012, 0, 0), inl], 0.0245, 16, 0.0, 0.26), _m("inox"))
	if _has("sonde_lambda"):
		var so := _part("sonde_lambda", Vector3(0.45, 0.15, 0.7))
		var c := cat_p * Vector3(1, 1, -1 if s.is_rotary() else 1) + Vector3(-0.02, 0.054, 0)
		Kit.add(so, Geo.lathe(Pieces.P([0, 0, 0.011, 0, 0.011, 0.009]), 6), _m("boulon"), c, Vector3(0.2, 0, 0))
		Kit.add(so, Geo.lathe(Pieces.P([0.0085, 0.008, 0.0085, 0.042, 0.006, 0.046, 0.0055, 0.056, 0, 0.056]), 16), _m("acier"), c, Vector3(0.2, 0, 0))
		var t := c + Basis(Vector3.RIGHT, 0.2) * Vector3(0, 0.055, 0)
		Kit.add(so, Geo.tube([t, t + Vector3(0, 0.03, 0.005), t + Vector3(-0.03, 0.09, -0.04 * signf(t.z)), Vector3(length * 0.5 + 0.10, deck * 0.95, t.z * 0.35), Vector3(length * 0.5 + 0.09, deck * 0.95, -0.02)], 0.0035, 7), _m("caoutchouc"))
	if _has("egr"):
		var eg := _part("egr", Vector3(0.3, 0.5, 0.1))
		var c := Vector3(length * 0.5 + 0.045, deck + head_h * 0.7, -0.03)
		Kit.add(eg, Geo.lathe(Pieces.P([0, -0.03, 0.020, -0.03, 0.022, -0.004, 0.031, 0.0, 0.031, 0.008, 0.026, 0.012, 0.026, 0.034, 0.018, 0.042, 0, 0.042]), 26), _m("alu_brut"), c)
		Pieces.plug(self, eg, c + Vector3(0.026, 0.022, 0), Basis(Vector3.BACK, -PI / 2))
		Kit.add(eg, Geo.tube([c + Vector3(0, -0.012, 0.018), Vector3(length * 0.5 + 0.075, deck, 0.10), Vector3(length * 0.44, deck - 0.03, wide * 0.72), Vector3(length * 0.38, deck + head_h * 0.3, wide * 0.72)], 0.0125, 14, 0.008), _m("inox"))
	# carburant
	if _has("pompe_hp"):
		var hp := _part("pompe_hp", Vector3(-0.15, 0.15, -0.6))
		var di := s.is_diesel()
		var p := Vector3(-length * 0.28, _r * 1.9, -(cw * 0.5 + 0.08)) if di else Vector3(length * 0.5 + 0.02, topy - 0.04, wide * 0.25 if nb == 1 else 0.06)
		Kit.add(hp, Geo.lathe(Pieces.P([0, -0.055, 0.018, -0.055, 0.020, -0.042, 0.046, -0.038, 0.048, -0.030, 0.040, -0.026, 0.040, 0.030, 0.034, 0.045, 0, 0.045]), 28), _m("alu_brut"), p, Pieces.X)
		for k in 3:
			var a := TAU * k / 3 + PI * 0.5
			var o := Vector3(0.0, sin(a) * 0.044, cos(a) * 0.044)
			Kit.add(hp, Geo.extr(Geo.rect(0.032, 0.026, 0.006), 0.036, 0.004), _m("alu_brut"), p + o, Vector3(-a + PI / 2, 0, 0))
			Pieces.bolt(self, hp, p + o * 1.28, Pieces.axis(o), 1.0)
		Pieces.plug(self, hp, p + Vector3(0.028, 0.040, 0), Basis.IDENTITY)
		var rl := Vector3(length * 0.40, deck + head_h * 1.08, -(wide * 0.55 + 0.045)) if nb == 1 else p + Vector3(-0.10, 0.03, 0.08)
		Kit.add(hp, Geo.tube([p + Vector3(0.01, 0.052, -0.01), p + Vector3(0.01, 0.085, -0.02), p.lerp(rl, 0.6) + Vector3(0, 0.05, -0.02), rl + Vector3(0, 0.03, 0), rl], 0.0036, 8), _m("acier"))
	var far := Vector3(length * 0.5 + 0.22, -_r - 0.03, -0.05)
	var fp := _part("pompe_carburant", Vector3(0.7, -0.05, -0.05))
	Kit.add(fp, Geo.lathe(Pieces.P([0, -0.085, 0.006, -0.085, 0.006, -0.068, 0.024, -0.064, 0.026, -0.058, 0.026, 0.058, 0.024, 0.064, 0.006, 0.068, 0.006, 0.085, 0, 0.085]), 26), _m("acier"), far, Pieces.X)
	Kit.add(fp, Geo.lathe(Pieces.P([0.0268, -0.02, 0.028, -0.019, 0.028, 0.019, 0.0268, 0.02]), 26), _m("caoutchouc"), far, Pieces.X)
	var ff := _part("filtre_carburant", Vector3(0.55, 0.0, -0.15))
	Kit.add(ff, Geo.lathe(Pieces.P([0, -0.065, 0.005, -0.065, 0.005, -0.048, 0.020, -0.046, 0.031, -0.038, 0.032, -0.034, 0.032, 0.034, 0.031, 0.038, 0.020, 0.046, 0.005, 0.048, 0.005, 0.065, 0, 0.065]), 28), _m("zinc" if s.year0 > 1995 else "blanc"), far + Vector3(0, 0.10, 0))
	Kit.add(ff, Geo.tube([far + Vector3(0.08, 0, 0), far + Vector3(0.12, 0.01, 0), far + Vector3(0.10, 0.03, 0.01), far + Vector3(0.0, 0.028, 0), far + Vector3(0, 0.045, 0)], 0.0062, 8), _m("caoutchouc"))

const RR := 0.105
const RE := 0.015

func _build_rotary() -> void:
	var s := spec
	var R := RR
	var e := RE
	var w := 0.08
	_r = e
	length = s.cyl * (w + 0.05) + 0.05
	deck = 0.15
	_part("pistons", Vector3.ZERO)
	var hv := PackedVector2Array()
	var hin := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72
		var q := Vector2(e * cos(3 * a) + R * cos(a), e * sin(3 * a) + R * sin(a))
		hv.append(Vector2(q.y, q.x) * 1.27)
		hin.append(Vector2(q.y, q.x) * 1.31)
	var tri := PackedVector2Array()
	for i in 60:
		var a := TAU * i / 60
		var q := fposmod(a, TAU / 3.0) - PI / 3.0
		var flat := R * 0.62 / cos(q)
		tri.append(Vector2(sin(a), cos(a)) * minf(lerpf(flat, R * 0.93, 0.62), R * 0.99))
	for i in s.cyl:
		var x := -length * 0.5 + 0.07 + i * (w + 0.05)
		_shell.append(Kit.add(self, Geo.extr(hv, w, 0.003), _m("alu"), Vector3(x, 0, 0)))
		for k in 3: _shell.append(Kit.add(self, Geo.extr(hin, 0.005, 0.0015), _m("alu"), Vector3(x + (k - 1) * w * 0.27, 0, 0)))
		for sg: float in [-1.0, 1.0]: _shell.append(Kit.add(self, Geo.extr(hin, 0.020, 0.004), _m("fonte"), Vector3(x + sg * (w * 0.5 + 0.0125), 0, 0)))
		var rot := Node3D.new()
		add_child(rot)
		rot.position.x = x
		var ro := Kit.add(rot, Geo.extr(tri, w * 0.96, 0.003), _m("fonte*"))
		Kit.add(rot, Geo.cyl(0.045, w * 0.98, 30), _m("cuivre*"), Vector3.ZERO, Pieces.X)
		for k in 3: Kit.add(rot, Kit.box(Vector3(w * 0.97, 0.010, 0.003), 0.0008), _m("acier*"), Vector3(0, cos(TAU * k / 3 + PI / 3), sin(TAU * k / 3 + PI / 3)) * R * 0.97, Vector3(TAU * k / 3 + PI / 3, 0, 0))
		ro.name = "rotor"
		var fl := Kit.add(self, Geo.sphere(0.03), Kit.glow(Color(1, 0.55, 0.12), 3.0), Vector3(x, 0.0, R * 1.05))
		fl.visible = false
		_rotors.append([rot, i, fl])
	_shell.append(Kit.add(self, Geo.extr(Geo.fillet([Vector3(-0.112, -0.153, 0.002), Vector3(0.112, -0.153, 0.002), Vector3(0.100, -0.075, 0.01), Vector3(-0.100, -0.075, 0.01)], 3), length * 0.99, 0.004), _m("fonte")))
	# tirants d'assemblage
	for k in 14:
		var a := TAU * (k + 0.5) / 14
		var q := Vector2(e * cos(3 * a) + R * cos(a), e * sin(3 * a) + R * sin(a)) * 1.19
		Pieces.bolt(self, self, Vector3(-length * 0.5 + 0.0095, q.x, q.y), Basis(Vector3.BACK, PI / 2), 1.2)
	_shell.append(Kit.add(self, Geo.extr(Geo.hull([[Vector2.ZERO, 0.085], [Vector2(0.05, 0.08), 0.045]], 32), 0.045, 0.010, 4), _m("alu_brut"), Vector3(-length * 0.5 - 0.008, 0, 0)))
	var sh := Kit.add(self, Geo.cyl(0.025, length + 0.1, 24), _m("acier*"), Vector3.ZERO, Pieces.X)
	_spin.append([sh, 1.0])
	Pieces.flywheel(self, length * 0.5 + 0.03, 0.14)
	var dummy := Node3D.new()
	add_child(dummy)
	_bank = [dummy]
	var sump := _part("carter_huile", Vector3(0, -0.4, 0))
	Kit.add(sump, Geo.extr(Geo.fillet([Vector3(-0.115, -0.155, 0.002), Vector3(-0.115, -0.163, 0.002), Vector3(-0.095, -0.225, 0.02), Vector3(0.095, -0.225, 0.02), Vector3(0.115, -0.163, 0.002), Vector3(0.115, -0.155, 0.002)], 4), length, 0.012, 3), _m("noir"))
	Kit.add(sump, Geo.extr(Geo.rect(0.235, 0.008, 0.002, 2), length * 1.01, 0.001), _m("alu"), Vector3(0, -0.156, 0))
	Pieces.oil_filter(self, sump, Vector3(-length * 0.32, 0.20, -0.02), 1.0, "noir")
	Kit.add(_part("pompe_huile", Vector3(-0.2, -0.3, 0)), Geo.cyl(0.04, 0.03, 24), _m("acier"), Vector3(-length * 0.5, -0.09, 0), Pieces.X)
	Kit.add(_part("coussinets", Vector3(-0.35, -0.2, 0)), Geo.cyl(0.032, 0.03, 24), _m("cuivre"), Vector3(-length * 0.5 + 0.02, 0, 0), Pieces.X)
	var plugs := _part("bougies", Vector3(0, 0, 0.45))
	var coils := _part("bobines", Vector3(0, 0.4, 0.3))
	var injs := _part("injecteurs", Vector3(0, 0.45, -0.25))
	var intake := _part("admission", Vector3(0, 0.35, -0.4))
	var exh := _part("echappement", Vector3(0, -0.1, -0.5))
	_part("cache", Vector3(0, 0.8, 0))
	Kit.add(parts["cache"], Geo.extr(Geo.fillet([Vector3(-0.1, -0.014, 0.002), Vector3(0.1, -0.014, 0.002), Vector3(0.09, 0.012, 0.012), Vector3(-0.09, 0.012, 0.012)], 4), length * 0.8, 0.008, 3), _m("plastique"), Vector3(0, 0.29, 0.02))
	var runners := []
	for i in s.cyl:
		var x := -length * 0.5 + 0.07 + i * (w + 0.05)
		for dy: float in [-0.025, 0.025]:
			var t := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, dy, 0.133))
			Pieces.spark(self, plugs, t)
			var bt := Kit.add(coils, Geo.lathe(Pieces.P([0.0088, 0.012, 0.0088, 0.05, 0.0062, 0.056]), 12), _m("caoutchouc"))
			bt.transform = t
			Kit.add(coils, Geo.tube([Vector3(x, dy, 0.186), Vector3(x, dy + 0.02, 0.21), Vector3(x + dy * 0.6, 0.13, 0.17), Vector3(x + dy * 0.6, 0.20, 0.09)], 0.004, 7), _m("rouge_gaine"))
		Kit.add(coils, Geo.extr(Geo.rect(0.052, 0.042, 0.008), 0.055, 0.005), _m("plastique"), Vector3(x, 0.215, 0.08))
		_inj_at[i] = Vector3(x, 0.13, -0.13)
		Pieces.injector(self, injs, Vector3(x, 0.13, -0.13), Basis(Vector3.RIGHT, -0.7), "vert")
		var p := Vector3(x, 0.05, -0.13)
		var ep := Vector3(x, -0.07, -0.118)
		_flange(exh, ep, Basis.IDENTITY, -1.0, 0.026)
		Kit.add(exh, Geo.tube([ep, Vector3(x, -0.075, -0.17), Vector3(x * 0.8, -0.062, -0.20)], 0.027, 14), _m("rouille"))
		runners.append([p, Basis.IDENTITY, 0, x, 1.0])
	Kit.add(exh, Geo.tube([Vector3(-length * 0.32, -0.062, -0.20), Vector3(0, -0.060, -0.205), Vector3(length * 0.32, -0.062, -0.20)], [0.026, 0.034, 0.026], 16), _m("rouille"))
	_logs = [Vector3(0, -0.060, -0.205)]
	_build_intake(intake, injs, runners, 1, 0.24, 0.06)
	_place_turbos(_part("turbo", Vector3(0.1, -0.1, -0.75)), _part("wastegate", Vector3(0.3, 0.05, -0.9)), _part("durite_turbo", Vector3(-0.45, 0.1, -0.6)), parts.get("debitmetre"), [Vector3(-0.07, -0.06, -0.32), Vector3(0.13, -0.06, -0.32)], 0.95, 1)
	_accessories(1, 0.24, 0.05, 0.2)

func _build_ev() -> void:
	var s := spec
	length = 0.34 if s.hp > 200 else 0.27
	deck = 0.15
	var pr := PackedVector2Array([Vector2(0.148, -length * 0.5 + 0.012)])
	var c := 9
	for i in c:
		var y := lerpf(-length * 0.40, length * 0.40, i / float(c - 1))
		pr.append_array(Pieces.P([0.150, y - 0.006, 0.157, y - 0.004, 0.157, y + 0.004, 0.150, y + 0.006]))
	pr.append(Vector2(0.148, length * 0.5 - 0.012))
	_shell.append(Kit.add(self, Geo.lathe(pr, 48), _m("alu_brut"), Vector3.ZERO, Pieces.X))
	for sg: float in [-1.0, 1.0]:
		var o := PackedVector2Array()
		for k in 96:
			var a := TAU * k / 96
			o.append(Vector2.from_angle(a) * (0.160 + 0.013 * pow(maxf(cos(a * 8.0), 0.0), 3.0)))
		_shell.append(Kit.add(self, Geo.extr(o, 0.018, 0.004), _m("alu_brut"), Vector3(sg * length * 0.5, 0, 0)))
		_shell.append(Kit.add(self, Geo.lathe(Pieces.P([0.150, 0, 0.120, 0.012, 0.060, 0.020, 0.055, 0.034, 0.028, 0.036]), 40), _m("alu_brut"), Vector3(sg * (length * 0.5 + 0.007), 0, 0), Vector3(0, 0, -PI / 2 * sg)))
		for k in 8:
			var a := TAU * k / 8
			_shell.append(Kit.add(self, Kit.box(Vector3(0.014, 0.075, 0.006), 0.002), _m("alu_brut"), Vector3(sg * (length * 0.5 + 0.018), cos(a) * 0.098, sin(a) * 0.098), Vector3(a, 0, 0)))
			Pieces.bolt(self, self, Vector3(sg * (length * 0.5 + 0.009), sin(a) * 0.163, cos(a) * 0.163), Basis(Vector3.BACK, -PI / 2 * sg))
	var rotor := Kit.add(self, Geo.cyl(0.075, length * 0.75, 40), _m("fonte*"), Vector3.ZERO, Pieces.X)
	for k in 12:
		var a := TAU * k / 12
		Kit.add(rotor, Kit.box(Vector3(0.012, length * 0.75, 0.006), 0.001), _m("cuivre*"), Vector3(cos(a), 0, sin(a)) * 0.075, Vector3(0, -a, 0))
	for k in 24:
		var a := TAU * k / 24
		for e: float in [-1.0, 1.0]: Kit.add(self, Geo.tube([Vector3(e * length * 0.34, cos(a) * 0.088, sin(a) * 0.088), Vector3(e * length * 0.44, cos(a + 0.15) * 0.095, sin(a + 0.15) * 0.095), Vector3(e * length * 0.44, cos(a + 0.45) * 0.122, sin(a + 0.45) * 0.122), Vector3(e * length * 0.34, cos(a + 0.55) * 0.128, sin(a + 0.55) * 0.128)], 0.0075, 7), _m("cuivre"))
	Kit.add(self, Geo.lathe(Pieces.P([0.085, -length * 0.36, 0.135, -length * 0.36, 0.135, length * 0.36, 0.085, length * 0.36, 0.085, -length * 0.36]), 40), _m("fonte"), Vector3.ZERO, Pieces.X)
	_spin.append([rotor, 1.0])
	var shaft := Kit.add(self, Geo.cyl(0.02, length + 0.16, 24), _m("acier*"), Vector3.ZERO, Pieces.X)
	_spin.append([shaft, 1.0])
	# réducteur
	var gx := length * 0.5 + 0.08
	var gc := [[Vector2(0, 0), 0.105], [Vector2(0.17, -0.055), 0.085]]
	Kit.add(self, Geo.extr(Geo.hull(gc, 36), 0.10, 0.018, 4), _m("alu_brut"), Vector3(gx, 0, 0))
	Kit.add(self, Geo.extr(Geo.hull([[gc[0][0], 0.115], [gc[1][0], 0.095]], 36), 0.012, 0.002), _m("alu_brut"), Vector3(gx, 0, 0))
	Kit.add(self, Geo.lathe(Pieces.P([0, 0, 0.046, 0, 0.044, 0.018, 0.030, 0.022, 0.028, 0.05, 0, 0.05]), 30), _m("alu_usine"), Vector3(gx + 0.048, -0.055, 0.17), Pieces.X)
	for k in 6: Kit.add(self, Kit.box(Vector3(0.012, 0.006, 0.15), 0.002), _m("alu_brut"), Vector3(gx + 0.050, 0.055 - k * 0.026, 0.05), Vector3(0.32, 0, 0))
	# onduleur
	var inv := _part("onduleur", Vector3(0, 0.45, 0))
	Kit.add(inv, Geo.extr(Geo.rect(0.26, 0.075, 0.014), length, 0.008, 3), _m("alu_brut"), Vector3(0, 0.205, 0))
	Kit.add(inv, Geo.extr(Geo.rect(0.272, 0.010, 0.004, 2), length + 0.012, 0.002), _m("alu_usine"), Vector3(0, 0.240, 0))
	for k in 5:
		for e: float in [-1.0, 1.0]: Pieces.bolt(self, inv, Vector3(lerpf(-length * 0.46, length * 0.46, k / 4.0), 0.245, e * 0.128), Basis.IDENTITY, 0.75)
	for k in 7: Kit.add(inv, Geo.extr(Geo.rect(0.004, 0.012, 0.0015, 2), length * 0.80, 0.003), _m("alu_brut"), Vector3(0, 0.249, -0.09 + k * 0.03))
	Kit.add(inv, Kit.box(Vector3(0.07, 0.0015, 0.05), 0.0005), _m("jaune"), Vector3(length * 0.3, 0.246, 0.095))
	var ht := _part("cable_ht", Vector3(-0.3, 0.3, 0.2))
	for k in 3:
		var x := -0.06 + k * 0.05
		Kit.add(ht, Geo.tube([Vector3(x, 0.205, 0.15), Vector3(x, 0.20, 0.20), Vector3(x, 0.10, 0.215), Vector3(x, 0.02, 0.195), Vector3(x, 0.02, 0.165)], 0.0105, 14), _m("orange"))
		for q: Vector3 in [Vector3(x, 0.205, 0.136), Vector3(x, 0.02, 0.160)]: Kit.add(ht, Geo.lathe(Pieces.P([0.0105, 0.024, 0.0165, 0.020, 0.0165, 0.004, 0.019, 0.003, 0.019, -0.006]), 20), _m("orange"), q, Pieces.Z)
	Kit.add(ht, Geo.extr(Geo.rect(0.05, 0.042, 0.010), 0.17, 0.004), _m("alu_brut"), Vector3(-0.01, 0.02, 0.150))
	Kit.add(_part("resolveur", Vector3(-0.35, 0, 0)), Geo.lathe(Pieces.P([0.022, -0.012, 0.050, -0.012, 0.050, 0.012, 0.022, 0.012]), 64, 16, 0.08), _m("cuivre"), Vector3(-length * 0.5 - 0.05, 0, 0), Pieces.X)
	var ro := _part("roulement_ev", Vector3(-0.55, 0, 0))
	for q in [[0.024, 0.030], [0.040, 0.046]]: Kit.add(ro, Geo.lathe(Pieces.P([q[0], -0.008, q[1], -0.008, q[1], 0.008, q[0], 0.008, q[0], -0.008]), 32), _m("acier"), Vector3(-length * 0.5 - 0.075, 0, 0), Pieces.X)
	for k in 9: Kit.add(ro, Geo.sphere(0.0055), _m("acier"), Vector3(-length * 0.5 - 0.075, cos(TAU * k / 9) * 0.035, sin(TAU * k / 9) * 0.035))
	Pieces.battery(self, _part("batterie", Vector3(0.25, 0, -0.5), Vector3(length * 0.5 + 0.30, 0.05, -0.32)))
	var wp := _part("pompe_eau", Vector3(-0.2, -0.3, 0.3))
	Pieces.volute(self, wp, Vector3(-0.09, -0.19, 0.12), 0.62, PI * 0.5, 1.0, "plastique", 0.03)
	Kit.add(wp, Geo.lathe(Pieces.P([0, -0.05, 0.030, -0.05, 0.034, -0.045, 0.034, 0.04, 0.028, 0.046, 0, 0.046]), 26), _m("noir"), Vector3(-0.04, -0.19, 0.12), Pieces.X)
	var rx := -length * 0.5 - 0.42
	Pieces.radiator(self, _part("radiateur", Vector3(-0.75, 0, 0), Vector3(rx, 0.05, 0)), 0.34, 0.5)
	Pieces.fan(self, _part("ventilateur", Vector3(-0.35, 0, 0), Vector3(rx + 0.055, 0.05, 0)), 0.14, 0.32, 0.44)
	var du := _part("durites", Vector3(-0.2, -0.2, -0.3))
	Pieces.hose(self, du, [Vector3(-0.115, -0.19, 0.12), Vector3(-0.16, -0.19, 0.125), Vector3(-length * 0.5 - 0.20, -0.14, 0.17), Vector3(rx + 0.10, -0.095, 0.187), Vector3(rx + 0.035, -0.093, 0.187)], 0.016, "caoutchouc")
	Pieces.hose(self, du, [Vector3(rx + 0.035, 0.193, -0.187), Vector3(rx + 0.10, 0.193, -0.185), Vector3(-length * 0.5 - 0.12, 0.21, -0.10), Vector3(-length * 0.5 - 0.02, 0.205, -0.06)], 0.016, "caoutchouc")

# ------------------------------------------------------------------ animation

## Met à jour la cinématique. theta : angle vilebrequin (0 à 720°).
func animate(theta: float, sim: EngineSim, dt: float) -> void:
	var th := deg_to_rad(theta)
	# distribution rompue : le vilebrequin tourne, les arbres à cames sont figés
	var dead := sim != null and not _cam_drive.is_empty() and sim.fx.valves_dead
	if dead != broken_drive():
		_snap = theta if dead else -1.0
		for q in _cam_drive:
			(q[0] as Node3D).visible = not dead
			(q[1] as Node3D).visible = dead
		# la chaîne qui lâche fait éclater son carter : il finit par terre, devant le moteur
		for i in _covers.size():
			var c := _covers[i]
			c.visible = not dead or not is_nan(floor_y)
			c.transform = Transform3D(Basis(Vector3.BACK, -PI / 2).rotated(Vector3.UP, 0.5 + i), Vector3(-length * 0.5 - 0.30, floor_y - length * 0.5 - 0.006, 0.42 - i * 0.5)) if dead and not is_nan(floor_y) else Transform3D()
	var tc := _snap if dead else theta
	for s in _spin: (s[0] as Node3D).transform = _spun(s[0], th * (s[1] as float) if s[1] != 0.5 else deg_to_rad(tc) * 0.5)
	if leaks and sim: leaks.update(sim, dt)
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
		var cv := fposmod(tc - _fire[c], 720.0)
		(p[3] as Node3D).visible = xray and hot and cy < 70.0 and sim.misfire[c] < 0.5
		for v in p[4]:
			# échappement centré à 250°, admission à 470° après l'explosion
			var cen := 250.0 if v[1] > 0.0 else 470.0
			var o := clampf(1.0 - absf(cv - cen) / 120.0, 0.0, 1.0)
			(v[0] as Node3D).position.y = deck - 0.011 * sin(o * PI * 0.5)
			# soupape touchée par le piston : elle reste pliée
			(v[0] as Node3D).rotation.z = 0.13 if dead and o > 0.25 else 0.0
	for r in _rotors:
		var n: Node3D = r[0]
		var a: float = th + PI * (r[1] as int)
		n.position.y = 0.015 * cos(a)
		n.position.z = 0.015 * sin(a)
		n.rotation.x = a / 3.0
		(r[2] as Node3D).visible = xray and hot and fposmod(rad_to_deg(a), 360.0) < 60.0
	# les entrailles ne se dessinent que si quelque chose les laisse voir
	var open := xray or explode > 0.01
	for id in removed:
		if id in ["couvre_culasse", "culasse", "joint_culasse", "carter_huile", "distribution", "pistons", "coussinets"]: open = true
	if dead: open = true
	for n in _inner: n.visible = open or spec.cooling == "air"
	if removed.has("culasse"):
		for n in _with_head: n.visible = false
	elif open:
		for n in _with_head: n.visible = true
	for id in parts:
		var target := 1.0 if removed.has(id) else 0.0
		var cur: float = (parts[id] as Node3D).get_meta("out", 0.0)
		cur = move_toward(cur, target, dt * 2.2)
		var n := parts[id] as Node3D
		n.set_meta("out", cur)
		var e := cur * cur * (3.0 - 2.0 * cur)
		n.position = (home[id] as Vector3) + (dirs[id] as Vector3) * (explode + e * 1.6)
		n.visible = (cur < 0.98 or explode > 0.05) and not id in off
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

## Nombre total de triangles, entrailles comprises. La transmission rompue ne compte pas : elle remplace l'autre.
func triangles() -> int:
	var c := 0
	var torn := _cam_drive.map(func(q): return q[1])
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if m in torn or m.get_parent() in torn: continue
		for s in m.mesh.get_surface_count():
			var a := m.mesh as ArrayMesh
			if a: c += (a.surface_get_array_index_len(s) if a.surface_get_array_index_len(s) > 0 else a.surface_get_array_len(s)) / 3
	return c

## Hauteur entre le dessous du moteur et l'axe du vilebrequin.
func ground_offset() -> float: return _r * 1.3 + 0.16 if not spec.is_ev() else 0.24
