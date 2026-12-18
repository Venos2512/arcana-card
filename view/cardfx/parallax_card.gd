class_name ParallaxCard
extends Node3D
## Thẻ có ô tranh parallax (shader card_parallax.gdshader).
## Không gian cục bộ: mặt thẻ nằm trên XY, quay về +Z (phía camera); -Z đi vào trong thẻ.
## Cây node: ParallaxCard -> lift (chuỗi triệu hồi điều khiển) -> pivot (nghiêng theo chuột, lắc nhẹ) -> face, edge.
## Tranh lấy từ res://assets/art/cardfx/<id>/: frame, bg, mid, fg, depth (.png) + window.json.
## window.json có thể chứa "outline" (đường bao thẻ, từ tools/cardfx/make_frame_cutout.py): cạnh dày và mặt sau dựng theo nó.
## frame_n.png / frame_h.png (tuỳ chọn) là normal map và depth map (displacement) của khung, sinh bằng tools/cardfx/make_frame_normal.py.

const DIR := "res://assets/art/cardfx/"
const T := 0.02
const MID_DEPTH := 0.06
const BG_DEPTH := 0.16
const FG_DEPTH := -0.02
const SHADER := preload("res://view/cardfx/card_parallax.gdshader")
const A = preload("res://view/cardfx/cardfx_art.gd")

var W := 0.95
var L := 1.425
var art_id := ""
var frame_tex: Texture2D
var mid_tex: Texture2D
var window_uv := Rect2(0.08, 0.07, 0.84, 0.6)   ## ô tranh theo UV, gốc trên-trái
var overscan := 0.06
var outline_uv := PackedVector2Array()   ## đường bao thẻ theo UV (gốc trên-trái), từ make_frame_cutout.py

var mat: ShaderMaterial
var lift: Node3D
var pivot: Node3D
var face: MeshInstance3D
var edge: MeshInstance3D
var back: MeshInstance3D

var tilt_input := Vector2.ZERO   ## -1..1, chủ gán mỗi khung
var user_rot := Vector2.ZERO     ## xoay do người chơi kéo chuột (độ): x = quanh trục đứng, y = ngửa/cúi
var tilt_deg := 14.0
var floating := true
var hovered := false
var _tilt := Vector2.ZERO
var _hover := 0.0
var _t := 0.0


static func create(id: String) -> ParallaxCard:
	var c := ParallaxCard.new()
	c.name = "ParallaxCard_" + id
	c._build(id)
	return c


func _build(id: String) -> void:
	art_id = id
	var d := DIR + id + "/"
	frame_tex = load(d + "frame.png")
	var bg: Texture2D = load(d + "bg.png")
	mid_tex = load(d + "mid.png") if ResourceLoader.exists(d + "mid.png") else null
	var fg: Texture2D = load(d + "fg.png") if ResourceLoader.exists(d + "fg.png") else null
	var depth: Texture2D = load(d + "depth.png") if ResourceLoader.exists(d + "depth.png") else null
	var fnrm: Texture2D = load(d + "frame_n.png") if ResourceLoader.exists(d + "frame_n.png") else null
	var fh: Texture2D = load(d + "frame_h.png") if ResourceLoader.exists(d + "frame_h.png") else null
	if FileAccess.file_exists(d + "window.json"):
		var js = JSON.parse_string(FileAccess.get_file_as_string(d + "window.json"))
		if js is Dictionary and js.has("uv"):
			var u: Array = js["uv"]
			window_uv = Rect2(u[0], u[1], u[2], u[3])
			overscan = float(js.get("overscan", overscan))
			if js.has("outline"):
				for q in js["outline"]:
					outline_uv.append(Vector2(q[0], q[1]))
	if frame_tex:
		L = W * float(frame_tex.get_height()) / float(frame_tex.get_width())

	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("frame_tex", frame_tex)
	mat.set_shader_parameter("bg_tex", bg)
	mat.set_shader_parameter("mid_tex", mid_tex)
	mat.set_shader_parameter("fg_tex", fg)
	mat.set_shader_parameter("depth_tex", depth)
	mat.set_shader_parameter("frame_normal", fnrm)
	mat.set_shader_parameter("has_frame_normal", fnrm != null)
	mat.set_shader_parameter("frame_height", fh)
	mat.set_shader_parameter("has_frame_height", fh != null)
	mat.set_shader_parameter("has_mid", mid_tex != null)
	mat.set_shader_parameter("has_fg", fg != null)
	mat.set_shader_parameter("has_depth", depth != null)
	mat.set_shader_parameter("window", Vector4(window_uv.position.x, window_uv.position.y, window_uv.size.x, window_uv.size.y))
	mat.set_shader_parameter("card_size", Vector2(W, L))
	mat.set_shader_parameter("overscan", overscan)
	mat.set_shader_parameter("bg_depth", BG_DEPTH)
	mat.set_shader_parameter("mid_depth", MID_DEPTH)
	mat.set_shader_parameter("fg_depth", FG_DEPTH)

	lift = Node3D.new()
	lift.name = "Lift"
	add_child(lift)
	pivot = Node3D.new()
	pivot.name = "Pivot"
	lift.add_child(pivot)

	face = MeshInstance3D.new()
	face.name = "Face"
	var q := QuadMesh.new()
	q.size = Vector2(W, L)
	if fh:
		# lưới đủ mịn cho displacement (~9 px ảnh khung mỗi ô)
		q.subdivide_width = 160
		q.subdivide_depth = int(160.0 * L / W)
	face.mesh = q
	face.material_override = mat
	# lớp tranh vẽ "bên trong" thẻ: nới AABB để không bị cull sớm
	face.extra_cull_margin = 0.5
	pivot.add_child(face)

	# cạnh dày + mặt sau: dựng theo đường bao thẻ (nếu có), không thì hình chữ nhật
	var pts := _outline_local()
	edge = MeshInstance3D.new()
	edge.name = "Edge"
	edge.mesh = _wall_mesh(pts)
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.07, 0.065, 0.07)
	em.roughness = 0.55
	em.metallic = 0.3
	em.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge.material_override = em
	pivot.add_child(edge)

	# mặt sau: lưng thẻ chung của game, cắt theo đường bao
	back = MeshInstance3D.new()
	back.name = "Back"
	back.mesh = _cap_mesh(pts)
	var bkm := StandardMaterial3D.new()
	bkm.albedo_texture = A.card_back_tex()
	bkm.roughness = 0.6
	bkm.emission_enabled = true
	bkm.emission_texture = bkm.albedo_texture
	bkm.emission_energy_multiplier = 0.25
	back.material_override = bkm
	pivot.add_child(back)
	_place_edge(0.0)


func _place_edge(bob: float) -> void:
	edge.position = Vector3(0, bob, -0.0015)
	if back:
		back.position = Vector3(0, bob, -T - 0.0015)


## Đường bao thẻ trong không gian mặt thẻ (Y lên), ngược chiều kim đồng hồ.
func _outline_local() -> PackedVector2Array:
	var pts := PackedVector2Array()
	if outline_uv.size() >= 3:
		for u in outline_uv:
			pts.append(Vector2((u.x - 0.5) * W, (0.5 - u.y) * L))
	else:
		var hw := W * 0.4975
		var hl := L * 0.4975
		pts = PackedVector2Array([Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(hw, hl), Vector2(-hw, hl)])
	if not Geometry2D.is_polygon_clockwise(pts):
		return pts
	pts.reverse()
	return pts


## Thành bên: dải tứ giác chạy quanh đường bao, từ z = 0 xuống z = -T (gốc của edge).
func _wall_mesh(pts: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var d := (b - a).normalized()
		var nrm := Vector3(d.y, -d.x, 0.0)   # pháp tuyến hướng ra ngoài (đa giác ngược chiều kim đồng hồ)
		var a0 := Vector3(a.x, a.y, 0.0)
		var b0 := Vector3(b.x, b.y, 0.0)
		var a1 := Vector3(a.x, a.y, -T)
		var b1 := Vector3(b.x, b.y, -T)
		for v in [a0, a1, b1, a0, b1, b0]:
			st.set_normal(nrm)
			st.add_vertex(v)
	return st.commit()


## Mặt sau phẳng theo đường bao, quay về -Z; UV lật ngang để ảnh lưng thẻ đọc đúng khi nhìn từ sau.
func _cap_mesh(pts: PackedVector2Array) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, idx.size(), 3):
		for j in [idx[k], idx[k + 1], idx[k + 2]]:
			var p := pts[j]
			st.set_normal(Vector3(0, 0, -1))
			st.set_uv(Vector2(0.5 - p.x / W, 0.5 - p.y / L))
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	return st.commit()


# ------------------------------------------------------------------ hình học

## Ô cửa sổ trong không gian mặt thẻ (xmin, ymin, xmax, ymax), Y hướng lên.
func window_rect_local() -> Vector4:
	var w := window_uv
	return Vector4((w.position.x - 0.5) * W, (0.5 - w.end.y) * L, (w.end.x - 0.5) * W, (0.5 - w.position.y) * L)


## Toàn bộ canvas của lớp mid, nằm trên mặt phẳng z = -MID_DEPTH (cục bộ mặt thẻ). Trả về Rect2 (gốc dưới-trái, Y lên).
func mid_canvas_local() -> Rect2:
	var r := window_rect_local()
	var s := 1.0 + overscan
	var cx := (r.x + r.z) * 0.5
	var cy := (r.y + r.w) * 0.5
	var w := (r.z - r.x) * s
	var h := (r.w - r.y) * s
	return Rect2(cx - w * 0.5, cy - h * 0.5, w, h)


# ------------------------------------------------------------------ điều khiển shader

func set_param(n: StringName, v) -> void:
	mat.set_shader_parameter(n, v)


func reset_state() -> void:
	for n in [&"charge", &"portal", &"mid_hide", &"burn"]:
		mat.set_shader_parameter(n, 0.0)
	lift.position = Vector3.ZERO
	lift.rotation = Vector3.ZERO
	lift.scale = Vector3.ONE
	floating = true
	face.visible = true
	edge.visible = true
	back.visible = true
	user_rot = Vector2.ZERO


func _process(delta: float) -> void:
	_t += delta
	_tilt = _tilt.lerp(tilt_input, clampf(delta * 9.0, 0.0, 1.0))
	_hover = move_toward(_hover, 1.0 if hovered else 0.0, delta * 4.0)
	mat.set_shader_parameter("hover", _hover)
	var bob := sin(_t * 1.3) * 0.012 if floating else 0.0
	var sway := Vector2(sin(_t * 0.7) * 1.2, sin(_t * 0.9 + 1.0)) if floating else Vector2.ZERO
	# chuột sang phải -> mép phải lùi ra sau (quay quanh Y dương); chuột lên -> mép trên lùi ra sau
	pivot.rotation_degrees = Vector3(-_tilt.y * tilt_deg - sway.y + user_rot.y, _tilt.x * tilt_deg + sway.x + user_rot.x, 0.0)
	face.position = Vector3(0, bob, 0)
	_place_edge(bob)
