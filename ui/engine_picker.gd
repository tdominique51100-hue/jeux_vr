class_name EnginePicker
extends RefCounted
## Fenêtre de choix d'un moteur, filtrable.
const FILTERS := ["Tous", "Essence", "Diesel", "Turbo", "4 et moins", "5 et 6", "8 et plus", "Original"]

static func match_filter(s: EngineSpec, f: String) -> bool:
	match f:
		"Essence": return s.fuel == "E"
		"Diesel": return s.is_diesel()
		"Turbo": return s.is_boosted()
		"4 et moins": return s.cyl <= 4 and not s.is_ev() and not s.is_rotary()
		"5 et 6": return s.cyl in [5, 6]
		"8 et plus": return s.cyl >= 8
		"Original": return s.is_ev() or s.is_rotary() or s.layout in ["F", "W"] or s.assist_kw > 0.0 or s.cooling == "air"
	return true

static func open(parent: Control, cb: Callable) -> Control:
	var body := UI.vbox(8)
	var list := GridContainer.new()
	list.columns = 3
	list.add_theme_constant_override("h_separation", 8)
	list.add_theme_constant_override("v_separation", 8)
	var veil: Array = [null]
	var fill := func(f: String):
		UI.clear(list)
		for s in EngineDB.all():
			if not match_filter(s, f): continue
			var b := UI.button("%s\n%s · %d ch · %d Nm\n%s" % [s.full_name(), s.layout_name(), s.hp, s.nm, s.car], func():
				veil[0].queue_free()
				cb.call(s.id), false, 96)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.add_theme_font_size_override("font_size", 19)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_child(b)
	var fl := UI.hbox(6)
	var grp := ButtonGroup.new()
	for f in FILTERS:
		var b := UI.toggle(f, f == "Tous", func(on): if on: fill.call(f), 42)
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		fl.add_child(b)
	body.add_child(fl)
	var sc := UI.scroll(list)
	sc.custom_minimum_size = Vector2(0, 440)
	body.add_child(sc)
	fill.call("Tous")
	veil[0] = UI.dialog(parent, "Choisir un moteur (%d)" % EngineDB.all().size(), body, [["Fermer", Callable()]], 1080)
	return veil[0]
