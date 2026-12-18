extends Control
## Giao diện 2D phủ lên cảnh 3D: máu, lượt, bộ bài, câu lệnh, bảng chỉ số, tooltip, các hộp thoại.
## Không quyết định luật. Mọi văn bản tiếng Việt.

const A = preload("res://view/art.gd")
const Defs = preload("res://core/defs.gd")
const CardFace = preload("res://view/card_face.gd")

signal end_turn_pressed
signal codex_pressed
signal rules_pressed
signal menu_pressed
signal title_action(name: String)
signal cancel_pressed
signal end_hover_changed(on: bool)

const GOLD := Color(0.90, 0.84, 0.66)
const TEAL := Color(0.31, 0.88, 0.69)
const WOOD := Color(0.24, 0.15, 0.09)
const WOOD_DARK := Color(0.11, 0.075, 0.055)
const PAPER := Color(0.80, 0.69, 0.50)
const INK_RED := Color(0.30, 0.08, 0.05)
const PARCH := Color(0.93, 0.85, 0.66)
const BLOOD := Color(0.75, 0.12, 0.12)
const INK := Color(0.16, 0.09, 0.05)

var plates_layer: Control
var floats_layer: Control
var modal_layer: Control
var enemy_name_l: Label
var enemy_title_l: Label
var enemy_hp_max_l: Label
var player_hp_max_l: Label
var prompt_panel: PanelContainer
var hint_panel: PanelContainer
var hint_dismissed := ""
var enemy_hp_l: Label
var player_hp_l: Label
var player_status_l: Label
var enemy_status_l: Label
var turn_l: Label
var deck_l: Label
var coins_l: Label
var prompt_l: Label
var hint_l: Label
var toast_l: Label
var banner_l: Label
var banner_sub: Label
var end_btn: Button
var top_buttons: Array = []
var blood_box: HBoxContainer
var blood_l: Label
var tip: Control
var vignette: ColorRect
var title_screen: Control
var player_thr_l: Label
var cancel_btn: Button
var hint_row: HBoxContainer
var enemy_thr_l: Label
var hud_root: Control
var threat_chips: Array = []
var text_tip: PanelContainer
var last_options: Array = []     # Button của hộp thoại lựa chọn hiện tại (để kiểm thử UI)
var modal_open := false
var _toast_tw: Tween
var _banner_tw: Tween
var _choice_result := ""
var _vig_tw: Tween

# ------------------------------------------------------------------ nút / khung

func make_button(text: String, w: float = 220.0, h: float = 54.0, size: int = 24) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", A.font("semi"))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", PARCH)
	b.add_theme_color_override("font_hover_color", Color(0.85, 1.0, 0.93))
	b.add_theme_color_override("font_pressed_color", Color(0.85, 1.0, 0.93))
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.45, 0.4))
	var wood := A.ui("button_wood")
	for st in ["normal", "hover", "pressed", "disabled"]:
		if wood != null:
			var tb := StyleBoxTexture.new()
			tb.texture = wood
			tb.texture_margin_left = 28
			tb.texture_margin_right = 28
			tb.texture_margin_top = 22
			tb.texture_margin_bottom = 22
			tb.content_margin_left = 18
			tb.content_margin_right = 18
			match st:
				"hover":
					tb.modulate_color = Color(1.25, 1.3, 1.25)
				"pressed":
					tb.modulate_color = Color(0.7, 0.7, 0.7)
				"disabled":
					tb.modulate_color = Color(0.5, 0.5, 0.5, 0.8)
			b.add_theme_stylebox_override(st, tb)
			continue
		var sb := StyleBoxFlat.new()
		match st:
			"normal":
				sb.bg_color = Color(0.27, 0.16, 0.10, 0.96)
				sb.border_color = Color(0.10, 0.06, 0.04)
			"hover":
				sb.bg_color = Color(0.34, 0.21, 0.13, 1.0)
				sb.border_color = TEAL
			"pressed":
				sb.bg_color = Color(0.17, 0.10, 0.065, 1)
				sb.border_color = TEAL
			"disabled":
				sb.bg_color = Color(0.15, 0.11, 0.09, 0.8)
				sb.border_color = Color(0.25, 0.2, 0.16)
		sb.set_border_width_all(3)
		sb.border_blend = true
		sb.set_corner_radius_all(4)
		sb.corner_detail = 3
		sb.shadow_color = Color(0, 0, 0, 0.55)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
		if st == "hover":
			sb.shadow_color = Color(TEAL, 0.35)
			sb.shadow_size = 9
			sb.shadow_offset = Vector2.ZERO
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		b.add_theme_stylebox_override(st, sb)
	return b

func make_parchment() -> StyleBox:
	var tex := A.ui("panel_parchment")
	if tex != null:
		var tb := StyleBoxTexture.new()
		tb.texture = tex
		tb.texture_margin_left = 48
		tb.texture_margin_right = 48
		tb.texture_margin_top = 48
		tb.texture_margin_bottom = 48
		return tb
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = Color(0.12, 0.08, 0.05)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 18
	sb.expand_margin_left = 0
	return sb

func make_panel(bg: Color = Color(0.09, 0.065, 0.05, 0.9), border: Color = Color(0.36, 0.25, 0.15), radius: int = 4, bw: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 10
	return sb

func make_label(text: String, kind: String, size: int, color: Color, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	A.style_label(l, kind, size, color, outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# ------------------------------------------------------------------ glyph vẽ bằng mã (kiếm, tim, giọt máu)

class Glyph extends Control:
	var kind := "sword"
	var col := Color(1, 0.85, 0.4)
	func _init(k: String = "sword", c: Color = Color(1, 0.85, 0.4), s: float = 26.0) -> void:
		kind = k
		col = c
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var s := size.x
		if s < 4.0:
			return
		var o := Color(0.05, 0.02, 0.02, 0.9)
		match kind:
			"sword":
				var pts := PackedVector2Array()
				for q in [Vector2(0.5, 0.02), Vector2(0.62, 0.15), Vector2(0.58, 0.64), Vector2(0.42, 0.64), Vector2(0.38, 0.15), Vector2(0.5, 0.02)]:
					pts.append(q * s)
				draw_colored_polygon(pts, col)
				draw_polyline(pts, o, 1.5)
				draw_rect(Rect2(s * 0.24, s * 0.64, s * 0.52, s * 0.09), col.darkened(0.25))
				draw_rect(Rect2(s * 0.45, s * 0.73, s * 0.1, s * 0.2), col.darkened(0.45))
			"heart":
				var pts2 := PackedVector2Array()
				for i in 41:
					var t := TAU * i / 40.0
					var x := 16.0 * pow(sin(t), 3)
					var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
					pts2.append(Vector2(0.5 + x / 36.0, 0.46 + y / 36.0) * s)
				draw_colored_polygon(pts2, col)
				draw_polyline(pts2, o, 1.5)
			"arrow_up", "arrow_down":
				var up := kind == "arrow_up"
				var ay := 1.0 if up else -1.0
				var c0 := s * 0.5
				var ap := PackedVector2Array([Vector2(0.5, 0.5 - 0.46 * ay), Vector2(0.92, 0.5 - 0.02 * ay), Vector2(0.64, 0.5 - 0.02 * ay), Vector2(0.64, 0.5 + 0.46 * ay), Vector2(0.36, 0.5 + 0.46 * ay), Vector2(0.36, 0.5 - 0.02 * ay), Vector2(0.08, 0.5 - 0.02 * ay)])
				var ap2 := PackedVector2Array()
				for q in ap:
					ap2.append(Vector2(q.x, 0.5 + (q.y - 0.5) * (-1.0 if up else -1.0) * -1.0) * s)
				draw_colored_polygon(ap2, col)
				draw_polyline(ap2 + PackedVector2Array([ap2[0]]), o, 1.5)
			"skull":
				draw_circle(Vector2(0.5, 0.42) * s, 0.36 * s, col)
				draw_rect(Rect2(s * 0.3, s * 0.62, s * 0.4, s * 0.28), col)
				draw_circle(Vector2(0.36, 0.44) * s, 0.09 * s, o)
				draw_circle(Vector2(0.64, 0.44) * s, 0.09 * s, o)
				draw_rect(Rect2(s * 0.46, s * 0.6, s * 0.08, s * 0.1), o)
			"drop":
				var pts3 := PackedVector2Array()
				pts3.append(Vector2(0.5, 0.04) * s)
				var p0 := acos(0.3 / 0.62)
				for i in 21:
					var a := p0 + (TAU - 2.0 * p0) * i / 20.0
					pts3.append(Vector2(0.5 + sin(a) * 0.3, 0.66 - cos(a) * 0.3) * s)
				draw_colored_polygon(pts3, col)
				draw_polyline(pts3, o, 1.5)

# ------------------------------------------------------------------ dựng

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette = ColorRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.5, 0.0, 0.0, 1.0);
uniform float pulse = 0.0;
uniform float strength = 0.22;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= 1.15;
	float r = dot(p, p);
	float v = smoothstep(0.35, 1.9, r) * strength;
	COLOR = vec4(mix(vec3(0.0), tint.rgb, pulse), clamp(v + pulse * smoothstep(0.3, 1.8, r) * 0.55, 0.0, 0.92));
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	vignette.material = sm
	add_child(vignette)

	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)
	plates_layer = Control.new()
	plates_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(plates_layer)
	floats_layer = Control.new()
	floats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	floats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(floats_layer)

	_build_top()
	_build_bottom()
	_build_messages()

	tip = Control.new()
	tip.visible = false
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tip)

	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(modal_layer)

func make_wood(dark: float = 0.8, mx: int = 24, my: int = 12) -> StyleBox:
	var wood := A.ui("button_wood")
	if wood != null:
		var tb := StyleBoxTexture.new()
		tb.texture = wood
		tb.texture_margin_left = 28
		tb.texture_margin_right = 28
		tb.texture_margin_top = 22
		tb.texture_margin_bottom = 22
		tb.content_margin_left = mx
		tb.content_margin_right = mx
		tb.content_margin_top = my
		tb.content_margin_bottom = my
		tb.modulate_color = Color(dark, dark, dark, 1.0)
		return tb
	var sb := make_panel()
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb

func make_ribbon(mx: int = 26, my: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.80, 0.69, 0.50)
	sb.border_color = Color(0.12, 0.08, 0.05)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 8
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb

## Tấm gỗ chạm: tên + tim + số máu (chữ số thẳng hàng).
func _hp_plaque(pos: Vector2, name_text: String, heart_col: Color) -> Dictionary:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", make_wood(0.72, 26, 12))
	p.position = pos
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var nm := make_label(name_text, "title", 28, PARCH, 3)
	v.add_child(nm)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	row.add_child(Glyph.new("heart", heart_col, 40))
	var big := make_label("0", "num", 40, Color(1, 0.96, 0.84), 6)
	row.add_child(big)
	var small := make_label("/ 0", "num", 24, Color(0.8, 0.72, 0.6), 4)
	row.add_child(small)
	var thr := make_label("", "num", 34, Color(1, 0.5, 0.4), 6)
	thr.visible = false
	row.add_child(thr)
	var st := make_label("", "semi", 18, Color(0.6, 1.0, 0.5), 3)
	v.add_child(st)
	return {"panel": p, "name": nm, "hp": big, "max": small, "status": st, "thr": thr}

func _build_top() -> void:
	var e := _hp_plaque(Vector2(24, 18), "", Color(0.78, 0.12, 0.12))
	enemy_name_l = e["name"]
	enemy_hp_l = e["hp"]
	enemy_thr_l = e["thr"]
	enemy_hp_max_l = e["max"]
	enemy_status_l = e["status"]
	enemy_title_l = Label.new()      # phụ đề dùng ở màn khác; không hiển thị trong trận
	# lượt
	turn_l = make_label("", "title", 30, Color(0.95, 0.85, 0.6), 5)
	turn_l.position = Vector2(1920 - 24 - 330, 136)
	turn_l.size = Vector2(330, 40)
	turn_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_root.add_child(turn_l)
	# nút phải trên
	var names := ["Cổ thư", "Luật chơi", "Menu"]
	var sigs := [codex_pressed, rules_pressed, menu_pressed]
	var x := 1920.0 - 24.0
	for i in range(names.size() - 1, -1, -1):
		var b := make_button(names[i], 150, 50, 22)
		b.position = Vector2(x - 150, 20)
		x -= 160
		var sg: Signal = sigs[i]
		b.pressed.connect(func(): sg.emit())
		b.name = "Btn_" + names[i]
		hud_root.add_child(b)
		top_buttons.append(b)
	# bộ bài / Đồng Cổ
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", make_wood(0.72, 22, 8))
	info.position = Vector2(1920 - 24 - 330, 80)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(info)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 12)
	ih.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(ih)
	deck_l = make_label("Bộ bài: 0", "semi", 22, PARCH)
	ih.add_child(deck_l)
	var coin := TextureRect.new()
	coin.texture = A.ink_icon("xuong_dong", true)
	coin.custom_minimum_size = Vector2(30, 30)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ih.add_child(coin)
	coins_l = make_label("0", "num", 24, GOLD)
	ih.add_child(coins_l)

func _build_bottom() -> void:
	var pl := _hp_plaque(Vector2(24, 1080 - 130), "Bạn", Color(0.9, 0.2, 0.25))
	pl["panel"].name = "PlayerPanel"
	player_hp_l = pl["hp"]
	player_thr_l = pl["thr"]
	player_hp_max_l = pl["max"]
	player_status_l = pl["status"]
	# kết thúc lượt (phải dưới)
	end_btn = make_button("Kết thúc lượt  [Space]", 340, 92, 28)
	end_btn.position = Vector2(1920 - 24 - 340, 1080 - 116)
	cancel_btn = make_button("Huỷ  [Esc]", 220, 80, 26)
	cancel_btn.position = Vector2(1920 - 24 - 340 - 240, 1080 - 110)
	cancel_btn.name = "CancelBtn"
	cancel_btn.visible = false
	cancel_btn.pressed.connect(func(): cancel_pressed.emit())
	hud_root.add_child(cancel_btn)
	end_btn.name = "EndTurn"
	end_btn.pressed.connect(func(): end_turn_pressed.emit())
	end_btn.mouse_entered.connect(func(): end_hover_changed.emit(true))
	end_btn.mouse_exited.connect(func(): end_hover_changed.emit(false))
	hud_root.add_child(end_btn)
	# đo máu hiến tế
	var bp := PanelContainer.new()
	bp.add_theme_stylebox_override("panel", make_ribbon(26, 8))
	bp.position = Vector2(1920 - 24 - 470, 1080 - 94 - 96)
	bp.visible = false
	bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(bp)
	bp.name = "BloodMeter"
	blood_box = HBoxContainer.new()
	blood_box.add_theme_constant_override("separation", 8)
	blood_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bp.add_child(blood_box)
	blood_l = make_label("", "semi", 28, Color(0.30, 0.06, 0.04))
	blood_box.add_child(blood_l)

func _build_messages() -> void:
	# một dòng chỉ dẫn trên dải giấy da nhỏ, giữa trên (không đè bảng đối thủ / bộ bài)
	prompt_panel = PanelContainer.new()
	prompt_panel.add_theme_stylebox_override("panel", make_ribbon(26, 7))
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(prompt_panel)
	prompt_l = make_label("", "semi", 26, Color(0.11, 0.07, 0.04))
	prompt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_panel.add_child(prompt_l)
	# gợi ý: dòng nhỏ thứ hai, bấm để tắt
	hint_panel = PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", make_wood(0.6, 18, 6))
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE      # không chặn thẻ bài khi thẻ nhấc lên
	hud_root.add_child(hint_panel)
	hint_row = HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 10)
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_child(hint_row)
	var xb := Button.new()
	xb.text = "×"
	xb.focus_mode = Control.FOCUS_NONE
	xb.custom_minimum_size = Vector2(44, 44)
	xb.add_theme_font_size_override("font_size", 28)
	xb.pressed.connect(func():
		hint_dismissed = hint_l.text
		hint_panel.visible = false)
	hint_row.add_child(xb)
	hint_l = make_label("", "regular", 19, Color(0.82, 0.95, 0.9))
	hint_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_l.custom_minimum_size = Vector2(520, 0)
	hint_row.add_child(hint_l)
	hint_panel.visible = false
	toast_l = make_label("", "bold", 30, Color(1, 0.6, 0.5), 8)
	toast_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_l.position = Vector2(360, 935)
	toast_l.size = Vector2(1200, 44)
	toast_l.modulate.a = 0.0
	add_child(toast_l)
	banner_l = make_label("", "title", 60, Color(1, 0.88, 0.6), 9)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_l.position = Vector2(160, 826)
	banner_l.size = Vector2(1600, 76)
	banner_l.modulate.a = 0.0
	add_child(banner_l)
	banner_sub = make_label("", "semi", 26, Color(1, 0.95, 0.85), 6)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.position = Vector2(160, 900)
	banner_sub.size = Vector2(1600, 36)
	banner_sub.modulate.a = 0.0
	add_child(banner_sub)

# ------------------------------------------------------------------ cập nhật

func set_battle_info(name: String, title: String) -> void:
	enemy_name_l.text = name
	enemy_title_l.text = title

func set_hp(p: int, pmax: int, e: int, emax: int) -> void:
	player_hp_l.text = str(p)
	player_hp_max_l.text = "/ %d" % pmax
	enemy_hp_l.text = str(e)
	enemy_hp_max_l.text = "/ %d" % emax

func set_status_text(side: int, text: String) -> void:
	(player_status_l if side == 0 else enemy_status_l).text = text

func set_turn(n: int, who: String = "") -> void:
	turn_l.text = "Lượt %d%s" % [n, ("  ·  " + who) if who != "" else ""]

func set_deck(n: int) -> void:
	deck_l.text = "Bộ bài: %d" % n

func set_coins(n: int) -> void:
	coins_l.text = str(n)

func set_prompt(t: String) -> void:
	prompt_l.text = t
	_place_messages()

func set_hint(t: String) -> void:
	if t != hint_dismissed:
		hint_dismissed = "" if t == "" else hint_dismissed
	hint_l.text = t
	hint_panel.visible = t != "" and t != hint_dismissed
	_place_messages()

func _place_messages() -> void:
	await get_tree().process_frame
	prompt_panel.reset_size()
	prompt_panel.position = Vector2((1920.0 - prompt_panel.size.x) * 0.5, 826)
	hint_panel.reset_size()
	hint_panel.position = Vector2(24, 826 + prompt_panel.size.y + 6)

func set_cancel_visible(on: bool) -> void:
	if cancel_btn != null:
		cancel_btn.visible = on

func set_end_enabled(on: bool) -> void:
	end_btn.disabled = not on

func set_blood(have: int, need: int) -> void:
	var bp: Control = hud_root.get_node("BloodMeter")
	bp.visible = need > 0
	if need <= 0:
		hint_panel.visible = hint_l.text != "" and hint_l.text != hint_dismissed
		return
	for c in blood_box.get_children():
		if c != blood_l:
			blood_box.remove_child(c)
			c.queue_free()
	for i in need:
		var g := Glyph.new("drop", Color(0.95, 0.1, 0.12) if i < have else Color(0.25, 0.1, 0.12), 54)
		blood_box.add_child(g)
		blood_box.move_child(g, i)
	blood_l.text = "Cần hiến tế %d (đã chọn %d/%d)" % [need, have, need]
	bp.reset_size()
	bp.position = Vector2(960.0 - bp.size.x * 0.5, 894.0)
	hint_panel.visible = false

func toast(text: String, bad: bool = true) -> void:
	toast_l.text = text
	toast_l.add_theme_color_override("font_color", Color(1, 0.62, 0.52) if bad else Color(0.7, 1, 0.75))
	if _toast_tw:
		_toast_tw.kill()
	toast_l.modulate.a = 1.0
	toast_l.position.y = 575
	_toast_tw = create_tween()
	_toast_tw.tween_property(toast_l, "position:y", 555, 0.25)
	_toast_tw.tween_interval(1.7)
	_toast_tw.tween_property(toast_l, "modulate:a", 0.0, 0.4)

func banner(text: String, sub: String = "", color: Color = Color(1, 0.88, 0.6), hold: float = 0.9) -> void:
	banner_l.text = text
	banner_l.add_theme_color_override("font_color", color)
	banner_sub.text = sub
	if _banner_tw:
		_banner_tw.kill()
	banner_l.modulate.a = 0.0
	banner_sub.modulate.a = 0.0
	banner_l.scale = Vector2(1.15, 1.15)
	banner_l.pivot_offset = banner_l.size * 0.5
	_banner_tw = create_tween()
	_banner_tw.set_parallel(true)
	_banner_tw.tween_property(banner_l, "modulate:a", 1.0, 0.25)
	_banner_tw.tween_property(banner_l, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_property(banner_sub, "modulate:a", 1.0 if sub != "" else 0.0, 0.25)
	_banner_tw.chain().tween_interval(hold)
	_banner_tw.chain().tween_property(banner_l, "modulate:a", 0.0, 0.45)
	_banner_tw.parallel().tween_property(banner_sub, "modulate:a", 0.0, 0.45)

func vignette_pulse(col: Color, amount: float = 0.8) -> void:
	var m := vignette.material as ShaderMaterial
	m.set_shader_parameter("tint", col)
	if _vig_tw:
		_vig_tw.kill()
	_vig_tw = create_tween()
	_vig_tw.tween_method(func(v: float): m.set_shader_parameter("pulse", v), amount, 0.0, 0.8)

func float_text(pos: Vector2, text: String, color: Color, size: int = 40) -> void:
	var l := make_label(text, "serif", size, color, 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(240, size + 12)
	l.position = pos - Vector2(120, size)
	l.pivot_offset = l.size * 0.5
	floats_layer.add_child(l)
	l.scale = Vector2(0.5, 0.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 70, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(l.queue_free)

# ------------------------------------------------------------------ bảng chỉ số trên mỗi sinh vật

## Ô số: chữ số lining canh giữa theo chiều dọc so với biểu tượng bên cạnh.
func _num_cell(text: String, size: int, col: Color, outline: int = 0) -> Control:
	var l := make_label(text, "num", size, col, outline)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ms := l.get_combined_minimum_size()
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(ms.x, size * 0.92)
	c.add_child(l)
	l.position = Vector2(0, (size * 0.92 - ms.y) * 0.5 - size * 0.04)
	return c

## Thẻ chỉ số dựng đứng: công + máu (kẻ địch kèm tên), gọn; hàng dưới hiện dự báo đòn "-n" (+ đầu lâu nếu chết).
func make_stat_token(enemy: bool, queue: bool = false) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.90, 0.80, 0.58, 0.96)
	if queue:
		sb.bg_color = Color(0.74, 0.92, 0.86, 0.96)
	sb.border_color = Color(0.45, 0.10, 0.08) if enemy else Color(0.20, 0.12, 0.07)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	sb.shadow_size = 4
	sb.shadow_color = Color(0, 0, 0, 0.5)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var nm := make_label("", "semi", 21, Color(0.40, 0.07, 0.05))
	nm.name = "name"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.visible = enemy or queue
	v.add_child(nm)
	var row := HBoxContainer.new()
	row.name = "row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	var thr := HBoxContainer.new()
	thr.name = "thr"
	thr.alignment = BoxContainer.ALIGNMENT_CENTER
	thr.add_theme_constant_override("separation", 4)
	thr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thr.visible = false
	v.add_child(thr)
	plates_layer.add_child(p)
	return p

func update_stat_token(p: Control, d: Dictionary) -> void:
	var v: VBoxContainer = p.get_child(0)
	(v.get_node("name") as Label).text = String(Defs.CREATURES[d["id"]]["name"])
	var row: HBoxContainer = v.get_node("row")
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	var hurt: bool = int(d["hp"]) < int(d["max_hp"])
	var gs := 24
	row.add_child(Glyph.new("sword", Color(0.16, 0.10, 0.06), gs))
	row.add_child(_num_cell(str(d["atk"]), 28, Color(0.12, 0.07, 0.04)))
	row.add_child(Glyph.new("heart", Color(0.72, 0.10, 0.10), gs))
	row.add_child(_num_cell(str(d["hp"]), 28, Color(0.72, 0.10, 0.08) if hurt else Color(0.12, 0.07, 0.04)))
	if d.get("poison", null) != null:
		row.add_child(Glyph.new("drop", Color(0.3, 0.8, 0.25), 22))
	if d.get("stun", false):
		row.add_child(make_label("z", "num", 24, Color(0.2, 0.3, 0.6)))
	if d.get("shield", false):
		row.add_child(make_label("[]", "num", 20, Color(0.2, 0.3, 0.6)))

## Dự báo đòn ngay trên thẻ chỉ số: text rỗng = ẩn.
func set_token_threat(p: Control, text: String, col: Color, skull: bool) -> void:
	var thr: HBoxContainer = p.get_child(0).get_node("thr")
	for c in thr.get_children():
		thr.remove_child(c)
		c.queue_free()
	thr.visible = text != ""
	if text == "":
		p.reset_size()
		return
	thr.add_child(_num_cell(text, 28, col, 5))
	if skull:
		thr.add_child(Glyph.new("skull", Color(0.15, 0.1, 0.08), 24))
	p.reset_size()

func make_plate(enemy: bool, compact: bool = false) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := make_panel(Color(0.06, 0.03, 0.03, 0.9), Color(0.85, 0.25, 0.25) if enemy else Color(0.8, 0.62, 0.28), 8, 2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var nm := make_label("", "semi", 19 if not compact else 16, PARCH)
	nm.name = "name"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var row := HBoxContainer.new()
	row.name = "row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	plates_layer.add_child(p)
	return p

func update_plate(p: Control, d: Dictionary, compact: bool = false) -> void:
	var v: VBoxContainer = p.get_child(0)
	(v.get_node("name") as Label).text = String(Defs.CREATURES[d["id"]]["name"])
	var row: HBoxContainer = v.get_node("row")
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	var fs := 28 if not compact else 22
	var gs := 26 if not compact else 20
	row.add_child(Glyph.new("sword", Color(1.0, 0.82, 0.35), gs))
	row.add_child(make_label(str(d["atk"]), "serif", fs, Color(1, 0.95, 0.8), 5))
	row.add_child(Glyph.new("heart", Color(0.95, 0.25, 0.28), gs))
	var hurt: bool = int(d["hp"]) < int(d["max_hp"])
	row.add_child(make_label(str(d["hp"]), "serif", fs, Color(1, 0.5, 0.45) if hurt else Color(1, 0.95, 0.8), 5))
	if compact:
		return
	var tr: Array = []
	for t in d.get("innate", []):
		tr.append([t, false])
	for t in d.get("slots", []):
		if t != "":
			tr.append([t, true])
	if not tr.is_empty():
		var sep := Control.new()
		sep.custom_minimum_size = Vector2(4, 1)
		row.add_child(sep)
	for e in tr:
		row.add_child(_icon(e[0], 26, e[1]))
	if d.get("poison", null) != null:
		var pr := _icon("poisoned", 26, false)
		pr.add_child(_badge_num(int(d["poison"]["turns"])))
		row.add_child(pr)
	if d.get("stun", false):
		row.add_child(_icon("stunned", 26, false))
	if d.get("shield", false):
		var sh := _icon("hard_shell", 26, false)
		sh.modulate = Color(0.7, 0.9, 1.0)
		row.add_child(sh)

func _icon(name: String, s: float, inherited: bool) -> Control:
	var t := TextureRect.new()
	t.texture = A.ink_icon(name, true)
	t.custom_minimum_size = Vector2(s, s)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if name == "blood_venom":
		t.modulate = Color(1.3, 0.7, 0.7)
	return t

func _badge_num(n: int) -> Label:
	var l := make_label(str(n), "bold", 14, Color(1, 1, 0.8), 4)
	l.position = Vector2(14, 10)
	return l

# ------------------------------------------------------------------ dự báo mỗi làn

## Sát thương dự báo lên Triệu Hồi Sư, hiện cạnh bảng máu: "-n" (n = 0 thì ẩn).
func set_hp_threat(side: int, n: int, lethal: bool) -> void:
	var l: Label = player_thr_l if side == 0 else enemy_thr_l
	if l == null:
		return
	l.visible = n > 0
	l.text = "-%d%s" % [n, "  chết" if lethal else ""]
	l.add_theme_color_override("font_color", Color(1, 0.45, 0.38) if side == 0 else Color(0.55, 1.0, 0.5))

func clear_threats() -> void:
	set_hp_threat(0, 0, false)
	set_hp_threat(1, 0, false)
	for c in threat_chips:
		if is_instance_valid(c["node"]):
			c["node"].queue_free()
	threat_chips.clear()
	hide_text_tip()

## Mỗi làn một thẻ gỗ nhỏ giữa hai hàng: mũi tên lên (bạn đánh) / xuống (địch đánh), số sát thương, đầu lâu nếu chết.
## entries: [{up: bool, n: int, kill: bool}]; lines: câu chữ đầy đủ cho tooltip khi rê chuột.
func add_threat(center: Vector2, entries: Array, lines: Array) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", make_wood(0.8, 12, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	for e in entries:
		var up: bool = e["up"]
		var col := Color(0.55, 0.95, 0.55) if up else Color(1.0, 0.5, 0.4)
		row.add_child(Glyph.new("arrow_up" if up else "arrow_down", col, 36))
		row.add_child(make_label(str(e["n"]) if int(e["n"]) > 0 else "0", "num", 40, Color(1, 0.96, 0.84), 6))
		if e.get("kill", false):
			row.add_child(Glyph.new("skull", Color(0.95, 0.92, 0.8), 36))
	plates_layer.add_child(p)
	p.reset_size()
	p.position = center - p.size * 0.5
	threat_chips.append({"node": p, "lines": lines})

func threat_lines_at(pos: Vector2) -> Array:
	for c in threat_chips:
		var n: Control = c["node"]
		if is_instance_valid(n) and Rect2(n.position, n.size).grow(6).has_point(pos):
			return c["lines"]
	return []

func show_text_tip(lines: Array, pos: Vector2) -> void:
	if text_tip == null:
		text_tip = PanelContainer.new()
		text_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_tip.add_theme_stylebox_override("panel", make_wood(0.55, 18, 10))
		add_child(text_tip)
	for c in text_tip.get_children():
		text_tip.remove_child(c)
		c.queue_free()
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_tip.add_child(v)
	for ln in lines:
		var l := make_label(ln[0], "semi", 20, ln[1])
		v.add_child(l)
	text_tip.visible = true
	text_tip.reset_size()
	text_tip.position = Vector2(clampf(pos.x - text_tip.size.x * 0.5, 10, 1910 - text_tip.size.x), maxf(10.0, pos.y - text_tip.size.y - 24))

func hide_text_tip() -> void:
	if text_tip:
		text_tip.visible = false

# ------------------------------------------------------------------ tooltip lớn

func hide_tooltip() -> void:
	tip.visible = false

## info: {id, atk, hp, max_hp, innate, slots, poison, stun, shield, evolve (chuỗi)}
func show_tooltip(info: Dictionary, on_left: bool, extra_lines: Array = []) -> void:
	for c in tip.get_children():
		tip.remove_child(c)
		c.queue_free()
	var w := 330.0
	var face := CardFace.new(w)
	face.set_info(info)
	face.position = Vector2(0, 0)
	tip.add_child(face)
	var d: Dictionary = Defs.CREATURES[info["id"]]
	var tp := PanelContainer.new()
	var tsb := make_panel(Color(0.06, 0.035, 0.035, 0.96))
	tsb.content_margin_left = 16
	tsb.content_margin_right = 16
	tsb.content_margin_top = 12
	tsb.content_margin_bottom = 14
	tp.add_theme_stylebox_override("panel", tsb)
	tp.position = Vector2(0, face.size.y + 6)
	tp.custom_minimum_size = Vector2(w, 0)
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_child(tp)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp.add_child(v)
	var hdr := make_label("%s   %d/%d" % [d["name"], int(info.get("atk", d["atk"])), int(info.get("hp", d["hp"]))], "title", 30, GOLD)
	v.add_child(hdr)
	var all_traits: Array = []
	for t in info.get("innate", []):
		all_traits.append(t)
	for t in info.get("slots", []):
		if t != "":
			all_traits.append(t)
	for t in all_traits:
		var inh: bool = not (t in info.get("innate", []))
		var line := RichTextLabel.new()
		line.bbcode_enabled = true
		line.fit_content = true
		line.scroll_active = false
		line.custom_minimum_size = Vector2(w - 24, 0)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_font_override("normal_font", A.font("regular"))
		line.add_theme_font_override("bold_font", A.font("bold"))
		line.add_theme_font_size_override("normal_font_size", 17)
		line.add_theme_font_size_override("bold_font_size", 17)
		var tag := "thừa hưởng" if inh else "bẩm sinh"
		line.text = "[b][color=#f2c75a]%s[/color][/b] [color=#9aa]( %s )[/color]\n%s" % [Defs.TRAITS[t]["name"], tag, Defs.TRAITS[t]["text"]]
		v.add_child(line)
	if info.get("poison", null) != null:
		v.add_child(_tip_line("[b][color=#7fe070]Trúng Độc[/color][/b]: còn %d lượt. %s" % [int(info["poison"]["turns"]), "Nguồn Huyết Độc: hồi máu cho chủ." if info["poison"].get("vampiric", false) else ""]))
	if info.get("stun", false):
		v.add_child(_tip_line("[b][color=#9cf]Choáng[/color][/b]: mất đòn đánh kế tiếp."))
	if info.get("shield", false):
		v.add_child(_tip_line("[b][color=#9cf]Mai Cứng còn nguyên[/color][/b]: chặn đòn đầu tiên."))
	var evo: String = info.get("evo", "")
	if evo != "":
		v.add_child(_tip_line("[color=#ff9a8a]%s[/color]" % evo))
	for l in extra_lines:
		v.add_child(_tip_line(l))
	v.add_child(_tip_line("[i][color=#b9a98e]%s[/color][/i]" % d["flavor"]))
	tip.size = Vector2(w, face.size.y + 6)
	tip.visible = true
	tip.position = Vector2(24, 190) if on_left else Vector2(1920 - 24 - w, 190)
	# tooltip cao: thu nhỏ nếu vượt màn hình
	await get_tree().process_frame
	if tip.visible:
		var total := face.size.y + 6 + tp.size.y
		var avail := 1080.0 - 200.0
		var s := minf(1.0, avail / total)
		tip.scale = Vector2(s, s)
		tip.position = Vector2(24 if on_left else 1920 - 24 - w * s, 190)

func _tip_line(bb: String) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.custom_minimum_size = Vector2(306, 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", A.font("regular"))
	line.add_theme_font_override("bold_font", A.font("bold"))
	line.add_theme_font_override("italics_font", A.font("regular"))
	line.add_theme_font_size_override("normal_font_size", 17)
	line.add_theme_font_size_override("bold_font_size", 17)
	line.add_theme_font_size_override("italics_font_size", 16)
	line.text = bb
	return line

# ------------------------------------------------------------------ hộp thoại lựa chọn chung

func _modal_base(width: float, title: String) -> VBoxContainer:
	for c in modal_layer.get_children():
		c.queue_free()
		modal_layer.remove_child(c)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_open = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", make_parchment())
	p.custom_minimum_size = Vector2(width, 0)
	modal_layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 70)
	m.add_theme_constant_override("margin_right", 70)
	m.add_theme_constant_override("margin_top", 58)
	m.add_theme_constant_override("margin_bottom", 92)
	p.remove_child(v)
	p.add_child(m)
	m.add_child(v)
	var t := make_label(title, "title", 46, INK_RED)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	p.set_meta("v", v)
	modal_layer.set_meta("panel", p)
	return v

func _center_panel() -> void:
	var p: Control = modal_layer.get_meta("panel")
	await get_tree().process_frame
	p.reset_size()
	p.position = Vector2((1920 - p.size.x) * 0.5, maxf(40.0, (1080 - p.size.y) * 0.5))

func close_modal() -> void:
	for c in modal_layer.get_children():
		c.queue_free()
		modal_layer.remove_child(c)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_open = false
	last_options.clear()

func _body(text: String, size: int = 21, color: Color = Color(0.13, 0.08, 0.05)) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", A.font("regular"))
	r.add_theme_font_override("bold_font", A.font("bold"))
	r.add_theme_font_override("italics_font", A.font("regular"))
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_size_override("italics_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.text = text
	return r

## options: [{id, label, sub, icon}]. Trả về id đã chọn hoặc "__cancel".
func ask_choice(title: String, body: String, options: Array, cancel_label: String = "Huỷ nghi lễ  [Esc]", width: float = 640.0) -> String:
	var v := _modal_base(width, title)
	if body != "":
		var b := _body(body)
		b.custom_minimum_size = Vector2(width - 140, 0)
		v.add_child(b)
	last_options.clear()
	_choice_result = ""
	for o in options:
		var btn := make_button(String(o["label"]), width - 140, 60, 24)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if o.get("icon", "") != "":
			btn.icon = A.ink_icon(o["icon"], true)
			btn.expand_icon = true
			btn.add_theme_constant_override("icon_max_width", 42)
		var oid: String = o["id"]
		btn.pressed.connect(func(): _choice_result = oid)
		btn.set_meta("opt_id", oid)
		v.add_child(btn)
		last_options.append(btn)
		if o.get("sub", "") != "":
			var s := _body("[color=#33241a]%s[/color]" % o["sub"], 18)
			s.custom_minimum_size = Vector2(width - 140, 0)
			v.add_child(s)
	if cancel_label != "":
		var cb := make_button(cancel_label, width - 140, 48, 20)
		cb.pressed.connect(func(): _choice_result = "__cancel")
		cb.set_meta("opt_id", "__cancel")
		v.add_child(cb)
		last_options.append(cb)
	_center_panel()
	while _choice_result == "":
		await get_tree().process_frame
	var r := _choice_result
	close_modal()
	return r

func _card_btn_style(hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.8, 0.35, 0.30) if hover else Color(0, 0, 0, 0)
	sb.border_color = Color(0.30, 0.85, 0.68, 0.95) if hover else Color(0, 0, 0, 0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(10)
	return sb

func _sigil_tex(tid: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = A.ink_icon(tid, false)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

func _mini_card(card_id: String, slots: Array, px: float) -> Control:
	var d: Dictionary = Defs.CREATURES[card_id]
	var cf := CardFace.new(px)
	cf.set_info({"id": card_id, "atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"], "innate": d["innate"], "slots": slots})
	return cf

## Lựa chọn bằng thẻ lớn minh hoạ. options: {id, kind: card|sigil|coin|text, card_id, slots, trait, label, sub}.
## header: Control tuỳ chọn đặt dưới lời dẫn (ví dụ hai ấn nhập thành "?").
func ask_cards(title: String, body: String, options: Array, width: float = 1300.0, header: Control = null) -> String:
	var v := _modal_base(width, title)
	if body != "":
		var b := _body(body, 24, Color(0.114, 0.078, 0.047))
		b.custom_minimum_size = Vector2(width - 140, 0)
		v.add_child(b)
	if header != null:
		v.add_child(header)
	last_options.clear()
	_choice_result = ""
	var big: Array = []
	var small: Array = []
	for o in options:
		if o.get("kind", "text") == "text":
			small.append(o)
		else:
			big.append(o)
	if not big.is_empty():
		var n := big.size()
		var avail := width - 140.0
		var cpx := clampf((avail - 28.0 * (n - 1)) / n, 150.0, 300.0)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 28)
		v.add_child(row)
		for o in big:
			var kind: String = o["kind"]
			var btn := Button.new()
			btn.focus_mode = Control.FOCUS_NONE
			btn.flat = false
			btn.add_theme_stylebox_override("normal", _card_btn_style(false))
			btn.add_theme_stylebox_override("hover", _card_btn_style(true))
			btn.add_theme_stylebox_override("pressed", _card_btn_style(true))
			btn.add_theme_stylebox_override("focus", _card_btn_style(false))
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var col := VBoxContainer.new()
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_theme_constant_override("separation", 6)
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			var visual: Control
			if kind == "card":
				visual = _mini_card(String(o["card_id"]), o.get("slots", ["", ""]), cpx)
			elif kind == "coin":
				visual = _sigil_tex("xuong_dong", minf(cpx, 200.0))
			else:
				visual = _sigil_tex(String(o["trait"]), minf(cpx, 190.0))
			visual.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			col.add_child(visual)
			var nm := make_label(String(o["label"]), "semi", 24, Color(0.114, 0.078, 0.047))
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nm.custom_minimum_size = Vector2(cpx, 0)
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(nm)
			if o.get("sub", "") != "":
				var sm := make_label(String(o["sub"]), "regular", 17, Color(0.2, 0.13, 0.08))
				sm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				sm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sm.custom_minimum_size = Vector2(cpx, 0)
				sm.mouse_filter = Control.MOUSE_FILTER_IGNORE
				col.add_child(sm)
			var m := MarginContainer.new()
			m.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for side in ["left", "right", "top", "bottom"]:
				m.add_theme_constant_override("margin_" + side, 12)
			m.add_child(col)
			var cell := PanelContainer.new()
			cell.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(m)
			cell.add_child(btn)
			var oid: String = o["id"]
			btn.pressed.connect(func(): _choice_result = oid)
			btn.set_meta("opt_id", oid)
			row.add_child(cell)
			last_options.append(btn)
	for o in small:
		var tb := make_button(String(o["label"]), minf(width - 140, 560.0), 56, 24)
		tb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var oid2: String = o["id"]
		tb.pressed.connect(func(): _choice_result = oid2)
		tb.set_meta("opt_id", oid2)
		v.add_child(tb)
		last_options.append(tb)
		if o.get("sub", "") != "":
			var ss := _body("[center][color=#33241a]%s[/color][/center]" % o["sub"], 19, Color(0.114, 0.078, 0.047))
			ss.custom_minimum_size = Vector2(width - 140, 0)
			v.add_child(ss)
	_center_panel()
	while _choice_result == "":
		await get_tree().process_frame
	var r := _choice_result
	close_modal()
	return r

## Hai ấn nhập lại thành "?" (hoặc ấn đột biến nếu đã biết), kèm thẻ của sinh vật.
func mutation_header(card_id: String, trait_a: String, trait_b: String, result_trait: String) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cd := _mini_card(card_id, ["", ""], 190.0)
	row.add_child(cd)
	var plus_w := [_sigil_tex(trait_a, 130.0), make_label("+", "title", 80, INK_RED), _sigil_tex(trait_b, 130.0), make_label("=", "title", 80, INK_RED)]
	for w in plus_w:
		w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(w)
	if result_trait != "":
		var rs := _sigil_tex(result_trait, 150.0)
		rs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(rs)
	else:
		var q := make_label("?", "title", 170, INK_RED)
		q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(q)
	return row


func cancel_choice() -> void:
	if modal_open and _choice_result == "":
		_choice_result = "__cancel"

func option_button(opt_id: String) -> Button:
	for b in last_options:
		if is_instance_valid(b) and b.get_meta("opt_id", "") == opt_id:
			return b
	return null

# ------------------------------------------------------------------ các hộp thoại tuỳ biến

func show_info(title: String, body: String, button: String = "Đóng", width: float = 760.0) -> void:
	var v := _modal_base(width, title)
	var b := _body(body)
	b.custom_minimum_size = Vector2(width - 140, 0)
	v.add_child(b)
	var btn := make_button(button, 200, 52, 22)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.set_meta("opt_id", "ok")
	v.add_child(btn)
	last_options = [btn]
	_choice_result = ""
	btn.pressed.connect(func(): _choice_result = "ok")
	_center_panel()
	while _choice_result == "":
		await get_tree().process_frame
	close_modal()

func show_rules() -> void:
	var t := "[b][color=#7a1410]Mục tiêu[/color][/b]: đưa máu Triệu Hồi Sư đối phương về 0 trước khi bạn hết máu (bạn 12, địch 10).\n\n"
	t += "[b][color=#7a1410]Một lượt[/color][/b]: rút 1 thẻ chính + 1 Tín Đồ (từ lượt 2), triệu hồi, rồi bấm Kết thúc lượt. Sinh vật của bạn đánh lần lượt làn 1 đến 4, sau đó đến lượt địch. Không có phản đòn. Làn đối diện trống thì đòn trúng thẳng Triệu Hồi Sư; sát thương thừa lên sinh vật bị mất.\n\n"
	t += "[b][color=#7a1410]Triệu hồi[/color][/b]: thẻ miễn phí đặt vào làn trống. Thẻ tốn N máu thì chọn đúng N vật hiến tế (sinh vật có mặt từ ĐẦU lượt), rồi chọn làn trống hoặc làn vừa giải phóng. Vật hiến tế và sinh vật chết sẽ trở về bộ bài cho trận sau.\n\n"
	t += "[b][color=#7a1410]Truyền đặc tính[/color][/b]: chỉ Dơi và Rắn Nọc Độc (có dấu) truyền được đặc tính BẨM SINH của mình, tối đa một đặc tính mỗi nghi lễ. Mỗi sinh vật có 2 ô thừa hưởng. Hút Máu + Nọc Độc có thể đột biến thành Huyết Độc.\n\n"
	t += "[b][color=#7a1410]Di chuyển[/color][/b]: mỗi lượt được dời một sinh vật sang làn kề đang trống (nhấp sinh vật rồi nhấp làn).\n\n"
	t += "[b][color=#7a1410]Hàng chờ[/color][/b]: hàng thẻ nhỏ phía xa báo trước kẻ địch sẽ vào ở lượt địch. Nếu làn còn bị chiếm, kẻ đó chờ.\n\n"
	t += "[b][color=#7a1410]Trăng Máu[/color][/b]: từ vòng 12, mỗi vòng bạn mất 1 máu.\n\n"
	t += "[b][color=#7a1410]Điều khiển[/color][/b]: nhấp thẻ để chọn; nhấp vật hiến tế để bật/tắt; nhấp làn để đặt. Chuột phải (không kéo) hoặc Esc để huỷ. Giữ chuột phải và kéo để nhìn quanh phòng. Space = kết thúc lượt, hoặc tăng tốc khi đang diễn hoạt. Rê chuột lên thẻ hoặc sinh vật để xem luật đầy đủ."
	await show_info("Luật chơi", t, "Đã hiểu", 900.0)

func show_menu(sound_on: bool, hints_on: bool, quality: int = 1) -> String:
	var opts := [
		{"id": "resume", "label": "Tiếp tục"},
		{"id": "restart", "label": "Chơi lại từ đầu"},
		{"id": "sound", "label": "Âm thanh: %s" % ("bật" if sound_on else "tắt")},
		{"id": "hints", "label": "Gợi ý hướng dẫn: %s" % ("bật" if hints_on else "tắt")},
		{"id": "quality", "label": "Chất lượng: %s" % ["Thấp", "Vừa", "Cao"][quality]},
		{"id": "quit", "label": "Thoát game"},
	]
	return await ask_choice("Menu", "", opts, "", 520.0)

const CODEX_INK := Color(0.114, 0.078, 0.047)
const CODEX_RED := Color(0.42, 0.07, 0.05)
const CODEX_IDS := ["acolyte", "bat", "wolf", "turtle", "rat", "rat_pup", "spider", "crow", "crow_spirit", "viper", "plague_wolf", "bone_thrall", "rot_hound", "grave_warden", "mute_nun"]

func _codex_thumb(id: String, known: bool, px: float) -> Control:
	var f := PanelContainer.new()
	f.custom_minimum_size = Vector2(px, px)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.14, 0.08, 0.16)
	sb.border_color = Color(0.25, 0.15, 0.08, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	f.add_theme_stylebox_override("panel", sb)
	var t := TextureRect.new()
	t.texture = A.card_art(id, false)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not known:
		t.modulate = Color(0.06, 0.04, 0.03, 0.9)   # bóng đen cho thứ chưa gặp
	f.add_child(t)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return f

func _codex_creature_row(codex, id: String) -> Control:
	var known: bool = codex.has("creatures", id) or id == "acolyte"
	var d: Dictionary = Defs.CREATURES[id]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_codex_thumb(id, known, 64.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := make_label(("%s  %s" % [d["numeral"], d["name"]]) if known else "???", "title", 26, CODEX_INK if known else Color(0.3, 0.22, 0.15))
	col.add_child(nm)
	var tr: Array = []
	for t in d["innate"]:
		tr.append(Defs.tname(t))
	var st := make_label(("Công %d · Máu %d · %s\nChi phí: %s" % [d["atk"], d["hp"], ", ".join(tr) if not tr.is_empty() else "không đặc tính", ("hiến tế %d" % int(d["cost"])) if int(d["cost"]) > 0 else "miễn phí"]) if known else "Chưa từng gặp", "regular", 19, Color(0.2, 0.13, 0.08))
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.custom_minimum_size = Vector2(380, 0)
	col.add_child(st)
	row.add_child(col)
	return row

func _codex_page_creatures(codex, left: Control, right: Control) -> void:
	for side in 2:
		var host: Control = left if side == 0 else right
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.size = host.size
		host.add_child(vb)
		var h := make_label("Sinh vật" if side == 0 else "Sinh vật (tiếp)", "title", 36, CODEX_RED)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(h)
		var ids: Array = CODEX_IDS.slice(0, 8) if side == 0 else CODEX_IDS.slice(8)
		for id in ids:
			vb.add_child(_codex_creature_row(codex, id))

func _codex_page_traits(codex, left: Control, right: Control) -> void:
	var all := ["lifesteal", "venom", "predator", "hard_shell", "breed", "stun_web", "haunt", "contagion"]
	for side in 2:
		var host: Control = left if side == 0 else right
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		vb.size = host.size
		host.add_child(vb)
		var h := make_label("Đặc tính" if side == 0 else "Đặc tính (tiếp)", "title", 40, CODEX_RED)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(h)
		for t in all.slice(0, 4) if side == 0 else all.slice(4):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(_sigil_tex(t, 76.0))
			var col := VBoxContainer.new()
			col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(make_label(Defs.TRAITS[t]["name"], "title", 28, CODEX_INK))
			var tx := make_label(String(Defs.TRAITS[t]["text"]), "regular", 18, Color(0.2, 0.13, 0.08))
			tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tx.custom_minimum_size = Vector2(400, 0)
			col.add_child(tx)
			row.add_child(col)
			vb.add_child(row)

func _codex_page_mutations(codex, left: Control, right: Control) -> void:
	var mut_known: bool = codex.has("mutations", "blood_venom")
	var evo_known: bool = codex.has("evolutions", "plague_wolf")
	var vl := VBoxContainer.new()
	vl.add_theme_constant_override("separation", 14)
	vl.size = left.size
	left.add_child(vl)
	var h := make_label("Đột biến", "title", 40, CODEX_RED)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_child(h)
	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 14)
	hdr.add_child(_sigil_tex("lifesteal", 96.0))
	hdr.add_child(make_label("+", "title", 60, CODEX_RED))
	hdr.add_child(_sigil_tex("venom", 96.0))
	hdr.add_child(make_label("=", "title", 60, CODEX_RED))
	if mut_known:
		hdr.add_child(_sigil_tex("blood_venom", 110.0))
	else:
		hdr.add_child(make_label("?", "title", 110, CODEX_RED))
	vl.add_child(hdr)
	var t1 := ""
	if mut_known:
		t1 = "[b][color=#6b1209]Huyết Độc[/color][/b]  (Hút Máu + Nọc Độc)\n%s" % Defs.TRAITS["blood_venom"]["text"]
	else:
		t1 = "[b][color=#6b1209]???[/color][/b]  Đột biến chưa được khám phá.\n[i]%s[/i]" % Defs.MUTATION_HINT
	var r1 := _body(t1, 23, CODEX_INK)
	r1.custom_minimum_size = Vector2(520, 0)
	vl.add_child(r1)
	var vr := VBoxContainer.new()
	vr.add_theme_constant_override("separation", 14)
	vr.size = right.size
	right.add_child(vr)
	var h2 := make_label("Tiến hoá", "title", 40, CODEX_RED)
	h2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vr.add_child(h2)
	var ev := HBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 14)
	ev.add_child(_codex_thumb("wolf", true, 150.0))
	ev.add_child(make_label("→", "title", 64, CODEX_RED))
	ev.add_child(_codex_thumb("plague_wolf", evo_known, 150.0))
	vr.add_child(ev)
	var t2 := ""
	if evo_known:
		t2 = "[b][color=#6b1209]Sói Dịch[/color][/b]  Công 4 · Máu 5  (Sói + Huyết Độc)\nSau khi nọc Huyết Độc gây sát thương lần đầu, Sói tiến hoá vào đầu lượt kế tiếp, hồi đầy máu, Lây Dịch thay Săn Mồi, giữ nguyên đột biến."
	else:
		t2 = "[b][color=#6b1209]???[/color][/b]  Một dạng tiến hoá chưa từng thấy.\n[i]Chỉ kẻ mang nọc hoà máu mới có thể biến đổi.[/i]"
	var r2 := _body(t2, 23, CODEX_INK)
	r2.custom_minimum_size = Vector2(520, 0)
	vr.add_child(r2)

func show_codex(codex, start_tab: int = 0) -> void:
	for c in modal_layer.get_children():
		c.queue_free()
		modal_layer.remove_child(c)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_open = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)
	var book := TextureRect.new()
	book.texture = A.ui("codex_page") if A.ui("codex_page") != null else A.parchment_tex("codex", 800, 450, true, false, 31)
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.stretch_mode = TextureRect.STRETCH_SCALE
	book.position = Vector2(110, 84)
	book.size = Vector2(1700, 900)
	book.name = "Book"
	modal_layer.add_child(book)
	var pages := Control.new()
	pages.name = "Pages"
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.add_child(pages)
	var tabs: Array = []
	var names := ["Sinh vật", "Đặc tính", "Đột biến"]
	var cur := [start_tab]
	var build := func(i: int) -> void:
		for c in pages.get_children():
			c.queue_free()
			pages.remove_child(c)
		var left := Control.new()
		left.position = Vector2(330, 206)
		left.size = Vector2(540, 700)
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var right := Control.new()
		right.position = Vector2(1062, 206)
		right.size = Vector2(540, 700)
		right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pages.add_child(left)
		pages.add_child(right)
		match i:
			0:
				_codex_page_creatures(codex, left, right)
			1:
				_codex_page_traits(codex, left, right)
			_:
				_codex_page_mutations(codex, left, right)
		for j in tabs.size():
			(tabs[j] as Button).modulate = Color(1, 1, 1) if j == i else Color(0.62, 0.58, 0.52)
	last_options.clear()
	for i in 3:
		var tb := make_button(names[i], 250, 52, 24)
		tb.position = Vector2(560 + i * 280, 22)
		tb.set_meta("opt_id", "tab_%d" % i)
		var idx: int = i
		tb.pressed.connect(func(): build.call(idx))
		modal_layer.add_child(tb)
		tabs.append(tb)
		last_options.append(tb)
	build.call(start_tab)
	var close := make_button("Đóng sách", 220, 52, 24)
	close.position = Vector2(1920 / 2.0 - 110, 1004)
	close.set_meta("opt_id", "ok")
	modal_layer.add_child(close)
	last_options.append(close)
	_choice_result = ""
	close.pressed.connect(func(): _choice_result = "ok")
	while _choice_result == "":
		await get_tree().process_frame
	close_modal()

# ------------------------------------------------------------------ màn hình tiêu đề và kết thúc

var loading_screen: Control

func show_loading(text: String) -> void:
	loading_screen = ColorRect.new()
	(loading_screen as ColorRect).color = Color(0.02, 0.03, 0.03, 1.0)
	loading_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var l := make_label(text, "title", 64, Color(0.98, 0.84, 0.5), 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.position = Vector2(560, 480)
	l.size = Vector2(800, 100)
	loading_screen.add_child(l)
	add_child(loading_screen)

func hide_loading() -> void:
	if loading_screen != null:
		loading_screen.queue_free()
		loading_screen = null

func show_title(has_save: bool) -> String:
	title_screen = Control.new()
	title_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(title_screen)
	hud_root.visible = false
	# phòng 3D sống động làm nền; chỉ phủ một dải tối nhẹ bên trái để chữ dễ đọc
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.03, 0.03, 0.78))
	grad.set_color(1, Color(0.02, 0.03, 0.03, 0.0))
	grad.add_point(0.55, Color(0.02, 0.03, 0.03, 0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.5, 1.0)
	gt.fill_to = Vector2(0.5, 0.45)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_screen.add_child(shade)
	var t := make_label("Nghi Lễ Arcana", "title", 128, Color(0.98, 0.84, 0.5), 14)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(260, 700)
	t.size = Vector2(1400, 160)
	title_screen.add_child(t)
	var s := make_label("Một ván bài hiến tế bên bàn nghi lễ", "serif", 32, Color(0.95, 0.85, 0.7), 8)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.position = Vector2(260, 865)
	s.size = Vector2(1400, 44)
	title_screen.add_child(s)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	box.position = Vector2(1920 / 2.0 - 760, 935)
	title_screen.add_child(box)
	last_options.clear()
	var result := ""
	for o in [["start", "Bắt đầu nghi lễ"], ["codex", "Cổ thư"], ["rules", "Luật chơi"], ["quit", "Thoát"]]:
		var b := make_button(o[1], 340, 64, 26)
		b.set_meta("opt_id", o[0])
		var oid: String = o[0]
		b.pressed.connect(func(): title_action.emit(oid))
		box.add_child(b)
		last_options.append(b)
	return ""

func hide_title() -> void:
	hud_root.visible = true
	if title_screen:
		title_screen.queue_free()
		title_screen = null
	last_options.clear()

func end_screen(win: bool, detail: String) -> String:
	var v := _modal_base(720, "Chiến thắng!" if win else "Thất bại")
	var b := _body(detail, 24)
	b.custom_minimum_size = Vector2(580, 0)
	v.add_child(b)
	var r := make_button("Chơi lại", 300, 66, 28)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.set_meta("opt_id", "restart")
	v.add_child(r)
	var c := make_button("Cổ thư", 300, 54, 22)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.set_meta("opt_id", "codex")
	v.add_child(c)
	last_options = [r, c]
	_choice_result = ""
	r.pressed.connect(func(): _choice_result = "restart")
	c.pressed.connect(func(): _choice_result = "codex")
	_center_panel()
	while _choice_result == "":
		await get_tree().process_frame
	var res := _choice_result
	if res == "restart":
		close_modal()
	else:
		modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	return res
