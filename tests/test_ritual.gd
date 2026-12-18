extends RefCounted
## Nghi lễ triệu hồi: hiến tế, làn đặt chỗ, sinh ra, tràn bàn.
const H = preload("res://tests/helpers.gd")
const Defs = preload("res://core/defs.gd")

func test_free_card_any_empty_lane(t) -> void:
	var b := H.battle()
	var c := H.card(b, "rua")
	b.debug_place(0, 0, "tin_do")
	t.check(not b.play_card(c["cid"], 0, [])["ok"], "làn có người")
	var r := b.play_card(c["cid"], 3, [])
	t.check(r["ok"], "làn trống")
	t.eq(H.lane_id(b, 0, 3), "rua", "Rùa vào làn 4")
	t.eq(b.hand.size(), 0, "thẻ rời tay")

func test_cost_needs_exact_sacrifices(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "tin_do")
	var c := b.debug_place(0, 1, "tin_do")
	var nhen := H.card(b, "nhen")
	t.check(not b.play_card(nhen["cid"], 2, [a["uid"]])["ok"], "Nhện cần 2")
	t.check(not b.play_card(nhen["cid"], 2, [a["uid"], a["uid"]])["ok"], "trùng")
	t.check(not b.play_card(nhen["cid"], 2, [a["uid"], c["uid"], 99])["ok"], "thừa")
	t.check(b.play_card(nhen["cid"], 2, [a["uid"], c["uid"]])["ok"], "đúng 2")
	t.eq(H.units_alive(b, 0), 1, "hai vật hiến tế đã rời, còn Nhện")
	var soi := H.card(b, "soi")
	t.check(not b.play_card(soi["cid"], 0, [])["ok"], "Sói cần 1 hiến tế")

func test_no_state_change_on_failed_play(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "tin_do")
	var soi := H.card(b, "soi")
	var before := b.units.duplicate(true)
	var hand_before := b.hand.duplicate(true)
	var r := b.play_card(soi["cid"], 0, [a["uid"], 77])
	t.check(not r["ok"], "thất bại")
	t.eq(r["events"].size(), 0, "không có sự kiện")
	t.eq(b.units, before, "không đổi trạng thái")
	t.eq(b.hand, hand_before, "tay bài giữ nguyên")
	t.check(r["reason"] != "", "có lý do")

func test_eligibility_at_start_of_turn(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "tin_do")           # có từ đầu lượt 1
	var rua := H.card(b, "rua")
	b.play_card(rua["cid"], 2, [])           # vừa chơi lượt này
	var elig := b.eligible_sacrifices()
	t.eq(elig.size(), 2, "cả sinh vật vừa chơi cũng hiến tế được")
	var soi := H.card(b, "soi")
	var new_uid: int = b.unit_at(0, 2)["uid"]
	var r := b.play_card(soi["cid"], 1, [new_uid])
	t.check(r["ok"], "hiến tế vật vừa chơi trong cùng lượt")
	b.end_turn()
	t.eq(b.eligible_sacrifices().size(), 2, "còn Tín Đồ và Sói (Rùa đã hiến tế)")

func test_spawned_this_turn_not_eligible_next_turn_yes(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	var c := H.card(b, "tin_do")
	b.debug_place(0, 0, "tin_do")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 1, [q["uid"]])
	t.check(r["ok"], "hiến tế Quạ")
	var ghosts := 0
	for u in b.units_on(0):
		if u["id"] == "hon_qua":
			ghosts += 1
			t.check(b.is_eligible(u), "ma sinh ra lượt này cũng hiến tế được")
	t.eq(ghosts, 2, "hai Hồn Quạ")
	b.end_turn()
	for u in b.units_on(0):
		if u["id"] == "hon_qua":
			t.check(b.is_eligible(u), "lượt sau đủ điều kiện")
	t.check(c["cid"] > 0, "dummy")

func test_reserved_lane_before_spawns(t) -> void:
	# Quạ ở làn 1 bị hiến tế để đặt Sói vào CHÍNH làn 1: ma không được chiếm làn đó
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 1, [q["uid"]])
	t.check(r["ok"], "ok")
	t.eq(H.lane_id(b, 0, 1), "soi", "Sói chiếm làn đã đặt chỗ")
	t.eq(H.lane_id(b, 0, 0), "hon_qua", "ma trái (gần nhất, trái trước)")
	t.eq(H.lane_id(b, 0, 2), "hon_qua", "ma phải")
	# thứ tự sự kiện: hiến tế -> sinh -> triệu hồi
	var order: Array = []
	for e in r["events"]:
		if e["t"] in ["sacrifice", "spawn", "summon"]:
			order.append(e["t"])
	t.eq(order, ["sacrifice", "spawn", "spawn", "summon"], "thứ tự sự kiện")

func test_spawn_placement_nearest_left_first(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	b.debug_place(0, 0, "rua")             # làn trái bị chiếm
	var soi := H.card(b, "soi")
	b.play_card(soi["cid"], 1, [q["uid"]])
	# chỗ trống còn lại: 2, 3. ma 1 -> làn 2 (gần nhất), ma 2 -> làn 3
	t.eq(H.lane_id(b, 0, 2), "hon_qua", "gần nhất")
	t.eq(H.lane_id(b, 0, 3), "hon_qua", "kế tiếp")

func test_own_former_lane_first_when_target_elsewhere(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	var other := b.debug_place(0, 3, "tin_do")
	var soi := H.card(b, "soi")
	# hiến tế Quạ ở làn 1, đặt Sói vào làn 0
	b.play_card(soi["cid"], 0, [q["uid"]])
	t.eq(H.lane_id(b, 0, 0), "soi", "Sói ở làn 0")
	t.eq(H.lane_id(b, 0, 1), "hon_qua", "ma đầu về làn cũ")
	t.eq(H.lane_id(b, 0, 2), "hon_qua", "ma sau ở gần nhất")
	t.check(other["uid"] > 0, "dummy")

func test_excess_spawns_vanish(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	b.debug_place(0, 0, "rua")
	b.debug_place(0, 2, "rua")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 1, [q["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 1, "chỉ còn một làn trống (làn 3)")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 1, "ma thừa tan biến")
	t.eq(H.units_alive(b, 0), 4, "bàn đầy, không tràn")

func test_qua_on_full_board_no_ghosts(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 0, "qua")
	for l in [1, 2, 3]:
		b.debug_place(0, l, "rua")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 0, [q["uid"]])
	t.check(r["ok"], "vẫn hiến tế được")
	t.eq(H.count_ev(r["events"], "spawn"), 0, "không có chỗ")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 2, "cả hai ma tan biến")
	t.eq(H.units_alive(b, 0), 4, "đúng 4")

func test_chuot_on_full_board_no_child(t) -> void:
	var b := H.battle()
	var c := b.debug_place(0, 2, "chuot")
	for l in [0, 1, 3]:
		b.debug_place(0, l, "rua")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 2, [c["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 0, "bàn đầy: không Chuột Con")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 1, "tan biến")

func test_chuot_child_only_when_sacrificed(t) -> void:
	var b := H.battle()
	var c := b.debug_place(0, 2, "chuot")
	var soi := H.card(b, "soi")
	b.play_card(soi["cid"], 2, [c["uid"]])
	var kids := 0
	for u in b.units_on(0):
		if u["id"] == "chuot_con":
			kids += 1
	t.eq(kids, 1, "hiến tế Chuột sinh Chuột Con")
	# chết trong chiến đấu: không sinh
	var b2 := H.battle()
	b2.debug_place(0, 0, "chuot")
	b2.debug_place(1, 0, "cho_muc")
	var evs := b2.end_turn()
	t.eq(H.count_ev(evs, "spawn"), 0, "chết khi chiến đấu không sinh Chuột Con")

func test_sacrifice_two_frees_lanes_for_spawns(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 0, "qua")
	var c := b.debug_place(0, 1, "chuot")
	b.debug_place(0, 2, "rua")
	b.debug_place(0, 3, "rua")
	var nhen := H.card(b, "nhen")
	var r := b.play_card(nhen["cid"], 0, [q["uid"], c["uid"]])
	t.check(r["ok"], "hiến tế hai")
	# chỉ có làn 1 trống ngoài làn 0 đã đặt chỗ: 3 hiệu ứng sinh (2 ma + 1 chuột con), 1 chỗ
	t.eq(H.count_ev(r["events"], "spawn"), 1, "một chỗ")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 2, "hai tan biến")
	t.eq(H.lane_id(b, 0, 0), "nhen", "Nhện ở làn đặt chỗ")
	t.eq(H.units_alive(b, 0), 4, "không tràn")

func test_sacrifice_counts_as_death_for_qua(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "qua")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 1, [q["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 2, "Quạ bị hiến tế vẫn sinh ma")

func test_target_lane_must_be_empty_or_vacated(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "tin_do")
	b.debug_place(0, 1, "tin_do")
	var soi := H.card(b, "soi")
	t.check(not b.play_card(soi["cid"], 1, [a["uid"]])["ok"], "làn 1 có người không bị hiến tế")
	t.check(b.play_card(soi["cid"], 0, [a["uid"]])["ok"], "làn vừa giải phóng")

func test_sacrificed_do_not_return_this_battle(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "tin_do")
	var doi := H.card(b, "doi")
	b.play_card(doi["cid"], 0, [a["uid"]])
	t.check(not b.units[a["uid"]]["alive"], "đã rời")
	for c in b.hand:
		t.check(c["id"] != "tin_do" or c["cid"] != -1, "không quay lại tay")
	t.eq(b.deck.size(), 0, "không quay lại bộ bài trong trận")

func test_cancellable_no_state_change_until_confirm(t) -> void:
	# validate_play / transfer_plan / preview không đổi trạng thái; chỉ play_card mới đổi
	var b := H.battle()
	var a := b.debug_place(0, 1, "doi")
	var soi := H.card(b, "soi")
	var snap := b.units.duplicate(true)
	b.validate_play(soi["cid"], 1, [a["uid"]], {"trait": "hut_mau", "mutate": false, "slot": -1})
	b.transfer_options(soi, [a["uid"]])
	b.transfer_plan(soi, "hut_mau")
	b.valid_lanes([a["uid"]])
	b.eligible_sacrifices()
	t.eq(b.units, snap, "không đổi")
	t.eq(b.hand.size(), 1, "tay bài giữ")

func test_hand_card_play_free_chuot_hits(t) -> void:
	var b := H.battle()
	var c := H.card(b, "chuot")
	var r := b.play_card(c["cid"], 0, [])
	t.check(r["ok"], "ok")
	t.eq(b.unit_at(0, 0)["atk"], 1, "Chuột 1/1")
