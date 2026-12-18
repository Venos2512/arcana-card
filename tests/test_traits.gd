extends RefCounted
## Đặc tính, truyền đặc tính, đột biến, độc, tiến hoá.
const H = preload("res://tests/helpers.gd")
const Defs = preload("res://core/defs.gd")

# ---------------------------------------------------------------- truyền đặc tính

func test_only_marked_donors_innate_transfer(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var ran := b.debug_place(0, 1, "ran")
	var rua := b.debug_place(0, 2, "rua")
	var soi_d := b.debug_place(0, 3, "soi")
	var nhen := H.card(b, "nhen")
	t.eq(b.transfer_options(nhen, [doi["uid"]]), ["hut_mau"], "Dơi -> Hút Máu")
	t.eq(b.transfer_options(nhen, [ran["uid"]]), ["noc_doc"], "Rắn -> Nọc Độc")
	t.eq(b.transfer_options(nhen, [rua["uid"], soi_d["uid"]]), [], "Rùa/Sói không có dấu: không truyền")
	var both := b.transfer_options(nhen, [doi["uid"], ran["uid"]])
	t.eq(both.size(), 2, "hai người hiến tế: hai lựa chọn, nhưng chỉ chọn một")

func test_inherited_traits_never_transfer(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi", {"slots": ["noc_doc", ""]})   # Dơi có Nọc Độc thừa hưởng
	var ran := b.debug_place(0, 1, "ran", {"slots": ["hut_mau", "san_moi"]})
	var soi_c := H.card(b, "soi")
	t.eq(b.transfer_options(soi_c, [doi["uid"]]), ["hut_mau"], "chỉ Hút Máu bẩm sinh, không có Nọc Độc thừa hưởng")
	t.eq(b.transfer_options(soi_c, [ran["uid"]]), ["noc_doc"], "chỉ Nọc Độc bẩm sinh")
	var huy := b.debug_place(0, 2, "doi", {"slots": ["huyet_doc", ""]})
	t.eq(b.transfer_options(soi_c, [huy["uid"]]), ["hut_mau"], "đột biến không bao giờ truyền")

func test_no_duplicates_offered(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var inherited := H.card(b, "soi", ["hut_mau", ""])
	t.eq(b.transfer_options(inherited, [doi["uid"]]), [], "đã có Hút Máu thừa hưởng")
	var doi_card := H.card(b, "doi")
	t.eq(b.transfer_options(doi_card, [doi["uid"]]), [], "đã có Hút Máu bẩm sinh")

func test_one_trait_per_ritual(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var ran := b.debug_place(0, 1, "ran")
	var nhen := H.card(b, "nhen")
	var r := b.play_card(nhen["cid"], 2, [doi["uid"], ran["uid"]], {"trait": "hut_mau", "mutate": false, "slot": -1})
	t.check(r["ok"], "ok")
	var n := 0
	for s in b.unit_at(0, 2)["slots"]:
		if s != "":
			n += 1
	t.eq(n, 1, "chỉ một đặc tính được truyền")
	t.eq(H.count_ev(r["events"], "transfer"), 1, "một sự kiện truyền")

func test_transfer_optional_decline_none(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var soi := H.card(b, "soi")
	var r := b.play_card(soi["cid"], 0, [doi["uid"]], {})
	t.check(r["ok"], "ok")
	t.eq(b.unit_at(0, 0)["slots"], ["", ""], "không truyền")
	t.eq(H.count_ev(r["events"], "transfer"), 0, "không có sự kiện")

func test_transfer_goes_to_first_empty_slot(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var soi := H.card(b, "soi", ["", "mai_cung"])
	b.play_card(soi["cid"], 0, [doi["uid"]], {"trait": "hut_mau", "mutate": false, "slot": -1})
	t.eq(b.unit_at(0, 0)["slots"], ["hut_mau", "mai_cung"], "vào ô trống")

func test_slot_replacement_when_full(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var soi := H.card(b, "soi", ["mai_cung", "sinh_soi"])
	var tr := {"trait": "hut_mau", "mutate": false, "slot": -1}
	t.check(not b.play_card(soi["cid"], 0, [doi["uid"]], tr)["ok"], "đầy ô: phải chọn ô thay")
	t.check(b.validate_play(soi["cid"], 0, [doi["uid"]], {"trait": "hut_mau", "mutate": false, "slot": 2}) != "", "ô 2 không tồn tại")
	var r := b.play_card(soi["cid"], 0, [doi["uid"]], {"trait": "hut_mau", "mutate": false, "slot": 1})
	t.check(r["ok"], "thay ô 1")
	t.eq(b.unit_at(0, 0)["slots"], ["mai_cung", "hut_mau"], "ô 1 bị thay")
	var ev := H.find_ev(r["events"], "transfer")
	t.eq(ev["replaced"], "sinh_soi", "ghi nhận đặc tính bị thay")

func test_slot_full_cancel_transfer(t) -> void:
	var b := H.battle()
	var doi := b.debug_place(0, 0, "doi")
	var soi := H.card(b, "soi", ["mai_cung", "sinh_soi"])
	var r := b.play_card(soi["cid"], 0, [doi["uid"]], {})
	t.check(r["ok"], "huỷ truyền: vẫn triệu hồi")
	t.eq(b.unit_at(0, 0)["slots"], ["mai_cung", "sinh_soi"], "giữ nguyên")

# ---------------------------------------------------------------- đột biến

func test_mutation_offered_for_pair(t) -> void:
	var b := H.battle()
	var soi := H.card(b, "soi", ["hut_mau", ""])
	var p := b.transfer_plan(soi, "noc_doc")
	t.check(p["mutation"], "Hút Máu + Nọc Độc")
	var p2 := b.transfer_plan(H.card(b, "soi"), "noc_doc")
	t.check(not p2["mutation"], "không có cặp")
	var p3 := b.transfer_plan(H.card(b, "doi"), "noc_doc")
	t.check(p3["mutation"], "Dơi bẩm sinh Hút Máu + Nọc Độc đến")
	var p4 := b.transfer_plan(H.card(b, "ran"), "hut_mau")
	t.check(p4["mutation"], "Rắn bẩm sinh Nọc Độc + Hút Máu đến")

func test_mutation_accept(t) -> void:
	var cdx := H.codex()
	var b := H.battle({"codex": cdx})
	var ran := b.debug_place(0, 0, "ran")
	var soi := H.card(b, "soi", ["hut_mau", ""])
	var r := b.play_card(soi["cid"], 0, [ran["uid"]], {"trait": "noc_doc", "mutate": true, "slot": -1})
	t.check(r["ok"], "ok")
	var u := b.unit_at(0, 0)
	t.eq(u["slots"], ["huyet_doc", ""], "thành viên thừa hưởng bị tiêu thụ; Huyết Độc chiếm MỘT ô")
	var m := H.find_ev(r["events"], "mutation")
	t.check(m["first"], "lần đầu")
	t.check(cdx.has("mutations", "huyet_doc"), "ghi vào Cổ thư")
	t.eq(b.stats["mutations"], 1, "thống kê")

func test_mutation_decline_keeps_plain_transfer(t) -> void:
	var cdx := H.codex()
	var b := H.battle({"codex": cdx})
	var ran := b.debug_place(0, 0, "ran")
	var soi := H.card(b, "soi", ["hut_mau", ""])
	var r := b.play_card(soi["cid"], 0, [ran["uid"]], {"trait": "noc_doc", "mutate": false, "slot": -1})
	t.check(r["ok"], "ok")
	t.eq(b.unit_at(0, 0)["slots"], ["hut_mau", "noc_doc"], "từ chối: truyền như thường")
	t.eq(H.count_ev(r["events"], "mutation"), 0, "không đột biến")
	t.check(not cdx.has("mutations", "huyet_doc"), "Cổ thư không ghi")

func test_mutation_full_slots_partner_inside_no_forced_replacement(t) -> void:
	var b := H.battle()
	var ran := b.debug_place(0, 0, "ran")
	var soi := H.card(b, "soi", ["mai_cung", "hut_mau"])   # đầy, cặp nằm ở ô 1; "ô thứ ba" là Mai Cứng
	var plan := b.transfer_plan(soi, "noc_doc")
	t.check(plan["mutation"], "có đột biến")
	t.eq(plan["mut_slot"], 1, "chiếm ô của thành viên cặp, không ép thay ô khác")
	var r := b.play_card(soi["cid"], 0, [ran["uid"]], {"trait": "noc_doc", "mutate": true, "slot": -1})
	t.check(r["ok"], "không cần chọn ô")
	t.eq(b.unit_at(0, 0)["slots"], ["mai_cung", "huyet_doc"], "đặc tính thứ ba được giữ")

func test_mutation_full_slots_innate_partner_needs_slot_choice(t) -> void:
	var b := H.battle()
	var ran := b.debug_place(0, 0, "ran")
	var doi := H.card(b, "doi", ["mai_cung", "sinh_soi"])   # Dơi bẩm sinh Hút Máu, đầy ô, nhận Nọc Độc
	var plan := b.transfer_plan(doi, "noc_doc")
	t.check(plan["mutation"], "có đột biến")
	t.eq(plan["mut_slot"], -1, "không còn ô trống: phải chọn ô")
	t.check(not b.play_card(doi["cid"], 0, [ran["uid"]], {"trait": "noc_doc", "mutate": true, "slot": -1})["ok"], "thiếu ô")
	var r := b.play_card(doi["cid"], 0, [ran["uid"]], {"trait": "noc_doc", "mutate": true, "slot": 0})
	t.check(r["ok"], "chọn ô 0")
	t.eq(b.unit_at(0, 0)["slots"], ["huyet_doc", "sinh_soi"], "chỉ ô đã chọn bị thay")

func test_mutation_no_chaining_and_never_transfers(t) -> void:
	var b := H.battle()
	var soi := H.card(b, "soi", ["huyet_doc", ""])
	t.check(not b.transfer_plan(soi, "hut_mau")["mutation"], "đã có Huyết Độc: không đột biến nữa")
	t.check(not b.transfer_plan(soi, "noc_doc")["mutation"], "không chuỗi")
	t.check(not (Defs.MUTATION_ID in b.transfer_options(soi, [])), "không bao giờ truyền")

func test_mutation_undiscovered_vs_discovered_data(t) -> void:
	var cdx := H.codex()
	t.check(not cdx.has("mutations", "huyet_doc"), "chưa khám phá")
	cdx.record("mutations", "huyet_doc")
	t.check(cdx.has("mutations", "huyet_doc"), "đã khám phá")
	t.check(Defs.MUTATION_HINT != "", "có câu đố")
	t.check(Defs.CREATURES["soi"]["part"] != "", "có bộ phận cơ thể")

# ---------------------------------------------------------------- độc

func test_poison_two_ticks_then_ends(t) -> void:
	var b := H.battle()
	var e := b.debug_place(1, 0, "gac_mo")
	e["poison"] = {"turns": 2, "huyet": false, "src": 0, "src_side": 0}
	b.end_turn()
	t.eq(b.unit(e["uid"])["hp"], 4, "tick 1 (đầu lượt địch)")
	b.end_turn()
	t.eq(b.unit(e["uid"])["hp"], 3, "tick 2")
	t.check(b.unit(e["uid"])["poison"] == null, "hết độc")
	b.end_turn()
	t.eq(b.unit(e["uid"])["hp"], 3, "không tick nữa")

func test_poison_refresh_not_stack(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "ran")
	var e := b.debug_place(1, 0, "gac_mo")
	b.end_turn()   # Rắn đánh: -1, độc; tick đầu lượt địch -1; Gác Mộ đánh lại
	var u := b.unit(e["uid"])
	t.eq(u["hp"], 3, "5 -1 đòn -1 độc")
	t.eq(u["poison"]["turns"], 1, "còn 1")
	b.end_turn()   # Rắn đánh tiếp: làm mới về 2, rồi tick -> 1
	u = b.unit(e["uid"])
	t.eq(u["hp"], 1, "mỗi lượt đúng 1 độc, không cộng dồn")
	t.eq(u["poison"]["turns"], 1, "làm mới về 2 rồi tick còn 1")

func test_poison_ignores_mai_cung(t) -> void:
	var b := H.battle()
	var e := b.debug_place(1, 0, "rua")
	e["poison"] = {"turns": 2, "huyet": false, "src": 0, "src_side": 0}
	b.end_turn()
	t.eq(b.unit(e["uid"])["hp"], 2, "độc vẫn trừ máu")
	t.check(b.unit(e["uid"])["shield"], "Mai Cứng chưa bị tiêu")

func test_rua_first_hit_blocked_so_no_poison(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "ran")
	var rua := b.debug_place(1, 0, "rua")
	var evs := b.end_turn()
	var u := b.unit(rua["uid"])
	t.eq(u["hp"], 3, "đòn đầu bị chặn")
	t.check(not u["shield"], "Mai Cứng đã dùng")
	t.check(u["poison"] == null, "không sát thương thì không nhiễm độc")
	t.eq(H.count_ev(evs, "blocked"), 1, "sự kiện chặn")
	b.end_turn()
	u = b.unit(rua["uid"])
	t.check(u["hp"] < 3, "đòn sau trúng")
	t.check(u["poison"] != null, "đòn sau gây độc")

func test_rua_blocks_enemy_first_hit_only(t) -> void:
	var b := H.battle()
	var rua := b.debug_place(0, 0, "rua")
	b.debug_place(1, 0, "cho_muc")
	b.end_turn()
	t.eq(b.unit(rua["uid"])["hp"], 3, "chặn đòn đầu")
	b.end_turn()
	t.eq(b.unit(rua["uid"])["hp"], 1, "đòn sau 2 sát thương")

func test_noc_doc_on_summoner(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "ran")
	b.end_turn()
	t.eq(b.hp[1], 10 - 1 - 1, "đòn 1 + tick đầu lượt địch 1")
	t.check(b.summoner_poison[1] != null, "triệu hồi sư nhiễm độc")
	b.end_turn()   # đánh lại: làm mới, tick
	t.eq(b.hp[1], 10 - 1 - 1 - 1 - 1, "đòn + tick mỗi lượt")

func test_hut_mau_heals_on_strike_damage_not_blocked(t) -> void:
	var b := H.battle({"player_hp": 12})
	b.hp[0] = 8
	b.debug_place(0, 0, "doi")
	b.debug_place(0, 1, "doi")
	b.debug_place(1, 1, "rua")      # đòn đầu bị chặn: không hồi
	b.end_turn()
	t.eq(b.hp[0], 9, "chỉ Dơi lane 0 (đánh triệu hồi sư) hồi 1; Dơi lane 1 bị chặn")

func test_hut_mau_caps_at_max(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "doi")
	var evs := b.end_turn()
	t.eq(b.hp[0], 12, "không quá 12")
	t.eq(H.count_ev(evs, "heal"), 0, "đầy máu: không có hồi")

func test_san_moi(t) -> void:
	var b := H.battle()
	b.debug_place(0, 0, "soi")
	b.debug_place(0, 1, "soi")
	var healthy := b.debug_place(1, 0, "gac_mo")
	var hurt := b.debug_place(1, 1, "gac_mo", {"hp": 4})
	b.end_turn()
	t.eq(b.unit(healthy["uid"])["hp"], 2, "không bị thương: 3 sát thương")
	t.check(not b.unit(hurt["uid"])["alive"], "bị thương 4 máu: +1 công = 4, hạ gục")

func test_sinh_soi_only_on_sacrifice(t) -> void:
	pass   # đã kiểm ở test_ritual.test_chuot_child_only_when_sacrificed

func test_vong_hon_on_combat_death(t) -> void:
	var b := H.battle()
	b.debug_place(0, 1, "qua", {"hp": 1})
	b.debug_place(1, 1, "xuong")
	b.end_turn()
	var ghosts := 0
	for u in b.units_on(0):
		if u["id"] == "hon_qua":
			ghosts += 1
	t.eq(ghosts, 2, "hai Hồn Quạ sau khi Quạ chết")

# ---------------------------------------------------------------- Tơ Choáng

func test_stun_timing_opposite_on_entry(t) -> void:
	var b := H.battle()
	var a := b.debug_place(0, 0, "tin_do")
	var c := b.debug_place(0, 1, "tin_do")
	var gm := b.debug_place(1, 2, "gac_mo")
	var nhen := H.card(b, "nhen")
	var r := b.play_card(nhen["cid"], 2, [a["uid"], c["uid"]])
	t.check(r["ok"], "ok")
	t.check(b.unit(gm["uid"])["stun"], "kẻ đối diện bị choáng")
	var evs := b.end_turn()
	t.eq(b.unit_at(0, 2)["hp"], 4, "Nhện không bị đánh: đòn của kẻ choáng bị mất")
	t.eq(H.count_ev(evs, "attack_skipped"), 1, "sự kiện bỏ đòn")
	t.check(not b.unit(gm["uid"])["stun"], "hết choáng")
	b.end_turn()
	t.eq(b.unit_at(0, 2)["hp"], 3, "lượt sau đánh lại bình thường")

func test_stun_timing_first_arrival_later(t) -> void:
	var b := H.battle({"scripted": [[{"lane": 2, "id": "gac_mo"}], [], []]})
	var a := b.debug_place(0, 0, "tin_do")
	var c := b.debug_place(0, 1, "tin_do")
	var nhen := H.card(b, "nhen")
	b.play_card(nhen["cid"], 2, [a["uid"], c["uid"]])
	var n := b.unit_at(0, 2)
	t.check(n["web"], "chưa có ai đối diện: tơ chờ")
	var evs := b.end_turn()
	var gm := b.unit_at(1, 2)
	t.eq(gm["id"], "gac_mo", "đã tới")
	t.eq(n["hp"], 4, "kẻ đến đầu tiên bị choáng nên không đánh trong lượt tới")
	t.check(not n["web"], "tơ đã dùng (một lần)")
	t.eq(H.count_ev(evs, "attack_skipped"), 1, "bỏ đòn")
	# kẻ thứ hai tới đối diện không bị choáng nữa
	b.unit_at(1, 2)["hp"] = 0
	b.board[1][2] = 0
	b.queue.append({"qid": 99, "id": "gac_mo", "lane": 2})
	b.end_turn()
	t.eq(b.unit_at(0, 2)["hp"], 3, "Nhện bị đánh: kẻ thứ hai không bị choáng")

# ---------------------------------------------------------------- Huyết Độc & tiến hoá

func test_huyet_doc_heal_only_from_poison_not_strike(t) -> void:
	var b := H.battle()
	b.hp[0] = 8
	b.debug_place(0, 0, "soi", {"slots": ["huyet_doc", ""]})
	b.debug_place(1, 0, "gac_mo")
	var evs := b.end_turn()
	var heals := 0
	for e in evs:
		if e["t"] == "heal":
			heals += 1
			t.eq(e["kind"], "huyet_doc", "hồi do Độc")
	t.eq(heals, 1, "đúng 1 lần (tick), không hồi từ đòn đánh")
	t.eq(b.hp[0], 9, "8 + 1")

func test_huyet_doc_dead_source_still_heals(t) -> void:
	var b := H.battle()
	b.hp[0] = 6
	var s := b.debug_place(0, 0, "soi", {"slots": ["huyet_doc", ""]})
	var e := b.debug_place(1, 0, "gac_mo")
	e["poison"] = {"turns": 2, "huyet": true, "src": s["uid"], "src_side": 0}
	s["alive"] = false
	b.board[0][0] = 0
	var evs := b.end_turn()
	var heals := 0
	for ev in evs:
		if ev["t"] == "heal" and ev["kind"] == "huyet_doc":
			heals += 1
	t.eq(heals, 1, "nguồn đã chết vẫn hồi 1")

func test_hut_mau_plus_huyet_doc_both_work(t) -> void:
	var b := H.battle()
	b.hp[0] = 6
	b.debug_place(0, 0, "doi", {"slots": ["huyet_doc", ""]})
	b.debug_place(1, 0, "gac_mo")
	b.end_turn()
	t.eq(b.hp[0], 8, "Hút Máu (đòn) +1 và Huyết Độc (tick) +1")

func test_huyet_poison_replaces_plain_source(t) -> void:
	var b := H.battle()
	var plain := b.debug_place(0, 0, "ran")
	var s := b.debug_place(0, 1, "soi", {"slots": ["huyet_doc", ""]})
	var e := b.debug_place(1, 0, "gac_mo")
	b._poison_unit(e, plain, false)
	t.check(not e["poison"]["huyet"], "độc thường từ Rắn")
	b._poison_unit(e, s, true)
	t.check(e["poison"]["huyet"], "nguồn trở thành Huyết Độc")
	t.eq(e["poison"]["src"], s["uid"], "nguồn là Sói")
	b._poison_unit(e, plain, false)
	t.check(e["poison"]["huyet"], "độc thường không hạ cấp Huyết Độc")
	t.eq(e["poison"]["src"], s["uid"], "nguồn vẫn là Sói")
	t.eq(e["poison"]["turns"], 2, "làm mới về 2")

func test_evolution_after_first_poison_damage_next_player_turn(t) -> void:
	var cdx := H.codex()
	var b := H.battle({"codex": cdx})
	var s := b.debug_place(0, 0, "soi", {"slots": ["huyet_doc", "mai_cung"]})
	b.debug_place(1, 0, "gac_mo")
	var evs := b.end_turn()
	var u := b.unit(s["uid"])
	t.eq(u["id"], "soi_dich", "đã tiến hoá")
	t.eq(u["atk"], 4, "công 4")
	t.eq(u["hp"], 5, "máu đầy 5")
	t.eq(u["max_hp"], 5, "tối đa 5")
	t.eq(u["innate"], ["lay_dich"], "Lây Dịch thay Săn Mồi")
	t.eq(u["slots"], ["huyet_doc", "mai_cung"], "đột biến và ô khác được giữ")
	t.check(not ("san_moi" in u["innate"]), "không còn Săn Mồi")
	t.check(cdx.has("evolutions", "soi_dich"), "ghi Cổ thư")
	# thứ tự: tick độc trước, rồi bắt đầu lượt người, rồi tiến hoá
	var i_tick := -1
	var i_turn := -1
	var i_evo := -1
	for i in evs.size():
		var e: Dictionary = evs[i]
		if e["t"] == "damage" and e["kind"] == "poison" and i_tick < 0:
			i_tick = i
		if e["t"] == "turn_start" and e["side"] == 0 and i_turn < 0 and i > 0:
			i_turn = i
		if e["t"] == "evolve":
			i_evo = i
	t.check(i_tick >= 0 and i_turn > i_tick and i_evo > i_turn, "tiến hoá ở đầu lượt người kế tiếp, sau khi độc gây sát thương")

func test_no_evolution_without_poison_damage(t) -> void:
	var b := H.battle()
	var s := b.debug_place(0, 0, "soi", {"slots": ["huyet_doc", ""]})
	b.debug_place(1, 0, "xuong", {"hp": 3})   # chết ngay vì đòn 3: không có độc nào
	b.end_turn()
	t.eq(b.unit(s["uid"])["id"], "soi", "chưa tiến hoá")
	t.check(not b.unit(s["uid"])["evolve_ready"], "chưa sẵn sàng")
	t.check(b.evolution_progress(b.unit(s["uid"])).find("chưa") >= 0, "tooltip hiện tiến độ")

func test_sói_without_mutation_never_evolves(t) -> void:
	var b := H.battle()
	var s := b.debug_place(0, 0, "soi", {"slots": ["noc_doc", "hut_mau"]})
	b.debug_place(1, 0, "gac_mo")
	for i in 3:
		b.end_turn()
	t.eq(b.unit(s["uid"])["id"], "soi", "chỉ Huyết Độc mới tiến hoá")

func test_lay_dich_poisons_adjacent(t) -> void:
	var b := H.battle()
	b.debug_place(0, 1, "soi_dich", {"slots": ["huyet_doc", ""]})
	var e0 := b.debug_place(1, 0, "gac_mo")
	var e1 := b.debug_place(1, 1, "gac_mo")
	var e2 := b.debug_place(1, 2, "gac_mo")
	var e3 := b.debug_place(1, 3, "gac_mo")
	b.end_turn()
	t.check(b.unit(e0["uid"])["poison"] != null or b.unit(e0["uid"])["hp"] < 5, "làn kề trái bị độc")
	t.check(b.unit(e2["uid"])["poison"] != null or b.unit(e2["uid"])["hp"] < 5, "làn kề phải bị độc")
	t.check(b.unit(e3["uid"])["hp"] == 5 and b.unit(e3["uid"])["poison"] == null, "làn xa không bị")
	t.check(b.unit(e1["uid"])["hp"] < 5, "mục tiêu bị đánh")

func test_lay_dich_does_not_hit_summoner_or_own(t) -> void:
	var b := H.battle()
	b.debug_place(0, 1, "soi_dich", {"slots": ["huyet_doc", ""]})
	b.debug_place(0, 0, "rua")
	b.debug_place(1, 1, "gac_mo")
	b.end_turn()
	t.check(b.unit_at(0, 0)["poison"] == null, "không lây cho phe mình")
	t.check(b.summoner_poison[1] == null, "không lây cho triệu hồi sư")
