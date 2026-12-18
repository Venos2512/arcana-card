extends RefCounted
## Giai đoạn 2-4 (docs/DESIGN.md): đột biến + khế ước, tiến hoá, thẻ phép, rút bài kiểu chọn,
## ô nghi lễ chặng 2-3, trùm, tinh anh, vòng roguelike.
## Ô = hàng*4 + làn. Hàng 0 hậu địch, 1 tiền địch, 2 giữa, 3 tiền bạn, 4 hậu bạn.
const G = preload("res://core/battle_grid.gd")
const Defs = preload("res://core/defs.gd")
const R = preload("res://core/run_state.gd")
const BG = preload("res://tests/bots_grid.gd")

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

static func restore_flags() -> void:
	G.ENEMY_HP_BONUS = 4
	G.BLOOD_MARKS = true
	G.SUPPORT = true
	G.DOUBLE_EVERY = 3

static func count(b, side: int, id: String) -> int:
	var n := 0
	for u in b.units_on(side):
		if u["id"] == id:
			n += 1
	return n

# ---------------------------------------------------------------- đột biến + khế ước

func test_mutation_web_poison_with_pact(t) -> void:
	var b := gb()
	var ran := b.debug_place(0, 16, "ran")
	var tin := b.debug_place(0, 17, "tin_do")
	var e := b.debug_place(1, 4, "gac_mo")
	var c := b.debug_card("nhen")
	var plan: Dictionary = b.transfer_plan(c, "noc_doc")
	t.check("to_doc" in plan["mut_options"], "Nhện + Nọc Độc mở Tơ Độc")
	var r: Dictionary = b.play_card(c["cid"], 16, [ran["uid"], tin["uid"]],
		{"trait": "noc_doc", "mutate": true, "mut": "to_doc", "pact": "xac"})
	t.check(r["ok"], "triệu hồi Nhện có đột biến: %s" % r["reason"])
	var n := b.unit_at(0, 16)
	t.eq(n["slots"][0], "to_doc", "ô đặc tính là Tơ Độc")
	t.eq(n["pacts"].size(), 1, "có một khế ước")
	t.eq(n["atk"], 1, "Giá Xác: công 2 - 1")
	t.eq(n["max_hp"], 3, "Giá Xác: máu 4 - 1")
	t.check(e["stun"], "kẻ địch đối diện bị choáng")
	t.check(e["poison"] != null, "Tơ Độc: kèm Trúng Độc")

func test_pact_blood_cost(t) -> void:
	var b := gb()
	var c := b.debug_card("soi", ["", ""], {"pacts": [{"kind": "mau", "for": "huyet_doc"}]})
	t.eq(b.card_cost(c), 2, "Giá Máu: Sói 1 + 1")
	var c2 := b.debug_card("soi", ["", ""], {"pacts": [{"kind": "xac", "for": "huyet_doc"}]})
	t.eq(int(Defs.card_stats(c2)["atk"]), 2, "Giá Xác trên thẻ: công 3 - 1")

func test_rite_same_row(t) -> void:
	var pact := [{"kind": "nghi_le", "for": "to_doc", "rite": "same_row"}]
	var b := gb()
	var a := b.debug_place(0, 16, "tin_do")
	var a2 := b.debug_place(0, 12, "tin_do")
	var c := b.debug_card("nhen", ["", ""], {"pacts": pact})
	t.eq(b.ritual_cost(c, [a["uid"], a2["uid"]], 16), 4, "khác hàng: thiếu điều kiện, +2")
	t.check(b.validate_play(c["cid"], 16, [a["uid"], a2["uid"]], {}) != "", "2 máu không đủ 4")
	var b2 := gb()
	var x := b2.debug_place(0, 16, "tin_do")
	var y := b2.debug_place(0, 17, "tin_do")
	var c2 := b2.debug_card("nhen", ["", ""], {"pacts": pact})
	t.eq(b2.validate_play(c2["cid"], 16, [x["uid"], y["uid"]], {}), "", "cùng hàng: đủ điều kiện")

func test_rite_rat_on_free_card(t) -> void:
	var pact := [{"kind": "nghi_le", "for": "to_da", "rite": "rat"}]
	var b := gb()
	var rat := b.debug_place(0, 16, "chuot")
	var tin := b.debug_place(0, 18, "tin_do")
	var c := b.debug_card("rua", ["to_da", ""], {"pacts": pact})
	t.eq(b.validate_play(c["cid"], 16, [rat["uid"]], {}), "", "Rùa giá 0: hiến một Chuột thoả Nghi Lễ")
	t.check(b.validate_play(c["cid"], 17, [], {}) != "", "không hiến gì: cần 2 máu")
	t.check(b.validate_play(c["cid"], 18, [tin["uid"]], {}) != "", "hiến Tín Đồ: sai loài, 1 máu < 2")

func test_ghost_hunger(t) -> void:
	var b := gb()
	var q := b.debug_place(0, 16, "qua", {"slots": ["hon_doi", ""]})
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 12, [q["uid"]])
	var n := 0
	for u in b.units_on(0):
		if u["id"] == "hon_qua" and "hut_mau" in u["slots"]:
			n += 1
	t.eq(n, 2, "Hồn Đói: hai Hồn mang Hút Máu")

func test_ambush_bonus(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "soi", {"slots": ["rinh_rap", ""]})
	var e := b.debug_place(1, 5, "gac_mo")
	e["stun"] = true
	b.end_turn()
	t.check(not e["alive"], "Rình Rập: 3 + 2 hạ Kẻ Gác Mộ 5 máu đang choáng")

func test_fire_soul_candle(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "qua", {"slots": ["hon_lua", ""]})
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 12, [m["uid"]])
	t.check(b.is_lit_candle(16), "Hồn Lửa: để lại Nến đang cháy")
	t.eq(count(b, 0, "hon_qua"), 2, "Hồn Quạ tránh ô Nến, vẫn sinh đủ")

# ---------------------------------------------------------------- tiến hoá

func test_turtle_nest_evolves(t) -> void:
	var b := gb()
	var r := b.debug_place(0, 12, "rua", {"slots": ["to_da", ""]})
	t.check(r["shield"], "Tổ Đá có Mai Cứng")
	b.debug_place(1, 8, "cho_muc")
	b.end_turn()
	t.eq(count(b, 0, "chuot_con"), 1, "chặn đòn: sinh Chuột Con")
	t.eq(r["id"], "rua_to", "tiến hoá thành Rùa Tổ đầu lượt sau")
	t.check(r["uid"] in b.pending_pacts, "chờ chọn khế ước tiến hoá")
	b.choose_pact(r["uid"], "xac")
	t.eq(r["atk"], 0, "Rùa Tổ Giá Xác: công 1 - 1")
	t.eq(r["max_hp"], 4, "Rùa Tổ Giá Xác: máu 5 - 1")
	t.check(b.pending_pacts.is_empty(), "đã chọn")

func test_plague_wolf_still_evolves(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 9, "soi", {"slots": ["huyet_doc", ""]})
	b.debug_place(1, 5, "gac_mo")
	b.end_turn()
	t.eq(s["id"], "soi_dich", "Sói + Huyết Độc vẫn thành Sói Dịch")

func test_evolution_progress_text(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 9, "soi", {"slots": ["rinh_rap", ""]})
	t.check(b.evolution_progress(s).contains("0/2"), "tiến độ Sói Bóng 0/2")

# ---------------------------------------------------------------- thẻ phép

func test_spell_candle(t) -> void:
	var b := gb()
	var c := b.debug_card("thap_nen")
	var r: Dictionary = b.cast_spell(c["cid"], [13], [])
	t.check(r["ok"], "Thắp Nến: %s" % r["reason"])
	t.check(b.is_lit_candle(13), "Nến đang cháy ở ô 13")
	t.eq(b.discard.size(), 1, "phép vào chồng bỏ")

func test_spell_curse_any_sacrifice(t) -> void:
	var b := gb()
	var tin := b.debug_place(0, 16, "tin_do")
	var e := b.debug_place(1, 4, "xuong")
	var c := b.debug_card("loi_nguyen")
	var r: Dictionary = b.cast_spell(c["cid"], [4], [tin["uid"]])
	t.check(r["ok"], "Lời Nguyền: %s" % r["reason"])
	t.check(e["poison"] != null, "kẻ địch Trúng Độc")

func test_spell_swap(t) -> void:
	var b := gb()
	b.debug_place(0, 16, "tin_do")
	b.debug_place(0, 19, "soi")
	var pay := b.debug_place(0, 17, "tin_do")
	var c := b.debug_card("thay_xac")
	var r: Dictionary = b.cast_spell(c["cid"], [16, 19], [pay["uid"]])
	t.check(r["ok"], "Thay Xác: %s" % r["reason"])
	t.eq(b.unit_at(0, 16).get("id", ""), "soi", "Sói sang ô 16")
	t.eq(b.unit_at(0, 19).get("id", ""), "tin_do", "Tín Đồ sang ô 19")

func test_spell_bell(t) -> void:
	var b := gb()
	var e1 := b.debug_place(1, 8, "xuong")
	var e2 := b.debug_place(1, 9, "xuong")
	var a := b.debug_place(0, 16, "tin_do")
	var a2 := b.debug_place(0, 17, "tin_do")
	var c := b.debug_card("tieng_chuong")
	t.check(b.cast_spell(c["cid"], [], [a["uid"], a2["uid"]])["ok"], "Tiếng Chuông tung được")
	t.check(e1["stun"] and e2["stun"], "mọi địch ở hàng giữa bị choáng")

func test_spell_pillar_expires(t) -> void:
	var b := gb()
	var a := b.debug_place(0, 17, "tin_do")
	var c := b.debug_card("dung_cot")
	t.check(b.cast_spell(c["cid"], [13], [a["uid"]])["ok"], "Dựng Cột")
	t.eq(b.tile_id(13), "cot_da", "có Cột Đá")
	b.end_turn()
	t.eq(b.tile_id(13), "cot_da", "còn 1 lượt")
	b.end_turn()
	t.eq(b.tile_id(13), "", "hết hạn sau 2 lượt")

func test_spell_root_link(t) -> void:
	var b := gb()
	var a := b.debug_place(0, 16, "tin_do")
	var a2 := b.debug_place(0, 13, "tin_do")
	var c := b.debug_card("noi_mach")
	var r: Dictionary = b.cast_spell(c["cid"], [12, 15], [a["uid"], a2["uid"]])
	t.check(r["ok"], "Nối Mạch: %s" % r["reason"])
	t.check(15 in b.neighbors(12), "ô 12 và 15 coi như kề nhau")
	var far := b.debug_place(0, 15, "tin_do")
	var soi := b.debug_card("soi")
	t.check(12 in b.valid_lanes([far["uid"]]), "hiến tế qua Mạch Rễ")
	t.check(b.play_card(soi["cid"], 12, [far["uid"]])["ok"], "triệu hồi Sói ở ô 12 bằng vật ở ô 15")

func test_spell_blood_mark(t) -> void:
	var b := gb()
	var c := b.debug_card("mau_hien")
	t.check(b.cast_spell(c["cid"], [18], [])["ok"], "Máu Hiến")
	t.eq(b.hp[0], Defs.PLAYER_HP - 2, "mất 2 máu Triệu Hồi Sư")
	t.check(b.marks[18], "ô 18 có Vết Máu")

func test_spell_temp_mark(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 16, "soi")
	var a := b.debug_place(0, 17, "tin_do")
	var c := b.debug_card("khac_tam")
	t.check(b.cast_spell(c["cid"], [16], [a["uid"]])["ok"], "Khắc Tạm")
	var n := b.debug_card("nhen")
	t.check("san_moi" in b.transfer_options(n, [s["uid"]]), "Sói có Dấu tạm: truyền được Săn Mồi")

# ---------------------------------------------------------------- rút bài

func test_draw_choice_and_reshuffle(t) -> void:
	var b := gb({"draw_mode": "choose", "opening": 3,
		"deck": [{"cid": 1, "id": "soi"}, {"cid": 2, "id": "rua"}, {"cid": 3, "id": "thap_nen"}]})
	t.eq(b.hand.size(), 3, "đầu trận rút đủ")
	t.check(not b.can_draw, "lượt 1 không rút")
	t.check(b.cast_spell(3, [13], [])["ok"], "tung Thắp Nến")
	b.end_turn()
	t.check(b.can_draw, "lượt 2: được chọn rút")
	t.check(b.draw_choice("deck")["ok"], "rút từ bộ bài (trộn lại chồng bỏ)")
	t.check(not b.find_card(3).is_empty(), "Thắp Nến quay về tay")
	t.check(not b.draw_choice("tin_do")["ok"], "mỗi lượt chỉ chọn một lần")

# ---------------------------------------------------------------- ô nghi lễ chặng 2-3

func test_shadow_hides(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "bong_toi"}]})
	var hid := b.debug_place(0, 12, "tin_do")
	var r := b.debug_place(0, 16, "rua")
	b.debug_place(1, 8, "cho_muc")
	b.end_turn()
	t.eq(hid["hp"], 1, "quân trong Bóng Tối không bị đánh")
	t.check(not r["shield"], "đòn đi xuyên tới Rùa phía sau")
	var b2 := gb({"tiles": [{"cell": 9, "id": "bong_toi"}]})
	b2.debug_place(0, 9, "soi")
	b2.end_turn()
	t.eq(b2.hp[1], 10, "quân trong Bóng Tối không đánh")

func test_thorns(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "bui_gai"}]})
	var c := b.debug_card("rua")
	b.play_card(c["cid"], 12, [])
	t.eq(b.unit_at(0, 12).get("hp", 0), 2, "bước vào Bụi Gai: -1")

func test_high_ground(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "go_cao"}], "support": true})
	b.debug_place(0, 13, "soi")
	b.debug_place(0, 17, "tin_do")
	b.end_turn()
	t.eq(b.hp[1], 9, "Gò Cao: Sói đánh như Bay (ngoài hàng giữa chỉ 1 sát thương vào Triệu Hồi Sư)")

func test_grave_spawns_ghost(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "huyet_mo"}]})
	b.debug_place(0, 12, "tin_do")
	b.debug_place(1, 8, "cho_muc")
	b.end_turn()
	t.eq(count(b, 0, "hon_qua"), 1, "chết trên Huyệt Mộ: sinh một Hồn")

func test_flood_cycle(t) -> void:
	var b := gb({"flood": true})
	for c in range(8, 20):
		b.debug_place(0, c, "rua")
	b.end_turn()
	t.check(b.flood_warn >= 1, "lượt 2: báo nước dâng")
	var warned := b.flood_warn
	b.end_turn()
	t.eq(b.flood_row, warned, "lượt 3: hàng được báo bị ngập")
	if warned >= 2:
		t.eq(b.unit_at(0, warned * 4).get("hp", 0), 2, "quân trong hàng ngập mất 1 máu")
	b.end_turn()
	t.eq(b.flood_row, -1, "lượt 4: nước rút")

func test_roots_grow(t) -> void:
	var b := gb({"roots": true})
	b.end_turn()
	t.check(b.root_warn >= 0, "lượt 2: báo rễ mọc")
	var cell := b.root_warn
	b.end_turn()
	t.eq(b.tile_id(cell), "cot_da", "lượt 3: Cột Đá mọc ở ô đã báo")

# ---------------------------------------------------------------- trùm và tinh anh

func test_boss_candle_keeper(t) -> void:
	var b := gb({"boss": "ke_giu_nen", "tiles": [{"cell": 13, "id": "nen"}]})
	t.eq(b.hp[1], 18, "Kẻ Giữ Nến 18 máu")
	var n := 0
	for c in b.tiles:
		if b.tiles[c]["id"] == "nen":
			n += 1
	t.check(n >= 2, "bàn có ít nhất 2 Nến")
	var r := b.debug_place(0, 12, "rua")
	b.end_turn()
	b.end_turn()
	t.eq(String(b.boss_intent.get("kind", "")), "candles", "lượt 3: báo Lửa Nến")
	b.end_turn()
	t.check(r["hp"] < 3, "Nến đốt sinh vật đứng kề")

func test_boss_plague(t) -> void:
	var b := gb({"boss": "giam_muc_dich"})
	var a := b.debug_place(0, 16, "rua")
	b.debug_place(0, 17, "rua")
	b.end_turn()
	b.end_turn()
	t.eq(int(b.boss_intent.get("row", -1)), 4, "nhắm hàng đông quân nhất")
	b.end_turn()
	t.check(a["poison"] != null or a["hp"] < 3, "hàng bị chỉ định trúng độc")

func test_boss_push(t) -> void:
	var b := gb({"boss": "ke_gac_re"})
	b.hp[1] = 10
	var r := b.debug_place(0, 12, "rua")
	b.end_turn()
	b.end_turn()
	t.eq(String(b.boss_intent.get("kind", "")), "push", "dưới nửa máu: báo đẩy lùi")
	b.end_turn()
	t.eq(r["lane"], 16, "hàng tiền bị đẩy lùi về hậu")

func test_elite_wax_priest(t) -> void:
	var b := gb()
	b.debug_place(1, 5, "thay_te_sap")
	b.end_turn()
	var lit := 0
	for c in b.tiles:
		if b.is_lit_candle(c):
			lit += 1
	t.check(lit >= 1, "Thầy Tế Sáp thắp Nến")

func test_elite_maggot_mother(t) -> void:
	var b := gb()
	b.debug_place(1, 4, "me_gioi")
	b.end_turn()
	t.eq(count(b, 1, "gioi"), 0, "lượt lẻ chưa đẻ")
	b.end_turn()
	t.eq(count(b, 1, "gioi"), 1, "Mẹ Giòi đẻ một Giòi ở lượt chẵn")

# ---------------------------------------------------------------- sửa cân bằng (đánh giá thiết kế)

func test_attack_range(t) -> void:
	var b := gb()
	var tin := b.debug_place(0, 16, "tin_do")
	b.debug_place(1, 0, "cho_muc")
	b.debug_place(1, 1, "cho_muc")
	b.end_turn()
	t.eq(tin["hp"], 1, "địch ở hậu trận (cách 4 hàng) không với tới")
	var b2 := gb()
	var s := b2.debug_place(0, 16, "soi")
	var e := b2.debug_place(1, 4, "gac_mo")
	b2.end_turn()
	t.eq(e["hp"], 5, "Sói hậu bạn không với tới tiền địch (3 hàng)")
	t.check(s["alive"], "")

func test_fly_summoner_cap(t) -> void:
	var b := gb()
	b.debug_place(0, 16, "ma_lai")
	b.end_turn()
	t.eq(b.hp[1], 9, "Ma Lai 3 công từ hậu trận: chỉ 1 vào Triệu Hồi Sư")
	var b2 := gb()
	b2.debug_place(0, 9, "ma_lai")
	b2.end_turn()
	t.eq(b2.hp[1], 7, "đứng hàng giữa: đủ 3")

func test_army_wipe_wins(t) -> void:
	var b0 := gb({"army": 1, "pool": ["xuong"]})
	t.eq(b0.army, 0, "lượt 1 đã xếp hết 1 quân vào hàng chờ")
	var b := gb({"army": 0, "pool": ["xuong"]})
	b.debug_place(1, 8, "xuong")
	b.debug_place(0, 12, "soi")
	b.end_turn()
	t.eq(b.winner, 0, "hết quân dự bị và hạ con cuối: thắng")

func test_cards_recycle_in_rogue(t) -> void:
	var b := gb({"draw_mode": "choose"})
	var m := b.debug_place(0, 16, "chuot", {"cid": 77})
	var c := b.debug_card("soi")
	b.play_card(c["cid"], 16, [m["uid"]])
	var found := false
	for d in b.discard:
		if d["cid"] == 77:
			found = true
	t.check(found, "thẻ Chuột bị hiến tế vào chồng bỏ")

func test_shadow_does_not_keep_traits(t) -> void:
	restore_flags()
	var run := R.new()
	run.battle_script = G
	run.start_rogue(4, null)
	run.choose_node(0)
	var b = run.new_battle()
	b.start()
	var soi: Dictionary = run._find("soi")
	b.tiles[13] = {"id": "bong_toi", "lit": true}
	b.debug_place(0, 13, "soi", {"cid": soi["cid"], "slots": ["hut_mau", ""]})
	b.phase = "over"
	b.winner = 0
	run.end_battle(b)
	t.eq(soi["slots"][0], "", "trốn trong Bóng Tối lúc hết trận: mất đặc tính")

# ---------------------------------------------------------------- vòng roguelike

func test_rogue_start(t) -> void:
	var run := R.new()
	run.battle_script = G
	run.start_rogue(5, null)
	t.eq(run.phase, "map", "bắt đầu ở bản đồ")
	t.eq(run.deck.size(), Defs.START_DECK.size(), "bộ bài khởi đầu 8 lá")
	t.eq(run.hp_run, Defs.RUN_HP, "máu khởi đầu")
	t.eq(run.map.size(), 3, "3 chặng")
	t.eq(run.map[0][run.map[0].size() - 1], ["boss"], "tầng cuối là trùm")
	t.check(run.choose_node(0), "chọn nút đầu")
	t.eq(run.phase, "battle", "vào trận")
	restore_flags()
	var b = run.new_battle()
	t.eq(b.hand.size(), 4, "đầu trận rút 4")
	t.eq(b.draw_mode, "choose", "rút bài kiểu chọn")
	t.eq(b.hp[0], Defs.RUN_HP, "máu Triệu Hồi Sư theo ván")
	t.eq(b.hp[1], Defs.ENEMY_HP_NORMAL, "địch trận thường 14 máu")

func test_rogue_survival_rule(t) -> void:
	restore_flags()
	var run := R.new()
	run.battle_script = G
	run.start_rogue(9, null)
	run.choose_node(0)
	var b = run.new_battle()
	b.start()
	var soi: Dictionary = run._find("soi")
	var doi: Dictionary = run._find("doi")
	var rua: Dictionary = run._find("rua")
	b.debug_place(0, 12, "soi", {"cid": soi["cid"], "slots": ["hut_mau", ""]})
	var d = b.debug_place(0, 13, "doi", {"cid": doi["cid"], "slots": ["huyet_doc", "noc_doc"]})
	d["alive"] = false
	b.board[0][13] = 0
	var r = b.debug_place(0, 14, "rua_to", {"cid": rua["cid"], "pacts": [{"kind": "mau", "for": "to_da"}]})
	b.phase = "over"
	b.winner = 0
	b.hp[0] = 15
	t.eq(run.end_battle(b), "reward", "thắng: phần thưởng")
	t.eq(soi["slots"][0], "hut_mau", "sống sót: giữ đặc tính thừa hưởng")
	t.eq(doi["slots"], ["huyet_doc", ""], "chết: mất đặc tính thường, giữ đột biến")
	t.eq(rua["id"], "rua_to", "tiến hoá giữ vĩnh viễn")
	t.eq(int(Defs.card_stats(rua)["cost"]), 1, "Rùa Tổ: giá gốc 0 + Giá Máu")
	t.eq(run.hp_run, 15 + Defs.WIN_HEAL, "máu giữ qua trận (+hồi khi thắng)")
	t.eq(run.reward_cards.size(), 3, "3 thẻ để chọn")
	var n: int = run.deck.size()
	run.take_reward(0)
	t.eq(run.deck.size(), n + 1, "nhận thẻ")
	t.eq(run.phase, "map", "về bản đồ")
	t.eq(run.floor_i, 1, "lên tầng")
	t.check(r != null, "")

func test_rogue_camp_shop_event(t) -> void:
	var run := R.new()
	run.start_rogue(3, null)
	run.phase = "camp"
	run.node = "camp"
	run.hp_run = 10
	run.camp_heal()
	t.eq(run.hp_run, 10 + ceili(Defs.RUN_HP * Defs.CAMP_HEAL), "Lửa Trại hồi 30%")
	var c: Dictionary = run.deck[0]
	c["pacts"] = [{"kind": "xac", "for": "to_da"}]
	run.phase = "camp"
	t.check(run.camp_remove_pact(c["cid"], 0), "gỡ khế ước")
	t.eq(c["pacts"].size(), 0, "đã gỡ")
	t.eq(run.phase, "map", "gỡ khế ước tốn lượt Lửa Trại")
	run.phase = "camp"
	run.camp_upgrade(c["cid"])
	t.eq(c.get("buff", [0, 0]), [1, 1], "nâng +1/+1")
	run.phase = "shop"
	run.node = "shop"
	run._gen_shop()
	run.coins = 30
	var n: int = run.deck.size()
	t.check(run.shop_buy(0), "mua thẻ")
	t.eq(run.deck.size(), n + 1, "thêm vào bộ bài")
	t.check(run.shop_engrave(run.deck[1]["cid"]), "Khắc Dấu")
	t.check(run.deck[1].get("marked", false), "đã có Dấu")
	t.check(run.shop_remove(run.deck[2]["cid"]), "xoá thẻ")
	t.eq(run.remove_price(), Defs.REMOVE_PRICE + 2, "giá xoá tăng")
	run.phase = "event"
	run.node = "event"
	run.event_id = "tuong_cam"
	run.hp_run = 5
	run.event_choose("pray")
	t.eq(run.hp_run, 10, "Tượng Câm: cầu nguyện hồi 5")

func test_rogue_bot_smoke(t) -> void:
	restore_flags()
	var run := R.new()
	run.battle_script = G
	run.start_rogue(11, null)
	var res: Dictionary = BG.play_rogue(run, 3)
	t.check(res["ok"], "bot chơi 3 trận roguelike không lỗi: %s" % res.get("err", ""))
	print("    [rogue] bot dừng ở chặng %d tầng %d, máu %d" % [run.act + 1, run.floor_i + 1, run.hp_run])
