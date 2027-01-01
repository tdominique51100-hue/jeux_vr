shader_type spatial;
// Passant : la pose est lue dans une texture (16 images de marche, une debout, puis les normales). UV : numéro du sommet, zone. Données d'instance : hasard, phase, marche (0 ou 1), corpulence.
uniform sampler2D poses : filter_nearest, repeat_disable;
varying flat float seed;
varying float zone;
varying vec3 lp;
void vertex() {
	int i = int(UV.x + 0.5); float f = fract(INSTANCE_CUSTOM.y) * 16.0; int a = int(f) % 16, b = (a + 1) % 16; float k = fract(f);
	vec3 p = mix(texelFetch(poses, ivec2(i, 16), 0).xyz, mix(texelFetch(poses, ivec2(i, a), 0).xyz, texelFetch(poses, ivec2(i, b), 0).xyz, k), INSTANCE_CUSTOM.z);
	vec3 n = mix(texelFetch(poses, ivec2(i, 33), 0).xyz, mix(texelFetch(poses, ivec2(i, 17 + a), 0).xyz, texelFetch(poses, ivec2(i, 17 + b), 0).xyz, k), INSTANCE_CUSTOM.z);
	VERTEX = p * vec3(INSTANCE_CUSTOM.w, 1.0, INSTANCE_CUSTOM.w); NORMAL = normalize(n); seed = INSTANCE_CUSTOM.x; zone = UV.y; lp = texelFetch(poses, ivec2(i, 16), 0).xyz;
}
void fragment() {
	float r = fract(seed * 7.31), r2 = fract(seed * 17.7), r3 = fract(seed * 31.3); vec3 c; float ro = 0.85;
	const vec3 H[8] = vec3[8](vec3(0.035, 0.045, 0.07), vec3(0.10, 0.10, 0.11), vec3(0.26, 0.05, 0.05), vec3(0.42, 0.38, 0.30), vec3(0.07, 0.13, 0.09), vec3(0.60, 0.59, 0.56), vec3(0.14, 0.20, 0.34), vec3(0.45, 0.29, 0.10));
	const vec3 P[5] = vec3[5](vec3(0.035, 0.05, 0.09), vec3(0.025), vec3(0.16, 0.14, 0.11), vec3(0.07, 0.09, 0.14), vec3(0.20, 0.20, 0.21));
	const vec3 T[4] = vec3[4](vec3(0.56, 0.36, 0.26), vec3(0.60, 0.41, 0.31), vec3(0.34, 0.19, 0.12), vec3(0.14, 0.075, 0.05));
	const vec3 C[5] = vec3[5](vec3(0.045, 0.028, 0.018), vec3(0.015), vec3(0.16, 0.09, 0.04), vec3(0.30, 0.20, 0.10), vec3(0.34, 0.33, 0.32));
	if (zone < 0.5) { c = T[int(r3 * r3 * 3.99)]; ro = 0.55; float fa = step(0.03, lp.z); vec2 o = vec2(abs(lp.x) - 0.032, 0.0); }
	else if (zone < 1.5) { c = H[int(r * 7.99)]; c *= 1.0 - 0.35 * smoothstep(0.006, 0.002, abs(lp.x)) * step(0.0, lp.z); if (r2 > 0.8) c *= 0.75 + 0.5 * step(0.5, fract(lp.y * 14.0)); }
	else if (zone < 2.5) c = P[int(r2 * 4.99)];
	else if (zone < 3.5) { c = r3 > 0.6 ? vec3(0.55) : vec3(0.03, 0.025, 0.02); ro = 0.5; }
	else { c = C[int(r2 * 4.99)]; ro = 0.6; }
	ALBEDO = c * 1.45 + 0.012; ROUGHNESS = ro; SPECULAR = 0.3;
}
