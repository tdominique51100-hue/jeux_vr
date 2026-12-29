extends Control
## Atelier : démarrage libre, bac à sable, ou réparation d'un client.
var mode := "start"
var job := {}
var quote := {}
var sim: EngineSim
var ev: EngineView
var cam: Orbit
var audio: EngineAudio
var world: Node3D
var stand: Node3D
var smoke: CPUParticles3D
var smoke_mat: StandardMaterial3D
var vis_theta := 0.0
var g_rpm: Gauge
var g_small: Array = []
var pad_start: TouchPad
var pad_gas: TouchPad
var btn_key: Button
var status: Label
var panel_body: Control
var tab := ""
var sel := ""
var hours := 0.0
var spent := 0
var wrong := 0
var fails := 0
var fresh := {}              ## pièces neuves posées
var log_lines: Array = []    ## mesures déjà faites, par outil
var curve: Array = []
var busy := false
var view_btns: Array = []
# démontage vis par vis de l'édition PC
var real := false
var own := {}                ## voiture du joueur en cours de réparation, vide sinon
var wrench := -1             ## groupe de vis tenu par la clé
var tight := false           ## vrai : on serre ; faux : on dévisse
var nm := 0.0
var clicked := 0.0
var torques := {}            ## pièce -> couple obtenu par vis, en fraction du couple prescrit
var tool: Node3D
var handle: Node3D
var ring: Control
var snd: AudioStreamPlayer
var _tick := 0.0
var scope: ScopeView

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_meta("toast_x", 0.33)
	var a: Dictionary = get_meta("args", {})
	mode = a.get("mode", "start")
	job = a.get("job", {})
	real = Gfx.on and Game.data.real_bolts
	own = Game.car_of(a.get("own", ""))
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world)
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.tapped.connect(_on_tap)
	audio = EngineAudio.new()
	add_child(audio)
	_make_smoke()
	_layout()
	if Gfx.on: _make_tool()
	var id: String = job.get("engine", a.get("engine", "b_s54"))
	if mode == "job": quote = CampaignDB.quote(job)
	load_engine(id)
	if mode == "job":
		for f in job.faults: sim.add_fault(f.id, f.cyl, f.sev)
		show_tab("Client")
	elif not a.has("engine"): EnginePicker.open(self, load_engine)

func _make_smoke() -> void:
	smoke = CPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 1.6
	smoke.emitting = false
	smoke.direction = Vector3(1, 0.35, 0.2)
	smoke.spread = 14
	smoke.initial_velocity_min = 0.5; smoke.initial_velocity_max = 0.9
	smoke.gravity = Vector3(0, 0.35, 0)
	smoke.scale_amount_min = 0.7; smoke.scale_amount_max = 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 0.25)); c.add_point(Vector2(1, 1.0))
	smoke.scale_amount_curve = c
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	smoke_mat = StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55)); g.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = g
	smoke_mat.albedo_texture = gt
	q.material = smoke_mat
	smoke.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.8)); ramp.set_color(1, Color(1, 1, 1, 0))
	smoke.color_ramp = ramp
	world.add_child(smoke)

func load_engine(id: String) -> void:
	var s := EngineDB.get_spec(id)
	if ev: ev.queue_free()
	if stand: stand.queue_free()
	sim = EngineSim.new(s)
	sim.heat_speed = 8.0
	sim.airflow = 5.0
	sim.broke.connect(func(_i, t): UI.toast(self, t, UI.BAD, 6.0); _refresh())
	ev = EngineView.new()
	world.add_child(ev)
	ev.setup(s)
	ev.position.y = 0.86
	ev.floor_y = -0.86
	stand = Kit.stand(world, ev, 0.86)
	smoke.position = Vector3(ev.length * 0.5 + 0.35, 0.80, 0.25)
	if Game.pc() and not ev.line_starts.is_empty():
		# ligne d'échappement du modèle, posée sur deux tréteaux ; la fumée sort au bout
		ev.add_line()
		var a: Vector3 = ev.line_starts[0]
		var ly := 0.86 - ev._r * 1.3 - 0.15
		smoke.position = Vector3(a.x + (0.95 if ev.look.line == "moto" else (1.40 if ev.look.line == "lateral" else 2.10)), ly, 0.2)
		for x: float in ([0.55] if ev.look.line == "moto" else [0.55, 1.62]):
			Kit.add(stand, Kit.box(Vector3(0.05, 0.05, 0.86), 0.006), Kit.mat("rouge"), Vector3(a.x + x, ly - 0.115, 0))
			for e: float in [-1.0, 1.0]:
				for q: float in [-1.0, 1.0]: Kit.add(stand, Kit.box(Vector3(0.028, ly - 0.10, 0.028), 0.004), Kit.mat("rouge"), Vector3(a.x + x + q * 0.09, (ly - 0.13) * 0.5, e * 0.36), Vector3(0, 0, q * 0.17))
	cam.target = Vector3(-0.05, 0.98, 0)
	cam.dist = 1.75 + ev.length * 0.75
	cam.shift_x = 0.13
	audio.silence()
	audio.setup(s)
	torques.clear(); wrench = -1
	fresh.clear(); log_lines.clear(); curve = []; sel = ""
	g_rpm.hi = ceilf(s.redline * 1.12 / 1000.0) * 1000.0
	g_rpm.red = s.redline
	g_rpm.steps = int(g_rpm.hi / 1000.0)
	btn_key.set_pressed_no_signal(false)
	_key_text()
	for b in view_btns: b.set_pressed_no_signal(false)
	show_tab({"start": "Fiche", "sandbox": "Pannes", "job": "Client"}[mode])

func _layout() -> void:
	var top := UI.hbox(8)
	add_child(UI.place(top, [0, 0, 1, 0], [UI.MARGIN, 12, -UI.MARGIN, 60]))
	var bk := UI.button("Retour", back, false, 46)
	top.add_child(bk)
	if mode != "job": top.add_child(UI.button("Changer de moteur", func(): EnginePicker.open(self, load_engine), false, 46))
	var sp := Control.new()
	sp.size_flags_horizontal = SIZE_EXPAND_FILL
	sp.mouse_filter = MOUSE_FILTER_IGNORE
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_child(sp)
	for n in ["Radiographie", "Vue éclatée"]:
		var b := UI.toggle(n, false, func(on):
			if n == "Radiographie": ev.set_xray(on)
			else: create_tween().tween_property(ev, "explode", 1.0 if on else 0.0, 0.6))
		view_btns.append(b)
		top.add_child(b)
	UI.solid(top)
	# compteurs
	g_rpm = Gauge.new(0, 8000, 7000, "tr/min", 1000.0, 8)
	add_child(UI.place(g_rpm, [0, 1, 0, 1], [UI.MARGIN - 6, -206, UI.MARGIN + 188, -12]))
	var defs := [[0.0, 130.0, 112.0, "eau °C", 1.0, 5], [0.0, 6.0, 9.0, "huile bar", 1.0, 6], [8.0, 16.0, 15.2, "volts", 1.0, 4], [-1.0, 2.5, 9.0, "admission", 1.0, 7]]
	for i in 4:
		var d: Array = defs[i]
		var g := Gauge.new(d[0], d[1], d[2], d[3], d[4], d[5])
		if i == 1: g.red_low = 0.8
		if i == 2: g.red_low = 11.0
		add_child(UI.place(g, [0, 1, 0, 1], [UI.MARGIN + 194 + i * 88, -98, UI.MARGIN + 278 + i * 88, -14]))
		g_small.append(g)
	status = UI.label("", 21, UI.WARN)
	add_child(UI.place(status, [0, 1, 0, 1], [UI.MARGIN + 200, -134, UI.MARGIN + 700, -104]))
	# commandes
	btn_key = UI.toggle("Contact", false, func(on):
		sim.ignition = on
		_key_text(), 60)
	btn_key.mouse_filter = MOUSE_FILTER_STOP
	add_child(UI.place(btn_key, [1, 1, 1, 1], [-UI.MARGIN - 640, -76, -UI.MARGIN - 512, -14]))
	pad_start = TouchPad.new("hold", "Démarreur" if not Gfx.on else "Démarreur\nEspace", KEY_SPACE)
	add_child(UI.place(pad_start, [1, 1, 1, 1], [-UI.MARGIN - 640, -166, -UI.MARGIN - 512, -84]))
	pad_gas = TouchPad.new("slide", "Gaz" if not Gfx.on else "Gaz ↑", KEY_UP)
	add_child(UI.place(pad_gas, [1, 1, 1, 1], [-UI.MARGIN - 500, -250, -UI.MARGIN - 410, -14]))
	# panneau
	var p := PanelContainer.new()
	add_child(UI.place(p, [1, 0, 1, 1], [-UI.MARGIN - 396, 70, -UI.MARGIN, -14]))
	var v := UI.vbox(10)
	p.add_child(v)
	var tabs: Array = {"start": ["Fiche"], "sandbox": ["Pannes", "Réglages", "Mesures", "Pièces", "Banc"], "job": ["Client", "Mesures", "Pièces"]}[mode]
	if Gfx.on and mode != "start": tabs.append("Oscillo")
	if tabs.size() > 1:
		var h := UI.hbox(4)
		var grp := ButtonGroup.new()
		for t in tabs:
			var b := UI.toggle(t, false, func(on): if on: show_tab(t), 42)
			b.button_group = grp
			b.name = "tab_" + t
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 17 if tabs.size() > 3 else 20)
			for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UI.box({"normal": Color(0.15, 0.165, 0.19), "hover": Color(0.19, 0.21, 0.24), "pressed": UI.ACC}[st], 6, Color.TRANSPARENT, 5))
			h.add_child(b)
		v.add_child(h)
		set_meta("tabs", h)
	panel_body = UI.vbox(8)
	panel_body.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(panel_body)

func _key_text() -> void:
	btn_key.text = "Contact mis" if btn_key.button_pressed else "Contact"
	pad_start.caption = "Prêt" if sim and sim.spec.is_ev() else "Démarreur"
	pad_start.queue_redraw()

func show_tab(t: String) -> void:
	tab = t
	if has_meta("tabs"):
		var b: Button = (get_meta("tabs") as Node).get_node_or_null("tab_" + t)
		for o in b.get_parent().get_children(): o.set_pressed_no_signal(o == b)
	_refresh()

func _refresh() -> void:
	UI.clear(panel_body)
	match tab:
		"Fiche": _tab_specs()
		"Pannes": _tab_faults()
		"Réglages": _tab_tune()
		"Mesures": _tab_tools()
		"Pièces": _tab_parts()
		"Banc": _tab_dyno()
		"Client": _tab_client()
		"Oscillo": _tab_scope()

func _specs(v: Control) -> void:
	var s := sim.spec
	v.add_child(UI.title(s.full_name(), 27))
	v.add_child(UI.label("%s, %d à %d" % [s.car, s.year0, s.year1], 19, UI.DIM, true))
	var r := [["Architecture", s.layout_name()]]
	if not s.is_ev():
		r.append(["Cylindrée", "%d cm³" % s.cc])
		if not s.is_rotary(): r.append(["Alésage × course", "%s × %s mm" % [UI.num(s.bore), UI.num(s.stroke)]])
		r.append(["Rapport volumétrique", UI.num(s.cr) + ":1"])
		if not s.is_rotary(): r.append(["Distribution", "%s, %d soupapes" % [s.valvetrain, s.valves * s.cyl]])
	r.append(["Alimentation", s.feed_name()])
	r.append(["Admission", s.induction_name() + (", %s bar" % UI.num(s.boost, 2) if s.is_boosted() else "")])
	r.append(["Puissance", "%d ch à %d tr/min" % [s.hp, s.hp_rpm]])
	r.append(["Couple", "%d Nm à %d tr/min" % [s.nm, s.nm_rpm]])
	if not s.is_ev() and s.cyl > 1: r.append(["Ordre d'allumage", "-".join(PackedStringArray(s.order.map(func(x): return str(x))))])
	if s.assist_kw > 0.0: r.append(["Assistance électrique", "%d kW" % s.assist_kw])
	r.append(["Masse", "%d kg" % s.mass])
	r.append(["Régime maxi", "%d tr/min" % s.redline])
	for x in r: v.add_child(UI.row(x[0], x[1]))
	var w := []
	for f in s.weak: w.append(FaultDB.label(f).to_lower())
	v.add_child(UI.label("Points faibles connus : " + ", ".join(PackedStringArray(w)) + ".", 18, UI.WARN, true))

func _tab_specs() -> void:
	var v := UI.vbox(5)
	_specs(v)
	panel_body.add_child(UI.scroll(v))
	panel_body.add_child(UI.button("Monter dans une voiture", _to_car, true))

func _to_car() -> void:
	Game.build = Build.new()
	Game.build.engine_id = sim.spec.id
	Game.go("garage")

func _tab_faults() -> void:
	var v := UI.vbox(6)
	v.add_child(UI.label("Touche une panne pour la provoquer ou la retirer.", 18, UI.DIM, true))
	for id in FaultDB.possible_for(sim.spec):
		var on := sim.faults.any(func(f): return f.id == id)
		var b := UI.toggle(FaultDB.label(id), on, func(p):
			if p: sim.add_fault(id, randi() % maxi(sim.spec.cyl, 1), 1.0)
			else:
				sim.faults.assign(sim.faults.filter(func(f): return f.id != id))
				sim.refresh_faults()
				if id == "batterie": sim.soc = 0.95
				if id == "alternateur": sim.soc = maxf(sim.soc, 0.8)
			curve = [], 42)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 19)
		if id in sim.spec.weak: b.text += "  (typique)"
		v.add_child(b)
	panel_body.add_child(UI.scroll(v))
	panel_body.add_child(UI.button("Remettre à neuf", func():
		sim.faults.clear(); sim.refresh_faults()
		for k in sim.wear: sim.wear[k] = 0.0
		sim.soc = 0.95; sim.oil_l = 1.0; sim.cool_l = 1.0; sim.trim = 0.0
		sim.removed.clear(); ev.removed.clear(); curve = []
		_refresh()))

func _tab_tune() -> void:
	var v := UI.vbox(6)
	add_tune(v, sim.spec, sim.tune, func(): curve = [])
	v.add_child(UI.label("Un réglage trop poussé use vraiment les pièces : surveille le cliquetis et la température.", 18, UI.DIM, true))
	panel_body.add_child(UI.scroll(v))

## Réglages partagés avec le garage de swap.
static func add_tune(v: Control, s: EngineSpec, t: Dictionary, changed: Callable) -> void:
	var set_k := func(k: String, x): t[k] = x; changed.call()
	if s.is_ev():
		v.add_child(UI.slider("Courant maxi", 0, 1, 0.1, t.boost, func(x): return "+%d %%" % (x * 15), func(x): set_k.call("boost", x)))
		return
	if s.is_boosted(): v.add_child(UI.slider("Pression ajoutée", -0.5, 1.5, 0.05, t.boost, func(x): return "%+.2f bar" % x, func(x): set_k.call("boost", x)))
	else: v.add_child(UI.slider("Kit turbo", 0, 1.5, 0.1, t.turbo_kit, func(x): return "aucun" if x < 0.05 else "%.1f bar" % x, func(x): set_k.call("turbo_kit", x)))
	if not s.is_diesel():
		v.add_child(UI.slider("Avance à l'allumage", -10, 12, 1, t.adv, func(x): return "%+d°" % x, func(x): set_k.call("adv", x)))
		v.add_child(UI.slider("Richesse pleine charge", 0.75, 1.10, 0.01, t["lambda"], func(x): return "lambda %.2f" % x, func(x): set_k.call("lambda", x)))
		v.add_child(UI.slider("Carburant", 0, 3, 1, [95.0, 98.0, 102.0, 112.0].find(t.octane), func(x): return ["SP95", "SP98", "Course 102", "E85 / 112"][int(x)], func(x): set_k.call("octane", [95.0, 98.0, 102.0, 112.0][int(x)])))
	v.add_child(UI.slider("Rupteur", -1000, 1500, 50, t.rev, func(x): return "%d tr/min" % (s.redline + x), func(x): set_k.call("rev", x)))
	v.add_child(UI.slider("Arbres à cames", 0, 1, 0.25, t.cams, func(x): return ["origine", "route", "sport", "rallye", "course"][int(x * 4)], func(x): set_k.call("cams", x)))
	v.add_child(UI.toggle("Échappement libre", t.exhaust, func(on): set_k.call("exhaust", on)))
	v.add_child(UI.toggle("Bas moteur forgé", t.forged, func(on): set_k.call("forged", on)))

func _tab_tools() -> void:
	var v := UI.vbox(6)
	for id in Diagnostics.TOOLS:
		if not Diagnostics.available(sim.spec, id): continue
		var t: Array = Diagnostics.TOOLS[id]
		var own: bool = mode != "job" or t[2] == 0 or id in Game.data.tools
		var rent := int(t[2] * 0.15 / 5.0) * 5
		var b := UI.button(t[0] + ("" if own else "  (location %s)" % UI.money(rent)), func(): _measure(id, 0 if own else rent), false, 44)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		v.add_child(b)
		var res = null
		for l in log_lines:
			if l[0] == id: res = l[1]
		if res == null: v.add_child(UI.label(t[3], 17, UI.DIM, true))
		else:
			for r in res:
				v.add_child(UI.row(r.t, r.v, UI.state_color(r.s), 18))
				if r.s > 0 and r.r != "-":
					var ref := UI.label("référence : " + r.r, 16, UI.DIM)
					ref.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					v.add_child(ref)
	panel_body.add_child(UI.scroll(v))
	if mode == "job": panel_body.add_child(_clock())

func _measure(id: String, rent: int) -> void:
	if busy: return
	if not sim.removed.is_empty() and not id in ["visuel", "injection", "turbo"]:
		UI.toast(self, "Remonte d'abord les pièces déposées.", UI.WARN)
		return
	busy = true
	UI.toast(self, "Mesure en cours : %s" % Diagnostics.TOOLS[id][0], UI.TXT, 0.4)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree(): return
	var res := Diagnostics.run(sim, id)
	log_lines = log_lines.filter(func(l): return l[0] != id)
	log_lines.append([id, res])
	hours += Diagnostics.TOOLS[id][1] / 60.0
	spent += rent
	busy = false
	var sc := _scroll_pos()
	_refresh()
	_restore_scroll(sc)

func _scroll_pos() -> int:
	for c in panel_body.get_children(): if c is ScrollContainer: return c.scroll_vertical
	return 0
func _restore_scroll(y: int) -> void:
	await get_tree().process_frame
	if not is_inside_tree(): return
	for c in panel_body.get_children(): if c is ScrollContainer: c.scroll_vertical = y

func _clock() -> Control:
	var over: bool = hours > quote.allotted
	return UI.row("Temps : %s / %s h" % [UI.num(hours), UI.num(quote.allotted)], "Dépensé : " + UI.money(spent), UI.BAD if over else UI.TXT)

func _tab_parts() -> void:
	var v := UI.vbox(5)
	if sel != "":
		var s := sim.spec
		var out := sim.removed.has(sel)
		v.add_child(UI.title(Parts.label(s, sel), 25))
		v.add_child(UI.label("%s h de main-d'œuvre. Pièce neuve : %s." % [UI.num(Parts.hours(sel)), UI.money(Parts.price(s, sel))], 18, UI.DIM, true))
		if fresh.has(sel): v.add_child(UI.label("Pièce neuve posée.", 18, UI.OK))
		if Gfx.on and out and not fresh.has(sel):
			var bad := sim.faults.any(func(f): return FaultDB.part(f.id) == sel)
			var st := Parts.state(hash(str(job.get("engine", "")) + str(job.get("client", ""))), sel, bad)
			v.add_child(Pc.bar("État constaté à l'œil", st, "%d %%" % (st * 100)))
		if real and ev.screw_count(sel) > 0: _screw_box(v)
		elif not out:
			var block := _blockers(sel)
			if block.is_empty(): v.add_child(UI.button("Déposer", func(): _remove(sel), true))
			else:
				var names := block.map(func(x): return Parts.label(s, x).to_lower())
				v.add_child(UI.label("À déposer avant : " + ", ".join(PackedStringArray(names)) + ".", 19, UI.WARN, true))
				v.add_child(UI.button("Tout déposer jusqu'ici", func(): _remove_chain(sel), true))
		else:
			if not fresh.has(sel): v.add_child(UI.button("Remplacer par une neuve (%s)" % UI.money(Parts.price(s, sel)), func(): _replace(sel), true))
			v.add_child(UI.button("Remonter", func(): _refit(sel)))
		v.add_child(HSeparator.new())
	else: v.add_child(UI.label("Touche une pièce sur le moteur, ou choisis-la ici.", 19, UI.DIM, true))
	for id in Parts.list(sim.spec):
		var b := UI.button(Parts.label(sim.spec, id) + ("  (déposée)" if sim.removed.has(id) else ("  (neuve)" if fresh.has(id) else "")), func(): select(id), false, 40)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 19)
		if id == sel: b.add_theme_color_override("font_color", UI.ACC)
		elif sim.removed.has(id): b.add_theme_color_override("font_color", UI.WARN)
		v.add_child(b)
	panel_body.add_child(UI.scroll(v))
	if not sim.removed.is_empty(): panel_body.add_child(UI.button("Tout remonter (%d)" % sim.removed.size(), _refit_all))
	if mode == "job":
		panel_body.add_child(_clock())
		if sim.removed.is_empty(): panel_body.add_child(UI.button("Essai final et restitution", _deliver, true))

func select(id: String) -> void:
	if torques.get(sel, []).size() > 0 and sim.removed.has(sel) and id != sel: _seat_abort(sel)
	sel = id
	ev.highlight = id if not (real and ev.screw_count(id) > 0) else ""
	if real and not sim.removed.has(id): _focus(id)
	show_tab("Pièces")

func _on_tap(from: Vector3, dir: Vector3) -> void:
	if mode == "start" or busy: return
	var id := ev.pick(from, dir)
	if id != "": select(id)

func _blockers(id: String) -> Array:
	return Parts.needs(sim.spec, id).filter(func(x): return not sim.removed.has(x))

func _stopped() -> bool:
	if sim.rpm > 5.0 or sim.ignition:
		UI.toast(self, "Coupe le contact avant de démonter.", UI.WARN)
		return false
	return true

func _remove(id: String) -> void:
	if not _stopped() or not _blockers(id).is_empty(): return
	_loose(id)
	_take(id)
	_refresh()

## Vis sorties ou remises d'un coup, quand on ne passe pas par la clé.
func _loose(id: String) -> void:
	for g in ev.screw_count(id): ev.set_screw(id, g, 1.0)
	torques.erase(id)

func _tightened(id: String) -> void:
	for g in ev.screw_count(id): ev.set_screw(id, g, 0.0)
	var t := []
	t.resize(ev.screw_count(id)); t.fill(1.0)
	torques[id] = t

func _screw_box(v: Control) -> void:
	var n := ev.screw_count(sel)
	var out := sim.removed.has(sel)
	var block := _blockers(sel)
	if out and torques.get(sel, []).is_empty():
		if not fresh.has(sel): v.add_child(UI.button("Remplacer par une neuve (%s)" % UI.money(Parts.price(sim.spec, sel)), func(): _replace(sel), true))
		v.add_child(UI.button("Présenter la pièce", func():
			for o in sim.removed:
				if sel in Parts.needs(sim.spec, o):
					UI.toast(self, "Remonte d'abord : %s." % Parts.label(sim.spec, o).to_lower(), UI.WARN)
					return
			ev.removed.erase(sel)
			var t := []
			t.resize(n); t.fill(0.0)
			torques[sel] = t
			_focus(sel); _refresh()))
		return
	if not block.is_empty():
		var names := block.map(func(x): return Parts.label(sim.spec, x).to_lower())
		v.add_child(UI.label("À déposer avant : " + ", ".join(PackedStringArray(names)) + ".", 19, UI.WARN, true))
		v.add_child(UI.button("Tout déposer jusqu'ici", func(): _remove_chain(sel), true))
		return
	var left := 0
	if out:
		for x in torques[sel]: left += int(x <= 0.0)
		v.add_child(UI.row("Vis à serrer", "%d / %d" % [left, n], UI.ACC, 21))
		v.add_child(UI.row("Couple prescrit", "%d Nm" % Parts.torque(sel)))
		v.add_child(UI.label("Tiens le clic sur une vis : elle se visse, puis le couple monte. Lâche au déclic. Trop peu, ça fuit ; trop, le filet casse.", 18, UI.DIM, true))
		if left > 0: v.add_child(UI.button("Tout serrer au couple", _auto_tight))
	else:
		for g in n: left += int(ev.screw_turn(sel, g) < 1.0)
		v.add_child(UI.row("Vis en place", "%d / %d" % [left, n], UI.ACC, 21))
		v.add_child(UI.label("Tiens le clic sur une vis du moteur pour la sortir ; la clé passe seule à la suivante.", 18, UI.DIM, true))
		v.add_child(UI.button("Clé à chocs : tout sortir", func(): _remove(sel)))

func _auto_tight() -> void:
	_tightened(sel)
	hours += 0.1
	_seat()

## Toutes les vis ont reçu un couple : la pièce est remontée, bien ou mal.
func _seat() -> void:
	var id := sel
	var low := 0
	for x in torques[id]: low += int(x < 0.82)
	_put(id)
	var f := Parts.leak(sim.spec, id)
	if low * 3 > (torques[id] as Array).size() and f != "" and not sim.faults.any(func(q): return q.id == f):
		sim.add_fault(f, 0, 1.0)
		UI.toast(self, "Serrage insuffisant sur %d vis : ça ne tiendra pas longtemps." % low, UI.WARN, 5.0)
	else: UI.toast(self, "%s remonté au couple." % Parts.label(sim.spec, id), UI.OK, 1.6)
	_refresh()

func _make_tool() -> void:
	tool = Node3D.new()
	world.add_child(tool)
	var st := Kit.mat("acier")
	Kit.add(tool, Geo.cyl(0.0105, 0.030, 24), st, Vector3(0, 0.018, 0))
	Kit.add(tool, Geo.cyl(0.0055, 0.075, 16), st, Vector3(0, 0.068, 0))
	Kit.add(tool, Pieces.rod_mesh(), Kit.mat("acier"))
	handle = Node3D.new()
	handle.position.y = 0.108
	tool.add_child(handle)
	Kit.add(handle, Geo.cyl(0.017, 0.022, 28), st)
	Kit.add(handle, Geo.cyl(0.0065, 0.13, 14), st, Vector3(0.075, 0, 0), Vector3(0, 0, PI / 2))
	Kit.add(handle, Geo.cyl(0.0125, 0.10, 20), Gfx.flat(Color(0.75, 0.06, 0.02), 0.45), Vector3(0.185, 0, 0), Vector3(0, 0, PI / 2))
	tool.hide()
	snd = AudioStreamPlayer.new()
	snd.volume_db = -10
	add_child(snd)
	ring = Control.new()
	ring.mouse_filter = MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ring.draw.connect(_draw_ring)
	add_child(ring)

func _focus(id: String) -> void:
	if ev.screw_count(id) == 0: return
	var c := Vector3.ZERO
	for g in ev.screw_count(id): c += ev.screw_at(id, g).origin
	var tw := create_tween().set_parallel()
	tw.tween_property(cam, "target", c / ev.screw_count(id), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(cam, "dist", minf(cam.dist, 1.25), 0.5).set_trans(Tween.TRANS_SINE)

func _working() -> bool: return real and sel != "" and ev.screw_count(sel) > 0 and _blockers(sel).is_empty() and (not sim.removed.has(sel) or not torques.get(sel, []).is_empty())

func _todo(g: int) -> bool: return torques[sel][g] <= 0.0 if sim.removed.has(sel) else ev.screw_turn(sel, g) < 1.0

## Vis restante la plus proche d'un point de l'écran, ou -1.
func _screw_near(p: Vector2, r: float) -> int:
	var best := r
	var hit := -1
	for g in ev.screw_count(sel):
		if not _todo(g): continue
		var w := ev.screw_at(sel, g).origin
		if cam.is_position_behind(w): continue
		var d := cam.unproject_position(w).distance_to(p)
		if d < best: best = d; hit = g
	return hit

func _grip(p: Vector2) -> bool:
	if not _working(): return false
	var g := _screw_near(p, 34.0)
	if g < 0: return false
	if not _stopped(): return true
	wrench = g; tight = sim.removed.has(sel); nm = 0.0; clicked = 0.0
	return true

func _release() -> void:
	if wrench < 0: return
	var g := wrench
	wrench = -1
	tool.hide()
	if tight and ev.screw_turn(sel, g) <= 0.0 and nm > 0.05:
		if nm > 1.32:
			spent += 12; hours += 0.15
			ev.set_screw(sel, g, 1.0)
			UI.toast(self, "Filet arraché : vis et insert à refaire, 12 €.", UI.BAD, 2.6)
		else: torques[sel][g] = nm
		if not (torques[sel] as Array).any(func(x): return x <= 0.0): _seat()
		else: _refresh()
	nm = 0.0

func _turn(dt: float) -> void:
	if wrench < 0: return
	var p := ev.screw_turn(sel, wrench)
	tool.show()
	tool.global_transform = Transform3D(ev.screw_at(sel, wrench).basis, ev.screw_at(sel, wrench).origin)
	handle.rotation.y = sin(Time.get_ticks_msec() * 0.018) * 0.5
	_tick -= dt
	if _tick <= 0.0 and clicked <= 0.0:
		_tick = 0.055
		snd.stream = Snd.ratchet(); snd.pitch_scale = randf_range(0.94, 1.06) * (0.8 if nm > 0.4 else 1.0); snd.play()
	if not tight:
		p = minf(p + dt / 0.42, 1.0)
		ev.set_screw(sel, wrench, p)
		if p >= 1.0:
			var at := cam.unproject_position(ev.screw_at(sel, wrench).origin)
			if not range(ev.screw_count(sel)).any(_todo):
				wrench = -1; tool.hide()
				_take(sel); _refresh()
			else: wrench = _screw_near(at, 1e6)
		return
	if p > 0.0:
		ev.set_screw(sel, wrench, maxf(p - dt / 0.35, 0.0))
		return
	handle.rotation.y = -nm * 0.9
	nm += dt * 1.05
	if nm >= 1.0 and clicked <= 0.0:
		clicked = 1.0
		snd.stream = Snd.click(); snd.pitch_scale = 1.0; snd.play()

func _draw_ring() -> void:
	if not _working(): return
	var pulse := 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.006)
	for g in ev.screw_count(sel):
		var w := ev.screw_at(sel, g).origin
		if cam.is_position_behind(w): continue
		var q := cam.unproject_position(w)
		if _todo(g): ring.draw_arc(q, 15.0, 0, TAU, 28, Color(UI.ACC, pulse), 2.5, true)
		elif sim.removed.has(sel): ring.draw_arc(q, 11.0, 0, TAU, 24, Color(UI.OK if torques[sel][g] >= 0.82 else UI.WARN, 0.8), 2.0, true)
	if wrench < 0: return
	var q := cam.unproject_position(ev.screw_at(sel, wrench).origin)
	var a0 := -PI * 0.75
	if not tight or ev.screw_turn(sel, wrench) > 0.0:
		ring.draw_arc(q, 30.0, a0, a0 + TAU * (ev.screw_turn(sel, wrench) if not tight else 1.0 - ev.screw_turn(sel, wrench)), 40, UI.ACC, 6.0, true)
		return
	var ang := func(x: float) -> float: return a0 + PI * 1.5 * clampf(x / 1.5, 0.0, 1.0)
	ring.draw_arc(q, 48.0, a0, a0 + PI * 1.5, 48, Color(0, 0, 0, 0.6), 14.0, true)
	ring.draw_arc(q, 48.0, ang.call(0.9), ang.call(1.15), 24, UI.OK, 9.0, true)
	ring.draw_arc(q, 48.0, ang.call(1.32), ang.call(1.5), 24, UI.BAD, 9.0, true)
	ring.draw_line(q + Vector2.from_angle(ang.call(nm)) * 32.0, q + Vector2.from_angle(ang.call(nm)) * 58.0, Color.WHITE, 4.0, true)
	ring.draw_string(get_theme_default_font(), q + Vector2(-50, 84), "%d Nm" % (nm * Parts.torque(sel)), HORIZONTAL_ALIGNMENT_CENTER, 100, 24, Color.WHITE)

func _tab_scope() -> void:
	scope = ScopeView.new()
	scope.sim = sim
	scope.size_flags_vertical = SIZE_EXPAND_FILL
	panel_body.add_child(Pc.pick("Voie A", Signals.LIST.values().map(func(x): return x[0]), Signals.LIST[scope.sig][0], func(n):
		for k in Signals.LIST: if Signals.LIST[k][0] == n: ScopeView.keep = k; scope.pick(k)))
	panel_body.add_child(scope)
	panel_body.add_child(UI.toggle("Figer l'écran", false, func(on): scope.hold = on, 42))
	panel_body.add_child(UI.label("Compare la trace à celle d'un moteur sain, en gris. Démarre le moteur pour voir les signaux tournants.", 18, UI.DIM, true))

func _take(id: String) -> void:
	sim.removed[id] = true
	ev.removed[id] = true
	hours += Parts.hours(id) * 0.5

func _remove_chain(id: String) -> void:
	if not _stopped() or busy: return
	busy = true
	while is_inside_tree() and not sim.removed.has(id):
		# avance jusqu'à la première pièce accessible
		var p := id
		while not _blockers(p).is_empty(): p = _blockers(p)[0]
		_loose(p)
		_take(p)
		await get_tree().create_timer(0.16).timeout
	busy = false
	if is_inside_tree(): _refresh()

func _replace(id: String) -> void:
	var cost := Parts.price(sim.spec, id)
	spent += cost
	fresh[id] = true
	var fixed := sim.replace_part(id)
	if fixed == 0: wrong += 1
	log_lines.clear()
	UI.toast(self, "Pièce neuve prête à remonter.", UI.TXT, 1.8)
	_refresh()

func _refit(id: String) -> void:
	for o in sim.removed:
		if id in Parts.needs(sim.spec, o):
			UI.toast(self, "Remonte d'abord : %s." % Parts.label(sim.spec, o).to_lower(), UI.WARN)
			return
	_tightened(id)
	_put(id)
	_refresh()

## Pièce présentée puis abandonnée : elle retourne sur l'établi.
func _seat_abort(id: String) -> void:
	_loose(id)
	ev.removed[id] = true

func _put(id: String) -> void:
	sim.removed.erase(id)
	ev.removed.erase(id)
	hours += Parts.hours(id) * 0.5

func _refit_all() -> void:
	if busy: return
	busy = true
	while is_inside_tree() and not sim.removed.is_empty():
		for id in sim.removed.keys():
			if not sim.removed.keys().any(func(o): return id in Parts.needs(sim.spec, o)):
				_tightened(id)
				_put(id)
				break
		await get_tree().create_timer(0.14).timeout
	busy = false
	if is_inside_tree(): _refresh()

func _tab_dyno() -> void:
	var g := CurveGraph.new()
	g.size_flags_vertical = SIZE_EXPAND_FILL
	if not curve.is_empty():
		g.series = [{"pts": curve, "color_p": CurveGraph.C_P, "color_t": CurveGraph.C_T, "name": ""}]
		var bp := Vector3.ZERO
		var bt := Vector3.ZERO
		for p in curve:
			if p.z > bp.z: bp = p
			if p.y > bt.y: bt = p
		panel_body.add_child(UI.row("Puissance mesurée", "%d ch à %d" % [bp.z, bp.x], UI.TXT, 21))
		panel_body.add_child(UI.row("Couple mesuré", "%d Nm à %d" % [bt.y, bt.x], UI.TXT, 21))
		panel_body.add_child(UI.row("Constructeur", "%d ch, %d Nm" % [sim.spec.hp, sim.spec.nm], UI.DIM))
	panel_body.add_child(g)
	panel_body.add_child(UI.button("Passer au banc", func():
		if sim.can_run() != "":
			UI.toast(self, sim.can_run(), UI.WARN)
			return
		var c := EngineSim.new(sim.spec)
		c.tune = sim.tune
		c.faults = sim.faults.duplicate(true)
		c.refresh_faults()
		c.warm_up()
		curve = c.dyno_run()
		_refresh(), true))

func _tab_client() -> void:
	var v := UI.vbox(8)
	v.add_child(UI.title(job.client, 27))
	v.add_child(UI.label("%s, moteur %s" % [sim.spec.car, sim.spec.full_name()], 19, UI.DIM, true))
	for f in job.faults: v.add_child(UI.label("« %s »" % FaultDB.complaint(f.id), 23, UI.TXT, true))
	v.add_child(UI.label("« %s »" % job.story, 21, UI.DIM, true))
	v.add_child(HSeparator.new())
	v.add_child(UI.row("Forfait accepté", UI.money(quote.pay), UI.OK, 21))
	v.add_child(UI.row("Temps vendu", UI.num(quote.allotted) + " h", UI.TXT, 21))
	v.add_child(UI.label("Commence par mesurer, puis dépose la pièce en cause, remplace-la, remonte et fais l'essai final. Les pièces changées pour rien sont pour ta poche.", 19, UI.DIM, true))
	panel_body.add_child(UI.scroll(v))
	panel_body.add_child(_clock())
	panel_body.add_child(UI.button("Prendre des mesures", func(): show_tab("Mesures"), true))

func _deliver() -> void:
	if busy: return
	if not own.is_empty() and not _pay_own(): return
	busy = true
	UI.toast(self, "Essai routier en cours", UI.TXT, 0.4)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree(): return
	var r := Diagnostics.validate(sim)
	busy = false
	var v := UI.vbox(6)
	if not r.ok:
		fails += 1
		v.add_child(UI.label("L'essai révèle encore un défaut. La voiture reste à l'atelier.", 21, UI.TXT, true))
		var n := 0
		for l in r.lines:
			if n >= 6: break
			n += 1
			v.add_child(UI.row(l.t, l.v, UI.BAD))
		UI.dialog(self, "Pas encore réparée", v, [["Reprendre le diagnostic", func(): log_lines.clear(); show_tab("Mesures"), true]])
		return
	if not own.is_empty():
		own.faults = []
		Game.save()
		v.add_child(UI.label("Tout est réglé : le moteur est sain et la voiture vaut son prix.", 21, UI.TXT, true))
		UI.dialog(self, "Voiture réparée", v, [["Retour au parc", func(): Game.go("market", {"tab": "Mon parc"}), true]])
		return
	var res := settle(quote, spent, hours, wrong, fails)
	Game.data.money += res.gain
	var first := false
	if job.id == "":
		Game.data.free_jobs += 1
		Game.data.rep += res.stars
	else:
		var old := int(Game.data.done.get(job.id, 0))
		first = old == 0
		if res.stars > old:
			Game.data.done[job.id] = res.stars
			Game.data.rep += (res.stars - old) * 1 + (1 if first else 0)
	Game.save()
	v.add_child(UI.title("★".repeat(res.stars) + "☆".repeat(3 - res.stars), 40))
	v.add_child(UI.row("Forfait", UI.money(quote.pay), UI.OK, 21))
	v.add_child(UI.row("Pièces et locations", UI.money(-spent), UI.TXT, 21))
	if res.late > 0: v.add_child(UI.row("Dépassement de temps", UI.money(-res.late), UI.WARN, 21))
	v.add_child(UI.row("Gain", UI.money(res.gain), UI.ACC, 24))
	if wrong > 0: v.add_child(UI.label("%d pièce(s) changée(s) pour rien." % wrong, 19, UI.WARN))
	var names := []
	for f in job.faults: names.append(FaultDB.label(f.id).to_lower())
	v.add_child(UI.label("La cause : " + ", ".join(PackedStringArray(names)) + ".", 20, UI.DIM, true))
	UI.dialog(self, "Voiture rendue", v, [["Retour au garage", func(): Game.go("campaign"), true]])

## Bilan d'une réparation.
static func settle(q: Dictionary, cost: int, h: float, bad: int, failed: int) -> Dictionary:
	var late := int(maxf(h - q.allotted, 0.0) * CampaignDB.RATE)
	var stars := 3
	if bad > 0 or failed > 0: stars -= 1
	if bad > 2 or failed > 1: stars -= 1
	if h > q.allotted: stars -= 1
	return {"gain": q.pay - cost - late, "late": late, "stars": maxi(stars, 1)}

func _process(dt: float) -> void:
	if sim == null: return
	if Gfx.on: _turn(dt); ring.queue_redraw()
	sim.starter = pad_start.held()
	sim.pedal = pow(pad_gas.value, 1.8)   # course progressive : à vide, un filet de gaz suffit
	sim.advance(dt)
	var n := sim.rpm
	var vis := n if n < 300.0 else 300.0 + (n - 300.0) * 0.07
	vis_theta = fmod(vis_theta + vis * 6.0 * dt, 720.0)
	ev.animate(vis_theta, sim, dt)
	var shake := 0.0
	if sim.running:
		for m in sim.misfire: shake = maxf(shake, m)
		shake = shake * 0.0035 * clampf(1800.0 / maxf(n, 600.0), 0.2, 1.5) + 0.0003
	ev.position = Vector3(0, 0.86 + sin(Time.get_ticks_msec() * 0.045) * shake, cos(Time.get_ticks_msec() * 0.037) * shake)
	audio.update(sim, dt)
	g_rpm.set_value(n)
	g_small[0].set_value(sim.t_cool)
	g_small[1].set_value(sim.oil_bar, UI.num(sim.oil_bar))
	g_small[2].set_value(sim.volts, UI.num(sim.volts))
	var vac := (sim.map_kpa - EngineSim.P0) / 100.0
	g_small[3].set_value(vac, UI.num(vac))
	var sm := sim.smoke
	var amt := maxf(sm.x, maxf(sm.y, sm.z))
	if sim.t_cool < 45.0 and sim.running and not sim.spec.is_ev(): amt = maxf(amt, 0.22)
	smoke.emitting = amt > 0.12 and n > 200.0
	var col := Color(0.86, 0.87, 0.9)
	if sm.x > maxf(sm.y, sm.z): col = Color(0.07, 0.07, 0.07)
	elif sm.y > sm.z: col = Color(0.50, 0.58, 0.78)
	smoke_mat.albedo_color = Color(col, clampf(amt, 0.0, 0.9))
	status.text = _status()

func _status() -> String:
	if not sim.removed.is_empty(): return sim.can_run()
	if not sim.ignition: return "Mets le contact." if sim.rpm < 5.0 else ""
	if sim.spec.is_ev():
		if not sim.running: return "Le véhicule refuse de se mettre en route."
		return "Prêt. Silencieux : dose les gaz."
	if sim.starter and sim.clicking: return "Clac-clac : la batterie n'a plus la force."
	if sim.running:
		if sim.t_cool > 116.0: return "Surchauffe ! Coupe le moteur."
		if sim.oil_bar < 0.7 and sim.rpm > 500.0: return "Pression d'huile trop basse !"
		if sim.knock > 2.0: return "Cliquetis : les pistons souffrent."
		if sim.cut: return "Rupteur"
		if sim.t_cool < 60.0: return "Moteur froid : ne force pas."
		return ""
	if sim.spec.is_diesel() and sim.glow < 0.85 and sim.fx.glow > 0.5 and sim.t_cool < 40.0: return "Préchauffage..."
	return "Maintiens le démarreur."

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and real:
		if e.pressed and _grip(e.position): return
		if not e.pressed and wrench >= 0: _release(); return
	if wrench >= 0 and e is InputEventScreenDrag: return
	cam.handle(e)

## Voiture du joueur : les pièces posées sont payées et les défauts réglés sont gardés.
func _pay_own() -> bool:
	if Game.data.money < spent:
		UI.toast(self, "Il manque %s pour payer les pièces." % UI.money(spent - Game.data.money), UI.BAD)
		return false
	Game.data.money -= spent
	own.spent += spent
	spent = 0
	own.faults = sim.faults.duplicate(true)
	for f in own.faults: if fresh.size() > 0 and not f.id in own.known and sim.removed.is_empty() and log_lines.size() > 2: own.known.append(f.id)
	own.known = own.known.filter(func(k): return own.faults.any(func(f): return f.id == k))
	Game.save()
	return true

func back() -> void:
	if not own.is_empty():
		if not sim.removed.is_empty(): UI.toast(self, "Remonte d'abord les pièces déposées.", UI.WARN); return
		if _pay_own(): Game.go("market", {"tab": "Mon parc"})
		return
	if mode == "job":
		UI.dialog(self, "Quitter la réparation ?", UI.label("Le travail en cours sera perdu. Les pièces déjà achetées ne te seront pas facturées.", 21, UI.TXT, true),
			[["Rester", Callable()], ["Quitter", func(): Game.go("campaign")]])
	else: Game.go(Game.home())
