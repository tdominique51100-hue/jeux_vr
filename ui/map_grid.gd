class_name MapGrid
extends Control
## Cartographie : charge en lignes, régime en colonnes. On sélectionne des cases, puis on les monte ou les baisse.
signal edited
var data: Array                ## tableau partagé avec la simulation
var rows := Tuning.NL
var red := 7000.0
var span := 15.0
var step := 0.5
var fmt := "%+.1f"
var axis := "charge %"
var sel := {}
var live := Vector2(-1, -1)    ## régime, charge du moteur en ce moment
var _from := -1

func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_CLICK

func _area() -> Rect2: return Rect2(44, 6, size.x - 48, size.y - 32)
func _cell(i: int) -> Rect2:
	var a := _area()
	var w := a.size.x / Tuning.NR
	var h := a.size.y / rows
	return Rect2(a.position + Vector2((i % Tuning.NR) * w, (rows - 1 - i / Tuning.NR) * h), Vector2(w, h)).grow(-1.5)

func at(p: Vector2) -> int:
	for i in data.size(): if _cell(i).grow(1.5).has_point(p): return i
	return -1

func _draw() -> void:
	var f := get_theme_default_font()
	for i in data.size():
		var r := _cell(i)
		var k := clampf(data[i] / span, -1.0, 1.0)
		var c := Color(0.13, 0.145, 0.17).lerp(Color(0.85, 0.36, 0.08) if k > 0.0 else Color(0.16, 0.42, 0.85), absf(k) * 0.9 + (0.12 if absf(k) > 0.001 else 0.0))
		draw_rect(r, c)
		if sel.has(i): draw_rect(r, Color(1, 1, 1, 0.95), false, 2.0)
		draw_string(f, r.position + Vector2(0, r.size.y * 0.5 + 6), "0" if absf(data[i]) < 0.01 else (fmt % data[i]).replace(".", ","), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, UI.TXT if absf(k) > 0.001 else UI.DIM)
	for i in Tuning.NR: draw_string(f, Vector2(_cell(i).position.x, size.y - 8), "%d" % (roundf(red * (i + 1) / Tuning.NR / 50.0) * 50.0), HORIZONTAL_ALIGNMENT_CENTER, _cell(i).size.x, 15, UI.DIM)
	if rows > 1: for j in rows: draw_string(f, Vector2(0, _cell(j * Tuning.NR).get_center().y + 5), "%d" % Tuning.LOADS[j], HORIZONTAL_ALIGNMENT_RIGHT, 36, 15, UI.DIM)
	if live.x > 0.0:
		var a := _area()
		var p := Vector2(a.position.x + a.size.x * (clampf(live.x / red * Tuning.NR, 0.5, Tuning.NR + 0.4) - 0.5) / Tuning.NR,
			a.end.y - a.size.y * (clampf(live.y / 20.0, 0.5, rows + 0.4) - 0.5) / rows if rows > 1 else a.get_center().y)
		draw_circle(p, 9.0, Color(0, 0, 0, 0.6)); draw_circle(p, 6.5, UI.OK)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed and not sel.is_empty(): nudge(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var i := at(e.position)
			if not e.shift_pressed: sel.clear()
			_from = i
			if i >= 0: sel[i] = true
		else: _from = -1
		queue_redraw()
	elif e is InputEventMouseMotion and _from >= 0:
		var i := at(e.position)
		if i < 0: return
		sel.clear()
		for y in range(mini(_from / Tuning.NR, i / Tuning.NR), maxi(_from / Tuning.NR, i / Tuning.NR) + 1):
			for x in range(mini(_from % Tuning.NR, i % Tuning.NR), maxi(_from % Tuning.NR, i % Tuning.NR) + 1): sel[y * Tuning.NR + x] = true
		queue_redraw()

func nudge(n: int) -> void:
	for i in (sel.keys() if not sel.is_empty() else range(data.size())): data[i] = clampf(data[i] + n * step, -span, span * (1.34 if span == 30.0 else 1.0))
	queue_redraw(); edited.emit()

func zero() -> void:
	for i in (sel.keys() if not sel.is_empty() else range(data.size())): data[i] = 0.0
	queue_redraw(); edited.emit()

## Adoucit les marches entre cases voisines.
func smooth() -> void:
	var o := data.duplicate()
	for i in (sel.keys() if not sel.is_empty() else range(data.size())):
		var s := 0.0
		var n := 0
		for d in [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]]:
			var x: int = i % Tuning.NR + d[0]
			var y: int = i / Tuning.NR + d[1]
			if x < 0 or y < 0 or x >= Tuning.NR or y >= rows: continue
			s += o[y * Tuning.NR + x]; n += 1
		data[i] = snappedf(s / n, step * 0.5)
	queue_redraw(); edited.emit()
