extends Node3D
## Sân xem thẻ parallax (scene res://view/cardfx/card_fx_demo.tscn).
## Rê chuột: thẻ nghiêng nhẹ · Giữ chuột trái + kéo: xoay thẻ (lật được ra sau) · thả ra: thẻ tự về mặt gần nhất
## R: đặt lại · 1/2: đổi thẻ (quạ / sói).
## Chụp ảnh kiểm tra (cần cửa sổ, không headless):
##   godot --path . --fixed-fps 60 --resolution 1600x900 res://view/cardfx/card_fx_demo.tscn -- --shots=<thư mục> [--art=wolf]

const ART_IDS := ["raven", "wolf"]
const CARD_POS := Vector3(0.0, 1.0, 0.0)
const CAM_POS := Vector3(0.0, 1.1, 3.0)
const CAM_TARGET := Vector3(0.0, 1.0, 0.0)
const DRAG_DEG_PER_PX := 0.35
const PITCH_LIMIT := 75.0
## Góc chụp khi chạy --shots: (xoay ngang, ngửa/cúi)
const SHOT_ROTS := [Vector2(0, 0), Vector2(28, -12), Vector2(-35, 15), Vector2(68, -6), Vector2(100, 0), Vector2(180, 8)]

var cam: Camera3D
var post: ArcanaPost
var card: ParallaxCard
var art_id := "wolf"
var _hud: Label

var _dragging := false
var _vel := Vector2.ZERO          # độ/giây, cho quán tính khi thả
var _last_rel := Vector2.ZERO

var _shots_dir := ""
var _shot_i := 0
var _shot_wait := 0.0
var _busy := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots_dir = a.trim_prefix("--shots=")
		elif a.begins_with("--art="):
			art_id = a.trim_prefix("--art=")
	_stage()
	_spawn()
	if _shots_dir != "":
		DirAccess.make_dir_recursive_absolute(_shots_dir)


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.6, 0.65)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_hdr_threshold = 0.95
	env.glow_intensity = 0.9
	env.glow_bloom = 0.02
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.7)
	env.set_glow_level(5, 0.4)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.035)
	env.fog_density = 0.02
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.global_position = CAM_POS
	cam.look_at(CAM_TARGET)
	cam.current = true
	# hậu kỳ tự viết: chỉ khi có RenderingDevice (Forward+ / Mobile)
	if RenderingServer.get_rendering_device():
		post = ArcanaPost.new()
		var comp := Compositor.new()
		comp.compositor_effects = [post]
		cam.compositor = comp

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.9, 0.78)
	key.light_energy = 1.1
	key.shadow_enabled = true
	add_child(key)
	key.rotation_degrees = Vector3(-48, -28, 0)

	var rim := OmniLight3D.new()
	rim.light_color = Color(0.35, 0.9, 0.75)
	rim.light_energy = 2.2
	rim.omni_range = 6.0
	add_child(rim)
	rim.position = Vector3(1.5, 2.2, -1.8)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 14)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.075, 0.075, 0.085)
	fm.roughness = 0.85
	floor_mi.material_override = fm
	add_child(floor_mi)

	var cl := CanvasLayer.new()
	add_child(cl)
	_hud = Label.new()
	_hud.text = "Giữ chuột trái + kéo: xoay thẻ   Rê chuột: nghiêng nhẹ   R: đặt lại   1/2: quạ / sói"
	_hud.position = Vector2(16, 10)
	_hud.add_theme_color_override("font_color", Color(0.7, 0.95, 0.88, 0.8))
	cl.add_child(_hud)
	_hud.visible = _shots_dir == ""


func _spawn() -> void:
	if card:
		card.queue_free()
	card = ParallaxCard.create(art_id)
	add_child(card)
	card.global_position = CARD_POS
	# +Z của thẻ hướng về camera
	card.look_at(CARD_POS + (CARD_POS - CAM_POS), Vector3.UP)
	_vel = Vector2.ZERO
	_dragging = false


func _over_card(mp: Vector2) -> bool:
	var sp := cam.unproject_position(card.global_position)
	var r := get_viewport().get_visible_rect().size.y * 0.45
	var d := Vector2((mp.x - sp.x) / r, (sp.y - mp.y) / r)
	return absf(d.x) < 0.5 and absf(d.y) < 0.85


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_R:
		_spawn()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode >= KEY_1 and e.keycode < KEY_1 + ART_IDS.size():
		art_id = ART_IDS[e.keycode - KEY_1]
		_spawn()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and card and _over_card(e.position):
			_dragging = true
			_vel = Vector2.ZERO
		elif not e.pressed and _dragging:
			_dragging = false
			_vel = _last_rel
	elif e is InputEventMouseMotion and _dragging:
		var d: Vector2 = e.relative * DRAG_DEG_PER_PX
		card.user_rot.x += d.x
		card.user_rot.y = clampf(card.user_rot.y + d.y, -PITCH_LIMIT, PITCH_LIMIT)
		var dt := maxf(get_process_delta_time(), 1.0 / 240.0)
		_last_rel = _last_rel.lerp(d / dt, 0.5)


func _process(delta: float) -> void:
	if post:
		post.tick(delta)
	if card == null:
		return

	if _dragging:
		card.tilt_input = Vector2.ZERO
		card.hovered = true
		_last_rel = _last_rel.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))   # đứng yên thì quán tính về 0
	else:
		# quán tính rồi lò xo về mặt gần nhất (trước hoặc sau), ngửa/cúi về 0
		card.user_rot += _vel * delta
		_vel = _vel.lerp(Vector2.ZERO, clampf(delta * 5.0, 0.0, 1.0))
		var rest_yaw := roundf(card.user_rot.x / 180.0) * 180.0
		var k := clampf(delta * 6.0, 0.0, 1.0) if _vel.length() < 60.0 else 0.0
		card.user_rot.x = lerpf(card.user_rot.x, rest_yaw, k)
		card.user_rot.y = lerpf(clampf(card.user_rot.y, -PITCH_LIMIT, PITCH_LIMIT), 0.0, k)
		# rê chuột lên mặt trước: nghiêng nhẹ cho thấy chiều sâu
		var front := is_equal_approx(fposmod(rest_yaw, 360.0), 0.0)
		var mp := get_viewport().get_mouse_position()
		var over := _shots_dir == "" and front and _over_card(mp)
		card.hovered = over
		if over:
			var sp := cam.unproject_position(card.global_position)
			var r := get_viewport().get_visible_rect().size.y * 0.45
			card.tilt_input = Vector2(clampf((mp.x - sp.x) / r * 2.0, -1, 1), clampf((sp.y - mp.y) / r * 1.2, -1, 1))
		else:
			card.tilt_input = Vector2.ZERO

	if _shots_dir != "":
		_shots(delta)


func _shots(delta: float) -> void:
	if _busy:
		return
	if _shot_i >= SHOT_ROTS.size():
		get_tree().quit()
		return
	_dragging = true            # giữ nguyên góc, không cho lò xo kéo về
	card.user_rot = SHOT_ROTS[_shot_i]
	_shot_wait += delta
	if _shot_wait >= 0.5:
		_shot_wait = 0.0
		var r: Vector2 = SHOT_ROTS[_shot_i]
		_capture("%d_yaw%d_pitch%d" % [_shot_i, int(r.x), int(r.y)])
		_shot_i += 1


func _capture(n: String) -> void:
	_busy = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shots_dir.path_join(n + ".png"))
	print("shot ", n)
	_busy = false
