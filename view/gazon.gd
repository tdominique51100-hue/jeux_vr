class_name Gazon
extends MultiMeshInstance3D
## Herbe des parcs, des terre-pleins et des voies de tram : touffes en volume autour de l'œil, serrées près de lui, et qui se fondent au loin.
const PAS := 0.34
var c: Cite
var reach := 22.0
var _at := Vector2(1e6, 1e6)
var _n := -1

func setup(city: Cite) -> void:
	c = city
	reach = [0.0, 16.0, 24.0, 36.0][Gfx.level]
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _touffe()
	multimesh.instance_count = int(PI * reach * reach / (PAS * PAS) * 0.75)
	multimesh.visible_instance_count = 0
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float wet = 0.0;
varying float haut;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; haut = UV.y;
	float t = TIME * 1.6 + o.x * 0.45 + o.z * 0.33;
	VERTEX.xz += vec2(sin(t) + 0.4 * sin(t * 2.7), cos(t * 0.8)) * 0.035 * haut * haut;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
}
void fragment() {
	vec3 a = mix(vec3(0.060, 0.105, 0.022), vec3(0.135, 0.185, 0.050), haut) * COLOR.rgb * (0.85 + 0.3 * UV.x); a = mix(a, vec3(0.26, 0.22, 0.10), step(0.90, UV.x) * 0.6); ALBEDO = a * mix(0.45, 1.0, haut) * (1.0 - 0.2 * wet); AO = mix(0.4, 1.0, haut);
	BACKLIGHT = a * vec3(0.7, 0.9, 0.3); ROUGHNESS = mix(0.75, 0.35, wet); SPECULAR = 0.3;
}"""
	m.set_shader_parameter("wet", 1.0 if c.when == "pluie" else 0.0)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Une touffe : vingt brins effilés et courbés, 30 cm de large, 1 de haut avant mise à l'échelle.
func _touffe() -> ArrayMesh:
	var g := RandomNumberGenerator.new()
	g.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var o := Vector3(g.randfn(0, 0.16), 0, g.randfn(0, 0.16))
		var a := g.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var w := Vector3(-d.z, 0, d.x) * g.randf_range(0.012, 0.022)
		var h := g.randf_range(0.45, 1.0)
		var b := g.randf_range(0.05, 0.42) * h
		var u := g.randf()
		var p := []
		for k in 4:
			var t := k / 3.0
			p.append([o + d * b * t * t + Vector3.UP * h * (t - 0.25 * t * t * b), w * (1.0 - t * t), t])
		for k in 3:
			for q in [[k, -1], [k, 1], [k + 1, 1], [k, -1], [k + 1, 1], [k + 1, -1]]:
				if k == 2 and q[0] == 3 and q[1] == -1: q = [3, 1]
				var v: Array = p[q[0]]
				st.set_normal((d * 0.6 + Vector3.UP).normalized())
				st.set_uv(Vector2(u, v[2]))
				st.add_vertex(v[0] + v[1] * q[1])
	return st.commit()

func near() -> void:
	var cam := get_viewport().get_camera_3d()
	var q := Vector2(cam.global_position.x, cam.global_position.z) if cam else c.here
	if _at.distance_to(q) < 2.5 and _n == c.tiles.size(): return
	_at = q; _n = c.tiles.size()
	var n := 0
	var r := int(reach / PAS)
	var ci := Vector2i((q / PAS).round())
	for i in range(-r, r + 1):
		for j in range(-r, r + 1):
			var k := ci + Vector2i(i, j)
			var d := Vector2(i, j).length() * PAS
			if d > reach: continue
			var h := fposmod(sin(k.x * 12.9898 + k.y * 78.233) * 43758.5453, 1.0)
			if h > 1.15 - 0.85 * d / reach: continue            # de plus en plus clairsemée
			var h2 := fposmod(h * 91.7, 1.0)
			var p := Vector2(k.x + h - 0.5, k.y + h2 - 0.5) * PAS
			var so := c.ground(p)
			if not so in [Ville.GR, Ville.SP] or c.ground(p + Vector2(0.25, 0)) != so or c.ground(p - Vector2(0.25, 0)) != so: continue
			if n >= multimesh.instance_count: break
			var s := (0.09 + 0.10 * fposmod(h * 37.3, 1.0)) * (0.55 if so == Ville.SP else 1.0) * smoothstep(reach, reach * 0.7, d)
			multimesh.set_instance_transform(n, Transform3D(Basis(Vector3.UP, h2 * TAU).scaled(Vector3(1.1, s, 1.1)), Vector3(p.x, Relief.h(Vector2(-p.x, p.y)) + 0.10, p.y)))
			multimesh.set_instance_color(n, Color(0.62 + 0.3 * h, 0.80 + 0.2 * h2, 0.55))
			n += 1
	multimesh.visible_instance_count = n
	Passants.autour(self, q, c.here_y, reach + 3.0)
