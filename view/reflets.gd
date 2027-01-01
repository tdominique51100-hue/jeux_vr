class_name Reflets
extends Node3D
## Reflets de la rue sur la voiture : deux sondes se relaient, l'une éclaire pendant que l'autre photographie les façades un peu plus loin.
var _p: Array = []
var _at := Vector3(1e6, 0, 1e6)
var _turn := 0
var _t := 1.0

func _init() -> void:
	for i in 2:
		var r := ReflectionProbe.new()
		r.update_mode = ReflectionProbe.UPDATE_ONCE
		r.size = Vector3(26, 14, 26)
		r.blend_distance = 5.0
		r.max_distance = [0.0, 90.0, 140.0, 220.0][Gfx.level]
		r.mesh_lod_threshold = 4.0
		r.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		r.enable_shadows = Gfx.level > 2
		r.intensity = 0.0 if i == 1 else 1.0
		add_child(r)
		_p.append(r)

func follow(at: Vector3, dt: float) -> void:
	_t = minf(_t + dt, 1.0)
	_p[_turn].intensity = clampf(_t * 4.0 - 0.6, 0.0, 1.0)        # le temps que les six faces soient prises
	_p[1 - _turn].intensity = clampf(2.0 - _t * 4.0, 0.0, 1.0)
	if _t < 0.6 or _at.distance_to(at) < 5.0: return
	_at = at; _t = 0.0; _turn = 1 - _turn
	_p[_turn].position = at + Vector3(0, 2.3, 0)
