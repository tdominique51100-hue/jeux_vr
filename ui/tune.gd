extends Control
## Poste de réglage : le moteur tourne pendant qu'on le règle, courbe et tenue mécanique recalculées à chaque retouche.
const MAP_TAB := "Cartographies"
const LOOK := {"Allumage": ["bobines", "allumeur", "bougies"], "Carburant": ["injecteurs", "carburateur"], "Injection diesel": ["injecteurs", "pompe_hp"], "Carburateur": ["carburateur"],
	"Air": ["admission"], "Distribution": ["couvre_culasse"], "Bas moteur": ["carter_huile"], "Suralimentation": ["turbo"], "Échappement": ["echappement", "catalyseur"], "Huile et eau": ["pompe_eau"]}
var args := {}
var spec: EngineSpec
var t: Dictionary             ## réglage en cours, partagé avec la simulation
var sim: EngineSim
var ev: EngineView
var stand: Node3D
var world: Node3D
var cam: Orbit
var audio: EngineAudio
var cats: VBoxContainer
var body: VBoxContainer
var right: VBoxContainer
var graph: CurveGraph
var live: GridContainer
var vals := {}
var grid: MapGrid
var which := "map_ign"
var hold: HSlider
var gas_s: HSlider
var btn_run: Button
var group := "Allumage"
var theta := 0.0
var _gas := false
var _hold_on := false
var _dirty := 0.01
var _task := -1
var _res := {}
var _base := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	args = get_meta("args", {})
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world)
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.pitch = 0.3
	cam.shift_x = -0.02
	audio = EngineAudio.new()
	add_child(audio)
	var h := Pc.header(self, "Poste de réglage", back, false)
	if args.get("back", "") == "": h.add_child(UI.button("Changer de moteur", func(): EnginePicker.open(self, func(id): t = Tuning.defaults(); _load(id)), false, 44))
	h.add_child(UI.button("Mes réglages", _library, false, 44))
	cats = UI.vbox(5)
	var cs := UI.scroll(cats)
	add_child(UI.place(cs, [0, 0, 0, 1], [16, 78, 186, -14]))
	body = Pc.panel(self, [0, 0, 0, 1], [194, 78, 624, -14], 8)
	right = Pc.panel(self, [1, 0, 1, 1], [-436, 78, -16, -14], 6)
	graph = CurveGraph.new()
	graph.custom_minimum_size.y = 210
	_controls()
	var id := "b_s54"
	t = Tuning.defaults()
	if args.get("back", "") == "garage": id = Game.build.engine_id; t = Game.build.tune
	elif args.get("tune") is Dictionary: t = args.tune
	_load(args.get("engine", id))

func _load(id: String) -> void:
	_wait()
	spec = EngineDB.get_spec(id)
	if ev: ev.queue_free()
	if stand: stand.queue_free()
	ev = EngineView.new()
	world.add_child(ev)
	ev.setup(spec)
	ev.position.y = 0.86
	stand = Kit.stand(world, ev, 0.86)
	cam.target = Vector3(0, 0.92, 0)
	cam.dist = 2.1 + ev.length * 0.9
	_new_sim()
	audio.silence()
	audio.setup(spec)
	hold.min_value = roundf(spec.idle / 50.0) * 50.0
	hold.max_value = spec.redline + 1000.0
	hold.value = spec.nm_rpm
	if args.get("back", "") == "bench": for f in args.get("faults", []): sim.add_fault(f.id, f.cyl, f.sev)
	_base = {}
	if not group in _groups(): group = _groups()[0]
	_cats(); _body(); _results()
	_dirty = 0.01

func _new_sim() -> void:
	var was: Array = sim.faults.duplicate(true) if sim else []
	sim = EngineSim.new(spec)
	sim.tune = t
	sim.heat_speed = 4.0; sim.airflow = 14.0
	if not was.is_empty() and args.get("back", "") == "bench": pass
	sim.warm_up()
	sim.broke.connect(func(_i, x): UI.toast(self, x, UI.BAD, 7.0); _results())

func _groups() -> Array:
	var g := Tuning.groups(spec)
	if Tuning.has_maps(spec): g.append(MAP_TAB)
	return g

func _cats() -> void:
	UI.clear(cats)
	for g in _groups():
		var n := 0
		if g == MAP_TAB: for k in Tuning.MAPS: n += int(Tuning.map_used(t, k))
		else: for k in Tuning.list(spec, g): n += int(Tuning.changed(t, k))
		var b := UI.button(g + ("  %d" % n if n else ""), func(): group = g; _cats(); _body(), g == group, 46)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 18)
		cats.add_child(b)

func _touch() -> void:
	_dirty = 0.22
	_mark()

## Met à jour les compteurs de la colonne sans reconstruire les curseurs.
func _mark() -> void:
	var i := 0
	for g in _groups():
		var n := 0
		if g == MAP_TAB: for k in Tuning.MAPS: n += int(Tuning.map_used(t, k))
		else: for k in Tuning.list(spec, g): n += int(Tuning.changed(t, k))
		(cats.get_child(i) as Button).text = g + ("  %d" % n if n else "")
		i += 1

func _body() -> void:
	UI.clear(body)
	grid = null

	ev.highlight = ""
	for p in LOOK.get(group, []):
		if ev.parts.has(p): ev.highlight = p; break
	body.add_child(UI.title(group, 26))
	if group == MAP_TAB: _maps(); return
	var v := UI.vbox(12)
	TunePanel.rows_for(v, spec, t, group, _touch)
	body.add_child(UI.scroll(v))

func _maps() -> void:
	var d := spec.is_diesel()
	var names := {"map_ign": "Avance à l'injection" if d else "Avance à l'allumage", "map_fuel": "Quantité injectée" if d else "Richesse"}
	if spec.is_boosted(): names["map_boost"] = "Pression de turbo" if spec.has_turbo() else "Pression du compresseur"
	if not names.has(which): which = "map_ign"
	body.add_child(Pc.tabs(names.values(), names[which], func(n): which = names.find_key(n); _body.call_deferred()))
	body.add_child(UI.label({"map_ign": "Degrés ajoutés à l'avance d'origine. Orange : plus tôt. Bleu : plus tard.",
		"map_fuel": "Pour cent de carburant ajouté. Orange : plus riche. Bleu : plus pauvre.", "map_boost": "Bars ajoutés à la consigne, selon le régime."}[which], 18, UI.DIM, true))
	grid = MapGrid.new()
	grid.data = t[which]
	grid.red = spec.redline
	grid.custom_minimum_size.y = 90.0 if which == "map_boost" else 290.0
	if which == "map_fuel": grid.span = 30.0; grid.step = 1.0; grid.fmt = "%+.0f"
	if which == "map_boost": grid.span = 1.0; grid.step = 0.05; grid.fmt = "%+.2f"; grid.rows = 1
	grid.edited.connect(_touch)
	body.add_child(grid)
	var h := UI.hbox(6)
	for b in [["−", func(): grid.nudge(-1)], ["+", func(): grid.nudge(1)], ["Lisser", func(): grid.smooth()], ["Zéro", func(): grid.zero()]]:
		var x := UI.button(b[0], b[1], false, 46)
		x.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(x)
	body.add_child(h)
	if which == "map_ign":
		body.add_child(UI.button("Calage automatique", func():
			Tuning.auto(spec, t)
			grid.queue_redraw(); _touch()
			UI.toast(self, "Avance calée au meilleur couple, avec deux degrés de marge au cliquetis." if not d else "Avance d'injection calée au meilleur rendement.", UI.OK), true, 48))
	body.add_child(UI.label("Glisse pour choisir plusieurs cases, puis molette ou boutons + et −. Sans sélection, toute la table bouge. Colonnes : régime. Lignes : charge en %s. Le point vert montre où le moteur travaille." % "%", 17, UI.DIM, true))

func _controls() -> void:
	var p := Pc.panel(self, [0, 1, 1, 1], [638, -236, -450, -14], 6)
	live = GridContainer.new()
	live.columns = 4
	live.add_theme_constant_override("h_separation", 14)
	p.add_child(live)
	for k in ["Couple", "Puissance", "Lambda", "Marge cliquetis", "Échappement", "Pression", "Huile", "Eau"]:
		var v := UI.vbox(-4)
		v.add_child(UI.label(k, 15, UI.DIM))
		vals[k] = UI.title("", 22)
		v.add_child(vals[k])
		live.add_child(v)
	hold = HSlider.new(); gas_s = HSlider.new()
	gas_s.max_value = 1.0; gas_s.step = 0.01
	hold.step = 50.0
	var h1 := UI.hbox(8)
	var l1 := UI.label("Régime tenu", 18, UI.DIM)
	var tg := UI.toggle("Frein libre", false, Callable(), 36)
	tg.toggled.connect(func(on): _hold_on = on; tg.text = "%d tr/min" % hold.value if on else "Frein libre")
	hold.value_changed.connect(func(x): if _hold_on: tg.text = "%d tr/min" % x)
	var h2 := UI.hbox(8)
	var l2 := UI.label("Accélérateur", 18, UI.DIM)
	btn_run = UI.button("Démarrer", _start, true, 36)
	for x in [l1, l2]: x.size_flags_horizontal = SIZE_FILL; x.custom_minimum_size.x = 96
	for x in [hold, gas_s]: x.size_flags_horizontal = SIZE_EXPAND_FILL; x.size_flags_vertical = SIZE_SHRINK_CENTER; x.custom_minimum_size.y = 30
	for x in [tg, btn_run]: x.custom_minimum_size.x = 118; x.size_flags_horizontal = SIZE_FILL; x.mouse_filter = MOUSE_FILTER_STOP
	h1.add_child(l1); h1.add_child(hold); h1.add_child(tg)
	h2.add_child(l2); h2.add_child(gas_s); h2.add_child(btn_run)
	p.add_child(h1); p.add_child(h2)

func _start() -> void:
	if sim.ignition:
		sim.ignition = false
		return
	if not sim.faults.is_empty() and args.get("back", "") != "bench": _new_sim()
	sim.ignition = true

# ------------------------------------------------------------------ calcul en tâche de fond

static func measure(s: EngineSpec, tune: Dictionary) -> Dictionary:
	var e := EngineSim.new(s)
	e.tune = tune
	e.warm_up()
	var o := {"pts": e.dyno_run(16)}
	o.worst = e.worst.duplicate(true); o.life = e.life; o.life_of = e.life_of
	o.gkwh = -1.0
	if not s.is_ev():
		# croisière : un quart du couple maxi, à mi-régime
		var c := EngineSim.new(s)
		c.tune = tune
		c.warm_up()
		c.ignition = true; c.wear_on = false; c.heat_speed = 0.0; c.fuel_rail = 1.0; c.volts = 13.8; c.glow = 1.0
		c.hold_rpm = clampf(s.redline * 0.36, 1400.0, 2800.0)
		c.pedal = 0.3
		var want := s.nm * 0.25
		for i in 420:
			c.running = true
			c.step(EngineSim.DT)
			c.pedal = clampf(c.pedal + (want - c.torque) / s.nm * 0.012, 0.02, 1.0)
		var kw := c.torque * c.hold_rpm * TAU / 60000.0
		if kw > 0.5: o.gkwh = c.fuel_gps * 3600.0 / kw
	return o

func _launch() -> void:
	var s := spec
	var c := Tuning.clean(t)
	c.cooling = t.get("cooling", 1.0)
	var first := _base.is_empty()
	_res = {}
	var box := _res
	_task = WorkerThreadPool.add_task(func():
		if first: box.base = measure(s, Tuning.defaults())
		box.now = measure(s, c))

func _wait() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func _exit_tree() -> void: _wait()

func _results() -> void:
	if graph.get_parent(): graph.get_parent().remove_child(graph)
	UI.clear(right)
	var v := UI.vbox(5)
	v.add_child(UI.label(spec.full_name(), 20, UI.DIM))
	if _res.has("now"):
		var now: Dictionary = _res.now
		var a: Array = load("res://ui/garage.gd").peaks(now.pts)
		var b: Array = load("res://ui/garage.gd").peaks(_base.pts)
		var big := UI.hbox(10)
		for x in [[a[0].z, b[0].z, "ch", a[0].x], [a[1].y, b[1].y, "Nm", a[1].x]]:
			var c := UI.vbox(-6)
			c.add_child(UI.title("%d %s" % [x[0], x[2]], 38))
			var df: float = x[0] - x[1]
			c.add_child(UI.label("à %d tr/min   %s" % [x[3], "d'origine" if absf(df) < 0.8 else "%+d" % roundi(df)], 17, UI.DIM if absf(df) < 0.8 else (UI.OK if df > 0 else UI.WARN)))
			big.add_child(c)
		v.add_child(big)
		graph.series = [{"pts": _base.pts, "color_p": CurveGraph.C_P.darkened(0.45), "color_t": CurveGraph.C_T.darkened(0.45), "name": "origine"},
			{"pts": now.pts, "color_p": CurveGraph.C_P, "color_t": CurveGraph.C_T, "name": ""}]
		graph.queue_redraw()
		v.add_child(graph)
		v.add_child(UI.label("Traits sombres : moteur d'origine.", 15, UI.DIM))
		if now.gkwh > 0.0 and _base.gkwh > 0.0:
			var dg: float = (now.gkwh / _base.gkwh - 1.0) * 100.0
			v.add_child(UI.row("Consommation en croisière", "%d g/kWh  (%s %%)" % [now.gkwh, ("%+.1f" % dg).replace(".", ",")], UI.TXT if absf(dg) < 0.5 else (UI.OK if dg < 0.0 else UI.WARN), 18))
		elif not spec.is_ev(): v.add_child(UI.row("Consommation en croisière", "trop peu de couple", UI.BAD, 18))
		if not spec.is_ev():
			v.add_child(UI.row("Échappement maxi", "%d °C" % now.worst.egt[0], UI.TXT if now.worst.egt[0] < 1050.0 else UI.WARN, 18))
			v.add_child(UI.row("Tenue à pleine charge", "sans limite" if now.life > 3600.0 else ("%d min" % (now.life / 60.0) if now.life > 90.0 else "%d s" % now.life), UI.OK if now.life > 600.0 else (UI.WARN if now.life > 60.0 else UI.BAD), 18))
		v.add_child(HSeparator.new())
		var ad := advice(spec, now)
		if ad.is_empty(): v.add_child(UI.label("Rien à signaler : ce réglage est sain.", 18, UI.OK, true))
		for x in ad: v.add_child(UI.label(x[0], 18, UI.BAD if x[1] else UI.WARN, true))
	else: v.add_child(UI.label("Passage au banc", 20, UI.DIM))
	v.add_child(UI.row("Pièces et main-d'œuvre", UI.money(_cost()), UI.TXT, 18))
	right.add_child(UI.scroll(v))
	right.add_child(Pc.pick("Préparation", ["Choisir"] + Tuning.PRESETS, "Choisir", func(n):
		if n == "Choisir": return
		TunePanel.apply(t, Tuning.preset(spec, n))
		_cats(); _body(); _touch()))
	var h := UI.hbox(8)
	for b in [["Tout remettre d'origine", _reset, false]] + ([["Monter dans une voiture", _mount, true]] if args.get("back", "") != "garage" else []):
		var bt := UI.button(b[0], b[1], b[2], 44)
		bt.size_flags_horizontal = SIZE_EXPAND_FILL
		bt.add_theme_font_size_override("font_size", 18)
		h.add_child(bt)
	right.add_child(h)

func _cost() -> int:
	var b := Build.new()
	b.engine_id = spec.id
	b.tune = t
	return b.tune_cost()

const PART := {"coussinets": "coussinets", "pistons": "pistons", "joint": "joint de culasse", "turbo": "turbo", "soupapes": "soupapes", "bobines": "bobines", "pompe": "pompe haute pression"}

## Conseils tirés du passage au banc : [texte, grave].
static func advice(s: EngineSpec, r: Dictionary) -> Array:
	var o := []
	if s.is_ev(): return o
	var w: Dictionary = r.worst
	if r.life < 600.0: o.append(["Casse prévue après %s à fond : %s." % ["%d s" % r.life if r.life < 90.0 else "%d min" % (r.life / 60.0), PART.get(r.life_of, r.life_of)], r.life < 90.0])
	if not s.is_diesel():
		if w.knock[0] > 0.6: o.append(["Cliquetis de %s° vers %d tr/min : retire de l'avance, enrichis, ou monte en octane." % [UI.num(w.knock[0]), w.knock[1]], w.knock[0] > 4.0])
		if w.lam[0] > 0.98: o.append(["Mélange pauvre (lambda %s) vers %d tr/min : agrandis les injecteurs et la pompe." % [UI.num(w.lam[0], 2), w.lam[1]], w.lam[0] > 1.08])
		if -w.lam_min[0] < 0.77: o.append(["Mélange trop riche (lambda %s) : puissance perdue et fumée noire." % UI.num(-w.lam_min[0], 2), false])
		if w.miss[0] > 0.12: o.append(["Ratés d'allumage vers %d tr/min : resserre les bougies ou charge plus longtemps les bobines." % w.miss[1], w.miss[0] > 0.4])
	else:
		if w.smoke[0] > 0.72: o.append(["Fumée noire vers %d tr/min : trop de gazole pour l'air disponible." % w.smoke[1], false])
		if w.miss[0] > 0.3: o.append(["Combustion incomplète vers %d tr/min : la compression ne suffit plus." % w.miss[1], true])
	if w.starved[0] > 0.03: o.append(["Carburant à bout de débit vers %d tr/min." % w.starved[1], false])
	return o

# ------------------------------------------------------------------ images

func _process(dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_wait()
		if _res.has("base"): _base = _res.base
		_results()
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0:
			if _task >= 0: _dirty = 0.05
			else: _launch()
	sim.starter = sim.ignition and not sim.running and not spec.is_ev() and (not spec.is_diesel() or sim.glow > 0.5 or sim.t_cool > 40.0)
	sim.pedal = move_toward(sim.pedal, 1.0 if _gas else gas_s.value, dt * 3.0)
	# le frein du banc rattrape le régime demandé
	if _hold_on and sim.running: sim.load_torque = clampf(sim.torque + (sim.rpm - hold.value) * 0.6, 0.0, spec.nm * 6.0) if sim.rpm > hold.value * 0.8 else 0.0
	else: sim.load_torque = 0.0
	sim.advance(dt)
	var n := sim.rpm
	theta = fmod(theta + (0.0 if n < 5.0 else (n if n < 300.0 else 300.0 + (n - 300.0) * 0.07) * 6.0) * dt, 720.0)
	ev.animate(theta, sim, dt)
	audio.update(sim, dt)
	btn_run.text = "Couper" if sim.ignition else "Démarrer"
	var on := sim.running
	vals["Couple"].text = "%d Nm" % sim.torque if on else "-"
	vals["Puissance"].text = "%d ch, %d tr/min" % [maxf(sim.torque * n * TAU / 60.0 / 735.5, 0.0), n] if on else "%d tr/min" % n
	vals["Lambda"].text = UI.num(sim.lam, 2) if on and not spec.is_ev() and sim.lam < 5.0 else "-"
	var km := sim.knock_margin - sim.knock_ret
	vals["Marge cliquetis"].text = "%s°" % UI.num(km) if on and not spec.is_diesel() and not spec.is_ev() else "-"
	vals["Marge cliquetis"].add_theme_color_override("font_color", UI.TXT if km > 1.0 or not on else (UI.WARN if km > -1.0 else UI.BAD))
	vals["Échappement"].text = "%d °C" % sim.egt if not spec.is_ev() else "-"
	vals["Pression"].text = "%s bar" % UI.num((sim.map_kpa - EngineSim.P0) * 0.01, 2) if not spec.is_ev() else "-"
	vals["Huile"].text = "%s bar, %d °C" % [UI.num(sim.oil_bar), sim.t_oil] if not spec.is_ev() else "-"
	vals["Eau"].text = "%d °C" % sim.t_cool
	if grid:
		grid.live = Vector2(n if on else -1.0, 100.0 * sim.pedal if spec.is_diesel() else 100.0 * sim.map_kpa / (EngineSim.P0 + sim._lut(sim.bst_t, n) * 100.0))
		grid.queue_redraw()

# ------------------------------------------------------------------ réglages enregistrés

func _reset() -> void:
	TunePanel.apply(t, Tuning.defaults())
	_cats(); _body(); _touch()

func _library() -> void:
	var v := UI.vbox(6)
	var veil: Array = [null]
	var mine: Dictionary = Game.data.tunes.get(spec.id, {}) if Game.data.tunes.get(spec.id) is Dictionary else {}
	var h := UI.hbox(8)
	var e := LineEdit.new()
	e.placeholder_text = "Nom du réglage"
	e.max_length = 24
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(e)
	h.add_child(UI.button("Enregistrer", func():
		var n := e.text.strip_edges()
		if n == "": n = "Réglage %d" % (mine.size() + 1)
		mine[n] = t.duplicate(true)
		Game.data.tunes[spec.id] = mine
		Game.save()
		veil[0].queue_free()
		UI.toast(self, "« %s » est enregistré pour ce moteur." % n, UI.OK), true, 48))
	v.add_child(h)
	for n in mine:
		var r := UI.hbox(8)
		var c := Tuning.clean(mine[n])
		var b := UI.button("%s   (%d réglages modifiés)" % [n, Tuning.count(spec, c)], func():
			TunePanel.apply(t, c)
			veil[0].queue_free()
			_cats(); _body(); _touch(), false, 46)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.add_child(b)
		r.add_child(UI.button("Supprimer", func(): mine.erase(n); Game.save(); veil[0].queue_free(); _library(), false, 46))
		v.add_child(r)
	if mine.is_empty(): v.add_child(UI.label("Aucun réglage enregistré pour ce moteur.", 19, UI.DIM))
	veil[0] = UI.dialog(self, "Mes réglages : " + spec.full_name(), v, [["Fermer", Callable()]], 720)

func _mount() -> void:
	var b := Build.new()
	b.engine_id = spec.id
	b.tune = Tuning.clean(t)
	Game.build = b
	Game.save()
	Game.go("garage", {"tab": "Réglages"})

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and not e.echo:
		if e.keycode == KEY_SPACE and e.pressed: _start()
		if e.keycode == KEY_UP: _gas = e.pressed
	cam.handle(e)

func back() -> void:
	match args.get("back", ""):
		"garage": Game.save(); Game.go("garage", {"tab": "Réglages", "own": args.get("own", "")})
		"bench": Game.go("bench", {"mode": "sandbox", "engine": spec.id, "tune": t, "faults": sim.faults, "tab": "Réglages"})
		_: Game.go(Game.home())
