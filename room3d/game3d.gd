extends "res://proto/main_grid.gd"
## Main 3D version: reuses the whole game flow of the grid prototype (map, rewards, shop, campfire,
## events, summon / sacrifice / move / spell logic, dialogs) and only replaces the display:
## creatures, terrain, queue, hand and decks are drawn on the table of res://room3d/ritual_room.tscn,
## and clicks are picked in 3D. A thin 2D HUD shows HP, turn, prompt, details and the dialogs.
##
## Lives in res://room3d/main3d.tscn as Main3D/HUD/Game; the room is the sibling node Main3D/Room.

const PICK_LAYER := 1 << 19          # physics layer used only for click picking
const CARD3D := Vector3(0.42, 0.02, 0.6)
const COL_PLAYER := Color(0.22, 0.36, 0.58)
const COL_ENEMY := Color(0.55, 0.22, 0.2)
const HL_OK := Color(0.35, 1.0, 0.45, 0.55)
const HL_SAC := Color(1.0, 0.2, 0.15, 0.6)
const HL_SEL := Color(1.0, 0.85, 0.2, 0.6)
const HL_CAND := Color(1.0, 0.55, 0.5, 0.35)
const HL_MOVE := Color(0.3, 0.9, 1.0, 0.55)

var room: Node3D
var dyn: Node3D                       # runtime pieces (units, tiles, hand cards...), rebuilt on every refresh
var cell_nodes: Array = []            # MeshInstance3D per cell 0..19
var queue_nodes: Array = []
var deck_nodes := {}                  # "deck" / "acolyte" / "discard" -> MeshInstance3D
var deck_labels := {}
var enemy_label: Label3D
var hand_root: Node3D                 # child of the camera: the hand is held in front of the player and fanned out
var _hl_mats := {}
var _mat_cache := {}
var _hover_key := ""

## Camera angles: [name, position, look-at point, fov]. Buttons at the bottom right, keys 1/2/3.
const CAM_VIEWS := [
	["Mặc định", Vector3(0, 11.2, 10.4), Vector3(0, 1.0, -1.45), 20.0],
	["Từ trên", Vector3(0, 9.3, -0.55), Vector3(0, 1.0, -1.25), 55.0],
	["Cận cảnh", Vector3(0, 4.4, 2.5), Vector3(0, 1.0, -1.45), 56.0],
]
var cam_view := 0
## Cameras above this height look through the ceiling: the roof is hidden while they are active.
const ROOF_Y := 4.6
var cam_buttons: Array = []
var _cam_tw: Tween

# ------------------------------------------------------------------ HUD (replaces the 2D board UI)

func _build_ui() -> void:
	get_window().content_scale_size = Vector2i(1280, 720)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	room = owner.get_node("Room") if owner != null and owner.has_node("Room") else get_tree().current_scene.get_node("Room")
	_setup_room()

	var panel_sb := _flat(Color(0.06, 0.05, 0.06, 0.78), Color(0.35, 0.3, 0.25), 1, 8)
	# top bar: enemy + turn
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", panel_sb)
	top.position = Vector2(10, 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	top.add_child(th)
	enemy_l = _label("", 20, Color(1, 0.6, 0.55))
	th.add_child(enemy_l)
	enemy_bar = _hp_bar(Color(0.85, 0.25, 0.2))
	th.add_child(enemy_bar)
	turn_l = _label("", 14, Color(0.85, 0.85, 0.85))
	th.add_child(turn_l)
	# bottom-left: player + forecast
	var bot := PanelContainer.new()
	bot.add_theme_stylebox_override("panel", panel_sb)
	bot.position = Vector2(10, 640)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	bot.add_child(bh)
	player_l = _label("", 20, Color(0.6, 0.8, 1.0))
	bh.add_child(player_l)
	player_bar = _hp_bar(Color(0.3, 0.6, 0.95))
	bh.add_child(player_bar)
	forecast_l = _label("", 14, Color(0.95, 0.88, 0.6))
	bh.add_child(forecast_l)
	# bottom-right: end turn
	end_btn = _button("Kết thúc lượt [Space]", _end_turn)
	end_btn.custom_minimum_size = Vector2(220, 44)
	end_btn.position = Vector2(1280 - 230, 720 - 54)
	add_child(end_btn)
	# camera angle buttons (above End Turn)
	var camrow := HBoxContainer.new()
	camrow.add_theme_constant_override("separation", 4)
	camrow.position = Vector2(1280 - 410, 720 - 100)
	add_child(camrow)
	camrow.add_child(_label("Góc nhìn:", 13, Color(0.8, 0.8, 0.8)))
	for i in CAM_VIEWS.size():
		var cb := _button("%d · %s" % [i + 1, CAM_VIEWS[i][0]], set_cam_view.bind(i))
		cb.toggle_mode = true
		cb.custom_minimum_size = Vector2(0, 34)
		camrow.add_child(cb)
		cam_buttons.append(cb)
	_mark_cam_buttons()
	# right column: buttons, prompt, details, log (kept above the decks on the table)
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", panel_sb)
	right.position = Vector2(1280 - 322, 8)
	right.custom_minimum_size = Vector2(312, 0)
	add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 3)
	rv.add_child(btns)
	btns.add_child(_button(" ? ", _show_help))
	btns.add_child(_button("Bộ bài", _show_deck))
	btns.add_child(_button("Nhật ký", _toggle_log))
	btns.add_child(_button("Chơi lại", _restart_battle))
	btns.add_child(_button("Ván mới", _on_new_run_pressed))
	prompt_l = _label("", 14, Color(1, 1, 0.85))
	prompt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_l.custom_minimum_size = Vector2(270, 40)
	rv.add_child(prompt_l)
	info_box = PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", _flat(Color(0.12, 0.12, 0.14, 0.85), Color(0.3, 0.3, 0.33), 1, 8))
	info_box.custom_minimum_size = Vector2(270, 200)
	rv.add_child(info_box)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info_box.add_child(iv)
	info_art = TextureRect.new()
	info_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	info_art.custom_minimum_size = Vector2(0, 90)
	info_art.visible = false
	iv.add_child(info_art)
	info_l = RichTextLabel.new()
	info_l.bbcode_enabled = true
	info_l.fit_content = true
	info_l.custom_minimum_size = Vector2(250, 80)
	info_l.add_theme_font_size_override("normal_font_size", 13)
	info_l.add_theme_font_size_override("bold_font_size", 15)
	iv.add_child(info_l)
	log_l = RichTextLabel.new()
	log_l.visible = false
	log_l.bbcode_enabled = true
	log_l.scroll_following = true
	log_l.custom_minimum_size = Vector2(270, 220)
	log_l.add_theme_font_size_override("normal_font_size", 12)
	log_l.add_theme_font_size_override("bold_font_size", 12)
	log_l.add_theme_stylebox_override("normal", _flat(Color(0.08, 0.08, 0.09, 0.9), Color(0.3, 0.3, 0.33), 1))
	rv.add_child(log_l)
	# nodes the base class expects but the 3D view does not show
	hand_box = GridContainer.new()
	hand_box.visible = false
	add_child(hand_box)
	fx = Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx)
	# dialog (same structure as the base class)
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.6)
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	add_child(modal)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	panel.add_theme_stylebox_override("panel", _flat(Color(0.16, 0.16, 0.18), Color(0.8, 0.7, 0.4), 2, 14))
	cc.add_child(panel)
	modal_box = VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 8)
	panel.add_child(modal_box)

func _toggle_log() -> void:
	log_l.visible = not log_l.visible

# ------------------------------------------------------------------ camera angles

## Move the camera smoothly to angle i (0 = seated, 1 = top-down, 2 = close-up).
func set_cam_view(i: int, instant := false) -> void:
	cam_view = clampi(i, 0, CAM_VIEWS.size() - 1)
	_mark_cam_buttons()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var v: Array = CAM_VIEWS[cam_view]
	var to := Transform3D(Basis.IDENTITY, v[1]).looking_at(v[2], Vector3.UP)
	if _cam_tw and _cam_tw.is_valid():
		_cam_tw.kill()
	if instant:
		cam.global_transform = to
		cam.fov = v[3]
		_cutaway(v[1])
		return
	_cutaway(v[1])
	var from := cam.global_transform
	var fov0 := cam.fov
	_cam_tw = create_tween()
	_cam_tw.tween_method(func(t: float):
		cam.global_transform = from.interpolate_with(to, t)
		cam.fov = lerpf(fov0, v[3], t), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# card spacing in the fan depends on the camera distance: re-lay out once the camera has arrived
	_cam_tw.finished.connect(func():
		if battle != null:
			_refresh())

## Cameras outside the room look through it: hide the roof (above ROOF_Y) and the south wall (behind SOUTH_Z).
const SOUTH_Z := 5.6
func _cutaway(cam_pos: Vector3) -> void:
	_set_roof(cam_pos.y < ROOF_Y)
	for path in ["Props/Architecture/Wall_South", "Props/Architecture/Pillar_SE", "Props/Architecture/Pillar_SW", "Props/Roots/Vine_3"]:
		if room.has_node(path):
			(room.get_node(path) as Node3D).visible = cam_pos.z < SOUTH_Z

## Top-down view looks from above the ceiling: hide the ceiling, beams and hanging roots while it is active.
func _set_roof(on: bool) -> void:
	for path in ["Props/Architecture/Ceiling", "Props/Architecture/Beam_1", "Props/Architecture/Beam_2"]:
		if room.has_node(path):
			(room.get_node(path) as Node3D).visible = on
	if room.has_node("Props/Roots"):
		for n in room.get_node("Props/Roots").get_children():
			if n.name.begins_with("Root_Hanging"):
				(n as Node3D).visible = on

func _mark_cam_buttons() -> void:
	for i in cam_buttons.size():
		(cam_buttons[i] as Button).set_pressed_no_signal(i == cam_view)

## Collect the board placeholders of the room and give them click colliders.
func _setup_room() -> void:
	var board := room.get_node("Board")
	dyn = Node3D.new()
	dyn.name = "Dynamic"
	board.add_child(dyn)
	for c in CELLS:
		var n: MeshInstance3D = board.get_node("Cells/Cell_%02d" % c)
		cell_nodes.append(n)
		_add_picker(n, Vector3(0.95, 0.1, 0.95), {"kind": "cell", "cell": c})
	for l in LANES:
		var q: MeshInstance3D = board.get_node("Queue/Queue_%d" % l)
		queue_nodes.append(q)
		_add_picker(q, Vector3(0.95, 0.2, 0.65), {"kind": "queue", "lane": l})
	for h in board.get_node("Hand").get_children():
		(h as Node3D).visible = false      # hand cards are drawn dynamically along this row
	var dk := {"deck": "Decks/Deck_Main", "acolyte": "Decks/Deck_Acolyte", "discard": "Decks/Discard"}
	for k in dk:
		var d: MeshInstance3D = board.get_node(dk[k])
		deck_nodes[k] = d
		_add_picker(d, Vector3(0.55, 0.4, 0.75), {"kind": "deck", "deck": k})
		var lb := _label3d("", 44, true)
		lb.position = Vector3(0, 0.45, 0)
		d.add_child(lb)
		deck_labels[k] = lb
	enemy_label = _label3d("", 64, true)
	enemy_label.position = Vector3(0, 1.6, 0)
	board.get_node("Enemy_Summoner").add_child(enemy_label)
	hand_root = Node3D.new()
	hand_root.name = "HandFan"
	room.get_node("PlayerCamera").add_child(hand_root)
	set_cam_view.call_deferred(0, true)

func _add_picker(parent: Node3D, sz: Vector3, pick: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PICK_LAYER
	body.collision_mask = 0
	body.set_meta("pick", pick)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body

func _label3d(text: String, fsize: int, billboard: bool) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _fonts_keep[2] if _fonts_keep.size() > 2 else null
	l.font_size = fsize
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.pixel_size = 0.0032
	l.no_depth_test = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _mat(col: Color, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%s" % [col.to_html(), unshaded]
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		if col.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if unshaded:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_cache[key] = m
	return _mat_cache[key]

func _hl(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if not _hl_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		_hl_mats[key] = m
	return _hl_mats[key]

func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## Card art lying on top of a piece (nothing if the card has no art yet).
func _art_quad(parent: Node3D, id: String, mutated: bool, qsize: Vector2, pos: Vector3) -> void:
	var tex := _art(id, mutated)
	if tex == null:
		return
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = qsize
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.rotation_degrees = Vector3(-90, 0, 0)
	mi.position = pos
	parent.add_child(mi)

# ------------------------------------------------------------------ drawing the state in 3D

func _refresh() -> void:
	if battle == null:
		return
	var b := battle
	enemy_l.text = "%s  ♥%d%s" % [b.enemy_name, b.hp[Battle.E], _status_summoner(Battle.E)]
	if b.army >= 0:
		enemy_l.text += "   quân dự bị %d" % b.army
	player_l.text = "Bạn  ♥%d%s" % [b.hp[Battle.P], _status_summoner(Battle.P)]
	enemy_bar.max_value = b.max_hp[Battle.E]
	enemy_bar.value = b.hp[Battle.E]
	player_bar.max_value = b.max_hp[Battle.P]
	player_bar.value = b.hp[Battle.P]
	turn_l.text = "%s · tầng %d   Lượt %d   Đồng %d" % [Defs.ACTS[mini(run.act, 2)]["name"], run.floor_i + 1, b.turn, run.coins]
	if b.turn >= Defs.MOON_ROUND:
		turn_l.text += " · TRĂNG MÁU"
	enemy_label.text = "%s\n♥ %d / %d" % [b.enemy_name, b.hp[Battle.E], b.max_hp[Battle.E]]

	var pv: Dictionary = b.preview() if b.phase == "player" and not busy else {}
	if pv.is_empty():
		forecast_l.text = ""
	else:
		var ha: Array = pv["hp_after"]
		forecast_l.text = "→ ♥%d : ♥%d%s" % [ha[0], ha[1], "  THẮNG" if pv["win"] else ("  THUA" if pv["lose"] else "")]

	# selection state (same rules as the 2D board)
	var lanes_ok: Array = []
	var cost := 0
	var have := 0
	if state == "card":
		var c := b.find_card(sel_cid)
		cost = b.card_cost(c)
		have = b.blood_of(sacs)
		if have >= cost:
			lanes_ok = b.lanes_for(sel_cid, sacs)
	elif state == "spell":
		var c2 := b.find_card(sel_cid)
		cost = b.card_cost(c2)
		have = b.blood_of(sacs)
		lanes_ok = b.spell_targets(c2, targets)
	var move_ok: Array = b.move_targets(move_uid) if state == "move" else []

	for ch in dyn.get_children():
		ch.queue_free()

	for c in CELLS:
		var cell: MeshInstance3D = cell_nodes[c]
		var pu := b.unit_at(Battle.P, c)
		var eu := b.unit_at(Battle.E, c)
		var hl := Color(0, 0, 0, 0)
		if (state == "card" or state == "spell") and not pu.is_empty() and pu["uid"] in sacs:
			hl = HL_SAC
		elif state == "spell" and c in targets:
			hl = HL_SEL
		elif (state == "card" or state == "spell") and c in lanes_ok:
			hl = HL_OK
		elif state == "card" and not pu.is_empty() and have < cost:
			hl = HL_CAND
		elif state == "move" and not pu.is_empty() and pu["uid"] == move_uid:
			hl = HL_MOVE
		elif state == "move" and c in move_ok:
			hl = Color(HL_MOVE.r, HL_MOVE.g, HL_MOVE.b, 0.35)
		cell.material_overlay = _hl(hl) if hl.a > 0.0 else null
		var at := cell.global_position + Vector3(0, 0.02, 0)
		var lp: Dictionary = pv["lanes"][c] if not pv.is_empty() else {}
		if b.marks[c]:
			var mk := _box(dyn, Vector3(0.3, 0.012, 0.3), at, _mat(Color(0.7, 0.05, 0.05)))
			mk.rotation_degrees.y = 45
		if b.tiles.has(c):
			_tile_piece(c, at, not pu.is_empty() or not eu.is_empty())
		if not eu.is_empty():
			_unit_piece(eu, at, lp.get("theirs", {}))
		elif not pu.is_empty():
			_unit_piece(pu, at, lp.get("mine", {}))

	for l in LANES:
		var qs := b.queue_for_lane(l)
		if qs.is_empty():
			continue
		var d: Dictionary = Defs.CREATURES[qs[0]["id"]]
		var qn: MeshInstance3D = queue_nodes[l]
		var piece := _box(dyn, Vector3(0.5, 0.06, 0.4), qn.global_position + Vector3(0, 0.04, 0), _mat(COL_ENEMY.darkened(0.3)))
		var lb := _label3d("%s%s\n⚔%d ♥%d" % [d["name"], (" +%d" % (qs.size() - 1)) if qs.size() > 1 else "", d["atk"], d["hp"]], 34, true)
		lb.position = Vector3(0, 0.25, 0)
		lb.modulate = Color(1, 0.8, 0.75)
		piece.add_child(lb)

	_draw_hand()
	_draw_decks()
	end_btn.disabled = busy or b.phase != "player"
	prompt_l.text = _prompt()

func _tile_piece(c: int, at: Vector3, occupied: bool) -> void:
	var td: Dictionary = battle.tiles[c]
	var tid: String = td["id"]
	var col: Color = TILE_COL.get(tid, Color(0.4, 0.4, 0.4))
	if tid == "candle" and not battle.is_lit_candle(c):
		col = col.darkened(0.5)
	var root := Node3D.new()
	root.position = at
	dyn.add_child(root)
	if tid == "pillar":
		var p := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.3
		cy.bottom_radius = 0.36
		cy.height = 0.9
		p.mesh = cy
		p.material_override = _mat(Color(0.32, 0.31, 0.3))
		p.position = Vector3(0, 0.45, 0)
		root.add_child(p)
	elif tid == "candle":
		var cm := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.06
		cc.bottom_radius = 0.07
		cc.height = 0.35
		cm.mesh = cc
		cm.material_override = _mat(Color(0.95, 0.88, 0.7))
		cm.position = Vector3(0.3 if occupied else 0.0, 0.18, 0.3 if occupied else 0.0)
		root.add_child(cm)
		if battle.is_lit_candle(c):
			var o := OmniLight3D.new()
			o.light_color = Color(1, 0.6, 0.3)
			o.light_energy = 0.6
			o.omni_range = 1.6
			o.position = cm.position + Vector3(0, 0.35, 0)
			root.add_child(o)
	else:
		_box(root, Vector3(0.84, 0.015, 0.84), Vector3(0, 0.005, 0), _mat(Color(col.r, col.g, col.b, 0.85)))
	if occupied:
		return     # the unit label shows the tile name
	var text: String = TILE_LABEL.get(tid, Defs.tile_def(tid)["name"])
	if Defs.tile_has_hp(tid):
		text += "\n♥ %d" % battle.tile_hp(c)
	if td.has("ttl"):
		text += "  ·%d" % int(td["ttl"])
	var lb := _label3d(text, 30, true)
	lb.position = Vector3(0, 0.6 if tid != "pillar" else 1.1, 0)
	lb.modulate = Color(1, 0.9, 0.65)
	root.add_child(lb)

## Card size on the table (fits in a 0.9 m cell). Hand cards are sized to look the same on screen.
const TABLE_CARD_W := 0.62
const TABLE_CARD_SCALE := TABLE_CARD_W / 0.42
const ENEMY_PAPER := Color(0.88, 0.72, 0.66)

## One card face (same design in the hand and on the table): paper, art, name on top, a bottom line,
## optional rules text. Built lying flat in the parent's XZ plane, top edge towards -Z.
## `stats` (optional): {"cost": String, "atk": String, "hp": String, "traits": Array} for cards that
## have a layered parallax frame (assets/art/cardfx/<id>/): the numbers go into the frame's slots.
func _card_face(parent: Node3D, id: String, mutated: bool, paper: Color, ink: Color, bottom: String, body := "", stats := {}) -> MeshInstance3D:
	var slots := _fx_slots(id)
	if not slots.is_empty() and not stats.is_empty():
		return _fx_card_face(parent, id, slots, stats)
	var card := _box(parent, CARD3D, Vector3.ZERO, _mat(paper, true))
	if not Defs.is_spell(id):
		_art_quad(parent, id, mutated, Vector2(0.36, 0.26), Vector3(0, 0.012, -0.03))
	parent.add_child(_face_text(Defs.cname(id), 20, ink, Vector3(0, 0.013, -0.24)))
	parent.add_child(_face_text(bottom, 18, ink, Vector3(0, 0.013, 0.2)))
	if body != "":
		parent.add_child(_face_text(body, 14, ink, Vector3(0, 0.013, -0.02)))
	return card

## Layered parallax cards (view/cardfx). A folder assets/art/cardfx/<id>/ with frame/bg/mid/fg/depth
## and window.json "slots" (UV, top-left origin) turns that creature's card into a ParallaxCard.
const CARDFX_DIR := "res://assets/art/cardfx/"
const FX_TEXT := Color(1.0, 0.96, 0.88)
const FX_INK := Color(0.2, 0.1, 0.06)
var _fx_slot_cache := {}

func _fx_slots(id: String) -> Dictionary:
	if _fx_slot_cache.has(id):
		return _fx_slot_cache[id]
	var out := {}
	var p := CARDFX_DIR + id + "/window.json"
	if ResourceLoader.exists(CARDFX_DIR + id + "/frame.png") and FileAccess.file_exists(p):
		var js = JSON.parse_string(FileAccess.get_file_as_string(p))
		if js is Dictionary and js.has("slots"):
			out = js["slots"]
	_fx_slot_cache[id] = out
	return out

## Card face from the parallax card: lies flat in the parent's XZ plane, CARD3D.x wide, top edge
## towards -Z. Name, numeral, cost, attack and HP are printed into the frame's slots.
func _fx_card_face(parent: Node3D, id: String, slots: Dictionary, stats: Dictionary) -> MeshInstance3D:
	var pc := ParallaxCard.create(id)
	pc.floating = false
	var s := CARD3D.x / pc.W
	pc.scale = Vector3.ONE * s
	pc.rotation_degrees = Vector3(-90, 0, 0)
	parent.add_child(pc)
	var len := pc.L * s
	var at := func(key: String) -> Vector3:
		var uv: Array = slots[key]
		return Vector3((float(uv[0]) - 0.5) * CARD3D.x, 0.014, (float(uv[1]) - 0.5) * len)
	var d: Dictionary = Defs.CREATURES.get(id, {})
	if slots.has("name"):
		parent.add_child(_slot_text(Defs.cname(id), 22, FX_INK, 0, at.call("name")))
	if slots.has("numeral") and d.has("numeral"):
		parent.add_child(_slot_text(String(d["numeral"]), 18, FX_INK, 0, at.call("numeral")))
	if slots.has("cost") and stats.has("cost"):
		parent.add_child(_slot_text(String(stats["cost"]), 20, FX_TEXT, 8, at.call("cost")))
	if slots.has("atk") and stats.has("atk"):
		parent.add_child(_slot_text(String(stats["atk"]), 30, FX_TEXT, 10, at.call("atk")))
	if slots.has("hp") and stats.has("hp"):
		parent.add_child(_slot_text(String(stats["hp"]), 30, FX_TEXT, 10, at.call("hp")))
	return pc.face

func _slot_text(text: String, fsize: int, col: Color, outline: int, pos: Vector3) -> Label3D:
	var lb := _label3d(text, fsize, false)
	lb.no_depth_test = false
	lb.outline_size = outline
	lb.modulate = col
	lb.pixel_size = 0.0028
	lb.rotation_degrees.x = -90
	lb.position = pos
	return lb

## A creature on the board is drawn as its card lying face up in the cell; status / terrain /
## attack forecast float above it.
func _unit_piece(u: Dictionary, at: Vector3, strike: Dictionary) -> void:
	var side: int = u["side"]
	var root := Node3D.new()
	root.position = at + Vector3(0, 0.012, 0)
	root.scale = Vector3.ONE * TABLE_CARD_SCALE
	dyn.add_child(root)
	var sup := _v_bonus(u)
	var atk_t := ("⚔%d+%d" % [u["atk"], sup]) if sup > 0 else ("⚔%d" % u["atk"])
	var hp_t := ("♥%d/%d" % [u["hp"], u["max_hp"]]) if u["hp"] < u["max_hp"] else ("♥%d" % u["hp"])
	var paper := C_CARD if side == Battle.P else ENEMY_PAPER
	if u["id"] == "acolyte":
		paper = C_CARD_TOKEN
	var u_atk := ("%d+%d" % [u["atk"], sup]) if sup > 0 else str(u["atk"])
	var u_hp := ("%d/%d" % [u["hp"], u["max_hp"]]) if u["hp"] < u["max_hp"] else str(u["hp"])
	_card_face(root, u["id"], "blood_venom" in u["slots"], paper, Color(0.12, 0.08, 0.05), "%s   %s" % [atk_t, hp_t], "",
		{"atk": u_atk, "hp": u_hp})
	# side marker: a thin coloured rim under the card
	_box(root, Vector3(CARD3D.x + 0.03, 0.006, CARD3D.z + 0.03), Vector3(0, -0.008, 0), _mat(COL_PLAYER if side == Battle.P else COL_ENEMY, true))
	var lines: Array = []
	var tid := battle.tile_id(u["lane"])
	var extra := _status_list(u)
	if tid != "":
		extra = ("[%s]" % Defs.tile_def(tid)["short"]) + ((" · " + extra) if extra != "" else "")
	if extra != "":
		lines.append(extra)
	if not strike.is_empty():
		var s := _strike_text(strike, side)
		if s != "":
			lines.append(s)
	if lines.is_empty():
		return
	var lb := _label3d("\n".join(lines), 26, true)
	lb.position = at + Vector3(0, 0.62, -0.05)
	lb.modulate = Color(0.8, 0.9, 1.0) if side == Battle.P else Color(1, 0.8, 0.75)
	dyn.add_child(lb)

## The hand is held in front of the camera and fanned out: cards sit on an arc and lean outwards,
## the hovered card lifts, straightens and grows, the selected card stays raised.
const HAND_DIST := 2.0        # distance in front of the camera
const HAND_Y := -0.86         # height of the fan (camera space)
const HAND_ROLL := 7.0        # degrees of lean per card away from the middle
const HAND_SCALE := 0.62

const HAND_REF_FOV := 55.0     # the fan keeps the same on-screen size at any camera FOV
const DRAW_TIME := 0.38
const PLAY_TIME := 0.32
const MOVE_TIME := 0.14

var hand_cards := {}           # cid -> Node3D, persistent so cards can be animated between refreshes
var _hand_battle = null
var _played_to := {}           # cid -> world position a card that was just played flies to

## hand_root sits HAND_DIST in front of the camera and is scaled with tan(fov / 2), so the fan keeps
## its place on screen at any FOV. Each card face is then scaled by _hand_size() so a hand card looks
## exactly as big as a card lying on the table (same angular width from the camera).
func _process(_delta: float) -> void:
	if hand_root == null:
		return
	var cam := hand_root.get_parent() as Camera3D
	hand_root.position = Vector3(0, 0, -HAND_DIST)
	hand_root.scale = Vector3.ONE * _fov_k(cam)
	var f := _hand_size()
	for cid in hand_cards:
		var face := (hand_cards[cid] as Node3D).get_node_or_null("Face")
		if face != null:
			(face as Node3D).scale = Vector3.ONE * f

func _fov_k(cam: Camera3D) -> float:
	return tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(HAND_REF_FOV) * 0.5)

## Face scale for hand cards: world width at HAND_DIST that matches TABLE_CARD_W at the board's distance.
func _hand_size() -> float:
	var cam := hand_root.get_parent() as Camera3D
	var d := cam.global_position.distance_to(room.get_node("Board/Board_Frame").global_position)
	if d < 0.01:
		return 1.0
	return (HAND_DIST * TABLE_CARD_W / d) / (CARD3D.x * HAND_SCALE * _fov_k(cam))

func _tween_card(node: Node3D, target: Transform3D, dur: float, delay := 0.0) -> void:
	var old = node.get_meta("tw") if node.has_meta("tw") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	if delay <= 0.0 and node.transform.is_equal_approx(target):
		return
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(node, "transform", target, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta("tw", tw)

## Animations: a drawn card flies from its deck into the fan, a played card flies from the hand to
## its target cell, and the fan re-lays out smoothly on hover / select / draw / play.
func _draw_hand() -> void:
	if _hand_battle != battle:
		for k in hand_cards:
			(hand_cards[k] as Node).queue_free()
		hand_cards.clear()
		_hand_battle = battle
	var hand: Array = battle.hand
	var n := hand.size()
	var present := {}
	var hs := _hand_size()
	var spacing := minf(0.24, 2.0 / float(maxi(n, 1))) * hs
	var new_i := 0
	for i in n:
		var c: Dictionary = hand[i]
		var cid: int = c["cid"]
		present[cid] = true
		var tt := float(i) - (n - 1) * 0.5
		var selected := (state == "card" or state == "spell") and sel_cid == cid
		var hovered := _hover_key == "card:%d" % cid
		var playable: bool = battle.can_play_card(cid)["ok"]
		var lift := 0.3 if hovered else (0.2 if selected else 0.0)
		var roll := 0.0 if (hovered or selected) else -tt * HAND_ROLL
		var sc := HAND_SCALE * (1.2 if hovered else 1.0)
		var target := Transform3D(
			Basis(Vector3(0, 0, 1), deg_to_rad(roll)) * Basis(Vector3(1, 0, 0), deg_to_rad(80.0)) * Basis.from_scale(Vector3.ONE * sc),
			Vector3(tt * spacing, HAND_Y - 0.012 * tt * tt + lift, i * 0.012 + (0.15 if hovered else 0.0)))
		var holder: Node3D = hand_cards.get(cid)
		var is_new := holder == null
		if is_new:
			holder = Node3D.new()
			hand_root.add_child(holder)
			hand_cards[cid] = holder
			# start small at the deck it came from
			var from_deck: Node3D = deck_nodes["acolyte" if c["id"] == "acolyte" else "deck"]
			holder.transform = Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(80.0)) * Basis.from_scale(Vector3.ONE * 0.15),
				hand_root.to_local(from_deck.global_position))
		# the face is rebuilt every refresh (playable / selected state changes); the holder keeps its animation
		var old_face := holder.get_node_or_null("Face")
		if old_face != null:
			holder.remove_child(old_face)
			old_face.queue_free()
		var root := Node3D.new()
		root.name = "Face"
		root.scale = Vector3.ONE * hs
		holder.add_child(root)
		if is_new:
			_tween_card(holder, target, DRAW_TIME, new_i * 0.09)
			new_i += 1
		else:
			_tween_card(holder, target, MOVE_TIME)
		var spell := Defs.is_spell(c["id"])
		var col := C_SPELL if spell else (C_CARD if c["id"] != "acolyte" else C_CARD_TOKEN)
		if not playable:
			col = col.darkened(0.45)
		var cs := Defs.card_stats(c)
		var cost_t := ("♥%d" % cs["hp_cost"]) if cs["hp_cost"] > 0 else ("%d máu" % cs["cost"])
		var ink := Color(0.12, 0.08, 0.05) if playable else Color(0.3, 0.27, 0.24)
		var bottom := cost_t + (("   ⚔%d ♥%d" % [cs["atk"], cs["hp"]]) if not spell else "   PHÉP")
		var fx_stats := {} if spell else {"cost": (("%d♥" % cs["hp_cost"]) if cs["hp_cost"] > 0 else str(cs["cost"])),
			"atk": str(cs["atk"]), "hp": str(cs["hp"])}
		var card := _card_face(root, c["id"], "blood_venom" in c["slots"], col, ink, bottom,
			String(Defs.SPELLS[c["id"]]["text"]) if spell else "", fx_stats)
		if selected:
			card.material_overlay = _hl(HL_SEL)
		_add_picker(root, Vector3(CARD3D.x, 0.03, CARD3D.z), {"kind": "card", "cid": cid})
	# cards that left the hand: fly to the cell they were played on, otherwise shrink away
	for cid in hand_cards.keys():
		if present.has(cid):
			continue
		var node: Node3D = hand_cards[cid]
		hand_cards.erase(cid)
		var old = node.get_meta("tw") if node.has_meta("tw") else null
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		var g := node.global_transform
		hand_root.remove_child(node)
		room.add_child(node)
		node.global_transform = g
		var tw := create_tween()
		if _played_to.has(cid):
			var to: Vector3 = _played_to[cid]
			var flat := Transform3D(Basis.from_scale(Vector3.ONE * TABLE_CARD_SCALE / maxf(_hand_size(), 0.01)), to + Vector3(0, 0.08, 0))
			tw.tween_property(node, "global_transform", flat, PLAY_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(node, "scale", Vector3.ONE * 0.01, 0.12)
		else:
			tw.tween_property(node, "scale", Vector3.ONE * 0.01, 0.2)
		tw.tween_callback(node.queue_free)
	_played_to.clear()

## Text printed on the face of a hand card (wraps inside the card width).
func _face_text(text: String, fsize: int, col: Color, pos: Vector3) -> Label3D:
	var lb := _label3d(text, fsize, false)
	lb.no_depth_test = false
	lb.outline_size = 0
	lb.modulate = col
	lb.pixel_size = 0.0028
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.width = CARD3D.x / lb.pixel_size * 0.92
	lb.rotation_degrees.x = -90
	lb.position = pos
	return lb

func _draw_decks() -> void:
	var b := battle
	var can_pick: bool = b.can_draw and b.phase == "player" and not busy
	var n_all: int = b.deck.size() + b.discard.size()
	deck_labels["deck"].text = "Bộ bài\n%d%s" % [b.deck.size(), ("\nRÚT" if can_pick and n_all > 0 else "")]
	deck_labels["acolyte"].text = "Tín Đồ\n%s%s" % ["∞" if b.acolyte_left < 0 else str(b.acolyte_left), ("\nRÚT" if can_pick and b.acolyte_left != 0 else "")]
	deck_labels["discard"].text = "Bỏ\n%d" % b.discard.size()
	deck_nodes["deck"].material_overlay = _hl(HL_OK) if can_pick and n_all > 0 else null
	deck_nodes["acolyte"].material_overlay = _hl(HL_OK) if can_pick and b.acolyte_left != 0 else null

# ------------------------------------------------------------------ events: no per-event 2D animation, refresh after each action

func _apply(events: Array) -> void:
	for e in events:
		var t := _describe(e)
		if t != "":
			_log(t)
		# where a played card flies to (hand animation)
		if e["t"] == "play":
			_played_to[int(e["cid"])] = cell_nodes[int(e["lane"])].global_position
		elif e["t"] == "cast":
			var tg: Array = e.get("targets", [])
			_played_to[int(e["cid"])] = cell_nodes[int(tg[0])].global_position if not tg.is_empty() else room.get_node("Board/Board_Frame").global_position
	_view = {}
	var was_busy := busy
	busy = true
	_refresh()
	await get_tree().create_timer(0.12).timeout
	busy = was_busy
	_refresh()
	if battle.phase == "over":
		_battle_over()
	else:
		await _resolve_pacts()

# ------------------------------------------------------------------ 3D picking

func _pick(pos: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var from := cam.project_ray_origin(pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(pos) * 60.0, PICK_LAYER)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	return (hit["collider"] as Node).get_meta("pick", {})

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and not modal.visible and e.keycode in [KEY_1, KEY_2, KEY_3]:
		set_cam_view(int(e.keycode - KEY_1))
		get_viewport().set_input_as_handled()
		return
	if battle == null or modal.visible:
		return
	if e is InputEventMouseMotion:
		_on_hover_3d(_pick(e.position))
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if busy:
			return
		var p := _pick(e.position)
		match p.get("kind", ""):
			"cell":
				click_cell(int(p["cell"]))
			"card":
				click_card(int(p["cid"]))
			"deck":
				if p["deck"] != "discard":
					_draw_pick(p["deck"])
		get_viewport().set_input_as_handled()
		return
	super(e)

func _on_hover_3d(p: Dictionary) -> void:
	var key := ""
	match p.get("kind", ""):
		"cell":
			key = "cell:%d" % p["cell"]
			_on_cell_hover(int(p["cell"]))
		"card":
			key = "card:%d" % p["cid"]
			_on_card_hover(int(p["cid"]))
		"queue":
			key = "queue:%d" % p["lane"]
			_on_queue_hover(int(p["lane"]))
		"deck":
			key = "deck:%s" % p["deck"]
			if p["deck"] != "discard":
				_on_pile_hover(p["deck"])
	if key != _hover_key:
		var was_card := _hover_key.begins_with("card:") or key.begins_with("card:")
		_hover_key = key
		if was_card and not busy:
			_refresh()
