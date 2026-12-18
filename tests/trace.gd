extends SceneTree
## Công cụ gỡ lỗi: in diễn biến một ván theo từng lượt. godot --headless -s tests/trace.gd -- --seed=3 --policy=intended
const Bots = preload("res://tests/bots.gd")
const RunState = preload("res://core/run_state.gd")
const Defs = preload("res://core/defs.gd")

func line(b) -> String:
	var s := "T%d  HP %d-%d | " % [b.turn, b.hp[0], b.hp[1]]
	for side in [1, 0]:
		for l in 4:
			var u = b.unit_at(side, l)
			s += ("%s%d/%d%s" % [u["id"].substr(0, 4), u["atk"], u["hp"], "*" if u["poison"] != null else ""]) if not u.is_empty() else "----"
			s += " "
		s += "|| " if side == 1 else ""
	var q := ""
	for e in b.queue:
		q += "%s@%d " % [e["id"], e["lane"] + 1]
	return s + " Q:" + q

func _init() -> void:
	var seed := 3
	var policy := "intended"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): seed = int(a.substr(7))
		if a.begins_with("--policy="): policy = a.substr(9)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var run := RunState.new()
	run.start_run(seed, null)
	for bi in 2:
		var b = run.new_battle()
		b.start()
		print("== Trận ", bi + 1, " vs ", b.enemy_name)
		var guard := 0
		while not b.is_over() and guard < 40:
			guard += 1
			match policy:
				"intended": Bots.intended_turn(b, run, rng)
				"greedy": Bots.greedy_turn(b, rng, 0.2)
				_: Bots.random_turn(b, rng)
			print("  trước kết thúc: ", line(b), " hand=", b.hand.map(func(c): return c["id"]))
			b.end_turn()
		print("  KẾT: thắng=", b.winner, " ", line(b))
		var st := run.end_battle(b)
		if st != "keep":
			break
		for s in run.survivors:
			if s["id"] in ["wolf", "plague_wolf"] and "lifesteal" in s["traits"]:
				run.choose_keep(s["cid"], "lifesteal")
				break
		if run.phase == "keep":
			run.skip_keep()
		for i in run.rewards.size():
			if run.rewards[i]["kind"] == "card" and run.rewards[i]["id"] == "viper":
				run.choose_reward(i)
				break
	quit()
