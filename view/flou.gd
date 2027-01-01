class_name Flou
extends CompositorEffect
## Flou de mouvement : chaque pixel s'étale le long de son déplacement réel à l'écran, comme sur un capteur ouvert une demi-image.
const SRC := "#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D col;
layout(set = 0, binding = 1) uniform sampler2D vel;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image2D dst;
layout(push_constant) uniform P { vec2 size; float k; float copy; } p;
float noise(vec2 q) { return fract(52.9829189 * fract(dot(q, vec2(0.06711056, 0.00583715)))); }
void main() {
	ivec2 i = ivec2(gl_GlobalInvocationID.xy);
	if (i.x >= int(p.size.x) || i.y >= int(p.size.y)) return;
	vec2 uv = (vec2(i) + 0.5) / p.size;
	if (p.copy > 0.5) { imageStore(dst, i, textureLod(col, uv, 0.0)); return; }
	vec2 v = textureLod(vel, uv, 0.0).xy;
	if (v.x <= -0.99 || any(isnan(v))) v = vec2(0.0);
	v *= p.k;
	float px = length(v * p.size);
	float lim = p.size.y * 0.045;
	if (px > lim) v *= lim / px;
	vec4 c = textureLod(col, uv, 0.0);
	if (px > 0.8) {
		int n = 10;
		float j = noise(vec2(i)) - 0.5, w = 1.0;
		for (int s = 0; s < n; s++) {
			vec2 q = uv + v * ((float(s) + 0.5 + j) / float(n) - 0.5);
			vec2 vq = textureLod(vel, q, 0.0).xy;
			if (vq.x <= -0.99) vq = vec2(0.0);
			// un pixel immobile (la carrosserie suivie par la camera) ne bave pas sur la route
			float a = clamp(length(vq * p.k * p.size) / max(min(px, lim), 1.0) * 1.5, 0.0, 1.0);
			c += textureLod(col, q, 0.0) * a; w += a;
		}
		c /= w;
	}
	imageStore(dst, i, c);
}"
var amount := 0.55
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _lin: RID

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_make)

func _make() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null: return
	var s := RDShaderSource.new()
	s.source_compute = SRC
	var sp := _rd.shader_compile_spirv_from_source(s)
	if sp.compile_error_compute != "": push_error(sp.compile_error_compute); return
	_shader = _rd.shader_create_from_spirv(sp)
	_pipe = _rd.compute_pipeline_create(_shader)
	var st := RDSamplerState.new()
	st.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_lin = _rd.sampler_create(st)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		if _shader.is_valid(): _rd.free_rid(_shader)
		if _lin.is_valid(): _rd.free_rid(_lin)

func _pass(col: RID, vel: RID, dst: RID, size: Vector2i, copy: bool) -> void:
	var u := []
	for k in 3:
		var x := RDUniform.new()
		x.binding = k
		x.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE if k < 2 else RenderingDevice.UNIFORM_TYPE_IMAGE
		if k < 2: x.add_id(_lin)
		x.add_id([col, vel, dst][k])
		u.append(x)
	var l := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(l, _pipe)
	_rd.compute_list_bind_uniform_set(l, UniformSetCacheRD.get_cache(_shader, 0, u), 0)
	var pc := PackedFloat32Array([size.x, size.y, amount, 1.0 if copy else 0.0]).to_byte_array()
	_rd.compute_list_set_push_constant(l, pc, pc.size())
	_rd.compute_list_dispatch(l, (size.x + 7) / 8, (size.y + 7) / 8, 1)
	_rd.compute_list_end()

func _render_callback(_t: int, data: RenderData) -> void:
	if _rd == null or not _pipe.is_valid(): return
	var b := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if b == null: return
	var size := b.get_internal_size()
	if size.x < 8 or size.y < 8: return
	if not b.has_texture("flou", "tmp"):
		b.create_texture("flou", "tmp", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var tmp := b.get_texture("flou", "tmp")
	var col := b.get_color_layer(0)
	var vel := b.get_velocity_layer(0)
	if not vel.is_valid(): return
	_pass(col, vel, tmp, size, false)
	_pass(tmp, vel, col, size, true)
