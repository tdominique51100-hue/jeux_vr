extends Control
## Garage de swap : voiture, moteur, préparation, puis banc, 400 m ou circuit.
var world: Node3D
var cam: Orbit
var car: CarView
var ev: EngineView
var body: Control
var foot: Control
var tab := "Moteur"
var info: Label
var shell_on := false
var th := 0.0
var own_uid := ""            ## voiture du parc en préparation
static var slot := ""        ## voiture du garage personnel sous les yeux, "" si elle n'est pas enregistrée

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_meta("toast_x", 0.33)
	own_uid = (get_meta("args", {}) as Dictionary).get("own", "")
	if Game.car_of(own_uid).is_empty(): own_uid = ""
	tab = (get_meta("args", {}) as Dictionary).get("tab", tab)
	world = Node3D.new()
	add_child(world)
	Kit.studio(world); Kit.garage(world, "voiture")
	cam = Orbit.new()
	world.add_child(cam)
	cam.make_current()
	cam.yaw = -0.95; cam.pitch = 0.42; cam.dist = 5.2; cam.dmax = 8.0; cam.dmin = 1.4
	cam.shift_x = 0.13
	cam.target = Vector3(0, 0.55, 0)
	var top := UI.hbox(8)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(UI.place(top, [0, 0, 1, 0], [UI.MARGIN, 12, -UI.MARGIN - 450, 60]))
	top.add_child(UI.button("Retour", back, false, 46))
	top.add_child(UI.toggle("Fermer la carrosserie", false, func(on): shell_on = on; _rebuild(false), 46))
	info = UI.label("", 21, UI.TXT)
	add_child(UI.place(info, [0, 1, 0, 1], [UI.MARGIN, -108, UI.MARGIN + 760, -80]))
	var acts := UI.hbox(10)
	add_child(UI.place(acts, [0, 1, 0, 1], [UI.MARGIN, -72, UI.MARGIN + 560, -14]))
	for a in [["Banc de puissance", _dyno], ["400 mètres", func(): _go("drag")], ["Circuit", func(): _go("track")], ["Reims", func(): _go("ville")]]:
		var b := UI.button(a[0], a[1], true, 58)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		acts.add_child(b)
	UI.solid(top)
	UI.solid(acts)
	var p := PanelContainer.new()
	add_child(UI.place(p, [1, 0, 1, 1], [-UI.MARGIN - 430, 12, -UI.MARGIN, -14]))
	var v := UI.vbox(10)
	p.add_child(v)
	if not Game.challenge.is_empty():
		var z := Game.challenge
		v.add_child(UI.label("Défi : %s\n%s" % [z.title, _campaign_text(z)], 19, UI.ACC, true))
	var h := UI.hbox(4)
	var grp := ButtonGroup.new()
	for t in ["Voiture", "Style", "Moteur", "Boîte", "Châssis", "Réglages"]:
		var b := UI.toggle(t, t == tab, func(on): if on: tab = t; _refresh(), 42)
		b.button_group = grp
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, UI.box({"normal": Color(0.15, 0.165, 0.19), "hover": Color(0.19, 0.21, 0.24), "pressed": UI.ACC}[st], 6, Color.TRANSPARENT, 3))
		h.add_child(b)
	v.add_child(h)
	body = UI.vbox(8)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(body)
	foot = UI.vbox(3)
	v.add_child(foot)
	_rebuild(false)
	_refresh()

static func _campaign_text(z: Dictionary) -> String: return load("res://ui/campaign.gd").challenge_text(z)

func _rebuild(drop: bool) -> void:
	var b := Game.build
	if car: car.queue_free()
	car = CarView.new()
	world.add_child(car)
	car.setup(b, not shell_on)
	ev = car.mount(b.spec())
	if shell_on: ev.visible = false
	elif drop:
		ev.position.y += 1.3
		var tw := ev.create_tween()
		tw.tween_property(ev, "position:y", car.engine_at.y, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _changed(rebuild := false, drop := false) -> void:
	if rebuild: _rebuild(drop)
	_foot()

func _refresh(stay := false) -> void:
	var old := body.get_child(0) as ScrollContainer if stay and body.get_child_count() > 0 else null
	var at := old.scroll_vertical if old else 0
	if stay: (func(): if body.get_child_count() > 0: (body.get_child(0) as ScrollContainer).scroll_vertical = at).call_deferred()
	UI.clear(body)
	var b := Game.build
	var v := UI.vbox(6)
	match tab:
		"Voiture":
			if own_uid == "" and Game.challenge.is_empty(): _mine(v, b)
			if own_uid != "" or not Game.challenge.is_empty(): v.add_child(UI.label("La voiture est imposée ici ; tout le reste se change.", 18, UI.WARN, true))
			for id in CarDB.C:
				var c: Dictionary = CarDB.C[id]
				var on: bool = id == b.car_id
				var bt := UI.button("%s\n%s, %d kg, %s" % [c.name, {"FWD": "traction", "RWD": "propulsion", "AWD": "intégrale"}[c.drive], c.mass, UI.money(c.price)], func():
					b.car_id = id
					b.gear_k = []
					_changed(true); _refresh(), on, 62)
				bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bt.disabled = (not Game.challenge.is_empty() or own_uid != "") and not on
				v.add_child(bt)
		"Style": _style(v, b)
		"Moteur":
			var s := b.spec()
			v.add_child(UI.title(s.full_name(), 25))
			v.add_child(UI.label("%s, %d ch, %d Nm, %d kg" % [s.layout_name(), s.hp, s.nm, s.mass], 19, UI.DIM, true))
			v.add_child(UI.button("Choisir un autre moteur", func(): EnginePicker.open(self, func(id):
				b.engine_id = id
				_changed(true, true); _refresh()), true))
			if b.is_swap(): v.add_child(UI.button("Remettre celui d'origine", func():
				b.engine_id = b.car().engine
				_changed(true, true); _refresh()))
			var f := b.fit()
			var d: Vector3 = f.dims
			var bay: Vector3 = f.bay
			for r in [["Longueur", d.x, bay.x], ["Largeur", d.y, bay.y], ["Hauteur", d.z, bay.z]]:
				v.add_child(UI.row("%s moteur / place" % r[0], "%d / %d mm" % [r[1], r[2]], UI.TXT if r[1] <= r[2] else UI.WARN))
			v.add_child(UI.label(f.text if b.is_swap() else "Montage d'origine.", 19, [UI.OK, UI.WARN, UI.WARN, UI.BAD][f.level], true))
		"Boîte": _gearbox(v, b)
		"Châssis":
			for g in [["Pneus", "tyres", Build.TYRES, 2], ["Refroidissement", "cooler", Build.COOLERS, 2], ["Transmission", "drive", Build.DRIVES, 1], ["Freins", "brakes", Build.BRAKES, 3], ["Suspension", "susp", Build.SUSP, 3], ["Allègement", "diet", Build.DIETS, 2]]:
				v.add_child(UI.label(g[0], 19, UI.DIM))
				var keys: Array = g[2].keys()
				var o := Choice.make(g[0], keys.map(func(k):
					var pr: int = g[2][k][g[3]]
					return [g[2][k][0], b.effect(g[1], k), "" if pr == 0 else UI.money(pr)]), keys.find(b.get(g[1])))
				o.item_selected.connect(func(i):
					b.set(g[1], keys[i])
					_changed(g[1] in ["tyres", "susp"])
					UI.toast(self, "Monté : " + g[2][keys[i]][0], UI.OK, 1.6))
				v.add_child(o)
			v.add_child(UI.slider("Appui aérodynamique", 0, 1, 0.1, b.wing, func(x): return "%d %%" % (x * 100), func(x):
				var was := b.wing > 0.0
				b.wing = x
				_changed(was != (x > 0.0))))
			_trains(v, b)
		"Réglages":
			v.add_child(UI.button("Poste de réglage complet", func(): Game.go("tune", {"back": "garage", "own": own_uid}), true, 48))
			TunePanel.compact(v, b.spec(), b.tune, func(): _foot())
	body.add_child(UI.scroll(v))
	_foot()

## Mes voitures : chaque préparation se garde sous un nom, puis se reprend ici, chez soi ou dans Reims.
func _mine(v: VBoxContainer, b: Build) -> void:
	if Game.mine(slot).is_empty() or Game.mine(slot).build.car_id != b.car_id: slot = ""
	v.add_child(UI.label("Mon garage", 19, UI.DIM))
	var h := UI.hbox(6)
	var name := LineEdit.new()
	name.text = Game.mine(slot).nom if slot != "" else ""
	name.placeholder_text = b.car().name
	name.max_length = 32
	name.custom_minimum_size.y = 44
	name.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(name)
	var keep := func(fresh: bool) -> void:
		slot = Game.keep_car(b, name.text, "" if fresh else slot)
		UI.toast(self, "Enregistrée dans ton garage : %s" % Game.mine(slot).nom, UI.OK, 2.0)
		_refresh(true)
	h.add_child(UI.button("Enregistrer", func(): keep.call(false), true, 44))
	if slot != "": h.add_child(UI.button("Copie", func(): keep.call(true), false, 44))
	v.add_child(h)
	for o in Game.data.garage:
		var q := Build.from_dict(o.build)
		var r := UI.hbox(6)
		var on: bool = o.uid == slot
		var k := UI.button("", func(): slot = o.uid; Game.build = Build.from_dict(o.build); _changed(true); _refresh(), on, 58)
		UI.two_lines(k, o.nom, "%s, %d ch%s" % [q.car().name, q.spec().hp, ", " + Foyer.name_of(o.lieu) if o.lieu != "" else ""], "", on)
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		r.add_child(k)
		r.add_child(UI.button("Retirer", func(): UI.dialog(self, "Retirer %s ?" % o.nom, UI.label("La préparation enregistrée sera effacée.", 20), [["Garder", Callable()], ["Retirer", func(): Game.data.garage.erase(o); Game.save(); _refresh(true), true]]), false, 58))
		v.add_child(r)
	v.add_child(UI.label("Partir d'un modèle", 19, UI.DIM))

const COLORS := ["8c0d0d", "b34a05", "b87d08", "0f4a26", "0d2a6b", "5a1470", "c9c9c4", "5a5d62", "0a0b0d"]
const METALS := ["d8dade", "5a5d62", "0c0d0f", "b08a2e", "8a4a1e", "a01212", "e8e8e4"]
const LIGHTS := ["ff1010", "ff7a00", "ffe060", "20ff50", "10d0ff", "1440ff", "b020ff", "ff30a0", "f4f6ff"]

## Nuancier : teintes prêtes, teinte libre, et « aucune » quand le réglage est facultatif.
func _swatch(v: VBoxContainer, title: String, cols: Array, cur: String, none: String, cb: Callable) -> void:
	v.add_child(UI.label(title, 19, UI.DIM))
	var g := GridContainer.new()
	g.columns = cols.size() + 1
	g.add_theme_constant_override("h_separation", 4)
	var put := func(col: String) -> void: cb.call(col); _changed(true); _refresh(true)
	for col in cols:
		var sw := UI.button("", func(): put.call(col), false, 36)
		sw.size_flags_horizontal = SIZE_EXPAND_FILL
		for st in ["normal", "hover", "pressed"]: sw.add_theme_stylebox_override(st, UI.box(Color.html(col), 6, UI.ACC if col == cur else Color(1, 1, 1, 0.30), 2))
		g.add_child(sw)
	var free_ := ColorPickerButton.new()
	free_.custom_minimum_size = Vector2(44, 36)
	free_.size_flags_horizontal = SIZE_EXPAND_FILL
	free_.edit_alpha = false
	free_.color = Color.html(cur) if cur != "" else Color(0.5, 0.5, 0.5)
	free_.tooltip_text = "Teinte libre"
	free_.popup_closed.connect(func(): if free_.color.to_html(false) != cur: put.call(free_.color.to_html(false)))
	g.add_child(free_)
	v.add_child(g)
	if none != "" and cur != "": v.add_child(UI.button(none, func(): put.call(""), false, 34))

func _pick(v: VBoxContainer, title: String, d: Dictionary, cur: String, cb: Callable) -> void:
	v.add_child(UI.label(title, 19, UI.DIM))
	var keys: Array = d.keys()
	var o := Choice.make(title, keys.map(func(k):
		var x = d[k]
		return [x[0] if x is Array else x, "", UI.money(x[1]) if x is Array and x[1] > 0 else ""]), keys.find(cur))
	o.item_selected.connect(func(i): cb.call(keys[i]); _changed(true); _refresh(true))
	v.add_child(o)

## La caméra se place face à ce que l'on règle.
func _face(yaw: float, pitch: float, dist: float) -> void:
	if not shell_on: shell_on = true; _rebuild(false)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(cam, "yaw", yaw, 0.7)
	t.tween_property(cam, "pitch", pitch, 0.7)
	t.tween_property(cam, "dist", dist, 0.7)

func _views(v: VBoxContainer) -> void:
	var h := UI.hbox(5)
	for a in [["Avant", -1.15, 0.16, 4.6], ["Profil", 0.0, 0.14, 5.2], ["Arrière", 2.2, 0.22, 4.8], ["Dessus", -0.9, 1.0, 5.6], ["Roue", -0.45, 0.06, 2.9]]:
		var k := UI.button(a[0], func(): _face(a[1], a[2], a[3]), false, 36)
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.add_theme_font_size_override("font_size", 17)
		h.add_child(k)
	v.add_child(h)

func _style(v: VBoxContainer, b: Build) -> void:
	if not shell_on: shell_on = true; _rebuild(false)
	var l := b.look
	_views(v)
	v.add_child(UI.title("Peinture", 24))
	_swatch(v, "Teinte", COLORS, b.paint, "Teinte d'origine", func(c): b.paint = c)
	_pick(v, "Finition", Style.FINISH, l.finish, func(k): l.finish = k)
	if l.finish == "nacre": _swatch(v, "Reflet nacré", COLORS, l.flip, "Reflet blanc", func(c): l.flip = c)
	_swatch(v, "Toit", COLORS, l.roof, "Toit d'origine", func(c): l.roof = c)
	_swatch(v, "Capot", COLORS, l.hood, "Capot d'origine", func(c): l.hood = c)
	_pick(v, "Décor", Style.STRIPES, l.stripe, func(k): l.stripe = k)
	if l.stripe != "aucune": _swatch(v, "Couleur du décor", COLORS, l.stripe_c, "", func(c): l.stripe_c = c)
	v.add_child(UI.title("Roues", 24))
	_pick(v, "Jantes", Style.RIMS, l.rim, func(k): l.rim = k)
	if l.rim != "origine":
		v.add_child(UI.slider("Diamètre", -1, 3, 1, l.rim_d, func(x): return "d'origine" if x == 0.0 else "%+d pouce%s" % [x, "s" if absf(x) > 1.0 else ""], func(x): l.rim_d = x; _later()))
		_pick(v, "Finition des jantes", Style.RIM_FINISH, l.rim_f, func(k): l.rim_f = k)
	_swatch(v, "Couleur des jantes", METALS, b.rims, "Couleur d'origine", func(c): b.rims = c)
	if l.rim != "origine": _swatch(v, "Étriers de frein", ["a01212", "b87d08", "0d2a6b", "0f4a26", "b34a05", "0c0d0f", "d8dade"], l.caliper, "Étriers d'origine", func(c): l.caliper = c)
	v.add_child(UI.title("Carrosserie", 24))
	for k in [["lip", "Lame de bouclier avant", 380], ["skirt", "Bas de caisse", 520], ["diff", "Diffuseur arrière", 460]]:
		v.add_child(UI.toggle("%s   %s" % [k[1], UI.money(k[2])], l[k[0]], func(on): l[k[0]] = on; _changed(true); _refresh(true), 42))
	_pick(v, "Aspect des pièces", Style.KIT, l.kit, func(k): l.kit = k)
	_pick(v, "Aileron", Style.WINGS, l.wing_s, func(k): l.wing_s = k; b.wing = maxf(b.wing, 0.3))
	v.add_child(UI.slider("Taille et appui de l'aileron", 0, 1, 0.1, b.wing, func(x): return "aucun" if x == 0.0 else "%d %%" % (x * 100), func(x): b.wing = x; _later()))
	v.add_child(UI.title("Vitres et éclairage", 24))
	if b.car_id == "p208": v.add_child(UI.label("Les vitres de ce modèle sont teintées d'origine.", 18, UI.DIM, true))
	else: v.add_child(UI.slider("Vitres teintées", 0, 1, 0.1, l.tint, func(x): return "aucun film" if x == 0.0 else "%d %%" % (x * 100), func(x): l.tint = x; _later()))
	_pick(v, "Phares", Style.LAMPS, l.lamp, func(k): l.lamp = k)
	_swatch(v, "Éclairage sous la caisse", LIGHTS, l.neon, "Retirer l'éclairage", func(c): l.neon = c)
	v.add_child(UI.title("Habitacle", 24))
	_pick(v, "Sellerie et garnitures", Style.TRIMS, l.trim, func(k): l.trim = k)
	_swatch(v, "Lumière d'ambiance", LIGHTS, l.glow, "Lumière d'origine", func(c): l.glow = c)
	v.add_child(UI.button("Tout remettre d'origine", func(): b.look = Style.look(); b.paint = ""; b.rims = ""; b.wing = 0.0; _changed(true); _refresh(true)))

var _due_in := 0.0
## Un curseur glisse : la voiture n'est refaite qu'une fois la main posée.
func _later() -> void: _due_in = 0.18; _foot()

## Géométrie, suspension, freinage et direction : chaque valeur agit sur la conduite.
func _trains(v: VBoxContainer, b: Build) -> void:
	var s := b.setup
	v.add_child(UI.title("Géométrie et suspension", 24))
	var add := func(t: String, k: String, f: Callable, seen := false) -> void:
		var q: Array = Style.SETUP[k]
		v.add_child(UI.slider(t, q[1], q[2], q[3], s[k], f, func(x):
			s[k] = x
			if seen: _later()
			else: _foot()))
	var pc := func(x): return "d'origine" if x == 1.0 else "%+d %%" % roundi((x - 1.0) * 100.0)
	for a in [["avant", "_f"], ["arrière", "_r"]]:
		var e: String = a[1]
		v.add_child(UI.label("Train " + a[0], 19, UI.ACC))
		add.call("Hauteur de caisse", "ride" + e, func(x): return "%+d mm" % x, true)
		add.call("Carrossage", "camber" + e, func(x): return "%s°, %s" % [UI.num(x), Style.effect("camber" + e, b)], true)
		add.call("Élargisseurs de voie", "track" + e, func(x): return "aucun" if x == 0.0 else "%d mm par côté" % x, true)
		add.call("Pression des pneus à froid", "press" + e, func(x): return "%s bar, %s" % [UI.num(x), Style.effect("press" + e, b)])
		add.call("Dureté des ressorts", "spring" + e, pc)
		add.call("Amortisseurs", "damp" + e, pc)
		add.call("Barre antiroulis", "bar" + e, func(x): return "débranchée" if x == 0.0 else pc.call(x))
	v.add_child(UI.label("Freins, pont et direction", 19, UI.ACC))
	add.call("Répartition du freinage", "bias", func(x): return "%d %% à l'avant" % x)
	add.call("Blocage du différentiel", "lock", func(x): return "d'origine" if x == 0.0 else "%d %%" % (x * 100))
	add.call("Direction", "steer", func(x): return "d'origine" if x == 1.0 else ("plus directe %d %%" if x > 1.0 else "plus douce %d %%") % roundi(absf(x - 1.0) * 100.0))
	v.add_child(UI.button("Réglages de châssis d'origine", func(): b.setup = Style.setup(); _changed(true); _refresh(true)))

## Toutes les boîtes sous les yeux, puis l'étagement et la vitesse atteinte sur chaque rapport.
func _gearbox(v: VBoxContainer, b: Build) -> void:
	for k in Build.GEARBOXES:
		var g: Array = Build.GEARBOXES[k]
		var on: bool = k == b.gearbox
		var bt := UI.button("", func():
			if b.gearbox == k: return
			b.gearbox = k
			b.gear_k = []
			_refresh(true), on, 66)
		UI.two_lines(bt, g[0], b.effect("gearbox", k), "" if g[2] == 0 else UI.money(g[2]), on)
		v.add_child(bt)
	var rows := UI.vbox(2)
	var show := func():
		UI.clear(rows)
		var s := b.gear_speeds()
		for i in s.size(): rows.add_child(UI.row("%s rapport" % ("1er" if i == 0 else "%de" % (i + 1)), "jusqu'à %d km/h" % s[i]))
	v.add_child(UI.slider("Rapport de pont", 0.7, 1.4, 0.05, b.final_k, func(x): return "×%.2f %s" % [x, "(long)" if x < 0.96 else ("(court)" if x > 1.04 else "")], func(x):
		b.final_k = x
		show.call()
		_foot()))
	v.add_child(UI.label("Vitesse au régime maxi", 19, UI.DIM))
	v.add_child(rows)
	show.call()
	if b.spec().is_ev(): return
	if b.gear_k.is_empty():
		v.add_child(UI.button("Régler chaque rapport (600 €)", func():
			b.gear_k = b.gears_base().map(func(_x): return 1.0)
			_refresh(true)))
		return
	for i in b.gear_k.size():
		v.add_child(UI.slider("1er rapport" if i == 0 else "%de rapport" % (i + 1), 0.75, 1.3, 0.01, b.gear_k[i], func(x): return ("%.2f" % (b.gears_base()[i] * x)).replace(".", ","), func(x):
			b.gear_k[i] = x
			show.call()
			_foot()))
	v.add_child(UI.button("Remettre l'étagement de la boîte", func(): b.gear_k = []; _refresh(true)))

# --- mesure : un départ arrêté calculé en tâche de fond, avec le vrai simulateur
var _probe: CarSim
var _wait := 0.0
var _clock := 0.0
var _t100 := -1.0
var _was := [-1.0, -1.0]      ## mesure précédente, pour montrer l'écart
var _now := [-1.0, -1.0]
var _perf: Label

func _measure(dt: float) -> void:
	if _wait > 0.0:
		_wait -= dt
		if _wait > 0.0: return
		_probe = CarSim.new(Game.build)
		_probe.ready_to_go()
		_probe.traction = true
		_probe.launch_hold = true
		_probe.throttle = 0.6
		_clock = -0.8
		_t100 = -1.0
	if _probe == null: return
	var end := Time.get_ticks_usec() + 5000
	while Time.get_ticks_usec() < end:
		if _clock >= 0.0 and _probe.launch_hold: _probe.launch_hold = false; _probe.throttle = 1.0
		_probe.step(CarSim.DT)
		_clock += CarSim.DT
		if _t100 < 0.0 and _probe.kmh() >= 100.0: _t100 = _clock
		if _probe.gear_broken or _clock > 45.0 or _probe.dist >= 400.0:
			var broke := _probe.gear_broken
			_now = [_t100, _clock if _probe.dist >= 400.0 else -1.0]
			_probe = null
			_show_perf(broke)
			if not broke: _was = _now
			return

func _show_perf(broke := false) -> void:
	if not is_instance_valid(_perf): return
	var part := func(i: int) -> String:
		if _now[i] < 0.0: return "hors d'atteinte"
		var d: float = _now[i] - _was[i]
		return UI.num(_now[i]) + " s" + (" (%s%s)" % ["+" if d > 0.0 else "−", UI.num(absf(d))] if _was[i] > 0.0 and absf(d) >= 0.05 else "")
	_perf.text = "la boîte casse au départ" if broke else "%s / %s" % [part.call(0), part.call(1)]
	var gain: float = _now[1] - _was[1] if _was[1] > 0.0 else 0.0
	_perf.add_theme_color_override("font_color", UI.BAD if broke else (UI.OK if gain < -0.05 else (UI.WARN if gain > 0.05 else UI.TXT)))

func _foot() -> void:
	UI.clear(foot)
	var b := Game.build
	foot.add_child(HSeparator.new())
	foot.add_child(UI.row("Masse, répartition avant", "%d kg, %d %%" % [b.mass(), b.front_share() * 100]))
	foot.add_child(UI.row("Poids / puissance", "%s kg/ch" % UI.num(b.mass() / b.spec().hp)))
	var pr := UI.row("0 à 100 / 400 m", "mesure…")
	_perf = pr.get_child(1)
	pr.get_child(1).size_flags_stretch_ratio = 1.9
	foot.add_child(pr)
	_wait = 0.35
	_probe = null
	var c := b.cost()
	var over: bool = not Game.challenge.is_empty() and c > Game.challenge.budget
	foot.add_child(UI.row("Coût du projet", UI.money(c) + ("" if Game.challenge.is_empty() else " / " + UI.money(Game.challenge.budget)), UI.BAD if over else UI.TXT))
	if own_uid != "":
		var due := _due()
		foot.add_child(UI.row("Facture / en caisse", "%s / %s" % [UI.money(due), UI.money(Game.data.money)], UI.BAD if due > Game.data.money else UI.TXT))
	var w := b.warnings()
	for i in mini(w.size(), 3): foot.add_child(UI.label(w[i], 17, UI.WARN, true))
	info.text = "%s, %s" % [b.car().name, b.spec().full_name()]

func _budget_ok() -> bool:
	if Game.challenge.is_empty() or Game.build.cost() <= Game.challenge.budget: return true
	UI.toast(self, "Budget du défi dépassé de %s." % UI.money(Game.build.cost() - int(Game.challenge.budget)), UI.BAD)
	return false

func _go(mode: String) -> void:
	if not _budget_ok(): return
	Game.save()
	Game.go("drive", {"mode": mode, "gar": slot} if slot != "" and not Game.mine(slot).is_empty() else {"mode": mode})

func _dyno() -> void:
	if not _budget_ok(): return
	UI.toast(self, "Passage au banc", UI.TXT, 0.4)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree(): return
	var b := Game.build
	var e := b.make_engine()
	e.tune.cooling = 1.0
	e.warm_up()
	var broke: Array = []
	e.broke.connect(func(_i, t): broke.append(t))
	var pts := e.dyno_run()
	var g := CurveGraph.new()
	g.custom_minimum_size.y = 380
	var peak := peaks(pts)
	g.series = []
	if b.is_swap():
		var o := EngineSim.new(b.stock())
		o.warm_up()
		g.series.append({"pts": o.dyno_run(), "color_p": CurveGraph.C_P.darkened(0.4), "color_t": CurveGraph.C_T.darkened(0.4), "name": "origine"})
	g.series.append({"pts": pts, "color_p": CurveGraph.C_P, "color_t": CurveGraph.C_T, "name": ""})
	var v := UI.vbox(8)
	v.add_child(UI.label("%d ch à %d tr/min, %d Nm à %d tr/min" % [peak[0].z, peak[0].x, peak[1].y, peak[1].x], 24))
	v.add_child(g)
	for t in broke: v.add_child(UI.label(t, 21, UI.BAD, true))
	if not Game.challenge.is_empty() and Game.challenge.kind == "hp":
		var ok: bool = peak[0].z >= Game.challenge.value and broke.is_empty()
		if ok: Game.win_challenge()
		v.add_child(UI.label("Défi réussi !" if ok else "Défi manqué : il faut %d ch sans rien casser." % Game.challenge.value, 24, UI.OK if ok else UI.WARN))
	UI.dialog(self, "Banc de puissance", v, [["Fermer", Callable(), true]], 860)

static func peaks(pts: Array) -> Array:
	var p := Vector3.ZERO
	var t := Vector3.ZERO
	for x in pts:
		if x.z > p.z: p = x
		if x.y > t.y: t = x
	return [p, t]

func _process(dt: float) -> void:
	th = fmod(th + dt * 60.0, 720.0)
	if ev: ev.animate(th, null, dt)
	if _due_in > 0.0:
		_due_in -= dt
		if _due_in <= 0.0: _changed(true)
	_measure(dt)

func _unhandled_input(e: InputEvent) -> void: cam.handle(e)

func back() -> void:
	Game.save()
	if own_uid != "": _leave_own(); return
	Game.go(Game.home() if Game.challenge.is_empty() else "campaign")

func _due() -> int:
	var was := Build.from_dict(Game.car_of(own_uid).build)
	return maxi(Game.build.cost(false) - was.cost(false), 0) + (600 if was.paint != Game.build.paint and Game.build.paint != "" else 0)

## Travaux sur une voiture du parc : la différence de prix est facturée.
func _leave_own() -> void:
	var o: Dictionary = Game.car_of(own_uid)
	var was := Build.from_dict(o.build)
	var due := _due()
	if JSON.stringify(was.to_dict()) == JSON.stringify(Game.build.to_dict()): Game.go("market", {"tab": "Mon parc"}); return
	var swapped := was.engine_id != Game.build.engine_id
	UI.dialog(self, "Valider les travaux ?", UI.label("Facture : %s. En caisse : %s.%s" % [UI.money(due), UI.money(Game.data.money), " Le moteur posé est révisé : les anciens défauts partent avec l'ancien moteur." if swapped else ""], 21, UI.TXT, true),
		[["Continuer", Callable()], ["Tout annuler", func(): Game.go("market", {"tab": "Mon parc"})], ["Payer", func():
			if Game.data.money < due: UI.toast(self, "Caisse insuffisante.", UI.BAD); return
			Game.data.money -= due
			o.spent += due
			o.build = Game.build.to_dict()
			if swapped: o.faults = []; o.known = []
			Game.save()
			Game.go("market", {"tab": "Mon parc"}), true]])
