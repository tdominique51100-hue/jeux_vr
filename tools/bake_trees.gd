extends SceneTree
## Photographie les arbres de Poly Haven sur fond transparent, pour les bois du circuit.
## godot --path . -s tools/bake_trees.gd -- <dossier des modèles> <dossier de sortie>   (écran ou xvfb nécessaire)
## Chaque dossier contient <nom>.gltf et alpha.png, le découpage des feuilles.
const T := {"sapin": ["fir_tree_01", 0, 2048, 4096, 25.0], "feuillu": ["tree_small_02", 0, 2048, 2048, 0.0], "grand": ["jacaranda_tree", 0, 2048, 2048, 0.0]}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for id in T:
		var t: Array = T[id]
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file("%s/%s/%s.gltf" % [a[0], t[0], t[0]], st) != OK: printerr("illisible : ", id); continue
		var src := doc.generate_scene(st)
		var ms: Array = src.find_children("*", "MeshInstance3D", true, false)
		var m: MeshInstance3D = ms[t[1]]
		var alpha := Image.load_from_file("%s/%s/alpha.png" % [a[0], t[0]])
		for i in m.mesh.get_surface_count():
			var q: StandardMaterial3D = m.mesh.surface_get_material(i)
			q.cull_mode = BaseMaterial3D.CULL_DISABLED
			q.normal_enabled = false
			q.metallic = 0.0; q.roughness = 1.0; q.metallic_specular = 0.0
			q.metallic_texture = null; q.roughness_texture = null; q.ao_enabled = false
			if q.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				var im := q.albedo_texture.get_image()
				if im.is_compressed(): im.decompress()
				im.clear_mipmaps()
				im.convert(Image.FORMAT_RGBA8)
				alpha.convert(Image.FORMAT_R8)
				var d := im.get_data()
				var e := alpha.get_data()
				for k in e.size(): d[k * 4 + 3] = e[k]
				im = Image.create_from_data(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8, d)
				im.fix_alpha_edges()
				im.generate_mipmaps()
				q.albedo_texture = ImageTexture.create_from_image(im)
				q.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				q.alpha_scissor_threshold = 0.4
		m.get_parent().remove_child(m)
		var vp := SubViewport.new()
		vp.size = Vector2i(t[2], t[3])
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.positional_shadow_atlas_size = 0
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		root.add_child(vp)
		var spin := Node3D.new()
		vp.add_child(spin)
		spin.add_child(m)
		m.transform = Transform3D()
		spin.rotation_degrees.y = t[4]
		var b := spin.transform * m.mesh.get_aabb()
		var cam := Camera3D.new()
		vp.add_child(cam)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = maxf(b.size.y, maxf(b.size.x, b.size.z) * t[3] / t[2]) * 1.01
		cam.position = Vector3(b.get_center().x, b.position.y + cam.size * 0.5, b.end.z + 5.0)
		cam.far = b.size.z + 20.0
		var we := WorldEnvironment.new()
		we.environment = Environment.new()
		we.environment.background_mode = Environment.BG_CLEAR_COLOR
		we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		we.environment.ambient_light_color = Color.WHITE
		we.environment.ambient_light_energy = 1.05
		vp.add_child(we)
		var l := DirectionalLight3D.new()
		l.rotation_degrees = Vector3(-62, 18, 0)
		l.light_energy = 1.25
		l.shadow_enabled = true
		l.directional_shadow_max_distance = cam.far
		vp.add_child(l)
		cam.make_current()
		for i in 3: await process_frame
		var out := vp.get_texture().get_image()
		out.convert(Image.FORMAT_RGBA8)
		out.save_png("%s/%s.png" % [a[1], id])
		print("arbre ", id, " ", out.get_size(), " en ", Time.get_ticks_msec(), " ms")
		vp.queue_free(); src.free()
		await process_frame
	quit()
