class_name Track
extends RefCounted
## Tracé fermé en repère simulation (x, y en mètres) et chronométrage.
const CTRL := [Vector2(0, 0), Vector2(180, 0), Vector2(360, 4), Vector2(470, 40), Vector2(500, 130), Vector2(440, 200), Vector2(350, 190), Vector2(290, 230),
	Vector2(300, 310), Vector2(250, 370), Vector2(150, 350), Vector2(110, 270), Vector2(40, 240), Vector2(-50, 290), Vector2(-150, 280), Vector2(-190, 190),
	Vector2(-150, 110), Vector2(-190, 50), Vector2(-130, 2)]
const HALF := 6.0
const STEP := 4.0
var pts := PackedVector2Array()
var dirs := PackedVector2Array()
var length := 0.0
var idx := 0             ## échantillon le plus proche de la voiture
var lap_t := 0.0
var last := 0.0
var best := 0.0
var lap := 0
var _gate := false

func _init() -> void:
	var raw := PackedVector2Array()
	var n := CTRL.size()
	for i in n:
		for k in 40: raw.append(CTRL[i].cubic_interpolate(CTRL[(i + 1) % n], CTRL[(i - 1 + n) % n], CTRL[(i + 2) % n], k / 40.0))
	# rééchantillonnage à pas constant
	var acc := 0.0
	pts.append(raw[0])
	for i in raw.size():
		var a := raw[i]
		var b := raw[(i + 1) % raw.size()]
		var d := a.distance_to(b)
		length += d
		while acc + d >= STEP:
			var t := (STEP - acc) / d
			a = a.lerp(b, t)
			d = a.distance_to(b)
			pts.append(a)
			acc = 0.0
		acc += d
	if pts[pts.size() - 1].distance_to(pts[0]) < STEP * 0.6: pts.remove_at(pts.size() - 1)
	for i in pts.size(): dirs.append((pts[(i + 1) % pts.size()] - pts[(i - 1 + pts.size()) % pts.size()]).normalized())

func locate(p: Vector2) -> void:
	var n := pts.size()
	var bd := INF
	var bi := idx
	for k in range(-12, 20):
		var i := posmod(idx + k, n)
		var d := p.distance_squared_to(pts[i])
		if d < bd: bd = d; bi = i
	idx = bi

## Écart latéral signé à l'axe, positif à gauche.
func offset(p: Vector2) -> float: return dirs[idx].cross(p - pts[idx])

## Rend vrai quand un tour complet vient d'être bouclé.
func update(p: Vector2, dt: float) -> bool:
	locate(p)
	lap_t += dt
	var f := float(idx) / pts.size()
	if f > 0.45 and f < 0.6: _gate = true
	if _gate and f < 0.2:
		_gate = false
		last = lap_t
		lap_t = 0.0
		lap += 1
		if best == 0.0 or last < best: best = last
		return true
	return false

## Courbure moyenne devant la voiture, en 1/m.
func curvature(i: int) -> float:
	var n := pts.size()
	return dirs[posmod(i - 2, n)].angle_to(dirs[posmod(i + 2, n)]) / (4.0 * STEP)
