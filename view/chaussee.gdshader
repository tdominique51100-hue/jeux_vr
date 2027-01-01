shader_type spatial;
// Chaussée : enrobé vieilli, gomme sur la trajectoire, traces de freinage, joints de bitume, rustines, flaques.
// UV.x : écart à l'axe en mètres, UV.y : distance le long de la piste. COLOR.r : trajectoire (0 à 1 pour -8 à 8 m), COLOR.g : freinage.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet = 0.0;
uniform float shoulder = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.55 + vn(p * 2.1 + 7.3) * 0.28 + vn(p * 4.3 + 3.1) * 0.17; }
void fragment() {
	vec2 q = wp.xz;
	vec2 r = vec2(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8);
	float far = clamp(length(VERTEX) / 60.0, 0.0, 1.0);
	// deux échelles tournées l'une par rapport à l'autre : aucun motif répété visible
	vec3 c = mix(texture(col, q * 0.42).rgb, texture(col, r * 0.13).rgb, 0.45);
	vec3 n = texture(nor, q * 0.42).xyz * 2.0 - 1.0;
	n.xy += (texture(nor, r * 0.13).xy * 2.0 - 1.0) * 0.5;
	float ro = mix(texture(rough, q * 0.42).g, texture(rough, r * 0.13).g, 0.4);
	float macro = fbm(q * 0.11);
	float fine = fbm(q * 0.9);
	c *= mix(vec3(0.70, 0.69, 0.67), vec3(1.05, 1.04, 1.01), macro) * mix(0.93, 1.05, fine);
	float d = UV.x;
	float s = UV.y;
	if (shoulder < 0.5) {
		// bandes de pose de l'enrobé : léger décalage de teinte, joint longitudinal
		float lane = floor((d + 7.2) / 3.6);
		c *= 0.955 + 0.09 * h1(vec2(lane, floor(s / 260.0)));
		float seam = abs(fract((d + 7.2) / 3.6 + 0.5) - 0.5) * 3.6 + (fine - 0.5) * 0.04;
		c *= 1.0 - 0.28 * smoothstep(0.035, 0.012, seam);
		// rustines rectangulaires plus sombres, bord scellé
		vec2 cell = vec2(floor((d + 6.0) / 4.0), floor(s / 23.0));
		if (h1(cell + 3.7) > 0.86) {
			vec2 o = vec2(fract((d + 6.0) / 4.0) * 4.0 - 2.0, fract(s / 23.0) * 23.0 - 11.5);
			vec2 z = vec2(0.7 + h1(cell) * 0.9, 1.5 + h1(cell + 9.0) * 5.0) - abs(o);
			float in_ = min(z.x, z.y);
			c *= mix(1.0, 0.74, smoothstep(0.0, 0.03, in_));
			ro = mix(ro, ro * 0.9, smoothstep(0.0, 0.03, in_));
			float ed = smoothstep(0.05, 0.02, abs(in_));
			c = mix(c, vec3(0.012), ed * 0.85); ro = mix(ro, 0.55, ed);
		}
		// fissures scellées au bitume : lignes de niveau d'un bruit, par endroits seulement
		float zone = smoothstep(0.60, 0.70, fbm(q * 0.045 + 11.0));
		float k = abs(fbm(q * 0.34 + 2.0) - 0.5);
		float w = min(fwidth(k), 0.02) + 0.0022;
		float cr = smoothstep(w, w * 0.4, k) * zone * (1.0 - far * 0.7);
		c = mix(c, vec3(0.012, 0.012, 0.013), cr * 0.85); ro = mix(ro, 0.62, cr * 0.8);
		// gomme déposée sur la trajectoire, plus dense dans les freinages
		float line = (COLOR.r - 0.5) * 16.0;
		float g = exp(-pow((d - line) / 1.9, 2.0));
		float streak = 0.55 + 0.45 * vn(vec2(d * 9.0, s * 0.05));
		c *= 1.0 - g * (0.30 + 0.25 * COLOR.g) * streak;
		ro = mix(ro, ro * 0.82, g);
		float t1 = smoothstep(0.13, 0.07, abs(abs(d - line - 0.4 * (vn(vec2(s * 0.02, 1.0)) - 0.5)) - 0.74));
		c *= 1.0 - t1 * COLOR.g * 0.55 * smoothstep(0.35, 0.6, vn(vec2(s * 0.045, floor(d) * 3.0)));
		// billes de gomme et poussière hors trajectoire, près du bord
		float dust = smoothstep(3.6, 6.2, abs(d)) * smoothstep(0.35, 0.8, fine);
		c = mix(c, vec3(0.20, 0.175, 0.14), dust * 0.22);
	} else {
		c = mix(c, vec3(0.23, 0.20, 0.155), 0.45 + 0.4 * macro); ro = 0.95;
	}
	float water = 0.0;
	if (wet > 0.0) {
		water = smoothstep(0.50, 0.66, fbm(q * 0.16 + 30.0) + 0.06 * abs(d) * (1.0 - shoulder)) * wet;
		c *= mix(0.55, 0.36, water); ro = mix(0.42, 0.05, water); n.xy *= mix(0.35, 0.04, water);
	}
	ALBEDO = c * 0.80;
	ROUGHNESS = clamp(ro, 0.04, 1.0);
	SPECULAR = mix(0.42, 0.75, wet);
	n.xy *= 1.0 - far * 0.6;
	vec3 t = normalize(cross(vec3(0.0, 0.0, 1.0), wn)), b = cross(wn, t);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + (t * n.x + b * n.y) * 0.9), 0.0)).xyz);
}
