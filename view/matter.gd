class_name Matter
extends RefCounted
## Matières des moteurs : une seule nuance de `piece.gdshader` par nom. Le suffixe « * » désigne une pièce qui tourne.
# nom : [couleur, métal, rugosité, relief ("p" plâtre, "g" grain fin), échelle, force, crasse, genre]
const T := {
	"alu": [Color(0.60, 0.61, 0.62), 0.75, 0.50, "p", 7.0, 0.42, 0.85, 0],
	"alu_brut": [Color(0.66, 0.67, 0.68), 0.85, 0.44, "p", 9.0, 0.36, 0.70, 0],
	"alu_usine": [Color(0.80, 0.81, 0.83), 0.96, 0.26, "g", 12.0, 0.06, 0.35, 4],
	"fonte": [Color(0.20, 0.205, 0.215), 0.60, 0.62, "p", 6.0, 0.75, 0.80, 0],
	"acier": [Color(0.78, 0.79, 0.81), 0.97, 0.24, "g", 8.0, 0.08, 0.45, 4],
	"boulon": [Color(0.62, 0.60, 0.54), 0.95, 0.34, "g", 20.0, 0.10, 0.45, 0],
	"zinc": [Color(0.70, 0.64, 0.46), 0.80, 0.40, "p", 9.0, 0.25, 0.60, 0],
	"inox": [Color(0.72, 0.69, 0.65), 0.95, 0.27, "g", 6.0, 0.10, 0.30, 2],
	"rouille": [Color(0.56, 0.47, 0.42), 0.35, 0.80, "p", 6.0, 0.85, 0.55, 1],
	"noir": [Color(0.035, 0.036, 0.040), 0.15, 0.42, "g", 9.0, 0.30, 0.35, 0],
	"trou": [Color(0.008, 0.008, 0.008), 0.0, 0.95, "g", 9.0, 0.0, 0.0, 0],
	"caoutchouc": [Color(0.028, 0.028, 0.030), 0.0, 0.78, "g", 14.0, 0.40, 0.45, 0],
	"plastique": [Color(0.050, 0.051, 0.054), 0.0, 0.52, "g", 16.0, 0.42, 0.45, 0],
	"gris": [Color(0.34, 0.35, 0.36), 0.0, 0.50, "g", 16.0, 0.30, 0.45, 0],
	"rouge": [Color(0.50, 0.018, 0.015), 0.10, 0.46, "g", 26.0, 0.95, 0.42, 0],
	"rouge_gaine": [Color(0.48, 0.03, 0.02), 0.0, 0.50, "g", 14.0, 0.15, 0.45, 0],
	"noir_craquele": [Color(0.030, 0.030, 0.032), 0.10, 0.50, "g", 26.0, 0.95, 0.42, 0],
	"bleu": [Color(0.03, 0.10, 0.36), 0.10, 0.36, "g", 6.0, 0.18, 0.40, 0],
	"bleu_silicone": [Color(0.02, 0.09, 0.42), 0.0, 0.42, "g", 22.0, 0.22, 0.30, 0],
	"bleu_ano": [Color(0.05, 0.14, 0.52), 0.85, 0.28, "g", 9.0, 0.05, 0.25, 0],
	"or": [Color(0.74, 0.56, 0.26), 0.92, 0.34, "g", 9.0, 0.10, 0.45, 0],
	"cuivre": [Color(0.70, 0.36, 0.20), 0.95, 0.34, "g", 9.0, 0.10, 0.45, 0],
	"orange": [Color(0.86, 0.27, 0.02), 0.0, 0.46, "g", 12.0, 0.20, 0.35, 0],
	"blanc": [Color(0.80, 0.79, 0.76), 0.0, 0.36, "g", 9.0, 0.05, 0.40, 0],
	"jaune": [Color(0.80, 0.58, 0.05), 0.0, 0.45, "g", 9.0, 0.05, 0.40, 0],
	"vert": [Color(0.06, 0.25, 0.10), 0.05, 0.45, "g", 9.0, 0.20, 0.45, 0],
	"papier": [Color(0.62, 0.50, 0.30), 0.0, 0.85, "g", 14.0, 0.30, 0.55, 0],
	"filtre": [Color(0.40, 0.035, 0.03), 0.0, 0.85, "g", 40.0, 0.60, 0.50, 0],
	"tresse": [Color(0.62, 0.62, 0.64), 0.85, 0.38, "g", 60.0, 0.90, 0.30, 0],
	"piston": [Color(0.74, 0.74, 0.75), 0.90, 0.30, "g", 9.0, 0.08, 0.30, 4],
	"magnesium": [Color(0.23, 0.235, 0.245), 0.55, 0.46, "g", 22.0, 0.55, 0.45, 0],
	"carbone": [Color(0.030, 0.031, 0.034), 0.25, 0.20, "g", 60.0, 0.55, 0.15, 0],
	"titane": [Color(0.60, 0.53, 0.52), 0.95, 0.26, "g", 5.0, 0.12, 0.25, 2],
	"ailettes": [Color(0.46, 0.47, 0.48), 0.80, 0.45, "g", 9.0, 0.0, 0.40, 3],
}
static var _shader: Shader

static func make(name: String, ao: Texture3D, box: AABB) -> ShaderMaterial:
	if not _shader: _shader = load("res://view/piece.gdshader")
	var spun := name.ends_with("*")
	var d: Array = T[name.trim_suffix("*")]
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.resource_name = name
	m.set_shader_parameter("albedo", d[0])
	m.set_shader_parameter("metal", d[1])
	m.set_shader_parameter("rough", d[2])
	m.set_shader_parameter("nor_tex", load("res://assets/tex/%s_nor.jpg" % ("grey_plaster" if d[3] == "p" else "beige_wall_001")))
	m.set_shader_parameter("var_tex", load("res://assets/tex/grey_plaster_rough.jpg"))
	m.set_shader_parameter("rust_tex", load("res://assets/tex/rust_coarse_01_col.jpg"))
	m.set_shader_parameter("grain", d[4])
	m.set_shader_parameter("relief", d[5])
	m.set_shader_parameter("dirt", d[6])
	# les stries de tournage suivent l'axe de la pièce : seulement pour ce qui tourne
	m.set_shader_parameter("kind", d[7] if d[7] != 4 or spun else 0)
	m.set_shader_parameter("ao_const", 0.8 if spun or not ao else -1.0)
	if ao:
		m.set_shader_parameter("ao_tex", ao)
		m.set_shader_parameter("ao_min", box.position)
		m.set_shader_parameter("ao_inv", Vector3.ONE / box.size)
	return m
