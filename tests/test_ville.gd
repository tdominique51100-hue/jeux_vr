extends RefCounted
## Reims : données, rues dégagées, itinéraires, circulation, et trajets entiers conduits par un pilote automatique.
const DT := 1.0 / 60.0
var g
var d
var t

func open(soft := true) -> void:
	g.data.soft = soft
	g.build = Build.new(); g.build.car_id = "p208"; g.build.engine_id = CarDB.C["p208"].engine
	g.go("drive", {"mode": "ville"})
	await t.process_frame; await t.process_frame
	d = g.current
	d.set_process(false)

func run(tt) -> void:
	t = tt
	await t.process_frame
	g = t.root.get_node("Game")
	g.save_locked = true
	g.data = g.defaults(); g.data.fullscreen = false
	t.change_scene_to_file("res://ui/main.tscn")
	await t.process_frame; await t.process_frame
	if t.mine(0): data(); await streets()
	if t.mine(1): await traffic(); await life()
	if t.mine(2): await bridges()
	if t.mine(2): await trips(["Basilique Saint-Remi", "Reims Arena"]); await walls()
	if t.mine(3): await trips(["Gare de Reims", "Parc de Champagne"]); await screen()
	g.go("menu")
	await t.process_frame; await t.process_frame
	t.ok(not Relief.on and Relief.nx == Relief.NX, "le relief du circuit est rendu en quittant la ville")

func data() -> void:
	var v := Ville.new()
	t.ok(v.edges() > 20000 and v.nodes.size() > 15000, "rues : %d" % v.edges())
	var names := {}
	var km := 0.0
	for e in v.edges():
		names[v.name_(e)] = true
		if v.drivable(e): km += v.len_[e] / 1000.0
	t.ok(names.size() > 1000 and km > 350.0, "%d noms de rue, %d km" % [names.size(), km])
	for n in ["Rue de Vesle", "Rue Libergier", "Avenue Jean Jaurès", "Boulevard Lundy", "Rue Chanzy", "Avenue de Laon", "Rue de Venise", "Place Royale"]: t.ok(names.has(n), "rue connue : " + n)
	t.ok(v.head.dest.size() == 14, "lieux : %d" % v.head.dest.size())
	var from := Vector2(-252, 152)
	for x in v.head.dest:
		var to := Vector2(x[1], x[2])
		var r := v.route(from, to)
		t.ok(not r.is_empty() and r.length >= from.distance_to(to) * 0.75 and r.length < from.distance_to(to) * 2.5 + 900.0, "itinéraire vers %s : %d m" % [x[0], r.get("length", -1)])
		if r.is_empty(): continue
		var gap := 0.0
		for i in range(1, r.line.size()): gap = maxf(gap, 0.0 if v.nearest((r.line[i] + r.line[i - 1]) * 0.5, Callable(), 12.0).get("d", 99.0) < 1.0 else 1.0)
		t.ok(gap == 0.0, "itinéraire vers %s : toujours sur une rue" % x[0])
	# jamais deux verts en travers au même carrefour
	var clash := 0
	for i in v.lights.size():
		for j in i:
			if Vector2(v.lights[i].x - v.lights[j].x, v.lights[i].y - v.lights[j].y).length() > 20.0 or v.light_at[i] != v.light_at[j]: continue
			if absf(cos(v.lights[i].z - v.lights[j].z)) > 0.3: continue
			for k in 50: if v.light(i, k) == 0 and v.light(j, k) == 0: clash += 1
	t.ok(v.lights.size() > 250 and clash == 0, "feux : %d, verts croisés : %d" % [v.lights.size(), clash])
	var bad := 0
	for i in int(v.head.nx):
		for j in int(v.head.nz):
			if (i + j) % 7 == 0 and v.tile(Vector2i(i, j)).is_empty(): bad += 1
	t.ok(bad == 0, "tuiles lisibles")
	# aucun sommet ne s'échappe de sa tuile : un triangle fou barrerait toute la ville
	var out := 0
	for i in int(v.head.nx):
		for j in int(v.head.nz):
			if (i * 3 + j) % 11 != 0: continue
			var q := v.tile(Vector2i(i, j))
			if q.has("sol") and (q.sol.get_aabb().size.x > v.head.t + 40.0 or q.sol.get_aabb().size.z > v.head.t + 40.0): out += 1
	t.ok(out == 0, "tuiles débordantes : %d" % out)
	v.relief()
	var lo := INF; var hi := -INF; var steep := 0.0
	for i in 90:
		for j in 90:
			var p := Vector2(-4300 + i * 96, -4300 + j * 96)
			lo = minf(lo, Relief.h(p)); hi = maxf(hi, Relief.h(p)); steep = maxf(steep, 1.0 - Relief.normal(p).y)
	t.ok(lo > -60.0 and hi < 120.0 and hi - lo > 25.0 and steep < 0.35, "relief de %.0f à %.0f m, pente %.3f" % [lo, hi, steep])
	Relief.off()

## Les chaussées sont libres : ni mur ni poteau dans la voie, et du bitume sous les roues.
func streets() -> void:
	await open(false)
	var v: Ville = d.town.v
	var c: Cite = d.town.city
	var soil := 0; var wall := 0; var post := 0; var n := 0
	var worst := ""
	var off := ""
	for q in [Vector2(-200, 100), Vector2(-500, -500), Vector2(600, 1100), Vector2(-1500, 900), Vector2(1700, -1200), Vector2(900, -2400), Vector2(-2300, -900)]:
		c.prime(q, 260.0)
		var seen := {}
		for i in range(-2, 3):
			for j in range(-2, 3):
				for e in v.around(q + Vector2(i, j) * 100.0):
					if seen.has(e) or not v.drivable(e): continue
					seen[e] = true
					var s := 1.0
					while s < v.len_[e]:
						var p: Vector2 = v.along(e, s)[0]
						var y := v.level(e, s)
						s += 4.0
						if p.distance_to(q) > 250.0: continue
						n += 1
						if y <= -Relief.HAUT and not c.ground(p) in [Ville.AS, Ville.PK]: soil += 1; off = "%s %s sol %d" % [v.name_(e), p, c.ground(p)]; if OS.has_environment("DBG"): print(off)
						if not c.walls(p, 0.95, y).is_empty(): wall += 1; worst = "%s %s" % [v.name_(e), p]
						if not c.posts(p, 1.0, y).filter(func(x): return x[0].distance_to(p) < 0.95).is_empty(): post += 1
	t.ok(n > 2500 and soil < n * 0.002, "bitume au milieu des rues : %d défauts sur %d, %s" % [soil, n, off])
	t.ok(wall < n * 0.002, "aucun mur dans les rues : %d sur %d, %s" % [wall, n, worst])
	t.ok(post < n * 0.004, "aucun poteau au milieu des rues : %d sur %d" % [post, n])

func traffic() -> void:
	await open(false)
	var c: Cite = d.town.city
	d.town._put(Vector2(252, 152), 0.0)
	c.cars.clear()
	var far := 0; var n := 0; var moved := 0.0; var in_wall := 0; var red := 0; var touch := 0
	var was := {}
	for i in 60 * 70:
		c.tick(DT, c.here, 0.0, 0.0)
		if i % 20 == 0: await t.process_frame
		for a in c.cars:
			if a.e < 0: was.erase(a); continue
			moved += a.v * DT
			if i % 10: continue
			n += 1
			if c.v.nearest(a.at, Callable(), 12.0).get("d", 99.0) > 5.5: far += 1
			if not c.walls(a.at, 0.6, a.y).is_empty(): in_wall += 1
			for b in c.cars:
				if b != a and b.e >= 0 and not Crash.overlap(Ville.plan(a.at), a.yaw, a.half * 0.9, Ville.plan(b.at), b.yaw, b.half * 0.9).is_empty(): touch += 1
			# feu franchi au rouge ?
			for k in c.v.on_edge.get(a.e, []):
				var l := c.v.lights[k]
				var f := Vector2(-cos(l.z), -sin(l.z))
				var x: float = (a.at - Vector2(l.x, l.y)).dot(f) + a.half.x
				if Vector2(-cos(a.yaw), sin(a.yaw)).dot(f) < 0.5: continue
				if x > 0.0 and x < 6.0 and was.get([a.car, k], -9.0) <= 0.0 and was.get([a.car, k], -9.0) > -6.0 and c.v.light(k, c.clock) == 2 and c.v.light(k, c.clock - 1.5) == 2: red += 1
				was[[a.car, k]] = x
	t.ok(n > 800 and moved / (n * 10 * DT) > 2.0, "circulation : %d relevés, %.1f m/s de moyenne" % [n, moved / maxf(n * 10 * DT, 1.0)])
	t.ok(far < n * 0.01, "les voitures restent sur la chaussée : %d écarts sur %d" % [far, n])
	t.ok(in_wall < n * 0.01, "aucune voiture dans un mur : %d sur %d" % [in_wall, n])
	t.ok(red <= 2, "feux respectés : %d franchis au rouge" % red)
	t.ok(touch < n * 0.02, "pas de voitures emmêlées : %d sur %d" % [touch, n])
	# une voiture percutée part, puis s'arrête
	var a: Dictionary = c.cars.filter(func(x): return x.e >= 0)[0]
	var p0: Vector2 = a.at
	c.strike(a, Vector2(6, 0), 1.0)
	for i in 150: c.tick(DT, c.here, 0.0, 0.0)
	t.ok(a.at.distance_to(p0) > 0.8 and a.vel.length() < 0.1, "voiture percutée déplacée de %.1f m" % a.at.distance_to(p0))

## Enseignes, plaques, tramway et passants.
func life() -> void:
	var c: Cite = d.town.city
	var r: Rue = c.rue
	c.quiet = false
	var ns := 0
	for k in r.signs: ns += r.signs[k].size()
	var np := 0
	var known := {}
	for e in c.v.edges(): known[c.v.name_(e)] = true
	var odd := 0
	for k in r.plates:
		for x in r.plates[k]:
			np += 1
			if not x[4].begins_with("#") and not known.has(x[4]): odd += 1
	t.ok(ns > 1500 and np > 1800 and odd == 0, "enseignes : %d, plaques de rue : %d" % [ns, np])
	t.ok(r.lines.size() == 2 and r.lines[0].len > 8000.0 and r.lines[1].len > 8000.0 and r.lines[0].stops.size() > 15 and r.lines[1].stops.size() > 15, "tramway : deux voies complètes, %d et %d arrêts" % [r.lines[0].stops.size(), r.lines[1].stops.size()])
	# une rame au complet : elle roule, marque ses arrêts, et s'arrête devant la voiture du joueur
	var l: Dictionary = r.lines[0]
	var tr: Dictionary = r.trams[0]
	for x in l.stops: if x[1].begins_with("Langlet"): tr.s = x[0] - 60.0
	tr.v = 8.0; tr.wait = 0.0; tr.done = -1.0
	var q := Rue._at(l, tr.s + 90.0) + Vector2(14, 0)
	c.prime(q, 250.0)
	var halt := 0.0
	var s0: float = tr.s
	for i in 1800:
		c.tick(DT, q, 0.0, 0.0)
		if tr.v < 0.05: halt += DT
	t.ok(halt > 10.0 and halt < 16.0 and tr.s > s0 + 80.0, "arrêt du tramway : %.0f s, puis départ" % halt)
	t.ok(tr.rake != null and tr.rake.node.visible and r.hulls(Rue._at(l, tr.s - 10.0), 6.0).size() > 0, "la rame proche est dessinée et solide")
	tr.s = s0 - 120.0; tr.v = 10.0; tr.wait = 0.0; tr.done = -1.0
	var me := Rue._at(l, tr.s + 45.0)
	for i in 600: c.tick(DT, me, 0.0, 0.0)
	t.ok(tr.v < 0.05 and Rue._at(l, tr.s).distance_to(me) > 2.5 and Rue._at(l, tr.s).distance_to(me) < 9.0, "le tramway s'arrête à %.1f m de la voiture" % Rue._at(l, tr.s).distance_to(me))
	# passants
	var n := 0
	var inside := 0
	var road := 0
	var walked := 0.0
	var cross := 0
	var jump := 0
	var g: Passants = r.gens
	# dans sept quartiers : jamais dans un immeuble ni contre un mur, sur la chaussée seulement pour traverser
	for place in [q, Vector2(-500, -260), Vector2(-700, -560), Vector2(600, 1100), Vector2(-1500, 900), Vector2(1700, -1200), Vector2(-2300, -900)]:
		c.prime(place, 250.0)
		for p in g.peds: p.e = -1
		var was := {}
		var had := {}
		var lives := {}
		for i in 420:
			c.tick(DT, place, 0.0, 0.0)
			if i % 14: continue
			if i % 84 == 0: await t.process_frame
			for k in g.peds.size():
				var p: Dictionary = g.peds[k]
				if p.e < 0: was.erase(k); continue
				n += 1; walked += p.go
				if was.has(k) and lives[k] == p.vies and was[k].distance_to(p.at) > 1.2:
					jump += 1
					print("saut de %.2f m, arête %d -> %d, fuite %.1f, écart %.2f, s %.2f/%.2f" % [was[k].distance_to(p.at), had.get(k, -1), p.e, p.flee, p.off, p.s, p.len])
				was[k] = p.at; had[k] = p.e; lives[k] = p.vies
				if c.ground(p.at) == Ville.BT or not c.walls(p.at, 0.10, p.y).is_empty(): inside += 1
				if g.kind(p.e) == Passants.TRAVERSEE: cross += 1
				elif p.ref <= -Relief.HAUT and g.kind(p.e) == Passants.TROTTOIR and c.ground(p.at) == Ville.AS:
					# au pied d'une traversée, on a déjà un pied sur la chaussée
					var near := false
					for m in range(g.near_d[p.a], g.near_d[p.a + 1]): near = near or g.kind(g.near_l[m]) == Passants.TRAVERSEE
					for m in range(g.near_d[p.b], g.near_d[p.b + 1]): near = near or g.kind(g.near_l[m]) == Passants.TRAVERSEE
					if not near:
						road += 1
						if OS.has_environment("DBG"): print(p.at, " ", g.pts[p.a], g.pts[p.b], " marge ", g.room(p.e), " off ", p.off, " fuite ", p.flee)
	t.ok(n > 1500 and walked / n > 0.7, "passants : %d relevés, %.1f m/s" % [n, walked / maxf(n, 1)])
	t.ok(inside <= n * 0.001, "aucun passant dans un immeuble ou un mur : %d sur %d" % [inside, n])
	t.ok(road <= n * 0.003 and cross > 0, "chaussée traversée aux passages seulement : %d écarts, %d traversées, sur %d" % [road, cross, n])
	t.ok(jump == 0, "les passants marchent sans sauter : %d" % jump)
	c.prime(q, 250.0)
	for p in g.peds: p.e = -1
	for i in 60: c.tick(DT, q, 0.0, 0.0)
	var hit := 0
	for p in g.peds.filter(func(x): return x.e >= 0).slice(0, 8):
		var f := Vector2.RIGHT
		var at: Vector2 = p.at - f * 22.0
		var close := 99.0
		for i in 120:
			at += f * 12.0 * DT
			c.tick(DT, at, PI, 12.0)
			var rel: Vector2 = p.at - at
			if absf(rel.dot(f)) < 2.1: close = minf(close, absf(rel.cross(f)))
		if close < 0.9: hit += 1
	t.ok(hit <= 1, "les passants s'écartent d'une voiture à 43 km/h : %d touché(s) sur 8" % hit)

## Les ponts : on passe dessus et dessous, aux deux étages, sans se heurter au tablier.
func bridges() -> void:
	await open(false)
	var v: Ville = d.town.v
	var c: Cite = d.town.city
	var best := []
	var n := 0
	var low := 0
	for e in v.edges():
		if not v.drivable(e): continue
		var s := 3.0
		while s < v.len_[e] - 3.0:
			var y := v.level(e, s)
			var p := Ville.plan(v.along(e, s)[0])
			s += 6.0
			if y <= -Relief.HAUT:
				# sous un tablier, la rue garde de la hauteur libre
				var dk := Relief.tablier(p)
				if not dk.is_empty() and dk[0] - Relief.h(p) > 1.0:
					n += 1
					if dk[0] - Relief.h(p) < 3.6: low += 1
				continue
			if y - Relief.h(p) > 4.5: best.append([y - Relief.h(p), e, s - 6.0])
	t.ok(best.size() > 60 and Relief.deck.size() / 9 > 800, "ponts routiers : %d points à plus de 4,5 m, %d pièces de tablier" % [best.size(), Relief.deck.size() / 9])
	t.ok(n > 60 and low < n * 0.06, "hauteur libre sous les ponts : %d points, %d trop bas" % [n, low])
	# rouler sur les grands axes, tous les 2 m : aucune bosse ni marche, ni sur les ponts ni dessous
	var road := 0
	var bump := 0
	var worst := [0.0, Vector2.ZERO, ""]
	for e in v.edges():
		if not v.kind(e) in ["motorway", "trunk", "primary", "secondary", "tertiary"] or v.len_[e] < 8.0: continue
		var y := v.level(e, 0.0)
		var p := Ville.plan(v.along(e, 0.0)[0])
		if absf(p.x) > 4250.0 or absf(p.y) > 4250.0: continue
		y = Relief.h(p, y) if y > -Relief.HAUT else Relief.h(p)
		var s := 2.0
		while s < v.len_[e]:
			p = Ville.plan(v.along(e, s)[0])
			var z := Relief.h(p, y)
			road += 1
			if absf(z - y) > 0.36:
				bump += 1
				if absf(z - y) > worst[0]: worst = [absf(z - y), v.along(e, s)[0], v.kind(e)]
				if OS.has_environment("DBG"): print("bosse %.2f m " % (z - y), v.along(e, s)[0], " ", v.kind(e), " ", v.name_(e))
			y = z
			s += 2.0
	t.ok(road > 60000 and bump < road * 0.0006 and worst[0] < 1.6, "grands axes sans bosse : %d relevés, %d secousses, la pire %.2f m en %s (%s)" % [road, bump, worst[0], worst[1], worst[2]])
	# aucun piéton possible sur une voie ferrée ni une voie rapide
	var g: Passants = c.rue.gens
	var fast := 0
	var rails := 0
	for l in g.link.size() / 3:
		var a := g.pts[g.link[l * 3]]
		var b := g.pts[g.link[l * 3 + 1]]
		if a.z > -900.0 or b.z > -900.0: continue
		var m := Vector2(a.x + b.x, a.y + b.y) * 0.5
		if l % 4 == 0 and absf(m.x) < 900.0 and absf(m.y) < 900.0 and c.tiles.has(v.key(m)) and c.ground(m) == Ville.BA: rails += 1
	for e in v.edges():
		if not v.kind(e) in ["motorway", "trunk"]: continue
		var s := 4.0
		while s < v.len_[e]:
			var q: Vector2 = v.along(e, s)[0]
			if v.level(e, s) <= -Relief.HAUT:
				var l := g.nearest(q, v.width(e) * 0.5, Relief.h(Ville.plan(q)))
				if l >= 0 and g.pts[g.link[l * 3]].z < -900.0: fast += 1
			s += 12.0
	t.ok(fast == 0 and rails == 0, "piétons tenus à l'écart : %d points sur voie rapide, %d sur ballast" % [fast, rails])
	# la voiture tient sur le tablier, puis passe dessous au même endroit
	best.sort_custom(func(a, b): return a[0] > b[0])
	var up := 0; var down := 0; var tried := 0
	var used := []
	for b in best:
		var a: Array = v.along(b[1], b[2])
		if tried >= 6 or used.any(func(u): return u.distance_to(a[0]) < 200.0): continue
		used.append(a[0]); tried += 1
		c.prime(a[0], 200.0)
		var p := Ville.plan(a[0])
		var y := v.level(b[1], b[2])
		d.town._put(p, Ville.plan(a[1]).angle(), y)
		for i in 40: d.town.drive(DT); d.town.height(DT)
		if absf(d.town.alt() - Relief.h(d.sim.pos, y)) < 0.4 and d.town.alt() > Relief.h(p) + 3.0: up += 1
		d.town._put(p, Ville.plan(a[1]).angle())
		for i in 10: d.town.drive(DT); d.town.height(DT)
		if absf(d.town.alt() - Relief.h(d.sim.pos)) < 0.9: down += 1
		elif OS.has_environment("DBG"): print(p, " alt ", d.town.alt(), " sol ", Relief.h(d.sim.pos), " pont ", y, " pos ", d.sim.pos, " v ", d.sim.vx)
	t.ok(tried >= 4 and up == tried and down == tried, "sur et sous %d ponts : %d dessus, %d dessous" % [tried, up, down])

## Conduit l'itinéraire jusqu'au bout. Rend {ok, time, hits, off}.
func pilot(goal: String, limit := 260.0) -> Dictionary:
	var tw = d.town
	d.restart()
	tw.city.quiet = true
	for c in tw.city.cars: c.e = -1; c.at = Vector2(1e6, 1e6); c.car.position.y = -300
	for x in tw.v.head.dest: if x[0] == goal: tw.set_goal({"name": x[0], "p": Vector2(x[1], x[2])})
	var s: CarSim = d.sim
	var r := {"ok": false, "time": 0.0, "hits": 0, "off": 0, "way": tw.way.length, "stuck": ""}
	var still := 0.0
	var n := 0
	while r.time < limit and not tw.goal.is_empty():
		var q := Ville.plan(s.pos)
		var run: float = tw._run(q)
		var line: PackedVector2Array = tw.way.line
		var at := func(x: float) -> Vector2:
			x = minf(x, tw.way.length - 0.1)
			var i: int = tw.way_i
			while i < line.size() - 2 and tw.way.cum[i + 1] < x: i += 1
			return line[i].lerp(line[i + 1], clampf((x - tw.way.cum[i]) / maxf(line[i].distance_to(line[i + 1]), 0.01), 0.0, 1.0))
		var f := Ville.plan(Vector2.from_angle(s.yaw))
		var look := 4.0 + maxf(s.vx, 0.0) * 0.45
		var to: Vector2 = at.call(run + look)
		var al := f.angle_to(to - q)
		var want := 14.0
		for k in [6.0, 12.0, 20.0, 30.0]:
			var b: float = absf((at.call(run + k) - at.call(run + k - 4.0) as Vector2).angle_to(at.call(run + k + 4.0) - at.call(run + k)))
			if b > 0.12: want = minf(want, sqrt(maxf(1.9 * 5.0 / b, 9.0) + maxf(k - 8.0, 0.0) * 5.0))
		if absf(al) > 0.9: want = 3.0
		s.steer = 1.0
		var top := s.wheel_angle()
		s.steer = clampf(-atan(2.0 * 2.55 * sin(al) / maxf(q.distance_to(to), 3.0)) / top, -1.0, 1.0)
		s.throttle = clampf((want - s.vx) * 0.4, 0.0, 0.7)
		s.brake = clampf((s.vx - want) * 0.25, 0.0, 0.8)
		tw.drive(DT)
		if tw.goal.is_empty(): r.ok = true; break
		var v0 := s.vx
		if d.pc: d.pc.collide(DT)
		else: tw.collide(DT)
		if v0 - s.vx > 0.8: r.hits += 1; r.stuck = "choc %s %s" % [q, tw.plate.text]
		if not tw.city.ground(q) in [Ville.AS, Ville.PK, Ville.SW, Ville.PL]: r.off += 1
		r.time += DT
		n += 1
		if n % 15 == 0: await t.process_frame
		still = still + DT if s.vx < 0.4 else 0.0
		if still > 9.0: r.stuck = "arrêt %s %s" % [q, tw.plate.text]; break
	return r

func trips(list: Array) -> void:
	await open(false)
	for x in list: judge(x, await pilot(x), "")

func judge(x: String, r: Dictionary, note: String) -> void:
	t.ok(r.ok, "trajet vers %s%s : %d m en %d s, %s" % [x, note, r.way, r.time, r.stuck])
	t.ok(r.hits <= 1, "trajet vers %s%s : %d chocs, %s" % [x, note, r.hits, r.stuck])
	t.ok(r.off < r.time * 60.0 * 0.05, "trajet vers %s%s : %d images hors chaussée" % [x, note, r.off])

## Lancée de travers dans les façades, la voiture ne traverse jamais un mur.
func walls() -> void:
	var tw = d.town
	tw.city.quiet = true
	var s: CarSim = d.sim
	for k in 8:
		tw._put(Vector2(252, 152), k * TAU / 8.0 + 0.2)
		s.vx = 22.0; s.wf = 22.0 / s.radius; s.wr = s.wf
		var cross := 0
		for i in 240:
			s.throttle = 0.5; s.brake = 0.0; s.steer = 0.0
			var a := Ville.plan(s.pos)
			tw.drive(DT); tw.collide(DT)
			var b := Ville.plan(s.pos)
			for w in tw.city.walls(b, 3.0): if Geometry2D.segment_intersects_segment(a, b, w[0], w[1]) != null: cross += 1
			if i % 30 == 0: await t.process_frame
		t.ok(cross == 0 and is_finite(s.vx), "direction %d : aucun mur traversé" % k)

## Plan ouvert : la voiture s'arrête et ne recule pas, qu'elle parte arrêtée, lancée ou en marche arrière.
func stay(tw) -> void:
	for v0: float in [0.0, 12.0, -3.0]:
		d.restart()
		var s: CarSim = d.sim
		s.vx = v0; s.wf = v0 / s.radius; s.wr = s.wf
		if v0 < 0.0: s.gear = -1
		tw.open_map()
		for i in 300:
			d._process(DT)
			if i % 15 == 0: await t.process_frame
		var p := s.pos
		for i in 120: d._process(DT)
		t.ok(s.gear > 0 and absf(s.vx) < 0.1 and p.distance_to(s.pos) < 0.05, "plan ouvert à %d km/h : vitesse %.2f, rapport %d, glisse %.2f m" % [v0 * 3.6, s.vx, s.gear, p.distance_to(s.pos)])
		tw.close_map()
	d.restart()

func screen() -> void:
	var tw = d.town
	d.restart()
	tw._guide(Ville.plan(d.sim.pos))
	t.ok(tw.plate.text == "Rue Libergier" and tw.sign_.visible, "plaque de rue : " + tw.plate.text)
	await stay(tw)
	tw.open_map()
	await t.process_frame; await t.process_frame
	var m: CityMap = tw.big
	t.ok(m != null, "le plan s'ouvre")
	var q := Vector2(-705, -520)
	m.pick((q - m.at) * m.zoom + m._mid())
	t.ok(tw.big == null and not tw.goal.is_empty() and tw.goal.p.distance_to(q) < 130.0, "toucher le plan lance l'itinéraire")
	tw._guide(Ville.plan(d.sim.pos))
	t.ok(tw.turn_.text.contains("dans") and tw.turn_.text.contains("m"), "consigne : " + tw.turn_.text.replace("\n", " / "))
	tw._put(Vector2(300, 250), 1.0)
	tw.rescue()
	var n: Dictionary = tw.v.nearest(Ville.plan(d.sim.pos), tw.v.drivable, 20.0)
	t.ok(not n.is_empty() and n.d < 3.0, "remise sur la route")
