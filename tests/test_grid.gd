extends RefCounted
## Rules of the 4-lane x 5-row board (core/battle_grid.gd). Cell = row*4 + lane.
## Row 0 enemy back (0-3), 1 enemy front (4-7), 2 middle (8-11), 3 your front (12-15), 4 your back (16-19).
const G = preload("res://core/battle_grid.gd")
const Defs = preload("res://core/defs.gd")

static func gb(opts: Dictionary = {}) -> G:
	G.ENEMY_HP_BONUS = 0  # rules tests assume the original 10 HP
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

func test_enemy_hp_bonus(t) -> void:
	G.ENEMY_HP_BONUS = 4
	var b := G.new()
	b.setup({"seed": 1, "start_units": [], "scripted": [], "pool": []})
	t.eq(b.hp[1], 14, "địch 10 + 4 máu trên sân 4x5")
	G.ENEMY_HP_BONUS = 4

func test_start_unit_back_row(t) -> void:
	var b := gb({"start_units": [{"id": "acolyte", "lane": 1}]})
	t.eq(b.unit_at(0, 17).get("id", ""), "acolyte", "Tín Đồ đứng hậu trận làn giữa")

func test_sacrifice_must_be_adjacent(t) -> void:
	var b := gb()
	var acolyte := b.debug_place(0, 16, "acolyte")
	var c := b.debug_card("bat")
	t.check(13 not in b.valid_lanes([acolyte["uid"]]), "ô 13 không kề ô 16")
	t.check(12 in b.valid_lanes([acolyte["uid"]]), "ô 12 kề ô 16")
	t.check(16 in b.valid_lanes([acolyte["uid"]]), "đặt ngay chỗ vật hiến tế")
	var bad: Dictionary = b.play_card(c["cid"], 18, [acolyte["uid"]])
	t.check(not bad["ok"], "ô xa bị từ chối")
	var ok: Dictionary = b.play_card(c["cid"], 12, [acolyte["uid"]])
	t.check(ok["ok"], "ô kề được chấp nhận")
	t.eq(b.unit_at(0, 12).get("id", ""), "bat", "Dơi ở ô 12")

func test_cannot_summon_in_middle(t) -> void:
	var b := gb()
	b.debug_card("turtle")
	t.check(not (9 in b.valid_lanes([])), "hàng giữa không triệu hồi")
	t.eq(b.valid_lanes([]).size(), 8, "8 ô trống của bạn")

func test_two_cost_needs_two_adjacent(t) -> void:
	var b := gb()
	b.debug_place(0, 16, "acolyte")
	b.debug_place(0, 14, "acolyte")
	var c := b.debug_card("spider")
	t.check(not b.can_play_card(c["cid"])["ok"], "hai vật hiến tế không cùng kề một ô")
	b.debug_place(0, 13, "acolyte")
	t.check(b.can_play_card(c["cid"])["ok"], "ô 17 có ba vật kề")

func test_back_row_protected(t) -> void:
	var b := gb()
	b.debug_place(0, 12, "turtle")      # your front, lane 0
	b.debug_place(0, 16, "acolyte")  # your back, lane 0
	b.debug_place(1, 4, "bone_thrall")    # enemy front, lane 0, 1/2
	b.end_turn()
	t.eq(b.unit_at(0, 16).get("hp", 0), 1, "hậu trận không bị đánh")

func test_only_front_attacks(t) -> void:
	var b := gb()
	b.debug_place(0, 12, "acolyte")   # 0 attack standing in front
	b.debug_place(0, 16, "wolf")     # Wolf behind: does not attack
	b.end_turn()
	t.eq(b.hp[1], 10, "Sói đứng sau không đánh")

func test_fly_attacks_from_back(t) -> void:
	var b := gb()
	b.debug_place(0, 12, "turtle")
	b.debug_place(0, 16, "bat")
	b.end_turn()
	t.eq(b.hp[1], 9, "Dơi (Bay) đánh từ hậu trận")

func test_pierce_hits_second(t) -> void:
	var b := gb()
	b.debug_place(0, 12, "viper")
	b.debug_place(1, 4, "grave_warden")
	b.debug_place(1, 0, "grave_warden")
	b.end_turn()
	t.eq(b.unit_at(1, 4).get("hp", 0) if not b.unit_at(1, 4).is_empty() else b.unit_at(1, 8).get("hp", 0), 3, "mục tiêu đầu: -1 rồi -1 độc")
	var back := b.unit_at(1, 0) if not b.unit_at(1, 0).is_empty() else b.unit_at(1, 4)
	t.check(back.get("hp", 5) < 5, "kẻ phía sau cũng trúng")

func test_summoner_only_from_middle(t) -> void:
	var b := gb()
	b.debug_place(0, 13, "wolf")
	b.end_turn()
	t.eq(b.hp[1], 10, "Sói ở tiền tuyến, làn trống: không với tới")
	var b2 := gb()
	b2.debug_place(0, 9, "wolf")
	b2.end_turn()
	t.eq(b2.hp[1], 7, "Sói ở hàng giữa đánh thẳng")

func test_enemy_hits_player_only_from_middle(t) -> void:
	var b := gb()
	b.debug_place(1, 4, "rot_hound")
	b.end_turn()  # enemy advances 4 -> 8, then attacks
	t.eq(b.hp[0], 10, "Chó Săn Mục vào giữa rồi đánh thẳng 2")

func test_enemy_arrives_back_and_advances(t) -> void:
	var b := gb({"scripted": [[{"lane": 0, "id": "grave_warden"}]]})
	b.end_turn()
	t.eq(b.unit_at(1, 0).get("id", ""), "grave_warden", "vào hậu trận địch")
	b.end_turn()
	t.eq(b.unit_at(1, 4).get("id", ""), "grave_warden", "tiến lên tiền tuyến")
	b.end_turn()
	t.eq(b.unit_at(1, 8).get("id", ""), "grave_warden", "tiến vào hàng giữa")
	b.end_turn()
	t.eq(b.unit_at(1, 8).get("id", ""), "grave_warden", "không vượt quá hàng giữa")

func test_player_in_middle_blocks_advance(t) -> void:
	var b := gb()
	b.debug_place(0, 8, "turtle")
	b.debug_place(1, 4, "grave_warden")
	b.end_turn()
	t.eq(b.unit_at(1, 4).get("id", ""), "grave_warden", "ô giữa bị chiếm: đứng yên")

func test_move_targets(t) -> void:
	var b := gb()
	var u := b.debug_place(0, 12, "wolf")
	var mt := b.move_targets(u["uid"])
	t.check(8 in mt and 13 in mt and 16 in mt, "lên giữa, sang ngang, lùi hậu")
	t.check(not (4 in mt), "không vào vùng địch")
	t.check(b.move_unit(u["uid"], 8)["ok"], "đi được")

func test_fresh_summon_cannot_move(t) -> void:
	var b := gb()
	var c := b.debug_card("turtle")
	b.play_card(c["cid"], 12, [])
	var u := b.unit_at(0, 12)
	t.check(not b.can_move(u["uid"])["ok"], "vừa triệu hồi: chưa đi")
	b.end_turn()
	t.check(b.can_move(u["uid"])["ok"], "lượt sau đi được")

func test_spawn_near_from_cell(t) -> void:
	var b := gb()
	var q := b.debug_place(0, 12, "crow")
	b.debug_place(0, 16, "acolyte")
	var c := b.debug_card("bat")
	var r: Dictionary = b.play_card(c["cid"], 12, [q["uid"]])
	t.check(r["ok"], "hiến Quạ")
	var n := 0
	for u in b.units_on(0):
		if u["id"] == "crow_spirit":
			n += 1
	t.eq(n, 2, "hai Hồn Quạ sinh ra trong vùng của bạn")

func test_preview_keys_by_cell(t) -> void:
	var b := gb()
	b.debug_place(0, 9, "wolf")
	var pv := b.preview()
	t.eq(pv["lanes"].size(), 20, "dự báo theo ô")
	t.eq(pv["lanes"][9]["mine"].get("target", ""), "summoner", "Sói đánh thẳng")
	t.eq(pv["hp_after"][1], 7, "địch còn 7")

func test_blood_mark_feeds_summon(t) -> void:
	var b := gb({"marks": true})
	var a := b.debug_place(0, 16, "acolyte")
	var c := b.debug_card("wolf")
	var r: Dictionary = b.play_card(c["cid"], 16, [a["uid"]])
	t.check(r["ok"], "triệu hồi lên ô vừa hiến tế")
	t.eq(b.unit_at(0, 16)["max_hp"], int(Defs.CREATURES["wolf"]["hp"]) + 1, "hút Vết Máu: +1 máu")
	t.check(not b.marks[16], "Vết Máu đã bị hút")

func test_blood_mark_left_on_adjacent(t) -> void:
	var b := gb({"marks": true})
	var a := b.debug_place(0, 16, "acolyte")
	var c := b.debug_card("wolf")
	b.play_card(c["cid"], 12, [a["uid"]])
	t.check(b.marks[16], "ô 16 còn Vết Máu")
	t.eq(b.unit_at(0, 12)["max_hp"], int(Defs.CREATURES["wolf"]["hp"]), "ô 12 không có Vết Máu")
	b.end_turn()
	var m: Dictionary = b.move_unit(b.unit_at(0, 12)["uid"], 16)
	t.check(m["ok"], "đi vào ô có Vết Máu")
	t.eq(b.unit_at(0, 16)["max_hp"], int(Defs.CREATURES["wolf"]["hp"]) + 1, "đi vào hút Vết Máu")

func test_support_bonus(t) -> void:
	var b := gb({"support": true})
	b.debug_place(0, 9, "wolf")
	b.debug_place(0, 13, "acolyte")
	var base: int = int(Defs.CREATURES["wolf"]["atk"])
	b.end_turn()
	t.eq(b.hp[1], 10 - base - 1, "Sói có Tín Đồ đứng sau đánh +1")

func test_support_enemy(t) -> void:
	var b := gb({"support": true})
	b.debug_place(1, 8, "bone_thrall")
	b.debug_place(1, 4, "bone_thrall")
	var base: int = int(Defs.CREATURES["bone_thrall"]["atk"])
	b.end_turn()
	t.eq(b.hp[0], Defs.PLAYER_HP - base - 1, "địch có quân đứng sau cũng +1")

func skip_full_run_bot_plays(t) -> void:
	const R = preload("res://core/run_state.gd")
	const BG = preload("res://tests/bots_grid.gd")
	var wins := 0
	for sd in [1, 2, 3, 4, 5, 6]:
		var run := R.new()
		run.battle_script = G
		run.start_run(sd, null)
		var res: Dictionary = BG.play_run(run)
		t.check(res["ok"], "bot chơi hết ván seed %d không lỗi: %s" % [sd, res.get("err", "")])
		if res["won"]:
			wins += 1
	print("    [grid] bot thắng %d/6 ván" % wins)
