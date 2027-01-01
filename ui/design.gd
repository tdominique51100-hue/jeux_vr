extends Control
## Bureau d'études : on dessine un moteur, il prend forme sous les yeux, puis on le passe au banc.
var d := {}
var id := ""                 ## identifiant de la création ouverte, vide si jamais enregistrée
var world: Node3D
var cam: Orbit
var ev: EngineView
var stand: Node3D
var audio: EngineAudio
var sim: EngineSim
var left: VBoxContainer
var right: VBoxContainer
var graph: CurveGraph
var theta := 0.0
var brief := {}
var _dirty := 0.0
var _shape := ""
var _live := false
var _gas := false
var pad_gas: TouchPad        ## commandes au doigt, sur téléphone seulement
var btn_run: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	d = Designer.defaults()
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world)
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.pitch = 0.3
	audio = EngineAudio.new()
	add_child(audio)
	var h := Pc.header(self, "Bureau d'études moteur", back)
	h.add_child(UI.button("Mes moteurs", _library, false, 44))
	h.add_child(UI.button("Commandes", _briefs, false, 44))
	left = Pc.column(self, false, 420, 6)
	right = Pc.column(self, true, 420, 6)
	Pc.hint(self, "Clic glissé : tourner    Molette : zoomer    Espace : démarrer le prototype    Flèche haut : gaz")
	if not Gfx.on: _pads()
	graph = CurveGraph.new()
	graph.custom_minimum_size.y = 230
	_fill()
	_rebuild()

func _pads() -> void:
	btn_run = UI.button("Démarrer", _start, true, 64)
	add_child(UI.place(btn_run, [0.5, 1, 0.5, 1], [-140, -78, 30, -14]))
	pad_gas = TouchPad.new("slide", "Gaz", KEY_UP)
	add_child(UI.place(pad_gas, [0.5, 1, 0.5, 1], [44, -214, 134, -14]))

func _put(k: String, v, refill := false) -> void:
	d[k] = v
	d = Designer.clean(d)
	_dirty = 0.25
	if refill: _fill()
	else: _results()

func _fill() -> void:
	UI.clear(left)
	var v := UI.vbox(7)
	v.add_child(Pc.head("Identité"))
	var e := LineEdit.new()
	e.text = d.name
	e.max_length = 24
	e.text_changed.connect(func(t): d.name = t if t.strip_edges() != "" else "Mon moteur")
	v.add_child(e)
	v.add_child(Pc.head("Architecture"))
	v.add_child(Pc.pick("Disposition", Designer.LAYOUTS.keys(), d.layout, func(x): _put("layout", x)))
	v.add_child(Pc.pick("Carburant", ["Essence", "Diesel"], "Diesel" if d.diesel else "Essence", func(x):
		d.diesel = x == "Diesel"
		d.cr = 17.0 if d.diesel else 10.5
		d.redline = 4800.0 if d.diesel else 7000.0
		d.air = "Turbo" if d.diesel else d.air
		_put("feed", "", true)))
	v.add_child(Pc.pick("Bloc", Designer.BLOCKS.keys(), d.block, func(x): _put("block", x)))
	v.add_child(Pc.pick("Bielles, pistons", Designer.GUTS.keys(), d.guts, func(x): _put("guts", x)))
	v.add_child(UI.slider("Alésage", 60, 115, 0.5, d.bore, func(x): return UI.num(x) + " mm", func(x): _put("bore", x)))
	v.add_child(UI.slider("Course", 50, 120, 0.5, d.stroke, func(x): return UI.num(x) + " mm", func(x): _put("stroke", x)))
	v.add_child(UI.slider("Rapport volumétrique", 14.5 if d.diesel else 7.0, 23.0 if d.diesel else 14.0, 0.1, d.cr, func(x): return UI.num(x) + ":1", func(x): _put("cr", x)))
	v.add_child(Pc.head("Distribution"))
	v.add_child(Pc.pick("Culasse", Designer.TRAINS.keys(), d.train, func(x): _put("train", x)))
	if not d.diesel: v.add_child(UI.slider("Profil de cames", 0, 1, 0.05, d.cams, func(x): return ["couple", "route", "sport", "course", "course extrême"][int(x * 4)], func(x): _put("cams", x)))
	v.add_child(UI.slider("Régime maxi", 3500 if d.diesel else 4500, 5500 if d.diesel else 10500, 50, d.redline, func(x): return "%d tr/min" % x, func(x): _put("redline", x)))
	v.add_child(Pc.head("Air et carburant"))
	v.add_child(Pc.pick("Alimentation", (Designer.FEEDS_D if d.diesel else Designer.FEEDS).keys(), d.feed, func(x): _put("feed", x)))
	v.add_child(Pc.pick("Admission", Designer.BOOSTS.keys(), d.air, func(x): _put("air", x, true)))
	if d.air != "Atmosphérique": v.add_child(UI.slider("Suralimentation", 0.2, 2.5, 0.05, d.boost, func(x): return UI.num(x, 2) + " bar", func(x): _put("boost", x)))
	left.add_child(UI.scroll(v))
	_results()

func _results() -> void:
	if graph.get_parent(): graph.get_parent().remove_child(graph)
	UI.clear(right)
	var r := Designer.compute(d)
	var v := UI.vbox(5)
	var big := UI.hbox(10)
	for x in [["%d" % r.hp, "ch à %d" % r.hp_rpm], ["%d" % r.nm, "Nm à %d" % r.nm_rpm]]:
		var b := UI.vbox(-6)
		b.add_child(UI.title(x[0], 46)); b.add_child(UI.label(x[1], 18, UI.DIM))
		big.add_child(b)
	v.add_child(big)
	v.add_child(graph)
	v.add_child(UI.row("Cylindrée", "%d cm³" % (r.L * 1000.0)))
	v.add_child(UI.row("Puissance au litre", "%d ch/l" % r.spl))
	v.add_child(UI.row("Pression moyenne effective", UI.num(r.bmep) + " bar"))
	v.add_child(UI.row("Vitesse de piston maxi", UI.num(r.piston) + " m/s", UI.TXT if r.piston < 25.0 else UI.WARN))
	v.add_child(UI.row("Consommation spécifique", "%d g/kWh" % r.bsfc))
	v.add_child(UI.row("Masse", "%d kg" % r.mass))
	v.add_child(UI.row("Coût de fabrication", UI.money(r.cost)))
	v.add_child(Pc.bar("Fiabilité", r.life, "%d %%" % (r.life * 100)))
	v.add_child(Pc.bar("Agrément", r.smooth, "%d %%" % (r.smooth * 100)))
	for n in r.notes: v.add_child(UI.label(n, 18, UI.WARN, true))
	if r.notes.is_empty(): v.add_child(UI.label("Rien à signaler : ce moteur peut entrer en production.", 18, UI.OK, true))
	if not brief.is_empty():
		v.add_child(Pc.head("Commande : " + brief.what))
		var all := true
		for c in Designer.check(brief, r):
			v.add_child(UI.label(("✓  " if c[1] else "✗  ") + c[0], 18, UI.OK if c[1] else UI.BAD))
			all = all and c[1]
		if all: v.add_child(UI.button("Livrer l'étude (%s)" % UI.money(brief.pay), _deliver, true))
	right.add_child(UI.scroll(v))
	var h := UI.hbox(8)
	for b in [["Enregistrer", _save, false], ["Monter dans une voiture", _mount, true]]:
		var bt := UI.button(b[0], b[1], b[2], 46)
		bt.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(bt)
	right.add_child(h)

## Reconstruit le modèle et relance le banc après la dernière retouche.
func _rebuild() -> void:
	var s := Designer.spec(d, "perso_essai")
	EngineSim.forget(s.id)
	_live = false
	audio.silence()
	var shape := str([s.layout, s.cyl, s.angle, s.bore, s.stroke, s.valvetrain, s.valves, s.fuel, s.feed, s.induction, d.block])
	if shape != _shape:
		_shape = shape
		if ev: ev.queue_free()
		if stand: stand.queue_free()
		ev = EngineView.new()
		world.add_child(ev)
		ev.setup(s)
		ev.position.y = 0.86
		stand = Kit.stand(world, ev, 0.86)
		cam.target = Vector3(0, 0.98, 0)
		cam.dist = maxf(cam.dist, 1.9 + ev.length * 0.8) if ev.length > 0.7 else 1.9 + ev.length * 0.8
	sim = EngineSim.new(s)
	sim.heat_speed = 8.0; sim.airflow = 5.0
	sim.broke.connect(func(_i, t): UI.toast(self, t, UI.BAD, 6.0))
	var c := EngineSim.new(s)
	c.warm_up()
	graph.series = [{"pts": c.dyno_run(16), "color_p": CurveGraph.C_P, "color_t": CurveGraph.C_T, "name": ""}]
	graph.queue_redraw()

func _start() -> void:
	if sim == null: return
	if _live and sim.running:
		sim.ignition = false; _live = false
		return
	audio.setup(sim.spec)
	sim.ignition = true
	_live = true

func _process(dt: float) -> void:
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0: _rebuild()
	sim.starter = _live and not sim.running
	sim.pedal = pad_gas.value if pad_gas else move_toward(sim.pedal, 0.62 if _gas else 0.0, dt * 2.0)
	if btn_run: btn_run.text = "Arrêter" if _live else "Démarrer"
	sim.advance(dt)
	var n := sim.rpm
	theta = fmod(theta + (50.0 if n < 5.0 else (n if n < 300.0 else 300.0 + (n - 300.0) * 0.07) * 6.0) * dt, 720.0)
	ev.animate(theta, sim, dt)
	audio.update(sim, dt)

func _save() -> void:
	if id == "":
		var n := 1
		while Game.data.engines.has("perso_%d" % n): n += 1
		id = "perso_%d" % n
	Game.data.engines[id] = d.duplicate()
	EngineDB.register(Designer.spec(d, id))
	Game.save()
	UI.toast(self, "« %s » est enregistré. Tu le retrouveras dans tous les choix de moteur." % d.name, UI.OK)

func _mount() -> void:
	_save()
	Game.build = Build.new()
	Game.build.engine_id = id
	Game.go("garage")

func _library() -> void:
	var v := UI.vbox(6)
	var veil: Array = [null]
	v.add_child(UI.button("Nouveau moteur", func(): veil[0].queue_free(); id = ""; d = Designer.defaults(); _fill(); _dirty = 0.01, true))
	for k in Game.data.engines:
		var o: Dictionary = Designer.clean(Game.data.engines[k])
		var r := Designer.compute(o)
		var h := UI.hbox(8)
		var b := UI.button("%s   %s, %d cm³, %d ch, %d Nm" % [o.name, o.layout, r.L * 1000.0, r.hp, r.nm], func(): veil[0].queue_free(); id = k; d = o; _fill(); _dirty = 0.01, false, 48)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		h.add_child(b)
		var used: bool = Game.data.cars.any(func(c): return c.build.get("engine_id", "") == k)
		var x := UI.button("Supprimer", func():
			Game.data.engines.erase(k)
			EngineDB.unregister(k)
			if id == k: id = ""
			if Game.build.engine_id == k: Game.build.engine_id = Game.build.car().engine
			Game.save()
			veil[0].queue_free(); _library(), false, 48)
		x.disabled = used
		h.add_child(x)
		v.add_child(h)
	if Game.data.engines.is_empty(): v.add_child(UI.label("Aucune création enregistrée pour l'instant.", 20, UI.DIM))
	var sc := UI.scroll(v)
	sc.custom_minimum_size.y = 420
	veil[0] = UI.dialog(self, "Mes moteurs", sc, [["Fermer", Callable()]], 860)

func _briefs() -> void:
	var v := UI.vbox(8)
	var veil: Array = [null]
	for b in Designer.BRIEFS:
		var done: bool = Game.data.briefs.has(b.id)
		var bt := UI.button("%s : %s\nPrime %s%s" % [b.who, b.what, UI.money(b.pay), "   livrée" if done else ""], func():
			brief = b
			veil[0].queue_free()
			_results(), b == brief, 66)
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bt.disabled = done
		v.add_child(bt)
	veil[0] = UI.dialog(self, "Commandes de constructeurs", v, [["Travailler sans commande", func(): brief = {}; _results()], ["Fermer", Callable()]], 760)

func _deliver() -> void:
	if Game.data.briefs.has(brief.id): return
	Game.data.briefs[brief.id] = 1
	Game.data.money += brief.pay
	Game.data.rep += 3
	_save()
	Pc.refresh(self)
	UI.toast(self, "Étude acceptée : %s versés." % UI.money(brief.pay), UI.OK, 5.0)
	brief = {}
	_results()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and not e.echo:
		if e.keycode == KEY_SPACE and e.pressed: _start()
		if e.keycode == KEY_UP: _gas = e.pressed
	cam.handle(e)

func back() -> void: Game.go(Game.home())
