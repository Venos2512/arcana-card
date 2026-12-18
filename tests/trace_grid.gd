extends SceneTree
## Prints a grid-board battle played by the bot.
const G = preload("res://core/battle_grid.gd")
const R = preload("res://core/run_state.gd")
const BG = preload("res://tests/bots_grid.gd")

func _board(b) -> String:
	var s := ""
	for r in 5:
		var row := []
		for l in 4:
			var c: int = r * 4 + l
			var u = b.unit_at(0, c)
			if u.is_empty():
				u = b.unit_at(1, c)
			row.append("%-10s" % ("." if u.is_empty() else "%s%d/%d" % [("+" if u["side"] == 0 else "-") + u["id"].substr(0, 4), u["atk"], u["hp"]]))
		s += "   " + " ".join(row) + "\n"
	return s

func _init() -> void:
	var run := R.new()
	run.battle_script = G
	run.start_run(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1, null)
	var b = run.new_battle()
	b.start()
	if OS.get_cmdline_user_args().size() > 1:  # 2nd argument: the bot plays battle 1, then battle 2 is printed
		while not b.is_over() and b.turn < 40:
			BG.play_turn(b)
			if not b.is_over():
				b.end_turn()
		if run.end_battle(b) != "keep":
			print("thua trận 1")
			quit()
			return
		if run.survivors.is_empty():
			run.skip_keep()
		else:
			run.choose_keep(run.survivors[0]["cid"], run.survivors[0]["traits"][0])
		var pick := 0
		for i in run.rewards.size():
			if run.rewards[i].get("id", "") == "viper":
				pick = i
		run.choose_reward(pick)
		b = run.new_battle()
		b.start()
	while not b.is_over() and b.turn < 30:
		var acts := []
		for i in 12:
			var a := BG.best_action(b)
			if a.is_empty():
				break
			acts.append(("move %d->%d" % [b.unit(a["uid"])["lane"], a["to"]]) if a["kind"] == "move" else "play %s @%d sac%s" % [a["card"]["id"], a["lane"], str(a["sacs"].size())])
			BG.apply(b, a)
			if b.is_over():
				break
		print("T%d hp %d/%d  %s" % [b.turn, b.hp[0], b.hp[1], ", ".join(acts)])
		print(_board(b))
		if b.is_over():
			break
		b.end_turn()
	print("winner ", b.winner, " turn ", b.turn, " hp ", b.hp)
	quit()
