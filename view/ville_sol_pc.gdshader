shader_type spatial;
render_mode cull_disabled;
// Sol de la ville, édition PC : matériaux numérisés (couleur, relief, rugosité, occlusion). La nature du sol est portée par UV.x, le sens de la rue par UV.y.
uniform sampler2D bit_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bit_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bit_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D fis_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fis_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dal_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dal_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dal_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D pav_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pav_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pav_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D pav_h : filter_linear_mipmap, repeat_enable;
uniform sampler2D car_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D car_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D enr_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D enr_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vert : filter_linear;     // végétation vue d'avion, 8,8 km de côté
uniform float wet = 0.0;
uniform vec3 herbe = vec3(1.0);     // ramène la texture d'herbe du PC aux teintes de celle du téléphone
varying vec3 wp;
void vertex() {
	VERTEX.xz += sign(VERTEX.xz) * step(99.99, abs(VERTEX.xz)) * 0.025;      // les carreaux de ville se chevauchent d'un cheveu : pas de fente
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = vec3(0.0, 1.0, 0.0); }
float grid(vec2 p, vec2 s, float w) {
	p /= s;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 f = abs(fract(p) - 0.5) * s, a = fwidth(p) * s + 0.001;
	vec2 l = smoothstep(s * 0.5 - w - a, s * 0.5 - w + a * 0.2, f);
	return max(l.x, l.y) * clamp(0.12 / max(a.x, a.y), 0.0, 1.0);
}
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// bruit lisse : taches sans bord net, à la différence d'une photo agrandie
float vn(vec2 p) { vec2 i = floor(p), f = p - i; f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
// Deux lectures tournées l'une par rapport à l'autre, mêlées par plages : le motif ne se répète plus.
vec3 deux(sampler2D t, vec2 u, vec2 dx, vec2 dy, float m) {
	return mix(textureGrad(t, u, dx, dy).rgb, textureGrad(t, vec2(-u.y, u.x) * 0.83 + 0.37, vec2(-dx.y, dx.x) * 0.83, vec2(-dy.y, dy.x) * 0.83).rgb, m);
}
vec2 deuxn(sampler2D t, vec2 u, vec2 dx, vec2 dy, float m) {
	vec2 a = textureGrad(t, u, dx, dy).xy * 2.0 - 1.0, b = textureGrad(t, vec2(-u.y, u.x) * 0.83 + 0.37, vec2(-dx.y, dx.x) * 0.83, vec2(-dy.y, dy.x) * 0.83).xy * 2.0 - 1.0;
	return mix(a, vec2(-b.y, b.x), m);       // le repère du second a tourné d'un quart de tour
}
float goutte(vec2 p, float t) { vec2 i = floor(p), f = fract(p) - 0.5; float h = h2(i), k = fract(t + h); f -= (vec2(fract(h * 17.0), fract(h * 39.0)) - 0.5) * 0.5; float d = length(f) - k * 0.42; return sin(d * 46.0) * smoothstep(0.07, 0.0, abs(d)) * (1.0 - k); }
void fragment() {
	int c = int(UV.x + 0.5);
	vec2 p = wp.xz;
	float an = UV.y * 1.5707963;                       // sens de la rue : dalles, bordures et reprises de bitume le suivent
	vec2 q = vec2(p.x * cos(an) + p.y * sin(an), -p.x * sin(an) + p.y * cos(an));
	float px = max(length(dFdx(p)), length(dFdy(p))), near = clamp(0.03 / px, 0.0, 1.0);
	vec3 a0 = texture(asphalt, p * 0.55).rgb;
	float al = dot(a0, vec3(0.34)), am = dot(textureLod(asphalt, p * 0.55, 12.0).rgb, vec3(0.34));
	vec3 a = vec3(am + (al - am) * 0.42) * vec3(1.72, 1.69, 1.66);       // grain fin d'enrobé roulé
	vec3 g = texture(grass, p * 0.16).rgb * herbe; g = mix(g, dot(g, vec3(0.3, 0.6, 0.1)) * vec3(1.02, 1.12, 0.50), 0.62);
	mat2 tour = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float big = vn(p * 0.045) * 0.45 + vn(tour * p * 0.16) * 0.35 + vn(tour * tour * p * 0.55) * 0.20;     // grandes taches, casse la répétition
	big = clamp((big - 0.5) * 1.9 + 0.5, 0.0, 1.0);
	float vg = abs(p.x) < 4390.0 && abs(p.y) < 4390.0 ? smoothstep(0.50, 0.58, texture(vert, p / 8800.0 + 0.5).r + (g.g - 0.12) * 0.25) : 0.8;      // jardins, pelouses pelées et cours : là où la photo les montre
	float soft = texture(asphalt, p * 0.047 + 0.3).g / max(am, 0.001);
	vec2 px0 = dFdx(p), py0 = dFdy(p), qx = dFdx(q), qy = dFdy(q);
	float mel = smoothstep(0.35, 0.65, texture(asphalt, p * 0.031 + 0.17).g * 42.0 - 0.15), occ = 1.0;
	vec2 tn = vec2(0.0); bool rue = false;             // relief lu : dans le repère du plan, ou dans celui de la rue
	vec3 bt = deux(bit_c, p * 0.2475, px0 * 0.2475, py0 * 0.2475, mel); float btl = dot(bt, vec3(0.34)) / 0.2277;
	vec3 ba = textureGrad(bit_a, p * 0.2475, px0 * 0.2475, py0 * 0.2475).rgb;
	// enrobé : granulats qui accrochent la lumière, liant sombre
	a = vec3(0.071, 0.070, 0.0675) * (0.30 + 0.70 * btl) * (0.72 + 0.28 * al / am);
	vec3 col = a * (0.88 + 0.30 * big) * (0.92 + 0.08 * soft);
	float r = clamp(ba.g * 1.05, 0.55, 0.95), sp = 0.42, k = 0.6;
	if (c == 0 || c == 6 || c == 10) tn = deuxn(bit_n, p * 0.2475, px0 * 0.2475, py0 * 0.2475, mel) * 1.1 + (texture(asphalt_n, p * 1.4).xy * 2.0 - 1.0) * 0.55 * near;
	if (c == 0 || c == 6) {
		occ = ba.r;
		// rues fatiguées : fissures ouvertes, par plages
		float vieux = smoothstep(0.56, 0.72, big * 0.6 + 0.5 * h2(floor(p / 41.0)));
		if (vieux > 0.01) { vec3 fc = textureGrad(fis_c, q / 3.0, qx / 3.0, qy / 3.0).rgb / 0.10; float cr2 = smoothstep(0.55, 0.20, dot(fc, vec3(0.34))); col *= mix(1.0, 0.25, cr2 * vieux); col = mix(col, col * (0.6 + 0.4 * dot(fc, vec3(0.34))), vieux); vec2 fn = textureGrad(fis_n, q / 3.0, qx / 3.0, qy / 3.0).xy * 2.0 - 1.0; tn += vec2(fn.x * cos(an) + fn.y * sin(an), fn.y * cos(an) - fn.x * sin(an)) * vieux; }
		// reprises de tranchées, joints de goudron, fissures
		vec2 cell = vec2(17.0, 5.2), id = floor(q / cell); float h = h2(id + 3.0);
		vec2 f = (fract(q / cell) - 0.5) * cell, s = vec2(1.2 + 6.0 * fract(h * 17.0), 0.35 + 0.8 * fract(h * 31.0));
		if (h > 0.80) { vec2 d = abs(f) - s; float e = max(d.x, d.y); col *= mix(1.0, h > 0.9 ? 0.80 : 1.14, smoothstep(0.02, -0.02, e)) * (1.0 - 0.45 * near * smoothstep(0.035, 0.015, abs(e))); }
		float cr = texture(asphalt, p * 0.021).g + 0.6 * texture(asphalt, p * 0.083).g, lev = am * 1.6;
		col *= 1.0 - 0.45 * near * smoothstep(0.0035, 0.0008, abs(cr - lev * 1.10)) * step(0.5, big + soft * 0.1);
		// regards de chaussée en fonte
		vec2 mc = vec2(31.0, 27.0), mi = floor(p / mc); float mh = h2(mi);
		vec2 mo = (fract(p / mc) - vec2(0.25 + 0.5 * mh, 0.25 + 0.5 * fract(mh * 13.0))) * mc; float md = length(mo);
		if (c == 0 && md < 0.42) { float pat = step(0.5, fract(mo.x * 9.0)) * step(0.5, fract(mo.y * 9.0)); col = mix(col * 0.75, vec3(0.055, 0.052, 0.05) * (1.0 + 0.9 * pat * near), smoothstep(0.34, 0.33, md)); r = mix(r, 0.72, smoothstep(0.34, 0.33, md)); }
		if (c == 6) col *= 1.10;
	}
	else if (c == 1) {
		// trottoirs : dalles de pierre dans le centre, enrobé clair ou rouge ailleurs, le même sur tout un quartier
		float d0 = length(p), zone = h2(floor(p / 230.0 + 0.2 * big)); rue = true;
		if (d0 < 800.0 || zone > 0.86) {       // dalles de pierre calcaire, encrassées aux joints
			vec2 u = q.yx / 1.825, ux = qx.yx / 1.825, uy = qy.yx / 1.825; vec3 t = textureGrad(dal_c, u, ux, uy).rgb / vec3(0.1377, 0.1251, 0.1087), ar = textureGrad(dal_a, u, ux, uy).rgb;
			col = vec3(0.235, 0.215, 0.185) * t * (0.84 + 0.22 * big) * (0.90 + 0.10 * soft) * (0.90 + 0.20 * h2(floor(q / vec2(0.91, 0.608)))); occ = ar.r; r = clamp(ar.g * 1.05, 0.45, 0.95);
			vec2 m = textureGrad(dal_n, u, ux, uy).xy * 2.0 - 1.0; tn = vec2(-m.y, -m.x) * 1.5;
		} else {
			bool rouge = zone > 0.74; vec2 u = q / 2.1; vec3 t = deux(enr_c, u, qx / 2.1, qy / 2.1, mel) / vec3(0.1029, 0.102, 0.0862);
			col = (rouge ? vec3(0.155, 0.078, 0.060) : vec3(0.115, 0.112, 0.106)) * t * (0.84 + 0.26 * big); r = 0.88; tn = deuxn(enr_n, u, qx / 2.1, qy / 2.1, mel) * 1.1;
			float j = smoothstep(0.012, 0.004, abs(fract(q.x / 5.0) - 0.5) * 5.0); col *= 1.0 - 0.4 * j * near;
		}
		// chewing-gums écrasés, taches et feuilles du caniveau
		vec2 gi = floor(p * 1.7); float gh = h2(gi); if (gh > 0.72) { vec2 go = fract(p * 1.7) - vec2(0.2 + 0.6 * fract(gh * 31.0), 0.2 + 0.6 * fract(gh * 57.0)); col *= 1.0 - 0.38 * near * smoothstep(0.045, 0.030, length(go) * (1.0 + 0.3 * sin(atan(go.y, go.x) * 3.0))); }
	}
	else if (c == 2) { tn = (texture(grass_n, p * 0.16).xy * 2.0 - 1.0) * 1.6; col = g * vec3(0.44, 0.64, 0.50) * (0.75 + 0.5 * big); col = mix(col * vec3(1.22, 1.04, 0.95), col, 0.35 + 0.65 * vg); r = 1.0; k = 0.3; sp = 0.15; }
	else if (c == 3) {
		rue = true;
		if (length(p) < 420.0) {       // petits pavés de granit : creux réels entre les têtes
			vec2 u = q * 0.5, ux = qx * 0.5, uy = qy * 0.5;
			if (px < 0.02) { vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz; vec2 vq = vec2(v.x * cos(an) + v.z * sin(an), -v.x * sin(an) + v.z * cos(an)) / max(v.y, 0.18) * 0.5; float ht = 0.0; for (int i = 0; i < 8; i++) { float dz = (1.0 - textureGrad(pav_h, u - vq * ht, ux, uy).r) * 0.030; ht = mix(ht, dz, 0.6); } u -= vq * ht * smoothstep(0.02, 0.008, px); }
			vec3 t = textureGrad(pav_c, u, ux, uy).rgb / vec3(0.1507, 0.1186, 0.0699), ar = textureGrad(pav_a, u, ux, uy).rgb; t = mix(vec3(dot(t, vec3(0.3333))), t, 0.45);
			col = vec3(0.185, 0.172, 0.155) * t * (0.84 + 0.24 * big); occ = ar.r; r = clamp(ar.g * 0.92, 0.35, 0.95); tn = (textureGrad(pav_n, u, ux, uy).xy * 2.0 - 1.0) * 1.3;
		} else {
			vec2 u = q / 1.8; vec3 t = textureGrad(car_c, u, qx / 1.8, qy / 1.8).rgb / vec3(0.2404, 0.1994, 0.1595); t = mix(vec3(dot(t, vec3(0.3333))), t, 0.6);
			col = vec3(0.225, 0.205, 0.180) * t * (0.84 + 0.24 * big) * (0.9 + 0.1 * soft); r = 0.74; tn = (textureGrad(car_n, u, qx / 1.8, qy / 1.8).xy * 2.0 - 1.0) * 1.2;
		}
	}
	else if (c == 4) { col = a * vec3(2.3, 2.0, 1.55) * (0.8 + 0.4 * big); r = 1.0; }
	else if (c == 5) { col = texture(asphalt, p * 0.9).rgb * vec3(3.3, 3.1, 2.85); r = 1.0; k = 2.0; }
	else if (c == 7) {       // canal et rivière : rides croisées, eau plus claire au ras du regard
		vec2 w1 = texture(asphalt_n, p * 0.11 + TIME * vec2(0.012, 0.008)).xy + texture(asphalt_n, vec2(p.y, -p.x) * 0.27 - TIME * vec2(0.017, 0.011)).xy - 1.0;
		vec2 w2 = vec2(sin(p.x * 1.9 + p.y * 0.7 + TIME * 1.3) + 0.6 * sin(p.y * 3.1 - TIME * 1.7), cos(p.y * 1.6 - p.x * 0.9 + TIME * 1.1) + 0.6 * sin(p.x * 3.7 + TIME * 1.9)) * 0.012;
		tn = (w1 * 0.11 + w2) * mix(0.45, 1.0, near); col = vec3(0.022, 0.034, 0.024) * (0.8 + 0.4 * big); r = 0.05; sp = 0.5; }
	else if (c == 8) { float m = vg, te = 1.0 - smoothstep(0.16, 0.34, texture(vert, p / 8800.0 + 0.5).r); vec3 so = vec3(dot(a, vec3(0.333))) * vec3(2.05, 1.84, 1.50) * (0.80 + 0.3 * big + 0.07 * sin(p.x * 2.1 + p.y * 1.3)); col = mix(mix(vec3(dot(a, vec3(0.333))) * vec3(1.85, 1.80, 1.70), so, te), g * vec3(0.55, 0.70, 0.58), m); r = 1.0; k = 0.5; sp = 0.2; }
	else if (c == 9) { col = mix(g * vec3(0.85, 0.85, 0.80), g * vec3(0.7, 0.88, 0.62), smoothstep(0.3, 0.7, big)); r = 1.0; k = 0.4; sp = 0.15; }
	else if (c == 10) { float us = smoothstep(0.62, 1.30, al / am + 0.45 * big * soft); col = mix(vec3(0.66, 0.66, 0.63) * (0.80 + 0.20 * btl), col, 0.55 * us * near + 0.08); r = 0.65; k = 0.3; }     // peinture usée
	else if (c == 11) { col = vec3(0.30, 0.285, 0.27); METALLIC = 0.7; r = 0.42; k = 0.0; }
	else if (c == 12) { float j = smoothstep(0.012, 0.005, abs(fract(q.x) - 0.5)) * near; rue = true; tn = (textureGrad(bit_n, q * 0.5, qx * 0.5, qy * 0.5).xy * 2.0 - 1.0) * 0.5; col = vec3(0.24, 0.235, 0.225) * (0.62 + 0.38 * btl) * (1.0 - 0.5 * j) * (0.92 + 0.14 * h2(vec2(floor(q.x + 0.5), 1.0))); r = 0.7; }     // granit
	else if (c == 13) { col = g * vec3(0.48, 0.80, 0.58); r = 0.95; }
	vec3 f = normalize(cross(dFdx(wp), dFdy(wp)));
	if (UV.y > 3.5) f = vec3(0.0, 1.0, 0.0);       // liseré qui bouche la couture entre deux mailles : même aspect que le sol
	vec3 n = vec3(0.0, 1.0, 0.0);
	float mur = (c == 0 || c == 1 || c == 3 || c == 6 || c == 8 || c == 10) ? smoothstep(0.80, 0.70, abs(f.y)) : 0.0;
	if (mur > 0.0) {       // remblai raide d'un pont : mur de soutènement en pierre
		vec2 h = normalize(vec2(f.z, -f.x) + 1e-5), u = vec2(dot(p, h), -wp.y) / 1.825; vec3 t = texture(dal_c, u).rgb / vec3(0.1377, 0.1251, 0.1087);
		col = mix(col, vec3(0.205, 0.190, 0.165) * t * (0.80 + 0.3 * big), mur); r = mix(r, 0.9, mur);
	}
	if (abs(f.y) < 0.6) { n = f; vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz; if (dot(n, v) < 0.0) n = -n; }
	else {
		vec2 t = tn == vec2(0.0) ? (texture(asphalt_n, p * 0.55).xy * 2.0 - 1.0) * 0.7 * k : tn;
		t = vec2(t.x, -t.y); if (rue) t = vec2(t.x * cos(an) - t.y * sin(an), t.x * sin(an) + t.y * cos(an));
		t *= 1.0 - wet * 0.5;
		n = normalize(mix(vec3(0.0, 1.0, 0.0), f.y < 0.0 ? -f : f, c == 7 ? 0.0 : smoothstep(0.998, 0.97, abs(f.y))) + vec3(t.x, 0.0, t.y));      // talus et rampes prennent leur vraie pente
	}
	// flaques : creux du sol, rares, au bord fondu ; le reste est simplement mouillé
	float creux = vn(tour * p * 0.23 + 7.0) * 0.62 + vn(p * 0.71 + 3.0) * 0.28 + vn(tour * p * 2.3) * 0.10;
	float puddle = wet * 0.9 * smoothstep(0.60, 0.76, creux + 0.06 * (1.0 - occ) + (c == 1 || c == 2 ? -0.05 : 0.0)) * smoothstep(0.985, 0.999, abs(f.y));
	if (puddle > 0.01 && c != 7) { float o = (goutte(p * 5.0, TIME * 1.3) + goutte(p * 7.3 + 3.1, TIME * 1.7)) * near; n = normalize(mix(n, vec3(dFdx(o) * 0.0 + o * 0.05, 1.0, o * 0.05), puddle * 0.92)); }
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col * mix(1.0, mix(0.50, 0.38, puddle), wet * (1.0 - sp * 0.2));
	ROUGHNESS = mix(r, r * mix(0.55, 0.16, puddle), wet);
	AO = occ; AO_LIGHT_AFFECT = 0.25;
	SPECULAR = sp;
}
