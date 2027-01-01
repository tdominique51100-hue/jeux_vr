shader_type spatial;
// Poussière et corrosion posées par-dessus la peinture, plus denses vers le bas de caisse.
uniform float rust = 0.0;
uniform float dust = 0.0;
uniform float shift = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_tex : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX; n = NORMAL; }
float tri(vec3 q) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= w.x + w.y + w.z;
	return texture(noise, q.zy).g * w.x + texture(noise, q.xz).g * w.y + texture(noise, q.xy).g * w.z;
}
void fragment() {
	vec3 q = p + vec3(shift * 0.37);
	float big = tri(q * 0.55);
	float fine = tri(q * 2.7);
	float low = 1.0 - smoothstep(0.15, 0.95, p.y);
	float r = smoothstep(1.02 - rust * 0.55, 1.12 - rust * 0.45, big * 0.62 + fine * 0.38 + low * 0.22);
	float d = dust * clamp(0.22 + low * 0.55 + (fine - 0.6) * 0.7 + max(n.y, 0.0) * 0.18, 0.0, 0.85);
	vec3 rc = texture(rust_tex, p.xy * 1.4 + p.zz).rgb * 0.8;
	ALBEDO = mix(vec3(0.23, 0.19, 0.145), rc, r);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	ALPHA = max(r * 0.95, d);
}
