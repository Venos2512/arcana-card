extends RefCounted
## Phase 1 (docs/DESIGN.md): ritual tiles, Blood Price, sacrifice blood by value, 11 new traits.
## Cell = row*4 + lane. Row 0 enemy back, 1 enemy front, 2 middle, 3 your front, 4 your back.
const G = preload("res://core/battle_grid.gd")
const Defs = preload("res://core/defs.gd")

static func gb(opts: Dictionary = {}) -> G:
	G.ENEMY_HP_BONUS = 0
	G.BLOOD_MARKS = bool(opts.get("marks", false))
	G.SUPPORT = bool(opts.get("support", false))
	G.MARK_GIVES = "hp"
	G.DOUBLE_EVERY = 0
	opts.erase("marks")
	opts.erase("support")
	var b := G.new()
	var p := {"seed": 7, "start_units": [], "hand": [], "deck": [], "shuffle": false, "scripted": [], "pool": []}
	for k in opts:
		p[k] = opts[k]
	b.setup(p)
	b.start()
	return b

# ---------------------------------------------------------------- sacrifice blood

func test_altar_gives_two_blood(t) -> void:
	var b := gb({"tiles": [{"cell": 16, "id": "altar"}]})
	var a := b.debug_place(0, 16, "acolyte")
	t.eq(b.sac_value(a["uid"]), 2, "đứng trên Bàn Thờ: 2 máu")
	var c := b.debug_card("spider")
	t.check(b.can_play_card(c["cid"])["ok"], "Nhện (2) chơi được với một vật trên Bàn Thờ")
	var r: Dictionary = b.play_card(c["cid"], 12, [a["uid"]])
	t.check(r["ok"], "triệu hồi Nhện bằng 1 vật hiến tế: %s" % r["reason"])

func test_redundant_sacrifice_rejected(t) -> void:
	var b := gb({"tiles": [{"cell": 16, "id": "altar"}]})
	var a := b.debug_place(0, 16, "acolyte")
	var a2 := b.debug_place(0, 17, "acolyte")
	var c := b.debug_card("wolf")
	t.check(b.validate_play(c["cid"], 16, [a["uid"], a2["uid"]], {}) != "", "thừa vật hiến tế bị từ chối")
	t.eq(b.validate_play(c["cid"], 16, [a["uid"]], {}), "", "một vật trên Bàn Thờ là đủ")

func test_devoted_two_blood(t) -> void:
	var b := gb()
	var d := b.debug_place(0, 16, "goat")
	t.eq(b.sac_value(d["uid"]), 2, "Dê Tế cho 2 máu")
	var c := b.debug_card("spider")
	t.check(b.play_card(c["cid"], 16, [d["uid"]])["ok"], "Nhện bằng một Dê Tế")

# ---------------------------------------------------------------- ritual tiles

func test_candle_buffs_adjacent(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "candle"}]})
	var s := b.debug_place(0, 9, "wolf")
	t.eq(b.power(s), 4, "Sói kề Nến: 3 + 1")
	b.end_turn()
	t.eq(b.hp[1], 6, "đánh thẳng 4")

func test_candle_buffs_enemy_too(t) -> void:
	# Candle in the next lane (cell 9): adjacent to the enemy but not a wall in its lane
	var b := gb({"tiles": [{"cell": 9, "id": "candle"}]})
	b.debug_place(1, 8, "bone_thrall")
	b.end_turn()
	t.eq(b.hp[0], Defs.PLAYER_HP - 2, "Nô Lệ Xương kề Nến đánh 1 + 1")

func test_candle_goes_out_on_enter(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "candle"}]})
	var c := b.debug_card("turtle")
	b.play_card(c["cid"], 12, [])
	t.check(not b.is_lit_candle(12), "bước lên Nến: tắt")
	t.eq(b.tile_id(12), "candle", "ô vẫn là Nến (đã tắt)")

func test_moth_double_candle(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "candle"}]})
	var m := b.debug_place(0, 9, "moth")
	t.eq(b.power(m), 3, "Thiêu Thân kề Nến: 1 + 2")

func test_holy_ground_blocks_enemy(t) -> void:
	var b := gb({"tiles": [{"cell": 8, "id": "holy_ground"}]})
	b.debug_place(1, 4, "grave_warden")
	b.end_turn()
	t.eq(b.unit_at(1, 4).get("id", ""), "grave_warden", "địch không bước vào Đất Thánh")
	t.check(b.unit_at(1, 8).is_empty(), "ô Đất Thánh trống")

func test_pillar_blocks(t) -> void:
	var b := gb({"tiles": [{"cell": 5, "id": "pillar"}]})
	t.check(not b.is_empty_cell(5), "Cột Đá không đứng được")
	b.debug_place(0, 17, "bat")
	b.end_turn()
	t.eq(b.hp[1], 10, "Cột Đá chặn cả đòn Bay")
	t.eq(b.tile_hp(5), 3, "ngoài tầm: Cột Đá không mất máu")

# ---------------------------------------------------------------- terrain HP (soft walls)

func test_wolf_breaks_pillar(t) -> void:
	var b := gb({"tiles": [{"cell": 5, "id": "pillar"}]})
	b.debug_place(0, 9, "wolf")
	var evs: Array = b.end_turn()
	var hit := false
	var gone := false
	for e in evs:
		if e["t"] == "tile_damage" and e["lane"] == 5:
			hit = true
		if e["t"] == "tile_destroyed" and e["lane"] == 5:
			gone = true
	t.check(hit and gone, "Sói (3 công) đánh vỡ Cột Đá (3 máu)")
	t.eq(b.tile_id(5), "", "Cột Đá đã vỡ")
	t.eq(b.hp[1], 10, "đòn trúng Cột Đá, không trúng Triệu Hồi Sư")

func test_tile_on_empty_cell_is_soft_wall(t) -> void:
	var b := gb({"tiles": [{"cell": 8, "id": "altar"}]})
	b.debug_place(0, 12, "rat")
	b.end_turn()
	t.eq(b.tile_hp(8), 2, "Chuột đánh Bàn Thờ trống: 3 -> 2")
	t.eq(b.hp[1], 10, "Bàn Thờ chặn đòn")

func test_tile_under_unit_is_not_a_wall(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "altar"}]})
	var r := b.debug_place(0, 12, "turtle")
	b.debug_place(1, 8, "bone_thrall")
	b.end_turn()
	t.eq(b.tile_hp(12), 3, "có sinh vật đứng trên: không phải tường")
	t.check(not b.unit(r["uid"])["shield"], "đòn trúng Rùa đứng trên Bàn Thờ")

func test_enemy_breaks_candle_wall(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "candle"}]})
	b.debug_place(1, 8, "bone_thrall")
	b.end_turn()
	t.eq(b.tile_id(12), "", "Nến (1 máu) bị kẻ địch đánh vỡ")
	t.eq(b.hp[0], Defs.PLAYER_HP, "Nến đỡ đòn cho Triệu Hồi Sư")

func test_ground_effects_have_no_hp(t) -> void:
	# Holy Ground / Root Link etc. are ground effects: no HP, not a wall, attacks pass over
	var b := gb({"tiles": [{"cell": 10, "id": "root_link", "pair": 13}, {"cell": 13, "id": "root_link", "pair": 10}, {"cell": 8, "id": "holy_ground"}]})
	t.check(not b.is_wall(8) and not b.is_wall(10), "Đất Thánh, Mạch Rễ không phải tường")
	t.eq(b.tile_hp(8), 0, "Đất Thánh không có máu")
	b.debug_place(0, 14, "wolf")
	b.debug_place(0, 12, "rat")
	b.end_turn()
	t.eq(b.tile_id(10), "root_link", "Mạch Rễ không bị phá")
	t.eq(b.tile_id(8), "holy_ground", "Đất Thánh không bị phá")

func test_pillar_shields_unit(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "pillar"}]})
	b.debug_place(1, 8, "rot_hound")
	b.debug_place(0, 16, "acolyte")
	b.end_turn()
	t.eq(b.unit_at(0, 16).get("hp", 0), 1, "quân sau Cột Đá không bị đánh")
	t.eq(b.hp[0], Defs.PLAYER_HP, "Triệu Hồi Sư cũng được che")

func test_terrain_generation(t) -> void:
	for sd in [1, 2, 3, 4, 5, 6, 7, 8]:
		var b := gb({"seed": sd, "terrain": Defs.TERRAIN_SETS[0], "start_units": [{"id": "acolyte", "lane": 1}]})
		var n: int = b.tiles.size()
		t.check(n >= 2 and n <= 3, "seed %d: 2-3 ô nghi lễ (có %d)" % [sd, n])
		for c in b.tiles:
			var id: String = b.tiles[c]["id"]
			var r: int = c / 4
			if id == "pillar":
				t.check(r == 1 or r == 3, "Cột Đá ở hàng 1 hoặc 3")
				t.check(b.unit_at(0, c).is_empty(), "Cột Đá không đè quân")
			if id == "holy_ground":
				t.eq(r, 2, "Đất Thánh ở hàng giữa")
			if id == "altar":
				t.check(r >= 3, "Bàn Thờ ở hàng của bạn")

# ---------------------------------------------------------------- Blood Price

func test_hp_cost(t) -> void:
	var b := gb()
	var c := b.debug_card("flying_head")
	t.check(b.can_play_card(c["cid"])["ok"], "Ma Lai chơi được khi đủ máu")
	var r: Dictionary = b.play_card(c["cid"], 16, [])
	t.check(r["ok"], "không cần hiến tế")
	t.eq(b.hp[0], Defs.PLAYER_HP - 6, "mất 6 máu Triệu Hồi Sư")
	var c2 := b.debug_card("flying_head")
	t.check(not b.can_play_card(c2["cid"])["ok"], "còn 6 máu: không trả được 6")

# ---------------------------------------------------------------- new traits

func test_pack(t) -> void:
	var b := gb()
	var k1 := b.debug_place(0, 12, "ant")
	b.debug_place(0, 13, "ant")
	b.debug_place(0, 16, "ant")
	t.eq(b.power(k1), 3, "Kiến kề 2 Kiến: 1 + 2")

func test_guard_redirect(t) -> void:
	var b := gb()
	b.debug_place(0, 13, "cave_bear")
	b.debug_place(0, 12, "acolyte")
	b.debug_place(1, 8, "rot_hound")
	b.end_turn()
	t.eq(b.unit_at(0, 12).get("hp", 0), 1, "Tín Đồ được che")
	t.eq(b.unit_at(0, 13).get("hp", 0), 4, "Gấu Hang nhận 2")

func test_toxic_skin(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "toad", {"atk": 0})
	var x := b.debug_place(1, 5, "bone_thrall")
	b.end_turn()
	t.check(x["poison"] != null, "kẻ đánh Cóc bị Trúng Độc")

func test_nine_lives(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "black_cat", {"cid": 555})
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 16, [m["uid"]])
	var back := b.find_card(555)
	t.check(not back.is_empty(), "Mèo Đen về tay")
	t.eq(int(back.get("hp_loss", 0)), 1, "máu tối đa -1")
	var acolyte := b.debug_place(0, 17, "acolyte")
	b.play_card(555, 17, [acolyte["uid"]])
	t.eq(b.unit_at(0, 17).get("max_hp", 0), 2, "Mèo Đen vào lại với 2 máu tối đa")

func test_nine_lives_runs_out(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "black_cat", {"cid": 556})
	m["hp_loss"] = 2
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 16, [m["uid"]])
	t.check(b.find_card(556).is_empty(), "hết mạng: không về tay")

func test_absorb(t) -> void:
	var b := gb()
	var cu := b.debug_place(0, 13, "owl")
	var acolyte := b.debug_place(0, 12, "acolyte")
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 12, [acolyte["uid"]])
	t.eq(cu["atk"], 3, "Cú Mèo hấp thụ: 2 + 1")

func test_corpse_blast(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "flying_head", {"atk": 0, "hp": 1})
	var g := b.debug_place(1, 5, "grave_warden")
	var x := b.debug_place(1, 8, "bone_thrall")
	b.end_turn()
	t.eq(g["hp"], 4, "Kẻ Gác Mộ trúng Nổ Xác")
	t.eq(x["hp"], 1, "Nô Lệ Xương kề bên cũng trúng")

func test_burrow_free_move(t) -> void:
	var b := gb()
	var w := b.debug_place(0, 16, "root_worm")
	var s := b.debug_place(0, 18, "wolf")
	t.check(8 in b.move_targets(w["uid"]), "Đào Hang: tới ô trống cùng làn")
	t.check(b.move_unit(w["uid"], 8)["ok"], "đào lên hàng giữa")
	t.check(not b.moved, "không tính lượt di chuyển")
	t.check(b.move_unit(s["uid"], 14)["ok"], "sinh vật khác vẫn di chuyển được")
	t.check(not b.can_move(w["uid"])["ok"], "Giun Rễ chỉ đào 1 lần/lượt")

func test_roots_grow(t) -> void:
	var b := gb()
	var n := b.debug_place(0, 16, "root_stag")
	b.end_turn()
	t.eq(n["max_hp"], 5, "đứng yên: +1 máu tối đa")
	b.move_unit(n["uid"], 17)
	b.end_turn()
	t.eq(n["max_hp"], 5, "vừa di chuyển: không mọc rễ")

func test_antler_support(t) -> void:
	var b := gb({"support": true})
	var s := b.debug_place(0, 9, "wolf")
	b.debug_place(0, 13, "root_stag")
	t.eq(b.power(s), 5, "Gạc Rễ yểm trợ +2")
