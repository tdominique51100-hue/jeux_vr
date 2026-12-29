class_name Keys
extends RefCounted
## Commandes PC : clavier (positions physiques, donc ZQSD ou WASD selon le clavier) et manette.
static func _k(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(a) or Input.is_key_pressed(b))
static func _dead(x: float, d := 0.12) -> float: return 0.0 if absf(x) < d else signf(x) * (absf(x) - d) / (1.0 - d)

static func move() -> Vector2:
	var v := Vector2(_k(KEY_D, KEY_RIGHT) - _k(KEY_A, KEY_LEFT), _k(KEY_W, KEY_UP) - _k(KEY_S, KEY_DOWN))
	v += Vector2(_dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)), -_dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)))
	return v.limit_length(1.0)

static func gas() -> float: return maxf(_k(KEY_W, KEY_UP), _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), 0.05))
static func brake() -> float: return maxf(_k(KEY_S, KEY_DOWN), _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), 0.05))
static func hand() -> bool: return Input.is_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A)
## Positif à gauche ; analogique à la manette.
static func steer() -> float:
	var j := _dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_X))
	return -signf(j) * pow(absf(j), 1.6) if j != 0.0 else _k(KEY_A, KEY_LEFT) - _k(KEY_D, KEY_RIGHT)
## Pédales à la manette : la course est déjà dosée par le pouce.
static func analog_pedals() -> bool: return Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.05 or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.05
static func analog() -> bool: return absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)) > 0.12
