shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Pierre de Courville taillée de la cathédrale : appareil régulier, patine dorée au soleil, croûtes noires à l'abri, mousse sur les appuis.
uniform sampler2D pierre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tache : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler3D ombre : filter_linear, repeat_disable;      // matière autour de chaque point : serrée, large
uniform vec3 coin;
uniform vec3 taille = vec3(1.0);
uniform float wet = 0.0;
uniform float night = 0.0;
uniform vec3 soleil = vec3(0.0, 1.0, 0.0);
varying vec3 lp;
varying vec3 ln;
varying vec3 wp;
void vertex() { lp = VERTEX; ln = NORMAL; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	vec3 n = normalize(ln), a = abs(n); n *= FRONT_FACING ? 1.0 : -1.0;
	vec2 o1 = texture(ombre, (lp.xzy + n.xzy * 1.1 - coin) / taille).rg, o2 = texture(ombre, (lp.xzy + n.xzy * 4.5 - coin) / taille).rg;
	float ao = clamp(1.12 - 1.5 * o1.r, 0.12, 1.0) * clamp(1.10 - 2.0 * o2.g, 0.30, 1.0);
	vec2 u = a.y > 0.72 ? lp.xz : a.x > a.z ? vec2(lp.z, -lp.y) : vec2(lp.x, -lp.y);
	vec3 t = texture(pierre, u / 2.6).rgb; float l = dot(t, vec3(0.333)) / 0.28;
	// assises de 45 cm, blocs décalés, joints fins
	vec2 b = vec2(u.x / 0.95, u.y / 0.45); b.x += 0.5 * mod(floor(b.y), 2.0); vec2 f = abs(fract(b) - 0.5), w = fwidth(b) + 0.004; float vu = clamp(1.2 - 2.0 * max(w.x, w.y), 0.0, 1.0);
	float j = max(smoothstep(0.5 - 0.012 - w.x, 0.5 - 0.006, f.x), smoothstep(0.5 - 0.022 - w.y, 0.5 - 0.012, f.y)) * vu * step(a.y, 0.72);
	float ha = h2(floor(b)), g1 = texture(tache, u * 0.045).g, g2 = texture(tache, vec2(u.x * 0.35, u.y * 0.022)).g, g3 = texture(tache, u * 0.31).g;
	vec3 c = mix(vec3(0.44, 0.37, 0.265), vec3(0.53, 0.47, 0.365), ha * 0.6 + 0.4 * g1) * (0.62 + 0.38 * l) * (0.86 + 0.22 * g3);
	c *= 1.0 - 0.17 * j;
	float noir = smoothstep(0.52, 0.12, ao + 0.35 * (g1 - 0.5) + 0.25 * (g3 - 0.5)); c = mix(c, vec3(0.105, 0.095, 0.085) * (0.7 + 0.6 * g3), 0.60 * noir);                  // croûte noire
	c = mix(c, c * vec3(0.66, 0.66, 0.70), 0.75 * smoothstep(0.42, 0.68, texture(tache, u * 0.017 + 0.3).g));        // pierres grisées, reprises plus claires
	c = mix(c, c * 1.16, step(0.86, ha) * vu);
	c *= 1.0 - 0.45 * smoothstep(0.46, 0.68, g2) * step(a.y, 0.7);                                                                       // coulures
	c = mix(c, vec3(0.30, 0.30, 0.25) * (0.6 + 0.8 * g3), 0.55 * smoothstep(0.55, 0.95, n.y)); c = mix(c, c * vec3(0.72, 0.76, 0.66), smoothstep(3.0, 0.0, lp.y) * 0.6);      // dessus lichéneux, pied humide
	vec2 d = (texture(relief, u / 2.6).xy * 2.0 - 1.0) * 0.55 * (1.0 - j); vec3 tx = a.y > 0.72 || a.x <= a.z ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0), ty = a.y > 0.72 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
	vec3 v = normalize(NORMAL), q = (VIEW_MATRIX * MODEL_MATRIX * vec4(tx * d.x + ty * d.y, 0.0)).xyz; vec3 s = (VIEW_MATRIX * vec4(soleil, 0.0)).xyz; vec3 r = normalize(v + q); if (dot(v, s) < 0.05) r = normalize(r - s * max(dot(r, s), 0.0));
	NORMAL = r; ALBEDO = c * (1.0 - 0.38 * wet); ROUGHNESS = mix(0.90, 0.45, wet); SPECULAR = 0.28; AO = ao; AO_LIGHT_AFFECT = 0.35;
	// mise en lumière nocturne, du pied vers le ciel
	// projecteurs au sol tous les 9 m, rasants : les saillies s'éclairent par-dessous, les creux et les dessus restent noirs
	float ec = a.x > a.z ? lp.z : lp.x, fx = abs(fract(ec / 9.0) - 0.5) * 9.0, cone = exp(-pow(fx / (1.6 + 0.16 * max(lp.y, 0.0)), 2.0)); vec3 up = normalize(vec3(ln.x, 0.0, ln.z) + vec3(1e-4)) * 0.55 + vec3(0.0, -0.84, 0.0); float nl = clamp(dot(n, normalize(up)), 0.0, 1.0);
	float fl = (0.25 + 0.75 * cone) * smoothstep(-1.0, 5.0, lp.y) * mix(1.0, 0.16, smoothstep(8.0, 75.0, lp.y)); vec3 te = mix(vec3(1.0, 0.66, 0.34), vec3(0.95, 0.80, 0.62), smoothstep(44.0, 56.0, lp.y)); fl += 0.45 * smoothstep(52.0, 56.0, lp.y) * smoothstep(84.0, 54.0, lp.y);
	EMISSION = c * te * night * 0.95 * fl * nl * pow(ao, 1.6);
}
