extends RefCounted
## Two-battle run: keeping traits, rewards, the lent Viper, Codex, replay, intended route.
const H = preload("res://tests/helpers.gd")
const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle.gd")
const RunState = preload("res://core/run_state.gd")
const Codex = preload("res://core/codex.gd")
const Bots = preload("res://tests/bots.gd")

func _hand_ids(b) -> Array:
	var out: Array = []
	for c in b.hand:
		out.append(c["id"])
	return out

func test_battle1_setup(t) -> void:
	var run := RunState.new()
	run.start_run(5, H.codex())
	var b = run.new_battle()
	b.start()
	t.eq(_hand_ids(b), ["bat", "wolf", "turtle"], "tay bài trận 1")
	t.eq(b.deck.size(), 3, "bộ bài 3 lá")
	var ids: Array = []
	for c in b.deck:
		ids.append(c["id"])
	ids.sort()
	t.eq(ids, ["crow", "rat", "spider"], "Chuột, Nhện, Quạ")
	t.eq(H.lane_id(b, 0, 1), "acolyte", "Tín Đồ ở làn 2")
	t.eq(b.enemy_name, "Kẻ Giữ Nến", "tên đối thủ")
	t.eq(b.hp, [12, 10], "máu")

func test_deck_shuffled_by_seed(t) -> void:
	var orders := {}
	for s in 12:
		var run := RunState.new()
		run.start_run(s, H.codex())
		var b = run.new_battle()
		var o := ""
		for c in b.deck:
			o += c["id"] + ","
		orders[o] = true
	t.check(orders.size() > 1, "thứ tự bộ bài thay đổi theo seed")

func test_same_seed_same_battle(t) -> void:
	var a := Bots.run_game(11, "greedy", null)
	var b := Bots.run_game(11, "greedy", null)
	t.eq(a, b, "xác định theo seed")

func _intended_to_keep(t, cdx):
	var run := RunState.new()
	run.start_run(3, cdx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var b = run.new_battle()
	b.start()
	# turn 1: sacrifice the Acolyte -> Bat
	var acolyte: Dictionary = b.unit_at(0, 1)
	var bat := {}
	for c in b.hand:
		if c["id"] == "bat":
			bat = c
	var r = b.play_card(bat["cid"], 1, [acolyte["uid"]])
	t.check(r["ok"], "T1: Dơi")
	t.eq(H.lane_id(b, 0, 1), "bat", "Dơi ở làn 2")
	b.end_turn()
	if b.is_over():
		return [run, b]
	# turn 2: sacrifice the Bat -> Wolf + Lifesteal
	var wolf := {}
	for c in b.hand:
		if c["id"] == "wolf":
			wolf = c
	var dd: Dictionary = b.unit_at(0, 1) if b.unit_at(0, 1).get("id", "") == "bat" else {}
	if dd.is_empty():
		for u in b.units_on(0):
			if u["id"] == "bat":
				dd = u
	if dd.is_empty():
		return [run, b]
	var lane: int = dd["lane"]
	var r2 = b.play_card(wolf["cid"], lane, [dd["uid"]], {"trait": "lifesteal", "mutate": false, "slot": 0})
	t.check(r2["ok"], "T2: Sói + Hút Máu " + r2["reason"])
	t.eq(b.unit_at(0, lane)["slots"][0], "lifesteal", "Sói mang Hút Máu")
	return [run, b]

func test_kept_trait_and_reward_flow(t) -> void:
	var cdx := H.codex()
	var run := RunState.new()
	run.start_run(2, cdx)
	var b = run.new_battle()
	b.start()
	b.debug_place(0, 0, "wolf", {"cid": 2, "slots": ["lifesteal", ""]})
	b.debug_place(0, 1, "bat", {"cid": 1, "slots": ["", ""]})
	b.hp[1] = 0
	b._check_end()
	t.eq(b.winner, 0, "thắng")
	t.eq(run.end_battle(b), "keep", "sang bước giữ đặc tính")
	t.eq(run.survivors.size(), 1, "chỉ một người sống sót có đặc tính thừa hưởng")
	t.check(not run.choose_keep(2, "venom"), "đặc tính không có thì từ chối")
	t.check(run.choose_keep(2, "lifesteal"), "giữ Hút Máu")
	t.eq(run.phase, "reward", "sang phần thưởng")
	t.eq(run.rewards.size(), 4, "3 thẻ + Đồng Cổ")
	var has_viper := false
	for r in run.rewards:
		if r["kind"] == "card" and r["id"] == "viper":
			has_viper = true
	t.check(has_viper, "Rắn luôn có")
	t.check(run.rewards[3]["kind"] == "coins" and run.rewards[3]["amount"] == 5, "5 Đồng Cổ")
	for c in run.deck:
		if c["id"] == "wolf":
			t.eq(c["slots"], ["lifesteal", ""], "thẻ Sói giữ đặc tính")
		else:
			t.eq(c["slots"], ["", ""], "mọi thẻ khác mất đặc tính thừa hưởng")

func test_no_survivor_with_traits_says_so_and_continues(t) -> void:
	var run := RunState.new()
	run.start_run(2, H.codex())
	var b = run.new_battle()
	b.start()
	b.debug_place(0, 0, "wolf", {"cid": 2})
	b.hp[1] = 0
	b._check_end()
	run.end_battle(b)
	t.eq(run.survivors.size(), 0, "không ai có đặc tính")
	run.skip_keep()
	t.eq(run.phase, "reward", "vẫn tiếp tục")

func test_other_traits_lost_after_battle(t) -> void:
	var run := RunState.new()
	run.start_run(2, H.codex())
	var b = run.new_battle()
	b.start()
	b.debug_place(0, 0, "wolf", {"cid": 2, "slots": ["lifesteal", "hard_shell"]})
	b.hp[1] = 0
	b._check_end()
	run.end_battle(b)
	run.choose_keep(2, "hard_shell")
	for c in run.deck:
		if c["id"] == "wolf":
			t.eq(c["slots"], ["hard_shell", ""], "chỉ giữ cái được chọn")

func test_reward_card_added_or_coins(t) -> void:
	var run := RunState.new()
	run.start_run(4, H.codex())
	var b = run.new_battle()
	b.start()
	b.hp[1] = 0
	b._check_end()
	run.end_battle(b)
	run.skip_keep()
	t.check(run.choose_reward(3), "chọn Đồng Cổ")
	t.eq(run.coins, 5, "5 Đồng Cổ")
	t.eq(run.deck.size(), 6, "không thêm thẻ")
	t.eq(run.battle_index, 1, "sang trận 2")

func _to_battle2(run: RunState, take_viper: bool) -> void:
	var b = run.new_battle()
	b.start()
	b.hp[1] = 0
	b._check_end()
	run.end_battle(b)
	run.skip_keep()
	var idx := 3
	for i in run.rewards.size():
		var r: Dictionary = run.rewards[i]
		if r["kind"] == "card" and ((r["id"] == "viper") == take_viper):
			idx = i
			break
	run.choose_reward(idx)

func test_battle2_opening_hand_with_viper_taken(t) -> void:
	var run := RunState.new()
	run.start_run(6, H.codex())
	_to_battle2(run, true)
	var b = run.new_battle()
	b.start()
	t.eq(_hand_ids(b).slice(0, 4), ["wolf", "viper", "bat", "turtle"], "tay bài trận 2")
	t.check(not run.lent_viper, "Rắn thật, không phải mượn")
	t.eq(b.enemy_name, "Giám Mục Dịch", "đối thủ trận 2")
	t.eq(H.lane_id(b, 0, 1), "acolyte", "Tín Đồ trên bàn")
	t.eq(b.hp, [12, 10], "máu đầy")

func test_battle2_lent_viper_when_not_taken(t) -> void:
	var run := RunState.new()
	run.start_run(6, H.codex())
	_to_battle2(run, false)
	var b = run.new_battle()
	b.start()
	t.check(run.lent_viper, "Rắn được mượn")
	t.eq(_hand_ids(b).slice(0, 4), ["wolf", "viper", "bat", "turtle"], "tay bài vẫn có Rắn")
	t.check(b.hand[1]["lent"], "đánh dấu mượn")
	var has := false
	for c in run.deck:
		if c["id"] == "viper":
			has = true
	t.check(not has, "Rắn mượn không vào bộ bài của ván")

func test_battle2_kept_trait_copy_in_hand(t) -> void:
	var run := RunState.new()
	run.start_run(6, H.codex())
	var b = run.new_battle()
	b.start()
	b.debug_place(0, 0, "wolf", {"cid": run.deck[1]["cid"], "slots": ["lifesteal", ""]})
	b.hp[1] = 0
	b._check_end()
	run.end_battle(b)
	run.choose_keep(run.deck[1]["cid"], "lifesteal")
	run.choose_reward(0)
	var b2 = run.new_battle()
	b2.start()
	t.eq(b2.hand[0]["id"], "wolf", "Sói đầu tiên")
	t.eq(b2.hand[0]["slots"], ["lifesteal", ""], "bản có đặc tính giữ lại")

func test_battle2_first_wave_leaves_safe_lane_for_viper(t) -> void:
	var w: Array = Defs.WAVES[1]["scripted"][0]
	var lanes := {}
	for a in w:
		lanes[a["lane"]] = true
	t.check(lanes.size() <= 2 and not lanes.has(1), "đợt 1 của trận 2 chừa làn 2 an toàn")
	t.check(Defs.WAVES[1]["scripted"][0].size() <= 2, "1-2 kẻ mỗi đợt")
	for k in [0, 1]:
		for wave in Defs.WAVES[k]["scripted"]:
			t.check(wave.size() >= 1 and wave.size() <= 2, "mỗi lượt 1 đến 2 kẻ")

func test_codex_persistence_and_restart(t) -> void:
	var path := "user://test_codex_persist.json"
	var c1 := Codex.new(path)
	c1.reset_for_tests()
	t.check(not c1.has("mutations", "blood_venom"), "ban đầu trống")
	c1.record("mutations", "blood_venom")
	c1.record("evolutions", "plague_wolf")
	var c2 := Codex.new(path)    # "restart the app"
	t.check(c2.has("mutations", "blood_venom"), "đột biến được nhớ")
	t.check(c2.has("evolutions", "plague_wolf"), "tiến hoá được nhớ")
	var run := RunState.new()
	run.start_run(1, c2)
	run.coins = 9
	run.battle_index = 1
	run.start_run(2, c2)              # replay
	t.eq(run.coins, 0, "chơi lại: đặt lại ván")
	t.eq(run.battle_index, 0, "về trận 1")
	t.eq(run.deck.size(), 6, "bộ bài gốc")
	t.check(c2.has("mutations", "blood_venom"), "Cổ thư không bị đặt lại")
	c2.reset_for_tests()

func test_codex_records_on_accept_only(t) -> void:
	var cdx := H.codex()
	var b := H.battle({"codex": cdx})
	var viper = b.debug_place(0, 0, "viper")
	var wolf := H.card(b, "wolf", ["lifesteal", ""])
	b.play_card(wolf["cid"], 0, [viper["uid"]], {"trait": "venom", "mutate": true, "slot": -1})
	t.check(cdx.has("mutations", "blood_venom"), "ghi khi chấp nhận")
	var cdx2 := Codex.new(H.TMP)
	t.check(cdx2.has("mutations", "blood_venom"), "bền vững qua lần nạp mới")
	cdx.reset_for_tests()

func test_codex_path_injection_does_not_touch_real_save(t) -> void:
	var real := Codex.DEFAULT_PATH
	var existed := FileAccess.file_exists(real)
	var before := ""
	if existed:
		before = FileAccess.get_file_as_string(real)
	var cdx := H.codex()
	cdx.record("mutations", "x")
	t.eq(FileAccess.file_exists(real), existed, "save thật không bị tạo")
	if existed:
		t.eq(FileAccess.get_file_as_string(real), before, "save thật không đổi")
	cdx.reset_for_tests()

func test_intended_path_two_battles(t) -> void:
	var wins := 0
	var evolved := 0
	var total := 20
	for s in total:
		var cdx := H.codex()
		var r := Bots.run_game(s + 1, "intended", cdx)
		if r["b2_win"]:
			wins += 1
		if r["evolved_b2"]:
			evolved += 1
		t.check(not r["stuck"], "không vô hạn")
	t.check(wins >= 19, "lộ trình dự kiến thắng ≥ 95%% (được %d/%d)" % [wins, total])
	t.check(evolved >= 18, "thấy tiến hoá ≥ 90%% (được %d/%d)" % [evolved, total])

func test_intended_path_events_in_detail(t) -> void:
	var cdx := H.codex()
	var run := RunState.new()
	run.start_run(1, cdx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var b = run.new_battle()
	Bots.play_battle(b, run, "intended", rng)
	t.eq(b.winner, 0, "thắng trận 1")
	t.eq(run.end_battle(b), "keep", "keep")
	var found := false
	for s in run.survivors:
		if s["id"] == "wolf" and "lifesteal" in s["traits"]:
			found = true
			run.choose_keep(s["cid"], "lifesteal")
	t.check(found, "Sói sống sót mang Hút Máu")
	for i in run.rewards.size():
		if run.rewards[i]["id"] == "viper" if run.rewards[i]["kind"] == "card" else false:
			run.choose_reward(i)
	var b2 = run.new_battle()
	b2.start()
	# T1: sacrifice the Acolyte -> Viper, T2: sacrifice the Viper -> Wolf -> mutation
	var acolyte = b2.unit_at(0, 1)
	var viper := {}
	for c in b2.hand:
		if c["id"] == "viper":
			viper = c
	var lane := 0
	var wave0: Array = Defs.WAVES[1]["scripted"][0]
	var taken := {}
	for a in wave0:
		taken[a["lane"]] = true
	for l in [1, 2, 0, 3]:
		if not taken.has(l):
			lane = l
			break
	t.check(b2.play_card(viper["cid"], 1 if lane == 1 else 1, [acolyte["uid"]])["ok"], "B2 T1: Rắn")
	b2.end_turn()
	var rn := {}
	for u in b2.units_on(0):
		if u["id"] == "viper":
			rn = u
	t.check(not rn.is_empty(), "Rắn sống sót qua đợt đầu (làn an toàn)")
	if rn.is_empty():
		return
	var wolf := {}
	for c in b2.hand:
		if c["id"] == "wolf":
			wolf = c
	t.check("venom" in b2.transfer_options(wolf, [rn["uid"]]), "Rắn đề nghị Nọc Độc")
	t.check(b2.transfer_plan(wolf, "venom")["mutation"], "đề nghị đột biến Huyết Độc")
	var r = b2.play_card(wolf["cid"], rn["lane"], [rn["uid"]], {"trait": "venom", "mutate": true, "slot": -1})
	t.check(r["ok"], "T2: Sói đột biến")
	t.eq(H.find_ev(r["events"], "mutation")["id"], "blood_venom", "sự kiện đột biến")
	t.check(cdx.has("mutations", "blood_venom"), "ghi vào Cổ thư")
