class_name CurveGraph
extends Control
## Courbes de puissance (ch) et de couple (Nm). series : [{pts, color_p, color_t, name}]
var series: Array = []
const C_P := Color("#d97706")
const C_T := Color("#3987e5")
var touch_x := -1.0      ## position du curseur de lecture

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(200, 180)

func _draw() -> void:
	draw_style_box(UI.box(Color(0.03, 0.035, 0.042, 0.92), 8, UI.LINE), Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	var xm := 1000.0
	var ym := 50.0
	for s in series:
		for p in s.pts:
			xm = maxf(xm, p.x)
			ym = maxf(ym, maxf(p.y, p.z))
	var st := 1000.0 if xm <= 12000 else 2000.0
	xm = ceilf(xm / st) * st
	var ys := pow(10.0, floorf(log(ym) / log(10.0)))
	if ym / ys < 2.5: ys *= 0.25
	elif ym / ys < 5.0: ys *= 0.5
	ym = ceilf(ym * 1.05 / ys) * ys
	var r := Rect2(54, 34, size.x - 72, size.y - 66)
	var y := 0.0
	while y <= ym + 0.1:
		var py := r.end.y - r.size.y * y / ym
		draw_line(Vector2(r.position.x, py), Vector2(r.end.x, py), Color(1, 1, 1, 0.08), 1.0)
		draw_string(font, Vector2(4, py + 6), str(int(y)), HORIZONTAL_ALIGNMENT_RIGHT, 44, 16, UI.DIM)
		y += ys
	var x := 0.0
	while x <= xm + 0.1:
		var px := r.position.x + r.size.x * x / xm
		draw_line(Vector2(px, r.position.y), Vector2(px, r.end.y), Color(1, 1, 1, 0.05), 1.0)
		if int(x / st) % (2 if xm / st > 9 else 1) == 0: draw_string(font, Vector2(px - 24, r.end.y + 22), str(int(x)), HORIZONTAL_ALIGNMENT_CENTER, 48, 16, UI.DIM)
		x += st
	var lx := r.position.x
	for i in series.size():
		var s: Dictionary = series[i]
		var last := i == series.size() - 1
		var n: int = s.pts.size()
		for k in 2:
			var pl := PackedVector2Array()
			for j in n:
				var p: Vector3 = s.pts[j]
				pl.append(Vector2(r.position.x + r.size.x * p.x / xm, r.end.y - r.size.y * maxf(p.z if k == 0 else p.y, 0.0) / ym))
			if pl.size() > 1: draw_polyline(pl, s.color_p if k == 0 else s.color_t, 2.5 if last else 1.5, true)
		for k in 2:
			if s.name == "origine": continue
			var nm: String = ("Puissance (ch)" if k == 0 else "Couple (Nm)") + (" " + s.name if s.name != "" else "")
			draw_rect(Rect2(lx, 14, 14, 4), s.color_p if k == 0 else s.color_t)
			draw_string(font, Vector2(lx + 19, 22), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.TXT)
			lx += 32 + font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	if touch_x < r.position.x or touch_x > r.end.x or series.is_empty(): return
	var s: Dictionary = series[series.size() - 1]
	var best := Vector3.ZERO
	for p in s.pts:
		if absf(p.x / xm * r.size.x + r.position.x - touch_x) < absf(best.x / xm * r.size.x + r.position.x - touch_x): best = p
	var bx := r.position.x + r.size.x * best.x / xm
	draw_line(Vector2(bx, r.position.y), Vector2(bx, r.end.y), Color(1, 1, 1, 0.45), 1.0)
	for k in 2: draw_circle(Vector2(bx, r.end.y - r.size.y * (best.z if k == 0 else best.y) / ym), 5.0, s.color_p if k == 0 else s.color_t)
	var tx := "%d tr/min : %d ch, %d Nm" % [best.x, best.z, best.y]
	var w := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 20.0
	var ox := clampf(bx - w * 0.5, r.position.x, r.end.x - w)
	draw_style_box(UI.box(Color(0.12, 0.135, 0.155, 0.97), 6, UI.LINE), Rect2(ox, r.position.y + 4, w, 30))
	draw_string(font, Vector2(ox + 10, r.position.y + 25), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.TXT)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and not e.pressed: return
	if e is InputEventMouse:
		touch_x = e.position.x
		queue_redraw()
