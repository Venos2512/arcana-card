extends Control
## Mặt thẻ Arcana kiểu T3-A: giấy da, số La Mã lớn, minh hoạ mực, vạch phân cách, tên, ký hiệu đặc tính,
## vuốt (công) và tim (máu, số nằm TRONG tim), giọt máu (giá).
## info["board"] = true: bản "thẻ nằm trong làn": minh hoạ mờ như vết in, công và máu rất lớn ở mép trước.
## Thiết kế trên hệ 1024x1536 rồi co theo kích thước thực.

const A = preload("res://view/art.gd")
const Defs = preload("res://core/defs.gd")

const DESIGN := Vector2(1024, 1536)
const INK := Color(0.07, 0.05, 0.04)
const INK_SOFT := Color(0.22, 0.15, 0.10)
const BLOOD := Color(0.46, 0.06, 0.05)
const VENOM := Color(0.18, 0.46, 0.22)
const IVORY := Color(0.99, 0.95, 0.82)

var k := 0.5
var info := {}
var _board := false
var _paper: TextureRect
var _deco: Control
var _ill: TextureRect
var _numeral: Label
var _name: Label
var _atk_l: Label
var _hp_l: Label
var _cost_l: Label
var _traits: Control
var _enemy := false
var _cost := 0
var _show_cost := true
var _hp_hurt := false

static var _ink_shader: Shader

func _init(px_w: float = 512.0) -> void:
	k = px_w / DESIGN.x
	custom_minimum_size = DESIGN * k
	size = DESIGN * k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x * k, y * k, w * k, h * k)

func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size

func _label(kind: String, px: int, col: Color, r: Rect2, align := HORIZONTAL_ALIGNMENT_CENTER, outline: int = 0) -> Label:
	var l := Label.new()
	_place(l, r)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	A.style_label(l, kind, maxi(6, int(px * k)), col, int(outline * k), Color(0.08, 0.04, 0.03, 0.95))
	add_child(l)
	return l

func _build() -> void:
	_paper = TextureRect.new()
	_paper.texture = A.card_parchment()
	_paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper.stretch_mode = TextureRect.STRETCH_SCALE
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.modulate = Color(1.62, 1.52, 1.36)       # giấy sáng như T3-A khi nằm trong tay
	_place(_paper, _r(0, 0, DESIGN.x, DESIGN.y))
	add_child(_paper)
	_ill = TextureRect.new()
	_ill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ill.stretch_mode = TextureRect.STRETCH_SCALE
	_ill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ill)
	_deco = Control.new()
	_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_deco, _r(0, 0, DESIGN.x, DESIGN.y))
	_deco.draw.connect(_draw_deco)
	add_child(_deco)
	_numeral = _label("serif", 150, INK, _r(262, 40, 500, 170))
	_name = _label("title", 110, INK, _r(100, 958, 824, 132))
	_traits = Control.new()
	_traits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_traits)
	_atk_l = _label("num", 210, INK, _r(236, 1240, 200, 230), HORIZONTAL_ALIGNMENT_LEFT)
	_hp_l = _label("num", 150, IVORY, _r(776, 1262, 180, 180), HORIZONTAL_ALIGNMENT_CENTER, 9)
	_cost_l = _label("num", 100, BLOOD, _r(430, 1290, 164, 120))

# ------------------------------------------------------------------ vẽ bằng mực

func _poly_line(pts: PackedVector2Array, w: float, col: Color = INK) -> void:
	var sp := PackedVector2Array()
	for p in pts:
		sp.append(p * k)
	_deco.draw_polyline(sp, col, maxf(1.0, w * k), true)

func _fill(pts: PackedVector2Array, col: Color) -> void:
	var sp := PackedVector2Array()
	for p in pts:
		sp.append(p * k)
	if sp.size() >= 3:
		_deco.draw_colored_polygon(sp, col)

func _claw(o: Vector2, s: float) -> void:
	for i in 3:
		var ox := float(i) * 34.0
		var raw := [Vector2(ox + 30, 0), Vector2(ox + 44, 6), Vector2(ox + 8, 126), Vector2(ox - 6, 134), Vector2(ox - 8, 118)]
		var pts := PackedVector2Array()
		for q in raw:
			pts.append(o + (q as Vector2) * s)
		_fill(pts, INK)

func _heart_pts(c: Vector2, s: float) -> PackedVector2Array:
	var hp := PackedVector2Array()
	for i in 41:
		var t := TAU * float(i) / 40.0
		var px := 16.0 * pow(sin(t), 3.0)
		var py := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		hp.append(Vector2(c.x + px * s, c.y + py * s))
	return hp

func _draw_deco() -> void:
	var has_art := A.ui("card_parchment") != null
	if not has_art:
		# giấy dự phòng tự sinh: tự vẽ viền mực kép
		var a := Rect2(46, 46, DESIGN.x - 92, DESIGN.y - 92)
		var b := a.grow(-18)
		for rr in [a, b]:
			var r: Rect2 = rr
			var w := 6.0 if rr == a else 3.0
			_poly_line(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), w)
	var heart_col := BLOOD if not _hp_hurt else BLOOD.lerp(Color(0.18, 0.0, 0.0), 0.4)
	if _board:
		_draw_cost()
		return
	# vạch phân cách có hình thoi giữa
	var dy := 946.0
	_poly_line(PackedVector2Array([Vector2(110, dy), Vector2(DESIGN.x * 0.5 - 28, dy)]), 5.0)
	_poly_line(PackedVector2Array([Vector2(DESIGN.x * 0.5 + 28, dy), Vector2(DESIGN.x - 110, dy)]), 5.0)
	_fill(PackedVector2Array([Vector2(DESIGN.x * 0.5, dy - 14), Vector2(DESIGN.x * 0.5 + 22, dy), Vector2(DESIGN.x * 0.5, dy + 14), Vector2(DESIGN.x * 0.5 - 22, dy)]), INK)
	_claw(Vector2(100, 1296), 1.0)
	var hp2 := _heart_pts(Vector2(866, 1352), 6.4)
	_fill(hp2, heart_col)
	_poly_line(hp2, 4.0, INK)
	_draw_cost()

## Giá hiến tế: giọt máu đỏ lớn + chữ số ở góc trên trái, luôn thấy rõ (giọt rỗng + "Miễn phí" = 0).
func _draw_cost() -> void:
	if not _show_cost:
		return
	var n := _cost
	var r := Rect2(44, 128, 360, 250) if n > 0 else Rect2(44, 128, 360, 290)
	var bg := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	_fill(bg, Color(0.93, 0.86, 0.68, 0.9))
	_poly_line(bg + PackedVector2Array([bg[0]]), 5.0, Color(INK, 0.85))
	if n == 0:
		_drop_empty(Vector2(224, 232), 2.2)
	else:
		_drop(Vector2(138, 258), 2.9)

func _drop_empty(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	pts.append(c + Vector2(0, -46) * s)
	var p0 := acos(26.0 / 60.0)
	for i in range(0, 25):
		var t := p0 + (TAU - 2.0 * p0) * float(i) / 24.0
		pts.append(c + (Vector2(sin(t) * 26.0, 14.0 - cos(t) * 26.0)) * s)
	_poly_line(pts + PackedVector2Array([pts[0]]), 7.0, Color(BLOOD, 0.9))

func _drop(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	pts.append(c + Vector2(0, -46) * s)
	var p0 := acos(26.0 / 60.0)
	for i in range(0, 25):
		var t := p0 + (TAU - 2.0 * p0) * float(i) / 24.0
		pts.append(c + (Vector2(sin(t) * 26.0, 14.0 - cos(t) * 26.0)) * s)
	_fill(pts, BLOOD)
	_poly_line(pts + PackedVector2Array([pts[0]]), 3.0, INK)

# ------------------------------------------------------------------ dữ liệu

static func _ink_mat() -> ShaderMaterial:
	if _ink_shader == null:
		_ink_shader = Shader.new()
		_ink_shader.code = "shader_type canvas_item;\nuniform vec4 tone : source_color = vec4(0.16,0.11,0.08,1.0);\nuniform float alpha = 1.0;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV); float g = dot(c.rgb, vec3(0.3,0.5,0.2)); COLOR = vec4(mix(tone.rgb, vec3(0.78,0.66,0.46), smoothstep(0.05,0.85,g)*0.75), c.a * alpha); }"
	var m := ShaderMaterial.new()
	m.shader = _ink_shader
	return m

func _fit_art(t: Texture2D, target: Rect2) -> void:
	var ur := A.used_rect(t)
	var sc := minf(target.size.x / ur.size.x, target.size.y / ur.size.y)
	var sz := t.get_size() * sc
	var center := ur.position + ur.size * 0.5
	var pos := target.position + target.size * 0.5 - center * sc
	_place(_ill, Rect2(pos * k, sz * k))

func set_info(i: Dictionary) -> void:
	info = i
	_board = bool(i.get("board", false))
	var id: String = i["id"]
	var d: Dictionary = Defs.CREATURES[id]
	var mutated: bool = "blood_venom" in i.get("slots", [])
	_enemy = bool(d.get("enemy", false))
	_numeral.visible = not _board
	_name.visible = not _board or _enemy
	if _board:
		_place(_name, _r(40, 640, 944, 170))
	else:
		_place(_name, _r(100, 958, 824, 132))
	_numeral.text = String(d["numeral"])
	_name.text = String(d["name"])
	var fsz := 110
	if _name.text.length() > 10:
		fsz = 88
	A.style_label(_name, "title", maxi(6, int(fsz * k)), INK)
	var t := A.card_art(id, mutated)
	_ill.texture = t
	var final_art := A.card_art_is_final(id)
	_ill.material = null if final_art else _ink_mat()
	if _ill.material != null:
		(_ill.material as ShaderMaterial).set_shader_parameter("alpha", 0.34 if _board else 1.0)
	if t != null:
		if _board:
			_fit_art(t, Rect2(80, 170, 864, 760))
			_ill.modulate = Color(1, 1, 1, 0.34 if final_art else 1.0)
		else:
			_fit_art(t, Rect2(6, 92, 1012, 880) if final_art else Rect2(60, 190, 904, 740))
			_ill.modulate = Color(0.9, 0.92, 0.98)   # bớt vàng của tông nhạt
	var atk: int = int(i.get("atk", d["atk"]))
	var hp: int = int(i.get("hp", d["hp"]))
	var mhp: int = int(i.get("max_hp", d["hp"]))
	_hp_hurt = hp < mhp
	_atk_l.text = str(atk)
	_hp_l.text = str(hp)
	_atk_l.visible = not _board
	_hp_l.visible = not _board
	if _board:
		_place(_atk_l, _r(250, 1060, 330, 400))
		A.style_label(_atk_l, "num", int(320 * k), INK)
		_place(_hp_l, _r(614, 1100, 352, 330))
		A.style_label(_hp_l, "num", int(250 * k), IVORY, int(14 * k), Color(0.08, 0.04, 0.03, 0.95))
	else:
		_place(_atk_l, _r(236, 1240, 200, 230))
		A.style_label(_atk_l, "num", int(210 * k), INK)
		_place(_hp_l, _r(776, 1262, 180, 180))
		A.style_label(_hp_l, "num", int(150 * k), IVORY, int(9 * k), Color(0.08, 0.04, 0.03, 0.95))
	_cost = int(d["cost"])
	_show_cost = not bool(d.get("token", false)) and not _enemy and not _board
	_cost_l.visible = _show_cost
	_cost_l.text = "Miễn phí" if _cost == 0 else str(_cost)
	if _cost == 0:
		_place(_cost_l, _r(44, 336, 360, 76))
		A.style_label(_cost_l, "title", maxi(6, int(74 * k)), BLOOD)
	else:
		_place(_cost_l, _r(232, 150, 160, 210))
		A.style_label(_cost_l, "num", maxi(6, int(190 * k)), BLOOD, maxi(1, int(6 * k)), Color(0.93, 0.86, 0.68, 1))
	_rebuild_traits(i)
	_deco.queue_redraw()

func _rebuild_traits(i: Dictionary) -> void:
	for c in _traits.get_children():
		_traits.remove_child(c)
		c.queue_free()
	var innate: Array = i.get("innate", [])
	var slots: Array = i.get("slots", ["", ""])
	if _board:
		var all: Array = []
		for tid in innate:
			all.append(tid)
		for s in slots:
			if s != "":
				all.append(s)
		var sz := 92.0
		var total := all.size() * (sz + 10.0)
		var x := DESIGN.x * 0.5 - total * 0.5
		for tid in all:
			_sigil(tid, Vector2(x, 936), sz, false)
			x += sz + 10.0
		return
	var sz2 := 112.0
	var y := 1112.0
	var x2 := 110.0
	for tid in innate:
		_sigil(tid, Vector2(x2, y), sz2, false)
		x2 += sz2 + 12.0
	var sx := DESIGN.x - 110.0 - sz2
	for s in [1, 0]:
		var tid2: String = slots[s] if slots.size() > s else ""
		_sigil(tid2, Vector2(sx, y), sz2, true)
		sx -= sz2 + 12.0

func _sigil(tid: String, pos: Vector2, sz: float, slot: bool) -> void:
	var p := Control.new()
	_place(p, _r(pos.x, pos.y, sz, sz))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mut := tid == "blood_venom"
	var col := VENOM if mut else INK
	p.draw.connect(func() -> void:
		var c := p.size * 0.5
		var rad := p.size.x * 0.5 - 2.0
		if slot and tid == "":
			for n in 14:
				var a0 := TAU * float(n) / 14.0
				p.draw_arc(c, rad, a0, a0 + TAU / 28.0, 6, Color(INK, 0.5), maxf(1.0, 3.0 * k), true)
		else:
			p.draw_arc(c, rad, 0.0, TAU, 40, col, maxf(1.5, 4.0 * k), true))
	_traits.add_child(p)
	if tid != "":
		var tex := A.ink_icon(tid)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(sz * k * 0.14))
			if mut:
				tr.modulate = Color(0.5, 1.0, 0.55)
			p.add_child(tr)
		else:
			var l := Label.new()
			l.text = Defs.tname(tid).substr(0, 1)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			A.style_label(l, "title", maxi(6, int(sz * 0.7 * k)), col)
			p.add_child(l)
