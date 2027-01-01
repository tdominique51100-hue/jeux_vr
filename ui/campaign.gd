extends Control
var ch := 0
var body: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(0.055, 0.063, 0.075), 0))
	p.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(p)
	Game.challenge = {}
	for i in CampaignDB.CHAPTERS.size():
		if unlocked(i): ch = i
	body = Control.new()
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(body)
	_draw_all()

static func unlocked(i: int) -> bool: return Game.data.rep >= CampaignDB.CHAPTERS[i].rep

func _draw_all() -> void:
	UI.clear(body)
	var top := UI.hbox(14)
	body.add_child(UI.place(top, [0, 0, 1, 0], [UI.MARGIN, 14, -UI.MARGIN, 66]))
	var b := UI.button("Retour", back, false, 46)
	top.add_child(b)
	top.add_child(UI.title("Mon garage", 34))
	var m := UI.title(UI.money(Game.data.money), 28)
	m.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	m.add_theme_color_override("font_color", UI.OK if Game.data.money >= 0 else UI.BAD)
	top.add_child(m)
	var r := UI.title("Réputation %d" % Game.data.rep, 28)
	r.size_flags_horizontal = SIZE_SHRINK_END
	top.add_child(r)
	top.add_child(UI.button("Acheter des outils", _shop, false, 46))
	# chapitres
	var lv := UI.vbox(8)
	for i in CampaignDB.CHAPTERS.size():
		var c: Dictionary = CampaignDB.CHAPTERS[i]
		var open_ := unlocked(i)
		var cb := UI.button(c.name + ("" if open_ else "\nRéputation %d requise" % c.rep), func(): ch = i; _draw_all(), i == ch, 66)
		cb.disabled = not open_
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lv.add_child(cb)
	lv.add_child(UI.button("Client de passage", func():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		start(CampaignDB.random_job(rng, Game.data.rep)), false, 66))
	body.add_child(UI.place(UI.scroll(lv), [0, 0, 0, 1], [UI.MARGIN, 82, UI.MARGIN + 290, -14]))
	# missions
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	var c: Dictionary = CampaignDB.CHAPTERS[ch]
	for raw in c.missions:
		var j := CampaignDB.mission(raw)
		var s := EngineDB.get_spec(j.engine)
		var q := CampaignDB.quote(j)
		var st := int(Game.data.done.get(j.id, 0))
		g.add_child(_card(j.client, "%s\n%s" % [s.car, s.full_name()], FaultDB.complaint(j.faults[0].id), "%s   %s" % ["★".repeat(st) + "☆".repeat(3 - st), UI.money(q.pay)], func(): start(j), st > 0))
	var z: Dictionary = c.challenge
	var done: bool = Game.data.done.has(z.id)
	g.add_child(_card("Défi : " + z.title, CarDB.C[z.car].name, challenge_text(z), "Réussi" if done else "Réputation +4", func():
		Game.challenge = z
		var bd := Build.new()
		bd.car_id = z.car
		bd.engine_id = CarDB.C[z.car].engine
		Game.build = bd
		Game.go("garage"), done))
	body.add_child(UI.place(UI.scroll(g), [0, 0, 1, 1], [UI.MARGIN + 306, 82, -UI.MARGIN, -14]))

static func challenge_text(z: Dictionary) -> String:
	var goal: String = {"t400": "400 m en moins de %s s", "t100": "0 à 100 km/h en moins de %s s", "hp": "Au moins %s ch au banc"}[z.kind]
	return goal % (UI.num(z.value) if z.kind != "hp" else str(int(z.value))) + ", budget %s voiture comprise." % UI.money(z.budget)

func _card(t: String, sub: String, txt: String, foot: String, cb: Callable, done: bool) -> Control:
	var b := UI.button("", cb, false, 168)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	var v := UI.vbox(1)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.offset_left = 14; v.offset_right = -14; v.offset_top = 8; v.offset_bottom = -8
	v.add_child(UI.title(t, 23))
	v.add_child(UI.label(sub, 17, UI.DIM, true))
	var l := UI.label(txt, 19, UI.TXT, true)
	l.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(l)
	v.add_child(UI.label(foot, 20, UI.OK if done else UI.ACC))
	b.add_child(v)
	return b

func start(j: Dictionary) -> void: Game.go("bench", {"mode": "job", "job": j})

func _shop() -> void:
	var v := UI.vbox(6)
	for id in Diagnostics.TOOLS:
		var t: Array = Diagnostics.TOOLS[id]
		if t[2] == 0: continue
		var h := UI.hbox(10)
		var tx := UI.vbox(0)
		tx.add_child(UI.label(t[0], 21))
		tx.add_child(UI.label(t[3], 17, UI.DIM, true))
		h.add_child(tx)
		var own: bool = id in Game.data.tools
		var b := UI.button("Acheté" if own else UI.money(t[2]), Callable(), false, 46)
		b.disabled = own or Game.data.money < t[2]
		b.custom_minimum_size.x = 130
		b.pressed.connect(func():
			if Game.data.money < t[2] or id in Game.data.tools: return
			Game.data.money -= t[2]
			Game.data.tools.append(id)
			Game.save()
			_draw_all()
			for c in get_children():
				if c is ColorRect: c.queue_free()
			_shop())
		h.add_child(b)
		v.add_child(h)
	var sc := UI.scroll(v)
	sc.custom_minimum_size.y = 430
	UI.dialog(self, "Outils", sc, [["Fermer", Callable(), true]], 760)

func back() -> void: Game.go("menu")
