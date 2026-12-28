extends Node
## État global : sauvegarde, réglages, navigation entre écrans.
const SAVE := "user://sauvegarde.json"
const SCREENS := {"menu": "res://ui/menu.gd", "bench": "res://ui/bench.gd", "campaign": "res://ui/campaign.gd",
	"garage": "res://ui/garage.gd", "drive": "res://ui/drive.gd", "settings": "res://ui/settings.gd"}
signal screen_changed(name: String)

var data := {}
var root: Control
var current: Control
var current_name := ""
var build := Build.new()
var challenge := {}        ## défi de campagne en cours, vide sinon

static func defaults() -> Dictionary:
	return {"version": 1, "money": 1200, "rep": 0, "done": {}, "tools": [], "build": {}, "best": {}, "free_jobs": 0,
		"volume": 0.8, "tilt": false, "auto": true, "tc": true, "quality": 1, "seen_help": false}

func _ready() -> void:
	data = load_save(SAVE)
	build = Build.from_dict(data.build)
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

func save() -> void:
	data.build = build.to_dict()
	var tmp := SAVE + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, SAVE)

func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(data.volume, 0.0001)))
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(data.quality, 0, 2)]
	var fine := 0.6 if data.quality == 0 else 1.0
	if fine != Geo.detail:
		Geo.detail = fine
		Geo._cache.clear()
	vp.scaling_3d_scale = [0.65, 0.85, 1.0][clampi(data.quality, 0, 2)]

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
