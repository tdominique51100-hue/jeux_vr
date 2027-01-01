class_name Hall
extends Node3D
## Atelier complet de l'édition PC. Un seul bâtiment pour tous les écrans : on le décale pour que le poste voulu tombe à l'origine.
const HX := 14.0
const HZ := 9.0
const HY := 5.0
## Postes de travail, en coordonnées de l'atelier.
const POST := {"moteur": Vector3(-6.0, 0, 1.6), "voiture": Vector3(4.0, 0, 2.2), "stock": Vector3(4.2, 0, -5.0)}
var solids: Array[Rect2] = []   ## obstacles au sol pour la marche (x, z)
var tubes: ShaderMaterial
var env: Environment
var probe: ReflectionProbe

static func build(parent: Node3D, post: String) -> Hall:
	var h := Hall.new()
	h.position = -(POST[post] as Vector3) if POST.has(post) else Vector3.ZERO
	parent.add_child(h)
	h._make()
	return h

const FLOOR := """shader_type spatial;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rou : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D big : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = VERTEX; }
void fragment() {
	vec2 uv = wp.xz * 0.28;
	vec3 c = texture(col, uv).rgb;
	float l = dot(c, vec3(0.333));
	float stain = smoothstep(0.70, 0.86, texture(big, wp.xz * 0.11).g) ;
	float wear = smoothstep(0.62, 0.9, texture(big, wp.zx * 0.23 + 0.4).g);
	vec2 j = abs(fract(wp.xz / vec2(4.67, 4.5) + vec2(0.5)) - 0.5) * vec2(4.67, 4.5);
	float joint = 1.0 - smoothstep(0.004, 0.012, min(j.x, j.y));
	ALBEDO = mix(vec3(0.15, 0.155, 0.165) * (0.55 + l * 0.95), vec3(0.055), stain * 0.35);
	ALBEDO = mix(ALBEDO, vec3(0.012), joint);
	NORMAL_MAP = texture(nor, uv).rgb;
	NORMAL_MAP_DEPTH = 0.22;
	ROUGHNESS = clamp(0.13 + texture(rou, uv).g * 0.20 + wear * 0.16 + joint * 0.5, 0.05, 1.0);
	SPECULAR = 0.6;
}"""

const TUBE := """shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.93, 0.97, 1.0);
uniform float power = 7.0;
void fragment() { ALBEDO = tint * power; }"""

func _add(mesh: Mesh, m: Material, p: Vector3, r := Vector3.ZERO) -> MeshInstance3D: return Kit.add(self, mesh, m, p, r)

func _slab(size: Vector3, m: Material, p: Vector3) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, m, p)

func _solid(c: Vector3, w: float, d: float) -> void: solids.append(Rect2(c.x - w * 0.5, c.z - d * 0.5, w, d))

func _put(id: String, p: Vector3, yaw := 0.0, k := 1.0, w := 0.0, d := 0.0) -> Node3D:
	if w > 0.0: _solid(p, w, d)
	return Gfx.prop(self, id, p, yaw, k)

func _make() -> void:
	_env()
	_shell()
	_lights()
	_furniture()
	_signs()
	probe = ReflectionProbe.new()
	probe.size = Vector3(HX * 2.0, HY + 0.4, HZ * 2.0)
	probe.position = Vector3(0, HY * 0.5, 0)
	probe.origin_offset = Vector3(0, -0.7, 0)
	probe.box_projection = true
	probe.interior = true
	probe.enable_shadows = false
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.78, 0.84, 0.92)
	probe.ambient_color_energy = 0.42 if Gfx.level < 3 else 0.2
	probe.intensity = 1.0
	add_child(probe)

func _env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.80, 0.92)
	env.ambient_light_energy = 0.30 if Gfx.level < 3 else 0.12
	Gfx.effects(env, true)
	env.tonemap_exposure = 1.15
	if Gfx.level > 1:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.006
		env.volumetric_fog_albedo = Color(0.85, 0.9, 1)
		env.volumetric_fog_length = 24.0
		env.volumetric_fog_ambient_inject = 0.1
	we.environment = env
	add_child(we)

func _shell() -> void:
	var sh := Shader.new()
	sh.code = FLOOR
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in [["col", "col"], ["nor", "nor"], ["rou", "rough"]]: m.set_shader_parameter(k[0], load("res://assets/pc/tex/brushed_concrete_%s.jpg" % k[1]))
	m.set_shader_parameter("big", load("res://assets/tex/grey_plaster_rough.jpg"))
	var pl := PlaneMesh.new()
	pl.size = Vector2(HX * 2.0, HZ * 2.0)
	_add(pl, m, Vector3.ZERO)
	var upper := Gfx.mat("concrete_wall_008", 0.3, Color(0.86, 0.87, 0.88), 0.95)
	var lower := Gfx.mat("concrete_wall_008", 0.3, Color(0.24, 0.25, 0.275), 0.6)
	var brick := Gfx.mat("large_red_bricks", 0.42, Color(0.50, 0.47, 0.46), 1.0, 0.0, 1.3)
	var trim := Gfx.flat(Color(1.0, 0.36, 0.02), 0.4)
	var dark := Gfx.flat(Color(0.03, 0.032, 0.036), 0.45, 0.3)
	# murs : soubassement anthracite, filet orange, partie haute claire ; pignon gauche en brique
	for sg: float in [-1.0, 1.0]:
		_slab(Vector3(HX * 2, 1.3, 0.3), lower, Vector3(0, 0.65, sg * (HZ + 0.15)))
		_slab(Vector3(HX * 2, HY - 1.3, 0.3), upper, Vector3(0, 1.3 + (HY - 1.3) * 0.5, sg * (HZ + 0.17)))
		_slab(Vector3(HX * 2, 0.05, 0.02), trim, Vector3(0, 1.32, sg * (HZ - 0.005)))
		_slab(Vector3(HX * 2, 0.12, 0.02), dark, Vector3(0, 0.06, sg * (HZ - 0.008)))
	_slab(Vector3(0.3, HY, HZ * 2), brick, Vector3(-HX - 0.15, HY * 0.5, 0))
	_slab(Vector3(0.02, 0.14, HZ * 2), dark, Vector3(-HX + 0.008, 0.07, 0))
	_slab(Vector3(0.3, HY, HZ * 2), upper, Vector3(HX + 0.15, HY * 0.5, 0))
	# plafond en bac acier, fermes et chemins de câbles
	_slab(Vector3(HX * 2, 0.1, HZ * 2), Gfx.mat("box_profile_metal_sheet", 0.5, Color(0.16, 0.165, 0.18), 0.8, 0.3), Vector3(0, HY + 0.05, 0))
	var steel := Gfx.flat(Color(0.055, 0.058, 0.065), 0.5, 0.6)
	for i in 6:
		var x := -HX + 2.0 + i * (HX * 2.0 - 4.0) / 5.0
		_slab(Vector3(0.14, 0.03, HZ * 2), steel, Vector3(x, HY - 0.05, 0))
		_slab(Vector3(0.14, 0.03, HZ * 2), steel, Vector3(x, HY - 0.45, 0))
		for k in 18:
			var z := -HZ + 0.5 + k
			_slab(Vector3(0.05, 0.60, 0.04), steel, Vector3(x, HY - 0.25, z)).rotation.x = 0.85 * (1.0 if k % 2 == 0 else -1.0)
		for sg: float in [-1.0, 1.0]: _slab(Vector3(0.22, HY, 0.18), steel, Vector3(x, HY * 0.5, sg * (HZ - 0.09)))
	for z: float in [-HZ + 1.2, HZ - 1.2]:
		_slab(Vector3(HX * 2, 0.015, 0.3), steel, Vector3(0, HY - 0.62, z))
		for q in 5: _add(Geo.cyl(0.011, HX * 2.0, 8), Gfx.flat([Color(0.02, 0.02, 0.02), Color(0.5, 0.1, 0.02), Color(0.02, 0.08, 0.3), Color(0.02, 0.02, 0.02), Color(0.3, 0.3, 0.3)][q], 0.6), Vector3(0, HY - 0.60, z - 0.1 + q * 0.045), Vector3(0, 0, PI / 2))
	# gaine de ventilation
	var duct := Gfx.flat(Color(0.52, 0.54, 0.56), 0.32, 0.9)
	_add(Geo.cyl(0.28, HX * 2.0 - 1.0, 40), duct, Vector3(0, HY - 0.85, -HZ + 2.3), Vector3(0, 0, PI / 2))
	for i in 14: _add(Geo.torus(0.285, 0.012), duct, Vector3(-HX + 1.5 + i * 2.0, HY - 0.85, -HZ + 2.3), Vector3(0, 0, PI / 2))
	for i in 4: _add(Geo.cyl(0.13, 0.3, 28, 0.18), duct, Vector3(-9.0 + i * 6.0, HY - 1.2, -HZ + 2.3), Vector3(PI, 0, 0))
	# portes sectionnelles vitrées à droite
	for z: float in [2.2, -5.0]:
		_slab(Vector3(0.06, 3.5, 4.2), dark, Vector3(HX - 0.01, 1.75, z))
		for r in 6:
			var win := r in [2, 3]
			_slab(Vector3(0.05, 0.53, 3.9), Gfx.flat(Color(0.42, 0.44, 0.47), 0.35, 0.8), Vector3(HX - 0.05, 0.31 + r * 0.56, z))
			if win:
				for w in 4: _slab(Vector3(0.02, 0.38, 0.82), Kit.glow(Color(0.35, 0.50, 0.72), 0.9), Vector3(HX - 0.075, 0.31 + r * 0.56, z - 1.42 + w * 0.95))
		for q: float in [-2.2, 2.2]: _slab(Vector3(0.12, 3.6, 0.14), trim, Vector3(HX - 0.06, 1.8, z + q))
	# marquage au sol
	for p in ["moteur", "voiture", "stock"]:
		var c: Vector3 = POST[p]
		var s := Vector2(4.4, 3.6) if p == "moteur" else Vector2(6.4, 3.8)
		var paint := Gfx.flat(Color(0.62, 0.25, 0.015) if p != "stock" else Color(0.42, 0.43, 0.45), 0.5)
		for q: float in [-1.0, 1.0]:
			_slab(Vector3(s.x, 0.003, 0.07), paint, c + Vector3(0, 0.002, q * s.y * 0.5))
			_slab(Vector3(0.07, 0.003, s.y), paint, c + Vector3(q * s.x * 0.5, 0.002, 0))

## Plafonnier hexagonal à LED au-dessus des postes, tubes linéaires ailleurs.
func _lights() -> void:
	var sh := Shader.new()
	sh.code = TUBE
	tubes = ShaderMaterial.new()
	tubes.shader = sh
	var xf: Array[Transform3D] = []
	var hexes := func(c: Vector3, nx: int, nz: int) -> void:
		var a := 0.62
		var seen := {}
		for i in nx:
			for k in nz:
				var o := c + Vector3((i - (nx - 1) * 0.5) * a * 1.5, 0, (k - (nz - 1) * 0.5) * a * sqrt(3.0) + (a * sqrt(3.0) * 0.5 if i % 2 == 1 else 0.0))
				for e in 6:
					var p := o + Vector3(cos(e * PI / 3), 0, sin(e * PI / 3)) * a
					var q := o + Vector3(cos((e + 1) * PI / 3), 0, sin((e + 1) * PI / 3)) * a
					var mid := ((p + q) * 0.5).snapped(Vector3.ONE * 0.02)
					if seen.has(mid): continue
					seen[mid] = 1
					xf.append(Transform3D(Basis(Vector3.UP, -atan2(q.z - p.z, q.x - p.x)).scaled_local(Vector3(a * 0.94, 1, 1)), (p + q) * 0.5))
	var y := 3.72
	hexes.call(Vector3(POST.moteur.x, y, POST.moteur.z), 5, 3)
	hexes.call(Vector3(POST.voiture.x, y, POST.voiture.z), 7, 3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bar := BoxMesh.new()
	bar.size = Vector3(1, 0.022, 0.028)
	mm.mesh = bar
	for r in [[-13, 13, -HZ + 0.9 + 3.3], [-13, 13, HZ - 1.6]]:
		for i in 9: xf.append(Transform3D(Basis().scaled(Vector3(1.8, 1.4, 2.0)), Vector3(-12.0 + i * 3.0, HY - 0.75, r[2])))
	mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = tubes
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# éclairage réel : un groupe de projecteurs larges et doux par poste
	for p in ["moteur", "voiture", "stock"]:
		var c: Vector3 = POST[p]
		var w := 1.0 if p == "moteur" else 1.7
		for i in 4:
			var s := SpotLight3D.new()
			s.position = c + Vector3((float(i % 2) - 0.5) * 2.2 * w, 3.68, (float(i / 2) - 0.5) * 2.0)
			s.rotation_degrees = Vector3(-90, 0, 0)
			s.spot_angle = 74
			s.spot_angle_attenuation = 0.6
			s.spot_range = 9.0
			s.light_energy = 3.0 if p != "stock" else 1.5
			s.light_color = Color(0.94, 0.97, 1.0)
			s.light_size = 0.35
			s.light_specular = 0.05
			s.shadow_enabled = p != "stock" and (i in [0, 3] or Gfx.level > 1)
			s.shadow_bias = 0.03
			s.shadow_blur = 1.6
			s.light_volumetric_fog_energy = 0.6
			add_child(s)
	for x: float in [-10.0, -3.3, 3.3, 10.0]:
		for z: float in [-HZ + 3.0, HZ - 2.2]:
			var o := OmniLight3D.new()
			o.position = Vector3(x, HY - 1.2, z)
			o.omni_range = 11.0
			o.light_energy = 3.2
			o.light_color = Color(0.93, 0.96, 1.0)
			o.light_size = 0.5
			o.light_specular = 0.2
			o.shadow_enabled = false
			add_child(o)
	# filets de lumière chaude : bureau et mur de brique
	for z: float in [-5.5, 0.0, 5.5]:
		var o := SpotLight3D.new()
		o.position = Vector3(-HX + 0.7, HY - 1.0, z)
		o.look_at_from_position(o.position, Vector3(-HX, 0.6, z), Vector3.BACK)
		o.spot_angle = 55
		o.spot_range = 6.0
		o.light_energy = 5.0
		o.light_color = Color(1.0, 0.66, 0.34)
		add_child(o)

func _furniture() -> void:
	# mur du fond : établi, étau, instruments, rayonnages
	var top := Gfx.flat(Color(0.30, 0.17, 0.08), 0.45)
	var leg := Gfx.flat(Color(0.05, 0.053, 0.06), 0.4, 0.5)
	for bx: float in [-9.2, -5.6]:
		_add(Kit.box(Vector3(3.3, 0.055, 0.78), 0.008), top, Vector3(bx, 0.91, -HZ + 0.45))
		for q: float in [-1.55, 0.0, 1.55]:
			_add(Kit.box(Vector3(0.06, 0.88, 0.06), 0.005), leg, Vector3(bx + q, 0.44, -HZ + 0.12))
			_add(Kit.box(Vector3(0.06, 0.88, 0.06), 0.005), leg, Vector3(bx + q, 0.44, -HZ + 0.78))
		_add(Kit.box(Vector3(3.2, 0.03, 0.70), 0.005), leg, Vector3(bx, 0.22, -HZ + 0.45))
		for k in 4:
			_add(Kit.box(Vector3(0.70, 0.20, 0.03), 0.006), Gfx.flat(Color(0.75, 0.10, 0.02), 0.35), Vector3(bx - 1.14 + k * 0.76, 0.78, -HZ + 0.83))
			_add(Kit.box(Vector3(0.26, 0.018, 0.022), 0.004), Gfx.flat(Color(0.7, 0.72, 0.75), 0.25, 0.9), Vector3(bx - 1.14 + k * 0.76, 0.82, -HZ + 0.85))
		_solid(Vector3(bx, 0, -HZ + 0.45), 3.3, 0.9)
		# panneau perforé et outils accrochés
		_add(Kit.box(Vector3(3.2, 1.15, 0.03), 0.004), Gfx.flat(Color(0.085, 0.09, 0.10), 0.5, 0.4), Vector3(bx, 1.85, -HZ + 0.05))
	_put("bench_vice_01", Vector3(-10.3, 0.937, -HZ + 0.55), 0.1)
	_put("retro_multimeter", Vector3(-5.9, 0.937, -HZ + 0.45), 0.2)
	_put("lubricant_spray", Vector3(-8.2, 0.937, -HZ + 0.3))
	_put("small_oil_can_01", Vector3(-8.6, 0.937, -HZ + 0.4), 0.8)
	_put("spray_paint_bottles", Vector3(-4.6, 0.937, -HZ + 0.3))
	_put("classic_laptop", Vector3(-6.7, 0.937, -HZ + 0.5), 0.05)
	_put("Drill_01", Vector3(-9.5, 0.937, -HZ + 0.45), 1.2)
	var hung := ["adjustable_wrench", "pliers", "screwdriver", "cross_pein_hammer", "pipe_wrench"]
	for i in 15:
		var t := Gfx.prop(self, hung[i % 5], Vector3.ZERO)
		var b := bounds(t)
		# debout contre le panneau, quelle que soit l'orientation d'origine du modèle
		var ax := b.size.max_axis_index()
		var thin := b.size.min_axis_index()
		var up := Vector3.ZERO; up[ax] = 1.0
		var nn := Vector3.ZERO; nn[thin] = 1.0
		var src := Basis(up.cross(nn), up, nn)
		t.basis = src.inverse()
		t.position = Vector3(-10.5 + i * 0.41 + (0.5 if i > 7 else 0.0), 2.0 - 0.18 * (i % 2), -HZ + 0.09) - t.basis * b.get_center()
	_put("worn_metal_rack", Vector3(-1.8, 0, -HZ + 0.45), 0.0, 1.0, 1.8, 0.8)
	_put("steel_frame_shelves_03", Vector3(0.7, 0, -HZ + 0.45), 0.0, 1.0, 1.8, 0.8)
	# rayonnages garnis : caisses, cartons, bidons, chacun posé à la hauteur réelle de sa tablette
	var stock := [["plastic_crate_01", 0.34], ["oil_tin", 0.16], ["cardboard_box_01", 0.46], ["plastic_crate_03", 0.52], ["cleaner_tin_01", 0.13], ["metal_jerrycan_green", 0.38], ["plastic_crate_02", 0.54]]
	var rg := RandomNumberGenerator.new()
	rg.seed = 21
	var fill := func(x0: float, x1: float, z: float, ys: Array, high: float) -> void:
		for y: float in ys:
			var x := x0
			while true:
				var it: Array = stock[rg.randi() % stock.size()]
				if x + it[1] > x1: break
				if not (it[0] == "metal_jerrycan_green" and high < 0.55): Gfx.prop(self, it[0], Vector3(x + it[1] * 0.5, y, z + rg.randf_range(-0.04, 0.04)), rg.randf_range(-0.12, 0.12))
				x += it[1] + rg.randf_range(0.02, 0.10)
	for q in 3:
		if q > 0: _put("worn_metal_rack", Vector3(-1.8 + q * 6.6 + (0.0 if q == 1 else -5.6), 0, -HZ + 0.45), 0.0, 1.0, 1.0, 0.8)
		var rx := -1.8 + q * 6.6 + (0.0 if q < 2 else -5.6)
		fill.call(rx - 0.42, rx + 0.42, -HZ + 0.45, [0.45, 0.93, 1.43, 1.91], 0.45)
	fill.call(-3.75, -2.7, -6.4, [1.29], 0.6)
	_put("industrial_storage_cart", Vector3(-3.2, 0, -6.4), 0.4, 1.0, 1.2, 0.9)
	# autour du poste moteur
	_put("tool_cart", Vector3(-8.7, 0, 0.1), 1.25, 1.0, 1.0, 1.0)
	Kit.scan(self, "metal_tool_chest", Vector3(-6.4, 0, -1.2), 0.1); _solid(Vector3(-6.4, 0, -1.2), 1.2, 0.8)
	_put("metal_stool_01", Vector3(-4.0, 0, 3.0), 0.0, 1.0, 0.4, 0.4)
	_put("old_military_compressor", Vector3(-12.9, 0, 0.6), 0.0, 1.0); _solid(Vector3(-13.3, 0, -3.6), 1.0, 2.0)
	Kit.scan(self, "portable_welding_cart", Vector3(-1.6, 0, -3.6), -0.7); _solid(Vector3(-1.6, 0, -3.6), 0.8, 0.8)
	Kit.scan(self, "drill_press_01", Vector3(-12.6, 0, -7.6), 0.6); _solid(Vector3(-12.6, 0, -7.6), 0.8, 0.8)
	for i in 5: Kit.scan(self, "old_tyre", Vector3(10.8 + (i % 2) * 0.03, i * 0.2, 7.9), i * 0.7).rotation.x = 0.0
	_solid(Vector3(10.8, 0, 7.9), 0.8, 0.8)
	_put("rusted_wheel_rim_01", Vector3(11.8, 0, 7.8), 0.4)
	# bureau et coin d'accueil contre la brique
	_put("metal_office_desk", Vector3(-12.6, 0, 5.4), PI / 2, 1.0, 1.0, 2.0)
	_put("desk_lamp_arm_01", Vector3(-12.9, 0.75, 6.0), 1.2)
	_put("Sofa_01", Vector3(-9.4, 0, 8.0), PI, 1.0, 2.2, 1.0)
	_put("coffee_table_round_01", Vector3(-9.4, 0, 6.6), 0.0, 1.0, 0.9, 0.9)
	# divers
	_put("covered_car", Vector3(10.6, 0, -5.4), PI / 2, 1.0, 4.6, 2.2)
	_put("Barrel_01", Vector3(13.0, 0, -0.9), 0.3, 1.0, 0.7, 0.7)
	_put("Barrel_01", Vector3(12.8, 0, -1.6), 1.7, 1.0, 0.7, 0.7)
	_put("metal_jerrycan_green", Vector3(12.2, 0, -1.2), 0.5)
	_put("hand_truck", Vector3(13.2, 0, 5.6), -PI / 2, 1.0, 0.6, 0.6)
	_put("metal_trash_can", Vector3(-3.6, 0, -8.3), 0.0, 1.0, 0.5, 0.5)
	for i in 5: _put("cardboard_box_01", Vector3(7.2 + (i % 3) * 0.62, 0.42 * (i / 3), 8.3 - (i / 3) * 0.05), i * 0.3 - 0.4)
	_solid(Vector3(7.8, 0, 8.3), 1.9, 0.8)
	Kit.scan(self, "korean_fire_extinguisher_01", Vector3(-1.0, 0, 8.6), PI)
	_put("ladder_sectioned_01", Vector3(2.6, 0, 8.75), 0.0)
	_put("power_box_01", Vector3(3.2, 1.6, -HZ + 0.02))
	_put("security_camera_01", Vector3(HX - 0.4, 4.0, HZ - 0.4), -2.4)
	# rail de levage au-dessus du poste moteur
	var yel := Gfx.flat(Color(0.95, 0.52, 0.02), 0.4, 0.1)
	_slab(Vector3(0.12, 0.02, HZ * 2), yel, Vector3(-3.5, 4.32, 0)); _slab(Vector3(0.12, 0.02, HZ * 2), yel, Vector3(-3.5, 4.12, 0)); _slab(Vector3(0.015, 0.2, HZ * 2), yel, Vector3(-3.5, 4.22, 0))
	_add(Kit.box(Vector3(0.32, 0.34, 0.42), 0.03), yel, Vector3(-3.5, 3.92, -1.8))
	_add(Geo.cyl(0.012, 1.1, 8), Gfx.flat(Color(0.5, 0.5, 0.52), 0.3, 0.9), Vector3(-3.5, 3.2, -1.8))
	_add(Geo.torus(0.05, 0.014), Gfx.flat(Color(0.5, 0.5, 0.52), 0.3, 0.9), Vector3(-3.5, 2.6, -1.8), Vector3(PI / 2, 0, 0))

static func bounds(n: Node3D) -> AABB:
	var b := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var q: Node = m
		while q != n:
			t = (q as Node3D).transform * t
			q = q.get_parent()
		var a := t * m.mesh.get_aabb()
		b = a if first else b.merge(a)
		first = false
	return b

func text(t: String, p: Vector3, yaw: float, size: float, c := Color.WHITE, glow := 1.0) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	l.font_size = 128
	l.pixel_size = size / 128.0
	l.modulate = Color(c.r * glow, c.g * glow, c.b * glow, 1)
	l.outline_size = 0
	l.position = p
	l.rotation.y = yaw
	l.double_sided = false
	add_child(l)
	return l

func _signs() -> void:
	# enseigne lumineuse sur la brique
	text("MÉCANO", Vector3(-HX + 0.03, 3.45, -1.0), PI / 2, 1.05, Color(1.0, 0.36, 0.04), 4.0)
	text("SIMULATEUR", Vector3(-HX + 0.03, 2.75, -1.0), PI / 2, 0.40, Color(0.95, 0.97, 1.0), 3.0)
	var o := OmniLight3D.new()
	o.position = Vector3(-HX + 0.8, 3.2, -1.0)
	o.light_color = Color(1.0, 0.42, 0.10)
	o.light_energy = 2.2
	o.omni_range = 4.0
	add_child(o)
	text("POSTE 1   MOTEURS", Vector3(-9.6, 3.2, -HZ + 0.04), 0, 0.36, Color(0.85, 0.87, 0.9))
	text("POSTE 2   CARROSSERIE", Vector3(4.8, 3.0, -HZ + 0.04), 0, 0.36, Color(0.85, 0.87, 0.9))
	text("ESSAIS", Vector3(HX - 0.03, 3.9, 2.2), -PI / 2, 0.5, Color(1.0, 0.45, 0.05), 2.0)
