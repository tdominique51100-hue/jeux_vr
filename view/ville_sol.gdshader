shader_type spatial;
render_mode cull_disabled;
// Sol de la ville : une seule matière par tuile, la nature du sol est portée par UV.x.
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet = 0.0;
uniform vec3 herbe = vec3(1.0);     // ramène la texture d'herbe du PC aux teintes de celle du téléphone
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float grid(vec2 p, vec2 s, float w) {
	p /= s;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 f = abs(fract(p) - 0.5) * s, a = fwidth(p) * s + 0.001;
	vec2 l = smoothstep(s * 0.5 - w - a, s * 0.5 - w + a * 0.2, f);
	return max(l.x, l.y) * clamp(0.12 / max(a.x, a.y), 0.0, 1.0);
}
void fragment() {
	int c = int(UV.x + 0.5);
	vec2 p = wp.xz;
	vec3 a = texture(asphalt, p * 0.21).rgb * vec3(1.50, 1.47, 1.50);   // grain éclairci pour un bitume usé
	vec3 g = texture(grass, p * 0.16).rgb * herbe;
	float big = texture(asphalt, p * 0.013).g * 12.0 + texture(grass, p * 0.0041).g * 2.8;     // grandes taches, casse la répétition
	big = clamp((big - 0.30) * 1.6, 0.0, 1.0);
	float town = smoothstep(1500.0, 500.0, length(p));      // cœurs d'îlots : cours au centre, jardins au-delà
	vec3 col = a * (0.95 + 0.35 * big);
	float r = 0.88, sp = 0.4, k = 1.0;
	if (c == 1) { float j = grid(p, vec2(3.0, 3.0), 0.012); col = a * vec3(2.5, 2.4, 2.25) * (0.88 + 0.25 * big) * (1.0 - 0.35 * j); }
	else if (c == 2) { col = g * vec3(0.62, 1.02, 0.72) * (0.75 + 0.5 * big); r = 1.0; k = 0.3; sp = 0.15; }
	else if (c == 3) { float j = grid(p, vec2(0.8, 0.5), 0.008); col = mix(vec3(0.47, 0.43, 0.37), vec3(0.30, 0.28, 0.25), j) * (0.6 + a * 4.0) * (0.85 + 0.3 * big); r = 0.75; }
	else if (c == 4) { col = a * vec3(3.0, 2.6, 2.0) * (0.8 + 0.4 * big); r = 1.0; }
	else if (c == 5) { col = texture(asphalt, p * 0.9).rgb * vec3(17.0, 19.0, 18.0); r = 1.0; k = 2.0; }
	else if (c == 6) { col = a * (1.20 + 0.3 * big); }
	else if (c == 7) { col = vec3(0.045, 0.065, 0.055); r = 0.06; sp = 0.6; k = 0.12; }
	else if (c == 8) { float m = smoothstep(0.40, 0.55, big + (g.g - 0.12) * 0.8 + 0.42 - town * 1.3); col = mix(a * vec3(1.9, 1.8, 1.62), g * vec3(0.62, 0.95, 0.70), m); r = 1.0; k = 0.5; sp = 0.2; }
	else if (c == 9) { col = mix(g * vec3(1.2, 1.1, 1.3), g * vec3(0.8, 1.15, 0.7), smoothstep(0.3, 0.7, big)); r = 1.0; k = 0.4; sp = 0.15; }
	else if (c == 10) { col = vec3(0.74, 0.74, 0.71) * (0.75 + 2.2 * a.g); r = 0.6; k = 0.3; }
	else if (c == 11) { col = vec3(0.45, 0.43, 0.41); METALLIC = 0.9; r = 0.35; k = 0.0; }
	else if (c == 12) { col = vec3(0.50, 0.49, 0.46) * (0.7 + 2.6 * a.g); r = 0.8; }
	else if (c == 13) { col = g * vec3(0.55, 1.10, 0.70); r = 0.95; }
	vec3 f = normalize(cross(dFdx(wp), dFdy(wp)));
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (abs(f.y) < 0.6) { n = f; vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz; if (dot(n, v) < 0.0) n = -n; }
	else { vec2 t = texture(asphalt_n, p * 0.21).xy * 2.0 - 1.0; n = normalize(vec3(t.x * 0.7 * k * (1.0 - wet * 0.6), 1.0, -t.y * 0.7 * k * (1.0 - wet * 0.6))); }
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float puddle = wet * smoothstep(0.45, 0.6, big);
	ALBEDO = col * mix(1.0, 0.55, wet * (1.0 - sp * 0.2));
	ROUGHNESS = mix(r, r * mix(0.55, 0.12, puddle), wet);
	SPECULAR = sp;
}
