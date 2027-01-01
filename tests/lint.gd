extends SceneTree
## Vérifie que tous les scripts compilent : godot --headless --path . -s tests/lint.gd
func _initialize() -> void:
	var bad := 0
	for d in ["data", "sim", "view", "ui", "tests"]:
		for f in DirAccess.get_files_at("res://" + d):
			if not f.ends_with(".gd"): continue
			var s = load("res://%s/%s" % [d, f])
			if s == null or not s.can_instantiate(): bad += 1
	print("compilation : %d erreur(s)" % bad)
	quit(1 if bad else 0)
