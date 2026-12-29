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
		["bench", {"mode": "sandbox", "engine": "b_m57"}], ["bench", {"mode": "start"}], ["drive", {"mode": "drag"}], ["drive", {"mode": "track"}], ["drive", {"mode": "zone"}]]:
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
	# toutes les caméras, puis un crash-test à 50 km/h
	g.go("drive", {"mode": "zone"})
	await frames(t, 3)
	var d = g.current
	for c in DrivePc.CAMS.size():
		g.data.camera = c
		await frames(t, 2)
		t.ok(d.cam.global_transform.is_finite(), "caméra " + DrivePc.CAMS[c])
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
	Crash.damage(g.current.sim, 14.0, Vector2(1.9, 0), Vector2(2, 0.8))
	g.go("market", {})
	await frames(t, 3)
	t.ok(car.body < 0.8, "carrosserie abîmée au retour : %.2f" % car.body)
	t.ok(Engine.time_scale == 1.0, "le ralenti ne reste pas actif")
