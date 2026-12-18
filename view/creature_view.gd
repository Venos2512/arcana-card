extends Node3D
## Hiển thị một sinh vật trên bàn. Mọi sinh vật đi qua lớp này:
##  - nếu có assets/models/<id>.glb thì dùng mô hình 3D (Y lên, hướng +Z, gốc ở giữa bàn chân, cao ~1.0);
##  - nếu chưa có thì dùng ảnh cắt rời làm bản phát triển (dự phòng).
## Chuyển động lớp trên: trồi lên, lao tới, giật lùi, tan biến, loé, độc, gân Huyết Độc, idle bằng vertex shader.
## Nếu glb có AnimationPlayer với clip idle/attack/hit/death/summon thì phát thêm.

const A = preload("res://view/art.gd")
const SHADER: Shader = preload("res://view/creature.gdshader")
const OUTLINE: Shader = preload("res://view/creature_outline.gdshader")
const MANIFEST := "res://assets/models/manifest.json"

static var _manifest: Dictionary = {}
static var _manifest_loaded := false

static func manifest() -> Dictionary:
	if not _manifest_loaded:
		_manifest_loaded = true
		if FileAccess.file_exists(MANIFEST):
			var j = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
			if j is Dictionary:
				_manifest = j
	return _manifest

const CUTOUT_HEIGHT := 1.2
const CUTOUT_MAX_W := 1.35
const TILT_DEG := 14.0

var cid := ""
var mutated := false
var side := 0
var tilt: Node3D
var body: Node3D           # nhóm để lao tới / giật
var model: Node3D
var anim: AnimationPlayer
var mats: Array = []
var base_mats: Array = []
var model_height := 1.0
var cutout := false
var shadow: MeshInstance3D
var smoke: GPUParticles3D
var phase := 0.0
var _venom := 0.0
var _poison := 0.0
var _pop := 1.0
var own_material := false      # mô hình có chất liệu riêng (huyetdoc, soi_dich): không phủ màu hiệu ứng lên thân
var lane_i := 0
var yaw_base := 0.0
var mirror_ok := false
var _outline_mats: Array = []
var _rim_on := false

func setup(creature_id: String, is_mutated: bool, side_i: int) -> void:
	cid = creature_id
	mutated = is_mutated
	side = side_i
	phase = randf() * 6.0
	body = Node3D.new()
	add_child(body)
	tilt = Node3D.new()
	body.add_child(tilt)
	shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.0)
	shadow.mesh = q
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = A.radial_tex("shadow", Color(0, 0, 0, 0.85), Color(0, 0, 0, 0), 1.0)
	sm.albedo_color = Color(1, 1, 1, 0.85)
	sm.disable_receive_shadows = true
	shadow.material_override = sm
	shadow.rotation_degrees = Vector3(-90, 0, 0)
	shadow.position = Vector3(0, 0.004, 0.04)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_load_visual()
	_make_smoke()

func _clear_visual() -> void:
	if model:
		model.queue_free()
		model = null
	mats.clear()
	base_mats.clear()
	_outline_mats.clear()
	_rim_on = false
	anim = null

func _load_visual() -> void:
	_clear_visual()
	var mid := cid + ("_huyetdoc" if mutated and A.has_model(cid + "_huyetdoc") else "")
	if A.has_model(mid):
		var ps := load(A.model_path(mid)) as PackedScene
		if ps != null:
			own_material = mid.ends_with("_huyetdoc") or cid == "plague_wolf"
			var aid: String = preload("res://core/defs.gd").asset_id(mid)
			yaw_base = float(manifest().get(aid, {}).get("hero_yaw_deg", 0.0))
			mirror_ok = bool(manifest().get(aid, {}).get("mirror_ok", false))
			_use_model(ps.instantiate())
			return
	own_material = false
	_use_cutout()

func _use_model(inst: Node3D) -> void:
	cutout = false
	model = Node3D.new()
	tilt.add_child(model)
	model.add_child(inst)
	var meshes: Array = []
	_collect(inst, meshes)
	var aabb := AABB()
	var first := true
	for mi in meshes:
		var xf := _rel_xform(mi, inst)
		var bb: AABB = xf * (mi as MeshInstance3D).get_aabb()
		if first:
			aabb = bb
			first = false
		else:
			aabb = aabb.merge(bb)
	model_height = maxf(aabb.size.y, 0.05)
	var s := 1.0
	if model_height > 2.5 or model_height < 0.3:
		s = 1.0 / model_height
	inst.scale = Vector3(s, s, s)
	model_height *= s
	for mi in meshes:
		var m := mi as MeshInstance3D
		var is_base := String(m.name).begins_with("Base")
		for i in m.get_surface_override_material_count():
			var src: Material = m.get_active_material(i)
			var sm := _convert(src)
			if is_base:
				sm.set_shader_parameter("lock_tint", 1.0)
				base_mats.append(sm)
			m.set_surface_override_material(i, sm)
	for n in inst.find_children("*", "AnimationPlayer", true, false):
		anim = n as AnimationPlayer
		break
	if anim and anim.has_animation("idle"):
		var a := anim.get_animation("idle")
		a.loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	_apply_common()
	_apply_yaw()

func _apply_yaw() -> void:
	if model == null or cutout:
		return
	# hướng về giữa bàn một chút, theo làn; góc lấy từ manifest (hero_yaw_deg)
	# góc "hero" lấy nguyên từ manifest; chỉ lật gương ở các làn bên phải khi mô hình cho phép (mirror_ok)
	var flip := mirror_ok and lane_i >= 2
	model.rotation_degrees.y = -yaw_base if flip else yaw_base
	model.scale = Vector3(-1.0 if flip else 1.0, 1.0, 1.0)

func set_lane(l: int) -> void:
	lane_i = l
	_apply_yaw()

func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)

func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _chan(c: int) -> Vector4:
	match c:
		0: return Vector4(1, 0, 0, 0)
		1: return Vector4(0, 1, 0, 0)
		2: return Vector4(0, 0, 1, 0)
		3: return Vector4(0, 0, 0, 1)
	return Vector4(0.333, 0.333, 0.333, 0)

func _convert(src: Material) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if src is BaseMaterial3D:
		var b := src as BaseMaterial3D
		m.set_shader_parameter("albedo_color", b.albedo_color)
		if b.albedo_texture:
			m.set_shader_parameter("albedo_tex", b.albedo_texture)
			m.set_shader_parameter("use_albedo_tex", true)
		else:
			m.set_shader_parameter("use_albedo_tex", false)
		m.set_shader_parameter("use_alpha", b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
		if b.normal_enabled and b.normal_texture:
			m.set_shader_parameter("normal_tex", b.normal_texture)
			m.set_shader_parameter("use_normal", true)
			m.set_shader_parameter("normal_scale", b.normal_scale)
		m.set_shader_parameter("roughness", b.roughness)
		if b.roughness_texture:
			m.set_shader_parameter("rough_tex", b.roughness_texture)
			m.set_shader_parameter("rough_ch", _chan(b.roughness_texture_channel))
			m.set_shader_parameter("use_rough_tex", true)
		m.set_shader_parameter("metallic", b.metallic)
		if b.metallic_texture:
			m.set_shader_parameter("metal_tex", b.metallic_texture)
			m.set_shader_parameter("metal_ch", _chan(b.metallic_texture_channel))
			m.set_shader_parameter("use_metal_tex", true)
		if b.ao_enabled and b.ao_texture:
			m.set_shader_parameter("ao_tex", b.ao_texture)
			m.set_shader_parameter("ao_ch", _chan(b.ao_texture_channel))
			m.set_shader_parameter("use_ao_tex", true)
		if b.emission_enabled:
			m.set_shader_parameter("emis_color", b.emission)
			m.set_shader_parameter("emis_energy", b.emission_energy_multiplier)
			if b.emission_texture:
				m.set_shader_parameter("emis_tex", b.emission_texture)
				m.set_shader_parameter("use_emis_tex", true)
		m.set_shader_parameter("uv_scale", Vector2(b.uv1_scale.x, b.uv1_scale.y))
	m.set_shader_parameter("base_glow", 0.30)
	mats.append(m)
	return m

func _use_cutout() -> void:
	cutout = true
	var tex := A.creature_tex(cid, mutated)
	var ts := tex.get_size()
	var h := CUTOUT_HEIGHT
	var w := h * ts.x / ts.y
	if w > CUTOUT_MAX_W:
		var k := CUTOUT_MAX_W / w
		w *= k
		h *= k
	model_height = h
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("use_albedo_tex", true)
	m.set_shader_parameter("use_alpha", true)
	m.set_shader_parameter("roughness", 0.9)
	m.set_shader_parameter("base_glow", 0.35)
	mats.append(m)
	mi.material_override = m
	model = Node3D.new()
	tilt.add_child(model)
	model.add_child(mi)
	tilt.rotation_degrees = Vector3(-TILT_DEG, 0, 0)
	_apply_common()

func _apply_common() -> void:
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("model_height", model_height)
		(m as ShaderMaterial).set_shader_parameter("phase", phase)
		var has_clip := anim != null and anim.has_animation("idle")
		var is_base: bool = m in base_mats
		(m as ShaderMaterial).set_shader_parameter("sway", 0.0 if (has_clip or is_base) else (0.02 if not cutout else 0.025))
		(m as ShaderMaterial).set_shader_parameter("breathe", 0.0 if (has_clip or is_base) else 0.015)
		(m as ShaderMaterial).set_shader_parameter("venom", _eff_venom(_venom))
		(m as ShaderMaterial).set_shader_parameter("poison", _poison)
	if shadow:
		var q := shadow.mesh as QuadMesh
		q.size = Vector2(maxf(0.9, model_height * 0.85), 0.75)

func _make_smoke() -> void:
	smoke = GPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 1.3
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.emitting = false
	smoke.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.38, 0.02, 0.28)
	pm.direction = Vector3(0, 1, 0.2)
	pm.spread = 55.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.3, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.4
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(0.9, 0.55, 0.25, 0.0))
	g.add_point(0.12, Color(0.85, 0.5, 0.25, 0.65))
	g.add_point(0.5, Color(0.3, 0.28, 0.3, 0.35))
	g.set_color(g.get_point_count() - 1, Color(0.2, 0.2, 0.22, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	smoke.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = A.radial_tex("smoke", Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	qm.disable_receive_shadows = true
	q.material = qm
	smoke.draw_pass_1 = q
	smoke.position = Vector3(0, 0.05, 0)
	add_child(smoke)

# ------------------------------------------------------------------ điều khiển

func set_param(name: String, v) -> void:
	for m in mats:
		if m in base_mats and name in ["venom", "poison", "flash", "rim", "stun"]:
			continue
		(m as ShaderMaterial).set_shader_parameter(name, v)

func set_rise(v: float) -> void:
	set_param("rise", v)

func set_dissolve(v: float) -> void:
	set_param("dissolve", v)

func set_flash(v: float) -> void:
	set_param("flash", v)

func _eff_venom(v: float) -> float:
	if not cutout:
		return 0.0          # mô hình 3D giữ nguyên chất liệu gốc ở trạng thái cuối
	return v * 0.3

func set_venom_amount(v: float) -> void:
	_venom = v
	set_param("venom", _eff_venom(v))

## Năng lượng đỏ/lục chỉ trong đoạn biến đổi, rồi tắt để lộ chất liệu riêng của mô hình.
func venom_pulse(dur: float = 1.6) -> void:
	var tw := create_tween()
	tw.tween_method(func(x: float): set_param("venom", x), 0.0, 1.0, dur * 0.35)
	tw.tween_method(func(x: float): set_param("venom", x), 1.0, _eff_venom(_venom), dur * 0.65)

func set_poison_amount(v: float) -> void:
	_poison = v
	set_param("poison", v)

func set_pop(v: float) -> void:
	_pop = v
	body.scale = Vector3(v, v, v)

func set_rim(c: Color, amount: float) -> void:
	set_param("rim_color", c)
	set_param("rim", amount)
	if cutout:
		return
	var on := amount > 0.01
	if on:
		if _outline_mats.is_empty():
			for m in mats:
				if m in base_mats:
					continue
				var om := ShaderMaterial.new()
				om.shader = OUTLINE
				(m as ShaderMaterial).next_pass = om
				_outline_mats.append(om)
		for om in _outline_mats:
			(om as ShaderMaterial).set_shader_parameter("col", Color(c.r, c.g, c.b, 1.0))
			(om as ShaderMaterial).set_shader_parameter("width", 0.011)
	elif not _outline_mats.is_empty():
		for m in mats:
			(m as ShaderMaterial).next_pass = null
		_outline_mats.clear()

func set_stunned(on: bool) -> void:
	set_param("stun", 1.0 if on else 0.0)

func set_venom(on: bool, animate: bool = true) -> void:
	if not animate:
		set_venom_amount(1.0 if on else 0.0)
		return
	if own_material and on:
		_venom = 1.0
		venom_pulse()
		return
	var tw := create_tween()
	tw.tween_method(set_venom_amount, _venom, 1.0 if on else 0.0, 0.8)

func set_poisoned(on: bool) -> void:
	var tw := create_tween()
	tw.tween_method(set_poison_amount, _poison, 1.0 if on else 0.0, 0.4)

func play_clip(clip: String) -> float:
	if anim and anim.has_animation(clip):
		var a := anim.get_animation(clip)
		a.loop_mode = Animation.LOOP_NONE
		anim.play(clip)
		return a.length
	return 0.0

func back_to_idle() -> void:
	if anim and anim.has_animation("idle"):
		anim.play("idle")

## Trồi lên khỏi thẻ. Trả về Tween (có thể await tw.finished).
func emerge(dur: float) -> Tween:
	set_rise(0.0)
	visible = true
	smoke.restart()
	smoke.emitting = true
	play_clip("summon")
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(set_rise, 0.0, 1.1, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	body.position.y = -0.35
	tw.tween_property(body, "position:y", 0.0, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func(): set_rise(1.2); back_to_idle())
	return tw

func lunge(target: Vector3, dur: float) -> Tween:
	var dir := (target - global_position)
	dir.y = 0.0
	var amt := minf(dir.length() * 0.62, 1.5)
	var d := dir.normalized() * amt if dir.length() > 0.01 else Vector3(0, 0, -1) * 0.8
	var local := global_transform.basis.inverse() * d
	play_clip("attack")
	var tw := create_tween()
	tw.tween_property(body, "position", Vector3(0, 0.08, 0) + local * -0.12, dur * 0.25).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "position", Vector3(0, 0.18, 0) + local, dur * 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_property(body, "position", Vector3.ZERO, dur * 0.47).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tw

func recoil(from_dir: Vector3, dur: float = 0.3) -> Tween:
	var local := global_transform.basis.inverse() * from_dir.normalized() * 0.22
	play_clip("hit")
	var tw := create_tween()
	tw.tween_property(body, "position", local, dur * 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "position", Vector3.ZERO, dur * 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	return tw

func hit_flash(col: Color = Color(1, 1, 1), dur: float = 0.28) -> Tween:
	set_param("flash_color", col)
	var tw := create_tween()
	tw.tween_method(set_flash, 1.0, 0.0, dur)
	return tw

func dissolve_out(dur: float, col: Color = Color(0.9, 0.05, 0.03)) -> Tween:
	set_param("dissolve_color", col)
	play_clip("death")
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(set_dissolve, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "position:y", 0.25, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(shadow, "transparency", 1.0, dur)
	return tw

func shake(dur: float, amount: float) -> Tween:
	var tw := create_tween()
	var n := int(dur / 0.04)
	for i in n:
		tw.tween_property(body, "position", Vector3(randf_range(-amount, amount), randf_range(0, amount * 0.6), randf_range(-amount, amount)) * (1.0 - float(i) / n * 0.3), 0.04)
	tw.tween_property(body, "position", Vector3.ZERO, 0.06)
	return tw

## Đổi dạng (đột biến: biến thể nghệ thuật; tiến hoá: mô hình khác). Giữ vị trí, trồi lại phần thay đổi.
func change_form(new_id: String, new_mutated: bool) -> void:
	var v := _venom
	var p := _poison
	cid = new_id
	mutated = new_mutated
	_load_visual()
	set_venom_amount(v)
	set_poison_amount(p)
	if not A.has_variant(new_id) and not A.has_model(new_id + "_huyetdoc") and new_mutated:
		set_venom_amount(1.0)

func burst_smoke() -> void:
	smoke.restart()
	smoke.emitting = true

## Điểm cố định để gắn bảng chỉ số / nhắm tới: đỉnh đầu sinh vật ở toạ độ thế giới.
func head_point() -> Vector3:
	return global_position + Vector3(0, model_height * 0.95 * _pop, -0.1)

func mid_point() -> Vector3:
	return global_position + Vector3(0, model_height * 0.5, 0)

func screen_poly(cam: Camera3D) -> PackedVector2Array:
	var w := 0.5
	var pts := PackedVector2Array()
	for p in [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, model_height, -0.1), Vector3(-w, model_height, -0.1)]:
		var wp: Vector3 = global_transform * p
		if cam.is_position_behind(wp):
			return PackedVector2Array()
		pts.append(cam.unproject_position(wp))
	return pts
