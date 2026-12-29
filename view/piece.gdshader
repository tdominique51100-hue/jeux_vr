shader_type spatial;
// Matière mécanique : grain de fonderie, crasse dans les creux, chauffe, rouille, usinage.
uniform vec3 albedo : source_color = vec3(0.5);
uniform float metal = 0.5;
uniform float rough = 0.5;
uniform float grain = 6.0;
uniform float relief = 0.5;
uniform float dirt = 0.6;
uniform int kind = 0;   // 0 fonderie/plastique, 1 rouille, 2 inox chauffé, 3 ailettes de radiateur, 4 usiné tourné
uniform sampler2D nor_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D var_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler3D ao_tex : filter_linear, repeat_disable;
uniform vec3 ao_min;
uniform vec3 ao_inv;
uniform float ao_const = -1.0;
// fuites : jusqu'à six départs (position, quantité 0 à 1) ; genre 0 huile, 1 essence, 2 gazole charbonné, 3 liquide de refroidissement
uniform int stain_n = 0;
uniform vec4 stain_p[6];
uniform vec4 stain_k[6];   // genre, demi-largeur en x, demi-largeur en z, longueur de coulure
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }

vec3 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

// moyenne floue : grandes nuances sans grain
float soft(vec3 p, vec3 w) {
	return textureLod(var_tex, p.zy, 6.0).g * w.x + textureLod(var_tex, p.xz, 6.0).g * w.y + textureLod(var_tex, p.xy, 6.0).g * w.z;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 w = abs(n); w *= w; w *= w; w /= (w.x + w.y + w.z);
	vec3 p = lp * grain;
	vec2 tx = texture(nor_tex, p.zy).xy * 2.0 - 1.0;
	vec2 ty = texture(nor_tex, p.xz).xy * 2.0 - 1.0;
	vec2 tz = texture(nor_tex, p.xy).xy * 2.0 - 1.0;
	vec3 nn = normalize(n + relief * (vec3(0.0, tx.yx) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.xy, 0.0) * w.z));
	// la photo de plâtre a une moyenne de 0,77 et peu de contraste : on l'étale sur 0 à 1
	float big = clamp((tri(var_tex, lp * 1.7 + 0.37, w).g - 0.769) * 3.4 + 0.5, 0.0, 1.0);
	float fine = clamp((tri(var_tex, lp * 9.0, w).g - 0.769) * 3.0 + 0.5, 0.0, 1.0);
	float spots = smoothstep(0.35, 0.85, big * 0.65 + fine * 0.35);

	float ao = ao_const;
	if (ao < 0.0) ao = texture(ao_tex, (lp + n * 0.012 - ao_min) * ao_inv).r;
	float crev = 1.0 - ao;

	vec3 alb = albedo * mix(0.88 + 0.22 * spots, 1.0, metal * 0.6);
	float me = metal;
	float ro = clamp(rough * (0.92 + 0.16 * fine), 0.05, 1.0);
	if (kind == 1) {
		vec3 r = tri(rust_tex, lp * 4.0, w);
		alb *= mix(vec3(dot(r, vec3(0.4, 0.4, 0.2))), r, 0.55 + 0.25 * big) * 2.6;
	} else if (kind == 2) {
		// couleurs de revenu : paille, bronze, violet, bleu
		float h = clamp((soft(lp * 1.1 + 0.11, w) - 0.769) * 9.0 + 0.36 + 0.06 * (big - 0.5), 0.0, 1.0);
		vec3 t = mix(vec3(1.0), vec3(1.05, 0.84, 0.55), smoothstep(0.05, 0.35, h));
		t = mix(t, vec3(0.78, 0.58, 0.55), smoothstep(0.50, 0.70, h));
		t = mix(t, vec3(0.50, 0.60, 0.80), smoothstep(0.72, 0.92, h));
		alb *= t;
	} else if (kind == 3) {
		float row = abs(fract(lp.y / 0.0095) - 0.5) * 2.0;
		float tube = smoothstep(0.62, 0.70, row);
		float f = abs(fract(lp.z / 0.0024 + (fract(floor(lp.y / 0.0095) * 0.5) > 0.2 ? 0.5 : 0.0)) - 0.5) * 2.0;
		float fade = clamp(1.4 - fwidth(lp.z / 0.0024) * 2.0, 0.0, 1.0);
		float fin = mix(0.42, smoothstep(0.35, 0.75, f), fade);
		alb = mix(alb * mix(0.12, 1.0, fin), alb * 0.75, tube);
	} else if (kind == 4) {
		float r = length(lp.xz);
		float g = (texture(var_tex, vec2(r * 21.0, 0.3)).g - 0.769) * 3.0;
		vec3 radial = vec3(lp.x, 0.0, lp.z) / max(r, 1e-4);
		nn = normalize(n + radial * g * 0.55 * abs(n.y) + vec3(0.0, (texture(var_tex, vec2(lp.y * 40.0, 0.7)).g - 0.769) * 1.1 * (1.0 - abs(n.y)), 0.0));
	}
	// crasse : creux d'abord, puis taches ; poussière claire sur le dessus
	float d = clamp(dirt * (smoothstep(0.35, 1.0, crev) * 0.72 + spots * 0.22 * (0.25 + crev)), 0.0, 0.92);
	alb = mix(alb, vec3(0.030, 0.025, 0.020), d * 0.82);
	float dust = dirt * 0.10 * smoothstep(0.6, 1.0, n.y) * spots;
	alb = mix(alb, vec3(0.30, 0.27, 0.23), dust);
	float metal_out = me * (1.0 - d * 0.75) * (1.0 - dust * 2.0);
	float rough_out = mix(ro, 0.72, d * 0.8);
	for (int i = 0; i < stain_n; i++) {
		vec3 q = lp - stain_p[i].xyz;
		vec4 k = stain_k[i];
		float side = length(q.xz / k.yz);
		float drop = q.y < 0.0 ? -q.y / k.w : q.y / (0.022 + 0.03 * stain_p[i].w);
		// filets verticaux : bruit serré en travers, étiré en hauteur
		float run = (texture(var_tex, vec2(lp.x * 5.3 + lp.z * 4.1 + float(i) * 0.31, lp.y * 0.55)).g - 0.769) * 4.0;
		float m = stain_p[i].w * 1.9 - side * 0.95 - drop * 0.95 + run * (0.35 + 0.5 * clamp(drop, 0.0, 1.0)) + (fine - 0.5) * 0.35;
		float wet = smoothstep(0.0, 0.22, m) * step(0.01, stain_p[i].w);
		int g = int(k.x + 0.5);
		vec3 c = g == 0 ? vec3(0.013, 0.008, 0.004) : (g == 1 ? alb * vec3(0.55, 0.42, 0.22) : (g == 2 ? vec3(0.007, 0.006, 0.005) : vec3(0.50, 0.17, 0.24)));
		float o = g == 0 ? 0.90 : (g == 1 ? 0.85 : (g == 2 ? 0.96 : 0.50 + 0.35 * spots));
		float r = g == 0 ? 0.07 : (g == 1 ? 0.09 : (g == 2 ? mix(0.12, 0.75, smoothstep(0.25, 0.9, m)) : 0.55));
		alb = mix(alb, c, wet * o);
		metal_out *= 1.0 - wet * (g == 1 ? 0.35 : 0.95);
		rough_out = mix(rough_out, r, wet);
		nn = normalize(mix(nn, n, wet * (g == 2 || g == 3 ? 0.0 : 0.75)));
	}
	ALBEDO = alb * mix(0.72, 1.0, ao);
	METALLIC = metal_out;
	ROUGHNESS = rough_out;
	AO = mix(0.38, 1.0, ao);
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
}
