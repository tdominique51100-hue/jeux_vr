extends SceneTree
## Lance les tests : godot --headless --path . -s tests/run_tests.gd -- [nom] [part] [parts]
var fails := 0
var checks := 0
var shard := 0   ## part traitée (test réparti sur plusieurs processus)
var shards := 1

func _initialize() -> void:
	var only := ""
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: only = a[0]
	if a.size() > 2:
		shard = int(a[1]); shards = int(a[2])
	for n in ["catalogue", "chez", "moteur", "reglages", "pannes", "voitures", "son", "modeles", "pc", "4k", "souple", "conduite", "ecrans", "ecrans_pc", "clics", "ville", "ville_pc"]:
		var path := "res://tests/test_%s.gd" % n
		if n.ends_with("_pc") and not a.has("--pc"): continue
		if (only != "" and only != n) or not ResourceLoader.exists(path): continue
		var t0 := Time.get_ticks_msec()
		var t = load(path).new()
		await t.run(self)
		print("[%s] %d ms" % [n, Time.get_ticks_msec() - t0])
	print("%d vérifications, %d échec(s)" % [checks, fails])
	if checks == 0: print("ÉCHEC : aucun test exécuté")
	quit(1 if fails > 0 or checks == 0 else 0)

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("ÉCHEC : ", msg)

## Vrai si l'élément i revient à ce processus.
func mine(i: int) -> bool: return i % shards == shard
