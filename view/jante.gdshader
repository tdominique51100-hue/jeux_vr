shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Peinture de jante posée par-dessus la matière d'origine : le pneu, au-delà du rayon, reste intact.
uniform vec3 tint : source_color = vec3(1.0);
uniform float radius = 0.2;
varying vec2 q;
void vertex() { q = VERTEX.xy; }
void fragment() {
	ALBEDO = tint;
	METALLIC = 0.55;
	ROUGHNESS = 0.3;
	ALPHA = 0.88 * (1.0 - smoothstep(radius * 0.97, radius, length(q)));
}
