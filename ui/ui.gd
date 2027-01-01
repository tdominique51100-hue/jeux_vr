class_name UI
extends RefCounted
## Fabrique de contrôles : une seule apparence pour tout le jeu.
const BG := Color(0.055, 0.063, 0.075, 0.90)
const PANEL := Color(0.085, 0.095, 0.11, 0.94)
const LINE := Color(1, 1, 1, 0.09)
const TXT := Color(0.93, 0.94, 0.95)
const DIM := Color(0.62, 0.66, 0.70)
const ACC := Color(1.0, 0.63, 0.12)
const OK := Color(0.36, 0.80, 0.50)
const WARN := Color(1.0, 0.76, 0.22)
const BAD := Color(1.0, 0.36, 0.30)
const MARGIN := 44

static func box(c: Color, r := 8, border := Color.TRANSPARENT, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(1)
	return s

static func make_theme() -> Theme:
	var t := Theme.new()
	var f: Font = load("res://assets/fonts/BarlowCondensed-Medium.ttf")
	var fb: Font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	t.default_font = f
	t.default_font_size = 21
	t.set_font("font", "Button", fb)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var c: Color = {"normal": Color(0.17, 0.19, 0.22, 0.96), "hover": Color(0.21, 0.235, 0.27, 0.98), "pressed": ACC, "disabled": Color(0.12, 0.13, 0.15, 0.8), "focus": Color.TRANSPARENT}[st]
		t.set_stylebox(st, "Button", box(c, 7, LINE if st != "focus" else Color.TRANSPARENT, 10))
	t.set_color("font_color", "Button", TXT)
	t.set_color("font_pressed_color", "Button", Color(0.08, 0.07, 0.05))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.52))
	t.set_color("font_color", "Label", TXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 10, LINE, 14))
	t.set_stylebox("slider", "HSlider", box(Color(1, 1, 1, 0.14), 4, Color.TRANSPARENT, 4))
	t.set_stylebox("grabber_area", "HSlider", box(ACC, 4, Color.TRANSPARENT, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACC, 4, Color.TRANSPARENT, 4))
	t.set_stylebox("normal", "LineEdit", box(Color(0.13, 0.145, 0.165), 7, LINE, 10))
	t.set_stylebox("scroll", "VScrollBar", box(Color.TRANSPARENT, 3, Color.TRANSPARENT, 2))
	t.set_stylebox("grabber", "VScrollBar", box(Color(1, 1, 1, 0.22), 3, Color.TRANSPARENT, 2))
	return t

static func label(txt: String, size := 21, color := TXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func title(txt: String, size := 30) -> Label:
	var l := label(txt, size)
	l.add_theme_font_override("font", load("res://assets/fonts/BarlowCondensed-SemiBold.ttf"))
	return l

static func button(txt: String, cb: Callable, primary := false, h := 52) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, h)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.clip_text = false
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	if primary:
		b.add_theme_stylebox_override("normal", box(ACC, 7))
		b.add_theme_stylebox_override("hover", box(ACC.lightened(0.12), 7))
		b.add_theme_stylebox_override("pressed", box(ACC.darkened(0.15), 7))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(k, Color(0.09, 0.07, 0.04))
	if cb.is_valid(): b.pressed.connect(cb)
	return b

## Bouton à deux lignes : nom et prix, puis explication.
static func two_lines(b: Button, name: String, note: String, price: String, on: bool) -> void:
	var dark := Color(0.09, 0.07, 0.04)
	var v := vbox(-1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var h := row(name, price, dark if on else TXT, 22)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(h.get_child(0) as Label).add_theme_color_override("font_color", dark if on else TXT)
	h.get_child(0).size_flags_stretch_ratio = 2.6
	v.add_child(h)
	v.add_child(label(note, 18, Color(0.25, 0.18, 0.06) if on else DIM))
	b.add_child(place(v, [0, 0, 1, 1], [14, 0, -14, 0]))

static func toggle(txt: String, on: bool, cb: Callable, h := 46) -> Button:
	var b := button(txt, Callable(), false, h)
	b.toggle_mode = true
	b.button_pressed = on
	if cb.is_valid(): b.toggled.connect(cb)
	return b

static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v

static func hbox(sep := 8) -> HBoxContainer:
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v

static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# un doigt posé bouge toujours un peu : en dessous, c'est un appui et non un défilement
	s.scroll_deadzone = 24
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s

static func slider(txt: String, lo: float, hi: float, step: float, val: float, fmt: Callable, cb: Callable) -> VBoxContainer:
	var v := vbox(0)
	var l := label("", 20)
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step; s.value = val
	s.custom_minimum_size = Vector2(0, 34)
	l.text = "%s : %s" % [txt, fmt.call(val)]
	s.value_changed.connect(func(x):
		l.text = "%s : %s" % [txt, fmt.call(x)]
		cb.call(x))
	v.add_child(l); v.add_child(s)
	return v

## Ligne libellé / valeur.
static func row(a: String, b: String, color := TXT, size := 19) -> HBoxContainer:
	var h := hbox(8)
	var l := label(a, size, DIM, true)
	var r := label(b, size, color, true)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l); h.add_child(r)
	return h

static func state_color(s: int) -> Color: return [OK, WARN, BAD][s]

static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

## Place un contrôle par ancres : l, t, r, b en fractions, puis décalages en pixels.
static func place(c: Control, a: Array, o: Array) -> Control:
	c.anchor_left = a[0]; c.anchor_top = a[1]; c.anchor_right = a[2]; c.anchor_bottom = a[3]
	c.offset_left = o[0]; c.offset_top = o[1]; c.offset_right = o[2]; c.offset_bottom = o[3]
	return c

static func toast(parent: Control, txt: String, color := TXT, secs := 3.2) -> void:
	for c in parent.get_children():
		if c.has_meta("toast"): c.queue_free()
	var p := PanelContainer.new()
	p.set_meta("toast", true)
	p.add_theme_stylebox_override("panel", box(Color(0.05, 0.055, 0.065, 0.97), 8, color * Color(1, 1, 1, 0.6), 14))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(txt, 23, color, true)
	l.custom_minimum_size.x = 460
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	parent.add_child(p)
	var ax: float = parent.get_meta("toast_x", 0.5)
	place(p, [ax, 0, ax, 0], [-250, parent.get_meta("toast_y", 74.0), 250, parent.get_meta("toast_y", 74.0)])
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)

## Fenêtre centrale avec texte et boutons [texte, action, principal].
static func dialog(parent: Control, head: String, body: Control, buttons: Array, w := 620.0, h := 0.0) -> Control:
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.62)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(cc)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w, h)
	cc.add_child(p)
	var v := vbox(12)
	p.add_child(v)
	v.add_child(title(head, 28))
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var bh := hbox(10)
	for b in buttons:
		var bt := button(b[0], func():
			veil.queue_free()
			if (b[1] as Callable).is_valid(): b[1].call(), b.size() > 2 and b[2])
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(bt)
	if not buttons.is_empty(): v.add_child(bh)
	parent.add_child(veil)
	return veil

## Les boutons posés sur la vue 3D gardent leurs touchers pour eux.
static func solid(n: Node) -> void:
	for c in n.get_children(): if c is Button: c.mouse_filter = Control.MOUSE_FILTER_STOP

static func money(x: int) -> String:
	var s := str(absi(x))
	var o := ""
	while s.length() > 3:
		o = " " + s.right(3) + o
		s = s.left(s.length() - 3)
	return ("-" if x < 0 else "") + s + o + " €"

static func num(x: float, d := 1) -> String: return (("%." + str(d) + "f") % x).replace(".", ",")
