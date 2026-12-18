extends RefCounted
## Phases 2-4 (docs/DESIGN.md): mutations + pacts, evolutions, spell cards, choose-style drawing,
## act 2-3 ritual tiles, bosses, elites, roguelike run.
## Cell = row*4 + lane. Row 0 enemy back, 1 enemy front, 2 middle, 3 your front, 4 your back.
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

# ---------------------------------------------------------------- mutations + pacts

func test_mutation_web_poison_with_pact(t) -> void:
	var b := gb()
	var viper := b.debug_place(0, 16, "viper")
	var acolyte := b.debug_place(0, 17, "acolyte")
	var e := b.debug_place(1, 4, "grave_warden")
	var c := b.debug_card("spider")
	var plan: Dictionary = b.transfer_plan(c, "venom")
	t.check("venom_web" in plan["mut_options"], "Nhện + Nọc Độc mở Tơ Độc")
	var r: Dictionary = b.play_card(c["cid"], 16, [viper["uid"], acolyte["uid"]],
		{"trait": "venom", "mutate": true, "mut": "venom_web", "pact": "flesh"})
	t.check(r["ok"], "triệu hồi Nhện có đột biến: %s" % r["reason"])
	var n := b.unit_at(0, 16)
	t.eq(n["slots"][0], "venom_web", "ô đặc tính là Tơ Độc")
	t.eq(n["pacts"].size(), 1, "có một khế ước")
	t.eq(n["atk"], 1, "Giá Xác: công 2 - 1")
	t.eq(n["max_hp"], 3, "Giá Xác: máu 4 - 1")
	t.check(e["stun"], "kẻ địch đối diện bị choáng")
	t.check(e["poison"] != null, "Tơ Độc: kèm Trúng Độc")

func test_pact_blood_cost(t) -> void:
	var b := gb()
	var c := b.debug_card("wolf", ["", ""], {"pacts": [{"kind": "blood", "for": "blood_venom"}]})
	t.eq(b.card_cost(c), 2, "Giá Máu: Sói 1 + 1")
	var c2 := b.debug_card("wolf", ["", ""], {"pacts": [{"kind": "flesh", "for": "blood_venom"}]})
	t.eq(int(Defs.card_stats(c2)["atk"]), 2, "Giá Xác trên thẻ: công 3 - 1")

func test_rite_same_row(t) -> void:
	var pact := [{"kind": "ritual", "for": "venom_web", "rite": "same_row"}]
	var b := gb()
	var a := b.debug_place(0, 16, "acolyte")
	var a2 := b.debug_place(0, 12, "acolyte")
	var c := b.debug_card("spider", ["", ""], {"pacts": pact})
	t.eq(b.ritual_cost(c, [a["uid"], a2["uid"]], 16), 4, "khác hàng: thiếu điều kiện, +2")
	t.check(b.validate_play(c["cid"], 16, [a["uid"], a2["uid"]], {}) != "", "2 máu không đủ 4")
	var b2 := gb()
	var x := b2.debug_place(0, 16, "acolyte")
	var y := b2.debug_place(0, 17, "acolyte")
	var c2 := b2.debug_card("spider", ["", ""], {"pacts": pact})
	t.eq(b2.validate_play(c2["cid"], 16, [x["uid"], y["uid"]], {}), "", "cùng hàng: đủ điều kiện")

func test_rite_rat_on_free_card(t) -> void:
	var pact := [{"kind": "ritual", "for": "stone_nest", "rite": "rat"}]
	var b := gb()
	var rat := b.debug_place(0, 16, "rat")
	var acolyte := b.debug_place(0, 18, "acolyte")
	var c := b.debug_card("turtle", ["stone_nest", ""], {"pacts": pact})
	t.eq(b.validate_play(c["cid"], 16, [rat["uid"]], {}), "", "Rùa giá 0: hiến một Chuột thoả Nghi Lễ")
	t.check(b.validate_play(c["cid"], 17, [], {}) != "", "không hiến gì: cần 2 máu")
	t.check(b.validate_play(c["cid"], 18, [acolyte["uid"]], {}) != "", "hiến Tín Đồ: sai loài, 1 máu < 2")

func test_ghost_hunger(t) -> void:
	var b := gb()
	var q := b.debug_place(0, 16, "crow", {"slots": ["hungry_ghost", ""]})
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 12, [q["uid"]])
	var n := 0
	for u in b.units_on(0):
		if u["id"] == "crow_spirit" and "lifesteal" in u["slots"]:
			n += 1
	t.eq(n, 2, "Hồn Đói: hai Hồn mang Hút Máu")

func test_ambush_bonus(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "wolf", {"slots": ["ambush", ""]})
	var e := b.debug_place(1, 5, "grave_warden")
	e["stun"] = true
	b.end_turn()
	t.check(not e["alive"], "Rình Rập: 3 + 2 hạ Kẻ Gác Mộ 5 máu đang choáng")

func test_fire_soul_candle(t) -> void:
	var b := gb()
	var m := b.debug_place(0, 16, "crow", {"slots": ["fire_soul", ""]})
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 12, [m["uid"]])
	t.check(b.is_lit_candle(16), "Hồn Lửa: để lại Nến đang cháy")
	t.eq(count(b, 0, "crow_spirit"), 2, "Hồn Quạ tránh ô Nến, vẫn sinh đủ")

# ---------------------------------------------------------------- evolutions

func test_turtle_nest_evolves(t) -> void:
	var b := gb()
	var r := b.debug_place(0, 12, "turtle", {"slots": ["stone_nest", ""]})
	t.check(r["shield"], "Tổ Đá có Mai Cứng")
	b.debug_place(1, 8, "rot_hound")
	b.end_turn()
	t.eq(count(b, 0, "rat_pup"), 1, "chặn đòn: sinh Chuột Con")
	t.eq(r["id"], "nest_turtle", "tiến hoá thành Rùa Tổ đầu lượt sau")
	t.check(r["uid"] in b.pending_pacts, "chờ chọn khế ước tiến hoá")
	b.choose_pact(r["uid"], "flesh")
	t.eq(r["atk"], 0, "Rùa Tổ Giá Xác: công 1 - 1")
	t.eq(r["max_hp"], 4, "Rùa Tổ Giá Xác: máu 5 - 1")
	t.check(b.pending_pacts.is_empty(), "đã chọn")

func test_plague_wolf_still_evolves(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 9, "wolf", {"slots": ["blood_venom", ""]})
	b.debug_place(1, 5, "grave_warden")
	b.end_turn()
	t.eq(s["id"], "plague_wolf", "Sói + Huyết Độc vẫn thành Sói Dịch")

func test_evolution_progress_text(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 9, "wolf", {"slots": ["ambush", ""]})
	t.check(b.evolution_progress(s).contains("0/2"), "tiến độ Sói Bóng 0/2")

# ---------------------------------------------------------------- spell cards

func test_spell_candle(t) -> void:
	var b := gb()
	var c := b.debug_card("light_candle")
	var r: Dictionary = b.cast_spell(c["cid"], [13], [])
	t.check(r["ok"], "Thắp Nến: %s" % r["reason"])
	t.check(b.is_lit_candle(13), "Nến đang cháy ở ô 13")
	t.eq(b.discard.size(), 1, "phép vào chồng bỏ")

func test_spell_curse_any_sacrifice(t) -> void:
	var b := gb()
	var acolyte := b.debug_place(0, 16, "acolyte")
	var e := b.debug_place(1, 4, "bone_thrall")
	var c := b.debug_card("minor_curse")
	var r: Dictionary = b.cast_spell(c["cid"], [4], [acolyte["uid"]])
	t.check(r["ok"], "Lời Nguyền: %s" % r["reason"])
	t.check(e["poison"] != null, "kẻ địch Trúng Độc")

func test_spell_swap(t) -> void:
	var b := gb()
	b.debug_place(0, 16, "acolyte")
	b.debug_place(0, 19, "wolf")
	var pay := b.debug_place(0, 17, "acolyte")
	var c := b.debug_card("body_swap")
	var r: Dictionary = b.cast_spell(c["cid"], [16, 19], [pay["uid"]])
	t.check(r["ok"], "Thay Xác: %s" % r["reason"])
	t.eq(b.unit_at(0, 16).get("id", ""), "wolf", "Sói sang ô 16")
	t.eq(b.unit_at(0, 19).get("id", ""), "acolyte", "Tín Đồ sang ô 19")

func test_spell_bell(t) -> void:
	var b := gb()
	var e1 := b.debug_place(1, 8, "bone_thrall")
	var e2 := b.debug_place(1, 9, "bone_thrall")
	var a := b.debug_place(0, 16, "acolyte")
	var a2 := b.debug_place(0, 17, "acolyte")
	var c := b.debug_card("bell_toll")
	t.check(b.cast_spell(c["cid"], [], [a["uid"], a2["uid"]])["ok"], "Tiếng Chuông tung được")
	t.check(e1["stun"] and e2["stun"], "mọi địch ở hàng giữa bị choáng")

func test_spell_pillar_is_permanent(t) -> void:
	var b := gb()
	var a := b.debug_place(0, 17, "acolyte")
	var c := b.debug_card("raise_pillar")
	t.check(b.cast_spell(c["cid"], [13], [a["uid"]])["ok"], "Dựng Cột")
	t.eq(b.tile_id(13), "pillar", "có Cột Đá")
	t.eq(b.tile_hp(13), 3, "Cột Đá 3 máu")
	b.end_turn()
	b.end_turn()
	b.end_turn()
	t.eq(b.tile_id(13), "pillar", "không hết hạn: tồn tại đến khi bị phá")

func test_spell_root_link(t) -> void:
	var b := gb()
	var a := b.debug_place(0, 16, "acolyte")
	var a2 := b.debug_place(0, 13, "acolyte")
	var c := b.debug_card("link_roots")
	var r: Dictionary = b.cast_spell(c["cid"], [12, 15], [a["uid"], a2["uid"]])
	t.check(r["ok"], "Nối Mạch: %s" % r["reason"])
	t.check(15 in b.neighbors(12), "ô 12 và 15 coi như kề nhau")
	var far := b.debug_place(0, 15, "acolyte")
	var wolf := b.debug_card("wolf")
	t.check(12 in b.valid_lanes([far["uid"]]), "hiến tế qua Mạch Rễ")
	t.check(b.play_card(wolf["cid"], 12, [far["uid"]])["ok"], "triệu hồi Sói ở ô 12 bằng vật ở ô 15")

func test_spell_blood_mark(t) -> void:
	var b := gb()
	var c := b.debug_card("blood_offering")
	t.check(b.cast_spell(c["cid"], [18], [])["ok"], "Máu Hiến")
	t.eq(b.hp[0], Defs.PLAYER_HP - 2, "mất 2 máu Triệu Hồi Sư")
	t.check(b.marks[18], "ô 18 có Vết Máu")

func test_spell_temp_mark(t) -> void:
	var b := gb()
	var s := b.debug_place(0, 16, "wolf")
	var a := b.debug_place(0, 17, "acolyte")
	var c := b.debug_card("fleeting_mark")
	t.check(b.cast_spell(c["cid"], [16], [a["uid"]])["ok"], "Khắc Tạm")
	var n := b.debug_card("spider")
	t.check("predator" in b.transfer_options(n, [s["uid"]]), "Sói có Dấu tạm: truyền được Săn Mồi")

# ---------------------------------------------------------------- drawing

func test_draw_choice_and_reshuffle(t) -> void:
	var b := gb({"draw_mode": "choose", "opening": 3,
		"deck": [{"cid": 1, "id": "wolf"}, {"cid": 2, "id": "turtle"}, {"cid": 3, "id": "light_candle"}]})
	t.eq(b.hand.size(), 3, "đầu trận rút đủ")
	t.check(not b.can_draw, "lượt 1 không rút")
	t.check(b.cast_spell(3, [13], [])["ok"], "tung Thắp Nến")
	b.end_turn()
	t.check(b.can_draw, "lượt 2: được chọn rút")
	t.check(b.draw_choice("deck")["ok"], "rút từ bộ bài (trộn lại chồng bỏ)")
	t.check(not b.find_card(3).is_empty(), "Thắp Nến quay về tay")
	t.check(not b.draw_choice("acolyte")["ok"], "mỗi lượt chỉ chọn một lần")

# ---------------------------------------------------------------- act 2-3 ritual tiles

func test_shadow_hides(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "darkness"}]})
	var hid := b.debug_place(0, 12, "acolyte")
	var r := b.debug_place(0, 16, "turtle")
	b.debug_place(1, 8, "rot_hound")
	b.end_turn()
	t.eq(hid["hp"], 1, "quân trong Bóng Tối không bị đánh")
	t.check(not r["shield"], "đòn đi xuyên tới Rùa phía sau")
	var b2 := gb({"tiles": [{"cell": 9, "id": "darkness"}]})
	b2.debug_place(0, 9, "wolf")
	b2.end_turn()
	t.eq(b2.hp[1], 10, "quân trong Bóng Tối không đánh")

func test_thorns(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "thorns"}]})
	var c := b.debug_card("turtle")
	b.play_card(c["cid"], 12, [])
	t.eq(b.unit_at(0, 12).get("hp", 0), 2, "bước vào Bụi Gai: -1")

func test_high_ground(t) -> void:
	var b := gb({"tiles": [{"cell": 13, "id": "high_ground"}], "support": true})
	b.debug_place(0, 13, "wolf")
	b.debug_place(0, 17, "acolyte")
	b.end_turn()
	t.eq(b.hp[1], 9, "Gò Cao: Sói đánh như Bay (ngoài hàng giữa chỉ 1 sát thương vào Triệu Hồi Sư)")

func test_grave_spawns_ghost(t) -> void:
	var b := gb({"tiles": [{"cell": 12, "id": "grave"}]})
	b.debug_place(0, 12, "acolyte")
	b.debug_place(1, 8, "rot_hound")
	b.end_turn()
	t.eq(count(b, 0, "crow_spirit"), 1, "chết trên Huyệt Mộ: sinh một Hồn")

func test_flood_cycle(t) -> void:
	var b := gb({"flood": true})
	for c in range(8, 20):
		b.debug_place(0, c, "turtle")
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
	t.eq(b.tile_id(cell), "pillar", "lượt 3: Cột Đá mọc ở ô đã báo")

# ---------------------------------------------------------------- bosses and elites

func test_boss_candle_keeper(t) -> void:
	var b := gb({"boss": "candle_keeper", "tiles": [{"cell": 13, "id": "candle"}]})
	t.eq(b.hp[1], 18, "Kẻ Giữ Nến 18 máu")
	var n := 0
	for c in b.tiles:
		if b.tiles[c]["id"] == "candle":
			n += 1
	t.check(n >= 2, "bàn có ít nhất 2 Nến")
	var r := b.debug_place(0, 12, "turtle")
	b.end_turn()
	b.end_turn()
	t.eq(String(b.boss_intent.get("kind", "")), "candles", "lượt 3: báo Lửa Nến")
	b.end_turn()
	t.check(r["hp"] < 3, "Nến đốt sinh vật đứng kề")

func test_boss_plague(t) -> void:
	var b := gb({"boss": "plague_bishop"})
	var a := b.debug_place(0, 16, "turtle")
	b.debug_place(0, 17, "turtle")
	b.end_turn()
	b.end_turn()
	t.eq(int(b.boss_intent.get("row", -1)), 4, "nhắm hàng đông quân nhất")
	b.end_turn()
	t.check(a["poison"] != null or a["hp"] < 3, "hàng bị chỉ định trúng độc")

func test_boss_push(t) -> void:
	var b := gb({"boss": "root_warden"})
	b.hp[1] = 10
	var r := b.debug_place(0, 12, "turtle")
	b.end_turn()
	b.end_turn()
	t.eq(String(b.boss_intent.get("kind", "")), "push", "dưới nửa máu: báo đẩy lùi")
	b.end_turn()
	t.eq(r["lane"], 16, "hàng tiền bị đẩy lùi về hậu")

func test_elite_wax_priest(t) -> void:
	var b := gb()
	b.debug_place(1, 5, "wax_priest")
	b.end_turn()
	var lit := 0
	for c in b.tiles:
		if b.is_lit_candle(c):
			lit += 1
	t.check(lit >= 1, "Thầy Tế Sáp thắp Nến")

func test_elite_maggot_mother(t) -> void:
	var b := gb()
	b.debug_place(1, 4, "maggot_mother")
	b.end_turn()
	t.eq(count(b, 1, "maggot"), 0, "lượt lẻ chưa đẻ")
	b.end_turn()
	t.eq(count(b, 1, "maggot"), 1, "Mẹ Giòi đẻ một Giòi ở lượt chẵn")

# ---------------------------------------------------------------- balance fixes (design review)

func test_attack_range(t) -> void:
	var b := gb()
	var acolyte := b.debug_place(0, 16, "acolyte")
	b.debug_place(1, 0, "rot_hound")
	b.debug_place(1, 1, "rot_hound")
	b.end_turn()
	t.eq(acolyte["hp"], 1, "địch ở hậu trận (cách 4 hàng) không với tới")
	var b2 := gb()
	var s := b2.debug_place(0, 16, "wolf")
	var e := b2.debug_place(1, 4, "grave_warden")
	b2.end_turn()
	t.eq(e["hp"], 5, "Sói hậu bạn không với tới tiền địch (3 hàng)")
	t.check(s["alive"], "")

func test_fly_summoner_cap(t) -> void:
	var b := gb()
	b.debug_place(0, 16, "flying_head")
	b.end_turn()
	t.eq(b.hp[1], 9, "Ma Lai 3 công từ hậu trận: chỉ 1 vào Triệu Hồi Sư")
	var b2 := gb()
	b2.debug_place(0, 9, "flying_head")
	b2.end_turn()
	t.eq(b2.hp[1], 7, "đứng hàng giữa: đủ 3")

func test_army_wipe_wins(t) -> void:
	var b0 := gb({"army": 1, "pool": ["bone_thrall"]})
	t.eq(b0.army, 0, "lượt 1 đã xếp hết 1 quân vào hàng chờ")
	var b := gb({"army": 0, "pool": ["bone_thrall"]})
	b.debug_place(1, 8, "bone_thrall")
	b.debug_place(0, 12, "wolf")
	b.end_turn()
	t.eq(b.winner, 0, "hết quân dự bị và hạ con cuối: thắng")

func test_cards_recycle_in_rogue(t) -> void:
	var b := gb({"draw_mode": "choose"})
	var m := b.debug_place(0, 16, "rat", {"cid": 77})
	var c := b.debug_card("wolf")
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
	var wolf: Dictionary = run._find("wolf")
	b.tiles[13] = {"id": "darkness", "lit": true}
	b.debug_place(0, 13, "wolf", {"cid": wolf["cid"], "slots": ["lifesteal", ""]})
	b.phase = "over"
	b.winner = 0
	run.end_battle(b)
	t.eq(wolf["slots"][0], "", "trốn trong Bóng Tối lúc hết trận: mất đặc tính")

# ---------------------------------------------------------------- roguelike run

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

func test_rogue_map_paths(t) -> void:
	# every node leads somewhere, every node above is reachable, lines never cross (20 seeds)
	var ok_out := true
	var ok_in := true
	var ok_cross := true
	for sd in range(1, 21):
		var run := R.new()
		run.battle_script = G
		run.start_rogue(sd, null)
		for a in run.map.size():
			var floors: Array = run.map[a]
			for f in floors.size() - 1:
				var pairs: Array = []
				var reached := {}
				for i in floors[f].size():
					var outs: Array = run.edges[a][f][i]
					if outs.is_empty():
						ok_out = false
					for j in outs:
						reached[j] = true
						pairs.append([i, j])
				if reached.size() != floors[f + 1].size():
					ok_in = false
				for p in pairs:
					for q in pairs:
						if (p[0] < q[0] and p[1] > q[1]):
							ok_cross = false
	t.check(ok_out, "mọi nút đều có đường đi lên")
	t.check(ok_in, "mọi nút tầng trên đều tới được")
	t.check(ok_cross, "đường nối không cắt nhau")

func test_rogue_map_follow_path(t) -> void:
	var run := R.new()
	run.battle_script = G
	run.start_rogue(5, null)
	t.eq(run.available().size(), run.map[0][0].size(), "tầng 1: chọn nút nào cũng được")
	run.choose_node(0)
	var first: int = run.path[0][0]
	# skip the battle: go straight to the next floor
	run.floor_i = 1
	run.node = ""
	run.phase = "map"
	t.eq(run.available(), run.edges[0][0][first], "tầng 2: chỉ các nút nối với nút đã chọn")
	t.check(not run.choose_node(run.available().size()), "không chọn được nút ngoài đường nối")

func test_rogue_survival_rule(t) -> void:
	restore_flags()
	var run := R.new()
	run.battle_script = G
	run.start_rogue(9, null)
	run.choose_node(0)
	var b = run.new_battle()
	b.start()
	var wolf: Dictionary = run._find("wolf")
	var bat: Dictionary = run._find("bat")
	var turtle: Dictionary = run._find("turtle")
	b.debug_place(0, 12, "wolf", {"cid": wolf["cid"], "slots": ["lifesteal", ""]})
	var d = b.debug_place(0, 13, "bat", {"cid": bat["cid"], "slots": ["blood_venom", "venom"]})
	d["alive"] = false
	b.board[0][13] = 0
	var r = b.debug_place(0, 14, "nest_turtle", {"cid": turtle["cid"], "pacts": [{"kind": "blood", "for": "stone_nest"}]})
	b.phase = "over"
	b.winner = 0
	b.hp[0] = 15
	t.eq(run.end_battle(b), "reward", "thắng: phần thưởng")
	t.eq(wolf["slots"][0], "lifesteal", "sống sót: giữ đặc tính thừa hưởng")
	t.eq(bat["slots"], ["blood_venom", ""], "chết: mất đặc tính thường, giữ đột biến")
	t.eq(turtle["id"], "nest_turtle", "tiến hoá giữ vĩnh viễn")
	t.eq(int(Defs.card_stats(turtle)["cost"]), 1, "Rùa Tổ: giá gốc 0 + Giá Máu")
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
	c["pacts"] = [{"kind": "flesh", "for": "stone_nest"}]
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
	run.event_id = "mute_statue"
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
