class_name TunePanel
extends RefCounted
## Lignes de réglage communes à l'établi, au garage et au poste complet.
static var group := "Allumage"

## Version étroite : préparations toutes faites, choix de la famille, réglages de la famille.
static func compact(v: Control, s: EngineSpec, t: Dictionary, changed: Callable) -> void:
	var gs := Tuning.groups(s)
	if not group in gs: group = gs[0]
	var rows := UI.vbox(9)
	v.add_child(Pc.pick("Préparation", ["Choisir"] + Tuning.PRESETS, "Choisir", func(n):
		if n == "Choisir": return
		apply(t, Tuning.preset(s, n))
		changed.call()
		rows_for(rows, s, t, group, changed)))
	v.add_child(Pc.pick("Famille", gs, group, func(g): group = g; rows_for(rows, s, t, g, changed)))
	v.add_child(rows)
	rows_for(rows, s, t, group, changed)

## Recopie un réglage dans le dictionnaire partagé avec la simulation.
static func apply(t: Dictionary, src: Dictionary) -> void:
	var c: float = t.get("cooling", 1.0)
	t.merge(src.duplicate(true), true)
	t.cooling = c

static func rows_for(v: Control, s: EngineSpec, t: Dictionary, g: String, changed: Callable) -> void:
	UI.clear(v)
	var late := []
	var show := func(): for c in late: c.visible = s.is_boosted() or t.turbo_kit > 0.0
	for k in Tuning.list(s, g):
		var r := row(s, t, k, func(): show.call(); changed.call())
		v.add_child(r)
		if k in Tuning.NEED_KIT: late.append(r)
	show.call()

static func row(s: EngineSpec, t: Dictionary, k: String, changed: Callable) -> Control:
	var d: Array = Tuning.T[k]
	var v := UI.vbox(1)
	var h := UI.hbox(6)
	var a := UI.label(d[1], 20)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.clip_text = true
	var b := UI.label("", 20)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	var z := UI.button("↺", Callable(), false, 28)
	z.tooltip_text = "Valeur d'origine : " + Tuning.text(s, k, d[5])
	h.add_child(a); h.add_child(b); h.add_child(z)
	v.add_child(h)
	var show := func():
		var on := Tuning.changed(t, k)
		b.text = Tuning.text(s, k, t[k])
		b.add_theme_color_override("font_color", UI.ACC if on else UI.DIM)
		z.modulate.a = 1.0 if on else 0.0
		z.disabled = not on
	var put := func(x):
		t[k] = x
		show.call()
		changed.call()
	if d[6] == "bool":
		var c := UI.toggle("Monté" if t[k] else "Non monté", t[k], Callable(), 38)
		c.toggled.connect(func(on): c.text = "Monté" if on else "Non monté"; put.call(on))
		z.pressed.connect(func(): c.button_pressed = false)
		v.add_child(c)
	elif "|" in d[6]:
		var o := OptionButton.new()
		o.custom_minimum_size.y = 38
		for n in (d[6] as String).split("|"): o.add_item(n)
		var idx := func(x: float) -> int: return Tuning.OCT.find(x) if k == "octane" else int(round((x - d[2]) / d[4]))
		o.select(maxi(idx.call(t[k]), 0))
		o.item_selected.connect(func(i): put.call(Tuning.OCT[i] if k == "octane" else d[2] + d[4] * i))
		z.pressed.connect(func(): o.select(idx.call(d[5])); put.call(d[5]))
		v.add_child(o)
	else:
		var sl := HSlider.new()
		sl.min_value = d[2]; sl.max_value = d[3]; sl.step = d[4]; sl.value = t[k]
		sl.custom_minimum_size = Vector2(0, 28)
		sl.value_changed.connect(func(x): put.call(x))
		z.pressed.connect(func(): sl.value = d[5])
		# repère de la valeur d'origine
		var mk := ColorRect.new()
		mk.color = Color(1, 1, 1, 0.45)
		mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f: float = (d[5] - d[2]) / (d[3] - d[2])
		sl.add_child(UI.place(mk, [f, 0, f, 0], [7.0 - 16.0 * f, 0, 9.0 - 16.0 * f, 6]))
		v.add_child(sl)
	var n := UI.label(d[9], 16, UI.DIM, true)
	v.add_child(n)
	show.call()
	return v
