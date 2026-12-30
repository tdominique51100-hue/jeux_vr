class_name Pc
extends RefCounted
## Éléments d'interface des écrans de métier : bandeau, cartes, puces, jauges horizontales.
const INK := Color(0.030, 0.034, 0.041)
const ACC2 := Color(0.24, 0.62, 1.0)

## Marge latérale : plus large sur téléphone, pour l'encoche et les coins arrondis.
static func edge() -> int: return 26 if Gfx.on else UI.MARGIN

## Colonne à gauche ou à droite, sous le bandeau. Sur téléphone, pas de ligne d'aide en bas : elle descend plus loin.
static func column(s: Control, right: bool, w: int, sep := 8) -> VBoxContainer:
	var m := edge() - 6
	return panel(s, [float(right), 0, float(right), 1], [-m - w if right else m, 78 if Gfx.on else 72, -m if right else m + w, -44 if Gfx.on else -14], sep)

## Bandeau supérieur : retour, titre, caisse. Rend la boîte où ajouter des boutons.
static func header(s: Control, title: String, back: Callable, money := true) -> HBoxContainer:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", _bar())
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	s.add_child(UI.place(bar, [0, 0, 1, 0], [0, 0, 0, 62]))
	var h := UI.hbox(14)
	bar.add_child(UI.place(h, [0, 0, 1, 1], [edge(), 9, -edge(), -9]))
	h.add_child(UI.button("‹  Retour", back, false, 44))
	var t := UI.title(title, 30)
	h.add_child(t)
	if money:
		var m := UI.title("", 26)
		m.name = "caisse"
		m.size_flags_horizontal = Control.SIZE_SHRINK_END
		h.add_child(m)
		_money(m)
	return h

static func _money(m: Label) -> void:
	m.text = "Jour %d    %s" % [Game.data.day, UI.money(Game.data.money)]
	m.add_theme_color_override("font_color", UI.OK if Game.data.money >= 0 else UI.BAD)

static func refresh(s: Control) -> void:
	var m := s.find_child("caisse", true, false)
	if m: _money(m)

static func _bar() -> StyleBoxFlat:
	var b := UI.box(Color(0.035, 0.040, 0.048, 0.94), 0)
	b.border_width_bottom = 2
	b.border_color = UI.ACC
	b.shadow_color = Color(0, 0, 0, 0.5)
	b.shadow_size = 12
	return b

static func back_panel(s: Control) -> void:
	var g := TextureRect.new()
	var t := GradientTexture2D.new()
	var c := Gradient.new()
	c.set_color(0, Color(0.075, 0.085, 0.10)); c.set_color(1, INK)
	t.gradient = c
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.45, 0.25); t.fill_to = Vector2(1.1, 1.0)
	g.texture = t
	g.stretch_mode = TextureRect.STRETCH_SCALE
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.add_child(g)

static func panel(s: Control, a: Array, o: Array, sep := 8) -> VBoxContainer:
	var p := PanelContainer.new()
	var b := UI.box(Color(0.055, 0.062, 0.074, 0.93), 10, UI.LINE, 16)
	b.shadow_color = Color(0, 0, 0, 0.45)
	b.shadow_size = 14
	p.add_theme_stylebox_override("panel", b)
	s.add_child(UI.place(p, a, o))
	var v := UI.vbox(sep)
	p.add_child(v)
	return v

static func head(txt: String) -> Label:
	var l := UI.title(txt.to_upper(), 17)
	l.add_theme_color_override("font_color", UI.ACC)
	return l

static func pick(txt: String, keys: Array, cur: String, cb: Callable) -> Control:
	var h := UI.hbox(8)
	var l := UI.label(txt, 19, UI.DIM)
	l.size_flags_stretch_ratio = 0.8
	h.add_child(l)
	var o := OptionButton.new()
	o.custom_minimum_size.y = 38 if Gfx.on else 48
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in keys: o.add_item(k)
	o.select(maxi(keys.find(cur), 0))
	o.item_selected.connect(func(i): cb.call(keys[i]))
	h.add_child(o)
	return h

## Barre de valeur 0 à 1 avec libellé.
static func bar(txt: String, k: float, val: String, good := true) -> Control:
	var v := UI.vbox(1)
	v.add_child(UI.row(txt, val, UI.TXT, 18))
	var p := ProgressBar.new()
	p.show_percentage = false
	p.max_value = 1.0
	p.value = clampf(k, 0.0, 1.0)
	p.custom_minimum_size.y = 7
	var c := UI.OK if (k > 0.6) == good or not good and k < 0.4 else (UI.WARN if k > 0.3 else UI.BAD)
	p.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.09), 3, Color.TRANSPARENT, 0))
	p.add_theme_stylebox_override("fill", UI.box(c, 3, Color.TRANSPARENT, 0))
	v.add_child(p)
	return v

## Aide clavier et souris, sans objet sur téléphone.
static func hint(s: Control, txt: String) -> Label:
	var l := UI.label(txt, 18, Color(1, 1, 1, 0.62))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 5)
	s.add_child(UI.place(l, [0, 1, 1, 1], [26, -34, -26, -8]))
	l.visible = Gfx.on
	return l

static func tabs(names: Array, cur: String, cb: Callable) -> HBoxContainer:
	var h := UI.hbox(5)
	var g := ButtonGroup.new()
	for n in names:
		var b := UI.toggle(n, n == cur, func(on): if on: cb.call(n), 40 if Gfx.on else 48)
		b.button_group = g
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 19)
		h.add_child(b)
	return h
