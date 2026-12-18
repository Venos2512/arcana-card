extends SceneTree
## godot --headless --path . -s tests/sim_grid.gd -- --runs=N : the bot plays the grid board and prints the win rate.
const G = preload("res://core/battle_grid.gd")
const R = preload("res://core/run_state.gd")
const BG = preload("res://tests/bots_grid.gd")

func _init() -> void:
	var runs := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
		elif a.begins_with("--hp="):
			G.ENEMY_HP_BONUS = int(a.substr(5))
		elif a.begins_with("--mark="):
			G.MARK_GIVES = a.substr(7)
		elif a.begins_with("--double="):
			G.DOUBLE_EVERY = int(a.substr(9))
		elif a == "--no-marks":
			G.BLOOD_MARKS = false
		elif a == "--no-support":
			G.SUPPORT = false
	var wins := 0
	var t0 := Time.get_ticks_msec()
	for sd in range(1, runs + 1):
		var run := R.new()
		run.battle_script = G
		run.start_run(sd, null)
		var t1 := Time.get_ticks_msec()
		var res: Dictionary = BG.play_run(run)
		print("seed %d: %s b%d %s" % [sd, "THẮNG" if res["won"] else "thua", run.battle_index + 1, res.get("err", "")])
		if res["won"]:
			wins += 1
	print("thắng %d/%d, %d ms" % [wins, runs, Time.get_ticks_msec() - t0])
	quit()
