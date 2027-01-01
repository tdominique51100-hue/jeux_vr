class_name Immo
## Agence immobilière : annonces, achat comptant ou à crédit, revente. Fenêtres communes au menu, à la ville et au logement.

## Liste des logements. visit(id) ouvre la visite ou la maison ; go(id), facultatif, trace l'itinéraire.
static func board(parent: Control, visit: Callable, go := Callable(), done := Callable()) -> Control:
	var list := UI.vbox(8)
	var sc := UI.scroll(list)
	sc.custom_minimum_size.y = 620
	var box := [null]
	for id: String in Foyer.LIEUX:
		var l: Dictionary = Foyer.LIEUX[id]
		var mine := Foyer.owned(id)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.box(Color(0.14, 0.155, 0.18, 0.96), 8, UI.ACC if mine else Color(1, 1, 1, 0.08), 12))
		var h := UI.hbox(14)
		p.add_child(h)
		var im := TextureRect.new()
		im.custom_minimum_size = Vector2(190, 120)
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var f := "res://assets/pc/chez/rue_%s.jpg" % id
		if ResourceLoader.exists(f): im.texture = load(f)
		h.add_child(im)
		var v := UI.vbox(1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UI.title(l.nom, 26))
		v.add_child(UI.label("%s   %d m²   %d pièces   garage %d place%s" % [l.rue, Foyer.plan_of(id).m2, Foyer.plan_of(id).pieces.size() - 1, Foyer.places(id), "s" if Foyer.places(id) > 1 else ""], 18, UI.DIM))
		v.add_child(UI.label(l.texte, 18, UI.TXT, true))
		v.add_child(UI.label("À toi" + ("   reste à rembourser %s" % UI.money(roundi(Game.data.homes[id].reste)) if mine and Game.data.homes[id].reste > 0 else "") if mine else UI.money(l.prix), 22, UI.ACC if mine else UI.OK))
		var b := UI.vbox(6)
		b.custom_minimum_size.x = 150
		b.add_child(UI.button("Entrer" if mine else "Visiter", func(): box[0].queue_free(); visit.call(id), mine, 44))
		if not mine: b.add_child(UI.button("Acheter", func(): offer(parent, id, func(): box[0].queue_free(); visit.call(id)), false, 44))
		if go.is_valid(): b.add_child(UI.button("Y aller", func(): box[0].queue_free(); go.call(id), false, 44))
		h.add_child(b)
		list.add_child(p)
	box[0] = UI.dialog(parent, "Se loger à Reims   %s en caisse" % UI.money(Game.data.money), sc, [["Fermer", done]], 1160)
	return box[0]

## Acte d'achat : comptant ou un dixième de mise de départ.
static func offer(parent: Control, id: String, then: Callable, cancel := Callable()) -> Control:
	var l: Dictionary = Foyer.LIEUX[id]
	var ap := Foyer.apport(id)
	var v := UI.vbox(8)
	v.add_child(UI.label(l.texte, 20, UI.TXT, true))
	v.add_child(UI.row("Prix", UI.money(l.prix)))
	v.add_child(UI.row("En caisse", UI.money(Game.data.money), UI.OK if Game.data.money >= ap else UI.BAD))
	v.add_child(UI.row("À crédit : mise de départ", UI.money(ap)))
	v.add_child(UI.row("Puis, chaque jour de jeu", "%s pendant %d jours" % [UI.money(Foyer.echeance(l.prix - ap)), Foyer.ECHEANCES]))
	var box := [null]
	var go := func(credit: bool) -> void:
		if Foyer.buy(id, credit):
			box[0].queue_free()
			UI.toast(parent, "C'est chez toi : %s." % l.nom, UI.OK, 3.0)
			then.call()
		else: UI.toast(parent, "Il manque %s. Des réparations, une vente de voiture, ou la somme offerte dans les réglages." % UI.money((ap if credit else l.prix) - Game.data.money), UI.WARN, 3.6)
	v.add_child(UI.button("Payer comptant", func(): go.call(false), Game.data.money >= l.prix, 50))
	v.add_child(UI.button("Acheter à crédit", func(): go.call(true), Game.data.money < l.prix and Game.data.money >= ap, 50))
	box[0] = UI.dialog(parent, "Acheter : " + l.nom, v, [["Pas maintenant", cancel]], 620)
	return box[0]

static func part(parent: Control, id: String, then: Callable, cancel := Callable()) -> Control:
	var v := UI.vbox(8)
	v.add_child(UI.label("Reprise à %d %% du prix, capital restant dû déduit. Les meubles partent avec. Les voitures du garage retournent à l'atelier." % roundi(Foyer.REVENTE * 100), 20, UI.TXT, true))
	v.add_child(UI.row("Tu touches", UI.money(Foyer.value(id)), UI.OK if Foyer.value(id) >= 0 else UI.BAD))
	return UI.dialog(parent, "Vendre : " + Foyer.name_of(id), v, [["Garder", cancel], ["Vendre", func(): Foyer.sell(id); then.call()]], 600)
