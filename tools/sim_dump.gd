extends SceneTree
const Bots = preload("res://tests/bots.gd")
func _init() -> void:
	for policy in ["random", "greedy", "intended"]:
		for s in 300:
			var r := Bots.run_game(s + 1, policy, null)
			print("%s %d %d %d %s %s %s %s %s" % [policy, s + 1, r["b1_turns"], r["b2_turns"], r["b1_win"], r["b2_win"], r["evolved_b2"], r["mutated_b2"], r["lent"]])
	quit(0)
