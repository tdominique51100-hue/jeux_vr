class_name Cathedrale
extends Node3D
## Notre-Dame de Reims modélisée (tools/cathedrale.py), posée à la place du volume tiré d'OpenStreetMap.
const P := "res://assets/pc/ville/cathedrale.glb"
const OMBRE := "res://assets/pc/ville/cathedrale_ombre.bin"
const CROISEE := Vector2(-4.75, 4.05)
const AXE := Vector2(0.858, -0.514)          ## de la façade vers le chevet, dans le plan
var pierre: ShaderMaterial

static func prete() -> bool: return Gfx.on and ResourceLoader.exists(P)

func setup(when: String, soleil: Vector3) -> void:
	var nuit: float = {"nuit": 1.0, "soir": 0.35}.get(when, 0.0)
	var wet := 1.0 if when == "pluie" else 0.0
	pierre = ShaderMaterial.new()
	pierre.shader = load("res://view/cathedrale.gdshader")
	for k in [["pierre", "res://assets/pc/ville/taille_col.jpg"], ["relief", "res://assets/pc/ville/taille_nor.jpg"], ["tache", "res://assets/reims/enduit.jpg"]]: pierre.set_shader_parameter(k[0], load(k[1]))
	pierre.set_shader_parameter("wet", wet)
	pierre.set_shader_parameter("night", nuit)
	pierre.set_shader_parameter("soleil", soleil)
	var f := FileAccess.open(OMBRE, FileAccess.READ)
	var q := []
	for i in 6: q.append(f.get_32())
	for i in 3: if q[3 + i] > 1 << 31: q[3 + i] -= 1 << 32
	var b := f.get_buffer(f.get_length() - 24).decompress(q[0] * q[1] * q[2] * 2, FileAccess.COMPRESSION_ZSTD)
	var im: Array[Image] = []
	for i in q[2]: im.append(Image.create_from_data(q[0], q[1], false, Image.FORMAT_RG8, b.slice(i * q[0] * q[1] * 2, (i + 1) * q[0] * q[1] * 2)))
	var vol := ImageTexture3D.new()
	vol.create(Image.FORMAT_RG8, q[0], q[1], q[2], false, im)
	pierre.set_shader_parameter("ombre", vol)
	pierre.set_shader_parameter("coin", Vector3(q[3], q[4], q[5]) / 10.0)
	pierre.set_shader_parameter("taille", Vector3(q[0], q[1], q[2]) * 0.5)
	var v := ShaderMaterial.new()
	v.shader = load("res://view/vitrail.gdshader")
	v.set_shader_parameter("night", nuit)
	var ard := StandardMaterial3D.new()
	ard.uv1_triplanar = true
	ard.uv1_scale = Vector3.ONE * 0.16
	ard.albedo_texture = load("res://assets/pc/ville/ardoises_col.jpg")
	ard.normal_enabled = true
	ard.normal_texture = load("res://assets/pc/ville/ardoises_nor.jpg")
	ard.roughness = 0.55 - 0.3 * wet
	ard.albedo_color = Color(0.85, 0.90, 1.0)
	ard.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mats := {"pierre": pierre, "vitrail": v, "ardoise": ard, "plomb": Gfx.flat(Color(0.20, 0.22, 0.225), 0.5 - 0.2 * wet, 0.35), "porte": Gfx.flat(Color(0.20, 0.045, 0.03), 0.6), "sombre": Gfx.flat(Color(0.05, 0.05, 0.055), 0.5, 0.4)}
	for m in mats.values(): if m is StandardMaterial3D: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var n: Node3D = (load(P) as PackedScene).instantiate()
	add_child(n)
	for c: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		c.lod_bias = 6.0          # la dentelle de pierre reste lisible de loin
		for i in c.mesh.get_surface_count():
			var nom := c.mesh.surface_get_material(i).resource_name
			if mats.has(nom): c.set_surface_override_material(i, mats[nom])
	transform = Transform3D(Basis(Vector3(AXE.x, 0, AXE.y), Vector3.UP, Vector3(-AXE.y, 0, AXE.x)), Vector3(CROISEE.x, Relief.h(Vector2(-CROISEE.x + AXE.x * 84.0, CROISEE.y - AXE.y * 84.0)) + 0.12, CROISEE.y))
