extends Control
## Garage de swap : voiture, moteur, préparation, puis banc, 400 m ou circuit.
var world: Node3D
var cam: Orbit
var car: CarView
var ev: EngineView
var body: Control
var foot: Control
var tab := "Moteur"
var info: Label
var shell_on := false
var th := 0.0
var own_uid := ""            ## voiture du parc en préparation

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_meta("toast_x", 0.33)
	own_uid = (get_meta("args", {}) as Dictionary).get("own", "")
	if Game.car_of(own_uid).is_empty(): own_uid = ""
	tab = (get_meta("args", {}) as Dictionary).get("tab", tab)
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world, "voiture")
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.yaw = -0.95; cam.pitch = 0.42; cam.dist = 5.2; cam.dmax = 8.0; cam.dmin = 1.4
	cam.shift_x = 0.13
	cam.target = Vector3(0, 0.55, 0)
	var top := UI.hbox(8)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(UI.place(top, [0, 0, 1, 0], [UI.MARGIN, 12, -UI.MARGIN - 430, 60]))
	top.add_child(UI.button("Retour", back, false, 46))
	top.add_child(UI.toggle("Fermer la carrosserie", false, func(on): shell_on = on; _rebuild(false), 46))
	info = UI.label("", 21, UI.TXT)
	add_child(UI.place(info, [0, 1, 0, 1], [UI.MARGIN, -108, UI.MARGIN + 760, -80]))
	var acts := UI.hbox(10)
	add_child(UI.place(acts, [0, 1, 0, 1], [UI.MARGIN, -72, UI.MARGIN + 560, -14]))
	for a in [["Banc de puissance", _dyno], ["400 mètres", func(): _go("drag")], ["Circuit", func(): _go("track")]]:
		var b := UI.button(a[0], a[1], true, 58)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		acts.add_child(b)
	UI.solid(top)
	UI.solid(acts)
	var p := PanelContainer.new()
	add_child(UI.place(p, [1, 0, 1, 1], [-UI.MARGIN - 410, 12, -UI.MARGIN, -14]))
	var v := UI.vbox(10)
	p.add_child(v)
	if not Game.challenge.is_empty():
		var z := Game.challenge
		v.add_child(UI.label("Défi : %s\n%s" % [z.title, _campaign_text(z)], 19, UI.ACC, true))
	var h := UI.hbox(4)
	var grp := ButtonGroup.new()
	for t in ["Voiture", "Moteur", "Châssis", "Réglages"]:
		var b := UI.toggle(t, t == tab, func(on): if on: tab = t; _refresh(), 42)
		b.button_group = grp
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UI.box({"normal": Color(0.15, 0.165, 0.19), "hover": Color(0.19, 0.21, 0.24), "pressed": UI.ACC}[st], 6, Color.TRANSPARENT, 5))
		h.add_child(b)
	v.add_child(h)
	body = UI.vbox(8)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(body)
	foot = UI.vbox(3)
	v.add_child(foot)
	_rebuild(false)
	_refresh()

static func _campaign_text(z: Dictionary) -> String: return load("res://ui/campaign.gd").challenge_text(z)

func _rebuild(drop: bool) -> void:
	var b := Game.build
	if car: car.queue_free()
	car = CarView.new()
	world.add_child(car)
	car.setup(b, not shell_on)
	ev = car.mount(b.spec())
	if shell_on: ev.visible = false
	elif drop:
		ev.position.y += 1.3
		var tw := ev.create_tween()
		tw.tween_property(ev, "position:y", car.engine_at.y, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _changed(rebuild := false, drop := false) -> void:
	if rebuild: _rebuild(drop)
	_foot()

func _refresh() -> void:
	UI.clear(body)
	var b := Game.build
	var v := UI.vbox(6)
	match tab:
		"Voiture":
			v.add_child(UI.label("Peinture", 19, UI.DIM))
			var g := GridContainer.new()
			g.columns = 8
			for col in ["", "8c0d0d", "b34a05", "b87d08", "0f4a26", "0d2a6b", "5a1470", "c9c9c4", "0a0b0d"]:
				if col == "0a0b0d": g.columns = 9
				var sw := UI.button("", func(): b.paint = col; _changed(true), false, 38)
				var cc: Color = Color.html(col) if col != "" else b.car().color as Color
				sw.size_flags_horizontal = SIZE_EXPAND_FILL
				for st in ["normal", "hover", "pressed"]: sw.add_theme_stylebox_override(st, UI.box(cc.lightened(0.12), 6, Color(1, 1, 1, 0.35)))
				g.add_child(sw)
			v.add_child(g)
			for id in CarDB.C:
				var c: Dictionary = CarDB.C[id]
				var on: bool = id == b.car_id
				var bt := UI.button("%s\n%s, %d kg, %s" % [c.name, {"FWD": "traction", "RWD": "propulsion", "AWD": "intégrale"}[c.drive], c.mass, UI.money(c.price)], func():
					b.car_id = id
					_changed(true); _refresh(), on, 62)
				bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bt.disabled = (not Game.challenge.is_empty() or own_uid != "") and not on
				v.add_child(bt)
		"Moteur":
			var s := b.spec()
			v.add_child(UI.title(s.full_name(), 25))
			v.add_child(UI.label("%s, %d ch, %d Nm, %d kg" % [s.layout_name(), s.hp, s.nm, s.mass], 19, UI.DIM, true))
			v.add_child(UI.button("Choisir un autre moteur", func(): EnginePicker.open(self, func(id):
				b.engine_id = id
				_changed(true, true); _refresh()), true))
			if b.is_swap(): v.add_child(UI.button("Remettre celui d'origine", func():
				b.engine_id = b.car().engine
				_changed(true, true); _refresh()))
			var f := b.fit()
			var d: Vector3 = f.dims
			var bay: Vector3 = f.bay
			for r in [["Longueur", d.x, bay.x], ["Largeur", d.y, bay.y], ["Hauteur", d.z, bay.z]]:
				v.add_child(UI.row("%s moteur / place" % r[0], "%d / %d mm" % [r[1], r[2]], UI.TXT if r[1] <= r[2] else UI.WARN))
			v.add_child(UI.label(f.text if b.is_swap() else "Montage d'origine.", 19, [UI.OK, UI.WARN, UI.WARN, UI.BAD][f.level], true))
		"Châssis":
			for g in [["Boîte de vitesses", "gearbox", Build.GEARBOXES, 2], ["Pneus", "tyres", Build.TYRES, 2], ["Refroidissement", "cooler", Build.COOLERS, 2], ["Transmission", "drive", Build.DRIVES, 1], ["Allègement", "diet", Build.DIETS, 2]]:
				v.add_child(UI.label(g[0], 19, UI.DIM))
				var o := OptionButton.new()
				o.custom_minimum_size.y = 48
				o.fit_to_longest_item = false
				o.get_popup().add_theme_font_size_override("font_size", 25)
				o.get_popup().add_theme_constant_override("v_separation", 18)
				var keys: Array = g[2].keys()
				for k in keys:
					var pr: int = g[2][k][g[3]]
					o.add_item(g[2][k][0] + ("" if pr == 0 else "  " + UI.money(pr)))
				o.select(keys.find(b.get(g[1])))
				o.item_selected.connect(func(i):
					b.set(g[1], keys[i])
					_changed(g[1] == "tyres" or g[1] == "diet"))
				v.add_child(o)
			v.add_child(UI.slider("Rapport de pont", 0.7, 1.4, 0.05, b.final_k, func(x): return "×%.2f %s" % [x, "(long)" if x < 0.96 else ("(court)" if x > 1.04 else "")], func(x): b.final_k = x; _foot()))
			v.add_child(UI.slider("Appui aérodynamique", 0, 1, 0.1, b.wing, func(x): return "%d %%" % (x * 100), func(x):
				var was := b.wing > 0.0
				b.wing = x
				_changed(was != (x > 0.0))))
		"Réglages":
			v.add_child(UI.button("Poste de réglage complet", func(): Game.go("tune", {"back": "garage", "own": own_uid}), true, 48))
			TunePanel.compact(v, b.spec(), b.tune, func(): _foot())
	body.add_child(UI.scroll(v))
	_foot()

func _foot() -> void:
	UI.clear(foot)
	var b := Game.build
	foot.add_child(HSeparator.new())
	foot.add_child(UI.row("Masse, répartition avant", "%d kg, %d %%" % [b.mass(), b.front_share() * 100]))
	foot.add_child(UI.row("Poids / puissance", "%s kg/ch" % UI.num(b.mass() / b.spec().hp)))
	var c := b.cost()
	var over: bool = not Game.challenge.is_empty() and c > Game.challenge.budget
	foot.add_child(UI.row("Coût du projet", UI.money(c) + ("" if Game.challenge.is_empty() else " / " + UI.money(Game.challenge.budget)), UI.BAD if over else UI.TXT))
	var w := b.warnings()
	for i in mini(w.size(), 3): foot.add_child(UI.label(w[i], 17, UI.WARN, true))
	info.text = "%s, %s" % [b.car().name, b.spec().full_name()]

func _budget_ok() -> bool:
	if Game.challenge.is_empty() or Game.build.cost() <= Game.challenge.budget: return true
	UI.toast(self, "Budget du défi dépassé de %s." % UI.money(Game.build.cost() - int(Game.challenge.budget)), UI.BAD)
	return false

func _go(mode: String) -> void:
	if not _budget_ok(): return
	Game.save()
	Game.go("drive", {"mode": mode})

func _dyno() -> void:
	if not _budget_ok(): return
	UI.toast(self, "Passage au banc", UI.TXT, 0.4)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree(): return
	var b := Game.build
	var e := b.make_engine()
	e.tune.cooling = 1.0
	e.warm_up()
	var broke: Array = []
	e.broke.connect(func(_i, t): broke.append(t))
	var pts := e.dyno_run()
	var g := CurveGraph.new()
	g.custom_minimum_size.y = 380
	var peak := peaks(pts)
	g.series = []
	if b.is_swap():
		var o := EngineSim.new(b.stock())
		o.warm_up()
		g.series.append({"pts": o.dyno_run(), "color_p": CurveGraph.C_P.darkened(0.4), "color_t": CurveGraph.C_T.darkened(0.4), "name": "origine"})
	g.series.append({"pts": pts, "color_p": CurveGraph.C_P, "color_t": CurveGraph.C_T, "name": ""})
	var v := UI.vbox(8)
	v.add_child(UI.label("%d ch à %d tr/min, %d Nm à %d tr/min" % [peak[0].z, peak[0].x, peak[1].y, peak[1].x], 24))
	v.add_child(g)
	for t in broke: v.add_child(UI.label(t, 21, UI.BAD, true))
	if not Game.challenge.is_empty() and Game.challenge.kind == "hp":
		var ok: bool = peak[0].z >= Game.challenge.value and broke.is_empty()
		if ok: Game.win_challenge()
		v.add_child(UI.label("Défi réussi !" if ok else "Défi manqué : il faut %d ch sans rien casser." % Game.challenge.value, 24, UI.OK if ok else UI.WARN))
	UI.dialog(self, "Banc de puissance", v, [["Fermer", Callable(), true]], 860)

static func peaks(pts: Array) -> Array:
	var p := Vector3.ZERO
	var t := Vector3.ZERO
	for x in pts:
		if x.z > p.z: p = x
		if x.y > t.y: t = x
	return [p, t]

func _process(dt: float) -> void:
	th = fmod(th + dt * 60.0, 720.0)
	if ev: ev.animate(th, null, dt)

func _unhandled_input(e: InputEvent) -> void: cam.handle(e)

func back() -> void:
	Game.save()
	if own_uid != "": _leave_own(); return
	Game.go(Game.home() if Game.challenge.is_empty() else "campaign")

## Travaux sur une voiture du parc : la différence de prix est facturée.
func _leave_own() -> void:
	var o: Dictionary = Game.car_of(own_uid)
	var was := Build.from_dict(o.build)
	var due := maxi(Game.build.cost(false) - was.cost(false), 0)
	if was.paint != Game.build.paint: due += 600
	if JSON.stringify(was.to_dict()) == JSON.stringify(Game.build.to_dict()): Game.go("market", {"tab": "Mon parc"}); return
	var swapped := was.engine_id != Game.build.engine_id
	UI.dialog(self, "Valider les travaux ?", UI.label("Facture : %s. En caisse : %s.%s" % [UI.money(due), UI.money(Game.data.money), " Le moteur posé est révisé : les anciens défauts partent avec l'ancien moteur." if swapped else ""], 21, UI.TXT, true),
		[["Continuer", Callable()], ["Tout annuler", func(): Game.go("market", {"tab": "Mon parc"})], ["Payer", func():
			if Game.data.money < due: UI.toast(self, "Caisse insuffisante.", UI.BAD); return
			Game.data.money -= due
			o.spent += due
			o.build = Game.build.to_dict()
			if swapped: o.faults = []; o.known = []
			Game.save()
			Game.go("market", {"tab": "Mon parc"}), true]])
