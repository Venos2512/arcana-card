extends SceneTree
## godot --headless --path . -s tests/simulate.gd -- --seeds=300
## Simulates many seeds with the random / greedy / intended-route bots; prints win rate, turn count and how often evolution is seen.

const Bots = preload("res://tests/bots.gd")
const Codex = preload("res://core/codex.gd")

func _init() -> void:
	var seeds := 300
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = int(a.substr(8))
	var cdx := Codex.new("user://sim_codex.json")
	cdx.reset_for_tests()
	var failed := false
	var report := {}
	for policy in ["random", "greedy", "intended"]:
		var n := seeds
		var b1 := 0
		var win := 0
		var evo := 0
		var mut := 0
		var stuck := 0
		var t1 := 0
		var t2 := 0
		var t2n := 0
		var max_turn := 0
		var lent := 0
		for s in n:
			var r := Bots.run_game(s + 1, policy, null)
			if r["stuck"]:
				stuck += 1
			if r["b1_win"]:
				b1 += 1
				t1 += r["b1_turns"]
				if r["lent"]:
					lent += 1
			if r["b2_turns"] > 0:
				t2 += r["b2_turns"]
				t2n += 1
			if r["b2_win"]:
				win += 1
			if r["evolved_b2"]:
				evo += 1
			if r["mutated_b2"]:
				mut += 1
			max_turn = maxi(max_turn, maxi(r["b1_turns"], r["b2_turns"]))
		var pct := func(x: int, d: int) -> String: return "%.1f%%" % (100.0 * x / maxi(d, 1))
		print("%-9s seeds=%d  thắng B1=%s  thắng cả ván=%s  đột biến B2=%s  tiến hoá thấy ở B2=%s  lượt TB B1=%.1f B2=%.1f  lượt max=%d  kẹt=%d  Rắn mượn=%s" % [
			policy, n, pct.call(b1, n), pct.call(win, n), pct.call(mut, n), pct.call(evo, n),
			float(t1) / maxi(b1, 1), float(t2) / maxi(t2n, 1), max_turn, stuck, pct.call(lent, maxi(b1, 1))])
		report[policy] = {"win": float(win) / n, "evo": float(evo) / n, "stuck": stuck, "b1": float(b1) / n, "max_turn": max_turn}
	if report["intended"]["win"] < 0.95:
		print("THẤT BẠI: lộ trình dự kiến thắng < 95%")
		failed = true
	if report["intended"]["evo"] < 0.90:
		print("THẤT BẠI: tiến hoá thấy < 90%")
		failed = true
	for p in report:
		if report[p]["stuck"] > 0:
			print("THẤT BẠI: có ván vô hạn ở ", p)
			failed = true
		if report[p]["max_turn"] > 40:
			print("THẤT BẠI: ván quá dài ", p)
			failed = true
	if report["random"]["win"] > 0.7:
		print("THẤT BẠI: random thắng quá nhiều")
		failed = true
	quit(1 if failed else 0)
