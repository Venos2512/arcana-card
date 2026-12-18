extends Node3D
## Cảnh chơi 3D: phòng, camera ngôi thứ nhất (nhìn quanh), thẻ, sinh vật, phát lại sự kiện, nhập liệu.
## Không quyết định luật: hỏi Battle (can_*, valid_*, transfer_*, preview) rồi phát lại sự kiện trả về.

signal battle_finished(winner: int)
signal menu_requested
signal state_changed

const Battle = preload("res://core/battle.gd")
const Defs = preload("res://core/defs.gd")
const A = preload("res://view/art.gd")
const Card3D = preload("res://view/card3d.gd")
const CreatureView = preload("res://view/creature_view.gd")
const Room = preload("res://view/room.gd")
const HudScript = preload("res://view/hud.gd")
const Fx = preload("res://view/fx.gd")

# ---- bố cục (một chỗ để chỉnh) ----
const LANE_X: Array = Room.LANE_X
const ROW_Z: Dictionary = Room.ROW_Z
const QUEUE_Z: float = Room.QUEUE_Z
const CARD_Y := 0.026
const QUEUE_SCALE := 1.45
const FIG_Z := -0.27
const CAM_POS: Vector3 = Room.CAMERA_PLAY_POS
const CAM_TARGET: Vector3 = Room.CAMERA_PLAY_TARGET
const CAM_FOV: float = Room.CAMERA_PLAY_FOV
const HAND_D := 2.1
const HAND_CY := -1.12
const HAND_TILT := 78.0
const HAND_SCALE := 0.52
const SUMMONER_POS := {1: Vector3(0, 0.5, -4.5), 0: Vector3(0, 0.3, 3.0)}

const GLOW_SELECT := Color(1.0, 0.85, 0.35, 0.95)
const GLOW_SAC := Color(1.0, 0.15, 0.1, 0.95)
const GLOW_DONOR := Color(1.0, 0.45, 0.65, 0.95)
const GLOW_OK := Color(0.4, 1.0, 0.5, 0.9)

var hud
var battle
var run
var codex
var cam: Camera3D
var room
var fx
var board: Node3D
var units := {}
var hand: Array = []
var queue_vis := {}
var slot_marks := {}
var lane_lines: Array = []
var pile_root: Node3D
var pile_layers: Array = []

var state := "idle"            # idle | card | move
var sel_cid := -1
var sacs: Array = []
var move_uid := -1
var busy := false
var hints_on := true
var hover := {}
var pending_play := {}
var _preview_dirty := true
var _time := 0.0
var look := Vector2.ZERO
var look_target := Vector2.ZERO
var rmb_down := false
var rmb_travel := 0.0
var _shake := 0.0
var _slot_tex: Texture2D
var interactive := true
var _replay_guard := 0

# ------------------------------------------------------------------ khởi tạo

func setup(h) -> void:
	hud = h
	room = Room.new()
	room.name = "Room"
	add_child(room)
	room.build()
	fx = Fx.new()
	fx.name = "Fx"
	add_child(fx)
	board = Node3D.new()
	board.name = "Board"
	add_child(board)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = CAM_FOV
	cam.near = 0.1
	cam.far = 60.0
	add_child(cam)
	cam.global_transform = _base_cam_xf()
	cam.current = true
	_build_slots()
	hud.end_hover_changed.connect(func(on: bool):
		end_hover = on
		_update_threats())
	pile_root = room.get_node_or_null("DeckPile")
	if pile_root == null:
		pile_root = Node3D.new()
		room.add_child(pile_root)
	_build_pile()

func _base_cam_xf() -> Transform3D:
	var t := Transform3D(Basis.IDENTITY, CAM_POS)
	return t.looking_at(CAM_TARGET, Vector3.UP)

## Hình học làn: dùng số đo từ các khung vẽ của phòng khi Room có lane_quad/lane_center/lane_scale/queue_center, nếu không dùng hằng số cũ.
func lane_pos(side: int, lane: int) -> Vector3:
	if room != null and room.has_method("lane_center"):
		var c: Vector3 = room.lane_center(side, lane)
		return Vector3(c.x, CARD_Y, c.z)
	return Vector3(LANE_X[lane], CARD_Y, ROW_Z[side])

func lane_scale_of(side: int, lane: int) -> float:
	if room != null and room.has_method("lane_scale"):
		return float(room.lane_scale(side, lane))
	return 1.0

## Hệ số co thẻ + tượng cho vừa khung vẽ của làn (1.0 nếu phòng chưa có API làn).
func lane_fit(side: int, lane: int) -> float:
	if room != null and room.has_method("lane_size"):
		var sz: Vector2 = room.lane_size(side, lane)
		return clampf(minf(sz.x / Card3D.W, sz.y / Card3D.L), 0.5, 1.3)
	return 1.0

func lane_corners(side: int, lane: int) -> Array:
	## 4 điểm thế giới: xa-trái, xa-phải, gần-phải, gần-trái
	if room != null and room.has_method("lane_quad"):
		return room.lane_quad(side, lane)
	var cx: float = LANE_X[lane]
	var cz: float = ROW_Z[side]
	return [Vector3(cx - Card3D.W / 2, CARD_Y, cz - Card3D.L / 2), Vector3(cx + Card3D.W / 2, CARD_Y, cz - Card3D.L / 2),
		Vector3(cx + Card3D.W / 2, CARD_Y, cz + Card3D.L / 2), Vector3(cx - Card3D.W / 2, CARD_Y, cz + Card3D.L / 2)]

func queue_pos(lane: int) -> Vector3:
	if room != null and room.has_method("queue_center"):
		var c: Vector3 = room.queue_center(lane)
		return Vector3(c.x, CARD_Y, c.z)
	return Vector3(LANE_X[lane], CARD_Y, QUEUE_Z)

func _frame_tex() -> Texture2D:
	if _slot_tex:
		return _slot_tex
	var w := 128
	var h := 192
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var half := Vector2(w, h) * 0.5 - Vector2(6, 6)
	var rad := 14.0
	for y in h:
		for x in w:
			var p := Vector2(absf(x + 0.5 - w * 0.5), absf(y + 0.5 - h * 0.5)) - (half - Vector2(rad, rad))
			var d := Vector2(maxf(p.x, 0.0), maxf(p.y, 0.0)).length() + minf(maxf(p.x, p.y), 0.0) - rad
			var a := clampf(1.0 - absf(d) / 2.0, 0.0, 1.0)
			a = maxf(a, clampf(1.0 + d / 7.0, 0.0, 1.0) * (1.0 if d < 0.0 else 0.0) * 0.16)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_slot_tex = ImageTexture.create_from_image(img)
	return _slot_tex

func _build_slots() -> void:
	# khung làn do Room dựng; ở đây chỉ còn nền mờ hàng chờ
	# nền mờ cho hàng chờ
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.0, 0.0, 0.0, 0.28)
	var qb := MeshInstance3D.new()
	var qq := QuadMesh.new()
	qq.size = Vector2(5.6, 1.1)
	qb.mesh = qq
	qb.material_override = qm
	qb.rotation_degrees = Vector3(-90, 0, 0)
	qb.position = Vector3(0, 0.01, QUEUE_Z)
	qb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(qb)

func _build_pile() -> void:
	var back := A.card_back_tex()
	for i in 10:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(Card3D.W * 0.8, 0.03, Card3D.L * 0.8)
		mi.mesh = b
		var m := A.plain_mat(Color(0.2, 0.12, 0.08), 0.8)
		mi.material_override = m
		mi.position = Vector3(0, 0.02 + i * 0.032, 0)
		pile_root.add_child(mi)
		var top := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(Card3D.W * 0.8, Card3D.L * 0.8)
		top.mesh = q
		var tm := StandardMaterial3D.new()
		tm.albedo_texture = back
		tm.emission_enabled = true
		tm.emission_texture = back
		tm.emission_energy_multiplier = 0.25
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		top.material_override = tm
		top.rotation_degrees = Vector3(-90, 0, 0)
		top.position = Vector3(0, 0.0361, 0)
		mi.add_child(top)
		pile_layers.append(mi)

func _update_pile(n: int) -> void:
	var layers := clampi(int(ceil(n / 1.0)), 0, 10)
	for i in pile_layers.size():
		pile_layers[i].visible = i < layers

# ------------------------------------------------------------------ bắt đầu trận

func start_battle(b, r, cdx) -> void:
	battle = b
	run = r
	codex = cdx
	_clear_all()
	state = "idle"
	sel_cid = -1
	sacs = []
	move_uid = -1
	busy = false
	hud.set_battle_info(battle.enemy_name, Defs.ENEMIES[battle.battle_index]["title"])
	room.set_opponent(Defs.ENEMIES[battle.battle_index]["portrait"])
	hud.set_coins(run.coins if run else 0)

func _clear_all() -> void:
	for uid in units.keys():
		_free_unit_vis(uid)
	units.clear()
	for h in hand:
		h["card"].queue_free()
		if h.get("plate"):
			h["plate"].queue_free()
	hand.clear()
	for qid in queue_vis.keys():
		_free_queue_vis(qid)
	queue_vis.clear()
	hud.clear_threats()
	pending_play = {}

func _free_unit_vis(uid: int) -> void:
	if not units.has(uid):
		return
	var v: Dictionary = units[uid]
	if is_instance_valid(v["root"]):
		v["root"].queue_free()
	if is_instance_valid(v["plate"]):
		v["plate"].queue_free()

func _free_queue_vis(qid: int) -> void:
	var q: Dictionary = queue_vis[qid]
	if is_instance_valid(q["card"]):
		q["card"].queue_free()
	if is_instance_valid(q["plate"]):
		q["plate"].queue_free()

# ------------------------------------------------------------------ dựng đối tượng hiển thị

func face_info(u: Dictionary) -> Dictionary:
	return {"id": u["id"], "atk": u["atk"], "hp": u["hp"], "max_hp": u["max_hp"],
		"innate": u["innate"], "slots": u["slots"]}

func board_info(u: Dictionary) -> Dictionary:
	var d := face_info(u)
	d["board"] = true
	return d

func card_info(c: Dictionary) -> Dictionary:
	var d: Dictionary = Defs.CREATURES[c["id"]]
	return {"id": c["id"], "atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"], "innate": d["innate"], "slots": c["slots"]}

func _make_card(info: Dictionary, px: float) -> Card3D:
	var c := Card3D.new(px)
	board.add_child(c)
	c.set_info(info)
	return c

func _make_unit_vis(u: Dictionary, from_card = null, animate_in: bool = false) -> Dictionary:
	var root := Node3D.new()
	board.add_child(root)
	root.position = lane_pos(u["side"], u["lane"])
	var card: Card3D
	if from_card != null:
		card = from_card
		if card.get_parent():
			card.get_parent().remove_child(card)
		root.add_child(card)
		card.position = Vector3.ZERO
		card.rotation = Vector3.ZERO
		card.scale = Vector3.ONE
		card.set_info(board_info(u))
	else:
		card = Card3D.new(384)
		root.add_child(card)
		card.set_info(board_info(u))
	var cv := CreatureView.new()
	root.add_child(cv)
	# tượng nhỏ hơn và lùi về phía sau thẻ để không che hàng địch; địch to hơn
	cv.position = Vector3(0, Card3D.T * 0.5 + 0.002, FIG_Z if u["side"] == 1 else 0.02)
	cv.scale = Vector3.ONE * (1.1 if u["side"] == 1 else 0.8)
	root.scale = Vector3.ONE * lane_fit(u["side"], u["lane"])
	# bóng giả mềm dưới chân tượng (dùng khi tắt bóng động)
	var blob := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(0.8, 0.8)
	blob.mesh = bq
	blob.rotation_degrees = Vector3(-90, 0, 0)
	blob.position = Vector3(0, Card3D.T * 0.5 + 0.004, FIG_Z)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = A.radial_tex("blobshadow", Color(0, 0, 0, 0.55), Color(0, 0, 0, 0))
	blob.material_override = bm
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.visible = quality == 0
	blob.add_to_group("blob_shadow")
	root.add_child(blob)
	var mutated: bool = "blood_venom" in u["slots"]
	cv.lane_i = int(u["lane"])
	cv.setup(u["id"], mutated, u["side"])
	if mutated:
		cv.set_venom_amount(1.0)
	if u["poison"] != null:
		cv.set_poison_amount(1.0)
	if u["stun"]:
		cv.set_stunned(true)
	var plate: Control = hud.make_stat_token(u["side"] == 1)
	hud.update_stat_token(plate, u)
	var vis := {"uid": u["uid"], "root": root, "card": card, "cv": cv, "plate": plate, "info": u.duplicate(true)}
	units[u["uid"]] = vis
	if animate_in:
		cv.set_rise(0.0)
	return vis

func _refresh_vis(vis: Dictionary) -> void:
	var u: Dictionary = vis["info"]
	vis["card"].set_info(board_info(u))
	if vis.get("plate") is Control and vis["plate"].get_child_count() > 0:
		hud.update_stat_token(vis["plate"], u)

func _make_hand_vis(c: Dictionary) -> Dictionary:
	var card := _make_card(card_info(c), 384)
	card.key = str(c["cid"])
	var v := {"cid": c["cid"], "card": card, "data": c.duplicate(true), "hover": 0.0, "plate": null}
	hand.append(v)
	return v

func _make_queue_vis(q: Dictionary) -> Dictionary:
	var d: Dictionary = Defs.CREATURES[q["id"]]
	var info := {"id": q["id"], "atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"], "innate": d["innate"], "slots": ["", ""]}
	var card := _make_card(info, 288)
	# thẻ dựng đứng, ngửa mặt, nghiêng về phía người chơi, ở mép xa của bàn
	card.position = queue_pos(q["lane"]) + Vector3(0, Card3D.L * 0.5 * QUEUE_SCALE * sin(deg_to_rad(76.0)) + 0.03, 0)
	card.rotation_degrees = Vector3(76, 0, 0)
	card.scale = Vector3(QUEUE_SCALE, QUEUE_SCALE, QUEUE_SCALE)
	card.set_glow(Color(0.3, 0.95, 0.75, 0.55))
	var plate: Control = hud.make_stat_token(true, true)
	hud.update_stat_token(plate, {"id": q["id"], "atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"]})
	var thr: HBoxContainer = plate.get_child(0).get_node("thr")
	thr.visible = true
	thr.add_child(HudScript.Glyph.new("arrow_down", Color(0.05, 0.4, 0.33), 22))
	thr.add_child(hud.make_label("Sắp tới", "semi", 20, Color(0.04, 0.3, 0.25)))
	var v := {"qid": q["qid"], "card": card, "plate": plate, "lane": q["lane"], "id": q["id"]}
	queue_vis[q["qid"]] = v
	return v

# ------------------------------------------------------------------ tay bài

func hand_xf(i: int, n: int, hov: float) -> Transform3D:
	# quạt bài chồng lên nhau trong không gian camera; rê chuột thì nhấc lên và dựng thẳng
	var t := float(i) - (float(n) - 1.0) * 0.5
	var spacing := minf(0.44, 2.6 / maxf(float(n - 1), 1.0))
	var pos := Vector3(t * spacing, HAND_CY - hand_sink - 0.012 * t * t + hov * 0.42, -HAND_D + hov * 0.3 + 0.012 * t * t + float(i) * 0.012)
	var tilt := HAND_TILT + hov * (90.0 - HAND_TILT)
	var roll := -t * 3.5 * (1.0 - hov)
	var b := Basis.from_euler(Vector3(deg_to_rad(tilt), 0, deg_to_rad(roll)))
	var s := HAND_SCALE * (1.0 + hov * 0.35)
	b = b.scaled(Vector3(s, s, s))
	return _base_cam_xf() * Transform3D(b, pos)

func _layout_hand(animate: bool = true) -> void:
	var n := hand.size()
	for i in n:
		var v: Dictionary = hand[i]
		var target := hand_xf(i, n, v["hover"])
		var c: Card3D = v["card"]
		if animate:
			if v.get("tw") and v["tw"].is_valid():
				v["tw"].kill()
			var tw := create_tween()
			tw.tween_property(c, "transform", target, 0.28).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			v["tw"] = tw
		else:
			c.transform = target

func _find_hand(cid: int) -> Dictionary:
	for v in hand:
		if v["cid"] == cid:
			return v
	return {}

func _set_hover_card(cid: int) -> void:
	var changed := false
	for v in hand:
		var want := 0.0
		if v["cid"] == cid:
			# thẻ đang chọn chỉ nhấc nhẹ để không che làn/vật hiến tế phía sau
			want = 0.12 if v["cid"] == sel_cid else 1.0
		if v["hover"] != want:
			v["hover"] = want
			changed = true
	if changed:
		_layout_hand(true)

# ------------------------------------------------------------------ vòng lặp

func _process(delta: float) -> void:
	_time += delta
	if _pressing and not _long_done and _time - _press_time > 0.5 and battle != null:
		_long_done = true
		_on_hover(_press_pos)       # giữ lâu: hiện chi tiết (không phụ thuộc rê chuột)
	if cam == null:
		return
	# nhìn quanh: về giữa mượt khi thả chuột
	if (battle == null) != _title_on:
		_title_on = battle == null
		room.set_title_mode(_title_on)
		cam.fov = Room.TITLE_CAMERA_FOV if _title_on else CAM_FOV
	if battle == null:
		# màn hình tiêu đề: camera trôi chậm theo preset của phòng, đối thủ nhìn ra
		cam.global_transform = room.title_camera_transform(_time)
		return
	if not rmb_down:
		look_target = look_target.lerp(Vector2.ZERO, minf(1.0, delta * 2.2))
	look = look.lerp(look_target, minf(1.0, delta * 10.0))
	var base := _base_cam_xf()
	var m := get_viewport().get_mouse_position()
	var vs := get_viewport().get_visible_rect().size
	var mx := clampf(m.x / vs.x * 2.0 - 1.0, -1.0, 1.0)
	var my := clampf(m.y / vs.y * 2.0 - 1.0, -1.0, 1.0)
	var rot := Basis.from_euler(Vector3(look.y + sin(_time * 0.7) * 0.004, look.x - mx * 0.012, 0))
	var b := base.basis * rot
	var off := Vector3(mx * 0.22, -my * 0.1 + sin(_time * 0.9) * 0.025, sin(_time * 0.6) * 0.02)
	if _shake > 0.001:
		off += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake
		_shake = lerpf(_shake, 0.0, minf(1.0, delta * 9.0))
	cam.global_transform = Transform3D(b, base.origin + base.basis * off)
	_update_plates()

func shake_camera(amount: float) -> void:
	_shake = maxf(_shake, amount)

func _update_plates() -> void:
	for uid in units:
		var v: Dictionary = units[uid]
		var p: Control = v["plate"]
		if not is_instance_valid(p) or not p.visible or not p.is_inside_tree():
			continue
		var side: int = int(v["info"]["side"])
		var q := lane_corners(side, int(v["info"]["lane"]))
		var anchor: Vector3 = (q[2] + q[3]) * 0.5
		if cam.is_position_behind(anchor):
			continue
		var sp := cam.unproject_position(anchor)
		var sz := p.get_combined_minimum_size()
		p.size = sz
		if side == 1:
			# thẻ địch nằm gọn trong khung làn xa, ngay trên mép trước của khung
			p.position = Vector2(sp.x - sz.x * 0.5, sp.y - sz.y - 3)
		else:
			p.position = Vector2(sp.x - sz.x * 0.5, sp.y + 3)
	for qid in queue_vis:
		var qv: Dictionary = queue_vis[qid]
		var p2: Control = qv["plate"]
		if not is_instance_valid(p2) or not p2.is_inside_tree():
			continue
		var anchor2: Vector3 = queue_pos(qv["lane"]) + Vector3(0, 0, 0.2)
		var sp2 := cam.unproject_position(anchor2)
		var sz2 := p2.get_combined_minimum_size()
		p2.size = sz2
		p2.position = Vector2(sp2.x - sz2.x * 0.5, sp2.y + 2)

# ------------------------------------------------------------------ chọn (pick)

func _poly_has(poly: PackedVector2Array, p: Vector2) -> bool:
	return poly.size() >= 3 and Geometry2D.is_point_in_polygon(p, poly)

func slot_poly(side: int, lane: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in lane_corners(side, lane):
		pts.append(cam.unproject_position(p))
	return pts

func _pick_hand(p: Vector2) -> Dictionary:
	var order: Array = []
	for i in hand.size():
		order.append(i)
	order.reverse()
	for i in order:
		var v: Dictionary = hand[i]
		if _poly_has(v["card"].screen_poly(cam), p):
			return {"kind": "hand", "cid": v["cid"]}
	return {}

func _pick_unit(p: Vector2) -> Dictionary:
	# nhiều hình có thể chồng nhau trên màn hình: ưu tiên chạm đúng thẻ nằm trên bàn, rồi sinh vật gần camera hơn
	var best := {}
	var best_score := -1e9
	for uid in units:
		var u: Dictionary = units[uid]
		var hit_card := _poly_has(u["card"].screen_poly(cam), p)
		var hit_fig := _poly_has(u["cv"].screen_poly(cam), p)
		if not (hit_card or hit_fig):
			continue
		var sc: float = u["card"].global_position.z + (100.0 if hit_card else 0.0)
		if state != "idle" and int(u["info"]["side"]) == 0:
			sc += 50.0
		if sc > best_score:
			best_score = sc
			best = {"kind": "unit", "uid": uid, "side": u["info"]["side"], "lane": u["info"]["lane"]}
	return best

func pick(p: Vector2) -> Dictionary:
	# khi đang chọn vật hiến tế / làn thì ưu tiên sinh vật trên bàn hơn tay bài đang che phía trước
	if state != "idle":
		var ru := _pick_unit(p)
		if not ru.is_empty():
			return ru
	var rh := _pick_hand(p)
	if not rh.is_empty():
		return rh
	var ru2 := _pick_unit(p)
	if not ru2.is_empty():
		return ru2
	for lane in 4:
		if _poly_has(slot_poly(0, lane), p):
			return {"kind": "slot", "side": 0, "lane": lane}
	for lane in 4:
		if _poly_has(slot_poly(1, lane), p):
			return {"kind": "slot", "side": 1, "lane": lane}
	for qid in queue_vis:
		if _poly_has(queue_vis[qid]["card"].screen_poly(cam), p):
			return {"kind": "queue", "qid": qid}
	return {}

# toạ độ màn hình (không gian canvas) cho kiểm thử UI
func screen_of_hand(cid: int) -> Vector2:
	var v := _find_hand(cid)
	if v.is_empty():
		return Vector2(-1, -1)
	var poly: PackedVector2Array = v["card"].screen_poly(cam)
	if poly.size() < 4:
		return Vector2(-1, -1)
	# điểm trong lá bài mà thực sự chọn trúng lá này (các lá chồng lên nhau trong quạt bài)
	for fy in [0.55, 0.7, 0.4, 0.85, 0.25]:
		for fx in [0.5, 0.35, 0.65, 0.2, 0.8]:
			var top: Vector2 = poly[0].lerp(poly[1], fx)
			var bot: Vector2 = poly[3].lerp(poly[2], fx)
			var pt := top.lerp(bot, fy)
			var r := pick(pt)
			if r.get("kind", "") == "hand" and r.get("cid", -1) == cid:
				return pt
	return _poly_center(poly, 0.62)

func screen_of_unit(uid: int) -> Vector2:
	if not units.has(uid):
		return Vector2(-1, -1)
	var u: Dictionary = units[uid]
	var cands: Array = []
	var cpoly: PackedVector2Array = u["card"].screen_poly(cam)
	if cpoly.size() >= 4:
		cands.append(_poly_center(cpoly))
		cands.append(cpoly[0].lerp(cpoly[2], 0.3))
		cands.append(cpoly[0].lerp(cpoly[2], 0.7))
	var fpoly: PackedVector2Array = u["cv"].screen_poly(cam)
	if fpoly.size() >= 4:
		cands.append(_poly_center(fpoly))
	for c in cands:
		var r := pick(c)
		if r.get("kind", "") == "unit" and r.get("uid", -1) == uid:
			return c
	return Vector2(-1, -1) if cands.is_empty() else cands[0]

func screen_of_slot(side: int, lane: int) -> Vector2:
	return _poly_center(slot_poly(side, lane), 0.7)

func _poly_center(poly: PackedVector2Array, lower: float = 0.5) -> Vector2:
	if poly.size() < 4:
		return Vector2(-1, -1)
	var c := Vector2.ZERO
	for p in poly:
		c += p
	c /= poly.size()
	return c

func is_idle() -> bool:
	return battle != null and not busy and not hud.modal_open and battle.phase == "player"

# ------------------------------------------------------------------ nhập liệu

func _input(event: InputEvent) -> void:
	if battle == null or not interactive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				rmb_down = true
				rmb_travel = 0.0
			else:
				var was := rmb_down
				rmb_down = false
				if was and rmb_travel < 7.0 and not hud.modal_open:
					_cancel_action()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if rmb_down:
			rmb_travel += mm.relative.length()
			if rmb_travel >= 7.0:
				look_target.x = clampf(look_target.x - mm.relative.x * 0.0035, -0.6, 0.6)
				look_target.y = clampf(look_target.y - mm.relative.y * 0.0035, -0.32, 0.32)
		else:
			_on_hover(mm.position)
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_ESCAPE:
				if hud.modal_open:
					hud.cancel_choice()
				elif state != "idle":
					_cancel_action()
				elif not busy:
					menu_requested.emit()
			elif k.keycode == KEY_T and not hud.modal_open:
				threat_always = not threat_always
				_update_threats()
			elif k.keycode == KEY_SPACE and not hud.modal_open:
				if busy:
					Engine.time_scale = 3.5
				elif state == "idle" or true:
					request_end_turn()
				get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if battle == null or not interactive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if busy:
				Engine.time_scale = 3.5
				return
			if hud.modal_open or battle.phase != "player":
				return
			# chạm: hành động khi nhả tay; giữ lâu (0,5 giây) = xem chi tiết thay vì bấm
			_press_pos = mb.position
			_press_time = _time
			_pressing = true
			_long_done = false
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _pressing:
			_pressing = false
			if _long_done or hud.modal_open or battle.phase != "player" or busy:
				return
			if mb.position.distance_to(_press_pos) < 24.0:
				_on_left_click(_press_pos)

func _on_hover(pos: Vector2) -> void:
	if hud.modal_open:
		hud.hide_tooltip()
		return
	var tl: Array = hud.threat_lines_at(pos)
	if not tl.is_empty():
		hud.hide_tooltip()
		hud.show_text_tip(tl, pos)
		return
	hud.hide_text_tip()
	var p := pick(pos)
	hover = p
	var hover_cid := -1
	if p.get("kind", "") == "hand":
		hover_cid = p["cid"]
	if not busy:
		_set_hover_card(hover_cid if sel_cid < 0 else sel_cid)
	_show_tip_for(p, pos)

func _show_tip_for(p: Dictionary, pos: Vector2) -> void:
	if p.is_empty():
		hud.hide_tooltip()
		return
	var on_left := pos.x > 960.0
	match p["kind"]:
		"hand":
			var v := _find_hand(p["cid"])
			if v.is_empty():
				return
			var inf := card_info(v["data"])
			var d: Dictionary = Defs.CREATURES[v["data"]["id"]]
			var extra: Array = []
			if int(d["cost"]) > 0:
				extra.append("[b][color=#ff8a7a]Chi phí[/color][/b]: hiến tế %d sinh vật (kể cả vừa triệu hồi)." % int(d["cost"]))
			else:
				extra.append("[b][color=#9fe08a]Chi phí[/color][/b]: miễn phí, đặt vào làn trống.")
			if d["marked"]:
				extra.append("[b][color=#f2c75a]Có dấu hiến tế[/color][/b]: khi bị hiến tế có thể truyền đặc tính bẩm sinh.")
			hud.show_tooltip(inf, on_left, extra)
		"unit":
			var u: Dictionary = units[p["uid"]]["info"]
			var inf2 := face_info(u)
			inf2["poison"] = u["poison"]
			inf2["stun"] = u["stun"]
			inf2["shield"] = u["shield"]
			inf2["evo"] = battle.evolution_progress(u) if u["side"] == 0 else ""
			var extra2: Array = []
			if u["side"] == 0:
				if battle.is_eligible(u):
					extra2.append("[color=#9fe08a]Có thể hiến tế lượt này.[/color]")
				else:
					extra2.append("[color=#ff9a8a]Vào bàn lượt này: chưa thể hiến tế.[/color]")
				if Defs.CREATURES[u["id"]]["marked"]:
					extra2.append("[b][color=#f2c75a]Có dấu hiến tế[/color][/b]")
			hud.show_tooltip(inf2, on_left, extra2)
		"queue":
			var q: Dictionary = queue_vis[p["qid"]]
			var d2: Dictionary = Defs.CREATURES[q["id"]]
			hud.show_tooltip({"id": q["id"], "atk": d2["atk"], "hp": d2["hp"], "max_hp": d2["hp"], "innate": d2["innate"], "slots": ["", ""]}, on_left,
				["[b][color=#ff9a8a]Sắp vào làn %d[/color][/b] ở lượt địch. Nếu làn còn bị chiếm thì chờ." % (q["lane"] + 1)])
		_:
			hud.hide_tooltip()

func _cancel_action() -> void:
	if state == "idle":
		return
	_clear_selection()
	hud.toast("Đã huỷ.", false)

func _clear_selection() -> void:
	state = "idle"
	sel_cid = -1
	sacs = []
	move_uid = -1
	_set_hover_card(-1)
	_after_change()

func request_end_turn() -> void:
	if busy or hud.modal_open or battle == null or battle.phase != "player":
		return
	if state != "idle":
		_clear_selection()
	busy = true
	hud.hide_tooltip()
	var evs: Array = battle.end_turn()
	await replay(evs)

func _on_left_click(pos: Vector2) -> void:
	var p := pick(pos)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play("click", -8.0)
	match state:
		"idle":
			if p.is_empty():
				return
			if p["kind"] == "hand":
				_select_card(p["cid"])
			elif p["kind"] == "unit" and p["side"] == 0:
				_select_move(p["uid"])
			elif p["kind"] == "unit" or p["kind"] == "queue":
				pass
		"card":
			_click_in_card_state(p)
		"move":
			_click_in_move_state(p)

func _select_card(cid: int) -> void:
	var r: Dictionary = battle.can_play_card(cid)
	if not r["ok"]:
		_deny(r["reason"])
		return
	sel_cid = cid
	sacs = []
	state = "card"
	_set_hover_card(cid)
	_after_change()

func _select_move(uid: int) -> void:
	var r: Dictionary = battle.can_move(uid)
	if not r["ok"]:
		_deny(r["reason"])
		return
	move_uid = uid
	state = "move"
	_after_change()

func _deny(reason: String) -> void:
	hud.toast(reason, true)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play("deny", -4.0)

func _click_in_card_state(p: Dictionary) -> void:
	var card: Dictionary = battle.find_card(sel_cid)
	var cost: int = battle.card_cost(card)
	if p.is_empty():
		return
	if p["kind"] == "hand":
		if p["cid"] == sel_cid:
			_clear_selection()
		else:
			var r: Dictionary = battle.can_play_card(p["cid"])
			if r["ok"]:
				sel_cid = p["cid"]
				sacs = []
				_set_hover_card(sel_cid)
				_after_change()
			else:
				_deny(r["reason"])
		return
	if p["kind"] == "unit":
		if p["side"] != 0:
			_deny("Đó là sinh vật của kẻ địch.")
			return
		var uid: int = p["uid"]
		var u: Dictionary = battle.unit(uid)
		if cost > 0 and uid in sacs:
			if sacs.size() == cost:
				_try_place(u["lane"])
			else:
				sacs.erase(uid)
				_after_change()
			return
		if cost == 0:
			_deny("Làn này đang có sinh vật. Chọn một làn trống.")
			return
		if sacs.size() >= cost:
			_deny("Đã đủ %d vật hiến tế. Hãy chọn làn." % cost)
			return
		sacs.append(uid)
		_after_change()
		return
	if p["kind"] == "slot":
		if p["side"] != 0:
			_deny("Chỉ được đặt vào làn của bạn.")
			return
		_try_place(p["lane"])

func _click_in_move_state(p: Dictionary) -> void:
	if p.is_empty():
		_clear_selection()
		return
	var lane := -1
	if p["kind"] == "slot" and p["side"] == 0:
		lane = p["lane"]
	elif p["kind"] == "unit" and p["side"] == 0:
		if p["uid"] == move_uid:
			_clear_selection()
			return
		_select_move(p["uid"])
		return
	if lane < 0:
		_deny("Chọn một làn kề đang trống.")
		return
	if not (lane in battle.move_targets(move_uid)):
		_deny("Chỉ được sang làn kề đang trống.")
		return
	busy = true
	var uid := move_uid
	_clear_selection_silent()
	var r: Dictionary = battle.move_unit(uid, lane)
	await replay(r["events"])

func _clear_selection_silent() -> void:
	state = "idle"
	sel_cid = -1
	sacs = []
	move_uid = -1

# ------------------------------------------------------------------ chuỗi nghi lễ (thuần giao diện, mọi luật do Battle)

func _try_place(lane: int) -> void:
	var card: Dictionary = battle.find_card(sel_cid)
	var cost: int = battle.card_cost(card)
	if sacs.size() < cost:
		_deny("Cần chọn đủ %d vật hiến tế trước (đang có %d)." % [cost, sacs.size()])
		return
	if not (lane in battle.valid_lanes(sacs)):
		_deny("Làn này đang có sinh vật mà bạn không hiến tế. Chọn làn trống hoặc làn vừa giải phóng.")
		return
	busy = true            # khoá nhập liệu trong lúc hỏi đáp
	var tr: Dictionary = {}
	var opts: Array = battle.transfer_options(card, sacs)
	if not opts.is_empty():
		var choices: Array = []
		for t in opts:
			var donors := ""
			for uid in sacs:
				var d: Dictionary = battle.unit(uid)
				if Defs.CREATURES[d["id"]]["marked"] and t in Defs.CREATURES[d["id"]]["innate"]:
					donors = Defs.cname(d["id"])
			choices.append({"id": t, "kind": "sigil", "trait": t, "label": "Truyền %s" % Defs.tname(t), "sub": "Từ %s: %s" % [donors, Defs.TRAITS[t]["text"]]})
		choices.append({"id": "__none", "kind": "text", "label": "Không truyền đặc tính", "sub": "Giữ nguyên %s." % Defs.cname(card["id"])})
		var pick_t: String = await hud.ask_cards("Truyền đặc tính", "Mỗi nghi lễ truyền tối đa một đặc tính bẩm sinh của vật hiến tế có dấu sang [b]%s[/b]." % Defs.cname(card["id"]), choices, 1000.0)
		if pick_t == "__cancel":
			busy = false
			return
		if pick_t != "__none":
			var plan: Dictionary = battle.transfer_plan(card, pick_t)
			tr = {"trait": pick_t, "mutate": false, "slot": -1}
			if plan["mutation"]:
				var known: bool = codex != null and codex.has("mutations", Defs.MUTATION_ID)
				var body := ""
				if known:
					body = "[b][color=#8a1a12]%s[/color][/b]: %s\n\nTruyền %s sẽ ghép với %s của %s." % [Defs.tname(Defs.MUTATION_ID), Defs.TRAITS[Defs.MUTATION_ID]["text"], Defs.tname(pick_t), Defs.tname(plan["partner"]), Defs.cname(card["id"])]
				else:
					body = "[b][color=#8a1a12]???[/color][/b]: một đột biến chưa từng thấy.\n[i]%s[/i]\n\nBộ phận bị biến đổi: [b]%s[/b] của %s." % [Defs.MUTATION_HINT, Defs.CREATURES[card["id"]]["part"], Defs.cname(card["id"])]
				var mo: Array = [
					{"id": "accept", "kind": "text", "label": "Chấp nhận đột biến", "sub": "Các đặc tính thừa hưởng của cặp bị tiêu thụ; đột biến chiếm MỘT ô."},
					{"id": "decline", "kind": "text", "label": "Từ chối: truyền như thường", "sub": "%s được truyền như một đặc tính bình thường." % Defs.tname(pick_t)},
				]
				var hdr: Control = hud.mutation_header(card["id"], pick_t, plan["partner"], Defs.MUTATION_ID if known else "")
				var ans: String = await hud.ask_cards("Đột biến!", body, mo, 980.0, hdr)
				if ans == "__cancel":
					busy = false
					return
				if ans == "accept":
					tr["mutate"] = true
					if plan["mut_slot"] < 0:
						var sl := await _ask_slot(card, "Chọn ô để Huyết Độc thay thế")
						if sl == -9:
							busy = false
							return
						tr["slot"] = sl
			if not tr["mutate"] and plan["plain_slot"] < 0:
				var sl2 := await _ask_slot(card, "Cả hai ô đã đầy: chọn ô bị thay bằng %s" % Defs.tname(pick_t), true)
				if sl2 == -9:
					busy = false
					return
				if sl2 == -2:
					tr = {}
				else:
					tr["slot"] = sl2
	var sac_copy := sacs.duplicate()
	var cid := sel_cid
	_clear_selection_silent()
	_set_hover_card(-1)
	hud.set_blood(0, 0)
	var res: Dictionary = battle.play_card(cid, lane, sac_copy, tr)
	if not res["ok"]:
		busy = false
		_deny(res["reason"])
		_after_change()
		return
	await replay(res["events"])

## Trả về 0/1 (ô), -2 (bỏ qua truyền) hoặc -9 (huỷ cả nghi lễ).
func _ask_slot(card: Dictionary, title: String, allow_skip: bool = false) -> int:
	var opts: Array = []
	for i in 2:
		var cur: String = card["slots"][i]
		opts.append({"id": str(i), "label": "Ô %d: thay %s" % [i + 1, Defs.tname(cur) if cur != "" else "trống"], "sub": Defs.TRAITS[cur]["text"] if cur != "" else "", "icon": cur})
	if allow_skip:
		opts.append({"id": "skip", "label": "Hủy truyền (giữ nguyên các ô)", "sub": "Vẫn triệu hồi, không truyền đặc tính."})
	var r: String = await hud.ask_choice("Ô thừa hưởng", title, opts)
	if r == "__cancel":
		return -9
	if r == "skip":
		return -2
	return int(r)

# ------------------------------------------------------------------ highlight + HUD sau mỗi thay đổi

func _after_change() -> void:
	hud.set_cancel_visible(state != "idle")
	_refresh_highlights()
	_update_prompt()
	_update_threats()
	state_changed.emit()

func _set_slot(side: int, lane: int, col: Color) -> void:
	if room != null and room.has_method("set_lane_glow"):
		room.set_lane_glow(side, lane, Color(col.r, col.g, col.b, 1.0), 1.0 if col.a > 0.8 else 0.0)

func _refresh_highlights() -> void:
	var want_sink := 0.28 if (sel_cid >= 0 and state == "card") else 0.0
	if absf(want_sink - hand_sink) > 0.001:
		hand_sink = want_sink
		_layout_hand(true)
	for side in [0, 1]:
		for lane in 4:
			_set_slot(side, lane, Color(0.9, 0.5, 0.18, 0.42) if side == 0 else Color(0.7, 0.25, 0.3, 0.32))
	for uid in units:
		var v: Dictionary = units[uid]
		v["card"].set_glow(Color(0, 0, 0, 0))
		v["cv"].set_rim(Color(1, 0.8, 0.3), 0.0)
	for v in hand:
		var playable: bool = battle.can_play_card(v["cid"])["ok"] if battle and battle.phase == "player" and not busy else false
		v["card"].set_dim(battle != null and battle.phase == "player" and v["cid"] != sel_cid and not battle.can_play_card(v["cid"])["ok"])
		v["card"].set_glow(GLOW_SELECT if v["cid"] == sel_cid else (Color(0.85, 0.65, 0.25, 0.4) if playable and sel_cid < 0 else Color(0, 0, 0, 0)))
	if battle == null or battle.phase != "player":
		return
	if state == "card":
		var card: Dictionary = battle.find_card(sel_cid)
		var cost: int = battle.card_cost(card)
		if cost > 0:
			var elig: Array = battle.eligible_sacrifices()
			for uid in elig:
				if units.has(uid):
					var sel: bool = uid in sacs
					units[uid]["card"].set_glow(GLOW_SAC if sel else GLOW_SELECT)
					units[uid]["cv"].set_rim(GLOW_SAC if sel else GLOW_SELECT, 1.0)
					_set_slot(0, int(units[uid]["info"]["lane"]), GLOW_SAC if sel else GLOW_SELECT)
			for uid in sacs:
				var d: Dictionary = battle.unit(uid)
				if Defs.CREATURES[d["id"]]["marked"] and units.has(uid):
					units[uid]["card"].set_glow(GLOW_DONOR)
					units[uid]["cv"].set_rim(GLOW_DONOR, 1.0)
		if sacs.size() == cost:
			for l in battle.valid_lanes(sacs):
				_set_slot(0, l, Color(0.35, 1.0, 0.45, 0.9))
	elif state == "move":
		if units.has(move_uid):
			units[move_uid]["card"].set_glow(GLOW_SELECT)
			units[move_uid]["cv"].set_rim(GLOW_SELECT, 1.0)
			_set_slot(0, int(units[move_uid]["info"]["lane"]), GLOW_SELECT)
		for l in battle.move_targets(move_uid):
			_set_slot(0, l, Color(0.35, 1.0, 0.45, 0.9))
	else:
		pass

func _update_prompt() -> void:
	if battle == null:
		return
	if busy:
		hud.set_prompt("")
		hud.set_hint("")
		hud.set_blood(0, 0)
		return
	hud.set_blood(0, 0)
	match state:
		"idle":
			hud.set_prompt("Chọn một thẻ hoặc sinh vật của bạn")
		"card":
			var card: Dictionary = battle.find_card(sel_cid)
			var cost: int = battle.card_cost(card)
			var nm := Defs.cname(card["id"])
			if cost == 0:
				hud.set_prompt("%s: chọn một làn trống" % nm)
			elif sacs.size() < cost:
				hud.set_prompt("%s: chọn %d vật hiến tế (thiếu %d)" % [nm, cost, cost - sacs.size()])
				hud.set_blood(sacs.size(), cost)
			else:
				hud.set_prompt("Đủ máu: chọn làn xanh cho %s" % nm)
				hud.set_blood(sacs.size(), cost)
		"move":
			hud.set_prompt("Chọn làn kề trống để di chuyển")
	hud.set_hint(_hint_text() if hints_on else "")

func _hand_has(id: String) -> bool:
	for c in battle.hand:
		if c["id"] == id:
			return true
	return false

func _board_has(id: String, slot: String = "") -> bool:
	for u in battle.units_on(0):
		if u["id"] == id and (slot == "" or slot in u["slots"]):
			return true
	return false

## Gợi ý bám theo TRẠNG THÁI hiện tại (thẻ trên tay, sinh vật trên bàn), không theo số lượt.
func _hint_text() -> String:
	if battle == null or run == null:
		return ""
	var bi: int = battle.battle_index
	if _board_has("plague_wolf"):
		return ""
	if bi == 0:
		if _board_has("wolf", "lifesteal"):
			return "Sói mang Hút Máu: mỗi đòn trúng sẽ hồi máu cho bạn."
		if _hand_has("wolf") and _board_has("bat"):
			return "Hiến tế Dơi để gọi Sói, rồi chọn truyền Hút Máu."
		if _hand_has("bat"):
			return "Nhấp Dơi, chọn Tín Đồ hiến tế, rồi chọn làn."
		return ""
	if bi == 1:
		if _board_has("wolf", "blood_venom"):
			return "Sói Huyết Độc tiến hoá sau khi nọc gây sát thương."
		if _board_has("wolf"):
			return ""
		if _hand_has("wolf") and _board_has("viper"):
			return "Hiến tế Rắn gọi Sói: Nọc Độc gặp Hút Máu sẽ đột biến."
		if _hand_has("viper"):
			return "Hiến tế Tín Đồ để gọi Rắn Nọc Độc vào làn chưa có địch sắp tới."
	return ""

var _title_on := false
var _press_pos := Vector2.ZERO
var _press_time := 0.0
var _pressing := false
var _long_done := false
var hand_sink := 0.0           # tay bài chìm xuống khi đang chọn vật hiến tế/làn
var quality := 1               # 0 Thấp, 1 Vừa, 2 Cao

## Chất lượng đồ hoạ: Thấp = không bóng động/glow/MSAA, ít hạt, ít đèn; Vừa = chỉ đèn chính có bóng; Cao = đầy đủ.
var _warm_nodes: Array = []

## Dựng thử mọi sinh vật có mô hình, một thẻ và các hiệu ứng trước khi vào ván để biên dịch shader sớm.
func warm_up() -> void:
	var i := 0
	for id in Defs.CREATURES.keys():
		var d: Dictionary = Defs.CREATURES[id]
		var cv := CreatureView.new()
		board.add_child(cv)
		cv.position = lane_pos(0, i % 4) + Vector3(0, 0.1, 0.0)
		cv.lane_i = i % 4
		cv.setup(id, false, 0)
		cv.set_rim(Color(1, 0.8, 0.3), 1.0)
		_warm_nodes.append(cv)
		i += 1
	var mv := CreatureView.new()
	board.add_child(mv)
	mv.position = lane_pos(0, 1)
	mv.setup("wolf", true, 0)
	_warm_nodes.append(mv)
	var card := _make_card({"id": "wolf", "atk": 3, "hp": 3, "max_hp": 3, "innate": ["predator"], "slots": ["", ""]}, 384)
	card.position = lane_pos(0, 2)
	_warm_nodes.append(card)
	var p := lane_pos(0, 1) + Vector3(0, 0.3, 0)
	fx.summon_vfx(p)
	fx.evolution_vfx(p)
	fx.mutation_vfx(p)
	fx.poison_cloud(p)
	fx.heal_motes(p)
	fx.hit_sparks(p)
	fx.drip_burst(p)

func warm_up_done() -> void:
	for n in _warm_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_warm_nodes.clear()

func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	if cam == null:
		return
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED
	if room != null and room.has_method("set_quality"):
		room.set_quality(quality)
	fx.particle_mult = [0.3, 0.7, 1.0][quality]
	fx.lights_on = quality >= 1
	for b in get_tree().get_nodes_in_group("blob_shadow"):
		(b as Node3D).visible = not (room != null and room.has_method("has_dynamic_shadows") and room.has_dynamic_shadows())
var end_hover := false
var evolve_stage := ""      # "", build, burst, done (autoplay chụp theo giai đoạn)
var threat_always := false

func _update_threats() -> void:
	hud.clear_threats()
	for uid in units:
		var pl: Control = units[uid]["plate"]
		if is_instance_valid(pl) and pl.get_child_count() > 0:
			hud.set_token_threat(pl, "", Color.WHITE, false)
	if battle == null or busy or battle.phase != "player" or hud.modal_open:
		return
	var pv: Dictionary = battle.preview()
	var heavy: bool = pv["lose"] or (battle.hp[0] - int(pv["hp_after"][0])) >= 3 or int(pv["hp_after"][0]) <= 3
	if not (end_hover or threat_always or heavy):
		return
	var to_enemy := 0
	var to_me := 0
	for l in 4:
		var lane: Dictionary = pv["lanes"][l]
		var mine: Dictionary = lane["mine"]
		if not mine.is_empty() and not mine["stun"] and not mine["blocked"] and mine["dmg"] > 0:
			if mine["target"] == "summoner":
				to_enemy += int(mine["dmg"])
			else:
				var en: Dictionary = battle.unit_at(1, l)
				if not en.is_empty() and units.has(en["uid"]):
					hud.set_token_threat(units[en["uid"]]["plate"], "-%d" % int(mine["dmg"]), Color(0.1, 0.5, 0.12), bool(mine["kill"]))
		var th: Dictionary = lane["theirs"]
		if not th.is_empty() and not th["stun"] and not th["blocked"] and th["dmg"] > 0:
			if th["target"] == "summoner":
				to_me += int(th["dmg"])
			else:
				var my: Dictionary = battle.unit_at(0, l)
				if not my.is_empty() and units.has(my["uid"]):
					hud.set_token_threat(units[my["uid"]]["plate"], "-%d" % int(th["dmg"]), Color(0.75, 0.1, 0.08), bool(th["kill"]))
	hud.set_hp_threat(1, to_enemy, bool(pv["win"]))
	hud.set_hp_threat(0, to_me, bool(pv["lose"]))

# ------------------------------------------------------------------ phát lại sự kiện

func replay(evs: Array) -> void:
	busy = true
	hud.hide_tooltip()
	hud.clear_threats()
	_replay_guard += 1
	var my_guard := _replay_guard
	Engine.time_scale = 1.0
	var t0 := Time.get_ticks_msec()
	for e in evs:
		# chống kẹt: quá 60s thực thì bỏ qua hoạt ảnh còn lại
		if Time.get_ticks_msec() - t0 > 60000:
			break
		await _handle(e)
	Engine.time_scale = 1.0
	_sync_all()
	busy = false
	_after_change()
	_refresh_top()
	if battle.is_over():
		await get_tree().create_timer(0.8).timeout
		battle_finished.emit(battle.winner)

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _sfx(n: String, vol: float = 0.0, pitch: float = 1.0) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s:
		s.play(n, vol, pitch)

func _refresh_top() -> void:
	if battle == null:
		return
	hud.set_hp(battle.hp[0], battle.max_hp[0], battle.hp[1], battle.max_hp[1])
	hud.set_turn(battle.turn, "Lượt của bạn" if battle.phase == "player" else "")
	hud.set_deck(battle.deck.size())
	_update_pile(battle.deck.size())
	hud.set_end_enabled(battle.phase == "player" and not busy)
	hud.set_coins(run.coins if run else 0)
	var sp := ""
	if battle.summoner_poison[0] != null:
		sp = "Bạn Trúng Độc (%d)" % battle.summoner_poison[0]["turns"]
	hud.set_status_text(0, sp)
	var se := ""
	if battle.summoner_poison[1] != null:
		se = "Trúng Độc (%d)" % battle.summoner_poison[1]["turns"]
	hud.set_status_text(1, se)

func _handle(e: Dictionary) -> void:
	match e["t"]:
		"battle_start":
			await _h_battle_start(e)
		"turn_start":
			hud.set_turn(e["turn"], "Lượt của bạn" if e["side"] == 0 else "Lượt của địch")
			if e["side"] == 0:
				hud.banner("Lượt %d" % e["turn"], "", Color(0.95, 0.85, 0.6), 0.35)
				room.react("calm")
			else:
				hud.banner("Lượt của địch", "", Color(1, 0.55, 0.45), 0.35)
				room.react("angry")
			await _wait(0.5)
		"draw":
			await _h_draw(e)
		"queue":
			await _h_queue(e)
		"end_turn":
			hud.set_prompt("Các sinh vật tấn công...")
			hud.set_end_enabled(false)
			await _wait(0.15)
		"play":
			await _h_play(e)
		"sacrifice":
			await _h_sacrifice(e)
		"blood":
			_sfx("drip")
			await _wait(0.1)
		"spawn":
			await _h_spawn(e)
		"spawn_vanish":
			var pos := lane_pos(e["side"], e["from_lane"])
			fx.sparks(pos + Vector3(0, 0.3, 0), Color(0.8, 0.85, 1.0, 0.8), 10, 0.8, 0.05, 0.6, 0.5)
			hud.float_text(cam.unproject_position(pos + Vector3(0, 0.8, 0)), "Hết chỗ: tan biến", Color(0.8, 0.85, 1.0), 26)
			await _wait(0.45)
		"summon":
			await _h_summon(e)
		"transfer":
			await _h_transfer(e)
		"mutation":
			await _h_mutation(e)
		"arrive":
			await _h_arrive(e)
		"arrival_wait":
			if queue_vis.has(e["qid"]):
				var q: Dictionary = queue_vis[e["qid"]]
				hud.float_text(cam.unproject_position(q["card"].global_position + Vector3(0, 0.5, 0)), "Chờ làn trống", Color(1, 0.8, 0.5), 26)
				var tw := create_tween()
				tw.tween_property(q["card"], "position:x", q["card"].position.x + 0.08, 0.06)
				tw.tween_property(q["card"], "position:x", q["card"].position.x - 0.08, 0.06)
				tw.tween_property(q["card"], "position:x", q["card"].position.x, 0.06)
			await _wait(0.4)
		"attack":
			await _h_attack(e)
		"attack_skipped":
			if units.has(e["uid"]):
				var v: Dictionary = units[e["uid"]]
				v["info"]["stun"] = false
				v["cv"].set_stunned(false)
				_refresh_vis(v)
				hud.float_text(cam.unproject_position(v["cv"].head_point()), "Choáng: mất đòn", Color(0.7, 0.85, 1.0), 34)
				fx.stun_vfx(v["cv"].head_point())
			await _wait(0.6)
		"blocked":
			if units.has(e["uid"]):
				var v2: Dictionary = units[e["uid"]]
				v2["info"]["shield"] = false
				_refresh_vis(v2)
				fx.block_vfx(v2["cv"].mid_point())
				hud.float_text(cam.unproject_position(v2["cv"].head_point()), "Chặn!", Color(0.75, 0.9, 1.0), 40)
				_sfx("click", 2.0, 0.6)
			await _wait(0.5)
		"damage":
			await _h_damage(e)
		"heal":
			_h_heal(e)
			await _wait(0.45)
		"poison":
			await _h_poison(e)
		"poison_end":
			if e["target"] == "unit" and units.has(e["uid"]):
				units[e["uid"]]["info"]["poison"] = null
				units[e["uid"]]["cv"].set_poisoned(false)
				_refresh_vis(units[e["uid"]])
		"death":
			await _h_death(e)
		"evolve_progress":
			if units.has(e["uid"]):
				hud.float_text(cam.unproject_position(units[e["uid"]]["cv"].head_point()), "Sắp tiến hoá...", Color(1, 0.55, 0.5), 28)
				await _wait(0.5)
		"evolve":
			await _h_evolve(e)
		"move":
			await _h_move(e)
		"stun":
			if units.has(e["uid"]):
				var v3: Dictionary = units[e["uid"]]
				v3["info"]["stun"] = true
				v3["cv"].set_stunned(true)
				_refresh_vis(v3)
				fx.stun_vfx(v3["cv"].head_point())
				hud.float_text(cam.unproject_position(v3["cv"].head_point()), "Tơ Choáng!", Color(0.7, 0.85, 1.0), 34)
				_sfx("poison", -6.0, 1.6)
			await _wait(0.6)
		"web_set":
			if units.has(e["uid"]):
				hud.float_text(cam.unproject_position(units[e["uid"]]["cv"].head_point()), "Tơ đã giăng", Color(0.8, 0.9, 1.0), 28)
			await _wait(0.4)
		"moon":
			hud.banner("Trăng Máu", "Mỗi vòng bạn mất 1 máu", Color(1, 0.3, 0.3), 0.8)
			hud.vignette_pulse(Color(0.8, 0.0, 0.0), 0.9)
			room.react("angry")
			await _wait(0.9)
		"battle_end":
			room.react("lose" if e["winner"] == 0 else "hurt")
			if e["winner"] == 0:
				_sfx("win")
			else:
				_sfx("lose")
			await _wait(0.5)

func _h_battle_start(e: Dictionary) -> void:
	_shown_hp = [e["hp"][0], e["hp"][1]]
	hud.set_hp(e["hp"][0], battle.max_hp[0], e["hp"][1], battle.max_hp[1])
	hud.set_deck(e["deck_count"])
	_update_pile(e["deck_count"])
	hud.set_turn(0, "")
	hud.banner(battle.enemy_name, Defs.ENEMIES[battle.battle_index]["title"], Color(1, 0.85, 0.55), 1.1)
	room.react("arrive")
	for u in e["units"]:
		var v := _make_unit_vis(u, null, true)
		v["plate"].visible = false
	await _wait(0.5)
	# thẻ ban đầu bay từ chồng bài vào tay
	for c in e["hand"]:
		var hv := _make_hand_vis(c)
		hv["card"].global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-90), 0, 0)).scaled(Vector3(0.8, 0.8, 0.8)), pile_root.global_position + Vector3(0, 0.4, 0))
		_layout_hand(true)
		_sfx("card", -4.0, randf_range(0.95, 1.1))
		await _wait(0.16)
	# sinh vật ban đầu trồi lên
	for uid in units:
		var v2: Dictionary = units[uid]
		v2["plate"].visible = true
		fx.summon_vfx(v2["root"].global_position)
		v2["cv"].emerge(0.9)
		_sfx("summon", -4.0)
	await _wait(0.9)

func _h_draw(e: Dictionary) -> void:
	var c := {"cid": e["cid"], "id": e["id"], "slots": e["slots"]}
	var hv := _make_hand_vis(c)
	hv["card"].global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-90), 0, 0)).scaled(Vector3(0.8, 0.8, 0.8)), pile_root.global_position + Vector3(0, 0.5, 0))
	if e["from"] == "free":
		fx.sparks(pile_root.global_position + Vector3(0, 0.6, 0), Color(1, 0.8, 0.4, 0.9), 10, 0.8, 0.05, 0.5, 0.5)
	hud.set_deck(e["deck_count"])
	_update_pile(e["deck_count"])
	_sfx("card", -3.0, randf_range(0.9, 1.1))
	_layout_hand(true)
	await _wait(0.3)

func _h_queue(e: Dictionary) -> void:
	var present := {}
	for q in e["queue"]:
		present[q["qid"]] = true
		if not queue_vis.has(q["qid"]):
			var v := _make_queue_vis(q)
			v["card"].position = queue_pos(q["lane"]) + Vector3(0, 0.6, -1.5)
			var tw := create_tween()
			tw.tween_property(v["card"], "position", queue_pos(q["lane"]), 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			room.react("arrive")
	for qid in queue_vis.keys():
		if not present.has(qid):
			if not units.has(-qid):
				pass
	await _wait(0.15)

func _h_play(e: Dictionary) -> void:
	var v := _find_hand(e["cid"])
	if v.is_empty():
		return
	hand.erase(v)
	_layout_hand(true)
	var card: Card3D = v["card"]
	var hover_pos := lane_pos(0, e["lane"]) + Vector3(0, 1.25, 0.1)
	pending_play = {"cid": e["cid"], "lane": e["lane"], "card": card, "hover": hover_pos}
	var tw := create_tween()
	tw.set_parallel(true)
	var mid := (card.global_position + hover_pos) * 0.5 + Vector3(0, 0.8, 0)
	tw.tween_property(card, "global_position", hover_pos, 0.5).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "basis", Basis.from_euler(Vector3(deg_to_rad(-6), 0, 0)).scaled(Vector3.ONE), 0.5).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	card.set_glow(Color(1.0, 0.6, 0.25, 0.8))
	_sfx("card", -2.0)
	await _wait(0.5)

func _h_sacrifice(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	var target: Vector3 = pending_play.get("hover", lane_pos(0, 0) + Vector3(0, 1.2, 0))
	var pos: Vector3 = v["root"].global_position
	hud.float_text(cam.unproject_position(pos + Vector3(0, 1.0, 0)), "Hiến tế", Color(1, 0.4, 0.35), 36)
	fx.sigil(pos, 1.5)
	var kt: Tween = fx.knife_strike(pos)
	v["cv"].set_rim(Color(1, 0.1, 0.05), 1.0)
	await _wait(0.4)
	_sfx("sacrifice")
	shake_camera(0.03)
	v["cv"].shake(0.35, 0.05)
	hud.vignette_pulse(Color(0.6, 0.0, 0.0), 0.5)
	await _wait(0.3)
	var dur: float = fx.blood_stream(v["cv"].mid_point(), target, 32, 1.0)
	v["cv"].dissolve_out(0.9, Color(0.9, 0.03, 0.03))
	_fade_card(v["card"], 0.9)
	v["plate"].visible = false
	await _wait(minf(dur, 1.1))
	fx.drip_burst(target)
	if pending_play.has("card"):
		(pending_play["card"] as Card3D).set_glow(Color(1.0, 0.1, 0.1, 0.9))
	_free_unit_vis(e["uid"])
	units.erase(e["uid"])
	await _wait(0.15)

func _fade_card(card: Card3D, dur: float) -> void:
	var tw := card.create_tween()
	tw.tween_method(func(t: float):
		for c in card.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).transparency = t
		, 0.0, 1.0, dur)

func _h_spawn(e: Dictionary) -> void:
	var u: Dictionary = e["unit"]
	var from_pos := lane_pos(u["side"], e["from_lane"]) + Vector3(0, 0.6, 0)
	var v := _make_unit_vis(u, null, true)
	v["card"].scale = Vector3(0.05, 0.05, 0.05)
	v["plate"].visible = false
	var tw := create_tween()
	tw.tween_property(v["card"], "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fx.sparks(from_pos, Color(0.7, 0.8, 1.0, 0.9), 14, 1.0, 0.06, 0.8, 0.3)
	_sfx("summon", -6.0, 1.3)
	await _wait(0.3)
	v["cv"].emerge(0.7)
	fx.summon_vfx(v["root"].global_position)
	v["plate"].visible = true
	await _wait(0.55)

func _h_summon(e: Dictionary) -> void:
	var u: Dictionary = e["unit"]
	var card: Card3D = pending_play.get("card", null)
	var lane := lane_pos(0, u["lane"])
	if card != null:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(card, "global_position", lane, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "basis", Basis.IDENTITY, 0.3)
		await _wait(0.3)
		card.set_glow(Color(0, 0, 0, 0))
	var v := _make_unit_vis(u, card, true)
	pending_play = {}
	v["plate"].visible = false
	fx.summon_vfx(lane)
	_sfx("summon")
	room.react("calm")
	var tw2: Tween = v["cv"].emerge(1.0)
	await _wait(0.5)
	v["plate"].visible = true
	await _wait(0.55)

func _h_transfer(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	if e.has("unit"):
		v["info"] = e["unit"].duplicate(true)
		_refresh_vis(v)
	var pos: Vector3 = v["cv"].head_point()
	hud.float_text(cam.unproject_position(pos), "+ %s" % Defs.tname(e["trait"]), Color(1.0, 0.85, 0.4), 36)
	fx.sparks(v["cv"].mid_point(), Color(1.0, 0.8, 0.4, 0.9), 18, 1.4, 0.05, 0.8, 0.0)
	_sfx("heal", -4.0, 1.4)
	await _wait(0.55)

func _h_mutation(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	v["info"] = e["unit"].duplicate(true)
	var cv: CreatureView = v["cv"]
	_sfx("mutation")
	hud.vignette_pulse(Color(0.8, 0.0, 0.0), 0.8)
	hud.banner("Đột biến: Huyết Độc", "%s biến đổi: %s" % [Defs.cname(v["info"]["id"]), Defs.CREATURES[v["info"]["id"]]["part"]], Color(1, 0.35, 0.3), 1.2)
	cv.shake(0.7, 0.04)
	fx.mutation_vfx(cv.mid_point())
	shake_camera(0.04)
	await _wait(0.6)
	cv.change_form(v["info"]["id"], true)
	cv.hit_flash(Color(1, 0.2, 0.15), 0.7)
	cv.set_venom(true, true)
	_refresh_vis(v)
	room.react("hurt")
	await _wait(1.0)

func _h_arrive(e: Dictionary) -> void:
	var u: Dictionary = e["unit"]
	var qv: Dictionary = queue_vis.get(e["qid"], {})
	var card: Card3D = null
	var target := lane_pos(1, u["lane"])
	if not qv.is_empty():
		card = qv["card"]
		if is_instance_valid(qv["plate"]):
			qv["plate"].queue_free()
		queue_vis.erase(e["qid"])
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(card, "global_position", target + Vector3(0, 0.2, 0), 0.55).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_sfx("card", -2.0, 0.8)
		await _wait(0.55)
	var v := _make_unit_vis(u, card, true)
	v["plate"].visible = false
	fx.summon_vfx(target)
	fx.sparks(target + Vector3(0, 0.2, 0), Color(0.6, 0.2, 0.9, 0.8), 12, 1.2, 0.06, 0.8, 0.4)
	_sfx("summon", -2.0, 0.75)
	room.react("arrive")
	v["cv"].emerge(0.9)
	await _wait(0.5)
	v["plate"].visible = true
	await _wait(0.4)

func _h_attack(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	var target: Vector3
	if e["target"] == "unit" and units.has(e["target_uid"]):
		target = units[e["target_uid"]]["root"].global_position
	else:
		target = SUMMONER_POS[1 - e["side"]]
	v["cv"].lunge(target, 0.6)
	_sfx("hit", -12.0, 1.4)
	await _wait(0.3)

func _h_damage(e: Dictionary) -> void:
	var kind: String = e["kind"]
	var col := Color(1.0, 0.82, 0.4)
	if kind == "poison":
		col = Color(0.5, 1.0, 0.4)
	elif kind == "moon":
		col = Color(1.0, 0.3, 0.3)
	if e["target"] == "unit":
		if not units.has(e["uid"]):
			return
		var v: Dictionary = units[e["uid"]]
		v["info"]["hp"] = e["hp"]
		if kind == "poison" and v["info"]["poison"] != null:
			v["info"]["poison"]["turns"] = int(v["info"]["poison"]["turns"]) - 1
		_refresh_vis(v)
		var cv: CreatureView = v["cv"]
		if kind == "poison":
			cv.hit_flash(Color(0.3, 1.0, 0.25), 0.4)
			fx.poison_cloud(cv.mid_point())
			_sfx("poison")
		else:
			cv.hit_flash(Color(1, 1, 1), 0.25)
			var from_dir := Vector3(0, 0, -1) if v["info"]["side"] == 0 else Vector3(0, 0, 1)
			cv.recoil(from_dir, 0.35)
			fx.hit_sparks(cv.mid_point())
			_sfx("hit")
			shake_camera(0.012)
		hud.float_text(cam.unproject_position(cv.head_point()), "−%d" % e["amount"] if e["amount"] > 0 else "0", col, 46)
		await _wait(0.5)
	else:
		var side: int = e["side"]
		var sp: Vector3 = SUMMONER_POS[side]
		_mirror_hp(side, e["hp"])
		hud.float_text(cam.unproject_position(sp + Vector3(0, 0.6, 0)), "−%d" % e["amount"], col, 56)
		fx.hit_sparks(sp + Vector3(0, 0.4, 0), col)
		if kind == "poison":
			_sfx("poison")
		else:
			_sfx("hit", 2.0)
		if side == 0:
			shake_camera(0.05)
			hud.vignette_pulse(Color(0.7, 0.0, 0.0), 0.7)
		else:
			room.react("hurt")
		await _wait(0.55)

var _shown_hp := [12, 10]

func _mirror_hp(side: int, v: int) -> void:
	_shown_hp[side] = v
	hud.set_hp(_shown_hp[0], battle.max_hp[0], _shown_hp[1], battle.max_hp[1])

func _h_heal(e: Dictionary) -> void:
	_mirror_hp(e["side"], e["hp"])
	var sp: Vector3 = SUMMONER_POS[e["side"]]
	hud.float_text(cam.unproject_position(sp + Vector3(0, 0.6, 0)), "+%d" % e["amount"], Color(1.0, 0.45, 0.55), 50)
	fx.heal_motes(sp + Vector3(0, 0.4, 0))
	_sfx("heal")

func _h_poison(e: Dictionary) -> void:
	if e["target"] == "unit" and units.has(e["uid"]):
		var v: Dictionary = units[e["uid"]]
		v["info"]["poison"] = {"turns": e["turns"], "vampiric": e["vampiric"]}
		v["cv"].set_poisoned(true)
		_refresh_vis(v)
		fx.poison_cloud(v["cv"].mid_point())
		hud.float_text(cam.unproject_position(v["cv"].head_point()), "Trúng Độc", Color(0.55, 1.0, 0.4), 32)
		_sfx("poison", -4.0)
		await _wait(0.5)
	elif e["target"] == "summoner":
		var sp: Vector3 = SUMMONER_POS[e["side"]]
		fx.poison_cloud(sp + Vector3(0, 0.5, 0))
		hud.float_text(cam.unproject_position(sp + Vector3(0, 0.8, 0)), "Trúng Độc", Color(0.55, 1.0, 0.4), 36)
		hud.set_status_text(e["side"], "Trúng Độc (%d)" % e["turns"])
		_sfx("poison", -4.0)
		await _wait(0.5)

func _h_death(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	var col := Color(0.2, 0.2, 0.22)
	if e["cause"] == "poison":
		col = Color(0.3, 0.9, 0.2)
	v["plate"].visible = false
	# nứt rồi vỡ vụn: rung, mảnh vỡ rơi, bụi bốc lên, rồi tan
	v["cv"].shake(0.6, 0.05)
	_sfx("hit", -4.0, 0.6)
	await _wait(0.22)
	v["cv"].dissolve_out(0.8, col)
	_fade_card(v["card"], 0.8)
	var mp: Vector3 = v["cv"].mid_point()
	fx.sparks(mp, Color(0.42, 0.34, 0.26, 1.0), 26, 1.6, 0.05, 1.1, -7.0, 120)
	fx.sparks(mp + Vector3(0, -0.2, 0), Color(0.62, 0.55, 0.46, 0.55), 14, 0.5, 0.26, 1.4, 0.25, 100)
	await _wait(0.65)
	_free_unit_vis(e["uid"])
	units.erase(e["uid"])

func _h_evolve(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	var cv: CreatureView = v["cv"]
	evolve_stage = "build"
	hud.banner("Tiến hoá!", "%s  →  %s" % [Defs.cname(e["from"]), Defs.cname(e["to"])], Color(1, 0.35, 0.25), 1.0)
	_sfx("evolution")
	room.react("hurt")
	# tích tụ: run rẩy, năng lượng đỏ chỉ hiện trong lúc diễn ra, ánh sáng dâng lên
	cv.venom_pulse(2.4)
	cv.shake(1.0, 0.06)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		cv.set_flash(t * 0.35)
		cv.set_pop(1.0 + t * 0.15)
		, 0.0, 1.0, 1.0)
	fx.sparks(cv.mid_point(), Color(1, 0.3, 0.2, 1), 30, 0.8, 0.06, 1.0, 1.0, 60.0)
	hud.vignette_pulse(Color(0.8, 0.0, 0.0), 0.8)
	await _wait(1.0)
	# vụ nổ: đổi toàn bộ hình dạng
	evolve_stage = "burst"
	fx.evolution_vfx(v["root"].global_position)
	shake_camera(0.09)
	cv.set_flash(0.5)
	await _wait(0.25)
	v["info"] = e["unit"].duplicate(true)
	cv.change_form(e["to"], "blood_venom" in v["info"]["slots"])
	cv.venom_pulse(1.2)
	cv.set_pop(1.45)
	cv.set_rise(1.2)
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_method(cv.set_flash, 0.5, 0.0, 0.9)
	tw2.tween_method(cv.set_pop, 1.45, 1.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refresh_vis(v)
	await _wait(1.2)
	evolve_stage = "done"

func _h_move(e: Dictionary) -> void:
	if not units.has(e["uid"]):
		return
	var v: Dictionary = units[e["uid"]]
	var from_p: Vector3 = v["root"].position
	var to_p := lane_pos(0, e["to"])
	v["info"]["lane"] = e["to"]
	v["cv"].set_lane(int(e["to"]))
	v["root"].scale = Vector3.ONE * lane_fit(0, int(e["to"]))
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var p := from_p.lerp(to_p, t)
		p.y += sin(t * PI) * 0.35
		v["root"].position = p
		, 0.0, 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	_sfx("card", -2.0, 1.2)
	await _wait(0.42)

# ------------------------------------------------------------------ đồng bộ về trạng thái thật (chống lệch / kẹt)

func _sync_all() -> void:
	if battle == null:
		return
	# đơn vị
	for uid in units.keys():
		var alive: bool = battle.units.has(uid) and battle.units[uid]["alive"]
		if not alive:
			_free_unit_vis(uid)
			units.erase(uid)
	for side in [0, 1]:
		for lane in 4:
			var uid: int = battle.board[side][lane]
			if uid == 0:
				continue
			var u: Dictionary = battle.units[uid]
			if not units.has(uid):
				_make_unit_vis(u, null, false)
			var v: Dictionary = units[uid]
			v["info"] = u.duplicate(true)
			v["root"].position = lane_pos(side, lane)
			v["plate"].visible = true
			v["card"].reset_fade()
			var mutated: bool = "blood_venom" in u["slots"]
			var cv: CreatureView = v["cv"]
			if cv.cid != u["id"] or cv.mutated != mutated:
				cv.change_form(u["id"], mutated)
			cv.set_rise(1.2)
			cv.set_pop(1.0)
			cv.set_flash(0.0)
			cv.set_dissolve(0.0)
			cv.body.position = Vector3.ZERO
			cv.set_venom_amount(1.0 if mutated else 0.0)
			cv.set_poison_amount(1.0 if u["poison"] != null else 0.0)
			cv.set_stunned(u["stun"])
			_refresh_vis(v)
	# tay bài
	var want := {}
	for c in battle.hand:
		want[c["cid"]] = c
	for v in hand.duplicate():
		if not want.has(v["cid"]):
			v["card"].queue_free()
			hand.erase(v)
	for c in battle.hand:
		if _find_hand(c["cid"]).is_empty():
			_make_hand_vis(c)
	_layout_hand(false)
	# hàng chờ
	var qwant := {}
	for q in battle.queue:
		qwant[q["qid"]] = q
	for qid in queue_vis.keys():
		if not qwant.has(qid):
			_free_queue_vis(qid)
			queue_vis.erase(qid)
	for q in battle.queue:
		if not queue_vis.has(q["qid"]):
			_make_queue_vis(q)
	_shown_hp = [battle.hp[0], battle.hp[1]]
	hud.set_hp(battle.hp[0], battle.max_hp[0], battle.hp[1], battle.max_hp[1])
	_refresh_top()
	pending_play = {}
