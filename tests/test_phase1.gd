extends RefCounted
## Giai đoạn 1 (docs/DESIGN.md): ô nghi lễ, Huyết Giá, máu hiến tế theo giá trị, 11 đặc tính mới.
## Ô = hàng*4 + làn. Hàng 0 hậu địch, 1 tiền địch, 2 giữa, 3 tiền bạn, 4 hậu bạn.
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

# ---------------------------------------------------------------- máu hiến tế

func test_altar_gives_two_blood(t) -> void:
	var b := gb({"tiles": [{"cell": 16, "id": "ban_tho"}]})
	var a := b.debug_place(0, 16, "tin_do")
	t.eq(b.sac_value(a["uid"]), 2, "đứng trên Bàn Thờ: 2 máu")
	var c := b.debug_card("nhen")
	t.check(b.can_play_card(c["cid"])["ok"], "Nhện (2) chơi được với một vật trên Bàn Thờ")
	var r: Dictionary = b.play_card(c["cid"], 12, [a["uid"]])
	t.check(r["ok"], "triệu hồi Nhện bằng 1 vật hiến tế: %s" % r["reason"])

func test_redundant_sacrifice_rejected(t) -> void:
	var b := gb({"tiles": [{"cell": 16, "id": "ban_tho"}]})
	var a := b.debug_place(0, 16, "tin_do")
	var a2 := b.debug_place(0, 17, "tin_do")
	var c := b.debug_card("soi")
	t.check(b.validate_play(c["cid"], 16, [a["uid"], a2["uid"]], {}) != "", "thừa vật hiến tế bị từ chối")
	t.eq(b.validate_play(c["cid"], 16, [a["uid"]], {}), "", "một vật trên Bàn Thờ là đủ")

func test_hien_than_two_blood(t) -> void:
	var b := gb()
	var d := b.debug_place(0, 16, "de_te")
	t.eq(b.sac_value(d["uid"]), 2, "Dê Tế cho 2 máu")
	var c := b.debug_card("nhen")
	t.check(b.play_card(c["cid"], 16, [d["uid"]])["ok"], "Nhện bằng một Dê Tế")

# ---------------------------------------------------------------- ô nghi lễ

func test_candle_buffs_adjacent(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "nen"}]})
	var s := b.debug_place(0, 9, "soi")
	t.eq(b.power(s), 4, "Sói kề Nến: 3 + 1")
	b.end_turn()
	t.eq(b.hp[1], 6, "đánh thẳng 4")

func test_candle_buffs_enemy_too(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "nen"}]})
	b.debug_place(1, 8, "xuong")
	b.end_turn()
	t.eq(b.hp[0], Defs.PLAYER_HP - 2, "Nô Lệ Xương kề Nến đánh 1 + 1")

func test_candle_goes_out_on_enter(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "nen"}]})
	var c := b.debug_card("rua")
	b.play_card(c["cid"], 12, [])
	t.check(not b.is_lit_candle(12), "bước lên Nến: tắt")
	t.eq(b.tile_id(12), "nen", "ô vẫn là Nến (đã tắt)")

func test_thieu_than_double_candle(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "nen"}]})
	var m := b.debug_place(0, 9, "thieu_than")
	t.eq(b.power(m), 3, "Thiêu Thân kề Nến: 1 + 2")

func test_holy_ground_blocks_enemy(t) -> void:
	var b := gb({"tiles": [{"cell": 8, "id": "dat_thanh"}]})
	b.debug_place(1, 4, "gac_mo")
	b.end_turn()
	t.eq(b.unit_at(1, 4).get("id", ""), "gac_mo", "địch không bước vào Đất Thánh")
	t.check(b.unit_at(1, 8).is_empty(), "ô Đất Thánh trống")

func test_pillar_blocks(t) -> void:
	var b := gb({"tiles": [{"cell": 5, "id": "cot_da"}]})
	t.check(not b.is_empty_cell(5), "Cột Đá không đứng được")
	b.debug_place(0, 9, "soi")
	b.debug_place(0, 17, "doi")
	b.end_turn()
	t.eq(b.hp[1], 10, "Cột Đá chặn cả đòn thẳng lẫn Bay")

func test_pillar_shields_unit(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "cot_da"}]})
	b.debug_place(1, 8, "cho_muc")
	b.debug_place(0, 16, "tin_do")
	b.end_turn()
	t.eq(b.unit_at(0, 16).get("hp", 0), 1, "quân sau Cột Đá không bị đánh")
	t.eq(b.hp[0], Defs.PLAYER_HP, "Triệu Hồi Sư cũng được che")

func test_terrain_generation(t) -> void:
	for sd in [1, 2, 3, 4, 5, 6, 7, 8]:
		var b := gb({"seed": sd, "terrain": Defs.TERRAIN_SETS[0], "start_units": [{"id": "tin_do", "lane": 1}]})
		var n: int = b.tiles.size()
		t.check(n >= 2 and n <= 3, "seed %d: 2-3 ô nghi lễ (có %d)" % [sd, n])
		for c in b.tiles:
			var id: String = b.tiles[c]["id"]
			var r: int = c / 4
			if id == "cot_da":
				t.check(r == 1 or r == 3, "Cột Đá ở hàng 1 hoặc 3")
				t.check(b.unit_at(0, c).is_empty(), "Cột Đá không đè quân")
			if id == "dat_thanh":
				t.eq(r, 2, "Đất Thánh ở hàng giữa")
			if id == "ban_tho":
				t.check(r >= 3, "Bàn Thờ ở hàng của bạn")

# ---------------------------------------------------------------- Huyết Giá

func test_hp_cost(t) -> void:
	var b := gb()
	var c := b.debug_card("ma_lai")
	t.check(b.can_play_card(c["cid"])["ok"], "Ma Lai chơi được khi đủ máu")
	var r: Dictionary = b.play_card(c["cid"], 16, [])
	t.check(r["ok"], "không cần hiến tế")
	t.eq(b.hp[0], Defs.PLAYER_HP - 6, "mất 6 máu Triệu Hồi Sư")
	var c2 := b.debug_card("ma_lai")
	t.check(not b.can_play_card(c2["cid"])["ok"], "còn 6 máu: không trả được 6")

# ---------------------------------------------------------------- đặc tính mới

func test_pack(t) -> void:
	var b := gb()
	var k1 := b.debug_place(0, 12, "kien")
	b.debug_place(0, 13, "kien")
	b.debug_place(0, 16, "kien")
	t.eq(b.power(k1), 3, "Kiến kề 2 Kiến: 1 + 2")

func test_guard_redirect(t) -> void:
	var b := gb()
	b.debug_place(0, 13, "gau_hang")
	b.debug_place(0, 12, "tin_do")
	b.debug_place(1, 8, "cho_muc")
	b.end_turn()
	t.eq(b.unit_at(0, 12).get("hp", 0), 1, "Tín Đồ được che")
	t.eq(b.unit_at(0, 13).get("hp", 0), 4, "Gấu Hang nhận 2")

func test_toxic_skin(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "coc", {"atk": 0})
	var x := b.debug_place(1, 5, "xuong")
	b.end_turn()
	t.check(x["poison"] != null, "kẻ đánh Cóc bị Trúng Độc")

func test_nine_lives(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "meo_den", {"cid": 555})
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 16, [m["uid"]])
	var back := b.find_card(555)
	t.check(not back.is_empty(), "Mèo Đen về tay")
	t.eq(int(back.get("hp_loss", 0)), 1, "máu tối đa -1")
	var tin := b.debug_place(0, 17, "tin_do")
	b.play_card(555, 17, [tin["uid"]])
	t.eq(b.unit_at(0, 17).get("max_hp", 0), 2, "Mèo Đen vào lại với 2 máu tối đa")

func test_nine_lives_runs_out(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "meo_den", {"cid": 556})
	m["hp_loss"] = 2
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 16, [m["uid"]])
	t.check(b.find_card(556).is_empty(), "hết mạng: không về tay")

func test_absorb(t) -> void:
	var b := gb()
	var cu := b.debug_place(0, 13, "cu_meo")
	var tin := b.debug_place(0, 12, "tin_do")
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 12, [tin["uid"]])
	t.eq(cu["atk"], 3, "Cú Mèo hấp thụ: 2 + 1")

func test_corpse_blast(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "ma_lai", {"atk": 0, "hp": 1})
	var g := b.debug_place(1, 5, "gac_mo")
	var x := b.debug_place(1, 8, "xuong")
	b.end_turn()
	t.eq(g["hp"], 4, "Kẻ Gác Mộ trúng Nổ Xác")
	t.eq(x["hp"], 1, "Nô Lệ Xương kề bên cũng trúng")

func test_burrow_free_move(t) -> void:
	var b := gb()
	var w := b.debug_place(0, 16, "giun_re")
	var s := b.debug_place(0, 18, "soi")
	t.check(8 in b.move_targets(w["uid"]), "Đào Hang: tới ô trống cùng làn")
	t.check(b.move_unit(w["uid"], 8)["ok"], "đào lên hàng giữa")
	t.check(not b.moved, "không tính lượt di chuyển")
	t.check(b.move_unit(s["uid"], 14)["ok"], "sinh vật khác vẫn di chuyển được")
	t.check(not b.can_move(w["uid"])["ok"], "Giun Rễ chỉ đào 1 lần/lượt")

func test_roots_grow(t) -> void:
	var b := gb()
	var n := b.debug_place(0, 16, "nai_re")
	b.end_turn()
	t.eq(n["max_hp"], 5, "đứng yên: +1 máu tối đa")
	b.move_unit(n["uid"], 17)
	b.end_turn()
	t.eq(n["max_hp"], 5, "vừa di chuyển: không mọc rễ")

func test_antler_support(t) -> void:
	var b := gb({"support": true})
	var s := b.debug_place(0, 9, "soi")
	b.debug_place(0, 13, "nai_re")
	t.eq(b.power(s), 5, "Gạc Rễ yểm trợ +2")
