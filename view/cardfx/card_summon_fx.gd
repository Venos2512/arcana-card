class_name CardSummonFx
extends Node3D
## "Quái nhảy ra khỏi thẻ": tụ lực -> mở cổng -> bùng nổ -> chui qua ô cửa sổ -> nhảy vòng cung có bóng mờ
## -> đáp đất, trong lúc thẻ cháy rụi.
## Sprite quái chính là lớp mid của thẻ (cùng canvas, đặt trên mặt phẳng z = -MID_DEPTH sau mặt thẻ), nên lúc
## chuyển giao nó khớp với tranh parallax từng điểm ảnh.
## Dùng: CardSummonFx.play(card, điểm_đáp, camera, chiều_cao, post, func(mon): ...)

const A = preload("res://view/cardfx/cardfx_art.gd")
const SPRITE_SHADER := preload("res://view/cardfx/fx_sprite.gdshader")
const GHOST_SHADER := preload("res://view/cardfx/fx_sprite_add.gdshader")
const RING_SHADER := preload("res://view/cardfx/fx_ring.gdshader")

const TEAL := Color(0.31, 0.88, 0.69)
const CRIMSON := Color(0.55, 0.08, 0.1)

signal landed(monster: Node3D)
signal finished

var card: ParallaxCard
var cam: Camera3D
var ground := Vector3.ZERO
var land_height := 1.25
var post: ArcanaPost           ## có thể null (bản Web / không gắn compositor)
var shake := Callable()        ## func(amp: float, dur: float)

var monster: Node3D            ## gốc quái: tâm khung alpha
var _mon_mesh: MeshInstance3D
var _mon_mat: ShaderMaterial
var _bounds := Rect2(0.25, 0.25, 0.5, 0.5)   ## khung alpha của quái trong canvas mid (UV, gốc trên-trái)
var _light: OmniLight3D
var done := false

static var _feather: Texture2D


static func play(p_card: ParallaxCard, p_ground: Vector3, p_cam: Camera3D, p_height: float = 1.25,
		p_post: ArcanaPost = null, p_shake: Callable = Callable()) -> CardSummonFx:
	var fx := CardSummonFx.new()
	fx.name = "CardSummonFx"
	fx.card = p_card
	fx.cam = p_cam
	fx.ground = p_ground
	fx.land_height = p_height
	fx.post = p_post
	fx.shake = p_shake
	p_card.get_parent().add_child(fx)
	fx._run()
	return fx


# ------------------------------------------------------------------ chuỗi

func _run() -> void:
	var face := card.face
	var win := card.window_rect_local()
	var wc := Vector3((win.x + win.z) * 0.5, (win.y + win.w) * 0.5, 0.0)
	card.floating = false

	_light = OmniLight3D.new()
	_light.light_color = TEAL
	_light.omni_range = 3.5
	_light.light_energy = 0.0
	add_child(_light)

	var motes := _motes()
	motes.global_position = face.to_global(wc + Vector3(0, 0, 0.05))
	motes.emitting = true

	# ---- A: tụ lực — thẻ nhấc lên, tiến về camera, ngả ra sau
	var lift_from := card.lift.position
	var lift_to := lift_from + Vector3(0, 0.08, 0.22)
	await _tween(0.42, func(t: float) -> void:
		var e := _out_cubic(t)
		card.lift.position = lift_from.lerp(lift_to, e)
		card.lift.rotation_degrees = Vector3(-9.0 * e, 0, 0)
		card.lift.scale = Vector3.ONE * (1.0 + 0.06 * e)
		card.set_param(&"charge", t)
		_light.global_position = face.to_global(wc + Vector3(0, 0, 0.25))
		_light.light_energy = 1.5 * t
		motes.global_position = face.to_global(wc + Vector3(0, 0, 0.05)))

	# ---- B: mở cổng, thẻ rung
	var base := card.lift.position
	await _tween(0.38, func(t: float) -> void:
		card.set_param(&"portal", _out_back(t))
		var amp := 0.004 + 0.01 * t
		card.lift.position = base + Vector3(_noise(31.0, 0.0) * amp, _noise(37.0, 5.0) * amp, 0)
		card.lift.rotation_degrees = Vector3(-9.0, 0, _noise(23.0, 9.0) * 1.5 * t)
		_light.global_position = face.to_global(wc + Vector3(0, 0, 0.25))
		_light.light_energy = 1.5 + 2.5 * t)
	card.lift.position = base
	motes.emitting = false

	# ---- C: bùng nổ — đổi lớp mid sang sprite trên cùng mặt phẳng
	var has_mon := card.mid_tex != null
	if has_mon:
		_spawn_monster()
	card.set_param(&"mid_hide", 1.0)
	var burst_pos := face.to_global(wc + Vector3(0, 0, 0.02))
	_burst(burst_pos, face.global_basis)
	_shake(0.05, 0.3)
	if post:
		var suv := _screen_uv(burst_pos)
		post.impact(suv, 0.035, 0.55, 0.55)
		post.pulse(suv, 0.45, 0.01, 0.3)
	_tween(0.5, func(t: float) -> void: _light.light_energy = lerpf(6.0, 2.0, _out_cubic(t)))

	if not has_mon:
		await _burn_card()
		done = true
		finished.emit()
		return

	# ---- D: chui ra qua ô cửa sổ, thẻ giật lùi
	var start_l := face.to_local(monster.global_position)
	var out_l := Vector3(start_l.x * 0.6, start_l.y + 0.05, 0.38)
	var recoil := card.lift.position
	var base_scale := monster.scale.x
	_tween(0.45, func(t: float) -> void: card.lift.position = recoil + Vector3(0, 0, -0.08) * sin(t * PI))
	await _tween(0.3, func(t: float) -> void:
		var e := _in_out_cubic(t)
		monster.global_position = face.to_global(start_l.lerp(out_l, e))
		monster.global_basis = face.global_basis.orthonormalized()
		var st := sin(t * PI)
		var s := base_scale * (1.0 + 0.25 * e)
		monster.scale = Vector3((1.0 - 0.08 * st) * s, (1.0 + 0.12 * st) * s, 1.0)
		_update_contain(1.0)
		_mon_mat.set_shader_parameter("flash", _c3(TEAL) * lerpf(0.8, 0.08, t)))

	# ---- E: nhảy xuống sàn; thẻ cháy phía sau
	_burn_card()
	var p0 := monster.global_position
	var can := card.mid_canvas_local()
	var land_scale := land_height / maxf(0.01, _bounds.size.y * can.size.y)
	var land := ground + Vector3.UP * (land_height * 0.5)
	var ctrl := p0.lerp(land, 0.45) + Vector3.UP * 0.85
	var q0 := monster.global_basis.orthonormalized().get_rotation_quaternion()
	var q_cam := _face_cam_quat()
	var s0 := monster.scale.y
	var trail := _trail()
	var shadow := _blob()
	var ghost_t := [0.0]
	await _tween(0.52, func(t: float) -> void:
		var e := _in_out_sine(t)
		monster.global_position = _bezier(p0, ctrl, land, e)
		monster.global_basis = Basis(q0.slerp(q_cam, _out_cubic(minf(1.0, t * 1.6))))
		var v := absf(cos(e * PI))
		var s := lerpf(s0, land_scale, _in_out_sine(t))
		monster.scale = Vector3((1.0 - 0.1 * v) * s, (1.0 + 0.16 * v) * s, 1.0)
		_update_contain(clampf(1.0 - t * 4.0, 0.0, 1.0))
		_mon_mat.set_shader_parameter("flash", _c3(TEAL) * lerpf(0.08, 0.0, t))
		trail.global_position = monster.global_position
		ghost_t[0] += get_process_delta_time()
		if ghost_t[0] > 0.06:
			ghost_t[0] = 0.0
			_ghost()
		var h := clampf((monster.global_position.y - ground.y) / 2.0, 0.0, 1.0)
		shadow.global_position = ground + Vector3.UP * 0.004
		shadow.scale = Vector3.ONE * land_height * lerpf(1.1, 0.4, h)
		(shadow.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.6, 0.1, h))
	trail.emitting = false
	_mon_mat.set_shader_parameter("contain", 0.0)

	# ---- F: đáp đất
	_impact(ground)
	_shake(0.09, 0.35)
	if post:
		var guv := _screen_uv(ground)
		post.impact(guv, 0.05, 0.8, 0.65)
		post.pulse(guv, 0.6, 0.014, 0.35)
	landed.emit(monster)
	_light.global_position = ground + Vector3.UP * 0.4 + (cam.global_position - ground).normalized() * 0.4
	_tween(0.6, func(t: float) -> void: _light.light_energy = lerpf(4.0, 0.0, _out_cubic(t)))
	await _tween(0.55, func(t: float) -> void:
		var k := _elastic_out(t)
		var sy := lerpf(0.7, 1.0, k)
		monster.scale = Vector3(lerpf(1.3, 1.0, k), sy, 1.0) * land_scale
		monster.scale.z = 1.0
		monster.global_position = land + Vector3.DOWN * (land_height * 0.5 * (1.0 - sy))
		_mon_mat.set_shader_parameter("rim", lerpf(0.3, 0.12, t))
		_mon_mat.set_shader_parameter("flash", _c3(TEAL) * lerpf(0.15, 0.0, t)))

	done = true
	finished.emit()
	# thở nhẹ cho tới khi chủ xoá node
	var t0 := 0.0
	while is_inside_tree():
		t0 += get_process_delta_time()
		var br := sin(t0 * 2.2)
		var sy2 := 1.0 + 0.018 * br
		monster.global_basis = Basis(_face_cam_quat())
		monster.scale = Vector3((1.0 - 0.012 * br) * land_scale, sy2 * land_scale, 1.0)
		monster.global_position = land + Vector3.DOWN * (land_height * 0.5 * (1.0 - sy2))
		await get_tree().process_frame


func _burn_card() -> void:
	card.edge.visible = false
	var embers := _embers(card.W)
	card.face.add_child(embers)
	embers.emitting = true
	await _tween(0.95, func(t: float) -> void:
		card.set_param(&"burn", t)
		card.set_param(&"portal", lerpf(1.0, 0.0, _out_cubic(minf(1.0, t * 2.0))))
		card.set_param(&"charge", 1.0 - t)
		embers.position = Vector3(0, lerpf(-card.L * 0.5, card.L * 0.5, t), 0.01))
	embers.emitting = false
	card.face.visible = false


# ------------------------------------------------------------------ sprite quái

func _spawn_monster() -> void:
	var face := card.face
	var tex := card.mid_tex
	_bounds = _alpha_bounds(tex)
	var can := card.mid_canvas_local()          # gốc dưới-trái, Y lên
	# tâm khung alpha (UV gốc trên-trái) -> toạ độ mặt thẻ
	var cu := _bounds.get_center()
	var centre := Vector3(can.position.x + cu.x * can.size.x, can.end.y - cu.y * can.size.y, -ParallaxCard.MID_DEPTH)

	monster = Node3D.new()
	monster.name = "Monster"
	add_child(monster)
	monster.global_position = face.to_global(centre)
	monster.global_basis = face.global_basis.orthonormalized()
	monster.scale = Vector3.ONE * face.global_basis.get_scale().x
	monster.scale.z = 1.0

	_mon_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = can.size
	q.center_offset = Vector3(can.get_center().x - centre.x, can.get_center().y - centre.y, 0)
	_mon_mesh.mesh = q
	_mon_mat = ShaderMaterial.new()
	_mon_mat.shader = SPRITE_SHADER
	_mon_mat.set_shader_parameter("base_map", tex)
	_mon_mat.set_shader_parameter("flash", _c3(TEAL) * 0.8)
	_mon_mat.set_shader_parameter("rim_color", _c3(TEAL) * 1.4)
	_mon_mat.set_shader_parameter("rim", 0.3)
	_mon_mat.render_priority = 1
	_mon_mesh.material_override = _mon_mat
	_mon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monster.add_child(_mon_mesh)
	_update_contain(1.0)


func _update_contain(contain: float) -> void:
	_mon_mat.set_shader_parameter("card_w2o", Projection(card.face.global_transform.affine_inverse()))
	_mon_mat.set_shader_parameter("win_rect", card.window_rect_local())
	_mon_mat.set_shader_parameter("contain", contain)


func _ghost() -> void:
	var m := ShaderMaterial.new()
	m.shader = GHOST_SHADER
	m.set_shader_parameter("base_map", card.mid_tex)
	m.set_shader_parameter("base_color", Color(0.35, 1.0, 0.8, 0.12))
	m.set_shader_parameter("flash", _c3(TEAL) * 0.05)
	m.set_shader_parameter("rim_color", _c3(TEAL) * 2.0)
	m.set_shader_parameter("rim", 0.5)
	var g := MeshInstance3D.new()
	g.mesh = _mon_mesh.mesh
	g.material_override = m
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	g.global_transform = _mon_mesh.global_transform
	_tween(0.32, func(t: float) -> void:
		m.set_shader_parameter("dissolve", t)
		m.set_shader_parameter("base_color", Color(0.35, 1.0, 0.8, 0.12 * (1.0 - t)))
		if t >= 1.0:
			g.queue_free())


static func _alpha_bounds(tex: Texture2D) -> Rect2:
	var img := tex.get_image()
	if img == null:
		return Rect2(0.25, 0.25, 0.5, 0.5)
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.resize(128, 128, Image.INTERPOLATE_BILINEAR)
	var x0 := 128
	var y0 := 128
	var x1 := -1
	var y1 := -1
	for y in 128:
		for x in 128:
			if img.get_pixel(x, y).a < 0.24:
				continue
			x0 = mini(x0, x)
			y0 = mini(y0, y)
			x1 = maxi(x1, x)
			y1 = maxi(y1, y)
	if x1 < 0:
		return Rect2(0.25, 0.25, 0.5, 0.5)
	return Rect2(x0 / 128.0, y0 / 128.0, (x1 + 1 - x0) / 128.0, (y1 + 1 - y0) / 128.0)


# ------------------------------------------------------------------ bùng nổ

func _burst(pos: Vector3, basis: Basis) -> void:
	var b := basis.orthonormalized()
	var out := b.z
	_ring(pos, b, _c3(TEAL) * 1.8, 0.06, 0.5, 0.05, 0.25, 2.8, 0.45, 0.0)
	_ring(pos + out * 0.01, b, _c3(TEAL) * 1.2, 0.03, 0.3, 0.02, 0.2, 2.0, 0.4, 0.08)
	_ring(pos + out * 0.02, b, _c3(TEAL) * 0.9, 0.15, 0.0, 0.35, 0.4, 1.4, 0.3, 0.0)
	_sparks(pos, out, 70)
	_feathers(pos, out, 26)


func _impact(g: Vector3) -> void:
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	_ring(g + Vector3.UP * 0.01, flat, _c3(TEAL) * 1.8, 0.05, 0.6, 0.03, 0.3, 3.0, 0.55, 0.0)
	_ring(g + Vector3.UP * 0.012, flat, _c3(TEAL) * 0.7, 0.2, 0.0, 0.5, 0.6, 1.6, 0.6, 0.0)
	_dust(g + Vector3.UP * 0.05, 28)
	_sparks(g + Vector3.UP * 0.05, Vector3.UP, 40)


func _ring(pos: Vector3, basis: Basis, col: Vector3, width: float, brk: float, fill: float,
		s0: float, s1: float, dur: float, delay: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("break_up", brk)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("spin", randf() * TAU)
	m.set_shader_parameter("alpha", 0.0)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(basis, pos)
	mi.scale = Vector3.ONE * 0.001
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	await _tween(dur, func(t: float) -> void:
		var e := _out_cubic(t)
		mi.scale = Vector3.ONE * lerpf(s0, s1, e)
		m.set_shader_parameter("radius", lerpf(0.2, 0.42, e))
		m.set_shader_parameter("alpha", (1.0 - t) * (1.0 - t)))
	mi.queue_free()


func _blob() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = A.radial_tex("fx_blob", Color(0, 0, 0, 1), Color(0, 0, 0, 0))
	m.albedo_color = Color(1, 1, 1, 0.5)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# ------------------------------------------------------------------ hạt

## size: cỡ quad (m); scale_min/max của pm là hệ số nhân tương đối quanh 1.
func _particles(amount: int, life: float, mat: StandardMaterial3D, pm: ParticleProcessMaterial, size: float, one_shot := true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(1, amount)
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if one_shot:
		get_tree().create_timer(life + 0.6, false).timeout.connect(p.queue_free)
	return p


func _add_mat(col: Color, tex_key := "fx_dot") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.albedo_texture = A.radial_tex(tex_key, Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	return m


static func _ramp(a: Color, b: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.08, 0.6, 1.0])
	g.colors = PackedColorArray([Color(a, 0.0), Color(a, 1.0), a.lerp(b, 0.6) * Color(1, 1, 1, 0.8), Color(b, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _shrink() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _sparks(pos: Vector3, dir: Vector3, n: int) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.FORWARD
	pm.spread = 70.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 5.5
	pm.gravity = Vector3(0, -5.9, 0)
	pm.damping_min = 2.5
	pm.damping_max = 4.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.scale_curve = _shrink()
	pm.color_ramp = _ramp(Color.WHITE, Color(0.3, 1.0, 0.8))
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	var p := _particles(n, 0.8, _add_mat(Color(1.6, 3.2, 2.6)), pm, 0.035)
	add_child(p)
	p.global_transform = Transform3D(_basis_toward(dir), pos)
	p.emitting = true


func _feathers(pos: Vector3, dir: Vector3, n: int) -> void:
	if _feather == null:
		_feather = _feather_tex()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _feather
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.FORWARD
	pm.spread = 65.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, -3.4, 0)
	pm.damping_min = 3.0
	pm.damping_max = 3.5
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -230.0
	pm.angular_velocity_max = 230.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 1.2
	pm.color_initial_ramp = _two_tone(CRIMSON, Color(0.12, 0.1, 0.12))
	pm.color_ramp = _ramp(Color.WHITE, Color.WHITE)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.18
	var p := _particles(n, 1.7, m, pm, 0.11)
	add_child(p)
	p.global_transform = Transform3D(_basis_toward(dir), pos)
	p.emitting = true


static func _two_tone(a: Color, b: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 0.61, 1.0])
	g.colors = PackedColorArray([a, a, b, b])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _embers(width: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, 2.4, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, 0.03, 0.005)
	pm.color_ramp = _ramp(Color.WHITE, Color(1.0, 0.3, 0.1))
	var p := _particles(140, 1.1, _add_mat(Color(4.0, 1.6, 0.4)), pm, 0.025, false)
	return p


func _motes() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 0.9
	pm.gravity = Vector3.ZERO
	pm.radial_velocity_min = -2.2
	pm.radial_velocity_max = -2.0
	pm.orbit_velocity_min = 0.4
	pm.orbit_velocity_max = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color_ramp = _ramp(Color(0.5, 1.0, 0.9), Color.WHITE)
	var p := _particles(40, 0.45, _add_mat(Color(1.2, 2.8, 2.2)), pm, 0.028, false)
	p.local_coords = true
	add_child(p)
	return p


func _trail() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_max = 0.3
	pm.spread = 180.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	pm.color_ramp = _ramp(Color.WHITE, Color(0.3, 1.0, 0.8))
	var p := _particles(60, 0.6, _add_mat(Color(1.2, 2.8, 2.2)), pm, 0.04, false)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)
	return p


func _dust(pos: Vector3, n: int) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = A.radial_tex("fx_puff", Color(1, 1, 1, 0.7), Color(1, 1, 1, 0))
	m.albedo_color = Color(0.32, 0.3, 0.3, 1.0)
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.25
	pm.emission_ring_inner_radius = 0.1
	pm.emission_ring_height = 0.02
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 180.0
	pm.flatness = 0.85
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3.ZERO
	pm.damping_min = 4.0
	pm.damping_max = 4.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var c := Curve.new()
	c.add_point(Vector2(0, 0.6))
	c.add_point(Vector2(1, 1.8))
	var ct := CurveTexture.new()
	ct.curve = c
	pm.scale_curve = ct
	pm.angle_max = 360.0
	pm.color_ramp = _ramp(Color.WHITE, Color.WHITE)
	var p := _particles(n, 1.1, m, pm, 0.25)
	add_child(p)
	p.global_position = pos
	p.emitting = true


## Lông vũ mềm: phiến lông có sống đậm hơn, màu trắng để startColor nhuộm.
static func _feather_tex() -> Texture2D:
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := 1.0 - (y + 0.5) / h            # 0 gốc (dưới) .. 1 ngọn (trên)
			var u := (x + 0.5) / w * 2.0 - 1.0
			var bend := 0.15 * v * v
			var half := sin(clampf(v * 1.05, 0.0, 1.0) * PI) * 0.8 * (0.6 + 0.4 * v)
			var dd := absf(u - bend) / maxf(half, 0.01)
			var a := clampf((1.0 - dd) * 4.0, 0.0, 1.0) * clampf(v * 8.0, 0.0, 1.0)
			var barb := 0.85 + 0.15 * sin(v * 40.0 + absf(u - bend) * 18.0)
			var spine := clampf(1.0 - absf(u - bend) * 14.0, 0.0, 1.0)
			var shade := lerpf(barb, 0.55, spine) * (0.75 + 0.25 * (1.0 - dd))
			var aa := maxf(a, spine * clampf(v * 3.0, 0.0, 1.0) * (1.0 if v < 0.98 else 0.0))
			img.set_pixel(x, y, Color(shade, shade, shade, aa))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ tiện ích

func _tween(dur: float, f: Callable) -> void:
	var t := 0.0
	while t < dur:
		f.call(t / dur)
		await get_tree().process_frame
		t += get_process_delta_time()
	f.call(1.0)


func _shake(amp: float, dur: float) -> void:
	if shake.is_valid():
		shake.call(amp, dur)


func _screen_uv(world: Vector3) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	return cam.unproject_position(world) / vp


func _face_cam_quat() -> Quaternion:
	# +Z của quad hướng về camera (song song mặt phẳng màn hình)
	return cam.global_basis.orthonormalized().get_rotation_quaternion()


static func _basis_toward(dir: Vector3) -> Basis:
	# Basis có -Z (hướng phát của ParticleProcessMaterial.direction = FORWARD) trỏ theo dir
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	return Basis.looking_at(d, up)


static func _c3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _noise(freq: float, seed_v: float) -> float:
	var tt := Time.get_ticks_msec() / 1000.0
	return sin(tt * freq + seed_v) * 0.6 + sin(tt * freq * 1.73 + seed_v * 2.1) * 0.4


static func _bezier(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * (u * u) + b * (2.0 * u * t) + c * (t * t)


static func _out_cubic(t: float) -> float: return 1.0 - pow(1.0 - t, 3.0)
static func _in_out_cubic(t: float) -> float: return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5
static func _in_out_sine(t: float) -> float: return -(cos(PI * t) - 1.0) * 0.5


static func _out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)


static func _elastic_out(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= 1.0:
		return 1.0
	return pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * (TAU / 3.0)) + 1.0
