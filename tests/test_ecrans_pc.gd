extends RefCounted
## Écrans de l'édition PC, à lancer avec l'argument --pc : ouverture, conduite, chocs, retour des dégâts sur la voiture.
var g

func frames(t, n: int) -> void:
	for i in n: await t.process_frame

func run(t) -> void:
	g = t.root.get_node("Game")
	await frames(t, 1)
	t.ok(Gfx.on, "édition PC active")
	g.save_locked = true
	g.data = g.defaults()
	t.root.add_child(load("res://ui/main.tscn").instantiate())
	await frames(t, 2)
	for s in [["menu", {}], ["settings", {}], ["campaign", {}], ["garage", {}], ["atelier", {}], ["design", {}], ["elec", {}], ["market", {}],
		["bench", {"mode": "sandbox", "engine": "b_m57"}], ["bench", {"mode": "start"}], ["tune", {"engine": "r_f7p"}], ["tune", {"engine": "ev_ec3"}], ["tune", {"engine": "p_dv5"}], ["drive", {"mode": "drag"}], ["drive", {"mode": "track"}], ["drive", {"mode": "zone"}]]:
		g.go(s[0], s[1])
		await frames(t, 5)
		t.ok(g.current_name == s[0] and g.current.is_inside_tree(), "écran PC %s ouvert" % s[0])
	for w in ["soir", "pluie", "nuit"]:
		g.data.when = w
		g.go("drive", {"mode": "track"})
		await frames(t, 4)
		t.ok(g.current.pc.sc.when == w, "circuit : " + w)
	t.ok(g.current.pc.grip() == 1.0, "route sèche la nuit")
	g.data.when = "jour"
	await _view(t)
	var was: Build = g.build
	await _tuner(t)
	g.build = was
	# toutes les caméras, puis un crash-test à 50 km/h
	g.go("drive", {"mode": "zone"})
	await frames(t, 3)
	var d = g.current
	for c in DrivePc.CAMS.size():
		g.data.camera = c
		await frames(t, 2)
		t.ok(d.cam.global_transform.is_finite(), "caméra " + DrivePc.CAMS[c])
	# structure souple, puis ancien modèle
	if SoftCar.available():
		t.ok(d.pc.soft and d.sim is SoftCar, "structure souple active")
		for k in DrivePc.PLAYS:
			d.pc.play(k)
			var n := 0
			while n < 5000 and (d.pc.card == null if k != "presse" else d.sim.hurt.toit < 0.6): await t.process_frame; n += 1
			var c: PackedFloat32Array = d.pc.wd.ecrasement(d.sim.id)
			t.ok(d.car.global_transform.is_finite() and d.cam.global_transform.is_finite(), "%s : scène valide (%d images)" % [k, n])
			if k == "mur50": t.ok(d.pc.worst * 3.6 > 48.0 and d.pc.worst * 3.6 < 68.0 and c[0] > 0.2 and c[0] < 0.7 and c[1] < 0.05, "mur à 50 : %d km/h perdus, %.2f m" % [d.pc.worst * 3.6, c[0]])
			if k == "poteau": t.ok(c[0] > 0.5, "le poteau entre dans le nez : %.2f m" % c[0])
			if k == "face": t.ok(d.pc.wd.ecrasement(d.pc.props[5].id)[0] > 0.2, "l'autre voiture est touchée aussi")
			if k == "presse": t.ok(c[4] > 0.2, "toit écrasé de %.2f m" % c[4])
		d.restart()
		await frames(t, 2)
		t.ok(Crash.total(d.sim) < 0.01 and d.pc.wd.ecrasement(d.sim.id)[0] < 0.01 and d.pc.wd.etat(d.sim.id).plastique < 0.1, "recommencer répare la structure")
		# glissière du circuit : la voiture l'éventre ou glisse contre, sans passer au travers
		g.go("drive", {"mode": "track"})
		await frames(t, 3)
		d = g.current
		var far := 0.0
		for r in [0.35, -0.35]:
			d.restart()
			d.sim.gear = 0
			var i0: int = d.pc._near(((d.pc.sc.rails[40 if r > 0.0 else 41][0]) as Vector2))
			d.pc.put(d.track.pts[i0], d.track.dirs[i0].angle() + r, 30.0)
			for i in 480:
				d.sim.step(1.0 / 240.0)
				far = maxf(far, d.sim.pos.distance_to(d.track.pts[d.pc._near(d.sim.pos)]))
			t.ok(d.sim.y > -0.5 and d.sim.y < 2.5, "glissière : hauteur %.2f m" % d.sim.y)
		t.ok(far < 18.0 and far > 9.0, "glissière : écart de %.1f m" % far)
		g.data.soft = false
		g.go("drive", {"mode": "zone"})
		await frames(t, 3)
		d = g.current
		t.ok(not d.pc.soft and not (d.sim is SoftCar), "l'ancien modèle reste disponible")
	d.pc.test(50)
	for i in 900:
		await t.process_frame
		if d.pc.worst > 0.0: break
	await frames(t, 20)
	t.ok(d.pc.worst > 12.0 and d.pc.worst < 18.0, "choc à 50 km/h : variation de %.0f km/h" % (d.pc.worst * 3.6))
	t.ok(d.sim.hurt.avant > 0.3 and d.sim.hurt.arriere < 0.1, "seul l'avant est touché")
	t.ok(d.pc.crush.x > 0.2 and d.pc.crush.x < 0.7, "écrasement de %.2f m" % d.pc.crush.x)
	t.ok(absf(d.sim.pos.x + d.pc.half.x - d.pc.crush.x - 128.8) < 0.6, "le nez reste près du mur")
	d.restart()
	await frames(t, 3)
	t.ok(Crash.total(d.sim) == 0.0 and d.pc.crush == Vector2.ZERO, "recommencer rend une voiture neuve")
	# voiture du parc : les dégâts lui restent
	var car: Dictionary = g.data.cars[0] if not g.data.cars.is_empty() else Market.new_car(RandomNumberGenerator.new(), 1, 9000)
	if g.data.cars.is_empty(): g.data.cars.append(car)
	car.body = 0.9
	g.go("drive", {"mode": "zone", "own": car.uid})
	await frames(t, 3)
	g.data.soft = true
	Crash.damage(g.current.sim, 14.0, Vector2(1.9, 0), Vector2(2, 0.8))
	g.go("market", {})
	await frames(t, 3)
	t.ok(car.body < 0.8, "carrosserie abîmée au retour : %.2f" % car.body)
	t.ok(Engine.time_scale == 1.0, "le ralenti ne reste pas actif")

## Barre espace réservée au frein à main, vue réglable.
func _view(t) -> void:
	g.go("drive", {"mode": "zone"})
	await frames(t, 3)
	var d = g.current
	var btns: Array = d.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())
	for b in btns:
		if b.focus_mode != Control.FOCUS_NONE: b.grab_focus()
		await t.process_frame
	await frames(t, 2)
	t.ok(t.root.gui_get_focus_owner() == null, "aucun bouton ne garde la sélection en conduite")
	var s0 = d.sim
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_SPACE; e.physical_keycode = KEY_SPACE; e.pressed = down
		Input.parse_input_event(e)
		await frames(t, 2)
	t.ok(d.sim == s0, "espace ne recommence pas")
	var k := InputEventKey.new()
	k.keycode = KEY_BACKSPACE; k.pressed = true
	Input.parse_input_event(k)
	await frames(t, 3)
	t.ok(d.sim != s0, "retour arrière recommence")
	d.pc._view_panel()
	for m in 6:
		g.data.camera = m
		for q in ViewPanel.V[m]: ViewPanel.set_v(m, q, 0.0)
		await frames(t, 2)
		var a: Transform3D = d.cam.global_transform
		var f: float = d.cam.fov
		for q in ViewPanel.V[m]: ViewPanel.set_v(m, q, 99.0)
		await frames(t, 2)
		t.ok(d.cam.fov > f + 3.0 and (m == 4 or a.origin.distance_to(d.cam.global_transform.origin) > 0.1), "caméra %d réglable" % m)
	g.data.view = {"0": {"dist": "x"}, "9": 3}
	t.ok(ViewPanel.get_v(0, "dist") == 0.0, "réglage de vue illisible ignoré")
	g.data.view = {}; g.data.camera = 0

## Poste de réglage : retouche, calcul, préparation, retour à l'origine.
func _tuner(t) -> void:
	g.go("tune", {"engine": "n_rb26"})
	await frames(t, 3)
	var u = g.current
	var wait := func():
		for i in 4000:
			await t.process_frame
			if u._task < 0 and u._dirty <= 0.0 and u._res.has("now"): return
			OS.delay_msec(2)
	await wait.call()
	var p0: float = load("res://ui/garage.gd").peaks(u._res.now.pts)[0].z
	for grp in u._groups(): u.group = grp; u._body(); await t.process_frame
	t.ok(u.grid != null and u.grid.size.x > 100.0, "cartographies affichées")
	u.grid.sel = {39: true}
	u.grid.nudge(-6)
	t.ok(u.t.map_ign[39] == -3.0, "case réglée")
	TunePanel.apply(u.t, Tuning.preset(u.spec, "Circuit"))
	u._touch()
	await wait.call()
	t.ok(load("res://ui/garage.gd").peaks(u._res.now.pts)[0].z > p0 + 50.0, "la préparation se voit sur la courbe")
	u._start()
	for i in 400: await t.process_frame
	t.ok(u.sim.running, "le moteur tourne pendant le réglage")
	u._reset()
	t.ok(Tuning.count(u.spec, u.t) == 0, "retour à l'origine")
	u._mount()
	await frames(t, 3)
	t.ok(g.current_name == "garage" and g.build.engine_id == "n_rb26", "réglage emmené au garage")
