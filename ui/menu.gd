extends Control
var ev: EngineView
var cam: Orbit
var th := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var w := Node3D.new()
	add_child(w)
	Kit.studio(w); Kit.garage(w)
	ev = EngineView.new()
	w.add_child(ev)
	var ids := ["b_s54", "t_2jz", "m_156", "n_rb26", "e_f140", "o_mez"]
	var s := EngineDB.get_spec(ids[randi() % ids.size()])
	ev.setup(s)
	ev.position.y = 0.86
	Kit.stand(w, ev, 0.86)
	cam = Orbit.new()
	w.add_child(cam)
	cam.auto = 0.10
	cam.dist = 2.0 + ev.length * 0.4
	cam.target = Vector3(0, 0.95, 0)
	cam.shift_x = -0.20
	cam.make_current()
	var g := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.03, 0.035, 0.042, 0.95)); gr.set_color(1, Color(0.03, 0.035, 0.042, 0.0))
	gt.gradient = gr
	g.texture = gt
	g.mouse_filter = MOUSE_FILTER_IGNORE
	g.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(UI.place(g, [0, 0, 0.62, 1], [0, 0, 0, 0]))
	var v := UI.vbox(9)
	add_child(UI.place(v, [0, 0, 0, 1], [UI.MARGIN + 10, 30, UI.MARGIN + 430, -20]))
	v.add_child(UI.title("Mécano Simulateur", 54))
	v.add_child(UI.label("%d vrais moteurs, de %d à aujourd'hui" % [EngineDB.all().size(), 1986], 22, UI.DIM))
	var sp := Control.new()
	sp.custom_minimum_size.y = 10
	v.add_child(sp)
	if Gfx.on: _pc_list(v)
	else: _phone_list(v)
	UI.solid(v)
	var info := UI.label("%s · %s · %d ch à %d tr/min" % [s.full_name(), s.layout_name(), s.hp, s.hp_rpm], 20, UI.DIM)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(UI.place(info, [0.5, 1, 1, 1], [0, -46, -UI.MARGIN, -14]))

## Menu de l'édition PC : l'atelier d'abord, puis un accès direct à chaque métier.
func _pc_list(v: VBoxContainer) -> void:
	v.offset_right = UI.MARGIN + 560
	var main := UI.button("", func(): Game.challenge = {}; Game.go("atelier"), true, 104)
	_fill(main, "Entrer dans l'atelier", "Jour %d, %s €. Tout se fait à pied, d'un poste à l'autre." % [Game.data.day, UI.num(Game.data.money, 0)] if Game.data.day > 1 else "Tout se fait à pied, d'un poste à l'autre.", true)
	v.add_child(main)
	v.add_child(UI.label("Accès direct", 20, UI.DIM))
	_grid(v, [["Clients", "Diagnostic et réparation", "campaign", {}],
		["Bureau d'études", "Dessiner son moteur", "design", {}],
		["Labo électrique", "Schémas et multimètre", "elec", {}],
		["Marché", "Acheter, réparer, revendre", "market", {}],
		["Démarrage", "Tourner la clé, écouter", "bench", {"mode": "start"}],
		["Bac à sable", "Pannes, réglages, casse", "bench", {"mode": "sandbox"}],
		["Garage et swap", "Greffer un moteur", "garage", {}],
		["Poste de réglage", "Tout régler, moteur tournant", "tune", {}],
		["Aire d'essais", "Chocs, slalom, glisse", "drive", {"mode": "zone"}],
		["Rouler dans Reims", "Choisir sa voiture, modifiée ou non", "", reims],
		["Chez toi à Reims", "Acheter, meubler, garer", "", func(): Immo.board(self, func(id): Game.go("chez", {"id": id}))]])
	var h := UI.hbox(9)
	v.add_child(h)
	for b in [UI.button("Réglages", func(): Game.go("settings"), false, 52), UI.button("Quitter", func(): Game.save(); get_tree().quit(), false, 52)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)

## Avec quelle voiture rouler : celle de l'atelier, une voiture modifiée enregistrée, ou une du parc.
func reims() -> void: pick_car(self)
static func pick_car(on: Control, done := Callable()) -> Control:
	var v := UI.vbox(6)
	var box := [null]
	var line := func(b: Build, nom: String, tag: String, args: Dictionary, hot: bool) -> void:
		var k := UI.button("", func(): Game.build = b; args.mode = "ville"; Game.go("drive", args), hot, 62)
		UI.two_lines(k, nom, "%s, %s, %d ch, %d kg" % [b.car().name, b.spec().full_name(), b.spec().hp, b.mass()], tag, hot)
		v.add_child(k)
	line.call(Game.build, "La voiture du pont", "sur le pont", {}, true)
	for o in Game.data.garage: line.call(Build.from_dict(o.build), o.nom, Foyer.name_of(o.lieu) if o.lieu != "" else "à l'atelier", {"gar": o.uid}.merged({"chez": o.lieu} if o.lieu != "" else {}), false)
	for o in Game.data.cars: line.call(Build.from_dict(o.build), "Voiture du parc", "état %d %%" % (o.body * 100.0), {"own": o.uid}, false)
	if Game.data.garage.is_empty(): v.add_child(UI.label("Pour retrouver ici une voiture modifiée : « Garage et swap », onglet Voiture, lui donner un nom et l'enregistrer.", 19, UI.DIM, true))
	var sc := UI.scroll(v)
	sc.custom_minimum_size.y = 460
	box[0] = UI.dialog(on, "Rouler dans Reims", sc, [["Revenir", done]], 820)
	return box[0]

## Menu du téléphone : la campagne d'abord, puis les métiers sur deux colonnes.
func _phone_list(v: VBoxContainer) -> void:
	v.offset_right = UI.MARGIN + 560
	var main := UI.button("", func(): Game.challenge = {}; Game.go("campaign"), true, 88)
	_fill(main, "Campagne", "Des clients, des pannes, un garage à faire vivre", true)
	v.add_child(main)
	_grid(v, [["Démarrage", "Tourner la clé, écouter", "bench", {"mode": "start"}],
		["Bac à sable", "Pannes, réglages, casse", "bench", {"mode": "sandbox"}],
		["Garage et swap", "Greffer un moteur", "garage", {}],
		["Poste de réglage", "Tout régler, moteur tournant", "tune", {}],
		["Bureau d'études", "Dessiner son moteur", "design", {}],
		["Marché", "Acheter, réparer, revendre", "market", {}],
		["Rouler dans Reims", "La vraie ville, rue par rue", "drive", {"mode": "ville"}],
		["Réglages", "Son, conduite, affichage", "settings", {}]])

func _grid(v: VBoxContainer, list: Array) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 9)
	g.add_theme_constant_override("v_separation", 9)
	v.add_child(g)
	for b in list:
		var bt := UI.button("", _open.bind(b), false, 74)
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fill(bt, b[0], b[1], false)
		g.add_child(bt)

func _open(b: Array) -> void:
	Game.challenge = {}
	if b[3] is Callable: (b[3] as Callable).call()
	else: Game.go(b[2], b[3])

func _fill(bt: Button, a: String, b: String, hot: bool) -> void:
	var vb := UI.vbox(-2)
	vb.mouse_filter = MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	vb.offset_left = 16
	var t := UI.title(a, 34 if hot else 26)
	if hot: t.add_theme_color_override("font_color", Color(0.09, 0.07, 0.04))
	vb.add_child(t)
	vb.add_child(UI.label(b, 19, Color(0.25, 0.18, 0.06) if hot else UI.DIM))
	bt.add_child(vb)

func _process(dt: float) -> void:
	th = fmod(th + dt * 90.0, 720.0)
	ev.animate(th, null, dt)

func _unhandled_input(e: InputEvent) -> void: cam.handle(e)
func back() -> void: get_tree().quit()
