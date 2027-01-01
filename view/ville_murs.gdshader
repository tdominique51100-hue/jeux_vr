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
uniform float night = 0.0;
uniform float wet = 0.0;
uniform float clip = 0.0;      // silhouettes lointaines : effacées en deçà de cette distance
varying vec3 wp;
varying flat vec2 id;
void vertex() {
	if (clip > 0.0 && distance(CUSTOM0.xy, CAMERA_POSITION_WORLD.xz) < clip) VERTEX = vec3(0.0, -500.0, 0.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	id = UV2;
}
float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float box(vec2 p, vec2 a, vec2 b, vec2 w) { vec2 q = smoothstep(a - w, a + w, p) * (1.0 - smoothstep(b - w, b + w, p)); return q.x * q.y; }
void fragment() {
	float s = floor(id.x + 0.001), r = fract(id.x + 0.001) / 0.9;
	float nf = floor(id.y + 0.001), shop = step(0.25, fract(id.y + 0.001));
	vec3 f = normalize(cross(dFdx(wp), dFdy(wp)));
	vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	if (dot(f, v) < 0.0) f = -f;
	vec2 m = vec2(UV.x * (s < 0.5 ? 2.7 : s < 1.5 ? 2.3 : s < 2.5 ? 2.7 : s < 3.5 ? 2.9 : s < 4.5 ? 6.0 : s < 5.5 ? 5.0 : s < 6.5 ? 2.7 : s < 18.5 ? 1.0 : s < 19.5 ? 2.9 : s < 20.5 ? 3.2 : s < 21.5 ? 3.4 : s < 22.5 ? 3.0 : 1.0), wp.y);          // mètres le long du mur
	float era = 0.0;      // façades du XXe siècle : même dessin de baie que les styles 0 et 3, autre peau
	if (s > 18.5 && s < 22.5) { era = s - 18.0; s = era < 1.5 || (era > 2.5 && era < 3.5) ? 0.0 : 3.0; }
	vec3 col; float rough = 0.9, metal = 0.0, spec = 0.4; vec3 em = vec3(0.0);
	if (s > 9.5 && s < 13.5) {
		if (s < 10.5) { vec3 t = texture(tiles, UV * 0.30).rgb; float l = dot(t, vec3(0.4, 0.5, 0.1)); col = mix(vec3(l), t, 0.45) * mix(vec3(0.62, 0.50, 0.44), vec3(0.95, 0.72, 0.58), r); }
		else if (s < 11.5) { float l = texture(slate, UV * 0.42).g; col = vec3(0.30, 0.31, 0.33) * (0.45 + l * 1.1) * (0.8 + 0.35 * r); rough = 0.55; spec = 0.5; }
		else if (s < 12.5) { col = texture(plaster, wp.xz * 0.12).rgb * mix(0.38, 0.70, r); }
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
			col = mix(vec3(0.77, 0.70, 0.57), vec3(0.70, 0.66, 0.58), r) * (0.66 + 0.36 * pl) * (1.0 - 0.28 * j) * (0.94 + 0.10 * h1(vec3(floor(b), r)));
			if (nf > 1.5) col *= 1.0 + 0.16 * seen * (smoothstep(0.045, 0.03, g.y) - 0.7 * smoothstep(0.93, 0.98, g.y));
		}
		else if (s < 2.5) { float l = texture(brick, m * 0.5).g; col = mix(vec3(0.62, 0.30, 0.20), vec3(0.66, 0.45, 0.32), fract(r * 5.0)) * (0.55 + 1.9 * l); if (g.y < 0.04 && fl > 0.5) col = mix(col, vec3(0.72, 0.68, 0.60), 0.8 * seen); }
		else if (s < 3.5) { col = mix(vec3(0.74, 0.73, 0.70), vec3(0.62, 0.58, 0.52), fract(r * 3.0)) * (0.66 + 0.36 * pl); float bd = smoothstep(0.90, 0.92, g.y); col = mix(col, vec3(0.85) * (0.7 + 0.3 * pl), bd * 0.7 * seen); if (fract(r * 11.0) > 0.5 && mod(bay, 3.0) < 0.5) col *= mix(vec3(1.0), 0.8 + 0.5 * vec3(fract(r * 17.0), 0.45, fract(r * 23.0)), 0.55); }
		else if (s < 4.5) { float q = abs(fract(m.x * 2.6) - 0.5); float dt = clamp(0.2 / max(fwidth(m.x), 0.001), 0.0, 1.0); col = mix(vec3(0.66, 0.68, 0.70), mix(vec3(0.30, 0.38, 0.48), vec3(0.62, 0.56, 0.46), fract(r * 9.0)), step(0.4, r)) * (0.93 + 0.12 * dt * smoothstep(0.2, 0.3, q)); rough = 0.55; if (m.y < -900.0) col *= 1.0; }
		else if (s < 5.5 || s > 13.5 && s < 18.5) {
			vec2 b = vec2(m.x / 1.1 + 0.5 * mod(floor(m.y / 0.5), 2.0), m.y / 0.5); vec2 e = abs(fract(b) - 0.5); float dt = clamp(0.03 / max(fwidth(m.y), 0.001), 0.0, 1.0);
			col = vec3(0.72, 0.66, 0.54) * (0.60 + 0.38 * pl) * (1.0 - 0.22 * dt * max(smoothstep(0.48, 0.495, e.x), smoothstep(0.46, 0.49, e.y))) * (0.92 + 0.12 * h1(vec3(floor(b), 3.0)));
		}
		if (era > 0.5 && era < 1.5) {
			// Art déco de la Reconstruction : ciment pierre, trumeaux en brique, panneaux sculptés et frise
			vec3 st = mix(vec3(0.76, 0.71, 0.61), vec3(0.70, 0.67, 0.61), fract(r * 5.0)) * (0.66 + 0.38 * pl);
			vec3 bk = mix(vec3(0.58, 0.27, 0.18), vec3(0.66, 0.45, 0.30), fract(r * 9.0)) * (0.55 + 1.9 * texture(brick, m * 0.5).g);
			float pil = 1.0 - smoothstep(0.10, 0.10 + w.x, abs(g.x - 0.5) < 0.5 ? min(g.x, 1.0 - g.x) : 1.0);
			col = mix(st, bk, step(0.45, fract(r * 3.0)) * pil * step(0.5, fl));
			float pan = box(g, vec2(0.20, 0.03), vec2(0.80, 0.19), w) * step(0.5, fl);         // allège sculptée
			vec2 z = vec2((g.x - 0.5) * 2.9, (g.y - 0.11) * 3.0);
			float orn = fract(r * 7.0) > 0.5 ? step(0.5, fract(z.x * 3.0 + abs(z.y) * 3.0)) : smoothstep(0.16, 0.13, abs(length(vec2(fract(z.x * 2.2) - 0.5, z.y * 2.0)) - 0.22));
			col = mix(col, st * (0.78 + 0.34 * orn), pan * mix(0.4, 1.0, seen));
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
			vec3 ac = fract(r * 17.0) > 0.7 ? vec3(0.62, 0.34, 0.22) : fract(r * 17.0) > 0.4 ? vec3(0.36, 0.48, 0.55) : vec3(0.80, 0.78, 0.72);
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
			else { col = vec3(0.025); rough = 0.5; }
		}
		if (s > 5.5 && s < 6.5) { col = mix(vec3(0.74, 0.71, 0.64), vec3(0.60, 0.57, 0.52), r) * (0.6 + 0.42 * pl); }
		else if (s > 6.5 && s < 7.5) { col = mix(vec3(0.25, 0.33, 0.28), vec3(0.68, 0.68, 0.66), step(0.5, h1(vec3(floor(wp.xz / 25.0), 1.0)))); float q = abs(fract(UV.x * 5.0) - 0.5); col *= 0.55 + 0.6 * smoothstep(0.1, 0.2, q); rough = 0.6; }
		else if (s > 7.5 && s < 8.5) { col = vec3(0.68, 0.64, 0.56) * (0.55 + 0.45 * pl); if (UV.y > 1.8) col *= 1.15; }
		else if (s > 8.5 && s < 9.5) { vec3 t = texture(grass, m * 0.6).rgb; col = t * vec3(0.30, 0.46, 0.20) * (0.6 + 0.6 * smoothstep(0.0, 1.3, UV.y)); rough = 1.0; }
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
				vec3 sc = 0.12 + 0.75 * vec3(fract(r * 13.7), fract(r * 31.1), fract(r * 71.3)) * vec3(0.8, 0.6, 0.7);
				col = mix(col, sc, max(box(g, vec2(-1.0, 0.76), vec2(2.0, 0.93), w), frame));
			}
			float sh = 0.45 + 0.55 * smoothstep(b.y, b.y - 0.13, g.y) * smoothstep(a.x, a.x + 0.05, g.x);
			vec3 gl = mix(vec3(0.030, 0.038, 0.045), vec3(0.30, 0.29, 0.26), step(0.45, hw) * 0.55 * (shopf ? 0.4 : 1.0)) * sh;
			if (door) { gl = mix(vec3(0.16, 0.10, 0.06), 0.35 * vec3(fract(r * 19.0), 0.4, fract(r * 29.0)), step(0.4, r)) * sh; }
			else if (gar) gl = vec3(0.74, 0.73, 0.70) * sh * (0.86 + 0.14 * step(0.06, fract(g.y * 7.0)));
			else if (era > 3.5 && mod(bay, 4.0) == 1.0) gl = vec3(0.10, 0.10, 0.11) * (0.5 + 0.9 * g.y) + 0.10 * step(0.55, g.x);     // loggia en creux
			else if (!shopf && s < 3.0 && hw > 0.86) gl = vec3(0.72, 0.72, 0.70) * sh * (0.88 + 0.12 * step(0.5, fract(g.y * 22.0)));   // volet roulant baissé
			else {
				float c = 1.0 - smoothstep(0.012, 0.012 + w.x, abs(g.x - 0.5)); c = max(c, 1.0 - smoothstep(0.010, 0.010 + w.y, abs(g.y - mix(a.y, b.y, 0.72))));
				if (era > 0.5 && era < 1.5) { c = max(c * 0.0, 1.0 - smoothstep(0.011, 0.011 + w.x, min(abs(g.x - 0.37), abs(g.x - 0.63)))); c = max(c, 1.0 - smoothstep(0.009, 0.009 + w.y, abs(g.y - 0.70))); if (g.y > 0.70) c = max(c, (1.0 - smoothstep(0.006, 0.006 + w.x, abs(fract(g.x * 9.0) - 0.5) / 9.0)) * seen); }
				if (era > 1.5 && era < 2.5) fc = vec3(0.10);
				gl = mix(gl, fc * 0.85, c * (shopf ? 0.35 : 0.9));
				float lit = step(shopf ? 0.35 : 0.62, fract(hw * 7.3)) * night;
				em = mix(vec3(1.0, 0.72, 0.42), vec3(0.85, 0.92, 1.0), step(0.8, hb)) * lit * sh * (1.0 - c) * glass * seen * (shopf ? 1.5 : 0.8);
				rough = mix(rough, 0.07, glass * seen); spec = mix(spec, 0.75, glass);
			}
			col = mix(col, gl, glass);
			if (s < 0.5 && !shopf && !door && !gar && (era < 0.5 || era > 2.5) && fract(r * 41.0) > 0.4) {
				float q = max(box(g, vec2(a.x - 0.23, a.y), vec2(a.x - 0.045, b.y), w), box(g, vec2(b.x + 0.045, a.y), vec2(b.x + 0.23, b.y), w));
				vec3 vc = mix(vec3(0.80), vec3(fract(r * 61.0) * 0.4, 0.34, fract(r * 47.0) * 0.5), step(0.4, fract(r * 87.0)));
				col = mix(col, vc * (0.8 + 0.2 * step(0.35, fract(g.y * 26.0))), q);
			}
			if (s == 1.0 && nf > 2.5 && (fl == 1.0 || fl == 4.0) || s == 3.0 && era < 0.5 && fl > 0.5 && fract(r * 11.0) > 0.35 && mod(bay, 2.0) < 0.5 || era > 0.5 && era < 1.5 && fl > 0.5 && fl < nf - 0.5 && mod(bay + floor(r * 9.0), 3.0) < 0.5 || era > 1.5 && era < 2.5 && fl > 0.5) {
				float bar = box(g, vec2(0.12, 0.02), vec2(0.88, 0.30), w);
				float pat = max(step(0.5, fract(g.x * 26.0)), step(0.27, g.y)); pat = mix(0.55, pat, clamp(0.02 / w.x, 0.0, 1.0));
				bool iron = s == 1.0 || era > 0.5; col = mix(col, iron ? vec3(0.03) : vec3(0.70, 0.72, 0.74), bar * (iron ? pat : 0.85)); em *= 1.0 - bar * 0.7; rough = mix(rough, 0.5, bar);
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
			em = gl * night * 2.5 * i * (1.0 - mn); col = mix(col, mix(gl, col * 0.8, mn), i); rough = mix(rough, 0.25, i * (1.0 - mn));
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
			float d = box(g, vec2(0.08, 0.0), vec2(0.92, 0.80), w); col = mix(col, mix(vec3(0.75), vec3(0.32, 0.22, 0.15), step(0.6, r)) * (0.8 + 0.2 * step(0.4, fract(g.x * 7.0))), d);
		}
		if (s < 6.5) col *= 0.80 + 0.20 * smoothstep(-0.2, 0.25, UV.y);      // pied de mur sali
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(f, 0.0)).xyz);
	ALBEDO = clamp(col * 0.84, 0.0, 0.9) * (1.0 - wet * 0.25);
	ROUGHNESS = mix(rough, rough * 0.6, wet); METALLIC = metal; SPECULAR = spec; EMISSION = em;
}
