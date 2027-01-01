class_name Gfx
extends RefCounted
## Rendu de l'édition PC (Vulkan ou Direct3D 12) : environnement, matières haute définition, niveaux de qualité.
static var on := false          ## édition PC active
static var level := 2           ## 0 fluide, 1 équilibrée, 2 élevée, 3 ultra
static var _mats := {}

## Réglages d'écran selon la qualité.
static func viewport(vp: Viewport, scale: float) -> void:
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][level]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if level in [0, 1] else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = level == 2 and scale >= 0.99
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.use_debanding = true
	# un peu de finesse regagnée quand l'image est agrandie
	vp.fsr_sharpness = 0.15
	vp.mesh_lod_threshold = [2.0, 1.0, 0.7, 0.4][level]
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X if level > 0 else Viewport.ANISOTROPY_4X
	vp.positional_shadow_atlas_size = [2048, 4096, 8192, 8192][level]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 16384][level], true)
	var q: int = [RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA][level]
	RenderingServer.positional_soft_shadow_filter_set_quality(q)
	RenderingServer.directional_soft_shadow_filter_set_quality(q)

static func effects(e: Environment, inside: bool) -> void:
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_white = 8.0
	e.ssao_enabled = level > 0
	e.ssao_radius = 0.45 if inside else 1.4
	e.ssao_intensity = 2.2
	e.ssao_power = 1.4
	e.ssil_enabled = level > 1
	e.ssil_radius = 2.5
	e.ssil_intensity = 0.8
	e.ssr_enabled = level > 0
	e.ssr_max_steps = [16, 32, 64, 96][level]
	e.ssr_fade_in = 0.1
	e.ssr_fade_out = 1.6
	e.sdfgi_enabled = level > 2 and inside
	e.sdfgi_use_occlusion = true
	e.sdfgi_min_cell_size = 0.12
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 0.9
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 1.3
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.10

## Matière PBR en projection monde, carte 2K.
static func mat(tex: String, scale: float, tint := Color.WHITE, rough := 1.0, metal := 0.0, nor := 1.0) -> StandardMaterial3D:
	var key := [tex, scale, tint, rough, metal, nor]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	var b := "res://assets/pc/tex/%s_" % tex
	m.albedo_texture = load(b + "col.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(b + "nor.jpg")
	m.normal_scale = nor
	m.roughness_texture = load(b + "rough.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m

static func flat(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var key := [c, rough, metal]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m

static func prop(parent: Node3D, id: String, pos: Vector3, yaw := 0.0, k := 1.0) -> Node3D:
	var n: Node3D = (load("res://assets/pc/models/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * k
	parent.add_child(n)
	return n

const SKY := {"jour": "zwartkops_straight_afternoon", "soir": "zwartkops_straight_sunset", "pluie": "kloofendal_overcast_puresky", "nuit": "rogland_clear_night"}

## Extérieur : ciel photographié d'un vrai circuit, soleil accordé, brume et pluie.
static func outdoor(parent: Node3D, when: String) -> Environment:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/pc/hdri/%s.hdr" % SKY[when])
	pm.energy_multiplier = {"jour": 1.0, "soir": 1.0, "pluie": 0.8, "nuit": 0.35}[when]
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_512
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = {"jour": 1.0, "soir": 1.1, "pluie": 1.0, "nuit": 1.4}[when]
	effects(e, false)
	e.tonemap_exposure = {"jour": 1.0, "soir": 1.15, "pluie": 1.0, "nuit": 1.5}[when]
	e.fog_enabled = true
	e.fog_light_color = {"jour": Color(0.62, 0.70, 0.80), "soir": Color(0.72, 0.52, 0.40), "pluie": Color(0.48, 0.52, 0.56), "nuit": Color(0.02, 0.03, 0.05)}[when]
	e.fog_density = {"jour": 0.0007, "soir": 0.0012, "pluie": 0.0045, "nuit": 0.0015}[when]
	e.fog_sky_affect = 0.0 if when != "pluie" else 0.25
	e.fog_aerial_perspective = 0.5
	we.environment = e
	parent.add_child(we)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = {"jour": Vector3(-42, 60, 0), "soir": Vector3(-11, 75, 0), "pluie": Vector3(-65, 40, 0), "nuit": Vector3(-50, 20, 0)}[when]
	l.light_energy = {"jour": 2.2, "soir": 2.0, "pluie": 0.35, "nuit": 0.06}[when]
	l.light_color = {"jour": Color(1, 0.95, 0.87), "soir": Color(1, 0.62, 0.34), "pluie": Color(0.85, 0.9, 1), "nuit": Color(0.6, 0.7, 1)}[when]
	l.light_angular_distance = 0.6
	l.shadow_enabled = when != "nuit"
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	l.directional_shadow_max_distance = 160.0
	l.directional_shadow_blend_splits = true
	parent.add_child(l)
	return e
