extends SceneTree
## Assemble textures_4k_1.pck, _2… : les images 4K remplacent, au même chemin, celles du jeu.
## Plusieurs paquets, utilisables séparément, pour rester sous la taille d'un envoi.
## godot --headless --path <copie importée> -s tools/pack_4k.gd -- <liste des images> <dossier de sortie>
const LIMIT := 520_000_000
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var list := FileAccess.get_file_as_string(a[0]).split("\n", false)
	var pk: PCKPacker = null
	var part := 0
	var used := 0
	for f in list:
		var c := ConfigFile.new()
		if c.load("res://%s.import" % f) != OK: _stop("non importé : " + f); return
		var files: Array = c.get_value("deps", "dest_files", [])
		var size := 0
		for d in files: size += FileAccess.get_size(d)
		if files.is_empty() or size <= 0: _stop("import incomplet : " + f); return
		if pk == null or used + size > LIMIT:
			if pk and pk.flush() != OK: _stop("écriture impossible"); return
			part += 1; used = 0
			pk = PCKPacker.new()
			if pk.pck_start(a[1].path_join("textures_4k_%d.pck" % part)) != OK: _stop("écriture impossible"); return
		used += size
		# la fiche d'import change avec l'image : compression pour carte graphique
		for d in files + ["res://%s.import" % f]:
			if pk.add_file(d, ProjectSettings.globalize_path(d)) != OK: _stop("absent : " + d); return
	if pk == null or pk.flush() != OK: _stop("rien à écrire"); return
	print("%d textures 4K en %d paquets" % [list.size(), part])
	quit()

func _stop(m: String) -> void:
	printerr(m)
	quit(1)
