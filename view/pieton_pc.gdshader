shader_type spatial;
render_mode diffuse_burley;
// Passant détaillé : même animation que pieton.gdshader ; visage, peau, cheveux, tissus avec trame et coutures.
// UV : numéro du sommet, zone (0 peau, 1 haut, 2 bas, 3 chaussures, 4 cheveux, 5 yeux). Données d'instance : hasard, phase, marche, corpulence.
uniform sampler2D poses : filter_nearest, repeat_disable;
uniform vec3 oeil = vec3(0.03, 1.65, 0.08);
uniform float genre = 0.0;
uniform float peau = 0.0;
uniform float age = 0.0;
varying flat float seed;
varying flat float zone;
varying vec3 lp;
varying vec3 ln;
void vertex() {
	int i = int(UV.x + 0.5); float f = fract(INSTANCE_CUSTOM.y) * 16.0; int a = int(f) % 16, b = (a + 1) % 16; float k = fract(f);
	vec3 p = mix(texelFetch(poses, ivec2(i, 16), 0).xyz, mix(texelFetch(poses, ivec2(i, a), 0).xyz, texelFetch(poses, ivec2(i, b), 0).xyz, k), INSTANCE_CUSTOM.z);
	vec3 n = mix(texelFetch(poses, ivec2(i, 33), 0).xyz, mix(texelFetch(poses, ivec2(i, 17 + a), 0).xyz, texelFetch(poses, ivec2(i, 17 + b), 0).xyz, k), INSTANCE_CUSTOM.z);
	VERTEX = p * vec3(INSTANCE_CUSTOM.w, 1.0, INSTANCE_CUSTOM.w); NORMAL = normalize(n); seed = INSTANCE_CUSTOM.x; zone = UV.y; lp = texelFetch(poses, ivec2(i, 16), 0).xyz; ln = texelFetch(poses, ivec2(i, 33), 0).xyz;
}
float h3(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y), mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z); }
// relief donné par une hauteur, sans coordonnées de texture
vec3 bosse(vec3 pos, vec3 n, float h) { vec3 dx = dFdx(pos), dy = dFdy(pos), r1 = cross(dy, n), r2 = cross(n, dx); float d = dot(dx, r1); return normalize(abs(d) * n - sign(d) * (dFdx(h) * r1 + dFdy(h) * r2)); }
void fragment() {
	float r = fract(seed * 7.31), r2 = fract(seed * 17.7), r3 = fract(seed * 31.3), r4 = fract(seed * 53.9); vec3 c; float ro = 0.85, sp = 0.3, h = 0.0, sss = 0.0;
	float px = length(dFdx(lp)) + length(dFdy(lp)), fin = clamp(1.3 - px * 260.0, 0.0, 1.0), moy = clamp(1.3 - px * 60.0, 0.0, 1.0);
	const vec3 H[10] = vec3[10](vec3(0.030, 0.040, 0.065), vec3(0.085, 0.085, 0.095), vec3(0.24, 0.045, 0.045), vec3(0.42, 0.38, 0.30), vec3(0.065, 0.11, 0.075), vec3(0.60, 0.59, 0.56), vec3(0.12, 0.18, 0.32), vec3(0.36, 0.20, 0.035), vec3(0.018), vec3(0.11, 0.055, 0.035));
	const vec3 P[6] = vec3[6](vec3(0.030, 0.050, 0.10), vec3(0.020), vec3(0.19, 0.16, 0.12), vec3(0.075, 0.105, 0.17), vec3(0.17, 0.17, 0.18), vec3(0.11, 0.095, 0.075));
	const vec3 C[6] = vec3[6](vec3(0.040, 0.024, 0.015), vec3(0.012), vec3(0.14, 0.075, 0.035), vec3(0.28, 0.18, 0.085), vec3(0.075, 0.045, 0.027), vec3(0.20, 0.065, 0.025));
	vec3 hair = mix(C[int(r2 * 5.99)] * (peau > 0.3 ? 0.35 : 1.0), vec3(0.42, 0.41, 0.40), age);
	vec3 te = mix(mix(vec3(0.46, 0.325, 0.245), vec3(0.40, 0.265, 0.190), r3), vec3(0.105, 0.055, 0.035), smoothstep(0.25, 1.0, peau + 0.12 * (r3 - 0.5)));
	if (zone < 0.5) {
		c = te; ro = 0.48; sp = 0.42; sss = 1.0;
		float gr = vn(lp * 900.0) * fin; c *= 0.90 + 0.10 * vn(lp * 70.0) + 0.08 * gr; h = gr * 0.00012;
		vec2 d = vec2(abs(lp.x), lp.y - oeil.y); float av = step(0.0, ln.z) * step(oeil.z - 0.05, lp.z) * step(-0.14, d.y);
		if (av > 0.5) {
			c = mix(c, te * vec3(1.10, 0.86, 0.82), 0.40 * smoothstep(0.030, 0.006, length(vec2(d.x - 0.040, (d.y + 0.038) * 0.9))));       // pommettes
			c = mix(c, te * vec3(1.06, 0.84, 0.80), 0.35 * smoothstep(0.016, 0.004, length(vec2(d.x, d.y + 0.040))));
			float lv = smoothstep(1.0, 0.72, length(vec2(d.x / 0.026, (d.y + 0.072) / 0.0095)));         // lèvres
			c = mix(c, mix(te * vec3(1.02, 0.60, 0.56), vec3(0.42, 0.075, 0.075), genre * step(0.55, r4) * 0.7), lv * 0.85); ro = mix(ro, 0.34, lv);
			c *= 1.0 - 0.55 * smoothstep(0.0016, 0.0004, abs(d.y + 0.0725 - 0.0012 * cos(d.x * 180.0))) * step(d.x, 0.024);
			float arc = d.y - 0.021 - 0.005 * sin(clamp((d.x - 0.012) / 0.040, 0.0, 1.0) * 2.6);           // sourcils
			c = mix(c, hair * 0.8 + 0.01, smoothstep(0.0055, 0.0022, abs(arc)) * smoothstep(0.011, 0.016, d.x) * smoothstep(0.052, 0.044, d.x) * (0.55 + 0.35 * vn(lp * vec3(900.0, 300.0, 300.0)) - 0.15 * genre));
			float cer = length(vec2((d.x - oeil.x) / 0.0195, (d.y - 0.0005) / 0.0115)); c *= 1.0 - (0.34 + 0.20 * genre) * smoothstep(1.30, 0.90, cer);      // contour de l'œil, cils
			if (genre < 0.5 && r4 > 0.35) { float ba = smoothstep(-0.040, -0.056, d.y) * smoothstep(-0.016, -0.030, -abs(d.x) * 0.15 + d.y + 0.01) * (1.0 - lv); c = mix(c, hair, ba * (r4 > 0.75 ? 0.80 : 0.28) * (0.65 + 0.35 * vn(lp * 1400.0) * fin)); ro = mix(ro, 0.8, ba * 0.5); }
			if (age > 0.5) { float ri = sin((d.y - 0.045) * 620.0 + 2.0 * sin(lp.x * 60.0)) * smoothstep(0.025, 0.035, d.y) * smoothstep(0.075, 0.060, d.y); ri += sin((d.x - oeil.x) * 500.0 + d.y * 300.0) * smoothstep(0.018, 0.026, d.x - oeil.x + 0.02) * 0.4; h += ri * 0.0004 * moy; c *= 1.0 + 0.05 * ri * moy; }
		}
	} else if (zone < 1.5) {
		int k = int(r * 9.99); c = H[k]; float motif = fract(r2 * 9.7), t = lp.y;
		if (motif > 0.80) c = mix(c, vec3(0.62, 0.60, 0.56), step(0.5, fract(t * 15.0)) * 0.8);              // marinière
		else if (motif > 0.66) { vec2 q = abs(fract(vec2(lp.x + lp.z, t) * 11.0) - 0.5); c *= 0.55 + 0.9 * smoothstep(0.30, 0.34, max(q.x, q.y)) ; }      // carreaux
		float tr = sin(lp.y * 2600.0) * sin((lp.x + lp.z) * 2600.0); c *= 1.0 + 0.14 * tr * fin; h = tr * 0.00010 * fin + vn(lp * vec3(34.0, 22.0, 34.0)) * 0.006 * moy;
		c *= 0.80 + 0.34 * vn(lp * vec3(17.0, 11.0, 17.0));
		if (ln.z > 0.15 && abs(lp.x) < 0.09) {        // fermeture, col, boutons
			float zi = smoothstep(0.0045, 0.0025, abs(lp.x)); c = mix(c, c * 0.35, zi * moy); h += zi * 0.001 * moy;
			if (r3 > 0.5) { float bo = length(vec2(abs(lp.x) - 0.016, (fract(t * 9.0) - 0.5) / 9.0)); c = mix(c, vec3(0.03), smoothstep(0.0075, 0.0055, bo)); }
			else c = mix(c, vec3(0.45), smoothstep(0.0016, 0.0008, abs(lp.x)) * step(0.5, fract(t * 260.0)) * fin);
			if (abs(lp.x) < 0.045 && t > oeil.y - 0.235 && t > oeil.y - 0.16 - 0.9 * (0.05 - abs(lp.x))) c = mix(vec3(0.62), vec3(0.06, 0.08, 0.14), step(0.6, r4));       // chemise ou tee-shirt dans l'encolure
		}
		ro = 0.92; sp = 0.18;
	} else if (zone < 2.5) {
		c = P[int(r2 * 5.99)]; bool jean = r2 < 0.17 || r2 > 0.5 && r2 < 0.67;
		float tr = sin((lp.y + lp.x + lp.z) * 2400.0); c *= 1.0 + (jean ? 0.28 : 0.08) * tr * fin; h = tr * 0.00012 * fin + vn(lp * vec3(30.0, 14.0, 30.0)) * 0.005 * moy;
		c *= 0.82 + 0.30 * vn(lp * vec3(15.0, 9.0, 15.0)); if (jean) c *= 1.0 + 0.9 * smoothstep(0.25, 0.9, ln.z) * smoothstep(0.24, 0.05, abs(lp.y - oeil.y * 0.42));       // délavé sur la cuisse
		float co = smoothstep(0.004, 0.0015, abs(ln.z)) ; c *= 1.0 - 0.35 * co * moy; ro = 0.93; sp = 0.15;
	} else if (zone < 3.5) {
		c = r3 > 0.6 ? vec3(0.58, 0.57, 0.55) : r3 > 0.3 ? vec3(0.075, 0.040, 0.022) : vec3(0.018); ro = r3 > 0.6 ? 0.6 : 0.33; sp = 0.45;
		if (lp.y < 0.022) { c = r3 > 0.6 ? vec3(0.50) : vec3(0.02); ro = 0.8; }
		else if (lp.z > 0.0 && abs(ln.x) < 0.5) c *= 0.7 + 0.5 * step(0.4, fract(lp.z * 75.0));      // lacets
	} else if (zone < 4.5) {
		float an = atan(lp.x, lp.z + 0.01), me = vn(vec3(an * 42.0, lp.y * 9.0, 1.0)), fi = vn(vec3(an * 210.0, lp.y * 16.0, 4.0)); c = hair * (0.50 + 0.65 * me + 0.55 * fi * moy); h = me * 0.0035 + fi * 0.0012 * moy; ro = 0.42; sp = 0.5;
	} else {
		vec2 q = vec2(abs(lp.x) - oeil.x, lp.y - oeil.y); float d = length(q); vec3 ir = r4 < 0.5 || peau > 0.3 ? vec3(0.085, 0.040, 0.018) : r4 < 0.8 ? vec3(0.10, 0.20, 0.32) : vec3(0.11, 0.17, 0.08);
		c = vec3(0.62, 0.59, 0.56) * smoothstep(0.016, 0.006, abs(q.y)); c = mix(c, ir * (0.7 + 0.6 * vn(vec3(atan(q.y, q.x) * 9.0, d * 300.0, 1.0))), smoothstep(0.0066, 0.0058, d)); c = mix(c, vec3(0.004), smoothstep(0.0028, 0.0022, d)); ro = 0.06; sp = 0.6;
	}
	ALBEDO = clamp(c * 1.25, 0.0, 0.9); ROUGHNESS = ro; SPECULAR = sp; if (moy > 0.0) NORMAL = bosse(VERTEX, NORMAL, h);
	if (sss > 0.5) BACKLIGHT = te * vec3(0.10, 0.035, 0.02);
	if (zone > 0.5 && zone < 2.5) { RIM = 0.02; RIM_TINT = 0.8; }
}
