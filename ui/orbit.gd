class_name Orbit
extends Camera3D
## Caméra tournante : un doigt pour tourner, deux pour zoomer, tap pour toucher une pièce.
signal tapped(from: Vector3, dir: Vector3)
var target := Vector3(0, 0.9, 0)
var yaw := -0.65
var pitch := 0.38
var dist := 1.9
var dmin := 0.7
var dmax := 6.0
var auto := 0.0
var shift_x := 0.0         ## décale le sujet pour dégager les panneaux
var _t := {}
var _moved := 0.0
var _pinch := 0.0

func _ready() -> void:
	fov = 42
	near = 0.05

func handle(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_t[e.index] = e.position
			_moved = 0.0
		else:
			if _t.size() == 1 and _moved < 14.0: tapped.emit(project_ray_origin(e.position), project_ray_normal(e.position))
			_t.erase(e.index)
		_pinch = 0.0
	elif e is InputEventScreenDrag and _t.has(e.index):
		_t[e.index] = e.position
		_moved += e.relative.length()
		if _t.size() == 1:
			yaw -= e.relative.x * 0.006
			pitch = clampf(pitch + e.relative.y * 0.005, -0.25, 1.35)
		elif _t.size() == 2:
			var v: Array = _t.values()
			var d: float = (v[0] as Vector2).distance_to(v[1])
			if _pinch > 0.0: dist = clampf(dist * _pinch / maxf(d, 1.0), dmin, dmax)
			_pinch = d
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = maxf(dist * 0.92, dmin)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = minf(dist * 1.08, dmax)

func _process(dt: float) -> void:
	yaw += auto * dt
	var p := target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	p.y = maxf(p.y, 0.12)
	look_at_from_position(p, target)
	h_offset = shift_x * dist
