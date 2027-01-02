extends RefCounted
## Chaque bouton affiché répond à un vrai clic de souris : bouton enfoncé, deux images, bouton relâché.
## L'appui n'est pas simulé par le signal : un bouton recouvert, ou privé de sélection entre l'appui et le relâchement, est vu comme mort.

var t: SceneTree
var g
var bench

func run(t_: SceneTree) -> void:
	t = t_
	bench = t_
	g = t.root.get_node("Game")
	await frames(1)
	g.save_locked = true
	g.data = g.defaults()
	t.root.size = Vector2i(1600, 900)
	t.root.add_child(load("res://ui/main.tscn").instantiate())
	await frames(2)
	var list := [["drive", {"mode": "track"}], ["drive", {"mode": "zone"}], ["drive", {"mode": "drag"}], ["drive", {"mode": "ville"}], ["menu", {}], ["settings", {}], ["campaign", {}], ["garage", {}],
		["design", {}], ["elec", {}], ["market", {}], ["bench", {"mode": "sandbox", "engine": "b_m57"}], ["bench", {"mode": "start"}], ["tune", {"engine": "r_f7p"}]]
	for i in list.size():
		if not t_.mine(i): continue
		var what: String = list[i][0] + " " + list[i][1].get("mode", "")
		g.go(list[i][0], list[i][1])
		await frames(12)
		await sweep(what)
		if list[i][0] != "drive": continue
		# une fenêtre posée par-dessus la conduite, puis le panneau de vue
		g.go(list[i][0], list[i][1])
		await frames(6)
		g.current.pc._view_panel()
		UI.dialog(g.current, "Essai", UI.label("Texte", 20), [["Non", Callable()], ["Oui", Callable(), true]])
		await frames(3)
		await sweep(what + " avec fenêtre", "Oui")
	if t_.mine(0): await _repair()
	g.go("menu")
	await frames(2)

## Réparer : sur place, gratuite pour une voiture du catalogue, sur devis pour une voiture du parc.
func _repair() -> void:
	for mode in ["zone", "track", "ville"]:
		for own in [false, true]:
			g.go("menu")
			await frames(2)
			var args := {"mode": mode}
			g.data.cars = []
			g.data.money = 50000
			g.build = Build.new()
			if own:
				g.data.cars = [{"uid": "x1", "car": g.build.car_id, "km": 90000, "faults": [], "body": 0.7, "clean": 0.5, "known": [], "paid": 1000, "spent": 0, "build": g.build.to_dict()}]
				args.own = "x1"
			g.go("drive", args)
			await frames(8)
			var d = g.current
			var at: Vector2 = d.sim.pos + Vector2.from_angle(d.sim.yaw) * 1.5
			if d.town: d.town._put(at, d.sim.yaw, d.town.alt() + 0.3)
			elif d.pc.soft: d.pc.put(at, d.sim.yaw)
			else: d.sim.pos = at
			await frames(3)
			at = d.sim.pos
			d.sim.hurt.avant = 0.8; d.sim.wheel_off = true; d.sim.dead = true; d.sim.eng.running = false
			Crash.pierce(d.sim)
			var b: Button = d.find_children("*", "Button", true, false).filter(func(x): return x.text == "Réparer")[0]
			await click(b.get_global_rect().get_center())
			if own:
				bench.ok(d._bill != null and d.sim.dead, mode + " : le devis s'affiche avant de réparer")
				for y: Button in d._bill.find_children("*", "Button", true, false): if y.text == "Réparer": b = y
				await click(b.get_global_rect().get_center())
				var w: Dictionary = g.car_of(args.own)
				bench.ok(g.data.money < 50000 and w.body == 1.0 and w.faults.is_empty(), "%s : voiture du parc réparée pour %d €" % [mode, 50000 - g.data.money])
			await frames(6)
			bench.ok(Crash.total(d.sim) < 0.01 and not d.sim.dead and not d.sim.wheel_off and d.sim.eng.faults.is_empty() and d.sim.eng.running, "%s %s : voiture remise à neuf, moteur tournant" % [mode, own])
			bench.ok(d.sim.pos.distance_to(at) < 1.0 and d.pc.cluster.sim == d.sim, "%s %s : réparée sur place, à %.2f m" % [mode, own, d.sim.pos.distance_to(at)])

func frames(n: int) -> void:
	for i in n: await t.process_frame

func sweep(what: String, only := "") -> void:
	var s: Control = g.current
	var dead := []
	var n := 0
	# une fenêtre ouverte retient les clics : seuls ses boutons comptent
	var top: Control = s
	for c in s.get_children(): if c is ColorRect and c.visible and c.mouse_filter == Control.MOUSE_FILTER_STOP and c.size.x > s.size.x * 0.9 and c.size.y > s.size.y * 0.9: top = c
	for b in top.find_children("*", "BaseButton", true, false):
		if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled or b.get_viewport() != t.root: continue
		if only != "" and (not b is Button or b.text != only): continue
		var r: Rect2 = b.get_global_rect()
		var see := Rect2(Vector2.ZERO, s.size)
		var p: Node = b.get_parent()
		while p is Control:
			if p is ScrollContainer or p.clip_contents: see = see.intersection(p.get_global_rect())
			p = p.get_parent()
		r = r.intersection(see)
		if r.size.x < 6.0 or r.size.y < 6.0: continue
		for sg in ["pressed", "toggled"]:
			for c in b.get_signal_connection_list(sg): b.disconnect(sg, c.callable)
		var hit := [0]
		b.pressed.connect(func(): hit[0] += 1)
		await click(r.get_center())
		n += 1
		if hit[0] != 1: dead.append("%s %s" % [b.text if b is Button else b.name, r.get_center()])
	bench.ok(n > 0 and dead.is_empty(), "%s : %d boutons, sans réponse au clic : %s" % [what, n, ", ".join(dead)])
	print("  %s : %d boutons cliqués" % [what, n])

func click(at: Vector2) -> void:
	var x := t.root.get_final_transform() * at
	var m := InputEventMouseMotion.new()
	m.position = x; m.global_position = x
	t.root.push_input(m)
	for on in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if on else 0
		e.pressed = on
		e.position = x; e.global_position = x
		t.root.push_input(e)
		await t.process_frame
		await t.process_frame
