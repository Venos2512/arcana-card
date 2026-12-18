extends RefCounted
## Tải tài nguyên theo tên, có dự phòng (chỉ dùng khi thiếu tệp), phông chữ, texture thủ tục.

const Defs = preload("res://core/defs.gd")

static var _cache := {}
static var _fonts := {}

static func tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_cache[path] = t
	return t

static func ui(name: String) -> Texture2D:
	return tex("res://assets/art/ui/%s.png" % name)

static func icon(name: String) -> Texture2D:
	return tex("res://assets/art/icons/%s.png" % name)

## Ảnh sinh vật (cắt rời). Biến thể đột biến dùng khi có Huyết Độc.
static func creature_tex(id: String, mutated: bool = false) -> Texture2D:
	id = Defs.asset_id(id)
	if mutated:
		var v := tex("res://assets/art/creatures/%s_huyetdoc.png" % id)
		if v != null:
			return v
	var t := tex("res://assets/art/creatures/%s.png" % id)
	if t != null:
		return t
	return _placeholder(id)

static func has_variant(id: String) -> bool:
	id = Defs.asset_id(id)
	return ResourceLoader.exists("res://assets/art/creatures/%s_huyetdoc.png" % id)

static func model_path(id: String) -> String:
	id = Defs.asset_id(id)
	return "res://assets/models/%s.glb" % id

static func has_model(id: String) -> bool:
	return ResourceLoader.exists(model_path(id))

static func _placeholder(id: String) -> Texture2D:
	var key := "ph_" + id
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var c := Color.from_hsv(float(hash(id) % 360) / 360.0, 0.4, 0.55)
	for y in 256:
		for x in 256:
			var dx := (x - 128.0) / 80.0
			var dy := (y - 150.0) / 100.0
			if dx * dx + dy * dy < 1.0:
				img.set_pixel(x, y, c.lightened(0.2 * (1.0 - float(y) / 256.0)))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

# ------------------------------------------------------------------ giấy da thủ tục (dự phòng khi thiếu ui/*.png)

## Giấy da nâu be rách mép, có vết ố. torn=true: viền rách có alpha; dark: tông tối cho mặt sau.
static func parchment_tex(key: String, w: int, h: int, torn: bool, dark: bool = false, seed_v: int = 7) -> Texture2D:
	var k := "pc_%s_%d_%d" % [key, w, h]
	if _cache.has(k):
		return _cache[k]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new()
	n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n1.frequency = 0.012
	n1.fractal_octaves = 4
	n1.seed = seed_v
	var n2 := FastNoiseLite.new()
	n2.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n2.frequency = 0.09
	n2.seed = seed_v + 3
	var n3 := FastNoiseLite.new()
	n3.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n3.frequency = 0.05
	n3.fractal_octaves = 3
	n3.seed = seed_v + 9
	var base := Color(0.80, 0.69, 0.50) if not dark else Color(0.24, 0.17, 0.11)
	var stain := Color(0.52, 0.36, 0.20) if not dark else Color(0.10, 0.06, 0.04)
	var m := float(mini(w, h)) * 0.02
	for y in h:
		for x in w:
			var dx := minf(x, w - 1 - x)
			var dy := minf(y, h - 1 - y)
			var d := minf(dx, dy)
			var edge := m * 1.2 + n3.get_noise_2d(x, y) * m * 1.6 + n2.get_noise_2d(x * 0.7, y * 0.7) * m * 0.5
			if torn and d < edge:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var t := n1.get_noise_2d(x, y) * 0.5 + 0.5
			var c := base.lerp(base.lightened(0.12), t)
			c = c.darkened(absf(n2.get_noise_2d(x, y)) * 0.10)
			var e := clampf(1.0 - (d - edge) / (float(mini(w, h)) * 0.16), 0.0, 1.0)
			c = c.lerp(stain, e * e * 0.85)
			var blot := clampf((n3.get_noise_2d(x + 300, y) - 0.25) * 2.0, 0.0, 1.0)
			c = c.lerp(stain, blot * 0.3)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	var t2 := ImageTexture.create_from_image(img)
	_cache[k] = t2
	return t2

static func card_parchment() -> Texture2D:
	var t := ui("card_parchment")
	if t != null:
		return t
	return parchment_tex("card", 512, 768, true)

static func card_back_tex() -> Texture2D:
	var t := ui("card_back")
	if t != null:
		return t
	return parchment_tex("back", 256, 384, true, true, 13)

## Minh hoạ thẻ: cards/<id>.png (mực in). Dự phòng tạm: ảnh cắt cũ, đã đổi sang tông mực.
static func card_art(id: String, mutated: bool = false) -> Texture2D:
	id = Defs.asset_id(id)
	if mutated:
		var v := tex("res://assets/art/cards/%s_huyetdoc.png" % id)
		if v != null:
			return v
	var t := tex("res://assets/art/cards/%s.png" % id)
	if t != null:
		return t
	return creature_tex(id, mutated)

static func card_art_is_final(id: String) -> bool:
	id = Defs.asset_id(id)
	return ResourceLoader.exists("res://assets/art/cards/%s.png" % id)

## Biểu tượng mực đen; bản `_light` cho nền tối.
static func ink_icon(name: String, light: bool = false) -> Texture2D:
	name = Defs.asset_id(name)
	if light:
		var l := icon(name + "_light")
		if l != null:
			return l
	return icon(name)

# ------------------------------------------------------------------ phông chữ

static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"title":
			var ff: FontFile = load("res://assets/fonts/GrenzeGotisch.ttf")
			var fv := FontVariation.new()
			fv.base_font = ff
			fv.variation_opentype = {"wght": 700}
			fv.opentype_features = {"lnum": 1}
			f = fv
		"serif":
			var ff2: FontFile = load("res://assets/fonts/PlayfairDisplay.ttf")
			var fv2 := FontVariation.new()
			fv2.base_font = ff2
			fv2.variation_opentype = {"wght": 700}
			fv2.opentype_features = {"lnum": 1}
			f = fv2
		"num":
			var ff3: FontFile = load("res://assets/fonts/PlayfairDisplay.ttf")
			var fv3 := FontVariation.new()
			fv3.base_font = ff3
			fv3.variation_opentype = {"wght": 900}
			fv3.opentype_features = {"lnum": 1, "tnum": 1}
			f = fv3
		"bold":
			f = load("res://assets/fonts/BeVietnamPro-Bold.ttf")
		"semi":
			f = load("res://assets/fonts/BeVietnamPro-SemiBold.ttf")
		_:
			f = load("res://assets/fonts/BeVietnamPro-Regular.ttf")
	_fonts[kind] = f
	return f

static func style_label(l: Label, kind: String, size: int, color: Color, outline: int = 0, ocolor: Color = Color(0, 0, 0, 0.9)) -> void:
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", ocolor)

# ------------------------------------------------------------------ texture thủ tục (đá, gỗ, vải) có normal / roughness

static func noise_tex(key: String, freq: float, normal: bool, size: int = 512, octaves: int = 5, seed_v: int = 1, bump: float = 2.0, cellular: bool = false) -> Texture2D:
	var k := "n_%s_%s" % [key, str(normal)]
	if _cache.has(k):
		return _cache[k]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = seed_v
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = bump
	_cache[k] = t
	return t

static func stone_mat(tint: Color, uv: Vector3 = Vector3(1, 1, 1), rough: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = noise_tex("stone_a", 0.012, false, 512, 5, 3)
	m.normal_enabled = true
	m.normal_texture = noise_tex("stone_n", 0.02, true, 512, 5, 5, 4.0)
	m.normal_scale = 1.2
	m.roughness = rough
	m.roughness_texture = noise_tex("stone_r", 0.03, false, 256, 4, 9)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_scale = uv
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	return m

static func wood_mat(tint: Color, uv: Vector3 = Vector3(1, 1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = noise_tex("wood_a", 0.006, false, 512, 4, 11)
	m.normal_enabled = true
	m.normal_texture = noise_tex("wood_n", 0.03, true, 512, 4, 12, 3.0)
	m.roughness = 0.75
	m.uv1_scale = uv
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 6.0
	return m

static func plain_mat(c: Color, rough: float = 0.8, metal: float = 0.0, emit: Color = Color(0, 0, 0), emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

static func radial_tex(key: String, inner: Color, outer: Color, power: float = 1.5, size: int = 128) -> Texture2D:
	var k := "r_" + key
	if _cache.has(k):
		return _cache[k]
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	_cache[k] = gt
	return gt

## Hộp bao nội dung thật (alpha > ngưỡng) của một texture, theo pixel; cache theo đường dẫn.
static var _rects := {}
static func used_rect(t: Texture2D) -> Rect2:
	if t == null:
		return Rect2()
	var k := t.get_rid().get_id()
	if _rects.has(k):
		return _rects[k]
	var img := t.get_image()
	var r := Rect2(Vector2.ZERO, t.get_size())
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		var ur := img.get_used_rect()
		if ur.size.x > 8 and ur.size.y > 8:
			r = Rect2(ur)
	_rects[k] = r
	return r
