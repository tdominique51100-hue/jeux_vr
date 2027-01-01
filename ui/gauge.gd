class_name Gauge
extends Control
## Compteur à aiguille.
var lo := 0.0
var hi := 8000.0
var red := 7000.0        ## début de zone rouge ; supérieur à hi pour aucune
var red_low := -1.0      ## zone rouge basse
var value := 0.0
var unit := "tr/min"
var div := 1000.0        ## diviseur des graduations
var steps := 8
var text := ""
var _shown := 0.0

func _init(l := 0.0, h := 1.0, r := 2.0, u := "", d := 1.0, n := 5) -> void:
	lo = l; hi = h; red = r; unit = u; div = d; steps = n
	mouse_filter = MOUSE_FILTER_IGNORE

func set_value(v: float, t := "") -> void:
	value = v
	text = t

func _process(dt: float) -> void:
	_shown = lerpf(_shown, value, clampf(dt * 14.0, 0.0, 1.0))
	queue_redraw()

func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	var a0 := deg_to_rad(140)
	var a1 := deg_to_rad(400)
	draw_circle(c, r, Color(0.035, 0.04, 0.048, 0.92))
	draw_arc(c, r - 1, 0, TAU, 64, Color(0.42, 0.45, 0.48, 0.85), 2.0, true)
	draw_arc(c, r * 0.86, a0, a1, 48, Color(1, 1, 1, 0.14), r * 0.05, true)
	var f := func(v: float) -> float: return lerpf(a0, a1, clampf((v - lo) / (hi - lo), 0.0, 1.0))
	if red < hi: draw_arc(c, r * 0.86, f.call(red), a1, 24, UI.BAD, r * 0.05, true)
	if red_low > lo: draw_arc(c, r * 0.86, a0, f.call(red_low), 24, UI.BAD, r * 0.05, true)
	var font := get_theme_default_font()
	var fs := maxi(int(r * 0.17), 11)
	for i in steps + 1:
		var v := lerpf(lo, hi, float(i) / steps)
		var a: float = f.call(v)
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * r * 0.78, c + d * r * 0.90, Color(1, 1, 1, 0.75), 2.0, true)
		var s := str(snappedf(v / div, 0.1)).trim_suffix(".0")
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if r > 48 or i % 2 == 0: draw_string(font, c + d * r * 0.62 + Vector2(-w * 0.5, fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.72))
	var a: float = f.call(_shown)
	var d := Vector2(cos(a), sin(a))
	draw_line(c - d * r * 0.14, c + d * r * 0.80, UI.ACC, maxf(r * 0.035, 2.0), true)
	draw_circle(c, r * 0.08, Color(0.75, 0.77, 0.8))
	var t := text if text != "" else str(int(value))
	var ts := int(r * 0.27)
	var w2 := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	draw_string(font, c + Vector2(-w2 * 0.5, r * 0.52), t, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, UI.TXT)
	var us := maxi(int(r * 0.17), 11)
	var w3 := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, us).x
	draw_string(font, c + Vector2(-w3 * 0.5, r * 0.74), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, us, UI.DIM)
