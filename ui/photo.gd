class_name Photo
extends Control
## Mode photo : temps figé, caméra libre, focale, profondeur de champ, exposition, image enregistrée en PNG.
var cam: Camera3D
var from: Camera3D
var masked: Array = []
var attr := CameraAttributesPractical.new()
var yaw := 0.0
var pitch := 0.0
var bar: Control
var env: Environment
var ev0 := 1.0
var _drag := false
const SIZES := {"Écran": Vector2i.ZERO, "4K": Vector2i(3840, 2160), "8K": Vector2i(7680, 4320)}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	process_mode = PROCESS_MODE_ALWAYS
	from = get_viewport().get_camera_3d()
	if from == null: queue_free(); return
	for c in get_parent().get_children():
		if c is Control and c != self and c.visible: c.visible = false; masked.append(c)
	cam = Camera3D.new()
	(get_parent().get("world") as Node3D).add_child(cam)
	cam.global_transform = from.global_transform
	cam.fov = from.fov
	cam.near = 0.02
	cam.far = from.far
	yaw = cam.rotation.y; pitch = cam.rotation.x
	cam.attributes = attr
	cam.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	var w := cam.get_world_3d()
	env = w.environment
	for n in get_parent().find_children("*", "WorldEnvironment", true, false): env = (n as WorldEnvironment).environment
	if env: ev0 = env.tonemap_exposure
	bar = PanelContainer.new()
	add_child(UI.place(bar, [0.5, 1, 0.5, 1], [-720, -112, 720, -18]))
	var h := UI.hbox(18)
	bar.add_child(h)
	h.add_child(UI.slider("Focale", 12, 90, 1, cam.fov, func(x): return "%d mm" % (12.0 / tan(deg_to_rad(x * 0.5))), func(x): cam.fov = x))
	h.add_child(UI.slider("Flou d'arrière-plan", 0, 1, 0.02, 0.0, func(x): return "%d %%" % (x * 100), _dof))
	h.add_child(UI.slider("Mise au point", 0.3, 15, 0.1, 2.5, func(x): return UI.num(x) + " m", func(x): attr.dof_blur_far_distance = x * 1.15; attr.dof_blur_near_distance = x * 0.75))
	h.add_child(UI.slider("Exposition", 0.4, 2.5, 0.05, 1.0, func(x): return "×" + UI.num(x, 2), func(x): if env: env.tonemap_exposure = ev0 * x))
	h.add_child(Pc.pick("Format", SIZES.keys(), SIZES.keys()[clampi(int(Game.data.photo), 0, 2)], func(n): Game.data.photo = SIZES.keys().find(n)))
	h.add_child(UI.button("Photographier", _shoot, true))
	h.add_child(UI.button("Quitter", leave))
	attr.dof_blur_far_distance = 2.9; attr.dof_blur_near_distance = 1.9
	attr.dof_blur_far_transition = 2.0; attr.dof_blur_near_transition = 0.8

func _dof(x: float) -> void:
	attr.dof_blur_far_enabled = x > 0.01
	attr.dof_blur_near_enabled = x > 0.01
	attr.dof_blur_amount = x * 0.28

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT: _drag = e.pressed
	if e is InputEventMouseMotion and _drag:
		yaw -= e.relative.x * 0.003
		pitch = clampf(pitch - e.relative.y * 0.003, -1.5, 1.5)

func _process(dt: float) -> void:
	if cam == null: return
	cam.rotation = Vector3(pitch, yaw, 0)
	var m := Keys.move()
	var up := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	cam.position += (cam.basis * Vector3(m.x, 0, -m.y) + Vector3(0, up, 0)) * dt * (3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	cam.position.y = maxf(cam.position.y, 0.05)

func _shoot() -> void:
	bar.hide()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if dir == "" or not DirAccess.dir_exists_absolute(dir): dir = ProjectSettings.globalize_path("user://")
	var p := dir.path_join("Mecano_%s.png" % Time.get_datetime_string_from_system().replace(":", "-"))
	var err := (await _big(SIZES.values()[clampi(int(Game.data.photo), 0, 2)])).save_png(p)
	bar.show()
	UI.toast(self, "Photo enregistrée :\n" + p if err == OK else "Impossible d'écrire dans " + dir, UI.OK if err == OK else UI.BAD)

## Image calculée à la taille demandée dans une fenêtre cachée qui partage la scène.
func _big(size: Vector2i) -> Image:
	if size == Vector2i.ZERO: return get_viewport().get_texture().get_image()
	var vp := SubViewport.new()
	vp.size = size
	vp.world_3d = cam.get_world_3d()
	add_child(vp)
	Gfx.viewport(vp, 1.0)
	vp.use_taa = false
	# la mémoire vidéo est comptée : 8K sans échantillons multiples, chaque point étant déjà minuscule
	vp.msaa_3d = Viewport.MSAA_2X if size.x < 5000 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	var c: Camera3D = cam.duplicate()
	vp.add_child(c)
	c.global_transform = cam.global_transform
	c.attributes = attr
	if env: c.environment = env
	c.make_current()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	vp.queue_free()
	return im

func leave() -> void: queue_free()

func _exit_tree() -> void:
	get_tree().paused = false
	if env: env.tonemap_exposure = ev0
	if is_instance_valid(cam): cam.queue_free()
	if is_instance_valid(from): from.make_current()
	for c in masked: if is_instance_valid(c): c.visible = true
	if Game.current_name == "atelier" and not Game.current.is_queued_for_deletion(): Game.current._grab(true)
