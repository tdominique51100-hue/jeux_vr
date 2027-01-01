extends Control
## Labo électrique : schéma vivant, multimètre à deux pointes, pannes cachées, leçons et questions.
var li := 0
var c: Circuit
var board: Control
var side: VBoxContainer
var probe := {"r": "", "n": ""}
var func_ := "V"
var count := 0
var mode := "Leçon"          ## Leçon, Diagnostic
var note := ""
var sel := ""                ## composant sélectionné
var flow := 0.0
var fails := 0
var meter: Control
var solved := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	Pc.back_panel(self)
	Pc.header(self, "Labo électrique", back)
	board = Control.new()
	board.mouse_filter = MOUSE_FILTER_STOP
	board.clip_contents = true
	board.draw.connect(_draw_board)
	board.gui_input.connect(_board_input)
	add_child(UI.place(board, [0, 0, 1, 1], [304, 78, -446, -44]))
	var l := Pc.panel(self, [0, 0, 0, 1], [20, 78, 290, -44], 6)
	l.add_child(Pc.head("Circuits"))
	for i in Circuit.LESSONS.size():
		var b := UI.button("", func(): li = i; _open(), false, 52)
		b.name = "l%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 19)
		l.add_child(b)
	side = Pc.panel(self, [1, 0, 1, 1], [-430, 78, -20, -44], 8)
	Pc.hint(self, "Clic gauche sur un point : pointe rouge    Clic droit : pointe noire    Clic sur un composant : l'actionner ou le choisir")
	_open()

func _open() -> void:
	c = Circuit.new(Circuit.LESSONS[li])
	mode = "Leçon"
	_reset()

func _reset() -> void:
	probe = {"r": "", "n": "0"}
	sel = ""; note = ""; count = 0; fails = 0; solved = false
	c.dead = false; c.unplugged = {}; c.running = false; c.pedal = 0.0; c.temp = 20.0
	c.solve()
	_side()

func _start_fault() -> void:
	mode = "Diagnostic"
	c.fault = c.lesson.faults[randi() % c.lesson.faults.size()]
	_reset()

func _side() -> void:
	for i in Circuit.LESSONS.size():
		var b := find_child("l%d" % i, true, false) as Button
		var st := int(Game.data.lessons.get(Circuit.LESSONS[i].id, 0))
		b.text = "%s\n%s" % [Circuit.LESSONS[i].name, "★".repeat(st) + "☆".repeat(3 - st)]
		b.add_theme_color_override("font_color", UI.ACC if i == li else UI.TXT)
	UI.clear(side)
	var L := c.lesson
	side.add_child(UI.title(L.name, 28))
	side.add_child(Pc.tabs(["Leçon", "Diagnostic"], mode, func(n):
		if n == "Diagnostic": _start_fault()
		else: c.fault = []; mode = n; _reset()))
	var v := UI.vbox(8)
	if mode == "Leçon":
		v.add_child(UI.label(L.theory, 20, UI.TXT, true))
		v.add_child(UI.label("Le circuit affiché est sain : actionne-le et mesure-le pour retenir les bonnes valeurs.", 18, UI.DIM, true))
		v.add_child(Pc.head("Question"))
		v.add_child(UI.label(L.quiz[0], 20, UI.TXT, true))
		for i in L.quiz[1].size():
			var b := UI.button(L.quiz[1][i], func():
				if i == L.quiz[2]:
					UI.toast(self, "Exact.", UI.OK, 2.0)
					_award(1)
				else: UI.toast(self, "Non. Relis la leçon et refais la mesure.", UI.BAD, 2.5), false, 44)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			v.add_child(b)
	else:
		v.add_child(UI.label("« %s »" % L.goal, 23, UI.TXT, true))
		v.add_child(UI.label("Trouve l'élément fautif, clique dessus, puis remplace-le.", 18, UI.DIM, true))
		v.add_child(UI.row("Mesures relevées", str(count)))
		if fails > 0: v.add_child(UI.row("Pièces changées pour rien", str(fails), UI.BAD))
	if sel != "":
		var p := _part(sel)
		v.add_child(Pc.head(p[5]))
		if not p[1] in ["pile", "alter"] or true:
			v.add_child(UI.toggle("Connecteur débranché", c.unplugged.has(sel), func(on):
				if on: c.unplugged[sel] = true
				else: c.unplugged.erase(sel)
				c.solve(), 42))
		if mode == "Diagnostic" and not solved: v.add_child(UI.button("Remplacer cet élément", _replace, true, 46))
	side.add_child(UI.scroll(v))
	side.add_child(Pc.head("Multimètre"))
	meter = Control.new()
	meter.custom_minimum_size.y = 96
	meter.draw.connect(_draw_meter)
	side.add_child(meter)
	side.add_child(Pc.tabs(["V", "Ω", "A"], func_, func(n): func_ = n; count += 1))
	var h := UI.hbox(6)
	h.add_child(UI.toggle("Batterie débranchée", c.dead, func(on): c.dead = on; c.solve(), 42))
	if L.parts.any(func(p): return p[1] == "alter"): h.add_child(UI.toggle("Moteur tournant", c.running, func(on): c.running = on; c.solve(), 42))
	for x in h.get_children(): x.size_flags_horizontal = SIZE_EXPAND_FILL
	side.add_child(h)
	if L.id == "temp": side.add_child(UI.slider("Température du liquide", -10, 120, 1, c.temp, func(x): return "%d °C" % x, func(x): c.temp = x; c.solve()))
	if L.id == "pap": side.add_child(UI.slider("Pédale", 0, 1, 0.01, c.pedal, func(x): return "%d %%" % (x * 100), func(x): c.pedal = x; c.solve()))

func _part(id: String) -> Array:
	for p in c.lesson.parts: if p[0] == id: return p
	return []

func _award(n: int) -> void:
	var id: String = c.lesson.id
	var old := int(Game.data.lessons.get(id, 0))
	if n <= old: return
	Game.data.lessons[id] = n
	Game.data.money += (n - old) * 250
	Game.data.rep += 1
	Game.save()
	Pc.refresh(self)
	_side()

func _replace() -> void:
	if sel == c.fault[0]:
		var what: String = c.fault[2]
		solved = true
		c.fault = []
		c.solve()
		var st := 3 if fails == 0 and count <= 8 else 2
		_award(st)
		_side()
		var v := UI.vbox(6)
		v.add_child(UI.title("★".repeat(st) + "☆".repeat(3 - st), 38))
		v.add_child(UI.label("La cause : %s. Trouvée en %d mesures." % [what, count], 21, UI.TXT, true))
		if st < 3: v.add_child(UI.label("Trois étoiles : du premier coup, en 8 mesures au plus.", 18, UI.DIM, true))
		UI.dialog(self, "Circuit réparé", v, [["Rester sur ce circuit", Callable()], ["Autre panne", _start_fault, true]], 560)
	else:
		fails += 1
		UI.toast(self, "L'élément neuf ne change rien : le défaut est ailleurs.", UI.BAD)
		_side()

func reading() -> float:
	if func_ == "A": return absf(c.amps[sel]) if sel != "" else 0.0
	if probe.r == "" or probe.n == "": return NAN if func_ == "Ω" else 0.0
	if func_ == "V": return c.volt(probe.r, probe.n)
	return c.ohm(probe.r, probe.n)

func _draw_meter() -> void:
	var r := Rect2(Vector2.ZERO, meter.size)
	meter.draw_style_box(UI.box(Color(0.95, 0.72, 0.05), 12), r)
	var s := r.grow(-8)
	meter.draw_style_box(UI.box(Color(0.66, 0.74, 0.62), 6, Color(0, 0, 0, 0.6)), s)
	var f: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	var none: bool = func_ != "A" and probe.r == "" or func_ == "A" and sel == ""
	var t := "----" if none else Circuit.fmt(reading(), {"V": "V", "Ω": "Ω", "A": "A"}[func_]).replace(".", ",")
	meter.draw_string(f, Vector2(0, s.end.y - 22), t, HORIZONTAL_ALIGNMENT_RIGHT, s.end.x - 14, 52, Color(0.07, 0.10, 0.07))
	var u := {"V": "V continu : rouge moins noir", "Ω": "Résistance : circuit hors tension", "A": "Pince ampèremétrique : clique un élément"}[func_] as String
	if func_ == "Ω" and is_nan(reading()) and not none: u = "Err : débranche la batterie d'abord"
	meter.draw_string(f, Vector2(18, s.position.y + 20), u, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.10, 0.14, 0.10))

# --- schéma
func _pos(n: String) -> Vector2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for k in c.lesson.nodes:
		var q := Vector2(c.lesson.nodes[k][0], c.lesson.nodes[k][1])
		lo = lo.min(q); hi = hi.max(q)
	var m := Vector2(110, 130)
	var k := (board.size - m * 2.0) / (hi - lo).max(Vector2(1, 1))
	k = k.min(Vector2(230, 170))
	var span := (hi - lo) * k
	return (board.size - span) * 0.5 + (Vector2(c.lesson.nodes[n][0], c.lesson.nodes[n][1]) - lo) * k

## Tracé en équerre d'un composant : les éléments en parallèle sont décalés pour ne pas se superposer.
func _path(p: Array) -> PackedVector2Array:
	var a := _pos(p[2])
	var b := _pos(p[3])
	var twin := 0
	for q in c.lesson.parts:
		if q[0] == p[0]: break
		if q[2] == p[2] and q[3] == p[3] or q[2] == p[3] and q[3] == p[2]: twin += 1
	var off := twin * 74.0
	if absf(a.x - b.x) < 1.0:
		return PackedVector2Array([a, b]) if twin == 0 else PackedVector2Array([a, a + Vector2(off, 0), b + Vector2(off, 0), b])
	if absf(a.y - b.y) < 1.0:
		return PackedVector2Array([a, b]) if twin == 0 else PackedVector2Array([a, a + Vector2(0, off), b + Vector2(0, off), b])
	return PackedVector2Array([a, Vector2(b.x, a.y), b]) if p[1] in ["bobine", "ecu", "pot_h"] else PackedVector2Array([a, Vector2(a.x, b.y), b])

## Milieu et direction du plus long segment : c'est là que se dessine le symbole.
func _spot(p: Array) -> Array:
	var w := _path(p)
	var best := 0
	for i in w.size() - 1: if w[i].distance_to(w[i + 1]) > w[best].distance_to(w[best + 1]) + 1.0: best = i
	return [(w[best] + w[best + 1]) * 0.5, (w[best + 1] - w[best]).normalized()]

func _vcol(v: float) -> Color:
	var top: float = 5.0 if c.lesson.parts[0][4] < 6.0 else 12.6
	return Color(0.30, 0.36, 0.44).lerp(Color(1.0, 0.30, 0.16), clampf(v / top, 0.0, 1.0))

func _draw_board() -> void:
	var b := board
	b.draw_style_box(UI.box(Color(0.040, 0.050, 0.064), 10, UI.LINE), Rect2(Vector2.ZERO, b.size))
	for x in range(0, int(b.size.x), 28): b.draw_line(Vector2(x, 0), Vector2(x, b.size.y), Color(0.4, 0.6, 0.9, 0.045))
	for y in range(0, int(b.size.y), 28): b.draw_line(Vector2(0, y), Vector2(b.size.x, y), Color(0.4, 0.6, 0.9, 0.045))
	var f := get_theme_default_font()
	var fb: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	for p in c.lesson.parts:
		var w := _path(p)
		var sp := _spot(p)
		var o: Vector2 = sp[0]
		var d: Vector2 = sp[1]
		var n := d.orthogonal()
		var ca := _vcol(c.volts[p[2]])
		var cb := _vcol(c.volts[p[3]])
		var len_ := 0.0
		for i in w.size() - 1: len_ += w[i].distance_to(w[i + 1])
		var i_: float = c.amps[p[0]]
		# fils, colorés par leur tension
		var before := true
		for i in w.size() - 1:
			var on := absf((o - w[i]).dot((w[i + 1] - w[i]).normalized().orthogonal())) < 1.0 and (o - w[i]).dot(w[i + 1] - w[i]) > 0.0 and o.distance_to(w[i]) < w[i].distance_to(w[i + 1])
			if on:
				b.draw_line(w[i], o - d * 26.0, ca, 4.0, true); b.draw_line(o + d * 26.0, w[i + 1], cb, 4.0, true)
				before = false
			else: b.draw_line(w[i], w[i + 1], ca if before else cb, 4.0, true)
		# électrons : leur vitesse suit le courant
		if absf(i_) > 0.002:
			var sgn := signf(i_)
			var sp_ := clampf(12.0 * log(1.0 + absf(i_) * 60.0), 8.0, 110.0)
			var q := fposmod(flow * sp_ * sgn, 34.0)
			while q < len_:
				var left := q
				for i in w.size() - 1:
					var L := w[i].distance_to(w[i + 1])
					if left <= L:
						var pt := w[i].lerp(w[i + 1], left / L)
						if pt.distance_to(o) > 30.0: b.draw_circle(pt, 3.2, Color(1.0, 0.86, 0.35))
						break
					left -= L
				q += 34.0
		_symbol(b, p, o, d, n, i_)
		var tc := UI.ACC if sel == p[0] else UI.TXT
		var side_ := n * 46.0
		if absf(d.x) > 0.5: b.draw_string(f, o + Vector2(-90, -38), p[5], HORIZONTAL_ALIGNMENT_CENTER, 180, 17, tc)
		else: b.draw_multiline_string(f, o + Vector2(36, -4), p[5], HORIZONTAL_ALIGNMENT_LEFT, 118, 17, 3, tc)
	for k in c.lesson.nodes:
		var q := _pos(k)
		b.draw_circle(q, 9.0, Color(0.86, 0.89, 0.93)); b.draw_circle(q, 5.5, _vcol(c.volts[k]))
		b.draw_string(f, q + Vector2(-80, 30 if c.lesson.nodes[k][1] > 0 else -18), c.lesson.nodes[k][2], HORIZONTAL_ALIGNMENT_CENTER, 160, 15, UI.DIM)
	for pr in [["n", Color(0.03, 0.03, 0.03), Vector2(26, 60)], ["r", Color(0.85, 0.06, 0.04), Vector2(-26, 60)]]:
		if probe[pr[0]] == "": continue
		var q := _pos(probe[pr[0]])
		var e: Vector2 = q + pr[2]
		var pts := PackedVector2Array()
		for i in 15: pts.append((e + (e - q) * 0.5).bezier_interpolate(e + (e - q) * 1.2, Vector2(b.size.x * 0.62, b.size.y - 40), Vector2(b.size.x, b.size.y - 60), i / 14.0))
		b.draw_polyline(pts, pr[1].lightened(0.12), 5.0, true)
		b.draw_line(q, q.lerp(e, 0.35), Color(0.85, 0.86, 0.88), 3.0, true)
		b.draw_line(q.lerp(e, 0.35), e + (e - q) * 0.5, Color(1, 1, 1, 0.25), 15.0, true)
		b.draw_line(q.lerp(e, 0.35), e + (e - q) * 0.5, pr[1], 12.0, true)
	b.draw_string(fb, Vector2(18, 30), c.lesson.goal if mode == "Diagnostic" else "Circuit sain", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.WARN if mode == "Diagnostic" and not solved else UI.OK)

func _symbol(b: Control, p: Array, o: Vector2, d: Vector2, n: Vector2, i_: float) -> void:
	var ink := UI.ACC if sel == p[0] else Color(0.86, 0.89, 0.93)
	var un := c.unplugged.has(p[0])
	if un:
		b.draw_line(o - d * 26, o - d * 10, ink, 3.0, true); b.draw_line(o + d * 10, o + d * 26, ink, 3.0, true)
		b.draw_line(o - n * 9 - d * 9, o + n * 9 - d * 9, UI.WARN, 3.0, true); b.draw_line(o - n * 9 + d * 9, o + n * 9 + d * 9, UI.WARN, 3.0, true)
		return
	match p[1]:
		"pile":
			for k in 2:
				b.draw_line(o - d * (14 - k * 18) - n * 20, o - d * (14 - k * 18) + n * 20, ink, 3.0, true)
				b.draw_line(o - d * (5 - k * 18) - n * 10, o - d * (5 - k * 18) + n * 10, ink, 6.0, true)
			b.draw_line(o - d * 26, o - d * 14, ink, 3.0, true); b.draw_line(o + d * 13, o + d * 26, ink, 3.0, true)
		"lampe":
			var on := clampf(absf(i_) / 4.6, 0.0, 1.0)
			if on > 0.05:
				for k in 5: b.draw_circle(o, 30.0 + k * 13.0, Color(1.0, 0.85, 0.45, 0.10 * on))
			b.draw_circle(o, 26, Color(0.10, 0.11, 0.13).lerp(Color(1.0, 0.92, 0.62), on))
			b.draw_arc(o, 26, 0, TAU, 40, ink, 3.0, true)
			for s: float in [-1.0, 1.0]: b.draw_line(o + (d + n * s) * 18, o - (d + n * s) * 18, ink, 2.5, true)
		"fusible":
			b.draw_rect(Rect2(o - Vector2(26, 12) if absf(d.x) > 0.5 else o - Vector2(12, 26), Vector2(52, 24) if absf(d.x) > 0.5 else Vector2(24, 52)), Color(0.12, 0.14, 0.17))
			b.draw_rect(Rect2(o - Vector2(26, 12) if absf(d.x) > 0.5 else o - Vector2(12, 26), Vector2(52, 24) if absf(d.x) > 0.5 else Vector2(24, 52)), ink, false, 3.0)
			b.draw_line(o - d * 26, o + d * 26, ink, 2.0, true)
		"inter", "contact":
			var on: bool = c.state.get(p[0], false) if p[1] == "inter" else c.closed.get(p[0], false)
			b.draw_circle(o - d * 22, 5, ink); b.draw_circle(o + d * 22, 5, ink)
			b.draw_line(o - d * 22, o + (d * 22 if on else d * 16 - n * 22 * signf(n.y if absf(n.y) > 0.1 else n.x) * -1.0), UI.OK if on else ink, 4.0, true)
		"moteur", "alter":
			b.draw_circle(o, 27, Color(0.10, 0.11, 0.13)); b.draw_arc(o, 27, 0, TAU, 40, ink, 3.0, true)
			var a := flow * clampf(i_, -8.0, 8.0) * (1.4 if p[1] == "moteur" else 0.0) + (flow * 9.0 if p[1] == "alter" and c.running else 0.0)
			for k in 3: b.draw_line(o, o + Vector2.from_angle(a + k * TAU / 3) * 20, UI.ACC if absf(i_) > 0.3 else ink, 5.0, true)
			b.draw_circle(o, 5, ink)
		"r", "ntc", "pot_h", "pot_b", "bobine", "isolant", "ecu":
			var q := PackedVector2Array([o - d * 26])
			if p[1] == "bobine":
				for k in 25: q.append(o + d * (k / 24.0 * 44.0 - 22.0) - n * absf(sin(k / 24.0 * PI * 4.0)) * 14.0)
			elif p[1] == "ecu": pass
			else: for k in 8: q.append(o + d * (k * 5.6 - 19.6) + n * (11.0 if k % 2 == 0 else -11.0))
			q.append(o + d * 26)
			if p[1] == "ecu":
				b.draw_style_box(UI.box(Color(0.12, 0.14, 0.17), 5, ink), Rect2(o - Vector2(27, 27), Vector2(54, 54)))
				for k in 4: b.draw_line(o + Vector2(-15 + k * 10, -14), o + Vector2(-15 + k * 10, 14), Color(0.4, 0.8, 0.5), 2.0)
			else: b.draw_polyline(q, ink if p[1] != "isolant" else Color(ink, 0.45), 3.0, true)
			if p[1] == "ntc": b.draw_line(o - d * 20 - n * 20, o + d * 20 + n * 20, ink, 2.0, true)
		"masse":
			b.draw_line(o - d * 26, o + d * 26, Color(0.45, 0.72, 0.45), 9.0, true)
			for k in 6: b.draw_line(o + d * (k * 9 - 24) - n * 5, o + d * (k * 9 - 18) + n * 5, Color(0.2, 0.4, 0.2), 2.0, true)
		_: b.draw_line(o - d * 26, o + d * 26, Color(0.85, 0.5, 0.2), 6.0, true)
	if sel == p[0]: b.draw_arc(o, 38, 0, TAU, 48, UI.ACC, 2.0, true)

func _board_input(e: InputEvent) -> void:
	if not e is InputEventMouseButton or not e.pressed or not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return
	for k in c.lesson.nodes:
		if _pos(k).distance_to(e.position) < 17.0:
			probe["r" if e.button_index == MOUSE_BUTTON_LEFT else "n"] = k
			if func_ == "A": func_ = "V"
			count += 1
			_side()
			return
	for p in c.lesson.parts:
		if (_spot(p)[0] as Vector2).distance_to(e.position) < 34.0:
			if p[1] == "inter" and e.button_index == MOUSE_BUTTON_LEFT and not c.unplugged.has(p[0]):
				c.state[p[0]] = not c.state[p[0]]
				c.solve()
			sel = p[0]
			_side()
			return

func _process(dt: float) -> void:
	flow += dt
	board.queue_redraw()
	if is_instance_valid(meter): meter.queue_redraw()

func back() -> void: Game.go(Game.home())
