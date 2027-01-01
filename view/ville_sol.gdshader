shader_type spatial;
render_mode cull_disabled;
// Sol de la ville : une seule matière par tuile, la nature du sol est portée par UV.x.
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vert : filter_linear;     // végétation vue d'avion, 8,8 km de côté
uniform float wet = 0.0;
uniform vec3 herbe = vec3(1.0);     // ramène la texture d'herbe du PC aux teintes de celle du téléphone
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = vec3(0.0, 1.0, 0.0); }
float grid(vec2 p, vec2 s, float w) {
	p /= s;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 f = abs(fract(p) - 0.5) * s, a = fwidth(p) * s + 0.001;
	vec2 l = smoothstep(s * 0.5 - w - a, s * 0.5 - w + a * 0.2, f);
	return max(l.x, l.y) * clamp(0.12 / max(a.x, a.y), 0.0, 1.0);
}
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	int c = int(UV.x + 0.5);
	vec2 p = wp.xz;
	float an = UV.y * 1.5707963;                       // sens de la rue : dalles, bordures et reprises de bitume le suivent
	vec2 q = vec2(p.x * cos(an) + p.y * sin(an), -p.x * sin(an) + p.y * cos(an));
	float px = max(length(dFdx(p)), length(dFdy(p))), near = clamp(0.03 / px, 0.0, 1.0);
	vec3 a0 = texture(asphalt, p * 0.55).rgb;
	float al = dot(a0, vec3(0.34)), am = dot(textureLod(asphalt, p * 0.55, 12.0).rgb, vec3(0.34));
	vec3 a = vec3(am + (al - am) * 0.42) * vec3(1.72, 1.69, 1.66);       // grain fin d'enrobé roulé
	vec3 g = texture(grass, p * 0.16).rgb * herbe;
	float big = texture(asphalt, p * 0.013).g * 12.0 + texture(grass, p * 0.0041).g * 2.8;     // grandes taches, casse la répétition
	big = clamp((big - 0.30) * 1.6, 0.0, 1.0);
	float vg = abs(p.x) < 4390.0 && abs(p.y) < 4390.0 ? smoothstep(0.50, 0.58, texture(vert, p / 8800.0 + 0.5).r + (g.g - 0.12) * 0.25) : 0.8;      // jardins, pelouses pelées et cours : là où la photo les montre
	float soft = texture(asphalt, p * 0.047 + 0.3).g / max(am, 0.001);
	vec3 col = a * (0.92 + 0.22 * big) * (0.90 + 0.10 * soft);
	float r = 0.88, sp = 0.4, k = 0.6;
	if (c == 0 || c == 6) {
		// reprises de tranchées, joints de goudron, fissures
		vec2 cell = vec2(17.0, 5.2), id = floor(q / cell); float h = h2(id + 3.0);
		vec2 f = (fract(q / cell) - 0.5) * cell, s = vec2(1.2 + 6.0 * fract(h * 17.0), 0.35 + 0.8 * fract(h * 31.0));
		if (h > 0.80) { vec2 d = abs(f) - s; float e = max(d.x, d.y); col *= mix(1.0, h > 0.9 ? 0.80 : 1.14, smoothstep(0.02, -0.02, e)) * (1.0 - 0.45 * near * smoothstep(0.035, 0.015, abs(e))); }
		float cr = texture(asphalt, p * 0.021).g + 0.6 * texture(asphalt, p * 0.083).g, lev = am * 1.6;
		col *= 1.0 - 0.45 * near * smoothstep(0.0035, 0.0008, abs(cr - lev * 1.10)) * step(0.5, big + soft * 0.1);
		// regards de chaussée en fonte
		vec2 mc = vec2(31.0, 27.0), mi = floor(p / mc); float mh = h2(mi);
		vec2 mo = (fract(p / mc) - vec2(0.25 + 0.5 * mh, 0.25 + 0.5 * fract(mh * 13.0))) * mc; float md = length(mo);
		if (c == 0 && md < 0.42) { float pat = step(0.5, fract(mo.x * 9.0)) * step(0.5, fract(mo.y * 9.0)); col = mix(col * 0.75, vec3(0.055, 0.052, 0.05) * (1.0 + 0.9 * pat * near), smoothstep(0.34, 0.33, md)); r = mix(r, 0.45, smoothstep(0.34, 0.33, md)); }
		if (c == 6) col *= 1.10;
	}
	else if (c == 1) {
		// trottoirs : dalles de pierre dans le centre, enrobé clair ou rouge ailleurs, le même sur tout un quartier
		float d0 = length(p), zone = h2(floor(p / 230.0 + 0.2 * big)); vec3 b = a * (0.94 + 0.16 * big) * (0.94 + 0.06 * soft);
		if (d0 < 800.0 || zone > 0.86) { vec2 sz = vec2(0.60, 0.40); float j = grid(q, sz, 0.004); vec2 u = q / sz; u.x += 0.5 * mod(floor(u.y), 2.0); col = b * vec3(2.30, 2.16, 1.94) * (1.0 + (0.24 * h2(floor(u)) - 0.12) * clamp(0.25 / px, 0.0, 1.0)) * (1.0 - 0.45 * j); r = 0.8; k = 0.35; }
		else { col = b * (zone > 0.74 ? vec3(1.55, 1.08, 0.95) : vec3(1.36, 1.34, 1.30)); float j = smoothstep(0.012, 0.004, abs(fract(q.x / 5.0) - 0.5) * 5.0); col *= 1.0 - 0.3 * j * near; }
		col *= 1.0 - 0.10 * smoothstep(0.55, 0.75, h2(floor(p * 7.0))) * near * 0.0;
	}
	else if (c == 2) { col = g * vec3(0.44, 0.64, 0.50) * (0.75 + 0.5 * big); col = mix(col * vec3(1.22, 1.04, 0.95), col, 0.35 + 0.65 * vg); r = 1.0; k = 0.3; sp = 0.15; }
	else if (c == 3) { vec2 sz = length(p) < 420.0 ? vec2(0.16, 0.16) : vec2(0.80, 0.40); float j = grid(q, sz, sz.x < 0.2 ? 0.006 : 0.005); vec2 u = q / sz; u.x += 0.5 * mod(floor(u.y), 2.0); col = vec3(0.36, 0.335, 0.295) * (0.55 + a * 3.4) * (1.0 - 0.42 * j) * (1.0 + (0.34 * h2(floor(u)) - 0.17) * clamp(sz.x * 0.4 / px, 0.0, 1.0)) * (0.88 + 0.22 * big); r = 0.72; k = 0.4; }
	else if (c == 4) { col = a * vec3(3.0, 2.6, 2.0) * (0.8 + 0.4 * big); r = 1.0; }
	else if (c == 5) { col = texture(asphalt, p * 0.9).rgb * vec3(3.3, 3.1, 2.85); r = 1.0; k = 2.0; }
	else if (c == 7) { col = vec3(0.045, 0.065, 0.055); r = 0.06; sp = 0.6; k = 0.12; }
	else if (c == 8) { float m = vg, te = 1.0 - smoothstep(0.16, 0.34, texture(vert, p / 8800.0 + 0.5).r); vec3 so = vec3(dot(a, vec3(0.333))) * vec3(2.05, 1.84, 1.50) * (0.80 + 0.3 * big + 0.07 * sin(p.x * 2.1 + p.y * 1.3)); col = mix(mix(vec3(dot(a, vec3(0.333))) * vec3(1.85, 1.80, 1.70), so, te), g * vec3(0.55, 0.70, 0.58), m); r = 1.0; k = 0.5; sp = 0.2; }
	else if (c == 9) { col = mix(g * vec3(0.85, 0.85, 0.80), g * vec3(0.7, 0.88, 0.62), smoothstep(0.3, 0.7, big)); r = 1.0; k = 0.4; sp = 0.15; }
	else if (c == 10) { float us = smoothstep(0.62, 1.30, al / am + 0.45 * big * soft); col = mix(vec3(0.70, 0.70, 0.67) * (0.80 + 1.5 * a.g), col, 0.55 * us * near + 0.10); r = 0.65; k = 0.3; }     // peinture usée
	else if (c == 11) { col = vec3(0.45, 0.43, 0.41); METALLIC = 0.9; r = 0.35; k = 0.0; }
	else if (c == 12) { float j = smoothstep(0.012, 0.005, abs(fract(q.x) - 0.5)) * near; col = vec3(0.33, 0.325, 0.31) * (0.70 + 2.6 * al) * (1.0 - 0.5 * j) * (0.92 + 0.14 * h2(vec2(floor(q.x + 0.5), 1.0))); r = 0.7; }     // granit
	else if (c == 13) { col = g * vec3(0.48, 0.80, 0.58); r = 0.95; }
	vec3 f = normalize(cross(dFdx(wp), dFdy(wp)));
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (abs(f.y) < 0.6) { n = f; vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz; if (dot(n, v) < 0.0) n = -n; }
	else { vec2 t = texture(asphalt_n, p * 0.55).xy * 2.0 - 1.0; n = normalize(vec3(t.x * 0.7 * k * (1.0 - wet * 0.6), 1.0, -t.y * 0.7 * k * (1.0 - wet * 0.6))); }
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float puddle = wet * smoothstep(0.45, 0.6, big);
	ALBEDO = col * mix(1.0, 0.55, wet * (1.0 - sp * 0.2));
	ROUGHNESS = mix(r, r * mix(0.55, 0.12, puddle), wet);
	SPECULAR = sp;
}
