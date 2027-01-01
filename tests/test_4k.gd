extends RefCounted
## Textures 4K, rendu suréchantillonné et photo haute définition.
func run(t) -> void:
	var d: Dictionary = load("res://ui/game.gd").defaults()
	t.ok(d.tex4k == true and d.photo == 1, "4K demandée par défaut")
	t.ok(d.render_scale <= 2.0, "résolution de rendu bornée")
	for id in ["sapin", "feuillu", "grand"]:
		var im: Texture2D = load("res://assets/pc/models/bois/%s.png" % id)
		t.ok(im.get_width() >= 2048 and im.get_image().has_mipmaps(), "arbre %s en haute définition" % id)
	for f in ["res://tools/textures_4k.py", "res://tools/pack_4k.gd", "res://.github/workflows/compiler.yml"]:
		t.ok(FileAccess.file_exists(f), f)
	t.ok(load("res://ui/photo.gd").SIZES["4K"] == Vector2i(3840, 2160), "photo 4K")
	t.ok(load("res://ui/game.gd").files_4k("res://inexistant").is_empty(), "sans paquet 4K, le jeu garde ses textures")
