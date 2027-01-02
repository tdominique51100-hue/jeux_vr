extends Control
## Marché de l'occasion et parc du joueur, sur PC et sur téléphone.
var tab := "Annonces"
var pick := {}
var world: Node3D
var cam: Orbit
var car: CarView
var list: VBoxContainer
var side: VBoxContainer
var rng := RandomNumberGenerator.new()
var offer := {}              ## acheteur présent

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_meta("toast_x", 0.5)
	rng.randomize()
	Game.fill_ads(rng)
	tab = (get_meta("args", {}) as Dictionary).get("tab", tab)
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world, "voiture")
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.yaw = -0.9; cam.pitch = 0.22; cam.dist = 6.6; cam.dmax = 9.0; cam.dmin = 2.2
	cam.target = Vector3(0, 0.6, 0)
	cam.shift_x = -0.02
	var h := Pc.header(self, "Marché de l'occasion", back)
	h.add_child(UI.button("Passer au lendemain", func():
		Game.next_day(); Game.save()
		offer = {}
		if tab == "Annonces" and not pick in Game.data.ads: pick = {}
		Pc.refresh(self); _list(); _show(), false, 44))
	list = Pc.column(self, false, 410)
	side = Pc.column(self, true, 410)
	Pc.hint(self, "Clic glissé : tourner autour de la voiture    Molette : zoomer    Loyer de l'atelier : %s par jour" % UI.money(Market.RENT))
	var ps: Array = Game.data.ads if tab == "Annonces" else Game.data.cars
	if not ps.is_empty(): pick = ps[0]
	_list(); _show()

func _name(o: Dictionary) -> String: return CarDB.C[o.car].name

func _list() -> void:
	UI.clear(list)
	list.add_child(Pc.tabs(["Annonces", "Mon parc", "Cotes"], tab, func(n):
		tab = n; offer = {}
		var ps: Array = Game.data.ads if n == "Annonces" else Game.data.cars
		pick = ps[0] if not ps.is_empty() else {}
		_list(); _show()))
	var v := UI.vbox(7)
	if tab == "Cotes":
		for s in ["Sportives", "Japonaises", "Américaines", "Prestige", "Collection", "Cabriolets", "Berlines", "Citadines", "Familiales"]:
			var g := CotePlot.new()
			g.seg = s
			v.add_child(g)
	else:
		var src: Array = Game.data.ads if tab == "Annonces" else Game.data.cars
		for o in src:
			var on: bool = o.uid == pick.get("uid", "")
			var b := UI.button("%s\n%s km    %s" % [_name(o), UI.money(o.km).trim_suffix(" €"), UI.money(o.ask) if tab == "Annonces" else "payée %s + %s de frais" % [UI.money(o.paid), UI.money(o.spent)]], func(): pick = o; offer = {}; _list(); _show(), on, 62)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			v.add_child(b)
		if src.is_empty(): v.add_child(UI.label("Ton parc est vide. Achète une première voiture dans les annonces.", 20, UI.DIM, true))
	list.add_child(UI.scroll(v))

func _show() -> void:
	if car and (pick.is_empty() or car.get_meta("uid", "") != pick.uid): car.queue_free(); car = null
	if car == null and not pick.is_empty():
		car = CarView.new()
		car.set_meta("uid", pick.uid)
		world.add_child(car)
		car.setup(Build.from_dict(pick.build))
		car.wear(pick.body, pick.clean, hash(pick.uid))
	_side()

func _side() -> void:
	UI.clear(side)
	if pick.is_empty(): return
	var o := pick
	var b := Build.from_dict(o.build)
	var mine: bool = tab == "Mon parc"
	var v := UI.vbox(6)
	v.add_child(UI.title(_name(o), 28))
	v.add_child(UI.label("%s, %d ch" % [b.spec().full_name(), b.spec().hp], 19, UI.DIM))
	if not mine: v.add_child(UI.label("%s : « %s »" % [o.seller, o.story], 20, UI.TXT, true))
	v.add_child(UI.row("Kilométrage", UI.money(o.km).trim_suffix(" €") + " km"))
	if o.seen_body or mine: v.add_child(Pc.bar("Carrosserie", o.body, "%d %%" % (o.body * 100)))
	else: v.add_child(UI.row("Carrosserie", "à inspecter"))
	v.add_child(Pc.bar("Propreté", o.clean, "%d %%" % (o.clean * 100)))
	v.add_child(Pc.head("Défauts connus"))
	if o.known.is_empty(): v.add_child(UI.label("Aucun déclaré." if not mine else "Aucun trouvé pour l'instant.", 19, UI.DIM))
	for id in o.known: v.add_child(UI.label("•  " + FaultDB.label(id), 19, UI.WARN, true))
	v.add_child(UI.row("Cote dans l'état connu", UI.money(Market.value(o, Game.data.day, false)), UI.ACC, 21))
	if not mine: _buy_box(v, o)
	else: _own_box(v, o)
	side.add_child(UI.scroll(v))

func _buy_box(v: Control, o: Dictionary) -> void:
	v.add_child(Pc.head("Inspection"))
	for t in [["body", "Tour de carrosserie", 0, "Révèle l'état réel de la caisse."], ["test", "Essai et écoute moteur", 40, "Révèle ce qui se voit ou s'entend."], ["valise", "Contrôle complet à l'atelier", 180, "Révèle tous les défauts mécaniques."]]:
		var did: bool = o.seen_body if t[0] == "body" else o.get(t[0], false)
		var bt := UI.button("%s%s" % [t[1], "" if t[2] == 0 else "   " + UI.money(t[2])], func(): _inspect(o, t[0], t[2]), false, 42 if Gfx.on else 62)
		# pas de survol au doigt : l'explication est écrite sur le bouton
		if Gfx.on: bt.tooltip_text = t[3]
		else: bt.text += "\n" + t[3]; bt.add_theme_font_size_override("font_size", 19)
		bt.disabled = did
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(bt)
	v.add_child(Pc.head("Négociation"))
	v.add_child(UI.row("Prix demandé", UI.money(o.ask), UI.TXT, 22))
	v.add_child(UI.row("Patience du vendeur", "●".repeat(maxi(o.mood, 0)) + "○".repeat(maxi(3 - o.mood, 0)), UI.WARN))
	var val := [int(o.ask * 0.88 / 10) * 10]
	v.add_child(UI.slider("Ton offre", o.ask * 0.4, o.ask, 10, val[0], func(x): return UI.money(int(x)), func(x): val[0] = int(x)))
	var h := UI.hbox(8)
	for x in [["Proposer", func(): _haggle(o, val[0]), false], ["Payer %s" % UI.money(o.ask), func(): _haggle(o, o.ask), true]]:
		var bt := UI.button(x[0], x[1], x[2], 46)
		bt.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(bt)
	v.add_child(h)

func _pay(x: int) -> bool:
	if Game.data.money < x:
		UI.toast(self, "Il te manque %s." % UI.money(x - Game.data.money), UI.BAD)
		return false
	Game.data.money -= x
	Pc.refresh(self)
	return true

func _inspect(o: Dictionary, kind: String, cost: int) -> void:
	if not _pay(cost): return
	if kind == "body": o.seen_body = true
	else:
		o[kind] = true
		var n := 0
		for f in o.faults:
			# à l'essai, seuls les défauts francs se trahissent
			if not f.id in o.known and (kind == "valise" or hash([o.uid, f.id]) % 100 < 58):
				o.known.append(f.id); n += 1
		UI.toast(self, "%d défaut(s) de plus que ce que dit l'annonce." % n if n > 0 else "Rien de nouveau.", UI.WARN if n > 0 else UI.OK)
	Game.save()
	_side()

func _haggle(o: Dictionary, x: int) -> void:
	if Game.data.money < x:
		UI.toast(self, "Tu n'as que %s en caisse." % UI.money(Game.data.money), UI.BAD)
		return
	# un défaut trouvé est un argument
	if not o.get("argued", false) and o.known.size() > 0 and (o.get("valise", false) or o.get("test", false)):
		o.argued = true
		o.floor = int(o.floor * (1.0 - 0.05 * mini(o.known.size(), 4)))
	var r := Market.haggle(o, x, rng)
	if r.ok:
		Game.data.money -= r.price
		o.paid = r.price
		o.seen_body = true
		Game.data.ads.erase(o)
		Game.data.cars.append(o)
		tab = "Mon parc"
		Game.save()
		Pc.refresh(self); _list(); _show()
		UI.toast(self, r.text + "\nElle est maintenant dans ton parc.", UI.OK, 4.0)
		return
	UI.toast(self, r.text, UI.WARN, 4.0)
	if r.has("dead"):
		Game.data.ads.erase(o)
		pick = Game.data.ads[0] if not Game.data.ads.is_empty() else {}
		_list(); _show()
	else: _list(); _side()
	Game.save()

func _own_box(v: Control, o: Dictionary) -> void:
	v.add_child(Pc.head("Atelier"))
	var bc := Market.body_cost(o)
	for x in [["Tout faire réparer", func():
			var q := Market.bill(o)
			if q.total <= 0: UI.toast(self, "Rien à réparer.", UI.DIM, 1.6); return
			Market.bill_dialog(self, o, q, func(): UI.toast(self, "Voiture réparée.", UI.OK, 1.8); Pc.refresh(self); car.queue_free(); car = null; _list(); _show())],
		["Réparer la mécanique moi-même", func(): Game.go("bench", {"mode": "job", "own": o.uid, "job": {"id": "own", "engine": o.build.engine_id, "faults": o.faults.duplicate(true), "client": _name(o), "story": "Ta voiture : tout ce que tu y mets est à ta charge."}})],
		["Préparer ou changer le moteur", func(): Game.build = Build.from_dict(o.build); Game.challenge = {}; Game.go("garage", {"own": o.uid})],
		["Carrosserie et peinture   %s" % UI.money(bc), func():
			if o.body > 0.97 or not _pay(bc): return
			o.spent += bc; o.body = 1.0; o.clean = 1.0; Game.save(); car.queue_free(); car = null; _list(); _show()],
		["Nettoyage complet   40 €", func():
			if o.clean > 0.97 or not _pay(40): return
			o.spent += 40; o.clean = 1.0; Game.save(); car.queue_free(); car = null; _list(); _show()],
		["Prendre le volant", func(): Game.build = Build.from_dict(o.build); Game.challenge = {}; Game.go("drive", {"mode": "zone" if Gfx.on else "track", "own": o.uid})],
		["Rouler dans Reims", func(): Game.build = Build.from_dict(o.build); Game.challenge = {}; Game.go("drive", {"mode": "ville", "own": o.uid})]]:
		var bt := UI.button(x[0], x[1], false, 44)
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(bt)
	v.add_child(Pc.head("Vente"))
	var fair := Market.value(o, Game.data.day, false)
	v.add_child(UI.row("Investi", UI.money(o.paid + o.spent)))
	var ask := [int(o.get("sale", fair))]
	v.add_child(UI.slider("Prix affiché", 100, maxf(fair * 1.6, 500), 50, ask[0], func(x): return UI.money(int(x)), func(x): ask[0] = int(x); o.sale = int(x)))
	if offer.is_empty():
		v.add_child(UI.button("Recevoir un acheteur (1 jour)", func():
			o.sale = ask[0]
			Game.next_day()
			# trop cher : personne ne se déplace
			if rng.randf() > clampf(1.75 - float(ask[0]) / maxf(fair, 1.0), 0.05, 0.97):
				UI.toast(self, "Personne aujourd'hui. Ton prix fait peut-être fuir.", UI.WARN)
				Game.save(); Pc.refresh(self); _side()
				return
			offer = Market.buyer(o, Game.data.day, rng)
			Game.save(); Pc.refresh(self); _side(), true, 48))
		return
	v.add_child(UI.label("%s propose %s.%s" % [offer.who, UI.money(offer.price), "" if offer.found.is_empty() else " Il a remarqué : " + ", ".join(PackedStringArray(offer.found.map(func(x): return FaultDB.label(x).to_lower()))) + "."], 21, UI.TXT, true))
	var g: int = offer.price - o.paid - o.spent
	v.add_child(UI.row("Bénéfice", UI.money(g), UI.OK if g > 0 else UI.BAD, 21))
	var h := UI.hbox(8)
	for x in [["Refuser", func(): offer = {}; _side(), false], ["Insister", func():
			offer.wait -= 1
			if offer.wait < 0 or rng.randf() < 0.32: UI.toast(self, "« Tant pis, j'en verrai d'autres. »", UI.WARN); offer = {}
			else: offer.price = mini(int(offer.price * rng.randf_range(1.02, 1.07) / 10) * 10, ask[0])
			_side(), false], ["Vendre", func(): _sell(o), true]]:
		var bt := UI.button(x[0], x[1], x[2], 46)
		bt.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(bt)
	v.add_child(h)

func _sell(o: Dictionary) -> void:
	Game.data.money += offer.price
	var hidden: Array = o.faults.filter(func(f): return not f.id in o.known)
	if hidden.is_empty() and o.faults.is_empty(): Game.data.rep += 1
	Game.data.cars.erase(o)
	UI.toast(self, "Vendue %s, bénéfice %s." % [UI.money(offer.price), UI.money(offer.price - o.paid - o.spent)], UI.OK, 4.0)
	offer = {}
	pick = Game.data.cars[0] if not Game.data.cars.is_empty() else {}
	Game.save()
	Pc.refresh(self); _list(); _show()

func _unhandled_input(e: InputEvent) -> void: cam.handle(e)
func back() -> void:
	Game.save()
	Game.go(Game.home())

## Petite courbe de cote sur 40 jours.
class CotePlot extends Control:
	var seg := ""
	func _init() -> void:
		custom_minimum_size.y = 62
	func _draw() -> void:
		var f := get_theme_default_font()
		var day: int = Game.data.day
		var now := Market.trend(seg, day)
		var d := now - Market.trend(seg, day - 5)
		draw_string(f, Vector2(0, 18), seg, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.TXT)
		draw_string(f, Vector2(0, 42), ("en hausse" if d > 0.01 else ("en baisse" if d < -0.01 else "stable")) + "  %+d %%" % ((now - 1.0) * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.OK if d > 0.01 else (UI.BAD if d < -0.01 else UI.DIM))
		var p := PackedVector2Array()
		for i in 41: p.append(Vector2(150 + (size.x - 160) * i / 40.0, 30.0 - (Market.trend(seg, day - 40 + i) - 1.0) * 130.0))
		draw_line(Vector2(150, 30), Vector2(size.x - 10, 30), Color(1, 1, 1, 0.12))
		draw_polyline(p, UI.ACC, 2.5, true)
		draw_circle(p[40], 4.0, UI.ACC)
