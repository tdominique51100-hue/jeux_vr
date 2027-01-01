shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;
// Feuilles d'un arbre : une carte par feuille, lumière qui traverse le limbe, vent. UV2 : ombre du houppier, hasard.
uniform sampler2D feuille : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform float vent = 1.0;
uniform float wet = 0.0;
uniform float fin = 1e6;          // au-delà, l'arbre est dessiné autrement
varying float ao;
varying float rnd;
varying vec3 hue;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz, w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float h = VERTEX.y;
	float t = TIME * 1.1 + dot(o.xz, vec2(0.13, 0.21)), s = length(MODEL_MATRIX[1].xyz);
	vec3 d = vec3(sin(t) + 0.5 * sin(t * 2.3 + 1.0), 0.0, cos(t * 0.8) + 0.4 * sin(t * 1.9)) * 0.010 * h * h * s;
	d += vec3(sin(TIME * 5.1 + UV2.y * 40.0 + w.x), sin(TIME * 6.3 + UV2.y * 57.0 + w.z) * 0.7, cos(TIME * 4.7 + UV2.y * 33.0)) * 0.018;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(d * vent, 0.0)).xyz;
	ao = UV2.x; rnd = UV2.y; hue = COLOR.rgb;
	if (distance(o.xz, CAMERA_POSITION_WORLD.xz) > fin) VERTEX = vec3(0.0);
}
void fragment() {
	vec4 c = texture(feuille, UV);
	float lod = textureQueryLod(feuille, UV).x;
	ALPHA = clamp((c.a - 0.45) / max(fwidth(c.a), 0.001) + 0.5, 0.0, 1.0) * step(0.12, c.a * (1.0 + lod * 0.25));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 a = c.rgb * hue * teinte * (0.80 + 0.40 * rnd); a = mix(a, a * vec3(1.25, 1.10, 0.55), step(0.93, rnd) * 0.7);
	ALBEDO = a * mix(0.72, 1.0, ao) * (1.0 - 0.25 * wet);
	AO = mix(0.45, 1.0, ao); AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(0.55, 0.25, wet); SPECULAR = 0.35;
	BACKLIGHT = a * vec3(0.85, 1.0, 0.35) * 1.5 * mix(0.35, 1.0, ao);
	if (!FRONT_FACING) NORMAL = NORMAL;       // la normale du houppier vaut pour les deux faces
}
