shader_type spatial;
render_mode cull_disabled;
// Ferronneries ajourées. UV en mètres ; UV2.x : 0 fonte ouvragée, 1 barreaux, 2 verre dépoli, 3 panneaux pleins, 4 grille de clôture, 5 grillage ou palissade, 6 garde-corps de pont, 7 câble ; partie décimale : hasard.
varying flat float id;
varying flat float ht;
varying vec3 wp;
void vertex() { id = UV2.x; ht = max(UV2.y, 0.3); wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = vec3(0.0, 1.0, 0.0); }
float bars(float x, float pas, float ep, float w) { float d = abs(fract(x / pas) - 0.5) * pas; return 1.0 - smoothstep(ep - w, ep + w, d); }
void fragment() {
	float s = floor(id + 0.001), r = fract(id + 0.001) / 0.9; vec2 w = fwidth(UV) * 0.6 + 0.0005; float x = UV.x, y = UV.y, a = 0.0, cov = 0.3; vec3 c = vec3(0.022, 0.023, 0.025); float ro = 0.5;
	if (s < 1.5) y = y / ht * 0.96;       // les garde-corps bas gardent leur main courante
	if (s < 0.5) {
		a = max(bars(x, 0.125, 0.009, w.x), max(1.0 - smoothstep(0.022, 0.024 + w.y, abs(y - 0.93)), 1.0 - smoothstep(0.012, 0.014 + w.y, abs(y - 0.08))));
		vec2 q = vec2(fract(x / 0.25) * 0.25 - 0.125, y - 0.48); float l = length(q * vec2(1.0, 0.62)); a = max(a, 1.0 - smoothstep(0.008, 0.010 + w.x, abs(l - 0.085)));
		vec2 q2 = vec2(fract(x / 0.125) * 0.125 - 0.0625, y - 0.80); a = max(a, 1.0 - smoothstep(0.007, 0.009 + w.x, abs(length(q2) - 0.045))); cov = 0.42;
	} else if (s < 1.5) { a = max(bars(x, 0.11, 0.009, w.x), max(1.0 - smoothstep(0.018, 0.020 + w.y, abs(y - 0.935)), 1.0 - smoothstep(0.010, 0.012 + w.y, abs(y - 0.07)))); cov = 0.22; c = r > 0.6 ? vec3(0.45, 0.46, 0.47) : c; }
	else if (s < 2.5) { a = 1.0; cov = 1.0; c = mix(vec3(0.34, 0.42, 0.42), vec3(0.50, 0.52, 0.52), r) * (1.0 - 0.5 * bars(x, 1.1, 0.012, w.x)); ro = 0.15; }
	else if (s < 3.5) { a = 1.0; cov = 1.0; c = r > 0.66 ? vec3(0.62, 0.60, 0.55) : r > 0.33 ? vec3(0.36, 0.24, 0.16) : vec3(0.30, 0.36, 0.40); c *= 1.0 - 0.35 * bars(x, 0.45, 0.006, w.x); ro = 0.7; }
	else if (s < 4.5) { a = max(bars(x, 0.13, 0.010, w.x), max(1.0 - smoothstep(0.014, 0.016 + w.y, abs(y - 0.10)), 1.0 - smoothstep(0.014, 0.016 + w.y, abs(y - 1.05)))); cov = 0.20; }
	else if (s < 5.5) {
		float k = fract(sin(dot(floor(wp.xz / 60.0), vec2(12.9898, 78.233))) * 43758.5453);
		if (k < 0.55) { a = max(max(bars(x, 0.055, 0.003, w.x), bars(y, 0.20, 0.003, w.y)), bars(x, 2.5, 0.025, w.x)); cov = 0.16; c = vec3(0.035, 0.085, 0.055); }
		else { a = 1.0; cov = 1.0; float ty = step(0.78, k); float j = ty > 0.5 ? bars(x, 0.12, 0.004, w.x) : bars(y, 0.15, 0.004, w.y); c = mix(vec3(0.30, 0.22, 0.15), vec3(0.60, 0.59, 0.55), ty) * (1.0 - 0.45 * j) * (0.85 + 0.3 * fract(sin(floor(ty > 0.5 ? x / 0.12 : y / 0.15) * 12.9) * 43.7)); ro = 0.8; }
	} else if (s < 6.5) { a = max(bars(x, 0.12, 0.009, w.x), max(bars(x, 2.0, 0.035, w.x), max(1.0 - smoothstep(0.03, 0.032 + w.y, abs(y - 1.06)), 1.0 - smoothstep(0.014, 0.016 + w.y, abs(y - 0.12))))); cov = 0.26; c = vec3(0.10, 0.14, 0.12); }
	else { a = 1.0; cov = 1.0; c = vec3(0.02); }
	// de loin, les barreaux se fondent en une trame régulière au lieu de scintiller
	float far = smoothstep(0.35, 1.1, w.x / (s > 4.5 ? 0.06 : 0.12)); vec2 px = floor(FRAGCOORD.xy); float di = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
	if (mix(a, step(di, max(cov, a * 0.6)), far) < 0.5) discard;
	ALBEDO = c; ROUGHNESS = ro; METALLIC = s < 1.5 || s > 3.5 && s < 4.5 ? 0.3 : 0.0;
	vec3 f = normalize(cross(dFdx(wp), dFdy(wp))); vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz; if (dot(f, v) < 0.0) f = -f;
	NORMAL = normalize((VIEW_MATRIX * vec4(f, 0.0)).xyz);
}
