class_name CityMap
extends Control
## Grand plan de Reims : glisser, zoomer, toucher une rue ou choisir un lieu pour lancer l'itinéraire.
var t: Town
var zoom := 0.16
var at := Vector2.ZERO        ## point du plan au centre
var ink: Control
var top: Control
var _fing := {}
var _moved := 0.0
var _drawn := 0.0
static var _lines := {}

func _init(o: Town) -> void: t = o

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	at = Ville.plan(t.d.sim.pos)
	if _lines.is_empty():
		var v := t.v
		for k in Town.INK: _lines[k] = PackedVector2Array()
		var acc := {}
		for k in Town.INK: acc[k] = []
		for e in v.edges():
			var a: Array = acc[v.kind(e)]
			for i in range(v.start[e] + 1, v.start[e + 1]): a.append(v.pts[i - 1]); a.append(v.pts[i])
		for k in acc: _lines[k] = PackedVector2Array(acc[k])
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.068, 0.088)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(UI.place(bg, [0, 0, 1, 1], [0, 0, 0, 0]))
	ink = Control.new()
	ink.mouse_filter = MOUSE_FILTER_IGNORE
	ink.draw.connect(_draw_ink)
	add_child(ink)
	top = Control.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.draw.connect(_draw_top)
	add_child(UI.place(top, [0, 0, 1, 1], [0, 0, 0, 0]))
	var p := PanelContainer.new()
	add_child(UI.place(p, [0, 0, 0, 1], [UI.MARGIN, 14, UI.MARGIN + 330, -14]))
	var b := UI.vbox(6)
	p.add_child(b)
	b.add_child(UI.title("Plan de Reims", 30))
	b.add_child(UI.label("Touche une rue ou choisis un lieu.", 19, UI.DIM, true))
	var l := UI.vbox(6)
	for x in t.v.head.dest:
		var q := Vector2(x[1], x[2])
		var bt := UI.button("%s   %s" % [x[0], Town._dist(q.distance_to(Ville.plan(t.d.sim.pos)))], func(): _go(x[0], q), false, 46)
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if Game.data.lieux.has(x[0]): bt.add_theme_color_override("font_color", UI.OK)
		l.add_child(bt)
	if t.perron:
		l.add_child(UI.label("Logements", 20, UI.DIM))
		for id: String in Foyer.LIEUX:
			var h: Dictionary = Foyer.LIEUX[id]
			var bt := UI.button("%s   %s" % [h.nom, "à toi" if Foyer.owned(id) else UI.money(h.prix)], func(): _go(h.nom, Perron.gate(id) + h.n * 5.0), false, 46)
			bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if Foyer.owned(id): bt.add_theme_color_override("font_color", UI.ACC)
			l.add_child(bt)
	var sc := UI.scroll(l)
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	b.add_child(sc)
	if not t.goal.is_empty(): b.add_child(UI.button("Arrêter l'itinéraire", func(): t.set_goal({}); t.close_map(), false, 46))
	b.add_child(UI.button("Fermer le plan", t.close_map, true, 50))
	var z := UI.vbox(8)
	add_child(UI.place(z, [1, 1, 1, 1], [-UI.MARGIN - 62, -150, -UI.MARGIN, -34]))
	z.add_child(UI.button("+", func(): _zoom(1.6, size * 0.5), false, 54))
	z.add_child(UI.button("−", func(): _zoom(0.625, size * 0.5), false, 54))
	var c := UI.label("© contributeurs OpenStreetMap (ODbL), Overture Maps, IGN, CSTB", 15, UI.DIM)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(UI.place(c, [1, 1, 1, 1], [-460, -26, -UI.MARGIN, -6]))
	_lay()

func _go(nm: String, q: Vector2) -> void:
	t.set_goal({"name": nm, "p": q})
	t.close_map()

func _mid() -> Vector2: return Vector2(size.x * 0.5 + 160.0, size.y * 0.5)

func _lay() -> void:
	at = at.clamp(Vector2(-4300, -4300), Vector2(4300, 4300))
	ink.position = _mid() - at * zoom
	ink.scale = Vector2(zoom, zoom)
	if absf(zoom / maxf(_drawn, 0.001) - 1.0) > 0.12: _drawn = zoom; ink.queue_redraw()
	top.queue_redraw()

func _draw_ink() -> void:
	for k in ["track", "service", "pedestrian", "living_street", "residential", "unclassified", "tertiary", "secondary", "primary", "trunk", "motorway"]:
		if zoom < 0.10 and k in ["track", "service", "pedestrian", "living_street"] or zoom < 0.25 and k == "service": continue
		var w: float = Town.INK[k][1] * clampf(zoom / 0.22, 0.35, 2.4)
		if (_lines[k] as PackedVector2Array).size() > 1: ink.draw_multiline(_lines[k], Color(Town.INK[k][0]).darkened(0.12), w / zoom if w > 1.1 else -1.0)
	if not t.way.is_empty(): ink.draw_polyline(t.way.line, Pc.ACC2, 6.0 / zoom)

func _draw_top() -> void:
	var f: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	var used: Array[Rect2] = []
	for x in t.v.head.dest:
		var p := (Vector2(x[1], x[2]) - at) * zoom + _mid()
		top.draw_circle(p, 7.0, Color.WHITE)
		top.draw_circle(p, 5.0, UI.OK if Game.data.lieux.has(x[0]) else UI.WARN)
		var r := Rect2(p + Vector2(9, -12), f.get_string_size(x[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20) + Vector2(4, 2))
		if zoom > 0.11 and not used.any(func(o): return o.intersects(r)):
			used.append(r)
			top.draw_string_outline(f, p + Vector2(11, 7), x[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.8))
			top.draw_string(f, p + Vector2(11, 7), x[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	if t.perron: for id: String in Foyer.LIEUX: Town.maison(top, (Foyer.LIEUX[id].q - at) * zoom + _mid(), 10.0, UI.ACC if Foyer.owned(id) else Color(0.75, 0.85, 1.0))
	Town._arrow(top, (Ville.plan(t.d.sim.pos) - at) * zoom + _mid(), t.d.sim.yaw, 12.0)

func _zoom(k: float, p: Vector2) -> void:
	var q := (p - _mid()) / zoom + at
	zoom = clampf(zoom * k, 0.07, 2.2)
	at = q - (p - _mid()) / zoom
	_lay()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed: _zoom(1.2, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed: _zoom(1.0 / 1.2, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: _moved = 0.0
			elif _moved < 14.0 and _fing.size() < 2: pick(e.position)
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT and _fing.size() < 2:
		_moved += e.relative.length()
		at -= e.relative / zoom
		_lay()

## Deux doigts : écarter pour zoomer.
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: _fing[e.index] = e.position
		else: _fing.erase(e.index)
	elif e is InputEventScreenDrag and _fing.has(e.index):
		var was := _fing.duplicate()
		_fing[e.index] = e.position
		if _fing.size() == 2:
			var a := was.values()
			var b := _fing.values()
			_moved = 99.0
			_zoom((b[0] as Vector2).distance_to(b[1]) / maxf((a[0] as Vector2).distance_to(a[1]), 1.0), (b[0] + b[1]) * 0.5)

func pick(p: Vector2) -> void:
	var q := (p - _mid()) / zoom + at
	var n := t.v.nearest(q, t.v.drivable, 120.0)
	if n.is_empty(): return
	var nm := t.v.name_(n.e)
	_go(nm if nm != "" else "Point choisi", n.p)
