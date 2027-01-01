class_name Relief
extends RefCounted
## Relief du circuit : grille de hauteurs lissée par une B-spline quadratique, la même que dans la bibliothèque native.
## Axes de la grille : x et z du monde (x = -position.x). Calculée par tools/bake_relief.gd.
const FILE := "res://assets/pc/relief_piste.res"
const NX := 392
const NZ := 292
const X0 := -790.0
const Z0 := -250.0
const STEP := 3.0
static var on := false                 ## circuit vallonné à l'écran
static var _h := PackedFloat32Array()
# grille en service : celle du circuit, ou celle de Reims
static var nx := NX
static var nz := NZ
static var x0 := X0
static var z0 := Z0
static var pas := STEP

static var tenant := 0           ## ville affichée, propriétaire du relief

static func use(h_: PackedFloat32Array, n: int, o: float, s: float) -> void:
	_h = h_; nx = n; nz = n; x0 = o; z0 = o; pas = s; on = true

## Rend le terrain plat et la grille du circuit.
static func off() -> void:
	ponts(PackedFloat32Array()); moi = -HAUT
	if nx != NX: _h = PackedFloat32Array()
	nx = NX; nz = NZ; x0 = X0; z0 = Z0; pas = STEP; on = false
	tenant = 0

## Altitude de la piste le long du tour, de 0 à 1 : ligne droite plate, montée, crête, descente vers une cuvette, bosse, retour.
const PROFILE := [Vector2(0.0, 0.0), Vector2(0.085, 0.0), Vector2(0.17, 2.6), Vector2(0.27, 9.0), Vector2(0.35, 11.5), Vector2(0.43, 7.5), Vector2(0.52, 0.5), Vector2(0.58, -2.8), Vector2(0.66, 0.8), Vector2(0.74, 5.2), Vector2(0.80, 4.4), Vector2(0.90, 0.6), Vector2(0.95, 0.0), Vector2(1.0, 0.0)]

static func altitude(f: float) -> float:
	f = fposmod(f, 1.0)
	for i in PROFILE.size() - 1:
		var a: Vector2 = PROFILE[i]
		var b: Vector2 = PROFILE[i + 1]
		if f > b.x: continue
		# Hermite à pente continue
		var p: Vector2 = PROFILE[i - 1] if i > 0 else PROFILE[PROFILE.size() - 2] - Vector2(1, 0)
		var n: Vector2 = PROFILE[i + 2] if i + 2 < PROFILE.size() else PROFILE[1] + Vector2(1, 0)
		var d := b.x - a.x
		var m0 := (b.y - p.y) / (b.x - p.x) * d
		var m1 := (n.y - a.y) / (n.x - a.x) * d
		if a.y == b.y: m0 = 0.0; m1 = 0.0
		var t := (f - a.x) / d
		return (2 * t * t * t - 3 * t * t + 1) * a.y + (t * t * t - 2 * t * t + t) * m0 + (-2 * t * t * t + 3 * t * t) * b.y + (t * t * t - t * t) * m1
	return 0.0

static func grid() -> PackedFloat32Array:
	if _h.is_empty() and ResourceLoader.exists(FILE): _h = (load(FILE) as Image).get_data().to_float32_array()
	return _h

# tabliers de pont : neuf nombres par segment (a : x, z, altitude ; b ; demi-largeur ; demi-chaussée ; genre), rangés par carrés de 40 m
static var deck := PackedFloat32Array()
static var _cell := {}
static var moi := -1e6                 ## altitude de la voiture du joueur, pour tout ce qui se pose près d'elle
const HAUT := 1e6                      ## repère à passer à h() pour obtenir le niveau le plus haut
enum { ROUTE, PIED, RAIL, TRAM }

static func ponts(d: PackedFloat32Array) -> void:
	deck = d
	_cell = {}
	for i in range(0, d.size(), 9):
		var m := d[i + 6] + 1.5
		for x in range(floori((minf(d[i], d[i + 3]) - m) / 40.0), floori((maxf(d[i], d[i + 3]) + m) / 40.0) + 1):
			for z in range(floori((minf(d[i + 1], d[i + 4]) - m) / 40.0), floori((maxf(d[i + 1], d[i + 4]) + m) / 40.0) + 1):
				var k := Vector2i(x, z)
				if not _cell.has(k): _cell[k] = PackedInt32Array()
				_cell[k].append(i)

## Tablier qui porte le point p, pour quelqu'un à l'altitude ref : [altitude, sur la chaussée, genre], ou vide.
static func tablier(p: Vector2, ref := HAUT) -> Array:
	var q := Vector2(-p.x, p.y)
	var ids: PackedInt32Array = _cell.get(Vector2i(floori(q.x / 40.0), floori(q.y / 40.0)), PackedInt32Array())
	var best := []
	for i in ids:
		var a := Vector2(deck[i], deck[i + 1])
		var d := Vector2(deck[i + 3], deck[i + 4]) - a
		var l := maxf(d.length(), 0.01)
		var s := (q - a).dot(d) / l
		if s < -0.35 or s > l + 0.35: continue
		var o := absf((q - a).cross(d)) / l
		if o > deck[i + 6] + 0.5: continue
		var y := lerpf(deck[i + 2], deck[i + 5], s / l)
		if y > ref + 0.9: continue
		var on_ := o <= deck[i + 7]
		if best.is_empty() or y > best[0] + 0.3: best = [y, on_ and deck[i + 8] == ROUTE, int(deck[i + 8])]
		else:
			best[0] = maxf(best[0], y)
			if on_ and deck[i + 8] == ROUTE: best[1] = true; best[2] = ROUTE
	return best

## Hauteur sous un point du plan de jeu ; 0 hors du circuit. Avec ref, altitude de celui qui demande, les ponts comptent.
static func h(p: Vector2, ref := -HAUT) -> float:
	if not on: return 0.0
	var g := _sol(p)
	if ref == -HAUT or _cell.is_empty(): return g
	var d := tablier(p, ref)
	return g if d.is_empty() else maxf(g, d[0])

static func _sol(p: Vector2) -> float:
	if not on: return 0.0
	if _h.is_empty(): grid()
	if _h.is_empty(): return 0.0
	var u := clampf((-p.x - x0) / pas, 1.0, nx - 2.001)
	var v := clampf((p.y - z0) / pas, 1.0, nz - 2.001)
	var i := clampi(int(u + 0.5), 1, nx - 2)
	var j := clampi(int(v + 0.5), 1, nz - 2)
	var a := u - i
	var b := v - j
	var a0 := 0.5 * (0.5 - a) * (0.5 - a)
	var a1 := 0.75 - a * a
	var a2 := 0.5 * (0.5 + a) * (0.5 + a)
	var k := (j - 1) * nx + i - 1
	return (_h[k] * a0 + _h[k + 1] * a1 + _h[k + 2] * a2) * 0.5 * (0.5 - b) * (0.5 - b) \
		+ (_h[k + nx] * a0 + _h[k + nx + 1] * a1 + _h[k + nx + 2] * a2) * (0.75 - b * b) \
		+ (_h[k + 2 * nx] * a0 + _h[k + 2 * nx + 1] * a1 + _h[k + 2 * nx + 2] * a2) * 0.5 * (0.5 + b) * (0.5 + b)

static func normal(p: Vector2, ref := -HAUT) -> Vector3:
	if not on: return Vector3.UP
	var e := 0.8
	return Vector3(h(p + Vector2(e, 0), ref) - h(p - Vector2(e, 0), ref), 2.0 * e, h(p - Vector2(0, e), ref) - h(p + Vector2(0, e), ref)).normalized()

## Assiette d'une voiture posée au point p, cap yaw.
static func seat(p: Vector2, yaw: float, ref := -HAUT) -> Basis:
	var n := normal(p, ref)
	return Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw) if n.y < 0.99999 else Basis(Vector3.UP, yaw)
