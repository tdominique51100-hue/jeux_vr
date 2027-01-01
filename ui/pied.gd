class_name Pied
extends Node
## À pied dans Reims : le joueur descend de sa voiture, marche, monte dans une autre, garée ou arrêtée dans la circulation, ou s'en fait livrer une.
## Chaque voiture quittée reste où on l'a laissée, avec ses bosses, et se reprend.
const MAX := 6                  ## voitures gardées dehors
const TALL := 1.68              ## hauteur des yeux
const REACH := 1.9              ## distance à la carrosserie pour ouvrir
var d: Control
var on := false
var at := Vector2.ZERO          ## position sur le plan de la ville
var y := 0.0
var yaw := 0.0                  ## cap du regard : la direction du plan est (-sin, -cos)
var pitch := -0.08
var vel := Vector2.ZERO
var face := Vector2.DOWN
var eyes := false               ## vue par les yeux
var fleet: Array = []           ## voitures laissées dehors : {car, sim, build, own, pc, ...}
var aim := {}                   ## voiture à portée de main
var menu: Control
var test_move := Vector2.INF    ## commande imposée par les essais
var _herd: MultiMeshInstance3D
var _ph := 0.0
var _gait := 0.0
var _stride := 0.0
var _dist := 3.3
var _steps: AudioStreamPlayer
var _door: AudioStreamPlayer
var _tip: Label
var _veil: ColorRect
var _busy := false
var _own := {}                  ## uid de la voiture du parc conduite, "" sinon
var _filter := ""
var chez := ""                  ## logement devant lequel on se trouve
var inside: Chez                ## intérieur ouvert par-dessus la ville

func _init(s: Control) -> void: d = s

func _ready() -> void:
	var m := Passants.meshes(Gfx.on and FileAccess.file_exists(Passants.FIN))
	if not m.is_empty():
		_herd = Passants.herd(m[0], 1)
		d.world.add_child(_herd)
	_steps = AudioStreamPlayer.new(); _steps.stream = Snd.step(); _steps.volume_db = -15.0; add_child(_steps)
	_door = AudioStreamPlayer.new(); _door.stream = Snd.door(); _door.volume_db = -6.0; add_child(_door)
	_tip = UI.label("", 24, UI.TXT)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_tip.add_theme_constant_override("outline_size", 7)
	d.add_child(UI.place(_tip, [0.5, 1, 0.5, 1], [-420, -150, 420, -112]))
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 0)
	_veil.hide()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.add_child(_veil)

func _exit_tree() -> void:
	_grab(false)
	for o in fleet: d.pc.save_own(o.sim, o.own)

static func _grab(yes: bool) -> void:
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if yes else Input.MOUSE_MODE_VISIBLE

func _city() -> Cite: return d.town.city

# --- descendre et monter

func toggle() -> void:
	if _busy or menu or d.veil or d.town.big or inside: return
	if on:
		if aim.is_empty(): UI.toast(d, "Approche-toi d'une voiture.", UI.DIM, 1.4)
		else: _fade(take.bind(aim))
	else: get_out()

## Voile noir très bref : le temps d'ouvrir la portière et de s'asseoir.
func _fade(f: Callable) -> void:
	if DisplayServer.get_name() == "headless": f.call(); return
	_busy = true
	_veil.show()
	var t := create_tween()
	t.tween_property(_veil, "color:a", 1.0, 0.16)
	t.tween_callback(f)
	t.tween_interval(0.10)
	t.tween_property(_veil, "color:a", 0.0, 0.30)
	t.tween_callback(func(): _busy = false; _veil.hide())

func get_out() -> bool:
	var s: CarSim = d.sim
	if Vector2(s.vx, s.vy).length() > 1.6:
		UI.toast(d, "Arrête la voiture avant de descendre.", UI.WARN, 1.6)
		return false
	var c: Node3D = d.car
	var h: Vector2 = d.pc.half
	var b := c.global_transform.basis
	var found := false
	# portière du conducteur à gauche ; si elle est bloquée, on sort où il y a la place
	for o: Vector2 in [Vector2(-0.15, 1), Vector2(-0.15, -1), Vector2(1.2, 1), Vector2(1.2, -1), Vector2(-1.2, 1), Vector2(-1.2, -1), Vector2(1.9, 0), Vector2(-1.9, 0)]:
		var p := c.global_position + b * (Vector3(o.x * h.x if absf(o.x) > 1.5 else o.x, 0, o.y * (h.y + 0.42)) + Vector3(signf(o.x) * 0.0, 0, 0))
		var q := Vector2(p.x, p.z)
		y = d.town.alt()
		if _clear(q): at = q; found = true; break
	if not found:
		UI.toast(d, "Impossible d'ouvrir les portières ici.", UI.WARN, 1.6)
		return false
	on = true
	y = _floor(at)
	vel = Vector2.ZERO
	yaw = s.yaw - PI / 2
	face = dir()
	pitch = -0.08
	s.throttle = 0.0; s.brake = 1.0; s.hand = true; s.steer = 0.0
	s.eng.running = false
	d.steer = 0.0
	_lit(d.car, false)
	_sound(1.0)
	d.pc.on_foot(true)
	_grab(true)
	return true

func dir() -> Vector2: return Vector2(-sin(yaw), -cos(yaw))

func _sound(p: float) -> void: _door.pitch_scale = p * randf_range(0.96, 1.04); _door.play()

static func _lit(c: CarView, yes: bool) -> void:
	for l: Light3D in c.find_children("*", "Light3D", true, false): l.visible = yes

## Assied le joueur dans la voiture visée.
func take(o: Dictionary) -> void:
	match o.kind:
		"mine": _resume()
		"fleet": _resume(o.ref)
		_:
			var c: Dictionary = o.ref
			var b := Build.from_dict((c.build as Build).to_dict())
			var p := Ville.plan(c.at)
			var lv: float = c.lv
			# la voiture de la ville quitte sa réserve : c'est désormais celle du joueur
			if c.has("e"): c.e = -1
			else: _city().knocked[c.home] = true; c.home = Vector2.INF
			c.hit = 0.0
			var ya: float = c.yaw
			c.at = Vector2(1e6, 1e6); c.car.position.y = -300
			_leave()
			_new(b, p, ya, lv, "")
	_sit()

func _sit() -> void:
	on = false
	aim = {}
	_grab(false)
	if _herd: _herd.multimesh.visible_instance_count = 0
	var s: CarSim = d.sim
	s.hand = false; s.brake = 0.0
	s.gear = maxi(s.gear, 1)
	if not s.eng.running and s.eng.can_run() == "":
		s.eng.rpm = s.eng.spec.idle
		s.eng.running = true
	_lit(d.car, true)
	_sound(0.86)
	d.pc.on_foot(false)
	d.cam_yaw = s.yaw
	_tip.text = ""
	UI.toast(d, Game.build.car().name + "\n" + Game.build.spec().full_name(), UI.TXT, 2.4)

## La voiture conduite rejoint celles laissées dehors.
func _leave() -> void:
	var o: Dictionary = d.pc.unhook()
	o.own = own()
	o.gar = _arg("gar")
	o.at = Ville.plan(o.sim.pos); o.yaw = o.sim.yaw; o.half = o.pc.half; o.vel = Vector2.ZERO; o.home = Vector2.INF
	o.lv = d.town.alt() + 0.3
	o.y = d.town.alt()
	o.hit = 0.0; o.id = o.build.car_id; o.wheel = o.build.car().wheel
	o.left = true
	if d.get_meta("rentree", false):
		# elle est au garage : rien ne reste dans la rue
		d.set_meta("rentree", false)
		d.pc.scrap(o)
		return
	_lit(o.car, false)
	fleet.append(o)
	_city().dehors.append(o)
	while fleet.size() > MAX:
		var old: Dictionary = fleet.pop_front()
		_city().dehors.erase(old)
		d.pc.save_own(old.sim, old.own)
		d.pc.scrap(old)

func own() -> String: return _arg("own")
func _arg(k: String) -> String: return (d.get_meta("args", {}) as Dictionary).get(k, "")
func _set_own(u: String, gar := "") -> void:
	var a: Dictionary = (d.get_meta("args", {}) as Dictionary).duplicate()
	for k in [["own", u], ["gar", gar]]:
		if k[1] == "": a.erase(k[0])
		else: a[k[0]] = k[1]
	d.set_meta("args", a)

func _resume(o := {}) -> void:
	if o.is_empty(): return
	_leave()
	fleet.erase(o)
	_city().dehors.erase(o)
	_set_own(o.own, o.get("gar", ""))
	Game.build = o.build
	d.pc.hook(o)

func _new(b: Build, p: Vector2, ya: float, lv: float, uid: String, gar := "") -> void:
	_set_own(uid, gar)
	Game.build = b
	d.pc.fresh()
	d.town._put(p, ya, lv)

# --- marche

## Place libre pour un corps de 30 cm de rayon.
func _clear(q: Vector2) -> bool:
	var c := _city()
	if c.ground(q) == Ville.BT and not Cite.aloft(q, y): return false
	if not c.walls(q, 0.28, y).is_empty(): return false
	for w in c.posts(q, 0.9, y): if w[0].distance_to(q) < w[1] + 0.26: return false
	for w in _hulls(q): if _out(q, w).length() > 0.0: return false
	return true

func _hulls(q: Vector2) -> Array:
	var a := _city().hulls(q, 4.5, y)
	if not d.get_meta("rentree", false): a.append([Ville.plan(d.sim.pos), d.sim.yaw, d.pc.half, Vector2.ZERO, {}])
	return a

## Déplacement qui sort q de la voiture w, nul si q est dehors.
static func _out(q: Vector2, w: Array) -> Vector2:
	var l: Vector2 = Ville.plan(q - w[0]).rotated(-w[1])
	var h: Vector2 = w[2] + Vector2(0.26, 0.26)
	if absf(l.x) >= h.x or absf(l.y) >= h.y: return Vector2.ZERO
	var e := Vector2(h.x - absf(l.x), h.y - absf(l.y))
	return Ville.plan((Vector2(signf(l.x) * e.x, 0) if e.x < e.y else Vector2(0, signf(l.y) * e.y)).rotated(w[1]))

func _floor(q: Vector2) -> float:
	var p := Ville.plan(q)
	var k := Relief.tablier(p, y + 0.5)
	if not k.is_empty() and k[0] > Relief.h(p) - 0.3: return k[0] + (0.0 if k[1] else 0.11)
	return Relief.h(p) + (0.11 if Cite.raised(_city().ground(q)) else 0.0)

func walk(dt: float) -> void:
	dt = minf(dt, 0.05)
	var c := _city()
	var mv := Keys.move() if test_move == Vector2.INF else test_move
	if menu or d.veil or d.town.big or _busy: mv = Vector2.ZERO
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.15: yaw -= rs.x * dt * 2.6; pitch = clampf(pitch - rs.y * dt * 1.8, -1.2, 1.1)
	var run := Input.is_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK)
	var f := dir()
	var want := (f * mv.y + Vector2(-f.y, f.x) * mv.x) * (5.2 if run else 1.9)
	vel = vel.move_toward(want, (14.0 if want.length() > vel.length() else 18.0) * dt)
	var n := maxi(1, ceili(vel.length() * dt / 0.12))
	for i in n:
		var nx := at + vel * dt / n
		# on glisse le long des façades, des poteaux et des carrosseries
		for w in c.walls(nx, 0.30, y): nx += (nx - w[3]).normalized() * (0.30 - w[2])
		for w in c.posts(nx, 0.9, y):
			var g: float = w[1] + 0.27 - w[0].distance_to(nx)
			if g > 0.0: nx += (nx - w[0]).normalized() * g
		for w in _hulls(nx): nx += _out(nx, w)
		var bad := c.ground(nx) in [Ville.BT, Ville.WA] and not Cite.aloft(nx, y) and not c.ground(at) in [Ville.BT, Ville.WA]
		if bad or absf(_floor(nx) - y) > 0.9 or not c.walls(nx, 0.16, y).is_empty(): vel = Vector2.ZERO; break
		at = nx
	y = move_toward(y, _floor(at), maxf(absf(_floor(at) - y) * 14.0, 0.6) * dt)
	var lim: float = d.town.v.head.t * d.town.v.head.nx * 0.5 - 60.0
	at = at.clamp(Vector2(-lim, -lim), Vector2(lim, lim))
	var sp := vel.length()
	if sp > 0.3: face = face.slerp(vel / sp, minf(dt * 10.0, 1.0)) if absf(face.angle_to(vel)) < 3.0 else vel / sp
	_gait = move_toward(_gait, clampf(sp / 1.2, 0.0, 1.0), 5.0 * dt)
	_ph += sp * dt / (1.42 if sp < 2.6 else 2.3)
	_stride += sp * dt
	if _stride > (0.72 if sp < 2.6 else 1.25):
		_stride = 0.0
		_steps.pitch_scale = randf_range(0.88, 1.14)
		_steps.volume_db = -17.0 if sp < 2.6 else -11.0
		_steps.play()
	# la voiture quittée finit de se poser, puis dort
	var s: CarSim = d.sim
	s.throttle = 0.0; s.brake = 1.0; s.hand = true
	if d.get_meta("rentree", false): pass
	elif d.pc.soft:
		if not d.pc.wd.etat(d.pc.me.id).dort:
			s.advance(dt)
			if absf(s.vx) < 0.05 and absf(s.vy) < 0.05 and absf(s.yaw_rate) < 0.05: d.pc.wd.dort(d.pc.me.id, true)
	else: s.advance(dt); s.vx = move_toward(s.vx, 0.0, 9.0 * dt)
	Relief.moi = y + 0.5
	c.mine = {"at": Ville.plan(s.pos) if not d.get_meta("rentree", false) else Vector2(1e6, 1e6), "half": d.pc.half, "yaw": s.yaw, "y": d.town.alt(), "vel": Vector2.ZERO}
	c.walker = true
	c.tick(dt, at, atan2(f.y, -f.x), 0.0, y)
	_aim()
	at_home(at, y, false)
	d.town.stroll(dt, at, f)

## Voiture la plus proche dont la carrosserie est à portée de main.
func _aim() -> void:
	aim = {}
	var c := _city()
	var bd := REACH
	var l := []
	if not d.get_meta("rentree", false): l.append([Ville.plan(d.sim.pos), d.sim.yaw, d.pc.half, "mine", {}, Game.build])
	for o in fleet: if not o.get("rentree", false): l.append([o.at, o.yaw, o.half, "fleet", o, o.build])
	for o in c.parked + c.cars:
		if o.at.distance_squared_to(at) > 40.0 or absf(o.y - y) > 2.0: continue
		if o.get("v", 0.0) > 1.2: continue
		l.append([o.at, o.yaw, o.half, "city", o, o.build])
	for x in l:
		var q: Vector2 = Ville.plan(at - x[0]).rotated(-x[1])
		var g := (q.abs() - (x[2] as Vector2)).max(Vector2.ZERO).length()
		# à distance égale, celle que l'on regarde
		g += 0.5 * (1.0 - dir().dot((x[0] - at).normalized()))
		if g < bd: bd = g; aim = {"kind": x[3], "ref": x[4], "build": x[5]}
	var pad := not Input.get_connected_joypads().is_empty()
	var k := "Croix droite" if pad else "F"
	var k2 := "Croix gauche" if pad else "G"
	_tip.text = ("%s  Monter dans la %s%s" % [k, aim.build.car().name, "" if aim.kind == "city" else "  (à toi)"]) if not aim.is_empty() else "%s  Se faire livrer une voiture" % k2
	_tip.add_theme_color_override("font_color", UI.ACC if not aim.is_empty() else UI.DIM)

func look(dt: float) -> void:
	var cam: Camera3D = d.cam
	cam.near = 0.05
	cam.v_offset = 0.0; cam.h_offset = 0.0
	var head := Vector3(at.x, y + TALL, at.y)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	if eyes:
		cam.global_transform = Transform3D(b, head + Vector3(0, sin(_ph * TAU * 2.0) * 0.018 * _gait, 0))
		cam.fov = 66.0
	else:
		var side := b.x * 0.42
		var from := head + Vector3(0, 0.05, 0)
		var to := from + side + b.z * _dist
		to.y = maxf(to.y, Relief.h(Vector2(-to.x, to.z), y + 0.5) + 0.25)
		to = d.town.clear(from, to)
		cam.global_transform = Transform3D(b, to)
		cam.fov = 58.0
	if _herd:
		_herd.multimesh.visible_instance_count = 0 if eyes else 1
		Passants.put(_herd.multimesh, 0, at, y, face, 1.0, 0.137, _ph, _gait, 1.04)
		Passants.autour(_herd, at, y, 2.5, 3.0)

func input(e: InputEvent) -> bool:
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_RIGHT: toggle(); return true
			JOY_BUTTON_DPAD_LEFT: catalogue(); return true
			JOY_BUTTON_A: if on and chez != "": knock(); return true
			JOY_BUTTON_Y: if on: eyes = not eyes; return true
			JOY_BUTTON_BACK, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_X: if on: return true
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_F: toggle(); return true
			KEY_G: catalogue(); return true
			KEY_E: if chez != "": knock(); return true
			KEY_C: if on: eyes = not eyes; return true
			KEY_BACKSPACE, KEY_R, KEY_SHIFT, KEY_CTRL: if on: return true
			KEY_V: if on: return true
	if not on: return false
	if e is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask != 0):
		yaw -= e.relative.x * 0.0022 * Game.data.mouse
		pitch = clampf(pitch - e.relative.y * 0.0022 * Game.data.mouse, -1.2, 1.1)
		return true
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _dist = maxf(_dist - 0.3, 1.4)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _dist = minf(_dist + 0.3, 7.0)
		elif menu == null and not d.town.big: _grab(true)
		return true
	return false

# --- catalogue

## Tout le catalogue et les voitures du parc ; celle que l'on choisit attend au bord de la rue la plus proche.
func catalogue() -> void:
	if _busy or menu or d.veil or d.town.big: return
	if not on and Vector2(d.sim.vx, d.sim.vy).length() > 1.6: UI.toast(d, "Arrête la voiture avant d'en changer.", UI.WARN, 1.6); return
	_grab(false)
	var v := UI.vbox(8)
	var find := LineEdit.new()
	find.placeholder_text = "Chercher une marque ou un modèle"
	find.text = _filter
	find.custom_minimum_size.y = 46
	v.add_child(find)
	var list := UI.vbox(6)
	var sc := UI.scroll(list)
	sc.custom_minimum_size.y = 470
	v.add_child(sc)
	var fill := func(t: String) -> void:
		_filter = t
		for c in list.get_children(): c.queue_free()
		# ses propres voitures d'abord : modifiées et enregistrées, puis le parc de l'atelier
		for o in Game.data.garage:
			if _arg("gar") == o.uid or fleet.any(func(x): return x.get("gar", "") == o.uid): continue
			_line(list, Build.from_dict(o.build), "%s   %s" % [o.nom, Foyer.name_of(o.lieu) if o.lieu != "" else "à l'atelier"], "", t, o.uid)
		for o in Game.data.cars:
			var b := Build.from_dict(o.build)
			if fleet.any(func(x): return x.own == o.uid) or own() == o.uid: continue
			_line(list, b, "Ton parc   état %d %%" % (o.body * 100.0), o.uid, t)
		for id in CarDB.C:
			var b := Build.new()
			b.car_id = id; b.engine_id = CarDB.C[id].engine
			_line(list, b, "", "", t)
	fill.call(_filter)
	find.text_changed.connect(fill)
	menu = UI.dialog(d, "Choisir une voiture", v, [["Fermer", func(): _close()]], 760)
	menu.tree_exited.connect(func(): if menu and not menu.is_inside_tree(): menu = null; if on: _grab(true))

func _close() -> void:
	if menu: menu.queue_free(); menu = null
	if on: _grab(true)

func _line(list: Control, b: Build, tag: String, uid: String, t: String, gar := "") -> void:
	var name: String = b.car().name
	var note := "%s   %d ch   %d kg   %s" % [b.spec().full_name(), b.spec().hp, b.mass(), str(b.year())]
	if gar != "": note = "Modifiée   " + note
	if t != "" and not (name + " " + note + " " + tag).to_lower().contains(t.to_lower()): return
	var k := UI.button("", func(): _close(); _fade(deliver.bind(b, uid, gar)), uid + gar != "", 66)
	k.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI.two_lines(k, name, note, tag, uid + gar != "")
	list.add_child(k)

## Place la voiture sur la chaussée la plus proche, au premier endroit libre, et y assied le joueur.
func deliver(b: Build, uid := "", gar := "") -> bool:
	var v: Ville = d.town.v
	var from: Vector2 = at if on else Ville.plan(d.sim.pos)
	var lvl: float = y if on else d.town.alt()
	var n := v.nearest(from, func(e): return v.drivable(e) and absf(maxf(v.level(e, v.len_[e] * 0.5), Relief.h(Ville.plan(from))) - lvl) < 5.0, 120.0)
	if n.is_empty(): UI.toast(d, "Aucune rue à proximité.", UI.WARN, 1.6); return false
	var h := Vector2(b.car().size.x, b.car().size.y) * 0.5
	var f := dir() if on else Ville.plan(Vector2.from_angle(d.sim.yaw))
	var way := 1 if v.one_way(n.e) or f.dot(n.dir) >= 0.0 else -1
	var s0: float = n.s if way > 0 else v.len_[n.e] - n.s
	for k in 60:
		# devant, puis derrière, de deux mètres en deux mètres ; au bout de la rue, la suivante
		var s := s0 + 2.0 * ((k + 1) / 2 + 1) * (1.0 if k % 2 == 0 else -1.0)
		var e: int = n.e
		var w := way
		if s > v.len_[e] - 3.0:
			var nx := _city()._choose(e, w)
			if nx[0] < 0: continue
			s -= v.len_[e]; e = nx[0]; w = nx[1]
		if s < 2.0 or s > v.len_[e] - 1.0: continue
		var a := v.along(e, s, w)
		var l: Array = d.town._lane(e, a)
		var lv := v.level(e, s, w)
		if _taken(Ville.plan(l[0]), l[1], h, lv): continue
		_leave()
		_new(b, l[0], l[1], lv, uid, gar)
		_sit()
		return true
	UI.toast(d, "Pas de place libre dans cette rue.", UI.WARN, 1.8)
	return false

func _taken(q: Vector2, ya: float, h: Vector2, lv: float) -> bool:
	var yy := Relief.h(Ville.plan(q), lv)
	var c := _city()
	for w in c.walls(q, h.y + 0.2, yy): return true
	for w in c.posts(q, h.y + 0.4, yy): return true
	for w in c.hulls(q, 8.0, yy) + ([] if d.get_meta("rentree", false) else [[Ville.plan(d.sim.pos), d.sim.yaw, d.pc.half]]):
		if not Crash.overlap(Ville.plan(q), ya, h + Vector2(0.5, 0.2), Ville.plan(w[0]), w[1], w[2]).is_empty(): return true
	return false

# --- chez soi

## Repère le logement tout proche et propose d'y entrer. Appelé à pied comme au volant.
func at_home(q: Vector2, yy: float, car: bool) -> void:
	var was := chez
	chez = ""
	if d.town.big or menu: return
	if car and Vector2(d.sim.vx, d.sim.vy).length() > 2.5:
		if was != "": _tip.text = ""
		return
	chez = d.town.perron.near(q, yy, car)
	if chez == "":
		if car and was != "": _tip.text = ""
		return
	var l: Dictionary = Foyer.LIEUX[chez]
	var k := "Croix" if not Input.get_connected_joypads().is_empty() else "E"
	if Foyer.owned(chez): _tip.text = "E  Rentrer la voiture au garage" if car else "%s  Rentrer chez toi" % k
	else: _tip.text = "%s  %s, %s : visiter ou acheter" % ["E" if car else k, l.nom, UI.money(l.prix)]
	_tip.add_theme_color_override("font_color", UI.ACC)

func knock() -> void:
	if _busy or menu or inside or d.veil: return
	var id := chez
	if not Foyer.owned(id):
		_grab(false)
		var v := UI.vbox(8)
		v.add_child(UI.label("%s\n%s" % [Foyer.LIEUX[id].rue, Foyer.LIEUX[id].texte], 20, UI.TXT, true))
		v.add_child(UI.button("Visiter", func(): _close(); _fade(enter.bind(id)), false, 52))
		v.add_child(UI.button("Acheter, %s" % UI.money(Foyer.LIEUX[id].prix), func(): _close(); _grab(false); menu = Immo.offer(d, id, func(): menu = null; d.town.perron.refresh(id); _fade(enter.bind(id)), _close), true, 52))
		menu = UI.dialog(d, Foyer.LIEUX[id].nom, v, [["Repartir", _close]], 560)
		return
	if on: _fade(enter.bind(id)); return
	if Foyer.cars(id).size() >= Foyer.places(id) and not Foyer.cars(id).any(func(c): return c.uid == _arg("gar")):
		UI.toast(d, "Le garage est plein : sors d'abord une voiture.", UI.WARN, 2.2); return
	_fade(store.bind(id))

## La voiture conduite rejoint le garage : enregistrée si elle ne l'était pas, rangée derrière la façade.
func store(id: String) -> void:
	var uid := _arg("gar")
	if Game.mine(uid).is_empty() and own() != "":
		UI.toast(d, "Cette voiture appartient au parc de l'atelier : elle reste dans la rue.", UI.DIM, 2.6)
		if get_out(): enter(id)
		return
	var b := Game.build
	uid = Game.keep_car(b, Game.mine(uid).get("nom", ""), uid)
	Game.mine(uid).lieu = id
	Game.save()
	_set_own("", uid)
	var l: Dictionary = Foyer.LIEUX[id]
	at = d.town.perron.spots[id].at; y = d.town.perron.spots[id].y
	on = true; vel = Vector2.ZERO
	yaw = atan2(-l.n.x, -l.n.y); face = l.n
	var s: CarSim = d.sim
	s.throttle = 0.0; s.brake = 1.0; s.hand = true; s.steer = 0.0; s.eng.running = false
	d.steer = 0.0
	_lit(d.car, false)
	hide_car(true)
	d.pc.on_foot(true)
	_grab(true)
	enter(id)

## Voiture au garage : retirée de la rue jusqu'à ce qu'on la reprenne.
func hide_car(yes: bool) -> void:
	d.set_meta("rentree", yes)
	(d.car as Node3D).visible = not yes
	if d.pc.soft:
		if yes: d.pc.wd.place(d.pc.me.id, Transform3D(Basis(), Vector3(d.car.position.x, -700, d.car.position.z)), Vector3.ZERO)
		d.pc.wd.dort(d.pc.me.id, yes)

func enter(id: String) -> void:
	if inside: return
	_tip.text = ""
	inside = Chez.open(id, d)
	d.get_parent().add_child(inside)
	d.hide(); d.world.hide()
	d.process_mode = Node.PROCESS_MODE_DISABLED
	Game.current = inside
	inside.parti.connect(out.bind(id))

## Retour dans la rue, à pied devant la porte ou au volant devant le garage.
func out(what: Dictionary, id: String) -> void:
	var c := inside
	inside = null
	c.ville = null
	Game.current = d
	d.process_mode = Node.PROCESS_MODE_INHERIT
	d.show(); d.world.show()
	c.queue_free()
	d.cam.make_current()
	d.town.perron.refresh(id)
	var l: Dictionary = Foyer.LIEUX[id]
	if not on: _leave_seat()
	at = d.town.perron.spots[id].at; y = d.town.perron.spots[id].y
	yaw = atan2(-l.n.x, -l.n.y); face = l.n; vel = Vector2.ZERO
	_grab(true)
	if not what.has("gar"): return
	var e := Game.mine(what.gar)
	if e.is_empty(): return
	e.lieu = ""
	Game.save()
	if _arg("gar") == e.uid and d.get_meta("rentree", false) and JSON.stringify(Game.build.to_dict()) == JSON.stringify(e.build): _out_of_garage(id)
	else: deliver(Build.from_dict(e.build), "", e.uid)

func _leave_seat() -> void:
	on = true
	d.sim.hand = true; d.sim.eng.running = false
	_lit(d.car, false)
	d.pc.on_foot(true)

## La voiture rangée tout à l'heure ressort telle quelle, sur la chaussée devant la porte.
func _out_of_garage(id: String) -> void:
	hide_car(false)
	var p: Array = d.town.before(id)
	d.town._put(p[0], p[1], y)
	_sit()

## Retour à la voiture courante : « Recommencer » et la dépanneuse partent d'elle.
func back_in() -> void:
	if d.get_meta("rentree", false): hide_car(false)
	if on: _sit()
