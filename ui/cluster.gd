class_name Cluster
extends Control
## Combiné de bord de l'édition PC : compte-tours, vitesse, G, pneus, températures, dégâts, pédales.
var sim: CarSim
var top := 8000.0
var red := 7000.0
var _n := 0.0
var _g: Array = []
var _hist: Array = []
var _t := 0.0
var inside := false          ## vue conducteur : les compteurs sont dans la voiture

func _init() -> void: mouse_filter = MOUSE_FILTER_IGNORE

func _process(dt: float) -> void:
	if sim == null: return
	_n = lerpf(_n, sim.eng.rpm, clampf(dt * 18.0, 0.0, 1.0))
	_t += dt
	if _t > 0.05:
		_t = 0.0
		_g.append(Vector2(sim.ay, sim.ax) / 9.81)
		_hist.append(Vector3(sim.throttle, sim.brake, sim.vx * 3.6))
		if _g.size() > 14: _g.pop_front()
		if _hist.size() > 150: _hist.pop_front()
	queue_redraw()

func _draw() -> void:
	if sim == null: return
	var f := get_theme_default_font()
	var fb: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	var lvl := int(Game.data.get("hud", 1))
	if lvl == 0 or lvl == 1 and inside: return
	# --- compte-tours
	var c := Vector2(size.x - 172, size.y - 160)
	var r := 138.0
	for k in 6: draw_circle(c, r + 14.0 - k * 2.0, Color(0.01, 0.012, 0.016, 0.16))
	draw_circle(c, r, Color(0.020, 0.024, 0.030, 0.90))
	draw_arc(c, r, 0, TAU, 96, Color(1, 1, 1, 0.22), 2.0, true)
	var a0 := deg_to_rad(135.0)
	var sw := deg_to_rad(270.0)
	var at := func(x: float) -> float: return a0 + sw * clampf(x / top, 0.0, 1.0)
	draw_arc(c, r - 12, a0, a0 + sw, 80, Color(1, 1, 1, 0.10), 10.0, true)
	draw_arc(c, r - 12, at.call(red), a0 + sw, 24, Color(UI.BAD, 0.85), 10.0, true)
	draw_arc(c, r - 12, a0, at.call(_n), 80, UI.BAD if _n > red * 0.97 else UI.ACC, 10.0, true)
	for i in int(top / 500.0) + 1:
		var d := Vector2.from_angle(at.call(i * 500.0))
		var big := i % 2 == 0
		draw_line(c + d * (r - 22), c + d * (r - (34 if big else 28)), Color(1, 1, 1, 0.9 if big else 0.4), 2.5 if big else 1.5, true)
		if big: draw_string(fb, c + d * (r - 48) + Vector2(-14, 7), str(i / 2), HORIZONTAL_ALIGNMENT_CENTER, 28, 20, UI.BAD if i * 500.0 >= red else UI.TXT)
	var nd := Vector2.from_angle(at.call(_n))
	draw_line(c + nd * 46.0, c + nd * (r - 16), Color(1.0, 0.30, 0.10), 4.0, true)
	draw_string(fb, c + Vector2(-60, 26), str(int(absf(sim.kmh()))), HORIZONTAL_ALIGNMENT_CENTER, 120, 62, Color.WHITE)
	draw_string(f, c + Vector2(-60, 46), "km/h", HORIZONTAL_ALIGNMENT_CENTER, 120, 17, UI.DIM)
	var g := "N" if sim.gear == 0 else ("R" if sim.gear < 0 else ("D" if sim.eng.spec.is_ev() else str(sim.gear)))
	draw_string(fb, c + Vector2(-40, 100), "HS" if sim.gear_broken else g, HORIZONTAL_ALIGNMENT_CENTER, 80, 46, UI.BAD if sim.gear_broken else (UI.BAD if _n > red * 0.95 else UI.ACC))
	# témoins
	var w := []
	if sim.eng.t_cool > 112.0: w.append(["TEMP", UI.BAD])
	if sim.eng.oil_bar < 0.8 and sim.eng.rpm > 500.0: w.append(["HUILE", UI.BAD])
	if sim.eng.boost_bar > 0.1: w.append(["%s bar" % UI.num(sim.eng.boost_bar), Pc.ACC2])
	if not sim.eng.faults.is_empty(): w.append(["MOTEUR", UI.WARN])
	if sim.hand: w.append(["FREIN À MAIN", UI.BAD])
	for i in w.size(): draw_string(fb, Vector2(c.x - r - 20, c.y - r - 12 - i * 24), w[i][0], HORIZONTAL_ALIGNMENT_RIGHT, r * 2.0, 20, w[i][1])
	if lvl < 2: return
	# --- G et pneus
	var q := Vector2(size.x - 402, size.y - 98)
	draw_circle(q, 66, Color(0.020, 0.024, 0.030, 0.82))
	for k in [22.0, 44.0]: draw_arc(q, k, 0, TAU, 40, Color(1, 1, 1, 0.16), 1.0, true)
	draw_line(q - Vector2(60, 0), q + Vector2(60, 0), Color(1, 1, 1, 0.12)); draw_line(q - Vector2(0, 60), q + Vector2(0, 60), Color(1, 1, 1, 0.12))
	for i in _g.size(): draw_circle(q + (Vector2(_g[i].x, _g[i].y) * 44.0).limit_length(62.0), 2.0 + i * 0.3, Color(UI.ACC, float(i) / _g.size()))
	draw_string(f, q + Vector2(-66, 84), "%s g" % UI.num(Vector2(sim.ax, sim.ay).length() / 9.81), HORIZONTAL_ALIGNMENT_CENTER, 132, 18, UI.TXT)
	# --- dégâts et adhérence, vue de dessus
	var o := Vector2(size.x - 530, size.y - 98)
	draw_style_box(UI.box(Color(0.020, 0.024, 0.030, 0.82), 12), Rect2(o - Vector2(52, 70), Vector2(104, 160)))
	var dc := func(k: float) -> Color: return Color(0.32, 0.36, 0.41).lerp(UI.WARN, clampf(k * 2.0, 0.0, 1.0)).lerp(UI.BAD, clampf(k * 2.0 - 1.0, 0.0, 1.0))
	draw_style_box(UI.box(dc.call(sim.hurt.avant), 9), Rect2(o + Vector2(-20, -52), Vector2(40, 30)))
	draw_style_box(UI.box(dc.call(sim.hurt.arriere), 9), Rect2(o + Vector2(-20, 26), Vector2(40, 26)))
	draw_style_box(UI.box(dc.call(sim.hurt.gauche), 3), Rect2(o + Vector2(-20, -20), Vector2(9, 44)))
	draw_style_box(UI.box(dc.call(sim.hurt.droite), 3), Rect2(o + Vector2(11, -20), Vector2(9, 44)))
	if sim.hurt.has("toit"): draw_style_box(UI.box(dc.call(sim.hurt.toit), 4), Rect2(o + Vector2(-6, -14), Vector2(14, 32)))
	for i in 4:
		var s := absf(sim.slip_f if i < 2 else sim.slip_r)
		draw_style_box(UI.box(Color(0.25, 0.75, 0.42).lerp(UI.BAD, clampf(s * 4.0 - 0.3, 0.0, 1.0)), 3), Rect2(o + Vector2(-34 if i % 2 == 0 else 24, -46 if i < 2 else 26), Vector2(10, 24)))
	draw_string(f, o + Vector2(-52, 84), "état %d %%" % ((1.0 - Crash.total(sim)) * 100.0), HORIZONTAL_ALIGNMENT_CENTER, 104, 17, UI.DIM)
	# --- pédales en déroulé
	var h := Rect2(24, size.y - 150, 300, 92)
	draw_style_box(UI.box(Color(0.020, 0.024, 0.030, 0.74), 10), h)
	for k in 2:
		var p := PackedVector2Array()
		for i in _hist.size(): p.append(Vector2(h.position.x + 8 + i * (h.size.x - 16) / 150.0, h.end.y - 8 - (_hist[i][k] as float) * (h.size.y - 16)))
		if p.size() > 1: draw_polyline(p, [UI.OK, UI.BAD][k], 2.0, true)
	draw_string(f, h.position + Vector2(10, -6), "gaz et frein    eau %d °C    huile %s bar" % [sim.eng.t_cool, UI.num(sim.eng.oil_bar)], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.TXT)
