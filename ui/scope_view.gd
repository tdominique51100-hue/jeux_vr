class_name ScopeView
extends Control
## Oscilloscope : un cycle moteur complet, trace du moteur en cours et trace de référence.
static var keep := "pression"
var sim: EngineSim
var good: EngineSim
var sig := keep
var hold := false
var live := PackedFloat32Array()
var ref := PackedFloat32Array()
var _t := 0.0
const N := 480

func _init() -> void: mouse_filter = MOUSE_FILTER_STOP

func pick(k: String) -> void:
	sig = k; hold = false; ref.clear(); _t = 0.0

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or hold or sim == null: return
	_t = 0.08
	live.resize(N); ref.resize(N)
	if good == null: good = EngineSim.new(sim.spec)
	# même point de fonctionnement, sans la panne
	for k in ["rpm", "map_kpa", "boost_bar", "volts", "running", "ignition", "starter", "load_frac", "fuel_gps", "cut", "clicking"]: good.set(k, sim.get(k))
	if sim.starter and not sim.running: good.rpm = maxf(sim.rpm, 180.0); good.clicking = false
	for i in N:
		var a := i * 720.0 / N
		live[i] = Signals.value(sim, sig, a)
		ref[i] = Signals.value(good, sig, a)
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UI.box(Color(0.012, 0.030, 0.026), 8, Color(0.3, 0.6, 0.5, 0.4)), r)
	var g := r.grow_individual(-52, -34, -12, -30)
	for i in 9: draw_line(Vector2(g.position.x + g.size.x * i / 8.0, g.position.y), Vector2(g.position.x + g.size.x * i / 8.0, g.end.y), Color(0.4, 0.9, 0.7, 0.13))
	for i in 7: draw_line(Vector2(g.position.x, g.position.y + g.size.y * i / 6.0), Vector2(g.end.x, g.position.y + g.size.y * i / 6.0), Color(0.4, 0.9, 0.7, 0.13))
	var f := get_theme_default_font()
	draw_string(f, Vector2(12, 24), "%s (%s)" % Signals.LIST[sig], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.TXT)
	if live.is_empty(): return
	var lo := 0.0
	var hi := 1.0
	for a in [live, ref]:
		for v in a: lo = minf(lo, v); hi = maxf(hi, v)
	hi = lo + (hi - lo) * 1.12
	for q in [[ref, Color(0.65, 0.7, 0.72, 0.45), 1.5], [live, Color(0.25, 1.0, 0.62), 2.5]]:
		var p := PackedVector2Array()
		for i in N: p.append(Vector2(g.position.x + g.size.x * i / (N - 1.0), g.end.y - g.size.y * ((q[0][i] as float) - lo) / (hi - lo)))
		draw_polyline(p, q[1], q[2], true)
	for i in 4: draw_string(f, Vector2(4, g.end.y - g.size.y * i / 3.0 + 5), UI.num(lerpf(lo, hi, i / 3.0), 0 if hi > 20 else 1), HORIZONTAL_ALIGNMENT_RIGHT, 42, 15, UI.DIM)
	for i in 5: draw_string(f, Vector2(g.position.x + g.size.x * i / 4.0 - 26, g.end.y + 20), "%d°" % (i * 180), HORIZONTAL_ALIGNMENT_CENTER, 52, 15, UI.DIM)
