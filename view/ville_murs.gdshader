shader_type spatial;
render_mode cull_disabled;
// Façades et toits. UV : travée et étage ; UV2 : style + hasard, nombre d'étages + 0,5 si commerce.
// Styles : 0 enduit, 1 pierre de taille, 2 brique, 3 immeuble moderne, 4 bardage, 5 édifice gothique, 6 garage, 7 clôture, 8 mur, 9 haie ; 10 tuiles, 11 ardoises, 12 terrasse, 13 tôle ; 14 pierre nue, 15 rose, 16 galerie des rois, 17 tympan et portes.
// 19 Art déco, 20 contemporain, 21 pavillon, 22 grand ensemble ; 23 store, 24 lucarne, 26 souche de cheminée.
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#ifdef HD
// édition PC : matériaux numérisés en relief (voir tools/import_pc.py) ; cite.gd ajoute #define HD
uniform sampler2D tui_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tui_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ard_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ard_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tai_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tai_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bri_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bri_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cre_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cre_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D end_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D end_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bet_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bet_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hai_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soleil = vec3(0.0, 1.0, 0.0);
uniform float nef = 0.0;
#define BRIQUE(q) (dot(texture(bri_c, vec2((q).x, -(q).y)).rgb, vec3(0.34)) * 2.35)
#else
#define BRIQUE(q) texture(brick, (q) * 0.5).g
#endif
uniform float night = 0.0;
uniform float wet = 0.0;
uniform float clip = 0.0;      // silhouettes lointaines : effacées en deçà de cette distance
varying vec3 wp;
varying flat vec2 id;
varying flat float lisse;
varying vec3 nw;
void vertex() {
	if (clip > 0.0 && distance(CUSTOM0.xy, CAMERA_POSITION_WORLD.xz) < clip) VERTEX = vec3(0.0, -500.0, 0.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef HD
	// la cathédrale modelée (cathedrale.gd) remplace son volume simplifié
	if (nef > 0.5) { vec2 q = wp.xz - vec2(-4.75, 4.05), e = vec2(dot(q, vec2(0.858, -0.514)), dot(q, vec2(0.514, 0.858))); if (e.x > -94.0 && e.x < 66.0 && abs(e.y) < 32.5) VERTEX = vec3(0.0, -500.0, 0.0); }
#endif
	id = UV2;
	vec3 n = CUSTOM1.xyz;          // normale de la facette, tournée vers l'œil : les ombres rasantes restent propres
	lisse = step(0.5, dot(n, n));
	n = lisse > 0.5 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	NORMAL = dot(n, CAMERA_POSITION_WORLD - wp) < 0.0 ? -n : n;
	nw = NORMAL;
}
float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
vec3 devanture(float q) {
	const vec3 T[10] = vec3[10](vec3(0.035, 0.037, 0.04), vec3(0.055, 0.12, 0.085), vec3(0.25, 0.035, 0.04), vec3(0.045, 0.075, 0.16), vec3(0.62, 0.59, 0.52), vec3(0.20, 0.12, 0.07), vec3(0.24, 0.25, 0.26), vec3(0.08, 0.20, 0.22), vec3(0.50, 0.44, 0.33), vec3(0.15, 0.05, 0.10));
	return T[int(q * 9.99)];
}
float box(vec2 p, vec2 a, vec2 b, vec2 w) { vec2 q = smoothstep(a - w, a + w, p) * (1.0 - smoothstep(b - w, b + w, p)); return q.x * q.y; }
void fragment() {
	float s = floor(id.x + 0.001), r = fract(id.x + 0.001) / 0.9;
	float nf = floor(id.y + 0.001), shop = step(0.25, fract(id.y + 0.001));
	vec3 f = lisse > 0.5 ? normalize(nw) : normalize(cross(dFdx(wp), dFdy(wp)));
	vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	if (dot(f, v) < 0.0) f = -f;
	vec2 m = vec2(UV.x * (s < 0.5 ? 2.7 : s < 1.5 ? 2.3 : s < 2.5 ? 2.7 : s < 3.5 ? 2.9 : s < 4.5 ? 6.0 : s < 5.5 ? 5.0 : s < 6.5 ? 2.7 : s < 18.5 ? 1.0 : s < 19.5 ? 2.9 : s < 20.5 ? 3.2 : s < 21.5 ? 3.4 : s < 22.5 ? 3.0 : 1.0), wp.y);          // mètres le long du mur
	// repère du mur : tangente dans le sens de UV.x, échelles réelles de la travée et de l'étage, regard dans ce repère
	vec3 tx = normalize(vec3(-f.z, 0.0001, f.x)); tx *= dot(tx, dFdx(wp)) * dFdx(UV.x) + dot(tx, dFdy(wp)) * dFdy(UV.x) < 0.0 ? -1.0 : 1.0;
	vec2 sc = clamp(vec2((abs(dot(tx, dFdx(wp))) + abs(dot(tx, dFdy(wp)))) / max(abs(dFdx(UV.x)) + abs(dFdy(UV.x)), 1e-5), (abs(dFdx(wp.y)) + abs(dFdy(wp.y))) / max(abs(dFdx(UV.y)) + abs(dFdy(UV.y)), 1e-5)), vec2(1.2, 2.2), vec2(9.0, 7.0));
	vec3 vd = vec3(dot(v, tx), v.y, max(dot(v, f), 0.06));
	vec2 tn = vec2(0.0); vec3 by = cross(f, tx); by *= by.y < 0.0 ? -1.0 : 1.0; float s0 = s, lisses = 0.0, ao = 1.0;       // relief lu, direction de la pente, part de vitrage
	float era = 0.0;      // façades du XXe siècle : même dessin de baie que les styles 0 et 3, autre peau
	if (s > 18.5 && s < 22.5) { era = s - 18.0; s = era < 1.5 || (era > 2.5 && era < 3.5) ? 0.0 : 3.0; }
	vec3 col; float rough = 0.9, metal = 0.0, spec = 0.4; vec3 em = vec3(0.0);
	if (s > 9.5 && s < 13.5) {
#ifdef HD
		float sg = dot(by, dFdx(wp)) * dFdx(UV.y) + dot(by, dFdy(wp)) * dFdy(UV.y) < 0.0 ? -1.0 : 1.0; vec2 ru = vec2(UV.x, -UV.y * sg);
		float taches = texture(plaster, wp.xz * 0.021 + r).g, mou = smoothstep(0.52, 0.72, taches) * (f.z < 0.0 ? 1.0 : 0.25);       // mousse, surtout côté nord
		if (s < 10.5) { vec3 t = texture(tui_c, ru * 0.25).rgb; col = mix(vec3(dot(t, vec3(0.33))), t, 0.85) * mix(vec3(0.85, 0.72, 0.66), vec3(1.35, 1.12, 1.0), r) * (0.72 + 0.5 * taches); col = mix(col, vec3(0.10, 0.105, 0.055), 0.45 * mou); tn = (texture(tui_n, ru * 0.25).xy * 2.0 - 1.0) * 1.2; rough = 0.88; }
		else if (s < 11.5) { vec3 t = texture(ard_c, ru * 0.125).rgb; col = t * vec3(0.95, 1.0, 1.12) * mix(0.95, 1.55, r) * (0.75 + 0.45 * taches); col = mix(col, vec3(0.12, 0.13, 0.085), 0.30 * mou); tn = (texture(ard_n, ru * 0.125).xy * 2.0 - 1.0) * 1.2; rough = 0.50; spec = 0.5; }
		else if (s < 12.5) { vec2 q = wp.xz; vec3 t = texture(bet_c, q * 0.37).rgb; t = mix(t, vec3(dot(t, vec3(0.333))) * vec3(0.92, 0.95, 0.99), 0.85); col = t * mix(0.50, 0.85, r) * (0.55 + 0.75 * texture(plaster, q * 0.03).g); vec2 le = abs(fract(q * vec2(1.0, 0.12)) - 0.5); if (r < 0.5) col *= 1.0 - 0.22 * smoothstep(0.47, 0.49, le.x) * clamp(1.5 - fwidth(q.x) * 6.0, 0.0, 1.0); if (f.y < 0.97) col = texture(ard_c, vec2(q.x + q.y, wp.y * 1.4) * 0.125).rgb * 1.2; tn = (texture(bet_n, q * 0.37).xy * 2.0 - 1.0) * vec2(1.0, -1.0); tx = vec3(1.0, 0.0, 0.0); by = vec3(0.0, 0.0, 1.0); }
		else
#endif
		if (s < 10.5) { vec3 t = texture(tiles, UV * 0.30).rgb; float l = dot(t, vec3(0.4, 0.5, 0.1)); col = mix(vec3(l), t, 0.45) * mix(vec3(0.62, 0.50, 0.44), vec3(0.95, 0.72, 0.58), r); }
		else if (s < 11.5) { float l = texture(slate, UV * 0.42).g; col = vec3(0.30, 0.31, 0.33) * (0.45 + l * 1.1) * (0.8 + 0.35 * r); rough = 0.55; spec = 0.5; }
		else if (s < 12.5) { col = texture(plaster, wp.xz * 0.12).rgb * mix(0.38, 0.70, r); }
#ifdef HD
		// zinc patiné à joints debout
		else if (s < 13.5) { float q = abs(fract(UV.x * 1.6) - 0.5), jt = smoothstep(0.455, 0.48, q) * clamp(1.2 - 3.0 * fwidth(UV.x), 0.0, 1.0); col = mix(vec3(0.215, 0.225, 0.235), vec3(0.30, 0.31, 0.315), r) * (0.72 + 0.5 * taches) * (1.0 - 0.45 * smoothstep(0.43, 0.46, q) * (1.0 - jt) + 0.25 * jt); rough = 0.50; metal = 0.25; }
#endif
		else { float q = abs(fract(UV.x * 1.4) - 0.5); col = vec3(0.50, 0.53, 0.56) * mix(0.7, 1.0, r) * (1.0 + (0.3 * smoothstep(0.38, 0.46, q) - 0.15) * clamp(1.2 - 3.0 * fwidth(UV.x), 0.0, 1.0)); rough = 0.5; metal = 0.3; }
	} else {
		float pl = texture(plaster, m * 0.22).g * 1.9;
		vec2 g = vec2(fract(UV.x), fract(UV.y));
		float fl = floor(UV.y), bay = floor(UV.x);
		vec2 w = clamp(fwidth(UV) * 0.7, vec2(0.002), vec2(0.25));
		float seen = 1.0 - smoothstep(0.30, 0.75, max(fwidth(UV.x), fwidth(UV.y)));
		float hw = h1(vec3(bay, fl, r * 97.0)), hb = h1(vec3(bay, 7.0, r * 53.0));
		float above = step(0.0, UV.y);
		if (s < 0.5) { col = mix(mix(vec3(0.80, 0.76, 0.68), vec3(0.70, 0.62, 0.50), fract(r * 7.0)), vec3(0.78, 0.77, 0.75), step(0.66, r)) * (0.62 + 0.42 * pl); }
		else if (s < 1.5) {
			vec2 b = vec2(m.x / 0.9 + 0.5 * mod(floor(m.y / 0.42), 2.0), m.y / 0.42);
			vec2 e = abs(fract(b) - 0.5); float dt = clamp(0.03 / max(fwidth(m.y), 0.001), 0.0, 1.0);
			float j = max(smoothstep(0.485, 0.497, e.x), smoothstep(0.465, 0.49, e.y)) * dt;
#ifdef HD
			j = 0.0;
#endif
			col = mix(vec3(0.77, 0.70, 0.57), vec3(0.70, 0.66, 0.58), r) * (0.66 + 0.36 * pl) * (1.0 - 0.28 * j) * (0.94 + 0.10 * h1(vec3(floor(b), r)));
			if (nf > 1.5) col *= 1.0 + 0.16 * seen * (smoothstep(0.045, 0.03, g.y) - 0.7 * smoothstep(0.93, 0.98, g.y));
		}
		else if (s < 2.5) { float l = BRIQUE(m); col = mix(vec3(0.62, 0.30, 0.20), vec3(0.66, 0.45, 0.32), fract(r * 5.0)) * (0.78 + 0.95 * l); if (g.y < 0.04 && fl > 0.5) col = mix(col, vec3(0.72, 0.68, 0.60), 0.8 * seen); }
		else if (s < 3.5) { col = mix(vec3(0.74, 0.73, 0.70), vec3(0.62, 0.58, 0.52), fract(r * 3.0)) * (0.66 + 0.36 * pl); float bd = smoothstep(0.90, 0.92, g.y); col = mix(col, vec3(0.85) * (0.7 + 0.3 * pl), bd * 0.7 * seen); if (fract(r * 11.0) > 0.5 && mod(bay, 3.0) < 0.5) col *= mix(vec3(1.0), 0.8 + 0.5 * vec3(fract(r * 17.0), 0.45, fract(r * 23.0)), 0.55); }
		else if (s < 4.5) { float q = abs(fract(m.x * 2.6) - 0.5); float dt = clamp(0.2 / max(fwidth(m.x), 0.001), 0.0, 1.0); col = mix(vec3(0.66, 0.68, 0.70), mix(vec3(0.30, 0.38, 0.48), vec3(0.62, 0.56, 0.46), fract(r * 9.0)), step(0.4, r)) * (0.93 + 0.12 * dt * smoothstep(0.2, 0.3, q)); rough = 0.55; if (m.y < -900.0) col *= 1.0; }
		else if (s < 5.5 || s > 13.5 && s < 18.5) {
			vec2 b = vec2(m.x / 1.1 + 0.5 * mod(floor(m.y / 0.5), 2.0), m.y / 0.5); vec2 e = abs(fract(b) - 0.5); float dt = clamp(0.03 / max(fwidth(m.y), 0.001), 0.0, 1.0);
			col = vec3(0.72, 0.66, 0.54) * (0.60 + 0.38 * pl) * (1.0 - 0.22 * dt * max(smoothstep(0.48, 0.495, e.x), smoothstep(0.46, 0.49, e.y))) * (0.92 + 0.12 * h1(vec3(floor(b), 3.0)));
		}
		if (era > 0.5 && era < 1.5) {
			// Art déco de la Reconstruction : ciment pierre, trumeaux en brique, panneaux sculptés et frise
			vec3 st = mix(vec3(0.76, 0.71, 0.61), vec3(0.70, 0.67, 0.61), fract(r * 5.0)) * (0.66 + 0.38 * pl);
			vec3 bk = mix(vec3(0.58, 0.27, 0.18), vec3(0.66, 0.45, 0.30), fract(r * 9.0)) * (0.78 + 0.95 * BRIQUE(m));
			float pil = 1.0 - smoothstep(0.10, 0.10 + w.x, abs(g.x - 0.5) < 0.5 ? min(g.x, 1.0 - g.x) : 1.0);
			col = mix(st, bk, step(0.45, fract(r * 3.0)) * pil * step(0.5, fl));
			float pan = box(g, vec2(0.20, 0.03), vec2(0.80, 0.19), w) * step(0.5, fl);         // allège sculptée
			vec2 z = vec2((g.x - 0.5) * 2.9, (g.y - 0.11) * 3.0);
			float kn = fract(r * 7.0), orn;
			if (kn < 0.15) orn = step(0.5, fract(z.x * 3.0 + abs(z.y) * 3.0));
			else if (kn < 0.30) orn = smoothstep(0.16, 0.13, abs(length(vec2(fract(z.x * 2.2) - 0.5, z.y * 2.0)) - 0.22));
			else if (kn < 0.45) { vec2 gr = vec2(abs(z.x), z.y); float an = atan(gr.y + 0.02, gr.x), rr2 = length(gr); orn = smoothstep(0.02, 0.06, 0.26 * abs(cos(an * 2.5)) - rr2) + step(0.35, gr.x) * smoothstep(0.05, 0.03, abs(gr.y - 0.05 * sin(gr.x * 18.0))); }       // guirlande
			else if (kn < 0.60) orn = step(0.25, fract(z.x * 5.0));          // cannelures
			else orn = 0.45;                                                  // table nue
			col = mix(col, st * (0.80 + 0.26 * orn), pan * mix(0.4, 0.9, seen) * step(0.5, fl)); col *= 1.0 - 0.25 * seen * (pan - box(g, vec2(0.215, 0.04), vec2(0.785, 0.18), w)) * step(0.5, fl);
			if (fl > nf - 1.5 && g.y > 0.90) col = st * (0.80 + 0.30 * step(0.5, fract(m.x * 2.4))) ;
			if (fl < 0.5) col = st * (1.0 - 0.20 * smoothstep(0.03, 0.0, abs(fract(m.y * 2.2) - 0.5)) * seen);
		} else if (era > 1.5 && era < 2.5) {
			// années 2000 et après : enduit clair, panneaux bois ou métal, joints creux
			vec3 a1 = mix(vec3(0.84, 0.83, 0.80), vec3(0.62, 0.61, 0.59), step(0.7, fract(r * 3.0)));
			vec3 a2 = fract(r * 11.0) > 0.66 ? vec3(0.42, 0.27, 0.16) : fract(r * 11.0) > 0.33 ? vec3(0.20, 0.21, 0.23) : vec3(0.58, 0.30, 0.20);
			col = mix(a1 * (0.70 + 0.30 * pl), a2 * (0.75 + 0.25 * step(0.10, fract(m.x * 5.0))), step(0.70, h1(vec3(floor(bay * 0.5), fl, r * 31.0))) * step(0.5, fl));
			col *= 1.0 - 0.35 * seen * smoothstep(0.985, 0.995, g.y);
		} else if (era > 2.5 && era < 3.5) {
			col = mix(mix(vec3(0.82, 0.75, 0.63), vec3(0.80, 0.68, 0.58), fract(r * 7.0)), vec3(0.84, 0.82, 0.78), step(0.6, r)) * (0.58 + 0.44 * pl);
			if (wp.y < 1e4 && UV.y < 0.16 && fract(r * 23.0) > 0.5) col *= vec3(0.72, 0.66, 0.62);
		} else if (era > 3.5) {
			// grand ensemble : panneaux de béton préfabriqués, allèges de couleur
			col = mix(vec3(0.70, 0.69, 0.66), vec3(0.78, 0.74, 0.66), fract(r * 3.0)) * (0.66 + 0.36 * pl);
			if (r < 0.34) col = vec3(0.84, 0.83, 0.80) * (0.70 + 0.32 * pl);       // façade repeinte en blanc, courante à Reims
			vec3 ac = r < 0.34 ? vec3(0.80, 0.79, 0.77) : r > 0.85 ? vec3(0.60, 0.34, 0.24) * (0.8 + 0.5 * BRIQUE(m)) : fract(r * 17.0) > 0.7 ? vec3(0.62, 0.34, 0.22) : fract(r * 17.0) > 0.4 ? vec3(0.36, 0.48, 0.55) : vec3(0.80, 0.78, 0.72);
			col = mix(col, ac * (0.70 + 0.30 * pl), box(g, vec2(0.05, 0.04), vec2(0.95, 0.33), w) * step(0.5, fl));
			col *= 1.0 - 0.30 * seen * max(smoothstep(0.985, 0.995, g.x), smoothstep(0.98, 0.99, g.y));
		}
		if (s > 22.5 && s < 23.5) {
			vec3 tc = 0.10 + 0.6 * vec3(fract(r * 13.7 + 0.5), fract(r * 31.1) * 0.55, fract(r * 47.3) * 0.5);
			col = mix(tc, vec3(0.80, 0.78, 0.72), step(0.55, r) * step(0.5, fract(UV.x * 1.7))) * (UV.y < 0.0 ? 0.9 : 1.0); rough = 0.95;
		} else if (s > 23.5 && s < 24.5) {
			float o = box(UV, vec2(0.13, 0.10), vec2(0.87, 0.90), w), i = box(UV, vec2(0.20, 0.15), vec2(0.80, 0.84), w);
			col = mix(vec3(0.40, 0.42, 0.45), vec3(0.80), o); col = mix(col, vec3(0.04, 0.05, 0.06), i * smoothstep(0.02, 0.05, abs(UV.x - 0.5)));
			rough = mix(0.6, 0.1, i); em = vec3(1.0, 0.72, 0.42) * 0.8 * night * i * step(0.6, h1(vec3(floor(wp.xz), 3.0)));
		} else if (s > 25.5 && s < 26.5) { col = mix(vec3(0.60, 0.31, 0.21), vec3(0.64, 0.50, 0.38), r) * (0.5 + 1.8 * texture(brick, vec2(wp.x + wp.z, wp.y) * 0.5).g); }
		if (s > 26.5) {
			if (s < 27.5) {       // verrière : petits fers, reflets, lumière intérieure le soir
				vec2 q = abs(fract(UV / vec2(0.9, 1.1)) - 0.5), ww = fwidth(UV) + 0.001; float fe = max(smoothstep(0.455 - ww.x, 0.475, q.x), smoothstep(0.46 - ww.y, 0.48, q.y));
				float n1 = h1(vec3(floor(UV / vec2(0.9, 1.1)), r)); col = mix(vec3(0.07, 0.09, 0.11) * (0.8 + 0.5 * n1), vec3(0.16, 0.17, 0.18), fe * clamp(1.3 - 2.5 * max(ww.x, ww.y), 0.25, 1.0)); rough = mix(0.10, 0.6, fe); em = vec3(1.0, 0.80, 0.52) * night * 0.9 * (0.6 + 0.4 * n1) * (1.0 - fe);
			} else if (s < 28.5) { col = mix(vec3(0.10, 0.14, 0.11), vec3(0.78, 0.55, 0.16), step(0.3, r)) * (0.75 + 0.5 * pl); rough = mix(0.55, 0.28, step(0.3, r)); }
			else if (s < 29.5) { float q = length(UV - 0.5); col = r < 0.3 ? vec3(0.08, 0.15, 0.16) : vec3(0.86, 0.85, 0.80); rough = r < 0.3 ? 0.05 : 0.5; em = r < 0.3 ? vec3(0.0) : vec3(0.8, 0.75, 0.6) * night * 0.6; }
			else if (s < 30.5) { col = vec3(0.025); rough = 0.5; }
			else col = vec3(0.60, 0.595, 0.57) * (0.66 + 0.36 * pl) * (f.y < -0.5 ? 0.80 : 1.0);
			if (s > 30.5 && r > 0.3) {       // béton de pont : banches, trous de banchage, coulures sous la rive, mousse au pied
				vec2 q = vec2(abs(f.y) > 0.5 ? wp.x : m.x, abs(f.y) > 0.5 ? wp.z : wp.y), ww = fwidth(q) + 0.001; vec2 b = abs(fract(q / vec2(2.5, 1.25)) - 0.5) * vec2(2.5, 1.25);
				float fin = clamp(1.4 - 9.0 * max(ww.x, ww.y), 0.0, 1.0), jo = max(smoothstep(1.25 - 0.014 - ww.x, 1.25 - 0.004, b.x), smoothstep(0.625 - 0.014 - ww.y, 0.625 - 0.004, b.y));
				float gros = texture(plaster, q * 0.055).g, coul = texture(plaster, vec2(q.x * 0.9, wp.y * 0.03)).g, ton = h1(vec3(floor(q / vec2(2.5, 1.25)), 7.0));
				col *= (0.90 + 0.14 * ton) * (0.72 + 0.50 * gros);
				col *= 1.0 - 0.34 * jo * fin;
				col *= 1.0 - 0.45 * fin * smoothstep(0.035, 0.022, length(b - vec2(0.72, 0.30)));
				if (abs(f.y) < 0.5) { col *= mix(1.0, 0.50, smoothstep(0.42, 0.72, coul) * smoothstep(0.1, 1.9, UV.y)); col = mix(col, vec3(0.17, 0.18, 0.12), 0.45 * smoothstep(0.45, 0.75, gros) * (1.0 - smoothstep(0.0, 0.7, UV.y))); }
				rough = 0.94;
			}
		}
		if (s > 5.5 && s < 6.5) { col = mix(vec3(0.74, 0.71, 0.64), vec3(0.60, 0.57, 0.52), r) * (0.6 + 0.42 * pl); }
		else if (s > 6.5 && s < 7.5) { col = mix(vec3(0.25, 0.33, 0.28), vec3(0.68, 0.68, 0.66), step(0.5, h1(vec3(floor(wp.xz / 25.0), 1.0)))); float q = abs(fract(UV.x * 5.0) - 0.5); col *= 0.55 + 0.6 * smoothstep(0.1, 0.2, q); rough = 0.6; }
		else if (s > 7.5 && s < 8.5) { col = vec3(0.68, 0.64, 0.56) * (0.55 + 0.45 * pl); if (UV.y > 1.8) col *= 1.15; }
		else if (s > 8.5 && s < 9.5) { vec3 t = texture(grass, m * 0.6).rgb; col = t * vec3(0.30, 0.46, 0.20) * (0.6 + 0.6 * smoothstep(0.0, 1.3, UV.y)); rough = 1.0; }
#ifdef HD
		{
			vec2 u = vec2(m.x + r * 37.0, -m.y); vec3 t = vec3(1.0);
			float briq = s0 == 2.0 ? 1.0 : era > 0.5 && era < 1.5 ? step(0.45, fract(r * 3.0)) * step(0.5, fl) * step(min(g.x, 1.0 - g.x), 0.10) : 0.0;
			if (briq > 0.5) { t = texture(bri_c, u).rgb / vec3(0.1518, 0.0965, 0.0800); t /= max(dot(t, vec3(0.333)), 0.05); tn = (texture(bri_n, u).xy * 2.0 - 1.0) * 1.1; t = mix(vec3(1.0), t, 0.5); }
			else if (s0 == 1.0 || s0 == 5.0 || s0 > 13.5 && s0 < 18.5 || s0 == 8.0) { t = texture(tai_c, u / 3.0).rgb / vec3(0.3771, 0.289, 0.1763); t = mix(vec3(dot(t, vec3(0.333))), t, 0.55); tn = (texture(tai_n, u / 3.0).xy * 2.0 - 1.0) * 1.5; }
			else if (s0 == 9.0) { tn = (texture(hai_n, u * 0.5).xy * 2.0 - 1.0) * 1.8; }
			else if (s0 == 3.0 || s0 == 20.0 || s0 == 22.0 || s0 == 31.0) { vec2 q = s0 == 31.0 && abs(f.y) > 0.5 ? wp.xz : u; t = texture(bet_c, q * 0.37).rgb; t /= max(dot(textureLod(bet_c, q, 12.0).rgb, vec3(0.333)), 0.02); tn = (texture(bet_n, q * 0.37).xy * 2.0 - 1.0) * 0.9; }
			else if (s0 < 0.5 || s0 == 6.0 || s0 == 19.0 || s0 == 21.0) {
				if (fract(r * 13.0) > 0.5) { t = texture(cre_c, u * 0.9).rgb / vec3(0.4244, 0.4192, 0.4007); tn = (texture(cre_n, u * 0.9).xy * 2.0 - 1.0) * 0.9; }
				else { t = texture(end_c, u * 0.5).rgb / vec3(0.4068, 0.3657, 0.3503); tn = (texture(end_n, u * 0.5).xy * 2.0 - 1.0) * 1.3; }
			}
			if (shop > 0.5 && fl < 0.5) { t = mix(vec3(1.0), t, 0.25); tn *= 0.12; }       // devanture : menuiserie peinte
			col *= mix(vec3(1.0), t, 0.85);
			// coulures de pluie et crasse : sous la corniche, au pied du mur, le long des descentes
			if (s0 < 5.5 || s0 > 13.5 && s0 < 22.5) {
				float st = texture(plaster, vec2(m.x * 0.55, m.y * 0.035) + r * 3.0).g, gr = texture(plaster, m * 0.045 + r).g;
				col *= 1.0 - 0.30 * smoothstep(0.50, 0.74, st) * (nf > 0.5 ? 0.35 + 0.65 * smoothstep(2.2, 0.0, nf - UV.y) : 0.6); col *= 0.86 + 0.26 * gr;
				if (nf > 0.5) ao = mix(0.55, 1.0, smoothstep(0.0, 0.35, nf - UV.y)) * mix(0.75, 1.0, smoothstep(0.0, 0.35, UV.y));
			}
		}
#endif
		// ouvertures
		float glass = 0.0, frame = 0.0; vec3 fc = vec3(0.82, 0.81, 0.78);
		if (s < 3.5 && above > 0.5 && UV.y < nf && UV.x > 0.1 - step(1.0, UV.x) ) {
			vec2 a = vec2(0.27, s == 1.0 ? 0.20 : 0.30), b = vec2(0.73, 0.82);
			if (s > 2.5) { a = vec2(0.14, 0.32); b = vec2(0.86, 0.84); }
			if (era > 0.5) {
				if (era < 1.5) { a = vec2(0.17, 0.23); b = vec2(0.83, 0.85); }
				else if (era < 2.5) { a = vec2(hw > 0.5 ? 0.10 : 0.34, 0.05); b = vec2(hw > 0.5 ? 0.62 : 0.90, 0.84); }
				else if (era < 3.5) { a = vec2(0.26, 0.32); b = vec2(0.74, 0.82); }
				else { a = vec2(0.06, 0.37); b = vec2(0.94, 0.86); if (mod(bay, 4.0) == 1.0) a.y = 0.34; }
			}
			bool shopf = shop > 0.5 && fl < 0.5;
			bool gar = era > 2.5 && era < 3.5 && fl < 0.5 && hb > 0.80;
			bool door = !shopf && !gar && fl < 0.5 && hb < (era > 2.5 ? 0.16 : 0.24);
			if (gar) { a = vec2(0.08, 0.0); b = vec2(0.92, 0.76); }
			if (shopf) { a = vec2(0.05, 0.10); b = vec2(0.95, 0.74); }
			else if (door) { a = vec2(0.30, 0.0); b = vec2(0.70, 0.76); }
			float o = box(g, a - vec2(0.045, 0.035), b + vec2(0.045, 0.035), w);
			float i = box(g, a, b, w);
			frame = o - i; glass = i;
			if (s == 1.0) col = mix(col, vec3(0.80, 0.74, 0.62), frame * 0.7);
			else if (s == 2.0) col = mix(col, vec3(0.76, 0.71, 0.62), frame);
			else col = mix(col, vec3(0.80), frame * 0.8);
			if (shopf) {
				vec3 dv = devanture(fract(r * 13.7));
				col = mix(col, dv * (1.0 - 0.3 * step(0.915, g.y)), max(box(g, vec2(-1.0, 0.76), vec2(2.0, 0.93), w), frame));
			}
			// la fenêtre est en retrait dans l'épaisseur du mur : on voit ses tableaux de biais, puis la vitre, puis la pièce
			float dep = shopf ? 0.22 : gar ? 0.14 : s == 3.0 && era < 0.5 ? 0.09 : 0.14;
			vec2 gs = g;
			g -= vd.xy / max(vd.z, 0.26) * dep / sc * seen;       // très de biais, le retrait est borné : il reste toujours du vitrage
			vec2 wi = w * 1.2;
			float pane = box(g, a, b, wi);
			vec3 tab = mix(col, vec3(0.74, 0.71, 0.65), 0.35) * (g.y > b.y ? 0.45 : g.y < a.y ? 1.05 : 0.66 + 0.22 * smoothstep(0.0, 0.25, min(abs(g.x - a.x), abs(g.x - b.x))));       // linteau à l'ombre, appui clair
			float sh = 0.50 + 0.50 * smoothstep(b.y, b.y - 0.11, g.y) * smoothstep(a.x, a.x + 0.05, g.x);
			vec3 gl;
			if (door) {
				vec2 dq = (g - a) / (b - a); float leaf = abs(fract(dq.x * 2.0) - 0.5), pn = box(vec2(leaf, fract(dq.y * 3.0)), vec2(-0.1, 0.12), vec2(0.34, 0.88), vec2(0.03));
				vec3 dc = r < 0.35 ? vec3(0.20, 0.115, 0.06) : r < 0.55 ? vec3(0.055, 0.10, 0.075) : r < 0.75 ? vec3(0.06, 0.085, 0.14) : r < 0.9 ? vec3(0.22, 0.035, 0.035) : vec3(0.62, 0.61, 0.58);
				gl = dc * sh * (0.85 + 0.35 * pn) * (1.0 - 0.6 * smoothstep(0.02, 0.008, abs(dq.x - 0.5)));
				if (dq.y > 0.84) { gl = vec3(0.07, 0.085, 0.10) * sh; rough = mix(rough, 0.1, pane); }
				gl = mix(gl, vec3(0.50, 0.38, 0.14), step(length((dq - vec2(0.56, 0.42)) * vec2(1.0, 2.2)), 0.022)); rough = mix(rough, 0.45, pane);
			}
			else if (gar) gl = mix(vec3(0.74, 0.73, 0.70), vec3(0.36, 0.28, 0.20), step(0.7, fract(r * 9.0))) * sh * (0.84 + 0.16 * smoothstep(0.03, 0.08, abs(fract(g.y * 7.0) - 0.5)));
			else if (era > 3.5 && mod(bay, 4.0) == 1.0) gl = vec3(0.24, 0.235, 0.22) * (0.5 + 0.9 * g.y) + 0.14 * step(0.55, g.x);     // loggia en creux
			else if (!shopf && s < 3.0 && hw > 0.88) gl = vec3(0.70, 0.70, 0.67) * sh * (0.86 + 0.14 * smoothstep(0.1, 0.3, abs(fract(g.y * 22.0) - 0.5)) * seen);   // volet roulant baissé
			else {
				// pièce derrière la vitre : rayon jusqu'au mur du fond, au plafond, au sol ou à la cloison
				vec2 rs = shopf ? vec2(1.0, 0.95) : vec2(1.0); float rd = shopf ? 5.0 : 3.6; vec2 lo = vec2(0.0), hi = vec2(1.0, shopf ? 0.90 : 1.0);
				vec3 dir = vec3(-vd.xy / sc, vd.z / rd); dir.xy = mix(vec2(-1.0), vec2(1.0), step(vec2(0.0), dir.xy)) * max(abs(dir.xy), vec2(1e-4)); vec3 t3 = vec3((mix(lo.x, hi.x, step(0.0, dir.x)) - g.x) / dir.x, (mix(lo.y, hi.y, step(0.0, dir.y)) - g.y) / dir.y, 1.0 / dir.z);
				float tt = min(t3.x, min(t3.y, t3.z)); vec3 hp = vec3(g, 0.0) + dir * tt; float fall = exp(-hp.z * (shopf ? 1.1 : 2.1));
				float lit = step(shopf ? 0.25 : 0.60, fract(hw * 7.3)) * night, on = shopf ? max(0.55 * (1.0 - night), lit) : 0.0;
				vec3 wall = mix(vec3(0.62, 0.58, 0.50), vec3(0.50, 0.56, 0.60), step(0.5, fract(hw * 13.0))); vec3 room;
				if (tt == t3.y) room = dir.y > 0.0 ? vec3(0.78) + (shopf ? vec3(1.6) * step(abs(fract(hp.z * 4.0) - 0.5), 0.10) * step(abs(fract(hp.x * 2.0) - 0.5), 0.25) : vec3(0.0)) : vec3(0.34, 0.27, 0.20);
				else if (tt == t3.z) { room = wall; float fu = h1(vec3(floor(hp.x * 3.0), fl + bay * 3.0, r)); if (hp.y < 0.25 + 0.40 * fu) room = vec3(0.34, 0.25, 0.18) * (0.5 + fu); if (!shopf && fu > 0.62 && hp.y > 0.5 && hp.y < 0.72) room = vec3(0.30, 0.34, 0.30) * (0.6 + fu); }
				else room = wall * 0.82;
				if (shopf && hp.z > 0.15 && tt != t3.y) {       // rayonnages et marchandises
					vec2 sq = vec2((tt == t3.z ? hp.x * sc.x : hp.z * rd) * 2.6, hp.y * 7.0); float it = h1(vec3(floor(sq * vec2(2.0, 1.0)), r * 41.0 + bay));
#ifdef HD
					// tablettes garnies : boîtes, livres et flacons, chacun sa largeur, sa hauteur et son volume
					vec2 ob = vec2(fract(sq.x * 2.0) - 0.5, fract(sq.y)), aa = clamp(fwidth(sq) * vec2(2.0, 1.0), vec2(0.004), vec2(0.35)); float k2 = fract(it * 5.0), fl2 = step(0.60, fract(it * 13.0)), ht = 0.50 + 0.38 * k2, la = mix(0.43 - 0.16 * fract(it * 29.0), 0.20, fl2);
					la *= mix(1.0, mix(1.0, 0.38, smoothstep(ht * 0.62, ht * 0.74, ob.y)), fl2); float pr = smoothstep(la + aa.x, la - aa.x, abs(ob.x)) * smoothstep(0.10 - aa.y, 0.10 + aa.y, ob.y) * smoothstep(ht + aa.y, ht - aa.y, ob.y), vo3 = 0.62 + 0.45 * sqrt(max(1.0 - pow(ob.x / max(la, 0.05), 2.0), 0.0));
					vec3 tk = mix(vec3(0.10 + 0.62 * it), 0.10 + 0.62 * vec3(it, fract(it * 7.3), fract(it * 17.9)), 0.42 * seen); tk = mix(tk, vec3(0.80, 0.78, 0.72), smoothstep(aa.y, -aa.y, abs(ob.y - ht * 0.45) - 0.07) * step(0.35, fract(it * 41.0)) * 0.8);
					vec3 fd = mix(vec3(0.60, 0.56, 0.50), vec3(0.34, 0.25, 0.17), smoothstep(0.10 + aa.y, 0.10 - aa.y, ob.y)) * mix(0.55, 1.0, smoothstep(1.0, 0.55, ob.y));
					if (hp.y < 0.72) room = mix(fd, tk * mix(1.0, vo3, mix(0.25, 1.0, fl2)), pr * step(0.10, fract(it * 3.7))) * 0.9;
#else
					if (hp.y < 0.72) room = mix(vec3(0.62, 0.58, 0.52), mix(vec3(0.12 + 0.6 * it), 0.15 + 0.6 * vec3(it, fract(it * 7.3), fract(it * 17.9)), 0.22 * seen), step(0.16, fract(sq.y)) * step(fract(sq.y), 0.45 + 0.5 * fract(it * 5.0)) * step(0.12, fract(sq.x * 2.0))) * 0.9;
#endif
				}
#ifdef HD
				if (shopf) room *= 0.52;       // en plein jour, l'intérieur d'une boutique reste bien plus sombre que la rue
#endif
				gl = room * (shopf ? 0.10 + 0.42 * on : 0.085 + 0.24 * fall * (0.6 + 0.4 * hw)) * sh;
				vec3 lc = mix(vec3(1.0, 0.70, 0.40), vec3(0.88, 0.93, 1.0), step(shopf ? 0.45 : 0.85, hb));
				vec3 glow = room * lc * lit * (shopf ? 1.5 : 0.75);
				// voilages et doubles rideaux
				if (!shopf) {
					float cu = fract(hw * 5.7), xr = (g.x - a.x) / (b.x - a.x), fold = 0.80 + 0.20 * sin(xr * 75.0 + 3.0 * sin(xr * 17.0)) * seen;
					float ve = cu > 0.42 ? 1.0 : 0.0, sd = cu > 0.22 && cu < 0.75 ? step(min(xr, 1.0 - xr), 0.15 + 0.10 * fract(hw * 23.0)) : 0.0;
					vec3 vo = vec3(0.60, 0.59, 0.56) * fold * sh; gl = mix(gl, vo * 0.62, ve * 0.62 * (cu > 0.80 ? step(g.y, mix(a.y, b.y, 0.5)) : 1.0)); glow = mix(glow, lc * lit * 0.55 * fold, ve * 0.6);
					vec3 dr = (fract(hw * 31.0) > 0.5 ? vec3(0.42, 0.20, 0.16) : vec3(0.44, 0.40, 0.32)) * fold; gl = mix(gl, dr * 0.5 * sh, sd); glow = mix(glow, dr * lc * lit * 0.6, sd);
				}
				float c = 1.0 - smoothstep(0.016, 0.016 + wi.x, abs(g.x - 0.5)); c = max(c, 1.0 - smoothstep(0.012, 0.012 + wi.y, abs(g.y - mix(a.y, b.y, 0.72))));
				if (era > 0.5 && era < 1.5) { c = 1.0 - smoothstep(0.014, 0.014 + wi.x, min(abs(g.x - 0.37), abs(g.x - 0.63))); c = max(c, 1.0 - smoothstep(0.011, 0.011 + wi.y, abs(g.y - 0.70))); if (g.y > 0.70) c = max(c, (1.0 - smoothstep(0.006, 0.006 + wi.x, abs(fract(g.x * 9.0) - 0.5) / 9.0)) * seen); }
				if (shopf) { c = max(1.0 - smoothstep(0.008, 0.008 + wi.x, abs(g.x - 0.5)), 1.0 - smoothstep(0.012, 0.012 + wi.y, abs(g.y - 0.145))); c = max(c, step(g.y, 0.145)); }
				c = max(c, 1.0 - box(g, a + vec2(0.018, 0.013), b - vec2(0.018, 0.013), wi));          // dormant
				if (era > 1.5 && era < 2.5 || s == 3.0 && fract(r * 29.0) > 0.6) fc = vec3(0.10);
				if (shopf) fc = fract(r * 37.0) > 0.5 ? vec3(0.09) : vec3(0.42, 0.40, 0.36);
				gl = mix(gl, fc * 0.88 * sh, c * 0.95);
				// reflet de la façade d'en face, plus clair vers le haut où se voit le ciel
				float fre = 0.04 + 0.96 * pow(1.0 - clamp(vd.z, 0.0, 1.0), 5.0);
				gl += vec3(0.34, 0.37, 0.40) * (0.10 + fre * 0.7) * (1.0 - night) * (1.0 - c) * smoothstep(-0.2, 0.9, g.y) * 0.55;
				em = glow * sh * (1.0 - c) * i * pane * mix(0.35, 1.0, seen);
				lisses = i * pane * (1.0 - c); rough = mix(rough, 0.06 + 0.10 * (1.0 - seen), i * pane * (1.0 - c)); spec = mix(spec, 0.6, i * pane * (1.0 - c));
			}
			col = mix(col, mix(tab, gl, pane), i);
			g = gs;
			tn *= 1.0 - i;
#ifdef HD
			// chaque vantail a son aplomb et le verre ondule : les reflets se brisent d'une fenêtre à l'autre
			tn += lisses * (vec2(h1(vec3(bay, fl, step(0.5, g.x) + r * 9.0)), h1(vec3(fl, bay, step(0.5, g.x) + r * 5.0))) - 0.5) * 0.045;
			tn += lisses * 0.006 * vec2(sin(m.y * 5.0 + m.x * 3.0), sin(m.x * 7.0 + hw * 9.0));
#endif
			if (!shopf && !door && !gar && !(era > 3.5)) {       // appui de fenêtre saillant et son ombre, coulure dessous
				float ap = box(g, vec2(a.x - 0.05, a.y - 0.035), vec2(b.x + 0.05, a.y - 0.004), w), om = box(g, vec2(a.x - 0.04, a.y - 0.065), vec2(b.x + 0.05, a.y - 0.035), w);
				col = mix(col, vec3(0.74, 0.72, 0.67), ap * 0.8 * seen) * (1.0 - 0.40 * om * seen) * (1.0 - 0.10 * seen * step(a.x, g.x) * step(g.x, b.x) * smoothstep(0.0, a.y, g.y) * step(g.y, a.y - 0.06));
			}
			if (s < 0.5 && !shopf && !door && !gar && (era < 0.5 || era > 2.5) && fract(r * 41.0) > 0.4) {
				float q = max(box(g, vec2(a.x - 0.23, a.y), vec2(a.x - 0.045, b.y), w), box(g, vec2(b.x + 0.045, a.y), vec2(b.x + 0.23, b.y), w));
				vec3 vc = mix(vec3(0.80), vec3(fract(r * 61.0) * 0.4, 0.34, fract(r * 47.0) * 0.5), step(0.4, fract(r * 87.0)));
				col = mix(col, vc * (0.8 + 0.2 * step(0.35, fract(g.y * 26.0))), q);
			}
		} else if (s > 3.5 && s < 4.5 && above > 0.5 && UV.x > 0.1 - step(1.0, UV.x)) {
			if (hb < 0.18) { float d = box(g, vec2(0.12, 0.0), vec2(0.88, 0.62), w); col = mix(col, vec3(0.55, 0.57, 0.60) * (0.8 + 0.2 * step(0.5, fract(g.y * 14.0))), d); }
			else if (hb > 0.55) { float d = box(g, vec2(0.0, 0.66), vec2(1.0, 0.84), w); col = mix(col, vec3(0.05, 0.065, 0.08), d); rough = mix(rough, 0.1, d); }
		} else if (s > 4.5 && s < 5.5 && UV.y > 0.0 && UV.x > 0.1 - step(1.0, UV.x)) {
			// baie en lancette : arc brisé, meneau et remplage
			float x = abs(g.x - 0.5), top = 0.86 - x * x * 1.9 - x * 0.12;
			float i = smoothstep(0.27, 0.27 - w.x * 1.5, x) * smoothstep(0.24 - w.y, 0.24 + w.y, g.y) * smoothstep(top + w.y, top - w.y, g.y);
			float o = smoothstep(0.34, 0.34 - w.x * 1.5, x) * smoothstep(0.21, 0.22, g.y) * smoothstep(top + 0.05, top + 0.04, g.y);
			col *= 1.0 - 0.35 * (o - i);
			float mn = max(1.0 - smoothstep(0.015, 0.03, x), (1.0 - smoothstep(0.012, 0.022, abs(x - 0.14))) * step(g.y, 0.66)); mn = max(mn, 1.0 - smoothstep(0.004, 0.010, abs(g.y - 0.66)));
			vec3 gl = mix(vec3(0.035, 0.05, 0.09), vec3(0.10, 0.04, 0.05), h1(vec3(floor(m * 3.0), 1.0)));
			em = pow(gl, vec3(1.35)) * night * 1.5 * i * (1.0 - mn); col = mix(col, mix(gl, col * 0.8, mn), i); rough = mix(rough, 0.25, i * (1.0 - mn));
		} else if (s > 14.5 && s < 15.5) {
			// grande rose : douze pétales, couronne d'oculus, moyeu
			float q = length(UV), an = atan(UV.y, UV.x) / 6.2831853;
			float p12 = abs(fract(an * 12.0) - 0.5) / 12.0 * 6.2831853 * q, p24 = abs(fract(an * 24.0 + 0.5) - 0.5) / 24.0 * 6.2831853 * q;
			float e = fwidth(q) + 0.004;
			float pet = smoothstep(0.022 - e, 0.022 + e, 0.2618 * q - p12) * smoothstep(0.20, 0.20 + e, q) * smoothstep(0.66 + e, 0.66, q + p12 * 0.35);
			float oc = smoothstep(0.085 + e, 0.085, length(vec2(q - 0.82, p24 - 0.0)));
			float gls = max(max(pet, oc), smoothstep(0.13 + e, 0.13, q));
			vec3 c = mix(vec3(0.05, 0.09, 0.30), mix(vec3(0.32, 0.05, 0.06), vec3(0.30, 0.22, 0.05), step(0.6, h1(vec3(floor(q * 14.0), floor(an * 48.0), 2.0)))), step(0.5, h1(vec3(floor(q * 14.0), floor(an * 48.0), 1.0))));
			col = mix(col * (0.75 + 0.25 * smoothstep(0.0, 0.03, p12)), c * 0.45, gls); rough = mix(rough, 0.22, gls); em = c * gls * (0.03 + night * 3.0);
		} else if (s > 15.5 && s < 16.5) {
			// galerie des rois : niches et statues
			float x = abs(g.x - 0.5), y = UV.y;
			float ni = smoothstep(0.36, 0.33, x) * step(0.06, y) * step(y, 0.92 - x * x * 1.6);
			float bod = max(smoothstep(0.17 + 0.05 * (1.0 - y), 0.13, x) * step(0.08, y) * step(y, 0.62), smoothstep(0.085, 0.065, length(vec2(x, (y - 0.69) * 1.6))));
			col = mix(col, col * mix(0.22, 0.85 + 0.2 * sin(g.x * 60.0) * (1.0 - y), bod), ni * clamp(1.4 - w.x * 5.0, 0.0, 1.0));
		} else if (s > 16.5 && s < 17.5) {
			// tympan sculpté au-dessus de deux vantaux
			float x = abs(UV.x);
			if (UV.y < 1.0) { float d = step(0.06, x) * step(x, 0.93) * step(UV.y, 0.94); vec3 wd = vec3(0.17, 0.085, 0.045) * (0.8 + 0.4 * step(0.12, fract(x * 7.0))); col = mix(col * 0.8, wd, d); rough = mix(rough, 0.6, d); }
			else { float k = h1(vec3(floor(UV * vec2(9.0, 7.0)), 4.0)); vec2 f2 = fract(UV * vec2(9.0, 7.0)) - 0.5; col *= 0.55 + 0.55 * smoothstep(0.48, 0.25, length(f2 * vec2(1.3, 0.9))) * (0.7 + 0.3 * k); }
		} else if (s > 5.5 && s < 6.5 && above > 0.5 && fract(UV.x) > 0.0 && hb < 0.6) {
			float d = box(g, vec2(0.08, 0.0), vec2(0.92, 0.80), w); col = mix(col, mix(vec3(0.66, 0.66, 0.63), r > 0.8 ? vec3(0.13, 0.20, 0.16) : vec3(0.30, 0.21, 0.14), step(0.6, r)) * (0.80 + 0.20 * smoothstep(0.02, 0.10, abs(fract(g.y * 6.0) - 0.5))), d);
		}
		if (s < 6.5) col *= 0.80 + 0.20 * smoothstep(-0.2, 0.25, UV.y);      // pied de mur sali
	}
	if (f.y < -0.5) col *= vec3(0.66, 0.68, 0.72);      // dessous de corniche et de balcon
	vec3 nmur = normalize(f + tx * tn.x + by * tn.y);
#ifdef HD
	if (dot(f, soleil) < 0.05) nmur = normalize(nmur - soleil * max(dot(nmur, soleil), 0.0));       // un mur dos au soleil ne s'allume pas par ses aspérités
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(nmur, 0.0)).xyz);
	AO = ao; AO_LIGHT_AFFECT = 0.15;
	ALBEDO = clamp(col * 0.84, 0.0, 0.9) * (1.0 - wet * 0.25);
	ROUGHNESS = mix(rough, rough * 0.6, wet); METALLIC = metal; SPECULAR = spec; EMISSION = em;
}
