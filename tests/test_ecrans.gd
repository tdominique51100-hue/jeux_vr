extends RefCounted
## Écrans, sauvegarde, campagne jouable de bout en bout, défis faisables, circuit bouclable.
var g

func run(t) -> void:
	g = t.root.get_node("Game")
	if t.shard == 0: await screens(t)
	if t.shard == 1 % t.shards: saves(t)
	campaign(t)
	views(t)
	challenges(t)
	laps(t)

func frames(t, n: int) -> void:
	for i in n: await t.process_frame

func screens(t) -> void:
	await frames(t, 1)
	t.root.add_child(load("res://ui/main.tscn").instantiate())
	await frames(t, 2)
	t.ok(g.current_name == "menu", "le jeu s'ouvre sur le menu")
	g.data = g.defaults()
	for s in [["settings", {}], ["campaign", {}], ["garage", {}], ["bench", {"mode": "start", "engine": "ev_leaf"}], ["bench", {"mode": "sandbox", "engine": "z_13b"}],
		["bench", {"mode": "start"}], ["design", {}], ["market", {}], ["drive", {"mode": "drag"}], ["drive", {"mode": "track"}]]:
		g.go(s[0], s[1])
		await frames(t, 4)
		t.ok(g.current_name == s[0] and g.current.is_inside_tree(), "écran %s ouvert" % s[0])
		t.ok(g.current.size.x > 600, "écran %s à la bonne taille" % s[0])
	await trades(t)
	await custom(t)
	# atelier : tous les onglets
	g.go("bench", {"mode": "sandbox", "engine": "b_m57"})
	await frames(t, 2)
	var b = g.current
	for tab in ["Pannes", "Réglages", "Mesures", "Pièces", "Banc"]:
		b.show_tab(tab)
		t.ok(b.panel_body.get_child_count() > 0, "onglet " + tab)
	# démontage complet, refus de démarrer, remontage
	await b._remove_chain("pistons")
	t.ok(b.sim.removed.has("pistons"), "dépose jusqu'aux pistons")
	t.ok(b.ev.removed.size() == b.sim.removed.size(), "la vue suit la dépose")
	b.sim.ignition = true
	t.ok(b._status() != "", "un moteur incomplet explique son refus")
	b.sim.ignition = false
	await b._refit_all()
	t.ok(b.sim.removed.is_empty(), "tout se remonte")
	# batterie vide : le joueur est prévenu
	b.sim.soc = 0.0
	b.sim.add_fault("batterie", 0, 1.0)
	b.sim.ignition = true
	b.sim.starter = true
	for i in 60: b.sim.advance(0.016)
	b.sim.starter = true
	t.ok(not b.sim.running and b._status() != "", "batterie vide expliquée : " + b._status())
	await touch(t)
	# réparation complète d'un client jusqu'à la paie
	var job := CampaignDB.find("80a")
	g.go("bench", {"mode": "job", "job": job})
	await frames(t, 2)
	b = g.current
	await b._measure("visuel", 0)
	var part: String = FaultDB.part(job.faults[0].id)
	await b._deliver()
	t.ok(not g.data.done.has("80a"), "une voiture encore en panne n'est pas payée")
	for c in b.get_children(): if c is ColorRect: c.queue_free()
	await b._remove_chain(part)
	b._replace(part)
	await b._refit_all()
	var before: int = g.data.money
	await b._deliver()
	t.ok(g.data.done.has("80a"), "mission réussie enregistrée")
	t.ok(g.data.money > before, "le client paie : %d" % (g.data.money - before))
	# mise en arrière-plan : son coupé
	g._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.ok(AudioServer.is_bus_mute(0), "arrière-plan : son coupé")
	g._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	t.ok(not AudioServer.is_bus_mute(0), "retour : son rétabli")
	g.go("menu")
	await frames(t, 2)

func finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i; e.position = p; e.pressed = down
	Input.parse_input_event(e)

## Appui d'un vrai doigt : il glisse un peu avant de se lever. mv en points d'écran du jeu.
func slide(t, c: Control, mv: Vector2, at := Vector2(0.5, 0.5)) -> void:
	var xf: Transform2D = t.root.get_final_transform()
	var p: Vector2 = c.global_position + c.size * at
	finger(0, xf * p, true); await frames(t, 2)
	for i in 4:
		var e := InputEventScreenDrag.new()
		e.index = 0; e.position = xf * (p + mv * (i + 1) / 4.0); e.relative = xf.basis_xform(mv / 4.0)
		Input.parse_input_event(e); await frames(t, 1)
	finger(0, xf * (p + mv), false); await frames(t, 4)

func veil() -> Control:
	for c in g.current.get_children(): if c is ColorRect and not c.is_queued_for_deletion(): return c
	return null

## Personnaliser une voiture au doigt : boîte, châssis, voiture, et tout doit être gardé.
func custom(t) -> void:
	g.challenge = {}
	g.build = Build.new()
	g.go("garage", {"tab": "Boîte"})
	await frames(t, 4)
	var n := 0
	for k in Build.GEARBOXES:
		var bt: Button = g.current.body.find_children("*", "Button", true, false)[n]
		await slide(t, bt, [Vector2(3, 2), Vector2(4, 13), Vector2(0, -14)][n % 3])
		t.ok(g.build.gearbox == k, "boîte %s choisie au doigt : %s" % [k, g.build.gearbox])
		n += 1
	g.current.set("tab", "Châssis"); g.current._refresh()
	await frames(t, 3)
	var keys := ["tyres", "cooler", "drive", "brakes", "susp", "diet"]
	for i in keys.size():
		var ch: Choice = g.current.body.find_children("*", "Choice", true, false)[i]
		(g.current.body.get_child(0) as ScrollContainer).ensure_control_visible(ch)
		await frames(t, 2)
		var was: String = g.build.get(keys[i])
		await slide(t, ch, Vector2(4, 13))
		t.ok(veil() != null, "%s : la liste s'ouvre" % keys[i])
		if veil() == null: continue
		await slide(t, veil().find_children("*", "Button", true, false)[1], Vector2(3, -12))
		t.ok(veil() == null and g.build.get(keys[i]) != was, "%s changé au doigt : %s" % [keys[i], g.build.get(keys[i])])
	g.current.set("tab", "Voiture"); g.current._refresh()
	await frames(t, 3)
	for b: Button in g.current.body.find_children("*", "Button", true, false):
		if b.text.begins_with("Compacte"): await slide(t, b, Vector2(4, 13)); break
	t.ok(g.build.car_id == "compacte", "voiture changée au doigt")
	for i in 900:
		if g.current._now[1] > 0.0 and g.current._probe == null and g.current._wait <= 0.0: break
		await t.process_frame
	t.ok(g.current._now[1] > 5.0, "temps mesuré : %s" % [g.current._now])
	g.current.set("tab", "Boîte"); g.build.gear_k = [1.1, 1.0, 1.0, 1.0, 1.0, 0.9, 1.0]; g.current._refresh()
	t.ok(g.build.gears()[0] > g.build.gears_base()[0], "premier rapport raccourci")
	var c := Build.from_dict(JSON.parse_string(JSON.stringify(g.build.to_dict())))
	for k in Build.KEYS: t.ok(str(c.get(k)) == str(g.build.get(k)), "%s gardé après sauvegarde" % k)
	g.go("drive", {"mode": "track"})
	await frames(t, 4)
	t.ok(g.current.sim.box == g.build.BOX.get(g.build.gearbox, "man"), "la boîte choisie est au volant")
	g.build = Build.new()

## Métiers au doigt : dessiner un moteur, le faire tourner, le monter ; acheter une voiture, la réparer, l'essayer, la vendre.
func trades(t) -> void:
	g.data = g.defaults()
	g.go("design", {})
	await frames(t, 3)
	var s = g.current
	var xf: Transform2D = t.root.get_final_transform()
	var pr: Vector2 = xf * s.btn_run.get_global_rect().get_center()
	finger(0, pr, true); await frames(t, 2); finger(0, pr, false); await frames(t, 2)
	t.ok(s._live, "le doigt démarre le prototype")
	for i in 600:
		if s.sim.running: break
		s.sim.advance(0.016)
	t.ok(s.sim.running, "le prototype tourne")
	var idle: float = s.sim.rpm
	finger(1, xf * (s.pad_gas.global_position + Vector2(40, 60)), true)
	await frames(t, 2)
	t.ok(s.sim.pedal > 0.4, "gaz au doigt : %.2f" % s.sim.pedal)
	for i in 60: s.sim.advance(0.016)
	t.ok(s.sim.rpm > idle + 500, "il prend ses tours : %d" % s.sim.rpm)
	finger(1, Vector2.ZERO, false)
	s._put("layout", Designer.LAYOUTS.keys()[-1], true)
	s._put("bore", 90.0)
	for i in 200:
		await t.process_frame
		if s._dirty <= 0.0: break
	s._library(); s._briefs()
	await frames(t, 2)
	var inside: Rect2 = s.get_global_rect()
	for p in [s.left.get_parent(), s.right.get_parent(), s.pad_gas, s.btn_run]: t.ok(inside.encloses(p.get_global_rect()), "bureau d'études dans l'écran")
	t.ok(not s.left.get_parent().get_global_rect().intersects(s.btn_run.get_global_rect()) and not s.right.get_parent().get_global_rect().intersects(s.pad_gas.get_global_rect()), "commandes hors des panneaux")
	s._mount()
	await frames(t, 3)
	t.ok(g.current_name == "garage" and g.build.engine_id.begins_with("perso_"), "la création arrive au garage")
	g.go("drive", {"mode": "track"})
	await frames(t, 3)
	t.ok(g.current.is_inside_tree(), "elle roule")
	g.data.money = 200000
	g.go("market", {})
	await frames(t, 3)
	s = g.current
	t.ok(s._list and not g.data.ads.is_empty() and s.car != null, "annonces présentes")
	for n in ["Cotes", "Mon parc", "Annonces"]: s.tab = n; s._list(); s._side()
	var o: Dictionary = s.pick
	for k in [["body", 0], ["test", 40], ["valise", 180]]: s._inspect(o, k[0], k[1])
	t.ok(o.known.size() == o.faults.size(), "contrôle complet : tout est connu")
	s._haggle(o, o.ask)
	t.ok(g.data.cars.size() == 1 and s.tab == "Mon parc", "voiture achetée")
	await frames(t, 2)
	for w in [["bench", {"mode": "job", "own": o.uid, "job": {"id": "own", "engine": o.build.engine_id, "faults": o.faults.duplicate(true), "client": "x", "story": "y"}}], ["garage", {"own": o.uid}], ["drive", {"mode": "track", "own": o.uid}]]:
		if w[0] != "bench": g.build = Build.from_dict(o.build)
		g.go(w[0], w[1])
		await frames(t, 4)
		t.ok(g.current_name == w[0], "voiture du parc : " + w[0])
		g.current.back()
		await frames(t, 3)
		t.ok(g.current_name == "market" and g.current.tab == "Mon parc", "retour au parc depuis " + w[0])
	s = g.current
	s.offer = Market.buyer(o, g.data.day, s.rng)
	s._side()
	var cash: int = g.data.money
	s._sell(o)
	t.ok(g.data.cars.is_empty() and g.data.money > cash, "voiture vendue")
	g.data = g.defaults()
	g.build = Build.new()

## Vrais touchers : démarreur et gaz à deux doigts, tap sur une pièce, bouton qui ne traverse pas.
func touch(t) -> void:
	g.go("bench", {"mode": "sandbox", "engine": "b_s54"})
	await frames(t, 4)
	var b = g.current
	b.sim.warm_up()
	b.sim.rpm = 0.0; b.sim.running = false
	b.btn_key.button_pressed = true
	var xf: Transform2D = t.root.get_final_transform()
	var ps: Vector2 = xf * b.pad_start.get_global_rect().get_center()
	var pg: Vector2 = xf * b.pad_gas.get_global_rect().get_center()
	finger(0, ps, true)
	await frames(t, 2)
	t.ok(b.pad_start.held(), "doigt 1 sur le démarreur")
	finger(1, pg, true)
	await frames(t, 2)
	t.ok(b.pad_start.held() and b.pad_gas.held(), "deux doigts à la fois")
	for i in 400:
		if b.sim.running: break
		b.sim.advance(0.016)
	t.ok(b.sim.running, "le moteur démarre au doigt")
	finger(0, ps, false); finger(1, pg, false)
	await frames(t, 2)
	t.ok(not b.pad_start.held() and not b.pad_gas.held(), "doigts levés")
	b.btn_key.button_pressed = false
	await frames(t, 2)
	var pt: Vector2 = xf * b.cam.unproject_position(b.ev.parts.couvre_culasse.global_position + Vector3(0, 0.3, 0))
	b.sel = ""
	finger(0, pt, true); await frames(t, 2); finger(0, pt, false); await frames(t, 2)
	t.ok(b.sel != "", "toucher le moteur choisit une pièce : " + b.sel)
	b.sel = ""
	var pv: Vector2 = xf * b.view_btns[1].get_global_rect().get_center()
	finger(0, pv, true); await frames(t, 2); finger(0, pv, false); await frames(t, 2)
	t.ok(b.sel == "" and b.view_btns[1].button_pressed, "un bouton réagit et ne traverse pas vers la 3D")
	# circuit : volant et gaz ensemble
	g.go("drive", {"mode": "track"})
	await frames(t, 3)
	b = g.current
	finger(0, xf * b.pads.left.get_global_rect().get_center(), true)
	finger(1, xf * b.pads.gas.get_global_rect().get_center(), true)
	await frames(t, 3)
	t.ok(b.pads.left.held() and b.pads.gas.held(), "volant et gaz ensemble")
	finger(0, Vector2.ZERO, false); finger(1, Vector2.ZERO, false)
	await frames(t, 2)

func saves(t) -> void:
	var p := "user://test_save.json"
	for txt in ["", "{", "[]", "null", "{\"money\":\"riche\",\"rep\":12.0,\"build\":{\"car_id\":\"soucoupe\",\"tune\":4}}", "{\"data\":1}"]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(txt); f.close()
		var d: Dictionary = g.load_save(p)
		t.ok(d.money == 1200 and d.has("tools"), "sauvegarde abîmée tolérée : " + txt)
		t.ok(Build.from_dict(d.build).spec() != null, "voiture valide malgré tout")
	DirAccess.remove_absolute(p)
	t.ok(g.load_save("user://absente.json").money == 1200, "première ouverture")

func campaign(t) -> void:
	var i := -1
	var ids := {}
	for c in CampaignDB.CHAPTERS:
		for raw in c.missions:
			i += 1
			t.ok(not ids.has(raw[0]), "identifiant unique " + raw[0])
			ids[raw[0]] = 1
			if t.mine(i): job(t, CampaignDB.mission(raw), raw[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for k in 16:
		var j := CampaignDB.random_job(rng, 60)
		if t.mine(k): job(t, j, "aléatoire %s %s" % [j.engine, str(j.faults)])
	# la réputation gagnable ouvre bien tous les chapitres
	var rep := 0
	for c in CampaignDB.CHAPTERS:
		t.ok(rep >= c.rep, "%s accessible (%d/%d) à deux étoiles" % [c.name, rep, c.rep])
		rep += c.missions.size() * 3

func job(t, j: Dictionary, nm: String) -> void:
	var s := EngineDB.get_spec(j.engine)
	t.ok(s != null, nm + " moteur connu")
	if s == null: return
	t.ok(not j.faults.is_empty(), nm + " a une panne")
	var e := EngineSim.new(s)
	for f in j.faults:
		t.ok(f.id in FaultDB.possible_for(s), "%s : %s possible sur %s" % [nm, f.id, s.id])
		t.ok(f.cyl < maxi(s.cyl, 1), nm + " cylindre existant")
		e.add_fault(f.id, f.cyl, f.sev)
	t.ok(not Diagnostics.validate(e).ok, nm + " : la panne se voit à l'essai")
	var q := CampaignDB.quote(j)
	for f in j.faults: e.replace_part(FaultDB.part(f.id))
	var r := Diagnostics.validate(e)
	t.ok(r.ok, "%s : réparable %s" % [nm, str(r.lines.slice(0, 3))])
	t.ok(q.pay - q.parts > 60, "%s : rentable (%d)" % [nm, q.pay - q.parts])
	t.ok(q.hours + 1.0 < q.allotted, nm + " : faisable dans le temps vendu")

func views(t) -> void:
	var i := -1
	for s in EngineDB.all():
		i += 1
		if not t.mine(i): continue
		var v := EngineView.new()
		t.root.add_child(v)
		v.setup(s)
		for p in Parts.list(s): t.ok(v.parts.has(p), "%s : pièce 3D %s" % [s.id, p])
		v.free()
	i = -1
	for id in CarDB.C:
		i += 1
		if not t.mine(i): continue
		var b := Build.new()
		b.car_id = id
		b.engine_id = "w_16"
		b.wing = 0.5
		var c := CarView.new()
		t.root.add_child(c)
		c.setup(b)
		t.ok(c.wheels.size() == 4, id + " a quatre roues")
		var wb: float = c.wheels[2][0].position.x - c.wheels[0][0].position.x
		t.ok(absf(wb - CarDB.C[id].wb) < 0.35, "%s empattement 3D %.2f / %.2f" % [id, wb, CarDB.C[id].wb])
		c.free()

## Une préparation qui réussit chaque défi, budget compris.
const SOLVE := {
	"80z": {"engine_id": "v_18t", "tyres": "sport", "diet": "leger", "gearbox": "renforcee"},
	"90z": {"engine_id": "h_f20", "tune": {"cams": 0.5, "exhaust": true}},
	"00z": {"engine_id": "h_f20", "tyres": "sport", "gearbox": "renforcee", "cooler": "grand"},
	"10z": {"engine_id": "t_2jz", "tyres": "drag", "gearbox": "renforcee", "cooler": "grand", "diet": "course", "tune": {"boost": 0.8, "forged": true, "octane": 102.0}},
	"20z": {"engine_id": "g_ls3", "tyres": "drag", "gearbox": "renforcee", "cooler": "grand", "diet": "leger"},
	"psaz": {"engine_id": "p_ep6pse", "tyres": "sport", "gearbox": "renforcee", "diet": "leger", "drive": "AWD"},
	"30z": {"engine_id": "g_ls3", "tyres": "drag", "gearbox": "sequentielle", "cooler": "grand", "diet": "course", "drive": "AWD", "tune": {"turbo_kit": 0.5, "forged": true, "octane": 112.0}}}

func challenges(t) -> void:
	var i := -1
	for c in CampaignDB.CHAPTERS:
		i += 1
		if not t.mine(i): continue
		var z: Dictionary = c.challenge
		var b := Build.from_dict({"car_id": z.car, "engine_id": CarDB.C[z.car].engine})
		if z.kind == "hp":
			t.ok(b.spec().hp < z.value, z.id + " : pas gagné d'avance")
		else:
			var r0: float = CarSim.drag_run(b)[z.kind]
			t.ok(r0 < 0.0 or r0 > z.value, "%s : pas gagné d'avance (%.1f)" % [z.id, r0])
		var sol: Dictionary = SOLVE[z.id]
		for k in sol:
			if k == "tune": b.tune.merge(sol.tune, true)
			else: b.set(k, sol[k])
		t.ok(b.cost() <= z.budget, "%s : budget %d / %d" % [z.id, b.cost(), z.budget])
		if z.kind == "hp":
			var e := b.make_engine()
			e.warm_up()
			var p := 0.0
			for x in e.dyno_run(): p = maxf(p, x.z)
			t.ok(p >= z.value, "%s : faisable, %d ch" % [z.id, p])
		else:
			var r := CarSim.drag_run(b)
			t.ok(r[z.kind] > 0.0 and r[z.kind] <= z.value and r.broken == "", "%s : faisable, %.2f pour %.1f %s" % [z.id, r[z.kind], z.value, r.broken])

## Pilote automatique : poursuite d'un point et freinage selon la courbure à venir.
func laps(t) -> void:
	var set_ := [["cita", "r_c1j"], ["gt", "n_rb26"], ["supercar", "w_16"], ["deuche", "p_a06"], ["electrique", "ev_tesla"], ["roadster", "w_16"], ["arriere", "c_6bt"], ["pickup", "e_f140"]]
	for i in set_.size():
		if not t.mine(i): continue
		var b := Build.new()
		b.car_id = set_[i][0]; b.engine_id = set_[i][1]
		b.gearbox = "sequentielle"; b.cooler = "course"
		var tr := Track.new()
		var c := CarSim.new(b)
		c.ready_to_go()
		c.traction = true
		c.stability = true
		c.pos = tr.pts[0]
		c.yaw = tr.dirs[0].angle()
		var off := 0.0
		var tm := 0.0
		while tr.lap < 1 and tm < 160.0:
			var n := tr.pts.size()
			var vt := 90.0
			for k in 45:
				var cu := absf(tr.curvature(tr.idx + k))
				vt = minf(vt, sqrt(c.mu * 9.81 * 0.62 / maxf(cu, 0.0005) + 2.0 * 5.0 * k * Track.STEP))
			var look := tr.pts[(tr.idx + 2 + int(c.vx * 0.16)) % n] - c.pos
			var a := wrapf(look.angle() - c.yaw, -PI, PI)
			c.steer = 1.0
			c.steer = clampf(2.0 * b.car().wb * sin(a) / look.length() / c.wheel_angle(), -1.0, 1.0)
			c.throttle = clampf((vt - c.vx) * 0.4, 0.0, 1.0)
			c.brake = clampf((c.vx - vt - 0.5) * 0.35, 0.0, 1.0)
			c.advance(0.01)
			tr.update(c.pos, 0.01)
			tm += 0.01
			off = maxf(off, absf(tr.offset(c.pos)))
			if not is_finite(c.pos.x): break
		t.ok(is_finite(c.pos.x) and is_finite(c.vx), "%s+%s : physique finie" % set_[i])
		t.ok(tr.lap == 1, "%s+%s : boucle un tour" % set_[i])
		print("  %s+%s : %.1f s, écart maxi %.1f m" % [set_[i][0], set_[i][1], tm, off])
