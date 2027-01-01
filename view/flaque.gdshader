shader_type spatial;
// Flaque au sol : contour irrégulier qui gagne, film brillant, irisation du carburant.
render_mode blend_mix, depth_draw_never, shadows_disabled;
uniform float amount = 0.0;      // 0 à 1
uniform int kind = 0;            // 0 huile, 1 essence, 2 gazole, 3 liquide de refroidissement
uniform float seed = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 tint;
void vertex() { tint = COLOR.rgb; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	float s6 = seed * 6.283;
	float big = 0.42 * sin(a * 2.0 + s6) + 0.34 * sin(a * 3.0 + s6 * 2.3) + 0.22 * sin(a * 5.0 - s6 * 1.7) + 0.12 * sin(a * 9.0 + s6 * 3.1);
	float mid = (textureLod(noise_tex, p * 0.35 + seed * 1.7, 3.5).g - 0.769) * 5.0;
	float edge = sqrt(amount) * 0.82 + big * 0.20 * sqrt(amount) + mid * 0.05;
	float d = edge - r;
	float w = max(fwidth(d), 0.004);
	float body = smoothstep(0.0, w + 0.012, d);
	// éclaboussures autour de la flaque
	vec2 cell = floor(p * 13.0);
	vec2 h = fract(sin(vec2(dot(cell, vec2(12.9, 78.2)), dot(cell, vec2(39.3, 11.1))) + seed) * 43758.5);
	float dr = length(fract(p * 13.0) - 0.25 - h * 0.5);
	float spl = smoothstep(0.05 + 0.13 * h.x, 0.02 + 0.09 * h.x, dr) * step(0.62, h.y) * step(r, edge + 0.22) * step(0.02, amount);
	float m = max(body, spl * 0.9);
	float thick = smoothstep(0.0, 0.22, d);
	vec3 c = vec3(0.010, 0.007, 0.004);
	float al = mix(0.86, 0.99, thick);
	float ro = 0.19 + 0.05 * mid;
	if (kind == 1 || kind == 2) {
		float f = thick * 2.2 + mid * 1.6 + big * 0.4;
		vec3 rain = 0.5 + 0.5 * cos(6.2832 * (f + vec3(0.0, 0.33, 0.67)));
		c = mix(vec3(0.05, 0.045, 0.035), rain * 0.24, 0.55 * (1.0 - thick * 0.5));
		if (kind == 2) c = mix(c, vec3(0.06, 0.035, 0.008), 0.6);
		al = mix(0.35, 0.62, thick);
	} else if (kind == 3) { c = vec3(0.42, 0.05, 0.14); al = mix(0.30, 0.62, thick); ro = 0.14; }
	ALBEDO = c;
	ALPHA = m * al * smoothstep(0.0, 0.02, amount);
	ROUGHNESS = ro;
	METALLIC = 0.0;
	SPECULAR = kind == 0 ? 0.13 : 0.25;
	float s = smoothstep(0.05, 0.0, d) * body;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(p.x, 0.0, p.y, 0.0)).xyz * s * 0.35);
}
