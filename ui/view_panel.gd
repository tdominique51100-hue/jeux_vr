class_name ViewPanel
extends RefCounted
## Réglage de la vue en conduite, caméra par caméra. Les valeurs sont gardées dans la sauvegarde.
## clé : [nom, mini, maxi, pas, défaut, unité]
const DIST := ["Distance", -2.2, 9.0, 0.1, 0.0, "m"]
const HIGH := ["Hauteur", -0.7, 4.0, 0.05, 0.0, "m"]
const FOV := ["Champ de vision", -20.0, 40.0, 1.0, 0.0, "°"]
const TILT := ["Inclinaison", -20.0, 20.0, 0.5, 0.0, "°"]
const NEAR := {"fwd": ["Avancer ou reculer", -0.45, 0.45, 0.01, 0.0, "m"], "up": ["Hauteur", -0.25, 0.35, 0.01, 0.0, "m"], "side": ["Gauche ou droite", -0.45, 0.45, 0.01, 0.0, "m"], "tilt": TILT, "fov": FOV}
const V := [
	{"dist": DIST, "up": HIGH, "side": ["Décalage latéral", -2.0, 2.0, 0.05, 0.0, "m"], "tilt": TILT, "fov": FOV, "lag": ["Souplesse de la caméra", 0.0, 2.0, 0.1, 1.0, "×"]},
	NEAR, NEAR, NEAR,
	{"fov": ["Zoom", -20.0, 40.0, 1.0, 0.0, "°"]},
	{"up": HIGH, "fov": FOV},
]

static func get_v(mode: int, k: String) -> float:
	var all = Game.data.get("view")
	if all is Dictionary and all.get(str(mode)) is Dictionary:
		var x = all[str(mode)].get(k)
		if (x is float or x is int) and is_finite(x) and V[mode].has(k): return clampf(x, V[mode][k][1], V[mode][k][2])
	return V[mode][k][4] if V[mode].has(k) else 0.0

static func set_v(mode: int, k: String, x: float) -> void:
	if not V[mode].has(k): return
	if not Game.data.get("view") is Dictionary: Game.data.view = {}
	if not Game.data.view.get(str(mode)) is Dictionary: Game.data.view[str(mode)] = {}
	Game.data.view[str(mode)][k] = clampf(x, V[mode][k][1], V[mode][k][2])

static func fill(p: Control, names: Array, pick: Callable, close: Callable) -> void:
	UI.clear(p)
	var mode := int(Game.data.camera)
	var h := UI.hbox(8)
	var t := UI.title("Vue", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(UI.button("Fermer", close, false, 38))
	p.add_child(h)
	p.add_child(Pc.pick("Caméra", names, names[mode], func(n): pick.call(names.find(n)); fill(p, names, pick, close)))
	for k in V[mode]:
		var d: Array = V[mode][k]
		p.add_child(UI.slider(d[0], d[1], d[2], d[3], get_v(mode, k), func(x): return "×" + UI.num(x) if d[5] == "×" else ("%+.*f %s" % [2 if d[3] < 0.1 else (0 if d[3] >= 1.0 else 1), x, d[5]]).replace(".", ","), func(x): set_v(mode, k, x)))
	p.add_child(UI.toggle("Regard recentré en roulant", Game.data.recenter, func(on): Game.data.recenter = on, 40))
	p.add_child(UI.button("Remettre cette vue d'origine", func():
		if Game.data.view is Dictionary: Game.data.view.erase(str(mode))
		fill(p, names, pick, close), false, 40))
	p.add_child(UI.label("Molette : distance ou zoom. Glisser la souris : tourner le regard.", 16, UI.DIM, true))
