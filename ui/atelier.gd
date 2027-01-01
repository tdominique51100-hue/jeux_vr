extends Control
## Atelier parcouru à pied : on marche, on regarde un poste, on l'utilise.
var world: Node3D
var hall: Hall
var cam: Camera3D
var pos := Vector3(1.5, 0, 6.2)
var yaw := 0.55
var pitch := -0.06
var vel := Vector3.ZERO
var bob := 0.0
var prompt: Label
var cross: Control
var near: Dictionary = {}
var spots: Array = []
var ev: EngineView
var car: CarView
var step_snd: AudioStreamPlayer
var _walked := 0.0
var menu: Control
var theta := 0.0
static var last := []        ## position retrouvée au retour d'un poste

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	Game.walking = true
	world = Node3D.new()
	add_child(world)
	hall = Hall.build(world, "")
	cam = Camera3D.new()
	cam.fov = 68
	cam.near = 0.04
	world.add_child(cam)
	cam.make_current()
	if last.size() == 3: pos = last[0]; yaw = last[1]; pitch = last[2]
	# moteur sur son chevalet
	ev = EngineView.new()
	world.add_child(ev)
	var ids := ["b_s54", "t_2jz", "n_rb26", "e_f140", "f_coy", "p_m97"].filter(func(i): return EngineDB.get_spec(i) != null)
	ev.setup(EngineDB.get_spec(ids[Game.data.day % ids.size()]))
	ev.position = (Hall.POST.moteur as Vector3) + Vector3(0, 0.86, 0)
	Kit.stand(world, ev, 0.86).position += Hall.POST.moteur as Vector3
	car = CarView.new()
	world.add_child(car)
	car.setup(Game.build)
	car.position = Hall.POST.voiture
	car.rotation.y = -0.12
	# voitures du parc, rangées au fond
	if not Game.data.cars.is_empty():
		var o: Dictionary = Game.data.cars[0]
		var k := CarView.new()
		world.add_child(k)
		k.setup(Build.from_dict(o.build))
		k.wear(o.body, o.clean, hash(o.uid))
		k.position = Hall.POST.stock
		hall.solids.append(Rect2(Hall.POST.stock.x - 2.2, Hall.POST.stock.z - 0.95, 4.4, 1.9))
	hall.solids.append(Rect2(-7.3, 0.9, 2.7, 1.4))
	hall.solids.append(Rect2(1.7, 1.2, 4.6, 2.0))
	_spots()
	cross = Control.new()
	cross.mouse_filter = MOUSE_FILTER_IGNORE
	cross.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cross.draw.connect(func():
		var c := cross.size * 0.5
		cross.draw_circle(c, 3.0, Color(1, 1, 1, 0.85))
		if not near.is_empty(): cross.draw_arc(c, 13.0, 0, TAU, 32, UI.ACC, 2.5, true))
	add_child(cross)
	prompt = UI.title("", 28)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	prompt.add_theme_constant_override("outline_size", 8)
	add_child(UI.place(prompt, [0.5, 0.5, 0.5, 0.5], [-420, 40, 420, 130]))
	var m := UI.title("%s    Jour %d    Réputation %d" % [UI.money(Game.data.money), Game.data.day, Game.data.rep], 26)
	m.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	m.add_theme_constant_override("outline_size", 6)
	add_child(UI.place(m, [0, 0, 1, 0], [26, 16, -26, 52]))
	Pc.hint(self, "ZQSD ou WASD : marcher    Souris : regarder    Maj : courir    E ou clic : utiliser    Échap : menu    F12 : photo")
	step_snd = AudioStreamPlayer.new()
	step_snd.stream = Snd.step()
	step_snd.volume_db = -16
	add_child(step_snd)
	_grab(true)

func _spots() -> void:
	var add := func(p: Vector3, r: float, t: String, sub: String, cb: Callable): spots.append({"p": p, "r": r, "t": t, "sub": sub, "cb": cb})
	add.call(Vector3(-6.0, 1.05, 1.6), 1.0, "Poste moteurs", "Démarrer, régler, casser ou démonter un moteur", _bench)
	add.call(Vector3(4.0, 0.8, 2.2), 1.7, "Pont voiture", "Préparer la voiture, changer son moteur", func(): Game.challenge = {}; Game.go("garage"))
	add.call(Vector3(-12.6, 1.0, 5.4), 0.9, "Bureau", "Clients et campagne", func(): Game.go("campaign"))
	add.call(Vector3(-6.7, 1.1, -8.5), 0.55, "Ordinateur", "Bureau d'études : dessiner un moteur", func(): Game.go("design"))
	add.call(Vector3(-5.6, 1.1, -8.5), 0.45, "Banc électrique", "Leçons et pannes au multimètre", func(): Game.go("elec"))
	add.call(Vector3(4.2, 0.9, -5.0), 1.8, "Mon parc", "Voitures à réparer et à vendre", func(): Game.go("market", {"tab": "Mon parc"}))
	add.call(Vector3(-9.4, 0.6, 6.6), 0.7, "Journal d'annonces", "Marché de l'occasion", func(): Game.go("market"))
	add.call(Vector3(14.0, 1.7, 2.2), 1.6, "Porte des essais", "Choisir où rouler", _drive)
	for s in spots:
		var l := hall.text(s.t, (s.p as Vector3) + Vector3(0, 1.0 if s.r > 0.9 else 0.75, 0), 0.0, 0.15, Color(1.0, 0.66, 0.2), 1.6)
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		l.outline_size = 18
		l.outline_modulate = Color(0, 0, 0, 0.75)

func _grab(on: bool) -> void:
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void: _grab(false)

func _ask(head: String, items: Array) -> void:
	_grab(false)
	var v := UI.vbox(8)
	for i in items:
		var b := UI.button("%s\n%s" % [i[0], i[1]], func(): menu.queue_free(); menu = null; _keep(); i[2].call(), false, 66)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
	menu = UI.dialog(self, head, v, [["Revenir", func(): menu = null; _grab(true)]], 620)

func _bench() -> void:
	_ask("Poste moteurs", [["Démarrer un moteur", "Tourner la clé, écouter", func(): Game.go("bench", {"mode": "start"})],
		["Bac à sable", "Pannes, réglages, mesures, démontage libre", func(): Game.go("bench", {"mode": "sandbox"})]])

func _drive() -> void:
	_ask("Où rouler ?", [["Reims", "La vraie ville, avec la voiture de ton choix", func(): menu = load("res://ui/menu.gd").pick_car(self, func(): menu = null; _grab(true))],
		["Chez toi à Reims", "Logements à vendre, décoration, garage", func(): menu = Immo.board(self, func(id): Game.go("chez", {"id": id}), Callable(), func(): menu = null; _grab(true))],
		["Circuit", "Trois virages lents, une longue ligne droite", func(): Game.go("drive", {"mode": "track"})],
		["400 mètres départ arrêté", "Arbre de Noël et chronomètre", func(): Game.go("drive", {"mode": "drag"})],
		["Aire d'essais", "Murs, plots, barrières : ici on a le droit de casser", func(): Game.go("drive", {"mode": "zone"})]])

func _keep() -> void: last = [pos, yaw, pitch]

func _use() -> void:
	if near.is_empty() or menu: return
	_keep()
	(near.cb as Callable).call()

func _unhandled_input(e: InputEvent) -> void:
	if menu: return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.0022 * Game.data.mouse
		pitch = clampf(pitch - e.relative.y * 0.0022 * Game.data.mouse, -1.35, 1.35)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: _grab(true)
		else: _use()
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_E: _use()
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A: _use()

func _free(p: Vector3) -> bool:
	if absf(p.x) > Hall.HX - 0.35 or absf(p.z) > Hall.HZ - 0.35: return false
	for r in hall.solids: if r.grow(0.28).has_point(Vector2(p.x, p.z)): return false
	return true

func _process(dt: float) -> void:
	theta = fmod(theta + dt * 60.0, 720.0)
	ev.animate(theta, null, dt)
	var w := Keys.move() if menu == null else Vector2.ZERO
	var look := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if look.length() > 0.15 and menu == null:
		yaw -= look.x * dt * 2.4
		pitch = clampf(pitch - look.y * dt * 1.8, -1.35, 1.35)
	var run := 1.9 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	var want := (Basis(Vector3.UP, yaw) * Vector3(w.x, 0, -w.y)) * 1.9 * run
	vel = vel.lerp(want, clampf(dt * 9.0, 0.0, 1.0))
	# glisse le long des obstacles
	if not _free(pos): pos = Vector3(1.5, 0, 6.2)
	var nx := pos + Vector3(vel.x * dt, 0, 0)
	if _free(nx): pos = nx
	else: vel.x = 0.0
	var nz := pos + Vector3(0, 0, vel.z * dt)
	if _free(nz): pos = nz
	else: vel.z = 0.0
	var sp := vel.length()
	bob += sp * dt * 4.6
	_walked += sp * dt
	if _walked > 0.72 and sp > 0.4:
		_walked = 0.0
		step_snd.pitch_scale = randf_range(0.88, 1.12)
		step_snd.play()
	cam.position = pos + Vector3(cos(bob * 0.5) * 0.012, 1.70 + sin(bob) * 0.018 * clampf(sp, 0.0, 1.5), 0)
	cam.rotation = Vector3(pitch, yaw, 0)
	# poste visé : le plus proche de l'axe du regard, à portée
	var best := 0.0
	var was := near
	near = {}
	var f := -cam.basis.z
	for s in spots:
		var d: Vector3 = (s.p as Vector3) - cam.position
		if d.length() > 3.0 + s.r: continue
		var c := d.normalized().dot(f)
		var lim := cos(clampf(atan2(s.r, d.length()) * 1.1, 0.12, 1.1))
		if c > lim and c - lim > best - 1e-6: best = c - lim; near = s
	if near != was:
		prompt.text = "" if near.is_empty() else "[E]  %s\n%s" % [near.t, near.sub]
		cross.queue_redraw()

func back() -> void:
	if menu: menu.queue_free(); menu = null; _grab(true); return
	_keep()
	Game.walking = false
	Game.go("menu")
