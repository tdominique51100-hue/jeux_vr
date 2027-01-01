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
	if Gfx.on: _pc(v, d)
	else: v.add_child(UI.slider("Qualité d'image", 0, 2, 1, d.quality, func(x): return ["Fluide", "Équilibrée", "Maximale"][int(x)], func(x): d.quality = int(x); Game.apply_settings()))
	if not Gfx.on: v.add_child(UI.toggle("Direction en inclinant le téléphone", d.tilt, func(on): d.tilt = on))
	v.add_child(UI.toggle("Boîte automatique", d.auto, func(on): d.auto = on))
	v.add_child(UI.toggle("Aides à la conduite (antipatinage, stabilité)", d.tc, func(on): d.tc = on))
	v.add_child(UI.button("Effacer la campagne", func():
		UI.dialog(self, "Effacer la campagne ?", UI.label("L'argent, la réputation, les outils et les missions réussies seront perdus.", 21, UI.TXT, true),
			[["Garder", Callable()], ["Effacer", func():
				var def: Dictionary = Game.defaults()
				for k in ["money", "rep", "done", "tools", "free_jobs", "cars", "ads", "day", "briefs", "lessons"]: d[k] = def[k]
				Game.save()
				UI.toast(self, "Campagne effacée.")]])))
	v.add_child(UI.button("Crédits et licences", func():
		var l := UI.label(FileAccess.get_file_as_string("res://assets/CREDITS.md").replace("## ", "").replace("# ", ""), 18, UI.TXT, true)
		var sc := UI.scroll(l)
		sc.custom_minimum_size.y = 430
		UI.dialog(self, "Crédits", sc, [["Fermer", Callable(), true]], 900)))
	v.add_child(UI.label("Données moteur : valeurs constructeur publiées. Marques citées à titre descriptif, sans affiliation.", 17, UI.DIM, true))
	v.add_child(UI.button("Retour", back, true))

func _pc(v: VBoxContainer, d: Dictionary) -> void:
	v.add_child(UI.slider("Qualité d'image", 0, 3, 1, d.gfx, func(x): return ["Légère", "Équilibrée", "Haute", "Extrême"][int(x)], func(x): d.gfx = int(x); Game.apply_settings()))
	v.add_child(UI.slider("Résolution de rendu", 0.5, 2.0, 0.05, d.render_scale, _res, func(x): d.render_scale = x; Game.apply_settings()))
	v.add_child(UI.slider("Sensibilité de la souris", 0.2, 3.0, 0.1, d.mouse, func(x): return UI.num(x), func(x): d.mouse = x))
	v.add_child(UI.button("Partie libre : recevoir 500 000 €", func(): Game.data.money += 500000; Game.save(); UI.toast(self, "En caisse : %s" % UI.money(Game.data.money), UI.OK), false, 46))
	v.add_child(UI.toggle("Plein écran (F11)", d.fullscreen, func(on): d.fullscreen = on; Game.apply_settings()))
	v.add_child(UI.toggle("Synchronisation verticale", d.vsync, func(on): d.vsync = on; Game.apply_settings()))
	v.add_child(UI.toggle("Démontage boulon par boulon", d.real_bolts, func(on): d.real_bolts = on))
	if not Game.files_4k().is_empty():
		v.add_child(UI.toggle("Textures 4K (6 Go de mémoire vidéo conseillés)", d.tex4k, func(on): d.tex4k = on; Game.save(); UI.toast(self, "Pris en compte au prochain lancement du jeu.")))
	v.add_child(UI.toggle("Flou de mouvement", d.blur, func(on): d.blur = on))
	if SoftCar.available(): v.add_child(UI.toggle("Carrosserie souple en conduite (plus de calcul)", d.soft, func(on): d.soft = on))

## Taille réelle de l'image calculée, en points ; FSR 2 la complète sous 100 %, au-delà l'image est réduite et plus lisse.
func _res(x: float) -> String:
	var w := Vector2(get_window().size) * x
	return "%d %%, soit %d × %d%s" % [roundi(x * 100), w.x, w.y, " avec FSR 2" if x < 0.99 else (" suréchantillonné" if x > 1.01 else "")]

func back() -> void:
	Game.save()
	Game.go("menu")
