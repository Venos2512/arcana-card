extends RefCounted
## Summoning ritual: sacrifices, lane reservation, spawns, full board.
const H = preload("res://tests/helpers.gd")
const Defs = preload("res://core/defs.gd")

func test_free_card_any_empty_lane(t) -> void:
	var b := H.battle()
	var c := H.card(b, "turtle")
	b.debug_place(0, 0, "acolyte")
	t.check(not b.play_card(c["cid"], 0, [])["ok"], "làn có người")
	var r := b.play_card(c["cid"], 3, [])
	t.check(r["ok"], "làn trống")
	t.eq(H.lane_id(b, 0, 3), "turtle", "Rùa vào làn 4")
	t.eq(b.hand.size(), 0, "thẻ rời tay")

func test_cost_needs_exact_sacrifices(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "acolyte")
	var c := b.debug_place(0, 1, "acolyte")
	var spider := H.card(b, "spider")
	t.check(not b.play_card(spider["cid"], 2, [a["uid"]])["ok"], "Nhện cần 2")
	t.check(not b.play_card(spider["cid"], 2, [a["uid"], a["uid"]])["ok"], "trùng")
	t.check(not b.play_card(spider["cid"], 2, [a["uid"], c["uid"], 99])["ok"], "thừa")
	t.check(b.play_card(spider["cid"], 2, [a["uid"], c["uid"]])["ok"], "đúng 2")
	t.eq(H.units_alive(b, 0), 1, "hai vật hiến tế đã rời, còn Nhện")
	var wolf := H.card(b, "wolf")
	t.check(not b.play_card(wolf["cid"], 0, [])["ok"], "Sói cần 1 hiến tế")

func test_no_state_change_on_failed_play(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "acolyte")
	var wolf := H.card(b, "wolf")
	var before := b.units.duplicate(true)
	var hand_before := b.hand.duplicate(true)
	var r := b.play_card(wolf["cid"], 0, [a["uid"], 77])
	t.check(not r["ok"], "thất bại")
	t.eq(r["events"].size(), 0, "không có sự kiện")
	t.eq(b.units, before, "không đổi trạng thái")
	t.eq(b.hand, hand_before, "tay bài giữ nguyên")
	t.check(r["reason"] != "", "có lý do")

func test_eligibility_at_start_of_turn(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "acolyte")           # present since the start of turn 1
	var turtle := H.card(b, "turtle")
	b.play_card(turtle["cid"], 2, [])           # just played this turn
	var elig := b.eligible_sacrifices()
	t.eq(elig.size(), 2, "cả sinh vật vừa chơi cũng hiến tế được")
	var wolf := H.card(b, "wolf")
	var new_uid: int = b.unit_at(0, 2)["uid"]
	var r := b.play_card(wolf["cid"], 1, [new_uid])
	t.check(r["ok"], "hiến tế vật vừa chơi trong cùng lượt")
	b.end_turn()
	t.eq(b.eligible_sacrifices().size(), 2, "còn Tín Đồ và Sói (Rùa đã hiến tế)")

func test_spawned_this_turn_not_eligible_next_turn_yes(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	var c := H.card(b, "acolyte")
	b.debug_place(0, 0, "acolyte")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 1, [q["uid"]])
	t.check(r["ok"], "hiến tế Quạ")
	var ghosts := 0
	for u in b.units_on(0):
		if u["id"] == "crow_spirit":
			ghosts += 1
			t.check(b.is_eligible(u), "ma sinh ra lượt này cũng hiến tế được")
	t.eq(ghosts, 2, "hai Hồn Quạ")
	b.end_turn()
	for u in b.units_on(0):
		if u["id"] == "crow_spirit":
			t.check(b.is_eligible(u), "lượt sau đủ điều kiện")
	t.check(c["cid"] > 0, "dummy")

func test_reserved_lane_before_spawns(t) -> void:
	# the Crow in lane 1 is sacrificed to put the Wolf into lane 1 ITSELF: the ghosts must not take that lane
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 1, [q["uid"]])
	t.check(r["ok"], "ok")
	t.eq(H.lane_id(b, 0, 1), "wolf", "Sói chiếm làn đã đặt chỗ")
	t.eq(H.lane_id(b, 0, 0), "crow_spirit", "ma trái (gần nhất, trái trước)")
	t.eq(H.lane_id(b, 0, 2), "crow_spirit", "ma phải")
	# event order: sacrifice -> spawn -> summon
	var order: Array = []
	for e in r["events"]:
		if e["t"] in ["sacrifice", "spawn", "summon"]:
			order.append(e["t"])
	t.eq(order, ["sacrifice", "spawn", "spawn", "summon"], "thứ tự sự kiện")

func test_spawn_placement_nearest_left_first(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	b.debug_place(0, 0, "turtle")             # left lane taken
	var wolf := H.card(b, "wolf")
	b.play_card(wolf["cid"], 1, [q["uid"]])
	# free cells left: 2, 3. ghost 1 -> lane 2 (nearest), ghost 2 -> lane 3
	t.eq(H.lane_id(b, 0, 2), "crow_spirit", "gần nhất")
	t.eq(H.lane_id(b, 0, 3), "crow_spirit", "kế tiếp")

func test_own_former_lane_first_when_target_elsewhere(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	var other := b.debug_place(0, 3, "acolyte")
	var wolf := H.card(b, "wolf")
	# sacrifice the Crow in lane 1, put the Wolf in lane 0
	b.play_card(wolf["cid"], 0, [q["uid"]])
	t.eq(H.lane_id(b, 0, 0), "wolf", "Sói ở làn 0")
	t.eq(H.lane_id(b, 0, 1), "crow_spirit", "ma đầu về làn cũ")
	t.eq(H.lane_id(b, 0, 2), "crow_spirit", "ma sau ở gần nhất")
	t.check(other["uid"] > 0, "dummy")

func test_excess_spawns_vanish(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	b.debug_place(0, 0, "turtle")
	b.debug_place(0, 2, "turtle")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 1, [q["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 1, "chỉ còn một làn trống (làn 3)")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 1, "ma thừa tan biến")
	t.eq(H.units_alive(b, 0), 4, "bàn đầy, không tràn")

func test_crow_on_full_board_no_ghosts(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 0, "crow")
	for l in [1, 2, 3]:
		b.debug_place(0, l, "turtle")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 0, [q["uid"]])
	t.check(r["ok"], "vẫn hiến tế được")
	t.eq(H.count_ev(r["events"], "spawn"), 0, "không có chỗ")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 2, "cả hai ma tan biến")
	t.eq(H.units_alive(b, 0), 4, "đúng 4")

func test_rat_on_full_board_no_child(t) -> void:
	var b := H.battle()
	var c := b.debug_place(0, 2, "rat")
	for l in [0, 1, 3]:
		b.debug_place(0, l, "turtle")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 2, [c["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 0, "bàn đầy: không Chuột Con")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 1, "tan biến")

func test_rat_child_only_when_sacrificed(t) -> void:
	var b := H.battle()
	var c := b.debug_place(0, 2, "rat")
	var wolf := H.card(b, "wolf")
	b.play_card(wolf["cid"], 2, [c["uid"]])
	var kids := 0
	for u in b.units_on(0):
		if u["id"] == "rat_pup":
			kids += 1
	t.eq(kids, 1, "hiến tế Chuột sinh Chuột Con")
	# died in combat: no spawn
	var b2 := H.battle()
	b2.debug_place(0, 0, "rat")
	b2.debug_place(1, 0, "rot_hound")
	var evs := b2.end_turn()
	t.eq(H.count_ev(evs, "spawn"), 0, "chết khi chiến đấu không sinh Chuột Con")

func test_sacrifice_two_frees_lanes_for_spawns(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 0, "crow")
	var c := b.debug_place(0, 1, "rat")
	b.debug_place(0, 2, "turtle")
	b.debug_place(0, 3, "turtle")
	var spider := H.card(b, "spider")
	var r := b.play_card(spider["cid"], 0, [q["uid"], c["uid"]])
	t.check(r["ok"], "hiến tế hai")
	# only lane 1 is free besides the reserved lane 0: 3 spawn effects (2 ghosts + 1 rat pup), 1 slot
	t.eq(H.count_ev(r["events"], "spawn"), 1, "một chỗ")
	t.eq(H.count_ev(r["events"], "spawn_vanish"), 2, "hai tan biến")
	t.eq(H.lane_id(b, 0, 0), "spider", "Nhện ở làn đặt chỗ")
	t.eq(H.units_alive(b, 0), 4, "không tràn")

func test_sacrifice_counts_as_death_for_crow(t) -> void:
	var b := H.battle()
	var q := b.debug_place(0, 1, "crow")
	var wolf := H.card(b, "wolf")
	var r := b.play_card(wolf["cid"], 1, [q["uid"]])
	t.eq(H.count_ev(r["events"], "spawn"), 2, "Quạ bị hiến tế vẫn sinh ma")

func test_target_lane_must_be_empty_or_vacated(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "acolyte")
	b.debug_place(0, 1, "acolyte")
	var wolf := H.card(b, "wolf")
	t.check(not b.play_card(wolf["cid"], 1, [a["uid"]])["ok"], "làn 1 có người không bị hiến tế")
	t.check(b.play_card(wolf["cid"], 0, [a["uid"]])["ok"], "làn vừa giải phóng")

func test_sacrificed_do_not_return_this_battle(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "acolyte")
	var bat := H.card(b, "bat")
	b.play_card(bat["cid"], 0, [a["uid"]])
	t.check(not b.units[a["uid"]]["alive"], "đã rời")
	for c in b.hand:
		t.check(c["id"] != "acolyte" or c["cid"] != -1, "không quay lại tay")
	t.eq(b.deck.size(), 0, "không quay lại bộ bài trong trận")

func test_cancellable_no_state_change_until_confirm(t) -> void:
	# validate_play / transfer_plan / preview do not change state; only play_card does
	var b := H.battle()
	var a := b.debug_place(0, 1, "bat")
	var wolf := H.card(b, "wolf")
	var snap := b.units.duplicate(true)
	b.validate_play(wolf["cid"], 1, [a["uid"]], {"trait": "lifesteal", "mutate": false, "slot": -1})
	b.transfer_options(wolf, [a["uid"]])
	b.transfer_plan(wolf, "lifesteal")
	b.valid_lanes([a["uid"]])
	b.eligible_sacrifices()
	t.eq(b.units, snap, "không đổi")
	t.eq(b.hand.size(), 1, "tay bài giữ")

func test_hand_card_play_free_rat_hits(t) -> void:
	var b := H.battle()
	var c := H.card(b, "rat")
	var r := b.play_card(c["cid"], 0, [])
	t.check(r["ok"], "ok")
	t.eq(b.unit_at(0, 0)["atk"], 1, "Chuột 1/1")
