class_name Town
extends Node
## Conduite dans Reims : obstacles, trottoirs, nom des rues, plan, itinéraire et lieux à visiter.
var d: Control                ## écran de conduite
var city: Cite
var perron: Perron             ## portes des logements, édition PC
var v: Ville
var half := Vector2(2.0, 0.85)
var mini_: Control
var big: Control
var plate: Label
var turn_: Label
var sign_: Label
var goal := {}                ## {name, p}
var way := {}
var way_i := 0
var road := {}
var _t := 0.0
var _stray := 0.0
var _wet_t := 0.0
var _y := 0.0
var here_y := 0.0
var _boxes := {}              ## clé -> indice de boîte native
var _spare: Array = []
var _roads: Array = []        ## rues tracées sur le petit plan
var _roads_at := Vector2.INF
var snd: AudioStreamPlayer
var _cool := 0.0
const WALLS := 70

func _init(s: Control) -> void: d = s

func build() -> void:
	city = Cite.new()
	d.world.add_child(city)
	city.setup(d.pc.sc.when if d.pc else "jour")
	v = city.v
	if d.pc:
		perron = Perron.new()
		d.world.add_child(perron)
		perron.setup(d.pc.sc.when)
		# la voiture qu'on conduit n'est plus au garage
		var e: Dictionary = Game.mine((d.get_meta("args", {}) as Dictionary).get("gar", ""))
		if not e.is_empty(): e.lieu = ""
	for n in d.world.get_children():
		if n is WorldEnvironment: _plain(n.environment, d.pc.sc.when if d.pc else "tel")
	if d.pc and d.pc.sc.when == "jour":       # rues étroites : un soleil franc et des ombres qui se lisent
		for n in d.world.get_children():
			if n is WorldEnvironment:
				n.environment.ambient_light_color = Color(0.05, 0.05, 0.05)
				n.environment.ambient_light_sky_contribution = 0.34
				n.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
				n.environment.tonemap_exposure = 0.9
				n.environment.adjustment_contrast = 1.06
			if n is DirectionalLight3D: n.light_energy = 2.7
	if d.pc: _ciel(d.pc.sc.when)
	if d.pc == null:
		for n in d.world.get_children():
			if n is WorldEnvironment:
				n.environment.fog_enabled = true
				n.environment.fog_density = 0.0005
				n.environment.fog_light_color = Color(0.47, 0.57, 0.70)
				n.environment.fog_sky_affect = 0.0
				n.environment.fog_aerial_perspective = 0.5
				n.environment.tonemap_exposure = 1.0
				n.environment.ambient_light_energy = 2.3
			if n is DirectionalLight3D:
				n.directional_shadow_max_distance = 55.0
				n.shadow_normal_bias = 4.0
				n.shadow_bias = 0.16
				n.light_energy = 1.6
				n.light_color = Color(1.0, 0.95, 0.87)
		snd = AudioStreamPlayer.new()
		snd.stream = Snd.crash()
		add_child(snd)

## Ciels de la ville, sans paysage : photo 8K, hauteur du soleil, sa place dans la largeur de l'image, et d'où il vient (l'après-midi au sud-ouest, le soir à l'ouest).
const CIEL := {"jour": ["ciel_jour", 48.0, 0.595, 1.0, -40.0], "soir": ["ciel_soir", 10.0, 0.607, 0.85, -82.0]}
## La lumière vient d'où le soleil se voit ; brume éclairée par les phares et les lampadaires dès la qualité élevée.
func _ciel(when: String) -> void:
	var e: Environment; var l: DirectionalLight3D
	for n in d.world.get_children():
		if n is WorldEnvironment: e = n.environment
		if n is DirectionalLight3D and l == null: l = n
	var m := e.sky.sky_material as ShaderMaterial
	if when == "pluie":       # ciel bas et gris, pas laiteux : la rue mouillée s'assombrit
		m.set_shader_parameter("energy", 0.50)
		m.set_shader_parameter("bounce", Vector3(0.13, 0.135, 0.14))
		e.fog_density = 0.0016
		e.fog_light_color = Color(0.33, 0.36, 0.40)
		e.ambient_light_energy = 1.25
	if when == "nuit":
		m.set_shader_parameter("ville", 1.0)
		m.set_shader_parameter("bounce", Vector3(0.030, 0.022, 0.014))
		e.tonemap_exposure = 1.25
	if CIEL.has(when):
		var c: Array = CIEL[when]
		l.rotation_degrees = Vector3(-c[1], c[4], 0)
		var s := l.transform.basis.z
		m.set_shader_parameter("pano", load("res://assets/pc/ville/%s.hdr" % c[0]))
		m.set_shader_parameter("lift", 0.0)
		m.set_shader_parameter("energy", c[3])
		m.set_shader_parameter("turn", c[2] - (atan2(s.x, -s.z) / TAU + 0.5))
		m.set_shader_parameter("haze", Vector4.ZERO)
		m.set_shader_parameter("fill", 1.0 if when == "jour" else 0.0)
		if when == "jour": m.set_shader_parameter("bounce", Vector3(0.64, 0.59, 0.52))
		else:       # couchant : l'ombre reste sombre et bleutée, le soleil rasant fait le reste
			m.set_shader_parameter("bounce", Vector3(0.20, 0.13, 0.085))
			e.ambient_light_energy = 0.62
			e.tonemap_exposure = 1.0
			l.light_energy = 3.2
	city._mur.set_shader_parameter("soleil", l.transform.basis.z)
	if city.nef: city.nef.pierre.set_shader_parameter("soleil", l.transform.basis.z)
	l.light_angular_distance = 0.53 if Gfx.level > 2 else 0.0        # pénombre calculée au réglage maximal ; ailleurs un bord adouci, sans grain
	l.shadow_blur = 1.3
	l.directional_shadow_max_distance = [120.0, 180.0, 260.0, 340.0][Gfx.level]
	l.directional_shadow_split_1 = 0.05; l.directional_shadow_split_2 = 0.14; l.directional_shadow_split_3 = 0.40
	l.shadow_normal_bias = 1.2
	if Gfx.level > 1:
		e.volumetric_fog_enabled = true
		e.volumetric_fog_density = {"jour": 0.0012, "soir": 0.0020, "pluie": 0.0030, "nuit": 0.0060}[when]
		e.volumetric_fog_albedo = Color(0.95, 0.96, 1.0)
		e.volumetric_fog_anisotropy = 0.55
		e.volumetric_fog_length = 180.0
		e.volumetric_fog_sky_affect = 0.0
		e.volumetric_fog_ambient_inject = 0.25
	if Gfx.level > 2:       # lumière renvoyée par les façades et les pavés, calculée en direct
		e.sdfgi_enabled = true
		e.sdfgi_cascades = 6
		e.sdfgi_min_cell_size = 0.4
		e.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
		e.sdfgi_energy = 1.0

## Les ciels photographiés montrent les collines de leur pays : en Champagne, l'horizon de la photo est relevé pour ne garder que le ciel.
## Sous l'horizon, la photo laisse place à la lumière renvoyée par les pavés et les façades : les rues à l'ombre restent lisibles.
static func _plain(e: Environment, when: String) -> void:
	var old := e.sky.sky_material as PanoramaSkyMaterial
	var sh := Shader.new()
	sh.code = """shader_type sky;
uniform sampler2D pano : filter_linear, source_color, hint_default_black;
uniform float lift = 0.1; uniform float turn = 0.0; uniform float energy = 1.0;
uniform vec3 bounce = vec3(0.3); uniform vec4 haze = vec4(0.0); uniform float fill = 0.0; uniform float ville = 0.0;
void sky() {
	float el = asin(clamp(EYEDIR.y, -1.0, 1.0)) / PI; el = el > 0.0 ? lift + el * (1.0 - 2.0 * lift) : max(lift + el, -0.5);
	vec3 c = texture(pano, vec2(fract(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5 + turn), 0.5 - el)).rgb * energy;
	if (AT_CUBEMAP_PASS) c = min(c, vec3(6.0));        // le disque solaire éclaire déjà par la lumière directe
	c = mix(c, haze.rgb * max(1.0, dot(c, vec3(0.3))), haze.a * (0.55 + 0.45 * exp(-max(EYEDIR.y, 0.0) * 5.0)));
	if (AT_CUBEMAP_PASS) c = mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))) * vec3(1.20, 1.25, 1.36), 0.45 * haze.a / 0.6);     // à l'ombre, la rue n'est pas bleu nuit
	if (AT_CUBEMAP_PASS) c = mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))) * vec3(1.03, 1.02, 1.0), 0.5 * min(fill, 1.0)) * (1.0 + 0.55 * fill);      // l'œil s'habitue à l'ombre : moins bleue, plus claire
	if (ville > 0.0) { float g = dot(c, vec3(0.333)); c = (c * smoothstep(0.02, 0.35, g) * 0.20 + vec3(0.0016, 0.0026, 0.0062)) + vec3(0.040, 0.024, 0.012) * exp(-max(EYEDIR.y, 0.0) * 5.0); }      // au-dessus d'une ville : peu d'étoiles, halo orangé à l'horizon
	COLOR = AT_CUBEMAP_PASS ? mix(c, bounce, smoothstep(0.02, -0.10, EYEDIR.y)) : c;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("pano", old.panorama)
	m.set_shader_parameter("lift", {"jour": 0.05, "soir": 0.05, "pluie": 0.0, "nuit": 0.13, "tel": 0.0}[when])
	m.set_shader_parameter("energy", old.energy_multiplier)
	m.set_shader_parameter("bounce", {"jour": Vector3(0.52, 0.48, 0.42), "soir": Vector3(0.34, 0.24, 0.17), "pluie": Vector3(0.20, 0.21, 0.22), "nuit": Vector3(0.05, 0.036, 0.022), "tel": Vector3(0.66, 0.63, 0.58)}[when])
	m.set_shader_parameter("haze", {"tel": Vector4(0.42, 0.58, 0.80, 0.60), "jour": Vector4(0.55, 0.68, 0.84, 0.18)}.get(when, Vector4.ZERO))
	e.sky.sky_material = m

func ready_car() -> void:
	var s: Vector3 = Game.build.car().size
	half = Vector2(s.x * 0.5, s.y * 0.5)
	if d.pc and d.pc.soft:
		_boxes.clear(); _spare.clear()
		for i in WALLS + 40: _spare.append(d.pc.wd.boite(Transform3D(Basis(), Vector3(0, -900, 0)), Vector3(1, 1, 1), 0.4))

## Départ : rue Libergier, face à la cathédrale.
func start() -> Array:
	var h: String = (d.get_meta("args", {}) as Dictionary).get("chez", "")
	if h != "": return before(h)
	var best := -1
	var bd := INF
	for e in v.edges():
		if v.name_(e) != "Rue Libergier" or v.len_[e] < 25.0: continue
		var q: Vector2 = v.along(e, v.len_[e] * 0.5)[0]
		var x := absf(q.length() - 190.0)
		if x < bd: bd = x; best = e
	if best < 0: best = v.nearest(Vector2(-150, 60), v.drivable, 300.0).e
	var a := v.along(best, v.len_[best] * 0.5, 1)
	if v.along(best, 0.0)[0].length() < v.along(best, v.len_[best])[0].length(): a = v.along(best, v.len_[best] * 0.5, -1)
	return _lane(best, a)

## Chaussée devant un logement, dans le sens de la marche.
func before(id: String) -> Array:
	var n := v.nearest(Perron.gate(id) + Foyer.LIEUX[id].n * 5.0, v.drivable, 60.0)
	return _lane(n.e, v.along(n.e, clampf(n.s, 4.0, v.len_[n.e] - 4.0), 1))

func _lane(e: int, a: Array) -> Array:
	var p: Vector2 = a[0] + Cite._side(v, e, a[1])
	return [Ville.plan(p), Cite._yaw(a[1])]

func restart() -> void:
	var s := start()
	_put(s[0], s[1])
	set_goal({})

## Altitude de la voiture : elle dit si l'on est sur un pont ou dessous.
func alt() -> float: return d.sim.y if d.pc and d.pc.soft else _y

func _put(p: Vector2, yaw: float, lvl := -Relief.HAUT) -> void:
	var s: CarSim = d.sim
	s.pos = p; s.yaw = yaw
	for k in ["vx", "vy", "yaw_rate", "wf", "wr"]: s.set(k, 0.0)
	d.cam_yaw = yaw
	city.prime(Ville.plan(p))
	for c in city.cars: if c.at.distance_to(Ville.plan(p)) < 15.0: c.e = -1; c.hit = 0.0
	Relief.moi = lvl
	_y = Relief.h(p, lvl)
	here_y = _y
	_wet_t = 0.0
	if d.pc and d.pc.soft: _sync(true); d.pc.put(p, yaw)
	s.gear = 1
	if not s.eng.running and s.eng.can_run() == "":
		s.eng.rpm = s.eng.spec.idle
		s.eng.running = true

## Remet la voiture dans le bon sens sur la rue la plus proche.
func rescue() -> void:
	var s: CarSim = d.sim
	# la rue de son niveau : sur le pont si l'on y roulait, dessous sinon
	var n := v.nearest(Ville.plan(s.pos), func(e): return v.drivable(e) and absf(maxf(v.level(e, v.len_[e] * 0.5), Relief.h(s.pos)) - alt()) < 4.0, 60.0)
	if n.is_empty(): n = v.nearest(Ville.plan(s.pos), v.drivable, 250.0)
	if n.is_empty(): d.restart(); return
	var f := Ville.plan(Vector2.from_angle(s.yaw))
	var dir := 1 if v.one_way(n.e) or f.dot(n.dir) >= 0.0 else -1
	var at: float = n.s if dir > 0 else v.len_[n.e] - n.s
	var l := _lane(n.e, v.along(n.e, at, dir))
	_put(l[0], l[1], v.level(n.e, at, dir))

# --- sol

## Sol sous une roue : [adhérence, rugosité, traînée, hauteur]. La bordure de trottoir est adoucie sur la largeur du pneu.
func under(p: Vector2) -> Array:
	var q := Ville.plan(p)
	var dk := Relief.tablier(p, alt() if not (d.pc and d.pc.soft) else alt() + 0.3)
	if not dk.is_empty() and dk[0] > Relief.h(p) - 0.3: return [1.0, 0.8, 0.0, 0.0] if dk[1] else [0.95, 1.2, 0.0, 0.11]
	var c := city.ground(q)
	var y := 0.0
	for o in [Vector2.ZERO, Vector2(0.17, 0), Vector2(-0.17, 0), Vector2(0, 0.17), Vector2(0, -0.17)]:
		var k := city.ground(q + o)
		y += -0.8 if k == Ville.WA else (0.11 if Cite.raised(k) else 0.0)
	y *= 0.2
	match c:
		Ville.AS, Ville.PK: return [1.0, 0.8, 0.0, y]
		Ville.SW: return [0.95, 1.2, 0.0, y]
		Ville.PL: return [0.88, 1.8, 0.0, y]
		Ville.GV, Ville.BA: return [0.70, 3.0, 0.03, y]
		Ville.WA: return [0.35, 1.0, 0.6, y]
	return [0.60, 4.0, 0.06, y]

# --- obstacles

## Contacts de la voiture : [normale vers elle, point, profondeur, rayon de l'empreinte, voiture touchée ou null].
func contacts(p: Vector2, yaw: float, h: Vector2) -> Array:
	var o := []
	var q := Ville.plan(p)
	for w in city.walls(q, h.length() + 0.1, alt()):
		var a := Ville.plan(w[0])
		var b := Ville.plan(w[1])
		var x := Crash.overlap(p, yaw, h, (a + b) * 0.5, (b - a).angle(), Vector2(a.distance_to(b) * 0.5, 0.04))
		if not x.is_empty(): o.append([x.n, x.p, x.depth, 0.9, null])
	for w in city.posts(q, h.length() + 0.7, alt()):
		var c := Ville.plan(w[0])
		var l := (c - p).rotated(-yaw)
		var k := l.clamp(-h, h)
		var g := l - k
		var r: float = w[1]
		if g.length() >= r: continue
		var n: Vector2
		var dep: float
		if g.length() > 0.001: n = -g.normalized(); dep = r - g.length()
		else:
			var ex := h.x - absf(l.x)
			var ey := h.y - absf(l.y)
			n = Vector2(-signf(l.x), 0) if ex < ey else Vector2(0, -signf(l.y))
			dep = minf(ex, ey) + r
		o.append([n.rotated(yaw), p + k.rotated(yaw), dep, 0.2, null])
	for w in city.hulls(q, h.length() + 3.2, alt()):
		var x := Crash.overlap(p, yaw, h, Ville.plan(w[0]), w[1], w[2])
		if not x.is_empty(): o.append([x.n, x.p, x.depth, 0.8, w[4]])
	return o

func collide(dt: float) -> void:
	_cool = maxf(_cool - dt, 0.0)
	var s: CarSim = d.sim
	var soft: bool = d.pc != null and d.pc.soft
	var h := half
	if d.pc and not soft: h -= Vector2((d.pc.crush.x + d.pc.crush.y) * 0.5, 0)
	if soft:
		_sync()
		# la tôle est calculée par la structure ; ici, seule l'autre voiture reçoit sa part du choc
		for w in city.hulls(Ville.plan(s.pos), h.length() + 3.2, alt()):
			var x := Crash.overlap(s.pos, s.yaw, h + Vector2(0.12, 0.12), Ville.plan(w[0]), w[1], w[2])
			if x.is_empty(): continue
			var rel: Vector2 = Vector2(s.vx, s.vy).rotated(s.yaw) - Ville.plan(w[3])
			var vn := -rel.dot(x.n)
			if vn > 0.6 and not w[4].get("soft", false): _shove(w[4], -x.n * vn * 0.55, x.p)
		return
	for c in contacts(s.pos, s.yaw, h):
		s.pos += c[0] * minf(c[2] + 0.002, 0.8)
		var was := [s.vx, s.vy, s.yaw_rate]
		var ov := Vector2.ZERO
		if c[4] != null:
			ov = (Ville.plan(c[4].get("vel", Vector2.ZERO)) as Vector2).rotated(-s.yaw)
			s.vx -= ov.x; s.vy -= ov.y
		var dv := Crash.bounce(s, c[0], c[1])
		if c[4] != null:
			# masses voisines : chacune prend la moitié du choc
			s.vx = lerpf(was[0], s.vx + ov.x, 0.5); s.vy = lerpf(was[1], s.vy + ov.y, 0.5); s.yaw_rate = lerpf(was[2], s.yaw_rate, 0.5)
			dv *= 0.5
			if dv > 0.3: _shove(c[4], -c[0] * dv, c[1])
		if dv < 0.8: continue
		if d.pc: d.pc.crash_marks(c[0], c[1], dv, c[3])
		elif _cool <= 0.0:
			_cool = 0.12
			Crash.damage(s, dv * 0.7, (c[1] - s.pos).rotated(-s.yaw), half)
			snd.volume_db = clampf(-24.0 + dv * 2.2, -24.0, 2.0)
			snd.pitch_scale = clampf(1.35 - dv * 0.03, 0.7, 1.4)
			snd.play()
			d.shake = minf(d.shake + dv * 0.02, 0.3)

func _shove(c: Dictionary, push: Vector2, at: Vector2) -> void:
	var p := Ville.plan(push)
	var r := Ville.plan(at) - (c.at as Vector2)
	city.strike(c, p, -r.cross(p) * 0.45)

## Boîtes de la bibliothèque native : les obstacles les plus proches, chacun gardant la sienne.
func _sync(jump := false) -> void:
	var s: CarSim = d.sim
	var wd: RefCounted = d.pc.wd
	var q := Ville.plan(s.pos + Vector2(s.vx, s.vy).rotated(s.yaw) * 0.25)
	var want := {}
	if jump or Engine.get_process_frames() % 3 == 0:
		var near := city.walls(q, 16.0 + absf(s.vx) * 0.4, alt())
		near.sort_custom(func(a, b): return a[2] < b[2])
		for w in near.slice(0, WALLS):
			var a: Vector2 = w[0]
			var b: Vector2 = w[1]
			var len_ := a.distance_to(b)
			var dir := (b - a) / maxf(len_, 0.001)
			var m := (a + b) * 0.5 + Vector2(-dir.y, dir.x) * 0.25     # l'épaisseur part vers l'intérieur du bâtiment
			want[Vector4(a.x, a.y, b.x, b.y)] = [Transform3D(Basis(Vector3.UP, -dir.angle()), Vector3(m.x, Relief.h(Ville.plan(m)) + 1.5, m.y)), Vector3(len_ * 0.5, 2.5, 0.25)] if w[4] < -900.0 else [Transform3D(Basis(Vector3.UP, -dir.angle()), Vector3(m.x, w[4] + 0.1, m.y)), Vector3(len_ * 0.5, 1.15, 0.25)]
		for w in city.posts(q, 14.0, alt()).slice(0, 24):
			var c: Vector2 = w[0]
			want[c] = [Transform3D(Basis(Vector3.UP, 0.4), Vector3(c.x, w[3] + 1.5, c.y)), Vector3(w[1], 2.5, w[1])]
		for k in _boxes.keys():
			if k is int or want.has(k): continue
			_free(k)
		for k in want:
			if _boxes.has(k) or _spare.is_empty(): continue
			var i: int = _spare.pop_back()
			_boxes[k] = i
			wd.boite_forme(i, want[k][0], want[k][1])
	var seen := {}
	for w in city.hulls(q, 18.0, alt()):
		if w[4].get("soft", false): continue      # laissée dehors : sa structure souple est déjà dans ce monde
		var id: int = (w[4].car as Object).get_instance_id()
		seen[id] = true
		var t := Transform3D(Relief.seat(Ville.plan(w[0]), w[1], w[4].get("lv", -Relief.HAUT)), Vector3(w[0].x, w[4].y + 0.72, w[0].y))
		var vel := Vector3(w[3].x, 0, w[3].y)
		if _boxes.has(id): wd.bouge_boite(_boxes[id], t, vel)
		elif not _spare.is_empty():
			_boxes[id] = _spare.pop_back()
			wd.boite_forme(_boxes[id], t, Vector3(w[2].x * 0.97, 0.55, w[2].y * 0.94))
	for k in _boxes.keys(): if k is int and not seen.has(k): _free(k)

func _free(k) -> void:
	_spare.append(_boxes[k])
	d.pc.wd.bouge_boite(_boxes[k], Transform3D(Basis(), Vector3(0, -900, 0)), Vector3.ZERO)
	_boxes.erase(k)

## Une façade entre la voiture et la caméra : la caméra passe devant.
func clear(from: Vector3, to: Vector3) -> Vector3:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var best := 1.0
	for w in city.walls((a + b) * 0.5, a.distance_to(b) * 0.5 + 0.4, minf(from.y, to.y) - 0.6):
		if w[4] > -900.0: continue      # un garde-corps ne cache pas la voiture
		var x = Geometry2D.segment_intersects_segment(a, b, w[0], w[1])
		if x != null: best = minf(best, a.distance_to(x) / maxf(a.distance_to(b), 0.01))
	return to if best >= 1.0 else from.lerp(to, maxf(best - 0.06, 0.15))

# --- image par image

func drive(dt: float) -> void:
	var s: CarSim = d.sim
	var soft: bool = d.pc != null and d.pc.soft
	var q := Ville.plan(s.pos)
	var g := under(s.pos)
	var wet: float = d.pc.grip() if d.pc else 1.0
	s.surface = g[0] * wet if not soft else wet
	s.roll_extra = g[2] if not soft else 0.0
	var f := Vector2.from_angle(s.yaw)
	s.grade = clampf((Relief.h(s.pos + f, alt()) - Relief.h(s.pos - f, alt())) * 0.5, -0.2, 0.2) if not soft else 0.0
	s.advance(dt)
	# bord de la carte
	var lim: float = v.head.t * v.head.nx * 0.5 - 60.0
	if absf(s.pos.x) > lim or absf(s.pos.y) > lim:
		UI.toast(d, "Fin de la zone cartographiée : demi-tour.", UI.WARN, 2.5)
		rescue()
		return
	_wet_t = _wet_t + dt if city.ground(q) == Ville.WA and alt() < Relief.h(s.pos) + 0.8 else 0.0
	if _wet_t > 1.6:
		UI.toast(d, "À l'eau ! La dépanneuse t'a remis sur la route.", UI.WARN, 3.0)
		rescue()
		return
	here_y = alt()
	Relief.moi = here_y + 0.3
	city.walker = false
	city.tick(dt, q, s.yaw, maxf(s.vx, 0.0), here_y)
	if d.foot: d.foot.at_home(q, here_y, true)
	_t -= dt
	if _t <= 0.0:
		_t = 0.2
		_guide(q)
	mini_.queue_redraw()

## Guidage du joueur à pied : plaque de rue, lieux et plan suivent ses pas.
func stroll(dt: float, q: Vector2, f: Vector2) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.3
		_guide(q, f)
	mini_.queue_redraw()

## Hauteur de caisse de la version simple : relief et trottoir moyennés sur les quatre roues.
func height(dt: float) -> float:
	var s: CarSim = d.sim
	var y := 0.0
	for c in [Vector2(s.a, 0.7), Vector2(s.a, -0.7), Vector2(-s.b, 0.7), Vector2(-s.b, -0.7)]: y += under(s.pos + (c as Vector2).rotated(s.yaw))[3]
	var to := Relief.h(s.pos, _y) + y * 0.25
	_y = lerpf(_y, to, clampf(dt * 16.0, 0.0, 1.0)) if absf(to - _y) < 2.0 else to
	return _y

func _guide(q: Vector2, f := Vector2.ZERO) -> void:
	var s: CarSim = d.sim
	if f == Vector2.ZERO: f = Ville.plan(Vector2.from_angle(s.yaw))
	road = v.nearest(q, Callable(), 12.0)
	var nm := ""
	var lim := 0
	if not road.is_empty():
		nm = v.name_(road.e)
		lim = v.speed(road.e)
		if v.one_way(road.e) and f.dot(road.dir) < -0.6 and s.vx > 2.0 and road.d < v.width(road.e) * 0.5: nm = "Sens interdit !"
	if nm != "" or road.is_empty(): plate.text = nm
	plate.visible = plate.text != ""
	plate.add_theme_color_override("font_color", UI.BAD if nm == "Sens interdit !" else Color.WHITE)
	sign_.visible = lim > 0
	sign_.text = str(lim)
	sign_.add_theme_color_override("font_color", Color(0.85, 0.05, 0.05) if s.kmh() > lim + 5 else Color(0.06, 0.06, 0.07))
	# lieux
	for x in v.head.dest:
		if Vector2(x[1], x[2]).distance_to(q) < 95.0 and not Game.data.lieux.has(x[0]):
			Game.data.lieux[x[0]] = true
			Game.save()
			UI.toast(d, "%s\nLieu découvert : %d sur %d" % [x[0], Game.data.lieux.size(), v.head.dest.size()], UI.OK, 3.5)
	turn_.text = ""
	if goal.is_empty(): return
	if way.is_empty() or q.distance_to(goal.p) < 45.0 or way.length - _run(q) < 25.0:
		if not way.is_empty(): UI.toast(d, "Arrivé : " + goal.name, UI.OK)
		set_goal({})
		return
	var done := _run(q)
	if _stray > 28.0:
		way = v.route(q, goal.p, f)
		way_i = 0
		if way.is_empty(): set_goal({}); return
		done = _run(q)
	var left: float = way.length - done
	var t := "%s : %s" % [goal.name, _dist(left)]
	for x in way.turns:
		if x[0] > done + 2.0:
			t = "%s%s dans %s" % [x[1], (", " + x[2]) if x[2] != "" else "", _dist(x[0] - done)] + "\n" + t
			break
	turn_.text = t

static func _dist(x: float) -> String: return "%d m" % (roundi(x / 10.0) * 10) if x < 1000.0 else UI.num(x / 1000.0, 1) + " km"

## Distance déjà parcourue sur l'itinéraire ; note aussi l'écart à la ligne.
func _run(q: Vector2) -> float:
	var l: PackedVector2Array = way.line
	var bd := INF
	var bi := way_i
	var bp := Vector2.ZERO
	for i in range(maxi(way_i - 3, 0), mini(way_i + 40, l.size() - 1)):
		var c := Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1])
		var x := c.distance_to(q)
		if x < bd: bd = x; bi = i; bp = c
	way_i = bi
	_stray = bd
	if not way.has("cum"):
		var c := PackedFloat32Array([0.0])
		for i in range(1, l.size()): c.append(c[i - 1] + l[i].distance_to(l[i - 1]))
		way.cum = c
	return way.cum[bi] + l[bi].distance_to(bp)

func set_goal(g: Dictionary) -> void:
	goal = g
	way = {}
	way_i = 0
	_stray = 0.0
	if turn_: turn_.text = ""
	if g.is_empty(): return
	var s: CarSim = d.sim
	way = v.route(Ville.plan(s.pos), g.p, Ville.plan(Vector2.from_angle(s.yaw)))
	if way.is_empty(): goal = {}; UI.toast(d, "Aucune route ne mène là-bas.", UI.WARN)

# --- affichage

func hud() -> void:
	mini_ = Control.new()
	mini_.clip_contents = true
	mini_.mouse_filter = Control.MOUSE_FILTER_STOP
	mini_.draw.connect(_draw_mini)
	mini_.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: open_map())
	d.add_child(UI.place(mini_, [1, 0, 1, 0], [-UI.MARGIN - 200, 14, -UI.MARGIN, 184]))
	plate = Label.new()
	plate.add_theme_font_override("font", load("res://assets/fonts/BarlowCondensed-SemiBold.ttf"))
	plate.add_theme_font_size_override("font_size", 25)
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_theme_stylebox_override("normal", UI.box(Color(0.03, 0.12, 0.36, 0.94), 4, Color(0.10, 0.42, 0.22), 9))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(plate)
	var y := 10 if d.pc == null else 62
	d.add_child(UI.place(c, [0.5, 0, 0.5, 0], [-260, y, 260, y + 44]))
	turn_ = UI.label("", 23, UI.TXT)
	turn_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	turn_.add_theme_constant_override("outline_size", 7)
	turn_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(UI.place(turn_, [0.5, 0, 0.5, 0], [-330, y + 50, 330, y + 110]))
	sign_ = Label.new()
	sign_.add_theme_font_override("font", load("res://assets/fonts/BarlowCondensed-SemiBold.ttf"))
	sign_.add_theme_font_size_override("font_size", 28)
	sign_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var b := UI.box(Color(0.96, 0.96, 0.95), 30, Color(0.80, 0.03, 0.05), 0)
	b.set_border_width_all(6)
	sign_.add_theme_stylebox_override("normal", b)
	sign_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.add_child(UI.place(sign_, [1, 0, 1, 0], [-UI.MARGIN - 268, 14, -UI.MARGIN - 210, 72]))
	var cr := UI.label("© contributeurs OpenStreetMap, IGN", 14, Color(1, 1, 1, 0.75))
	cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cr.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	cr.add_theme_constant_override("outline_size", 4)
	d.add_child(UI.place(cr, [1, 0, 1, 0], [-UI.MARGIN - 240, 184, -UI.MARGIN, 204]))

const INK := {"motorway": ["e8823a", 5.0], "trunk": ["e8963f", 4.5], "primary": ["f0c25a", 4.0], "secondary": ["f3e39a", 3.4], "tertiary": ["ffffff", 3.0], "unclassified": ["d5dae0", 2.2], "residential": ["b9c0c9", 1.9], "living_street": ["9aa3ad", 1.5], "pedestrian": ["8a7f9a", 1.4], "service": ["6d7680", 1.0], "track": ["6b6250", 0.8]}

func _draw_mini() -> void:
	var s: CarSim = d.sim
	var q := Ville.plan(s.pos)
	var k := 0.42
	var c := mini_.size * 0.5
	mini_.draw_rect(Rect2(Vector2.ZERO, mini_.size), Color(0.07, 0.085, 0.11, 0.88))
	if _roads_at.distance_to(q) > 60.0:
		_roads_at = q
		_roads.clear()
		var seen := {}
		for i in range(-3, 4):
			for j in range(-3, 4):
				for e in v.around(q + Vector2(i, j) * 100.0):
					if seen.has(e) or v.kind(e) == "service": continue
					seen[e] = true
					_roads.append([v.pts.slice(v.start[e], v.start[e + 1]), v.kind(e)])
		_roads.sort_custom(func(a, b): return INK[a[1]][1] < INK[b[1]][1])
	mini_.draw_set_transform(c - q * k, 0.0, Vector2(k, k))
	for r in _roads: mini_.draw_polyline(r[0], Color(INK[r[1]][0]), INK[r[1]][1] / k)
	if not way.is_empty(): mini_.draw_polyline((way.line as PackedVector2Array).slice(maxi(way_i - 2, 0), way_i + 60), Pc.ACC2, 4.5 / k)
	mini_.draw_set_transform(Vector2.ZERO)
	for x in v.head.dest:
		var p := (Vector2(x[1], x[2]) - q) * k + c
		if Rect2(Vector2.ZERO, mini_.size).has_point(p): mini_.draw_circle(p, 4.5, UI.OK if Game.data.lieux.has(x[0]) else UI.WARN)
	if perron:
		for id: String in Foyer.LIEUX:
			var p: Vector2 = (Foyer.LIEUX[id].q - q) * k + c
			if Rect2(Vector2.ZERO, mini_.size).grow(-7).has_point(p): maison(mini_, p, 7.0, UI.ACC if Foyer.owned(id) else Color(0.75, 0.85, 1.0))
	_arrow(mini_, c, s.yaw, 9.0)
	mini_.draw_rect(Rect2(Vector2.ONE, mini_.size - Vector2.ONE * 2), Color(1, 1, 1, 0.25), false, 2.0)

## Petite maison du plan : orange chez soi, bleutée à vendre.
static func maison(on: Control, p: Vector2, r: float, c: Color) -> void:
	var o := PackedVector2Array()
	for x in [Vector2(-1.15, 0), Vector2(0, -1.1), Vector2(1.15, 0), Vector2(0.8, 0), Vector2(0.8, 0.95), Vector2(-0.8, 0.95), Vector2(-0.8, 0)]: o.append(p + x * r)
	on.draw_colored_polygon(o, c)
	o.append(o[0])
	on.draw_polyline(o, Color(0.02, 0.03, 0.05), 1.5, true)

static func _arrow(on: Control, c: Vector2, yaw: float, r: float) -> void:
	var f := Ville.plan(Vector2.from_angle(yaw))
	var n := f.orthogonal()
	var p := PackedVector2Array([c + f * r * 1.3, c - f * r + n * r * 0.8, c - f * r * 0.5, c - f * r - n * r * 0.8])
	on.draw_colored_polygon(p, UI.ACC)
	p.append(p[0])
	on.draw_polyline(p, Color.WHITE, 1.5, true)

func open_map() -> void:
	if big: return
	big = CityMap.new(self)
	d.add_child(big)

func close_map() -> void:
	if big: big.queue_free(); big = null
