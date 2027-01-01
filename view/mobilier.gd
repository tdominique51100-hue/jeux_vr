class_name Mobilier
extends RefCounted
## Mobilier urbain et tramway modélisés (tools/mobilier.py) : mailles de l'édition PC.

static var _lus := {}
## Maille d'un objet, matières réglées pour l'heure ; null s'il n'existe pas.
static func maille(id: String, when := "jour") -> Mesh:
	var k := id + "|" + when
	if _lus.has(k): return _lus[k]
	var p := "res://assets/pc/ville/mobilier/%s.glb" % id
	var m: Mesh = null
	if Gfx.on and ResourceLoader.exists(p):
		var n: Node = (load(p) as PackedScene).instantiate()
		for c in n.find_children("*", "MeshInstance3D", true, false): m = (c as MeshInstance3D).mesh.duplicate()
		n.free()
		if m: for i in m.get_surface_count(): m.surface_set_material(i, _matiere(m.surface_get_material(i), when))
	_lus[k] = m
	return m

static func _matiere(src: Material, when: String) -> Material:
	var nom := src.resource_name
	var m: StandardMaterial3D = src.duplicate()
	m.resource_name = nom
	m.vertex_color_use_as_albedo = true
	var nuit: float = {"nuit": 1.0, "soir": 0.6}.get(when, 0.0)
	match nom:
		"lumiere": if nuit > 0.0: _luit(m, Color(1.0, 0.80, 0.54), 6.0)
		"plafonnier": _luit(m, Color(1.0, 0.95, 0.84), 0.5 + 4.0 * nuit)
		"inter", "siege", "sol": if nuit > 0.0: _luit(m, m.albedo_color * Color(1.0, 0.93, 0.80), 0.55 * nuit)
		"phare": _luit(m, Color(1.0, 0.97, 0.90), 1.2 + 5.0 * nuit)
		"afficheur": _luit(m, Color(1.0, 0.48, 0.06), 2.5)
		"led": _luit(m, Color(0.1, 0.9, 0.35), 2.0)
		"vitre", "pare", "verre":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic_specular = 0.8
			m.vertex_color_use_as_albedo = false
		"caisse", "jaune", "vert", "bleu", "rouge", "cadre", "toit":
			m.clearcoat_enabled = true; m.clearcoat = 0.7; m.clearcoat_roughness = 0.06
		"fonte", "gris", "beton", "bois", "noir":      # grain de la peinture et des matières brutes
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * (1.1 if nom in ["beton", "bois"] else 2.5)
			m.normal_enabled = true
			m.normal_scale = 0.9 if nom == "beton" else 0.25
			m.normal_texture = load("res://assets/pc/ville/dalles_nor.jpg" if nom == "beton" else "res://assets/pc/ville/enduit_nor.jpg")
	return m
static func _luit(m: StandardMaterial3D, c: Color, e: float) -> void:
	m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e

## Surface portant une matière donnée, -1 si aucune.
static func surface(m: Mesh, nom: String) -> int:
	for i in m.get_surface_count(): if m.surface_get_material(i).resource_name == nom: return i
	return -1
