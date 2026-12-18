extends RefCounted
## Basic combat rules.
const H = preload("res://tests/helpers.gd")
const Defs = preload("res://core/defs.gd")

func test_start_values(t) -> void:
	var b := H.battle()
	t.eq(b.hp[0], 12, "máu người")
	t.eq(b.hp[1], 10, "máu địch")
	t.eq(b.turn, 1, "lượt 1")
	t.eq(b.phase, "player", "pha")
	t.eq(b.hand.size(), 0, "lượt 1 không rút bài")

func test_turn1_no_draw_turn2_draws_both(t) -> void:
	var deck := [{"cid": 1, "id": "rat", "slots": ["", ""]}, {"cid": 2, "id": "spider", "slots": ["", ""]}]
	var b := H.battle({"deck": deck, "hand": [{"cid": 9, "id": "turtle", "slots": ["", ""]}]})
	t.eq(b.hand.size(), 1, "lượt 1: không rút")
	t.eq(b.deck.size(), 2, "bộ bài nguyên")
	b.end_turn()
	t.eq(b.turn, 2, "sang lượt 2")
	t.eq(b.hand.size(), 3, "rút 1 bài chính + 1 Tín Đồ")
	t.eq(b.hand[1]["id"], "rat", "bài chính theo thứ tự (không xáo trong test)")
	t.eq(b.hand[2]["id"], "acolyte", "Tín Đồ miễn phí")
	t.eq(b.deck.size(), 1, "bộ bài giảm 1")

func test_empty_deck_only_acolyte(t) -> void:
	var b := H.battle({"deck": []})
	b.end_turn()
	t.eq(b.hand.size(), 1, "chỉ Tín Đồ")
	t.eq(b.hand[0]["id"], "acolyte", "là Tín Đồ")
	b.end_turn()
	t.eq(b.hand.size(), 2, "không giới hạn bài trên tay")

func test_attack_empty_lane_hits_summoner(t) -> void:
	var b := H.battle()
	b.debug_place(0, 1, "wolf")
	var evs := b.end_turn()
	t.eq(b.hp[1], 7, "Sói 3 sát thương lên triệu hồi sư")
	t.check(H.count_ev(evs, "damage") >= 1, "có sự kiện damage")

func test_zero_attack_does_not_attack(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "turtle")
	b.debug_place(0, 1, "acolyte")
	var evs := b.end_turn()
	t.eq(b.hp[1], 10, "không đánh")
	t.eq(H.count_ev(evs, "attack"), 0, "không có đòn")

func test_no_retaliation(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "wolf")
	b.debug_place(1, 0, "grave_warden")
	b.end_turn()
	# Wolf hits the Grave Warden for 3, no counter-attack on the Wolf during the player phase
	var gm := b.unit_at(1, 0)
	t.eq(gm["hp"], 2, "địch mất 3")
	# enemy phase: the Grave Warden (atk 1) hits the Wolf, a single hit
	t.eq(b.unit_at(0, 0)["hp"], 2, "Sói chỉ nhận đúng đòn của pha địch")

func test_no_overflow_damage(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "wolf")
	b.debug_place(1, 0, "bone_thrall", {"hp": 1})
	var evs := b.end_turn()
	t.eq(b.hp[1], 10, "sát thương thừa bị mất, không tràn lên triệu hồi sư")
	var d := H.find_ev(evs, "damage")
	t.eq(d["amount"], 1, "chỉ trừ đúng máu còn lại")
	t.eq(H.lane_id(b, 1, 0), "", "Nô Lệ Xương chết")

func test_player_played_this_turn_attacks_at_end(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "acolyte")
	var c2 := H.card(b, "rat")
	var r = b.play_card(c2["cid"], 2, [])
	t.check(r["ok"], "chơi Chuột miễn phí")
	b.end_turn()
	t.eq(b.hp[1], 9, "Chuột vừa chơi vẫn đánh cuối lượt này")

func test_battle_ends_immediately(t) -> void:
	var b := H.battle({"enemy_hp": 3})
	b.debug_place(0, 0, "wolf")
	b.debug_place(0, 1, "wolf")
	var evs := b.end_turn()
	t.eq(b.phase, "over", "hết trận")
	t.eq(b.winner, 0, "người thắng")
	var n := 0
	for e in evs:
		if e["t"] == "attack":
			n += 1
	t.eq(n, 1, "đòn thứ hai không diễn ra: trận kết thúc ngay")
	t.eq(H.count_ev(evs, "battle_end"), 1, "một sự kiện kết thúc")
	t.eq(b.end_turn().size(), 0, "không hành động sau khi hết trận")

func test_enemy_phase_order_arrival_then_attack(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 1, "id": "rot_hound"}]]})
	t.eq(b.queue.size(), 1, "lượt 1: thấy đợt tới trong hàng chờ")
	t.eq(b.queue[0]["lane"], 1, "làn")
	var evs := b.end_turn()
	t.eq(H.lane_id(b, 1, 1), "rot_hound", "đã vào bàn")
	t.eq(b.hp[0], 10, "đến là đánh ngay trong lượt địch (2 sát thương)")
	var order: Array = []
	for e in evs:
		if e["t"] in ["arrive", "attack"]:
			order.append(e["t"])
	t.eq(order, ["arrive", "attack"], "vào bàn rồi mới đánh")

func test_arrival_waits_when_lane_occupied(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 0, "id": "bone_thrall"}], [], [], []]})
	b.debug_place(1, 0, "grave_warden")
	t.eq(b.queue.size(), 1, "có mục trong hàng chờ")
	var evs := b.end_turn()
	t.eq(H.lane_id(b, 1, 0), "grave_warden", "làn còn bị chiếm")
	t.eq(b.queue.size(), 1, "vẫn nằm trong hàng chờ, vẫn hiện báo trước")
	t.eq(H.count_ev(evs, "arrival_wait"), 1, "có sự kiện chờ")
	# lane freed: the Grave Warden died
	b.unit_at(1, 0)["hp"] = 0
	b.board[1][0] = 0
	b.end_turn()
	t.eq(H.lane_id(b, 1, 0), "bone_thrall", "vào bàn khi làn trống")
	t.eq(b.queue.size(), 0, "hàng chờ đã trống")

func test_queue_visible_each_player_turn(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 0, "id": "bone_thrall"}], [{"lane": 2, "id": "mute_nun"}]]})
	t.eq(b.queue.size(), 1, "T1")
	b.end_turn()
	t.eq(b.queue.size(), 1, "T2 có đợt mới")
	t.eq(b.queue[0]["id"], "mute_nun", "đợt 2")

func test_new_wave_same_lane_redirected(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 0, "id": "bone_thrall"}], [{"lane": 0, "id": "bone_thrall"}]]})
	b.debug_place(1, 0, "grave_warden")
	b.end_turn()
	t.eq(b.queue.size(), 2, "một chờ, một mới")
	var lanes := {}
	for q in b.queue:
		lanes[q["lane"]] = true
	t.eq(lanes.size(), 2, "không hai mục cùng làn")

func test_moon_blood(t) -> void:
	var b := H.battle()
	b.turn = 11
	var hp0: int = b.hp[0]
	b.end_turn()   # end of round 11: no damage yet
	t.eq(b.hp[0], hp0, "vòng 11 chưa mất máu")
	t.eq(b.turn, 12, "sang vòng 12")
	var evs := b.end_turn()
	t.eq(b.hp[0], hp0 - 1, "hết vòng 12 mất 1")
	t.eq(H.count_ev(evs, "moon"), 1, "sự kiện Trăng Máu")
	b.end_turn()
	t.eq(b.hp[0], hp0 - 2, "mỗi vòng một máu")

func test_moon_blood_can_kill(t) -> void:
	var b := H.battle({"player_hp": 1})
	b.turn = 11
	b.end_turn()
	b.end_turn()
	t.eq(b.phase, "over", "hết trận")
	t.eq(b.winner, 1, "địch thắng")

func test_movement_once_per_turn_adjacent_empty(t) -> void:
	var b := H.battle()
	var u := b.debug_place(0, 1, "wolf")
	b.debug_place(0, 2, "turtle")
	t.check(not b.move_unit(u["uid"], 2)["ok"], "làn kề đã có người")
	t.check(not b.move_unit(u["uid"], 3)["ok"], "không kề")
	var r := b.move_unit(u["uid"], 0)
	t.check(r["ok"], "sang làn 0")
	t.eq(H.lane_id(b, 0, 0), "wolf", "đã sang")
	t.eq(H.lane_id(b, 0, 1), "", "làn cũ trống")
	var r2 := b.move_unit(u["uid"], 1)
	t.check(not r2["ok"], "chỉ một lần mỗi lượt")
	t.check(r2["reason"] != "", "có lý do tiếng Việt")
	b.end_turn()
	t.check(b.move_unit(u["uid"], 1)["ok"], "lượt mới di chuyển lại được")

func test_moved_creature_is_still_eligible_and_attacks_new_lane(t) -> void:
	var b := H.battle()
	var u := b.debug_place(0, 1, "wolf")
	b.debug_place(1, 0, "grave_warden")
	b.move_unit(u["uid"], 0)
	b.end_turn()
	t.eq(b.unit_at(1, 0)["hp"], 2, "đánh vào làn mới")

func test_combat_death_spawns_after_whole_phase(t) -> void:
	# the player's Crow is killed by an enemy in lane 1; the Crow Spirits appear only after the whole enemy attack phase
	var b := H.battle()
	b.debug_place(0, 1, "crow", {"hp": 1})
	b.debug_place(1, 1, "rot_hound")
	b.debug_place(1, 2, "bone_thrall")
	var evs := b.end_turn()
	var idx_spawn := -1
	var last_attack := -1
	for i in evs.size():
		if evs[i]["t"] == "spawn" and idx_spawn < 0:
			idx_spawn = i
		if evs[i]["t"] == "attack" and evs[i]["side"] == 1:
			last_attack = i
	t.check(idx_spawn > last_attack, "ma xuất hiện sau mọi đòn của pha địch")
	t.eq(H.count_ev(evs, "spawn"), 2, "hai Hồn Quạ")

func test_preview_matches_reality(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for k in 20:
		var b := H.battle({"scripted": [[{"lane": rng.randi_range(0, 3), "id": "rot_hound"}]], "seed": k})
		for l in 4:
			if rng.randf() < 0.6:
				b.debug_place(0, l, ["wolf", "bat", "turtle", "viper"][rng.randi_range(0, 3)])
			if rng.randf() < 0.4:
				b.debug_place(1, l, ["bone_thrall", "grave_warden", "mute_nun"][rng.randi_range(0, 2)])
		var pv := b.preview()
		var hp_before: Array = b.hp.duplicate()
		var stat_before := b.units.size()
		b.end_turn()
		# preview does not change the real state
		t.check(stat_before > 0, "preview chạy")
		if b.phase != "over":
			t.eq(pv["hp_after"][0], b.hp[0], "máu người sau pha địch khớp")
			t.eq(pv["hp_after"][1], b.hp[1], "máu địch khớp")

func test_preview_does_not_mutate(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 1, "id": "rot_hound"}]]})
	b.debug_place(0, 1, "wolf")
	var hp0: Array = b.hp.duplicate()
	var q0 := b.queue.size()
	var pv := b.preview()
	t.eq(b.hp, hp0, "máu không đổi")
	t.eq(b.queue.size(), q0, "hàng chờ không đổi")
	t.eq(b.phase, "player", "pha không đổi")
	t.eq(pv["lanes"][1]["mine"]["target"], "summoner", "Sói đánh triệu hồi sư lượt này")
	t.eq(pv["lanes"][1]["theirs"]["target"], "unit", "Chó Săn tới đánh Sói")
	t.eq(pv["lanes"][1]["arrival"], "rot_hound", "báo trước đợt tới")
