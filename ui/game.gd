extends Node
## État global : sauvegarde, réglages, navigation entre écrans.
const SAVE := "user://sauvegarde.json"
const SCREENS := {"menu": "res://ui/menu.gd", "bench": "res://ui/bench.gd", "campaign": "res://ui/campaign.gd",
	"atelier": "res://ui/atelier.gd", "design": "res://ui/design.gd", "elec": "res://ui/elec.gd", "market": "res://ui/market.gd",
	"tune": "res://ui/tune.gd", "garage": "res://ui/garage.gd", "drive": "res://ui/drive.gd", "settings": "res://ui/settings.gd", "chez": "res://ui/chez.gd"}
signal screen_changed(name: String)

var save_locked := false     ## vrai pendant les captures : ne rien écrire
var data := {}
var root: Control
var current: Control
var current_name := ""
var build := Build.new()
var has_4k := 0            ## paquets de textures 4K chargés
var challenge := {}        ## défi de campagne en cours, vide sinon

static func defaults() -> Dictionary:
	return {"version": 1, "money": 1200, "rep": 0, "done": {}, "tools": [], "build": {}, "best": {}, "free_jobs": 0,
		"volume": 0.8, "tilt": false, "auto": true, "tc": true, "quality": 1, "gfx": 2, "render_scale": 1.0, "vsync": true, "fullscreen": true, "mouse": 1.0, "seen_help": false,
		"cars": [], "garage": [], "homes": {}, "lieux": {}, "ads": [], "day": 1, "engines": {}, "tunes": {}, "briefs": {}, "lessons": {}, "when": "jour", "camera": 0, "real_bolts": true, "soft": true, "blur": true, "hud": 1, "view": {}, "recenter": true, "tex4k": true, "photo": 1}

## Grands paquets de l'édition PC, posés à côté du jeu ou laissés dans le dossier de leur archive : textures, puis ville de Reims.
func _init() -> void:
	if not OS.has_feature("template") or not OS.has_feature("pc"): return
	var dir := OS.get_executable_path().get_base_dir()
	for x in [["textures.pck", 2], ["ville.pck", 3], ["mobilier.pck", 4]]:
		var ok := false
		for d in ["", "../../MecanoSimulateur-%d/MecanoSimulateur" % x[1], "../MecanoSimulateur-%d/MecanoSimulateur" % x[1]]:
			var p := dir.path_join(d).path_join(x[0])
			if FileAccess.file_exists(p) and ProjectSettings.load_resource_pack(p, false): ok = true; break
		if ok: continue
		OS.alert("Le fichier %s est introuvable.\nDécompresse aussi MecanoSimulateur-%d.zip et place %s à côté de MecanoSimulateur.exe." % [x[0], x[1], x[0]], "Mécano Simulateur")
		OS.kill(OS.get_process_id())
	_load_4k(dir)

## Textures 4K, facultatives : des paquets textures_4k_*.pck qui remplacent les images du jeu, au même chemin.
func _load_4k(dir: String) -> void:
	var list := files_4k(dir)
	if list.is_empty(): return
	# sans réglage enregistré, une puce graphique intégrée garde les textures légères
	var want: bool = load_save(SAVE).tex4k if FileAccess.file_exists(SAVE) else RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	if not want: return
	for p in list: if ProjectSettings.load_resource_pack(p, true): has_4k += 1

## À côté du jeu, ou dans le dossier laissé par la décompression de chaque archive.
static func files_4k(dir := OS.get_executable_path().get_base_dir()) -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(1, 10):
		for d in ["", "../../MecanoSimulateur-4K-%d/MecanoSimulateur" % i, "../MecanoSimulateur-4K-%d/MecanoSimulateur" % i]:
			var p := dir.path_join(d).path_join("textures_4k_%d.pck" % i)
			if FileAccess.file_exists(p): out.append(p); break
	return out

func _ready() -> void:
	data = load_save(SAVE)
	for id in data.engines:
		if data.engines[id] is Dictionary and str(id).begins_with("perso_"): EngineDB.register(Designer.spec(data.engines[id], id))
	build = Build.from_dict(data.build)
	# premier lancement sur une puce graphique intégrée : réglages légers, modifiables ensuite
	if not FileAccess.file_exists(SAVE) and pc() and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		data.gfx = 0
		data.tex4k = false
		data.render_scale = 0.7
	apply_settings()

## Lit une sauvegarde ; tout champ absent ou du mauvais type reprend sa valeur par défaut.
static func load_save(path: String) -> Dictionary:
	var d := defaults()
	if not FileAccess.file_exists(path): return d
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK or not j.data is Dictionary: return d
	for k in d:
		if not j.data.has(k): continue
		var v = j.data[k]
		if typeof(d[k]) == TYPE_INT and typeof(v) == TYPE_FLOAT: d[k] = int(v)
		elif typeof(v) == typeof(d[k]): d[k] = v
	return d

## Enregistre un défi réussi. Rend vrai la première fois.
func win_challenge() -> bool:
	if challenge.is_empty() or data.done.has(challenge.id): return false
	data.done[challenge.id] = 1
	data.rep += 4
	data.money += 1500
	save()
	return true

## Voitures du joueur ; chaque fiche vient de Market.new_car.
func car_of(uid: String) -> Dictionary:
	for c in data.cars: if c.uid == uid: return c
	return {}

## Voitures modifiées gardées par le joueur : {uid, nom, build, lieu}.
func mine(uid: String) -> Dictionary:
	for c in data.garage: if c.uid == uid: return c
	return {}

func keep_car(b: Build, name := "", uid := "") -> String:
	var o := mine(uid)
	if o.is_empty():
		o = {"uid": "g%d" % (Time.get_unix_time_from_system() * 1000.0), "nom": "", "build": {}, "lieu": ""}
		while not mine(o.uid).is_empty(): o.uid += "a"
		data.garage.append(o)
	o.nom = name.strip_edges() if name.strip_edges() != "" else b.car().name
	o.build = b.to_dict()
	save()
	return o.uid

## Un jour passe : loyer, renouvellement d'une partie des annonces.
func next_day() -> void:
	data.day += 1
	data.money -= Market.RENT
	Foyer.day()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	data.ads = data.ads.filter(func(a): return rng.randf() > 0.28 and data.day - int(a.day) < 9)
	fill_ads(rng)

func fill_ads(rng: RandomNumberGenerator) -> void:
	while data.ads.size() < 9: data.ads.append(Market.new_car(rng, data.day, maxi(data.money, 0)))

func save() -> void:
	if save_locked: return
	data.build = build.to_dict()
	var tmp := SAVE + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, SAVE)

## Édition PC : tout ordinateur équipé d'une carte compatible Vulkan ou Direct3D 12.
static func pc() -> bool:
	return OS.has_feature("pc") and RenderingServer.get_current_rendering_method() == "forward_plus" and DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--pc")

func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(data.volume, 0.0001)))
	var vp := get_viewport()
	Gfx.on = pc()
	if Gfx.on:
		Gfx.level = clampi(data.gfx, 0, 3)
		Gfx.viewport(vp, clampf(data.render_scale, 0.5, 2.0))
		get_window().content_scale_size = Vector2i(1600, 900)
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if data.vsync else DisplayServer.VSYNC_DISABLED)
			get_window().mode = Window.MODE_FULLSCREEN if data.fullscreen else Window.MODE_MAXIMIZED
		return
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(data.quality, 0, 2)]
	var fine := 0.6 if data.quality == 0 else 1.0
	if fine != Geo.detail:
		Geo.detail = fine
		Geo._cache.clear()
	vp.scaling_3d_scale = [0.65, 0.85, 1.0][clampi(data.quality, 0, 2)]

## Écran d'accueil : l'atelier parcouru à pied si le joueur en vient, sinon le menu.
var walking := false
func home() -> String: return "atelier" if walking and Gfx.on else "menu"

func go(name: String, args := {}) -> void:
	if current:
		current.queue_free()
	var s: Control = load(SCREENS[name]).new()
	s.set_meta("args", args)
	current = s
	current_name = name
	root.add_child(s)
	screen_changed.emit(name)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			AudioServer.set_bus_mute(0, true)
			save()
		NOTIFICATION_APPLICATION_RESUMED: AudioServer.set_bus_mute(0, false)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if current and current.has_method("back"): current.call("back")

## Raccourcis PC : Échap revient en arrière, F11 bascule le plein écran, F12 ouvre le mode photo.
func _input(e: InputEvent) -> void:
	if not Gfx.on: return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START: _escape()
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_ESCAPE: _escape()
		KEY_F11:
			data.fullscreen = not data.fullscreen
			apply_settings()
		KEY_F12:
			if current and not current.has_node("Photo") and current.get("world") is Node3D:
				var p := Photo.new()
				p.name = "Photo"
				current.add_child(p)

func _escape() -> void:
	get_viewport().set_input_as_handled()
	if current == null: return
	if current.has_node("Photo"): (current.get_node("Photo") as Photo).leave(); return
	if current.get("foot") and current.foot.menu: current.call("back"); return
	for c in current.get_children():
		if c is ColorRect and c.visible and not c.is_queued_for_deletion() and current_name != "atelier" and not current is Chez: c.queue_free(); return
	if current.has_method("back"): current.call("back")
