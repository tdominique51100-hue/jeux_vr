shader_type spatial;
render_mode cull_disabled;
// Verrière : pièces de verre coloré serties de plomb, sombres le jour, éclairées la nuit. UV : mètres dans le plan de la baie.
uniform float night = 0.0;
vec2 h22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
void fragment() {
	vec2 p = UV * 4.2, i = floor(p), f = fract(p), m; float d1 = 9.0, d2 = 9.0;
	for (int y = -1; y < 2; y++) for (int x = -1; x < 2; x++) { vec2 g = vec2(float(x), float(y)), o = g + 0.5 + 0.42 * (h22(i + g) - 0.5) * 2.0 - f; float d = dot(o, o); if (d < d1) { d2 = d1; d1 = d; m = i + g; } else if (d < d2) d2 = d; }
	float w = fwidth(p.x) + fwidth(p.y), vu = clamp(1.4 - w * 1.3, 0.0, 1.0), pl = (1.0 - smoothstep(0.03, 0.03 + w, sqrt(d2) - sqrt(d1))) * vu; vec2 h = h22(m + 7.0);
	vec3 c = h.x < 0.45 ? vec3(0.03, 0.08, 0.42) : h.x < 0.70 ? vec3(0.42, 0.02, 0.03) : h.x < 0.82 ? vec3(0.05, 0.28, 0.12) : h.x < 0.92 ? vec3(0.55, 0.36, 0.05) : vec3(0.45, 0.42, 0.36); c = mix(vec3(0.20, 0.10, 0.14), c * (0.6 + 0.8 * h.y), vu);
	float ba = max(step(0.965, fract(UV.y / 0.9)), step(0.97, fract(UV.x / 1.1))) * vu; pl = max(pl, ba);
	ALBEDO = mix(c * 0.22 + 0.006, vec3(0.02), pl); ROUGHNESS = mix(0.10 + 0.08 * h.y, 0.6, pl); SPECULAR = 0.6; METALLIC = 0.0; EMISSION = c * (1.0 - pl) * (0.02 + 0.55 * night);
	NORMAL = normalize(NORMAL + (1.0 - pl) * vu * vec3(h - 0.5, 0.0) * 0.06);
}
