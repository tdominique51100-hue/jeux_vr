class_name Passants
extends Node3D
## Piétons : ils suivent le réseau de trottoirs, d'angles et de traversées vérifié par tools/reims_pietons.py.
## Personne ne quitte ce réseau, sauf pour s'écarter d'une voiture folle, et alors jamais à travers un mur.
enum { TROTTOIR, TRAVERSEE, PLACE }
var c: Cite
var v: Ville
var peds: Array = []
var flock: Array = []          ## un MultiMesh par silhouette
var far := 110.0
var light := 0                 ## nombre de silhouettes allégées, rangées avant les détaillées (0 : une seule finesse)
var pts := PackedVector3Array()    ## points du réseau : x, z, altitude du tablier ou -999
var link := PackedInt32Array()     ## a, b, nature + 16 × marge latérale en cm
var near_d := PackedInt32Array()
var near_l := PackedInt32Array()
var cell_d := PackedInt32Array()
var cell_l := PackedInt32Array()
var _hash := {}
var _n := 0
var life := 1.0                ## animation du quartier : peu de monde en banlieue, presque personne près d'une voie rapide

const FIN := "res://assets/pc/ville/pietons.bin"      ## silhouettes détaillées de l'édition PC
const LOIN := [0, 1, 2, 3, 0, 1, 3, 2, 1, 0]           ## silhouette allégée qui remplace chacune d'elles au loin
static func meshes(fine := false) -> Array:
	var out := []
	var raw := FileAccess.get_file_as_bytes(FIN if fine else "res://assets/reims/pietons.bin")
	if raw.size() < 8: return out
	var b := raw.slice(4).decompress(raw.decode_s32(0), FileAccess.COMPRESSION_ZSTD)
	var at := 4
	for i in b.decode_s32(0):
		var nv := b.decode_s32(at)
		var ni := b.decode_s32(at + 4)
		at += 8
		var r := []
		for n: int in [nv * 12, nv * 8, ni * 4, nv * 34 * 8]: r.append(b.slice(at, at + n)); at += n
		var m := ShaderMaterial.new()
		m.shader = load("res://view/pieton_pc.gdshader" if fine else "res://view/pieton.gdshader")
		if fine:       # le visage est dessiné autour des yeux du modèle
			var pv: PackedVector3Array = r[0].to_vector3_array()
			var pz: PackedVector2Array = r[1].to_vector2_array()
			var e := Vector3.ZERO
			var ne := 0
			for q in nv:
				if pz[q].y > 4.5: e += Vector3(absf(pv[q].x), pv[q].y, pv[q].z); ne += 1
			m.set_shader_parameter("oeil", e / maxi(ne, 1))
			m.set_shader_parameter("genre", [0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0][i])
			m.set_shader_parameter("peau", [0.0, 0.1, 0.25, 0.15, 0.95, 0.35, 0.1, 0.1, 0.8, 0.4][i])
			m.set_shader_parameter("age", 1.0 if i in [6, 7] else 0.0)
		m.set_shader_parameter("poses", ImageTexture.create_from_image(Image.create_from_data(nv, 34, false, Image.FORMAT_RGBAH, r[3])))
		out.append([Ville.mesh(r[0].to_vector3_array(), r[1].to_vector2_array(), PackedVector2Array(), r[2].to_int32_array()), m])
	return out

## Groupe d'instances d'une silhouette ; sert aussi au conducteur descendu de voiture.
static func herd(mesh: Array, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh[0]
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mesh[1]
	if not Gfx.on: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Volume déclaré autour d'un point : trop grand, il ruine la précision des ombres du soleil.
static func autour(mi: GeometryInstance3D, q: Vector2, y: float, r: float, h := 30.0) -> void:
	mi.custom_aabb = AABB(Vector3(q.x - r, y - h, q.y - r), Vector3(r * 2.0, h * 2.0, r * 2.0))

static func put(mm: MultiMesh, i: int, at: Vector2, y: float, f: Vector2, tall: float, seed_: float, phase: float, go: float, fat: float) -> void:
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(f.x, f.y)).scaled(Vector3(tall, tall, tall)), Vector3(at.x, y, at.y)))
	mm.set_instance_custom_data(i, Color(seed_, fposmod(phase, 1.0), clampf(go / 0.8, 0.0, 1.0), fat))

func setup(city: Cite) -> void:
	c = city; v = city.v
	pts = v.blob("pas_n").to_vector3_array()
	link = v.blob("pas_l").to_int32_array()
	near_d = v.blob("pas_ad").to_int32_array()
	near_l = v.blob("pas_a").to_int32_array()
	cell_d = v.blob("pas_cd").to_int32_array()
	cell_l = v.blob("pas_c").to_int32_array()
	far = 130.0 if Gfx.on else 72.0
	var want: int = [24, 40, 60, 80][Gfx.level] if Gfx.on else 14
	if c.when in ["nuit", "pluie"]: want = int(want * 0.4)
	var base := meshes()
	var fine := meshes(true) if Gfx.on and FileAccess.file_exists(FIN) else []
	light = fine.size()
	# au loin, chaque silhouette garde ses couleurs sur un corps allégé
	for m in (base if fine.is_empty() else range(light).map(func(i): return [base[LOIN[i]][0], fine[i][1].duplicate()])):
		var h := herd(m, want)
		add_child(h)
		flock.append(h.multimesh)
	for i in light:
		flock_poses(i, base)
		var h := herd(fine[i], mini(want, 40))
		add_child(h)
		flock.append(h.multimesh)
	if flock.is_empty() or link.is_empty(): return
	for i in want: peds.append({"e": -1, "at": Vector2(1e6, 1e6), "half": Vector2(0.3, 0.3), "yaw": 0.0, "f": Vector2.RIGHT, "ph": randf(), "go": 0.0, "k": i % (light if light > 0 else flock.size()), "seed": randf(), "fat": randf_range(0.94, 1.12), "pace": randf_range(1.0, 1.55), "low": false, "flee": 0.0, "y": 0.0, "ref": -Relief.HAUT, "side": randf_range(0.05, 0.9), "off": 0.0, "dodge": 0.0, "rest": 0.0, "wait": 0.0, "esc": Vector2.ZERO, "vies": 0})

func flock_poses(i: int, base: Array) -> void:
	((get_child(i) as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("poses", (base[LOIN[i]][1] as ShaderMaterial).get_shader_parameter("poses"))

func _a(p: Dictionary) -> Vector2: var q := pts[p.a]; return Vector2(q.x, q.y)
func _b(p: Dictionary) -> Vector2: var q := pts[p.b]; return Vector2(q.x, q.y)
func kind(l: int) -> int: return link[l * 3 + 2] & 15
func room(l: int) -> float: return maxf((link[l * 3 + 2] >> 4) * 0.01 - 0.14, 0.0)      # le bord du trottoir est relevé à 25 cm près

func _on(p: Dictionary, l: int, from: int) -> void:
	p.e = l
	p.a = from
	p.b = link[l * 3 + 1] if link[l * 3] == from else link[l * 3]
	p.len = maxf(_a(p).distance_to(_b(p)), 0.05)
	p.s = 0.0
	p.next = _choose(p)

## Suite du chemin : tout droit de préférence, rarement demi-tour, parfois une traversée.
func _choose(p: Dictionary) -> int:
	var d := (_b(p) - _a(p)).normalized()
	var best := -1
	var bs := -INF
	for i in range(near_d[p.b], near_d[p.b + 1]):
		var l := near_l[i]
		if l == p.e: continue
		var o := link[l * 3 + 1] if link[l * 3] == p.b else link[l * 3]
		var q := pts[o]
		var s := (Vector2(q.x, q.y) - _b(p)).normalized().dot(d) + randf() * 1.1 - (0.75 if kind(l) == TRAVERSEE and not (kind(p.e) == TRAVERSEE) else 0.0) - (1.5 if kind(l) == TRAVERSEE and kind(p.e) == TRAVERSEE else 0.0)
		if near_d[o + 1] - near_d[o] < 2: s -= 1.5       # impasse
		if s > bs: bs = s; best = l
	return best

func _born(p: Dictionary, first: bool) -> void:
	p.e = -1; p.at = Vector2(1e6, 1e6)
	var q := c.here + Vector2.from_angle(randf() * TAU) * (randf_range(8.0, far) if first else randf_range(far * 0.62, far * 1.05))
	var n := int(v.head.t * v.head.nx / 40.0)
	var i := int((q.x - v.head.x0) / 40.0)
	var j := int((q.y - v.head.z0) / 40.0)
	if i < 0 or j < 0 or i >= n or j >= n: return
	var k := cell_d[j * n + i]
	var m := cell_d[j * n + i + 1] - k
	if m == 0: return
	var l := cell_l[k + randi() % m]
	if kind(l) == TRAVERSEE: return
	p.flee = 0.0; p.wait = 0.0; p.rest = 0.0; p.dodge = 0.0; p.low = false
	_on(p, l, link[l * 3 + randi() % 2])
	p.s = randf() * p.len
	p.f = (_b(p) - _a(p)).normalized()
	p.off = minf(p.side, room(l))
	var at: Vector2 = _a(p) + p.f * p.s + p.f.orthogonal() * -p.off
	if at.distance_to(c.here) < 6.0 or not c.tiles.has(v.key(at)): p.e = -1; return
	p.at = at
	p.vies += 1
	_level(p)
	p.y = _ground(p)

## Densité du réseau piéton autour d'un point : serré au centre, presque vide en zone industrielle.
func _life(q: Vector2) -> float:
	var n := int(v.head.t * v.head.nx / 40.0)
	var i := int((q.x - v.head.x0) / 40.0)
	var j := int((q.y - v.head.z0) / 40.0)
	var s := 0
	for b in range(maxi(j - 2, 0), mini(j + 3, n)): for a in range(maxi(i - 2, 0), mini(i + 3, n)): s += cell_d[b * n + a + 1] - cell_d[b * n + a]
	return clampf(s / 1400.0, 0.12, 1.0)

func _level(p: Dictionary) -> void:
	var ya := pts[p.a].z
	var yb := pts[p.b].z
	p.ref = -Relief.HAUT if ya < -900.0 and yb < -900.0 else maxf(ya, yb)

func _ground(p: Dictionary) -> float:
	p.low = p.ref <= -Relief.HAUT and not Cite.raised(c.ground(p.at))
	return Relief.h(Vector2(-p.at.x, p.at.y), p.ref) + (0.0 if p.low else 0.11)

## Une voiture arrive sur la traversée qui commence devant p.
func _danger(p: Dictionary, l: int) -> bool:
	var a := pts[link[l * 3]]
	var b := pts[link[l * 3 + 1]]
	var m := Vector2(a.x + b.x, a.y + b.y) * 0.5
	var half := Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) * 0.5
	var mf := Vector2(-cos(c.me_yaw), sin(c.me_yaw))
	var r := m - c.here
	if c.me_v > 0.8 and absf(c.here_y - p.y) < 3.0:
		var x := r.dot(mf)
		if x > -3.0 and x < c.me_v * 3.2 + 4.0 and absf(r.cross(mf)) < half + 1.5: return true
	for o in c.cars:
		if o.e < 0 or o.v < 1.0: continue
		r = m - o.at
		if r.length_squared() > 900.0 or absf(o.y - p.y) > 3.0: continue
		var f := Vector2(-cos(o.yaw), sin(o.yaw))
		var x := r.dot(f)
		if x > -2.0 and x < o.v * 2.2 + 4.0 and absf(r.cross(f)) < half + 1.0: return true
	for h in c.rue.hulls(m, 26.0): if h[3].length() > 1.0 and (m - h[0]).dot(h[3]) > 0.0: return true
	return false

func tick(dt: float) -> void:
	_n += 1
	var first: bool = not peds.is_empty() and peds.all(func(p): return p.e < 0)
	var n := []
	n.resize(flock.size()); n.fill(0)
	var me_f := Vector2(-cos(c.me_yaw), sin(c.me_yaw))
	var cam := get_viewport().get_camera_3d() if light > 0 else null
	var eye := Vector2(cam.global_position.x, cam.global_position.z) if cam else c.here
	var tries := 400 if first else 4
	if _n % 4 == 0:
		_hash.clear()
		for p in peds: if p.e >= 0: _hash.get_or_add(Vector2i((p.at * 0.4).floor()), []).append(p)
	if _n % 60 == 1: life = _life(c.here)
	for idx in peds.size():
		var p: Dictionary = peds[idx]
		if p.e < 0 and idx >= ceili(peds.size() * life): continue
		if p.e < 0 or p.at.distance_to(c.here) > far * 1.2:
			if tries <= 0: continue
			tries -= 1
			_born(p, first)
			if p.e < 0: continue
		_walk(p, dt, me_f, (_n + idx) % 4 == 0)
		var k: int = p.k
		if light > 0 and p.at.distance_to(eye) < [14.0, 22.0, 32.0, 45.0][Gfx.level] and n[light + k] < flock[light + k].instance_count: k += light
		var mm: MultiMesh = flock[k]
		put(mm, n[k], p.at, p.y, p.f, 0.95 + 0.10 * fposmod(p.seed * 5.3, 1.0), p.seed, p.ph, p.go, p.fat)
		n[k] += 1
	for i in flock.size():
		flock[i].visible_instance_count = n[i]
		if i >= light and light > 0: autour(get_child(i), eye, c.here_y, 50.0)
		else: autour(get_child(i), c.here, c.here_y, far * 1.25 + 4.0)

func _walk(p: Dictionary, dt: float, me_f: Vector2, think: bool) -> void:
	var rel: Vector2 = p.at - c.here
	var d: Vector2 = (_b(p) - _a(p)) / p.len
	# la voiture du joueur fonce sur lui : il s'écarte
	if c.me_v > 1.5 and absf(c.here_y - p.y) < 3.0:
		var ahead := rel.dot(me_f)
		if ahead > -2.4 and ahead < c.me_v * 1.3 + 3.2 and absf(rel.cross(me_f)) < 1.75:
			if p.flee <= 0.0: p.esc = me_f.orthogonal() * (1.0 if rel.dot(me_f.orthogonal()) > 0.0 else -1.0)
			p.flee = 0.6
	if p.flee > 0.0: _escape(p, dt); return
	if p.rest > 0.0:
		p.rest -= dt
		p.go = move_toward(p.go, 0.0, 3.0 * dt)
		return
	var l: int = p.e
	var want: float = p.pace * (1.15 if kind(l) == TRAVERSEE else 1.0)
	var left: float = p.len - p.s
	if p.next >= 0 and kind(p.next) == TRAVERSEE and kind(l) != TRAVERSEE and left < 0.9:
		if think or p.wait > 0.0:
			if think: p.wait = 0.5 if _danger(p, p.next) else 0.0
			if p.wait > 0.0: want = 0.0
	if think:
		# on tient sa droite, et on laisse passer celui qui vient en face
		var dodge := 0.0
		var k := Vector2i((p.at * 0.4).floor())
		for i in range(-1, 2): for j in range(-1, 2):
			for o in _hash.get(k + Vector2i(i, j), []):
				if is_same(o, p) or o.e < 0: continue
				var r: Vector2 = o.at - p.at
				var x := r.dot(p.f)
				if x < 0.1 or x > 2.4: continue
				var y := r.cross(p.f)
				if absf(y) > 0.7: continue
				if o.f.dot(p.f) > 0.5:
					if o.go < p.go and x < 1.1: want = minf(want, o.go)
					dodge += 0.35
				else: dodge -= 0.3 if y > 0.0 else -0.3
		p.dodge = dodge
		if kind(l) != TRAVERSEE and p.next >= 0 and randf() < 0.0006 and room(l) > 0.45: p.rest = randf_range(3.0, 14.0)
	var m := room(l)
	if p.next >= 0 and left < 2.0: m = minf(m, room(p.next))
	p.off = move_toward(p.off, clampf(p.side + p.dodge, -m, m), 0.45 * dt)
	# point visé, un peu plus loin sur le chemin
	var look: float = p.s + 0.55
	var tgt: Vector2
	if look <= p.len or p.next < 0: tgt = _a(p) + d * minf(look, p.len) - d.orthogonal() * p.off
	else:
		var o := link[p.next * 3 + 1] if link[p.next * 3] == p.b else link[p.next * 3]
		var e := (Vector2(pts[o].x, pts[o].y) - _b(p)).normalized()
		tgt = _b(p) + e * (look - p.len) - (d + e).normalized().orthogonal() * p.off
	var to := tgt - (p.at as Vector2)
	if to.length() > 0.03 and want > 0.0:
		var a: float = p.f.angle_to(to)
		p.f = p.f.rotated(clampf(a, -6.0 * dt, 6.0 * dt))
		if absf(a) > 1.2: want = minf(want, 0.5)
	p.go = move_toward(p.go, want, 3.5 * dt)
	if to.length() > 0.01: p.at += to.normalized() * minf(p.go * dt, to.length())
	# l'abscisse suit la position réelle
	p.s = maxf(p.s, minf((p.at - _a(p)).dot(d) + 0.02, p.len))
	if p.s + 0.06 >= p.len:
		if p.next < 0:
			_on(p, p.e, p.b)
		else: _on(p, p.next, p.b)
		_level(p)
	p.ph += p.go * dt / 1.42
	if think: p.to_y = _ground(p)
	p.y = move_toward(p.y, p.get("to_y", p.y), 1.2 * dt)

## Écart brusque, arrêté par les murs et les façades, puis retour au plus proche trottoir.
func _escape(p: Dictionary, dt: float) -> void:
	p.flee -= dt
	p.go = move_toward(p.go, 4.6, 22.0 * dt)
	p.f = p.f.slerp(p.esc, minf(dt * 14.0, 1.0)) if absf(p.f.angle_to(p.esc)) < 3.0 else p.esc
	var nxt: Vector2 = p.at + p.esc * p.go * dt
	if not c.ground(nxt) in [Ville.BT, Ville.WA, Ville.BA] and c.walls(nxt, 0.32, p.y).is_empty(): p.at = nxt
	p.ph += p.go * dt / 1.9
	p.y = move_toward(p.y, _ground(p), 2.0 * dt)
	if p.flee <= 0.0:
		p.go = 0.6
		p.off = 0.0; p.dodge = 0.0
		var l := nearest(p.at, 9.0, p.y)
		if l < 0: p.e = -1; return
		var a := pts[link[l * 3]]
		_on(p, l, link[l * 3] if Vector2(a.x, a.y).distance_to(p.at) < Vector2(pts[link[l * 3 + 1]].x, pts[link[l * 3 + 1]].y).distance_to(p.at) else link[l * 3 + 1])
		p.s = clampf((p.at - _a(p)).dot((_b(p) - _a(p)) / p.len), 0.0, p.len)
		_level(p)

## Lien le plus proche d'un point du plan, hors traversées ; -1 si aucun.
func nearest(q: Vector2, reach := 9.0, y := 0.0) -> int:
	var n := int(v.head.t * v.head.nx / 40.0)
	var best := -1
	var bd := reach
	for dx in range(-1, 2): for dz in range(-1, 2):
		var i := int((q.x - v.head.x0) / 40.0) + dx
		var j := int((q.y - v.head.z0) / 40.0) + dz
		if i < 0 or j < 0 or i >= n or j >= n: continue
		for k in range(cell_d[j * n + i], cell_d[j * n + i + 1]):
			var l := cell_l[k]
			if kind(l) == TRAVERSEE: continue
			var a := pts[link[l * 3]]
			var b := pts[link[l * 3 + 1]]
			if a.z > -900.0 and absf(a.z - y) > 3.0: continue
			var d := Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.y), Vector2(b.x, b.y)).distance_to(q)
			if d < bd: bd = d; best = l
	return best
