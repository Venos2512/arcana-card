@tool
class_name ArcanaPost
extends CompositorEffect
## Hậu kỳ tự viết (compute shader) cho những thứ Environment của Godot không có sẵn:
## sóng xung kích méo hình, zoom blur xuyên tâm, tách màu, vignette, hạt phim.
## Gắn vào Camera3D.compositor (hoặc WorldEnvironment.compositor). Chỉ chạy trên Forward+/Mobile (RenderingDevice);
## bản Web (Compatibility) tự bỏ qua.
## Hiệu ứng ngắn (xung kích, giật màu) gọi qua impact() / pulse(); tick(delta) phải được gọi mỗi khung
## (node chủ tự gọi) để chúng tắt dần.

@export_group("Luôn bật")
@export_range(0.0, 0.02, 0.0005) var aberration := 0.002
@export_range(0.0, 1.0) var vignette := 0.35
@export_range(0.0, 0.8) var vignette_soft := 0.45
@export_range(0.0, 0.2, 0.005) var grain := 0.035

@export_group("Xung (thường do code điều khiển)")
@export var center := Vector2(0.5, 0.5)       ## UV màn hình, gốc trên-trái
@export_range(0.0, 1.0) var zoom_blur := 0.0
@export_range(0.0, 0.05, 0.001) var aberration_pulse := 0.0
@export_range(0.0, 2.0) var shock_radius := 0.0
@export_range(0.0, 0.2, 0.001) var shock_strength := 0.0
@export_range(0.005, 0.3) var shock_width := 0.06

const CTX := &"arcana_post"
const TEX := &"copy"

var _rd: RenderingDevice
var _sh_copy: RID
var _pl_copy: RID
var _sh_post: RID
var _pl_post: RID
var _sampler: RID

# trạng thái xung (luồng chính)
var _shock_t := -1.0
var _shock_dur := 0.6
var _shock_max_r := 0.6
var _shock_amp := 0.04
var _zoom_amp := 0.0
var _zoom_t := -1.0
var _zoom_dur := 0.4
var _ab_amp := 0.0
var _ab_t := -1.0
var _ab_dur := 0.4


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_rd = RenderingServer.get_rendering_device()
	if _rd:
		RenderingServer.call_on_render_thread(_init_compute)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for rid in [_sh_copy, _sh_post, _sampler]:
			if rid.is_valid():
				_rd.free_rid(rid)


func _init_compute() -> void:
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return
	var f1: RDShaderFile = load("res://view/post/arcana_post_copy.glsl")
	var f2: RDShaderFile = load("res://view/post/arcana_post.glsl")
	_sh_copy = _rd.shader_create_from_spirv(f1.get_spirv())
	_sh_post = _rd.shader_create_from_spirv(f2.get_spirv())
	if _sh_copy.is_valid():
		_pl_copy = _rd.compute_pipeline_create(_sh_copy)
	if _sh_post.is_valid():
		_pl_post = _rd.compute_pipeline_create(_sh_post)
	var ss := RDSamplerState.new()
	ss.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	ss.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_sampler = _rd.sampler_create(ss)


# ------------------------------------------------------------------ API cho hiệu ứng

## Sóng xung kích lan từ điểm màn hình `uv` (gốc trên-trái). strength theo chiều cao màn hình (~0.02..0.06).
func impact(uv: Vector2, strength: float = 0.04, max_radius: float = 0.7, duration: float = 0.6) -> void:
	center = uv
	_shock_t = 0.0
	_shock_amp = strength
	_shock_max_r = max_radius
	_shock_dur = duration


## Zoom blur + tách màu chớp nhoáng quanh `uv`.
func pulse(uv: Vector2, zoom: float = 0.5, ab: float = 0.012, duration: float = 0.35) -> void:
	center = uv
	_zoom_amp = zoom
	_zoom_t = 0.0
	_zoom_dur = duration
	_ab_amp = ab
	_ab_t = 0.0
	_ab_dur = duration * 1.3


## Gọi mỗi khung (delta không phụ thuộc time_scale nếu muốn slow-mo vẫn thấy xung).
func tick(delta: float) -> void:
	if _shock_t >= 0.0:
		_shock_t += delta
		var k := clampf(_shock_t / _shock_dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		shock_radius = lerpf(0.02, _shock_max_r, e)
		shock_strength = _shock_amp * (1.0 - k) * (1.0 - k)
		shock_width = lerpf(0.03, 0.12, e)
		if k >= 1.0:
			_shock_t = -1.0
			shock_strength = 0.0
	if _zoom_t >= 0.0:
		_zoom_t += delta
		var kz := clampf(_zoom_t / _zoom_dur, 0.0, 1.0)
		zoom_blur = _zoom_amp * (1.0 - kz) * (1.0 - kz)
		if kz >= 1.0:
			_zoom_t = -1.0
			zoom_blur = 0.0
	if _ab_t >= 0.0:
		_ab_t += delta
		var ka := clampf(_ab_t / _ab_dur, 0.0, 1.0)
		aberration_pulse = _ab_amp * (1.0 - ka)
		if ka >= 1.0:
			_ab_t = -1.0
			aberration_pulse = 0.0


## Tìm ArcanaPost đang gắn trên camera hoặc WorldEnvironment của viewport.
static func find(vp: Viewport) -> ArcanaPost:
	var cam := vp.get_camera_3d()
	if cam and cam.compositor:
		for e in cam.compositor.compositor_effects:
			if e is ArcanaPost:
				return e
	return null


# ------------------------------------------------------------------ render thread

func _render_callback(callback_type: int, render_data: RenderData) -> void:
	if not _rd or callback_type != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT:
		return
	if not _pl_copy.is_valid() or not _pl_post.is_valid():
		return
	var rsb := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not rsb:
		return
	var size := rsb.get_internal_size()
	if size.x == 0 or size.y == 0:
		return

	# texture tạm cùng cỡ buffer
	if rsb.has_texture(CTX, TEX):
		var fmt: RDTextureFormat = rsb.get_texture_format(CTX, TEX)
		if fmt.width != size.x or fmt.height != size.y:
			rsb.clear_context(CTX)
	if not rsb.has_texture(CTX, TEX):
		rsb.create_texture(CTX, TEX, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT,
			RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var copy_tex := rsb.get_texture(CTX, TEX)

	var gx := (size.x - 1) / 8 + 1
	var gy := (size.y - 1) / 8 + 1
	var pc_copy := PackedFloat32Array([size.x, size.y, 0.0, 0.0]).to_byte_array()
	var pc := PackedFloat32Array([
		size.x, size.y, center.x, center.y,
		Time.get_ticks_msec() / 1000.0, aberration + aberration_pulse, zoom_blur, shock_radius,
		shock_strength, shock_width, vignette, vignette_soft,
		grain, float(size.x) / float(size.y), 0.0, 0.0,
	]).to_byte_array()

	for view in rsb.get_view_count():
		var color := rsb.get_color_layer(view)

		var u_color := RDUniform.new()
		u_color.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_color.binding = 0
		u_color.add_id(color)
		var u_copy := RDUniform.new()
		u_copy.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_copy.binding = 0
		u_copy.add_id(copy_tex)
		var u_src := RDUniform.new()
		u_src.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u_src.binding = 0
		u_src.add_id(_sampler)
		u_src.add_id(copy_tex)

		# 1) màu -> texture tạm
		var cl := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(cl, _pl_copy)
		_rd.compute_list_bind_uniform_set(cl, UniformSetCacheRD.get_cache(_sh_copy, 0, [u_color]), 0)
		_rd.compute_list_bind_uniform_set(cl, UniformSetCacheRD.get_cache(_sh_copy, 1, [u_copy]), 1)
		_rd.compute_list_set_push_constant(cl, pc_copy, pc_copy.size())
		_rd.compute_list_dispatch(cl, gx, gy, 1)
		_rd.compute_list_end()

		# 2) texture tạm -> màu (có méo, blur, tách màu, vignette, hạt)
		cl = _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(cl, _pl_post)
		_rd.compute_list_bind_uniform_set(cl, UniformSetCacheRD.get_cache(_sh_post, 0, [u_color]), 0)
		_rd.compute_list_bind_uniform_set(cl, UniformSetCacheRD.get_cache(_sh_post, 1, [u_src]), 1)
		_rd.compute_list_set_push_constant(cl, pc, pc.size())
		_rd.compute_list_dispatch(cl, gx, gy, 1)
		_rd.compute_list_end()
