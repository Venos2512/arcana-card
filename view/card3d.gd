extends Node3D
## Thẻ bài 3D: có độ dày, mặt trước dựng từ CardFace trong SubViewport, mặt sau card_back.

const A = preload("res://view/art.gd")
const CardFace = preload("res://view/card_face.gd")

const W := 0.95
const L := 1.425
const T := 0.035

var info := {}
var face: Control
var vp: SubViewport
var _px := 512.0
var _fm: StandardMaterial3D
var _key := ""
## Mỗi mặt thẻ khác nhau chỉ dựng một lần rồi lưu thành texture dùng chung; SubViewport được giải phóng ngay sau đó.
static var _face_cache := {}
static var _face_order: Array = []
var front: MeshInstance3D
var glow: MeshInstance3D
var body: MeshInstance3D
var glow_mat: StandardMaterial3D
var _glow_color := Color(0, 0, 0, 0)
var show_back := false
var key := ""             # định danh ngoài (cid / uid) để tra cứu

func _init(face_px: float = 512.0) -> void:
	_px = face_px

	body = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W - 0.045, T, L - 0.045)
	body.mesh = bm
	var em := A.plain_mat(Color(0.20, 0.13, 0.08), 0.9)
	em.albedo_texture = A.noise_tex("paper", 0.05, false, 256, 4, 21)
	body.material_override = em
	add_child(body)

	front = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(W, L)
	front.mesh = q
	front.rotation_degrees = Vector3(-90, 0, 0)
	front.position = Vector3(0, T * 0.5 + 0.0012, 0)
	var fm := StandardMaterial3D.new()
	fm.emission_enabled = true
	fm.emission_energy_multiplier = 0.42
	fm.roughness = 0.55
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.5
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	fm.cull_mode = BaseMaterial3D.CULL_BACK
	front.material_override = fm
	_fm = fm
	add_child(front)

	var back := MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(W, L)
	back.mesh = q2
	back.rotation_degrees = Vector3(90, 0, 0)
	back.position = Vector3(0, -T * 0.5 - 0.0012, 0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_texture = A.card_back_tex()
	bmat.roughness = 0.7
	bmat.emission_enabled = true
	bmat.emission_texture = A.card_back_tex()
	bmat.emission_energy_multiplier = 0.3
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	bmat.alpha_scissor_threshold = 0.5
	back.material_override = bmat
	add_child(back)

	glow = MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(W + 0.22, L + 0.22)
	glow.mesh = gq
	glow.rotation_degrees = Vector3(-90, 0, 0)
	glow.position = Vector3(0, -T * 0.5 - 0.003, 0)
	glow_mat = StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_texture = A.radial_tex("glow", Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0))
	glow_mat.albedo_color = Color(0, 0, 0, 0)
	glow_mat.disable_receive_shadows = true
	glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.material_override = glow_mat
	glow.visible = false
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)

func set_info(i: Dictionary) -> void:
	info = i
	_render_face()

func refresh() -> void:
	_render_face()

func _apply_tex(t: Texture2D) -> void:
	_fm.albedo_texture = t
	_fm.emission_texture = t

func _render_face() -> void:
	var key := "%d|%s" % [int(_px), str(info)]
	_key = key
	if _face_cache.has(key):
		_apply_tex(_face_cache[key])
		return
	if vp == null:
		vp = SubViewport.new()
		vp.size = Vector2i(int(_px), int(_px * 1.5))
		vp.transparent_bg = true
		vp.disable_3d = true
		add_child(vp)
		face = CardFace.new(_px)
		vp.add_child(face)
	face.set_info(info)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_apply_tex(vp.get_texture())
	_bake(key)

func _bake(key: String) -> void:
	var my_vp := vp
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(my_vp) or _key != key:
		return       # đã đổi nội dung trong lúc chờ: lần dựng mới sẽ tự lưu
	var img := my_vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_face_cache[key] = t
	_face_order.append(key)
	while _face_order.size() > 40:
		_face_cache.erase(_face_order.pop_front())     # giới hạn bộ nhớ: bỏ mặt thẻ cũ nhất
	if _key == key:
		_apply_tex(t)
		_fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if vp == my_vp:
		vp = null
		face = null
	my_vp.queue_free()

func set_glow(c: Color) -> void:
	_glow_color = c
	glow.visible = c.a > 0.01
	glow_mat.albedo_color = c

## Làm tối thẻ không đủ điều kiện chơi.
func set_dim(on: bool) -> void:
	var fm := front.material_override as StandardMaterial3D
	fm.albedo_color = Color(0.5, 0.5, 0.56) if on else Color(1, 1, 1)
	fm.emission_energy_multiplier = 0.15 if on else 0.42

func set_flat_color(c: Color) -> void:
	body.material_override.albedo_color = c

## Bốn góc mặt trên ở toạ độ thế giới (trái-trên, phải-trên, phải-dưới, trái-dưới theo trục thẻ).
func world_corners() -> Array:
	var out: Array = []
	var hy := T * 0.5
	for p in [Vector3(-W / 2, hy, -L / 2), Vector3(W / 2, hy, -L / 2), Vector3(W / 2, hy, L / 2), Vector3(-W / 2, hy, L / 2)]:
		out.append(global_transform * p)
	return out

func screen_poly(cam: Camera3D) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in world_corners():
		if cam.is_position_behind(p):
			return PackedVector2Array()
		pts.append(cam.unproject_position(p))
	return pts

func reset_fade() -> void:
	for c in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).transparency = 0.0
