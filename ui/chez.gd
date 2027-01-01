class_name Chez
extends Control
## Chez soi : on visite le logement à pied, on le meuble et on le repeint, on sort une voiture de son garage.
## Écran à part entière depuis le menu, ou posé par-dessus la ville (voir `ville`).
signal parti(quoi: Dictionary)  ## {} : par la porte ; {"gar": uid} : au volant d'une voiture du garage
const YEUX := 1.66
var id := ""
var ville: Control              ## écran de conduite en pause derrière, nul depuis le menu
var world: Node3D
var logis: Logis
var cam: Camera3D
var pos := Vector3.ZERO
var yaw := 0.0
var pitch := -0.05
var vel := Vector3.ZERO
var mine := false
var edit := false               ## mode décoration
var held := {}                  ## meuble en main
var _was: Array = []            ## sa place d'avant, vide s'il est neuf
var aim := {}                   ## ce que l'on vise : {kind, ...}
var menu: Control
var test_move := Vector2.INF
var _tip: Label
var _bar: Label
var _money: Label
var _cross: Control
var _walk := 0.0
var _bob := 0.0
var _turn := 0.0
var _steps: AudioStreamPlayer
var _cat := 0
var _dirty := 0.0

static func open(home: String, over: Control = null) -> Chez:
	var c := Chez.new()
	c.id = home; c.ville = over
	return c

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var a: Dictionary = get_meta("args", {})
	if id == "": id = a.get("id", Foyer.LIEUX.keys()[0])
	mine = Foyer.owned(id)
	world = Node3D.new()
	add_child(world)
	logis = Logis.new()
	world.add_child(logis)
	logis.setup(id, Game.data.when if Game.data.when in ["jour", "soir", "pluie", "nuit"] else "jour")
	cam = Camera3D.new()
	cam.near = 0.04; cam.far = 60.0; cam.fov = 70.0
	cam.environment = logis.env
	world.add_child(cam)
	cam.make_current()
	for t in logis.plan.trous: if t[0] == "entree": pos = Vector3(t[1], 0, t[2] - 1.0)
	if a.has("garage"): for t in logis.plan.trous: if t[0] == "garage": pos = Vector3(t[1] + t[4] * 0.5 - 0.2, 0, t[2] - 0.7)
	_steps = AudioStreamPlayer.new(); _steps.stream = Snd.step(); _steps.volume_db = -19.0; add_child(_steps)
	_cross = Control.new()
	_cross.mouse_filter = MOUSE_FILTER_IGNORE
	_cross.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_cross.draw.connect(func():
		var c := _cross.size * 0.5
		_cross.draw_circle(c, 2.6, Color(1, 1, 1, 0.85))
		if not aim.is_empty(): _cross.draw_arc(c, 12.0, 0, TAU, 32, UI.ACC, 2.2, true))
	add_child(_cross)
	_tip = _txt(24); _tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(UI.place(_tip, [0.5, 0.5, 0.5, 0.5], [-420, 34, 420, 120]))
	_money = _txt(25)
	add_child(UI.place(_money, [0, 0, 1, 0], [26, 16, -26, 50]))
	_bar = _txt(20)
	_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(UI.place(_bar, [0, 1, 1, 1], [26, -46, -26, -14]))
	_head()
	_grab(true)

func _txt(s: int) -> Label:
	var l := UI.label("", s, UI.TXT)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 7)
	return l

func _exit_tree() -> void:
	_grab(false)
	# parti vers un autre écran : la ville en pause derrière n'a plus lieu d'être
	if is_instance_valid(ville) and ville.is_inside_tree(): ville.queue_free()

func _grab(yes: bool) -> void:
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if yes else Input.MOUSE_MODE_VISIBLE

func _head() -> void:
	_money.text = "%s    %s" % [Foyer.name_of(id), UI.money(Game.data.money)] + ("" if mine else "    VISITE, à vendre %s" % UI.money(Foyer.LIEUX[id].prix))
	if not mine: _bar.text = "ZQSD ou WASD : marcher    Souris : regarder    N : acheter    Échap : ressortir"
	elif not held.is_empty(): _bar.text = "Clic : poser    Molette ou A / E : tourner (Maj : finement)    T : teinte    Suppr : revendre    Clic droit : annuler"
	elif edit: _bar.text = "Clic sur un meuble : le prendre    Clic sur un mur ou un sol : le refaire    N : catalogue    B : finir la décoration"
	else: _bar.text = "ZQSD ou WASD : marcher    B : décorer et meubler    N : catalogue    E : utiliser    Échap : sortir"

# --- marche et regard

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	var w := (Keys.move() if test_move == Vector2.INF else test_move) if menu == null else Vector2.ZERO
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.15 and menu == null: yaw -= rs.x * dt * 2.4; pitch = clampf(pitch - rs.y * dt * 1.8, -1.4, 1.4)
	var run := 1.8 if Input.is_key_pressed(KEY_SHIFT) and held.is_empty() else 1.0
	vel = vel.lerp(Basis(Vector3.UP, yaw) * Vector3(w.x, 0, -w.y) * 1.7 * run, clampf(dt * 10.0, 0.0, 1.0))
	if not logis.libre(pos): _sortir_du_meuble()
	for ax: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var nx := pos + ax * vel.dot(ax) * dt
		if logis.libre(nx): pos = nx
	var sp := vel.length()
	_bob += sp * dt * 4.6; _walk += sp * dt
	if _walk > 0.70 and sp > 0.4: _walk = 0.0; _steps.pitch_scale = randf_range(0.88, 1.12); _steps.play()
	cam.position = pos + Vector3(0, YEUX + sin(_bob) * 0.014 * clampf(sp, 0.0, 1.5), 0)
	cam.rotation = Vector3(pitch, yaw, 0)
	logis.tick(dt, pos)
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0: logis.refresh(); _save()

func _physics_process(_dt: float) -> void:
	if menu: return
	if not held.is_empty(): _carry(); return
	var was := str(aim.get("t", ""))
	_aim()
	if was != str(aim.get("t", "")): _cross.queue_redraw()
	_tip.text = aim.get("t", "")

## Un meuble vient d'être posé sur nous : on se retrouve à côté.
func _sortir_du_meuble() -> void:
	for r in range(1, 24):
		for k in 12:
			var q := pos + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r * 0.2
			if logis.libre(q): pos = q; return

func ray(far := 9.0, skip: Array[RID] = []) -> Dictionary:
	var f := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(f, f - cam.global_basis.z * far, Logis.COUCHE, skip)
	q.hit_from_inside = false
	return cam.get_world_3d().direct_space_state.intersect_ray(q)

func _aim() -> void:
	aim = {}
	var q := Vector2(pos.x, pos.z)
	var f := Vector2(-sin(yaw), -cos(yaw))
	var h := ray(6.0 if edit else 3.2)
	if edit:
		if h.is_empty(): return
		var o: Variant = h.collider.get_meta("obj") if h.collider.has_meta("obj") else null
		if o != null: aim = {"kind": "objet", "o": o, "t": "%s\nClic : déplacer" % Foyer.MEUBLES[o.rec[0]][0]}; return
		# mur ou sol de la pièce visée
		var i := logis.room_at(h.position + h.normal * 0.15)
		if i < 0: return
		if h.normal.y > 0.9: aim = {"kind": "sol", "i": i, "t": "Sol, %s\nClic : changer" % logis.plan.pieces[i][0].to_lower()}
		elif absf(h.normal.y) < 0.1: aim = {"kind": "mur", "i": i, "t": "Murs, %s\nClic : changer" % logis.plan.pieces[i][0].to_lower()}
		return
	for c in logis.cars:
		var d: Vector2 = (c.rect[0] as Vector2) - q
		var g := (d.abs() - (c.rect[1] as Vector2)).max(Vector2.ZERO).length()
		if g < 1.3 and f.dot(d.normalized()) > 0.45: aim = {"kind": "auto", "c": c, "t": "[E]  %s\n%s" % [c.nom, "Rouler, modifier"]}; return
	for t in logis.plan.trous:
		if not t[0] in ["entree", "garage"]: continue
		var d := Vector2(clampf(q.x, t[1] - t[4] * 0.5, t[1] + t[4] * 0.5), t[2]) - q
		if d.length() > 1.7 or f.dot(d.normalized()) < 0.5: continue
		aim = {"kind": t[0], "t": "[E]  Sortir dans la rue" if t[0] == "entree" else "[E]  Porte du garage\n%d place%s sur %d" % [logis.cars.size(), "s occupées" if logis.cars.size() > 1 else " occupée", Foyer.places(id)]}
		return

# --- commandes

func _unhandled_input(e: InputEvent) -> void:
	if menu: return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.0022 * Game.data.mouse
		pitch = clampf(pitch - e.relative.y * 0.0022 * Game.data.mouse, -1.4, 1.4)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless": _grab(true)
				else: use()
			MOUSE_BUTTON_RIGHT: cancel()
			MOUSE_BUTTON_WHEEL_UP: turn(1)
			MOUSE_BUTTON_WHEEL_DOWN: turn(-1)
	elif e is InputEventKey and e.pressed and not (e.echo and held.is_empty()):
		match e.physical_keycode:
			KEY_B: deco_mode()
			KEY_N: if mine: shop() 
			else: _offer()
			KEY_T: tint()
			KEY_DELETE, KEY_X: drop_sale()
			KEY_Q: if not held.is_empty(): turn(1)
			KEY_E: if held.is_empty(): use() 
			else: turn(-1)
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A: use()
			JOY_BUTTON_B: cancel()
			JOY_BUTTON_Y: deco_mode()
			JOY_BUTTON_X: if mine: shop()
			JOY_BUTTON_LEFT_SHOULDER: turn(1)
			JOY_BUTTON_RIGHT_SHOULDER: turn(-1)
			JOY_BUTTON_DPAD_UP: tint()
			JOY_BUTTON_DPAD_DOWN: drop_sale()

func deco_mode() -> void:
	if not mine: _offer(); return
	if not held.is_empty(): return
	edit = not edit
	_head()

func use() -> void:
	if not held.is_empty(): _drop(); return
	match aim.get("kind", ""):
		"objet": take(aim.o)
		"mur": _coats(aim.i, false)
		"sol": _coats(aim.i, true)
		"auto": _auto(aim.c)
		"entree": leave()
		"garage": if mine: _porte() 
		else: leave()

func _ask(head: String, v: Control, w := 620.0) -> void:
	_grab(false)
	menu = UI.dialog(self, head, v, [["Revenir", _back]], w)

func _back() -> void:
	if menu and is_instance_valid(menu): menu.queue_free()
	menu = null
	_grab(true)
	_head()

func _offer() -> void:
	_grab(false)
	menu = Immo.offer(self, id, func(): menu = null; _bought(), _back)

func _bought() -> void:
	mine = true
	logis.deco = Foyer.deco(id)
	# les meubles affichés sont ceux de l'acte de vente
	for o in logis.objs: o.n.queue_free()
	logis.objs.clear()
	for r in logis.deco.objs: logis.spawn(r)
	_back()

func back() -> void:
	if menu: _back(); return
	if not held.is_empty(): cancel(); return
	if edit: deco_mode(); return
	leave()

func leave() -> void:
	_save()
	if ville: parti.emit({})
	else: Game.go("menu")

func _save() -> void: if mine: Game.save()

# --- meubles

func take(o: Dictionary) -> void:
	held = o
	_was = o.rec.duplicate()
	_turn = o.rec[4]
	_ghost(true)
	_head()

func _ghost(yes: bool) -> void:
	for m: GeometryInstance3D in held.n.find_children("*", "GeometryInstance3D", true, false): m.transparency = 0.0 if not yes else 0.25
	held.body.collision_layer = 0 if yes else Logis.COUCHE

## Le meuble suit le regard : contre le mur visé, au sol, au plafond ou sur un autre meuble.
func _carry() -> void:
	var t: String = Foyer.MEUBLES[held.rec[0]][3]
	var h := ray(7.0)
	_tip.text = ""
	if h.is_empty(): held.no = "Trop loin"; _tip.text = held.no; return
	var p: Vector3 = h.position
	var n: Vector3 = h.normal
	var box: AABB = held.box
	var r: Array = held.rec
	var on_wall: bool = absf(n.y) < 0.1 and not h.collider.has_meta("obj")
	held.no = ""
	match t:
		"m", "tm":
			if on_wall:
				r[4] = atan2(n.x, n.z); r[1] = p.x + n.x * (box.size.z * 0.5 + 0.004); r[3] = p.z + n.z * (box.size.z * 0.5 + 0.004); r[2] = maxf(p.y - box.size.y * 0.5, 0.02)
			elif t == "tm" and n.y > 0.9: r[4] = _turn; r[1] = p.x; r[2] = p.y; r[3] = p.z
			else: held.no = "À accrocher sur un mur"
		"p":
			var i := logis.room_at(p + n * 0.1)
			if i < 0: held.no = "Hors de la pièce"
			else: r[1] = p.x + n.x * 0.3; r[3] = p.z + n.z * 0.3; r[4] = _turn; r[2] = logis.plan.pieces[i][5] - box.size.y
		"t":
			if n.y > 0.9: r[1] = p.x; r[2] = p.y; r[3] = p.z; r[4] = _turn
			else: held.no = "À poser sur un meuble ou au sol"
		_:
			if on_wall:
				r[4] = atan2(n.x, n.z); _turn = r[4]
				r[1] = p.x + n.x * (box.size.z * 0.5 + 0.015); r[3] = p.z + n.z * (box.size.z * 0.5 + 0.015)
			else:
				var q := p if n.y > 0.5 else Vector3(p.x, 0, p.z)
				r[1] = q.x; r[3] = q.z; r[4] = _turn
			r[2] = 0.0
			if held.no == "": held.no = logis.gene(held)
	logis.place(held)
	_tip.text = held.no if held.no != "" else Foyer.MEUBLES[r[0]][0]
	_tip.add_theme_color_override("font_color", UI.WARN if held.no != "" else UI.TXT)

func turn(by: int) -> void:
	if held.is_empty(): return
	_turn = wrapf(_turn + by * deg_to_rad(3.0 if Input.is_key_pressed(KEY_SHIFT) else 15.0), -PI, PI)

func _drop() -> void:
	if held.get("no", "") != "": UI.toast(self, held.no, UI.WARN, 1.2); return
	if held.get("neuf", false):
		var c: int = Foyer.MEUBLES[held.rec[0]][2]
		if Game.data.money < c: UI.toast(self, "Il manque %s." % UI.money(c - Game.data.money), UI.WARN, 2.0); return
		Game.data.money -= c
		logis.deco.objs.append(held.rec)
		held.erase("neuf")
	held.erase("dt")
	_ghost(false)
	held = {}; _was = []
	_after()

func _after() -> void:
	_tip.add_theme_color_override("font_color", UI.TXT)
	_dirty = 0.25
	_head()

func cancel() -> void:
	if held.is_empty(): return
	if _was.is_empty(): logis.remove(held)
	else:
		for k in 6: held.rec[k] = _was[k]
		if held.has("dt"): _respawn(held.rec)
		else: logis.place(held); _ghost(false)
	held = {}; _was = []
	_after()

func _respawn(rec: Array) -> Dictionary:
	held.n.queue_free()
	logis.objs.erase(held)
	return logis.spawn(rec)

## Change la teinte d'un tissu, d'un tapis ou d'une cloison.
func tint() -> void:
	var o: Dictionary = held if not held.is_empty() else aim.get("o", {})
	if o.is_empty() or not mine: return
	o.rec[5] = (int(o.rec[5]) + 1) % Foyer.TEINTES.size()
	var carried := not held.is_empty()
	var nw: bool = o.get("neuf", false)
	held = o
	o = _respawn(o.rec)
	if carried:
		held = o; held.dt = true
		if nw: held.neuf = true
		_ghost(true)
	else: held = {}; _after()

## Revente du meuble tenu ou visé, à la moitié du prix.
func drop_sale() -> void:
	var o: Dictionary = held if not held.is_empty() else (aim.get("o", {}) if edit else {})
	if o.is_empty() or not mine: return
	if not o.get("neuf", false):
		var g := roundi(Foyer.MEUBLES[o.rec[0]][2] * 0.5)
		Game.data.money += g
		UI.toast(self, "%s revendu %s." % [Foyer.MEUBLES[o.rec[0]][0], UI.money(g)], UI.OK, 1.6)
	logis.remove(o)
	held = {}; _was = []; aim = {}
	_after()

func buy(m: String) -> void:
	if not held.is_empty(): cancel()
	edit = true
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var q := pos + f * 1.6
	_turn = yaw
	var rec := [m, q.x, 0.0, q.z, _turn, 0]
	held = logis.spawn(rec)
	held.neuf = true
	_was = []
	_ghost(true)
	_head()

func shop() -> void:
	if not held.is_empty(): return
	_grab(false)
	var v := UI.vbox(8)
	var tabs := HFlowContainer.new()
	v.add_child(tabs)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8)
	var sc := UI.scroll(g)
	sc.custom_minimum_size.y = 520
	v.add_child(sc)
	var fill := func(k: int) -> void:
		_cat = k
		for c in g.get_children(): c.queue_free()
		for b: Button in tabs.get_children(): b.modulate = Color(1, 1, 1) if b.get_index() == k else Color(0.65, 0.65, 0.68)
		for m: String in Foyer.MEUBLES:
			var x: Array = Foyer.MEUBLES[m]
			if x[1] != k: continue
			var b := UI.button("", func(): _back(); buy(m), false, 196)
			b.custom_minimum_size.x = 190
			var q := UI.vbox(0)
			q.mouse_filter = MOUSE_FILTER_IGNORE
			q.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 6)
			var im := TextureRect.new()
			im.custom_minimum_size.y = 130; im.mouse_filter = MOUSE_FILTER_IGNORE
			im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var p := "res://assets/pc/chez/v_%s.png" % m
			if ResourceLoader.exists(p): im.texture = load(p)
			q.add_child(im)
			var l := UI.label(x[0], 17, UI.TXT); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.clip_text = true; q.add_child(l)
			var r := UI.label(UI.money(x[2]), 19, UI.OK if Game.data.money >= x[2] else UI.BAD); r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; q.add_child(r)
			b.add_child(q)
			g.add_child(b)
	for k in Foyer.FAMILLES.size(): tabs.add_child(UI.button(Foyer.FAMILLES[k], fill.bind(k), false, 40))
	fill.call(_cat)
	_ask("Catalogue   %s en caisse" % UI.money(Game.data.money), v, 1040)

## Peintures, papiers et sols : aperçu immédiat, payé à la surface.
func _coats(i: int, sol: bool) -> void:
	_grab(false)
	var t: Dictionary = Foyer.SOLS if sol else Foyer.MURS
	var m2 := Foyer.surface(id, i, sol)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 6)
	var now: String = (logis.deco.sols if sol else logis.deco.murs).get(str(i), logis.plan.pieces[i][7 if sol else 6])
	for k: String in t:
		var x: Array = t[k]
		var c := roundi(x[1] * m2)
		var b := UI.button("", func():
			if k != now:
				if Game.data.money < c: UI.toast(self, "Il manque %s." % UI.money(c - Game.data.money), UI.WARN, 2.0); return
				Game.data.money -= c
				logis.paint(i, k, sol)
				_dirty = 0.3
			_back(), k == now, 62)
		b.custom_minimum_size.x = 300
		var h := UI.hbox(10)
		h.mouse_filter = MOUSE_FILTER_IGNORE
		h.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 7)
		var s: Control
		if x[2] != "" and not x[2].begins_with("@"):
			s = TextureRect.new(); s.texture = load("res://assets/pc/tex/%s_col.jpg" % x[2]); s.modulate = Color(x[3]); s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; s.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		else: s = ColorRect.new(); s.color = Color(x[3])
		s.custom_minimum_size = Vector2(56, 46); s.mouse_filter = MOUSE_FILTER_IGNORE
		h.add_child(s)
		var v := UI.vbox(-2)
		v.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(UI.label(x[0], 19, Color(0.09, 0.07, 0.04) if k == now else UI.TXT))
		v.add_child(UI.label("en place" if k == now else UI.money(c), 17, Color(0.25, 0.18, 0.06) if k == now else UI.DIM))
		h.add_child(v)
		b.add_child(h)
		g.add_child(b)
	var sc := UI.scroll(g)
	sc.custom_minimum_size.y = 480
	_ask("%s, %s : %s m²" % ["Sol" if sol else "Murs", logis.plan.pieces[i][0].to_lower(), UI.num(m2, 0)], sc, 980)

# --- garage

func _auto(c: Dictionary) -> void:
	var v := UI.vbox(8)
	v.add_child(UI.label("%s, %s, %d ch, %d kg" % [c.build.car().name, c.build.spec().full_name(), c.build.spec().hp, c.build.mass()], 20, UI.DIM))
	v.add_child(UI.button("Rouler dans Reims", func(): _back(); roule(c.uid), true, 54))
	v.add_child(UI.button("Modifier : style, moteur, châssis", func(): _save(); GarageSlot.edit(c.uid), false, 54))
	v.add_child(UI.button("La renvoyer à l'atelier", func(): Game.mine(c.uid).lieu = ""; logis._garage(); _save(); _back(), false, 54))
	_ask(c.nom, v)

func roule(uid: String) -> void:
	_save()
	if ville: parti.emit({"gar": uid})
	else:
		Game.build = Build.from_dict(Game.mine(uid).build)
		Game.challenge = {}
		Game.go("drive", {"mode": "ville", "chez": id, "gar": uid})

func _porte() -> void:
	var v := UI.vbox(6)
	v.add_child(UI.button("Sortir à pied", func(): _back(); leave(), false, 50))
	if logis.cars.size() < Foyer.places(id):
		v.add_child(UI.label("Faire rentrer une voiture", 20, UI.DIM))
		var n := 0
		for e in Game.data.garage:
			if e.lieu == id: continue
			n += 1
			var b := Build.from_dict(e.build)
			var k := UI.button("", func(): e.lieu = id; logis._garage(); logis.refresh(); _save(); _back(), false, 58)
			UI.two_lines(k, e.nom, "%s, %d ch%s" % [b.car().name, b.spec().hp, ", " + Foyer.name_of(e.lieu) if e.lieu != "" else ", à l'atelier"], "", false)
			v.add_child(k)
		if n == 0: v.add_child(UI.label("Aucune autre voiture enregistrée. Dans « Garage et swap », donne un nom à une voiture modifiée et enregistre-la ; ou gare ici celle que tu conduis.", 19, UI.TXT, true))
	else: v.add_child(UI.label("Le garage est plein.", 20, UI.WARN))
	v.add_child(UI.button("Vendre ce logement", func(): _back(); _grab(false); menu = Immo.part(self, id, func(): menu = null; mine = false; leave(), _back), false, 46))
	_ask("Garage, %d place%s" % [Foyer.places(id), "s" if Foyer.places(id) > 1 else ""], v)

## Passage à l'atelier de modification avec une voiture enregistrée.
class GarageSlot:
	static func edit(uid: String) -> void:
		var e := Game.mine(uid)
		if e.is_empty(): return
		Game.build = Build.from_dict(e.build)
		Game.challenge = {}
		load("res://ui/garage.gd").slot = uid
		Game.go("garage")
