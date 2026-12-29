class_name Crash
extends RefCounted
## Chocs dans le plan : boîte orientée de la voiture contre boîtes fixes ou glissières.

## Recouvrement de deux boîtes orientées. Rend {} ou {n (vers la voiture), depth, p}.
static func overlap(p: Vector2, yaw: float, half: Vector2, c: Vector2, ang: float, h: Vector2) -> Dictionary:
	if p.distance_squared_to(c) > pow(half.length() + h.length(), 2.0): return {}
	var ax := [Vector2.from_angle(yaw), Vector2.from_angle(yaw + PI / 2), Vector2.from_angle(ang), Vector2.from_angle(ang + PI / 2)]
	var d := p - c
	var best := INF
	var n := Vector2.ZERO
	var from_box := false
	for i in 4:
		var a: Vector2 = ax[i]
		var ra := half.x * absf(a.dot(ax[0])) + half.y * absf(a.dot(ax[1]))
		var rb := h.x * absf(a.dot(ax[2])) + h.y * absf(a.dot(ax[3]))
		var o := ra + rb - absf(d.dot(a))
		if o <= 0.0: return {}
		if o < best - 1e-4: best = o; n = a * (1.0 if d.dot(a) >= 0.0 else -1.0); from_box = i > 1
	# point de contact : coins de l'une à l'intérieur de l'autre
	var pts := []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var q: Vector2 = p + ax[0] * half.x * sx + ax[1] * half.y * sy
			var r := q - c
			if absf(r.dot(ax[2])) <= h.x + 0.02 and absf(r.dot(ax[3])) <= h.y + 0.02: pts.append(q)
			var q2: Vector2 = c + ax[2] * h.x * sx + ax[3] * h.y * sy
			var r2 := q2 - p
			if absf(r2.dot(ax[0])) <= half.x + 0.02 and absf(r2.dot(ax[1])) <= half.y + 0.02: pts.append(q2)
	var m := Vector2.ZERO
	for q in pts: m += q
	m = m / pts.size() if not pts.is_empty() else p - n * half.y
	return {"n": n, "depth": best, "p": m, "wide": from_box}

## Impulsion au point p, normale n vers la voiture. Rend la variation de vitesse normale en m/s.
static func bounce(s: CarSim, n: Vector2, p: Vector2, e := 0.12, mu := 0.35) -> float:
	var r := p - s.pos
	var v := Vector2(s.vx, s.vy).rotated(s.yaw)
	var vp := v + Vector2(-r.y, r.x) * s.yaw_rate
	var vn := vp.dot(n)
	if vn >= 0.0: return 0.0
	var t := n.orthogonal()
	var kn := 1.0 / s.m + pow(r.cross(n), 2.0) / s.iz
	var j := -(1.0 + e) * vn / kn
	var kt := 1.0 / s.m + pow(r.cross(t), 2.0) / s.iz
	var jt := clampf(-vp.dot(t) / kt, -mu * j, mu * j)
	var imp := n * j + t * jt
	v += imp / s.m
	s.yaw_rate = clampf(s.yaw_rate + r.cross(imp) / s.iz, -9.0, 9.0)
	var l := v.rotated(-s.yaw)
	s.vx = l.x; s.vy = l.y
	return j / s.m

## Conséquences mécaniques d'un choc : dv en m/s, point dans le repère voiture (x avant, y gauche).
static func damage(s: CarSim, dv: float, q: Vector2, half: Vector2) -> void:
	if dv < 2.0: return
	var k := pow((dv - 1.5) / 16.0, 1.4)
	var side := "avant" if q.x > half.x * 0.55 else ("arriere" if q.x < -half.x * 0.55 else ("gauche" if q.y > 0.0 else "droite"))
	s.hurt[side] = minf(s.hurt[side] + k, 1.0)
	# train roulant proche du choc
	if absf(q.x) > half.x * 0.35 and k > 0.10:
		s.align = clampf(s.align + signf(q.y + 0.001) * -k * 0.5, -1.0, 1.0)
	effects(s, side)

## Le carter d'huile touche le sol ou la traverse : il se perce et le moteur se vide.
static func pierce(s: CarSim) -> void:
	if not FaultDB.possible(s.eng.spec, "carter_perce") or s.eng.faults.any(func(f): return f.id == "carter_perce"): return
	var before := s.eng.oil_l
	s.eng.add_fault("carter_perce", 0, 1.0)
	s.eng.oil_l = before
	s.event.emit("Carter d'huile percé : coupez le moteur, il se vide.")

## Suites mécaniques d'un côté enfoncé.
static func effects(s: CarSim, side: String) -> void:
	var where: int = s.build.car().pos
	var near := side == ("avant" if where == 0 else "arriere") or where == 1 and side in ["gauche", "droite"]
	if near and not s.eng.spec.is_ev():
		if s.hurt[side] > 0.22 and FaultDB.possible(s.eng.spec, "radiateur") and not s.eng.faults.any(func(f): return f.id == "radiateur"):
			s.eng.add_fault("radiateur", 0, 1.0)
			if FaultDB.possible(s.eng.spec, "fuite_ldr"): s.eng.add_fault("fuite_ldr", 0, 1.0)
			s.event.emit("Radiateur percé : la température va monter.")
		if s.hurt[side] > 0.50: pierce(s)
		if s.hurt[side] > 0.75 and s.eng.running:
			s.eng.running = false
			s.dead = true
			s.event.emit("Moteur arraché de ses supports : il ne repartira pas.")
	if absf(s.align) > 0.55 and not s.wheel_off:
		s.wheel_off = true
		s.event.emit("Train roulant plié : la voiture ne tient plus sa ligne.")

static func total(s: CarSim) -> float:
	var t := 0.0
	for k in s.hurt: t += s.hurt[k]
	return clampf(t / 2.0, 0.0, 1.0)
