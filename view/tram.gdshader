shader_type spatial;
render_mode cull_disabled;
// Caisse du tramway. UV : distance au nez (ou au bout du module) et hauteur, en mètres ; UV2.x : 0 cabine, 1 caisse intermédiaire.
uniform vec3 teinte : source_color = vec3(0.8, 0.1, 0.3);
uniform float night = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float box(vec2 p, vec2 a, vec2 b) { vec2 w = fwidth(p) + 0.002; vec2 q = smoothstep(a - w, a + w, p) * (1.0 - smoothstep(b - w, b + w, p)); return q.x * q.y; }
void fragment() {
	float x = UV.x, y = UV.y; bool nose = UV2.x < 0.5;
	vec3 c = teinte; float r = 0.25, gl = 0.0; vec3 e = vec3(0.0);
	gl = nose && x < 1.9 ? smoothstep(1.10, 1.14, y + 0.25 * smoothstep(0.9, 0.2, abs(lp.z))) * (1.0 - step(2.98, y)) : step(1.18, y) * step(y, 2.52);
	float d = nose ? max(box(vec2(x, y), vec2(2.35, 0.42), vec2(3.65, 2.60)), 0.0) : max(box(vec2(x, y), vec2(1.0, 0.42), vec2(2.3, 2.60)), box(vec2(x, y), vec2(4.2, 0.42), vec2(5.5, 2.60)));
	float side = step(1.0, abs(lp.z)); d *= side;
	float dx = nose ? x - 3.0 : (x < 3.25 ? x - 1.65 : x - 4.85);
	c = mix(c, vec3(0.80, 0.81, 0.80), step(2.62, y)); c = mix(c, vec3(0.11, 0.115, 0.12), step(y, 0.50)); r = mix(r, 0.6, step(y, 0.50));
	if (nose && x < 1.9 && y > 0.50 && y < 1.12) c = mix(c, vec3(0.86, 0.87, 0.86), 0.0);
	float g2 = d * box(vec2(abs(dx), y), vec2(0.06, 0.62), vec2(0.58, 2.48));
	c = mix(c, teinte * 0.62 + 0.03, d); gl = mix(gl * (1.0 - d), 1.0, g2);
	float pil = nose ? 0.0 : smoothstep(0.05, 0.03, abs(fract(x / 1.62) - 0.5) * 1.62);
	vec3 inn = mix(vec3(0.045, 0.05, 0.055), vec3(0.10, 0.11, 0.12), step(1.55, y) * step(0.5, fract(x * 1.3))) * (1.0 - 0.6 * pil);
	c = mix(c, inn, gl); r = mix(r, 0.06, gl);
	e = gl * vec3(1.0, 0.90, 0.72) * night * (0.55 + 0.35 * step(2.2, y)) * (1.0 - pil) * (nose && x < 1.9 ? 0.12 : 1.0);
	if (nose && x < 0.75) { float h = box(vec2(abs(lp.z), y), vec2(0.42, 0.72), vec2(0.80, 0.86)); c = mix(c, vec3(0.9), h); e += h * vec3(1.0, 0.95, 0.85) * (0.8 + 3.0 * night); }
	if (nose && x < 1.5 && y > 2.55 && y < 2.85 && abs(lp.z) < 0.55) { float t = step(0.45, fract(lp.z * 9.0)) * step(0.35, fract(y * 17.0)) * step(abs(lp.z), 0.45); c = vec3(0.01); e = vec3(1.0, 0.62, 0.12) * t * 1.4; }
	ALBEDO = c; ROUGHNESS = r; METALLIC = 0.0; SPECULAR = 0.5; EMISSION = e; CLEARCOAT = 0.3;
}
