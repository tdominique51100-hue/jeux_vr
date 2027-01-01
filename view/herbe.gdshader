shader_type spatial;
// Terrain : herbe à deux échelles, plages sèches, terre le long de la piste.
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(0.50, 0.78, 0.40);
uniform float wet = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
float h1(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 q = wp.xz;
	vec2 r = vec2(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8);
	vec3 c = mix(texture(col, q * 0.30).rgb, texture(col, r * 0.071).rgb, 0.5);
	float m = vn(q * 0.035) * 0.6 + vn(q * 0.13 + 5.0) * 0.4;
	c *= tint * mix(vec3(0.62, 0.78, 0.66), vec3(0.98, 1.02, 0.80), m);
	// bandes de tonte près de la piste (COLOR.r : distance à l'axe / 40 m)
	float near = 1.0 - smoothstep(0.38, 0.50, COLOR.r);
	c *= 1.0 + near * 0.07 * sign(sin(UV.y * 0.52));
	c = mix(c, vec3(0.115, 0.085, 0.055), near * smoothstep(0.62, 0.86, vn(q * 0.7)) * 0.55);
	c *= mix(1.0, 0.72, wet);
	vec3 n = texture(nor, q * 0.30).xyz * 2.0 - 1.0;
	float far = clamp(length(VERTEX) / 90.0, 0.0, 1.0);
	vec3 t = normalize(cross(vec3(0.0, 0.0, 1.0), wn)), b = cross(wn, t);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + (t * n.x + b * n.y) * (0.9 - 0.7 * far)), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.96, 0.70, wet);
	SPECULAR = 0.25;
}
