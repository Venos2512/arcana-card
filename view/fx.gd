extends Node3D
## Hiệu ứng 3D dùng chung: dao + ấn máu, dòng máu chảy, tia lửa, vòng sóng, loé sáng, độc, hồi máu, tiến hoá.

const A = preload("res://view/art.gd")

var speed := 1.0
var particle_mult := 1.0       # chất lượng thấp: ít hạt
var lights_on := true
var _sigil_tex: Texture2D

func d(x: float) -> float:
	return x / speed

# ------------------------------------------------------------------ nguyên liệu

func _glow_mat(c: Color, tex: Texture2D = null, additive: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_color = c
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	return m

func sigil_texture() -> Texture2D:
	if _sigil_tex:
		return _sigil_tex
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var pts: Array = []
	for i in 5:
		var a := -PI * 0.5 + TAU * i * 2.0 / 5.0
		pts.append(Vector2(cos(a), sin(a)) * 0.72)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n * 2.0 - 1.0, (y + 0.5) / n * 2.0 - 1.0)
			var r := p.length()
			var a := 0.0
			a = maxf(a, 1.0 - smoothstep(0.0, 0.018, absf(r - 0.93)))
			a = maxf(a, 1.0 - smoothstep(0.0, 0.012, absf(r - 0.80)))
			a = maxf(a, 1.0 - smoothstep(0.0, 0.012, absf(r - 0.38)))
			for i in 5:
				var p0: Vector2 = pts[i]
				var p1: Vector2 = pts[(i + 1) % 5]
				var ab := p1 - p0
				var t := clampf((p - p0).dot(ab) / ab.dot(ab), 0.0, 1.0)
				var dd := (p - (p0 + ab * t)).length()
				a = maxf(a, 1.0 - smoothstep(0.0, 0.014, dd))
			# ký tự nhỏ quanh vòng
			var ang := atan2(p.y, p.x)
			if r > 0.82 and r < 0.92:
				var k := int((ang + PI) / TAU * 24.0)
				var fr := fmod((ang + PI) / TAU * 24.0, 1.0)
				if (k * 7 + 3) % 3 != 0 and fr > 0.25 and fr < 0.75:
					a = maxf(a, 0.9)
			a *= 1.0 - smoothstep(0.95, 1.0, r)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_sigil_tex = ImageTexture.create_from_image(img)
	return _sigil_tex

# ------------------------------------------------------------------ cơ bản

func light_flash(pos: Vector3, col: Color, energy: float, dur: float, rng: float = 5.0) -> void:
	if not lights_on:
		return
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy * 0.3
	l.omni_range = rng
	l.light_volumetric_fog_energy = 2.0
	add_child(l)
	l.global_position = pos
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, d(dur)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)

func ring_burst(pos: Vector3, col: Color, size: float = 2.2, dur: float = 0.6, upright: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mi.mesh = q
	var m := _glow_mat(col, sigil_texture() if false else A.radial_tex("ring", Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)))
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.78, Color(1, 1, 1, 0))
	g.add_point(0.9, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1, 0.5)
	gt.width = 128
	gt.height = 128
	m.albedo_texture = gt
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.rotation_degrees = Vector3(0 if upright else -90, 0, 0)
	mi.scale = Vector3(0.1, 0.1, 0.1)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(size, size, size), d(dur)).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, d(dur)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)

func sparks(pos: Vector3, col: Color, count: int = 24, vel: float = 2.2, size: float = 0.05, life: float = 0.7, grav: float = -3.0, spread: float = 180.0, dir: Vector3 = Vector3.UP) -> void:
	var p := GPUParticles3D.new()
	p.amount = maxi(2, int(float(count) * particle_mult))
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true
	p.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = vel * 0.4
	pm.initial_velocity_max = vel
	pm.gravity = Vector3(0, grav, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var qm := _glow_mat(Color(1.6, 1.4, 1.2), A.radial_tex("spark", Color(1, 1, 1, 1), Color(1, 1, 1, 0)))
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	q.material = qm
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = pos
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

# ------------------------------------------------------------------ hiến tế: dao, ấn, dòng máu

func sigil(pos: Vector3, dur: float, col: Color = Color(1.0, 0.1, 0.06), size: float = 1.7) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := _glow_mat(Color(col.r * 2.2, col.g * 2.2, col.b * 2.2, 0.0), sigil_texture())
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos + Vector3(0, 0.03, 0)
	mi.rotation_degrees = Vector3(-90, 0, 0)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 1.0, d(dur * 0.3))
	tw.parallel().tween_property(mi, "rotation_degrees:z", 120.0, d(dur))
	tw.tween_property(m, "albedo_color:a", 0.0, d(dur * 0.5))
	tw.tween_callback(mi.queue_free)
	return mi

func _dagger_node() -> Node3D:
	var root := Node3D.new()
	var steel := A.plain_mat(Color(0.7, 0.72, 0.78), 0.2, 1.0)
	var gold := A.plain_mat(Color(0.85, 0.65, 0.2), 0.3, 1.0)
	var grip := A.plain_mat(Color(0.15, 0.05, 0.04), 0.7)
	var blade := PrismMesh.new()
	blade.size = Vector3(0.13, 0.62, 0.03)
	var bi := MeshInstance3D.new()
	bi.mesh = blade
	bi.material_override = steel
	bi.rotation_degrees = Vector3(180, 0, 0)
	bi.position = Vector3(0, -0.31, 0)
	root.add_child(bi)
	var guard := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.3, 0.04, 0.06)
	guard.mesh = gb
	guard.material_override = gold
	root.add_child(guard)
	var h := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.026
	hc.bottom_radius = 0.026
	hc.height = 0.22
	h.mesh = hc
	h.material_override = grip
	h.position = Vector3(0, 0.13, 0)
	root.add_child(h)
	var pom := MeshInstance3D.new()
	var ps := SphereMesh.new()
	ps.radius = 0.045
	ps.height = 0.09
	pom.mesh = ps
	pom.material_override = gold
	pom.position = Vector3(0, 0.26, 0)
	root.add_child(pom)
	return root

## Dao phóng từ trên xuống cắm vào vị trí `at`; trả về Tween kết thúc khi lưỡi chạm.
func knife_strike(at: Vector3) -> Tween:
	var k := _dagger_node()
	add_child(k)
	k.global_position = at + Vector3(0.0, 3.2, 0.3)
	k.rotation_degrees = Vector3(12, 0, 0)
	var tw := create_tween()
	tw.tween_property(k, "global_position", at + Vector3(0, 0.62, 0.1), d(0.22)).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		sparks(at + Vector3(0, 0.3, 0), Color(1.0, 0.5, 0.3), 18, 3.0, 0.045, 0.35, -2.0)
		ring_burst(at + Vector3(0, 0.05, 0), Color(1.0, 0.15, 0.1), 1.8, 0.45)
		light_flash(at + Vector3(0, 0.8, 0), Color(1.0, 0.2, 0.1), 6.0, 0.5))
	tw.tween_interval(d(0.22))
	tw.tween_property(k, "global_position", at + Vector3(0, 3.4, 0.3), d(0.3)).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(k.queue_free)
	return tw

## Dòng máu chảy từ `from` đến `to` (hạt chảy theo đường cong). Trả về thời gian tổng.
func blood_stream(from: Vector3, to: Vector3, count: int = 30, dur: float = 0.9) -> float:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.0, 0.02)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.05, 0.05)
	mat.emission_energy_multiplier = 1.6
	mat.roughness = 0.1
	mat.metallic = 0.2
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var longest := 0.0
	for i in count:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(0.028, 0.06)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 8
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var off0 := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, 0.9), rng.randf_range(-0.2, 0.2))
		var p0 := from + off0
		var mid := (from + to) * 0.5 + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.7, 1.5), rng.randf_range(-0.3, 0.3))
		var p2 := to + Vector3(rng.randf_range(-0.2, 0.2), 0.1, rng.randf_range(-0.2, 0.2))
		var delay := rng.randf_range(0.0, dur * 0.55)
		var life := dur * rng.randf_range(0.55, 0.8)
		longest = maxf(longest, delay + life)
		mi.global_position = p0
		mi.visible = false
		var tw := create_tween()
		tw.tween_interval(d(delay))
		tw.tween_callback(func(): mi.visible = true)
		tw.tween_method(func(t: float):
			var a := p0.lerp(mid, t)
			var b := mid.lerp(p2, t)
			var np := a.lerp(b, t)
			# kéo dài hạt theo vận tốc để giống dòng chảy
			var vel := (b - a).normalized()
			mi.global_position = np
			mi.scale = Vector3(1, 1, 1) * (1.0 - 0.4 * t) + Vector3(0, 0, 0)
			, 0.0, 1.0, d(life)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(mi.queue_free)
		# vệt nhỏ phía sau
		if i % 3 == 0:
			var tr := get_tree().create_timer(d(delay + life * 0.5))
			tr.timeout.connect(func(): sparks(mi.global_position if is_instance_valid(mi) else to, Color(0.8, 0.02, 0.02, 0.9), 2, 0.2, 0.04, 0.4, -1.0))
	return d(longest)

func drip_burst(pos: Vector3) -> void:
	sparks(pos, Color(0.9, 0.03, 0.03, 1.0), 16, 1.6, 0.05, 0.6, -4.0, 60.0)

func poison_cloud(pos: Vector3) -> void:
	sparks(pos, Color(0.35, 1.0, 0.25, 0.9), 22, 0.9, 0.09, 1.0, 0.6, 70.0)
	light_flash(pos, Color(0.3, 1.0, 0.3), 2.5, 0.6, 3.0)

func heal_motes(pos: Vector3) -> void:
	sparks(pos, Color(1.0, 0.35, 0.4, 0.95), 16, 0.8, 0.06, 1.0, 1.2, 40.0)
	light_flash(pos, Color(1.0, 0.4, 0.4), 2.0, 0.6, 3.0)

func hit_sparks(pos: Vector3, col: Color = Color(1.0, 0.7, 0.4)) -> void:
	sparks(pos, col, 14, 2.6, 0.045, 0.4, -4.0)
	light_flash(pos, col, 2.2, 0.25, 3.0)

func mutation_vfx(pos: Vector3) -> void:
	sparks(pos, Color(1.0, 0.1, 0.1, 1), 40, 2.0, 0.07, 1.0, -0.5)
	ring_burst(pos, Color(1.0, 0.05, 0.05), 1.8, 0.7, true)
	ring_burst(pos + Vector3(0, 0.05, 0), Color(1.0, 0.2, 0.1), 2.4, 0.9)
	light_flash(pos, Color(1.0, 0.1, 0.1), 7.0, 0.9, 5.0)

func evolution_vfx(pos: Vector3) -> void:
	# cột sáng + sóng xung kích
	for i in 3:
		get_tree().create_timer(d(0.25 * i)).timeout.connect(func(): ring_burst(pos + Vector3(0, 0.05, 0), Color(1.0, 0.25, 0.1), 3.4 + i, 1.0))
	sparks(pos + Vector3(0, 0.4, 0), Color(1.0, 0.5, 0.2), 80, 4.0, 0.08, 1.4, -1.0)
	light_flash(pos + Vector3(0, 1.0, 0), Color(1.0, 0.3, 0.15), 10.0, 1.6, 7.0)

func summon_vfx(pos: Vector3) -> void:
	sparks(pos + Vector3(0, 0.15, 0), Color(1.0, 0.6, 0.25, 1.0), 26, 1.6, 0.05, 1.0, 0.5, 40.0)
	ring_burst(pos + Vector3(0, 0.05, 0), Color(1.0, 0.45, 0.2), 1.6, 0.6)
	light_flash(pos + Vector3(0, 0.8, 0), Color(1.0, 0.55, 0.25), 4.0, 0.8, 4.0)
	# mạt gỗ văng ra, bụi, ánh xanh ngọc từ khe nứt của thẻ
	sparks(pos + Vector3(0, 0.1, 0), Color(0.55, 0.36, 0.18, 1.0), 20, 2.6, 0.045, 0.9, -7.0, 70)
	sparks(pos + Vector3(0, 0.05, 0), Color(0.6, 0.5, 0.4, 0.5), 14, 0.7, 0.22, 1.4, 0.3, 90)
	light_flash(pos + Vector3(0, 0.3, 0), Color(0.3, 0.95, 0.8), 2.4, 0.8, 3.5)

func stun_vfx(pos: Vector3) -> void:
	sparks(pos, Color(0.7, 0.85, 1.0), 18, 1.5, 0.05, 0.7, 0.0, 180.0)
	ring_burst(pos, Color(0.7, 0.85, 1.0), 1.2, 0.5, true)

func block_vfx(pos: Vector3) -> void:
	sparks(pos, Color(0.8, 0.9, 1.0), 18, 3.0, 0.04, 0.4, -3.0)
	ring_burst(pos, Color(0.8, 0.9, 1.0), 1.4, 0.4, true)
	light_flash(pos, Color(0.7, 0.85, 1.0), 3.0, 0.3, 3.0)
