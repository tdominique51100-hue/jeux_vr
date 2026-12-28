extends Control
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(0.055, 0.063, 0.075), 0))
	p.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(p)
	var v := UI.vbox(12)
	add_child(UI.place(v, [0.5, 0, 0.5, 1], [-330, 30, 330, -20]))
	v.add_child(UI.title("Réglages", 40))
	var d := Game.data
	v.add_child(UI.slider("Volume", 0, 1, 0.05, d.volume, func(x): return "%d %%" % (x * 100), func(x): d.volume = x; Game.apply_settings()))
	v.add_child(UI.slider("Qualité d'image", 0, 2, 1, d.quality, func(x): return ["Fluide", "Équilibrée", "Maximale"][int(x)], func(x): d.quality = int(x); Game.apply_settings()))
	v.add_child(UI.toggle("Direction en inclinant le téléphone", d.tilt, func(on): d.tilt = on))
	v.add_child(UI.toggle("Boîte automatique", d.auto, func(on): d.auto = on))
	v.add_child(UI.toggle("Aides à la conduite (antipatinage, stabilité)", d.tc, func(on): d.tc = on))
	v.add_child(UI.button("Effacer la campagne", func():
		UI.dialog(self, "Effacer la campagne ?", UI.label("L'argent, la réputation, les outils et les missions réussies seront perdus.", 21, UI.TXT, true),
			[["Garder", Callable()], ["Effacer", func():
				var def: Dictionary = Game.defaults()
				for k in ["money", "rep", "done", "tools", "free_jobs"]: d[k] = def[k]
				Game.save()
				UI.toast(self, "Campagne effacée.")]])))
	v.add_child(UI.button("Crédits et licences", func():
		var l := UI.label(FileAccess.get_file_as_string("res://assets/CREDITS.md").replace("## ", "").replace("# ", ""), 18, UI.TXT, true)
		var sc := UI.scroll(l)
		sc.custom_minimum_size.y = 430
		UI.dialog(self, "Crédits", sc, [["Fermer", Callable(), true]], 900)))
	v.add_child(UI.label("Données moteur : valeurs constructeur publiées. Marques citées à titre descriptif, sans affiliation.", 17, UI.DIM, true))
	v.add_child(UI.button("Retour", back, true))

func back() -> void:
	Game.save()
	Game.go("menu")
