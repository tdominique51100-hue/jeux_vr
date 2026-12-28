class_name TouchPad
extends Control
## Commande tactile indépendante, utilisable à plusieurs doigts.
## Mode « hold » : appui maintenu. Mode « slide » : pédale verticale à retour automatique.
signal pressed_changed(on: bool)
var mode := "hold"
var caption := ""
var color := UI.ACC
var value := 0.0
var key := KEY_NONE
var sticky := false        ## la pédale garde sa position au lâcher
var _finger := -1

func _init(m := "hold", cap := "", k := KEY_NONE, col := UI.ACC) -> void:
	mode = m; caption = cap; key = k; color = col
	mouse_filter = MOUSE_FILTER_STOP

func held() -> bool: return value > 0.02

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if e is InputEventScreenTouch:
		if e.pressed and _finger < 0 and get_global_rect().has_point(e.position) and not _covered():
			_finger = e.index
			_upd(e.position)
			pressed_changed.emit(true)
		elif not e.pressed and e.index == _finger:
			_finger = -1
			if not sticky: value = 0.0
			pressed_changed.emit(false)
			queue_redraw()
	elif e is InputEventScreenDrag and e.index == _finger: _upd(e.position)
	elif e is InputEventKey and e.keycode == key and key != KEY_NONE and not e.echo:
		value = 1.0 if e.pressed else 0.0
		pressed_changed.emit(e.pressed)
		queue_redraw()

## Une fenêtre ouverte par-dessus bloque les commandes.
func _covered() -> bool:
	return Game.current != null and Game.current.find_children("*", "ColorRect", false, false).any(func(c): return c.visible)

func _upd(p: Vector2) -> void:
	if mode == "hold": value = 1.0
	else: value = clampf(1.0 - (p.y - global_position.y - 14.0) / maxf(size.y - 28.0, 1.0), 0.0, 1.0)
	queue_redraw()

func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_PAUSED or w == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_finger = -1
		if not sticky: value = 0.0

func _draw() -> void:
	var on := value > 0.02
	var s := UI.box(Color(0.10, 0.115, 0.135, 0.82) if not (on and mode == "hold") else color, 12, Color(1, 1, 1, 0.20))
	draw_style_box(s, Rect2(Vector2.ZERO, size))
	if mode == "slide":
		var h := (size.y - 12.0) * value
		if h > 3.0: draw_style_box(UI.box(color, 8), Rect2(6, size.y - 6 - h, size.x - 12, h))
		for i in 4: draw_line(Vector2(14, size.y * (i + 1) / 5.0), Vector2(size.x - 14, size.y * (i + 1) / 5.0), Color(1, 1, 1, 0.16), 2.0)
	var f := get_theme_default_font()
	var fs := 22
	var w := f.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + 8 if mode == "hold" else size.y - 14), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.08, 0.07, 0.05) if on and mode == "hold" else UI.TXT)
