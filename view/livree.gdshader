shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Décor de carrosserie posé par-dessus la peinture : toit et capot d'une autre teinte, bandes, reflet nacré, paillettes.
// Tout est dessiné dans le repère de la voiture (x vers l'arrière, y en haut), donc sans couture d'un panneau à l'autre.
uniform vec4 roof : source_color = vec4(0.0);
uniform vec4 hood : source_color = vec4(0.0);
uniform vec4 flip : source_color = vec4(0.0);
uniform vec4 band : source_color = vec4(0.0);
uniform vec4 fix : source_color = vec4(0.0);      // teinte à donner aux restes de la couleur d'origine cuits dans l'image du modèle
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform int kind = 0;
uniform float roof_y = 9.0;
uniform float hood_x = -9.0;
uniform vec3 lo;
uniform vec3 hi;
uniform float flakes = 0.0;
uniform bool only_roof = false;
uniform float rough = 0.28;
uniform float metal = 0.4;
uniform float coat = 1.0;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX; n = NORMAL; }
float seg(float x, float a, float b) {
	float w = fwidth(x) * 0.7 + 1e-5;
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}
float hash(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.x + q.y) * q.z); }
void over(inout vec3 c, inout float a, vec3 k, float b) { c = mix(c, k, a + b > 0.0 ? b / max(a + b - a * b, 1e-4) : 0.0); a = a + b - a * b; }
void fragment() {
	vec3 nn = normalize(n);
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (flip.a > 0.0 && !only_roof) over(c, a, flip.rgb, flip.a * smoothstep(0.10, 0.95, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.25)) * 0.92);
	if (fix.a > 0.0) { vec3 t = texture(tex, UV).rgb; over(c, a, fix.rgb * clamp(t.r * 1.7, 0.2, 1.1), smoothstep(0.35, 0.60, (min(t.r, t.g * 1.5) - t.b) / max(t.r, 0.05)) * smoothstep(0.10, 0.22, t.r) * step(t.r * 0.35, t.g)); }
	float top = smoothstep(roof_y - 0.012, roof_y + 0.012, p.y) * smoothstep(0.60, 0.72, nn.y);
	if (roof.a > 0.0) over(c, a, roof.rgb, top);
	if (!only_roof) {
		if (hood.a > 0.0) over(c, a, hood.rgb, (1.0 - smoothstep(hood_x - 0.006, hood_x + 0.006, p.x)) * smoothstep(0.30, 0.42, nn.y) * (1.0 - smoothstep(0.70, 0.71, abs(p.z) / hi.z)));
	}
	float s = 0.0;
	float flat_ = 1.0 - smoothstep(0.55, 0.72, abs(nn.z));
	float side = smoothstep(0.45, 0.62, abs(nn.z));
	float h = (p.y - lo.y) / (hi.y - lo.y);
	if (kind == 1) s = flat_ * seg(abs(p.z), 0.055, 0.265);
	else if (kind == 2) s = flat_ * max(1.0 - step(0.19, abs(p.z)), seg(abs(p.z), 0.215, 0.235));
	else if (kind == 3) s = flat_ * max(seg(p.z, 0.16, 0.44), seg(p.z, 0.10, 0.13));
	else if (kind == 4) s = side * max(seg(h, 0.185, 0.265), seg(h, 0.285, 0.300));
	else if (kind == 5) s = (1.0 - smoothstep(0.395, 0.40, h + 0.05 * smoothstep(lo.x, hi.x, p.x))) * (1.0 - 0.0 * side);
	else if (kind == 6) { float u = (p.x - p.y * 0.75); s = side * max(seg(u, 0.30, 0.52), max(seg(u, 0.58, 0.70), seg(u, 0.75, 0.80))); }
	if (only_roof) s *= top;
	if (band.a > 0.0) over(c, a, band.rgb, s);
	float spark = 0.0;
	if (flakes > 0.0 && !only_roof) {
		float d = length(VERTEX);
		float k = hash(floor(p * 950.0));
		spark = step(0.975, k) * (1.0 - smoothstep(1.2, 4.5, d)) * flakes * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		over(c, a, vec3(0.95), spark * 0.55);
	}
	ALBEDO = c;
	METALLIC = mix(metal, 0.9, spark);
	ROUGHNESS = rough;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.03;
	ALPHA = a;
}
