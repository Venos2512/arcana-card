extends RefCounted
## Simulates many roguelike runs with the bot, for balancing (docs/DESIGN.md).
## Usage: Sim.run(n, seed0) -> stats Dictionary; Sim.report(stats) -> string.
## In Xogot: run tests/sim_rogue_scene.tscn.

const G = preload("res://core/battle_grid.gd")
const R = preload("res://core/run_state.gd")
const Defs = preload("res://core/defs.gd")
const BG = preload("res://tests/bots_grid.gd")

## Estimated value of a card (for the bot's reward / shop picks).
static func card_value(id: String) -> float:
	if Defs.is_spell(id):
		return {"bell_toll": 5.0, "link_roots": 3.0, "minor_curse": 3.5, "light_candle": 3.0}.get(id, 2.5)
	var d: Dictionary = Defs.CREATURES[id]
	var v: float = d["atk"] * 1.4 + d["hp"] * 0.8 + d["innate"].size() * 1.0
	v -= d["cost"] * 1.6 + Defs.hp_cost(id) * 0.5
	if G.STYLE.get(id, "") == "flying":
		v += 1.5
	return v

static func _best(ids: Array) -> int:
	var best := -1
	var bv := -99.0
	for i in ids.size():
		var v := card_value(ids[i])
		if v > bv:
			bv = v
			best = i
	return best

static func _new_stats() -> Dictionary:
	return {"runs": 0, "wins": 0, "died_at": {}, "battles": 0, "by_act": [{}, {}, {}], "picks": {}, "final_cards": {},
		"blood": 0, "player_turns": 0, "mutations": 0, "evolutions": 0, "spells_cast": 0, "errors": [], "ms": 0}

static func _acc(d: Dictionary, k: String, v: float) -> void:
	d[k] = float(d.get(k, 0.0)) + v

## Play one run and add its numbers to st.
static func play_one(sd: int, st: Dictionary) -> void:
	G.ENEMY_HP_BONUS = 4
	G.BLOOD_MARKS = true
	G.SUPPORT = true
	G.DOUBLE_EVERY = 3
	var run = R.new()
	run.battle_script = G
	run.start_rogue(sd, null)
	st["runs"] += 1
	var guard := 0
	while guard < 300:
		guard += 1
		match run.phase:
			"map":
				var ch: Array = run.choices()
				var pick := 0
				var low: bool = run.hp_run * 10 < run.max_hp_run * 6
				for i in ch.size():
					if low and ch[i] == "camp":
						pick = i
						break
					if run.hp_run * 10 > run.max_hp_run * 7 and ch[i] == "elite":
						pick = i
				run.choose_node(pick)
			"battle":
				var b = run.new_battle()
				b.start()
				var hp0: int = b.hp[0]
				var g := 0
				while not b.is_over() and g < 40:
					BG.play_turn(b)
					if b.is_over():
						break
					b.end_turn()
					BG.settle(b)
					g += 1
				if not b.is_over():
					st["errors"].append("seed %d: quá 40 lượt (chặng %d tầng %d)" % [sd, run.act + 1, run.floor_i + 1])
					return
				st["battles"] += 1
				var a: Dictionary = st["by_act"][mini(run.act, 2)]
				var key: String = run.node
				_acc(a, key + "_n", 1)
				_acc(a, key + "_turns", b.turn)
				_acc(a, key + "_hplost", hp0 - b.hp[0])
				if b.winner != 0:
					_acc(a, key + "_lost", 1)
				for e in b.log:
					if e["t"] == "blood":
						st["blood"] += int(e["n"])
					elif e["t"] == "cast":
						st["spells_cast"] += 1
				st["player_turns"] += b.turn
				st["mutations"] += int(b.stats["mutations"])
				st["evolutions"] += int(b.stats["evolutions"])
				run.end_battle(b)
				if run.phase == "lost":
					var where := "chặng %d tầng %d (%s)" % [run.act + 1, run.floor_i + 1, Defs.NODE_NAMES.get(run.node, run.node)]
					st["died_at"][where] = int(st["died_at"].get(where, 0)) + 1
			"reward":
				var i := _best(run.reward_cards)
				if i >= 0:
					st["picks"][run.reward_cards[i]] = int(st["picks"].get(run.reward_cards[i], 0)) + 1
				run.take_reward(i)
			"engrave":
				var best_cid := -1
				var bv := -99.0
				for c in run.deck:
					if Defs.is_spell(c["id"]) or c.get("marked", false):
						continue
					var v := card_value(c["id"])
					if v > bv:
						bv = v
						best_cid = c["cid"]
				run.engrave(best_cid)
			"camp":
				if run.hp_run * 10 < run.max_hp_run * 7:
					run.camp_heal()
				else:
					var up := -1
					var uv := -99.0
					for c in run.deck:
						if Defs.is_spell(c["id"]):
							continue
						var v := card_value(c["id"])
						if v > uv:
							uv = v
							up = c["cid"]
					run.camp_upgrade(up)
			"shop":
				var ids: Array = []
				for s in run.stock:
					ids.append(s["id"])
				var order: Array = range(ids.size())
				order.sort_custom(func(x, y): return card_value(ids[x]) > card_value(ids[y]))
				for i in order:
					if card_value(ids[i]) > 2.0 and run.shop_buy(i):
						st["picks"][ids[i]] = int(st["picks"].get(ids[i], 0)) + 1
				run.shop_leave()
			"event":
				var opt := "leave"
				match run.event_id:
					"blood_well":
						opt = "drink" if run.hp_run > 12 else "leave"
					"mute_statue":
						opt = "pray" if run.hp_run < run.max_hp_run - 4 else "coin"
					"corpse_stitcher":
						opt = "trade"
				run.event_choose(opt)
			"won":
				st["wins"] += 1
				break
			"lost":
				break
	for c in run.deck:
		st["final_cards"][c["id"]] = int(st["final_cards"].get(c["id"], 0)) + 1

## Print the first battle of a run, step by step (to find out why the bot loses).
static func trace_first(sd: int) -> String:
	var L: Array = []
	G.ENEMY_HP_BONUS = 4
	G.BLOOD_MARKS = true
	G.SUPPORT = true
	G.DOUBLE_EVERY = 3
	var r = R.new()
	r.battle_script = G
	r.start_rogue(sd, null)
	r.choose_node(0)
	var b = r.new_battle()
	b.start()
	var tl: Array = []
	for c in b.tiles:
		tl.append("%s@%d" % [b.tiles[c]["id"], c])
	L.append("seed %d · ô: %s" % [sd, ", ".join(tl)])
	var g := 0
	while not b.is_over() and g < 40:
		var hand: Array = []
		for c in b.hand:
			hand.append(c["id"])
		var n0: int = b.log.size()
		BG.play_turn(b)
		var acts: Array = []
		for e in b.log.slice(n0):
			match e["t"]:
				"play":
					acts.append("chơi %s@%d" % [e["id"], e["lane"]])
				"cast":
					acts.append("tung %s" % e["id"])
				"move":
					acts.append("đi %d→%d" % [e["from"], e["to"]])
				"draw":
					acts.append("rút %s" % e["id"])
		var pu: Array = []
		for u in b.units_on(0):
			pu.append("%s@%d(%d/%d)" % [u["id"], u["lane"], u["atk"], u["hp"]])
		var eu: Array = []
		for u in b.units_on(1):
			eu.append("%s@%d(%d/%d)" % [u["id"], u["lane"], u["atk"], u["hp"]])
		L.append("L%d ♥%d:%d tay[%s] | %s | ta: %s | địch: %s" % [b.turn, b.hp[0], b.hp[1], ",".join(hand), ", ".join(acts), " ".join(pu), " ".join(eu)])
		if b.is_over():
			break
		b.end_turn()
		BG.settle(b)
		g += 1
	L.append("Kết quả: %s · ♥%d:%d" % ["thắng" if b.winner == 0 else "thua", b.hp[0], b.hp[1]])
	return "\n".join(L)

static func run(n: int, seed0: int = 1000) -> Dictionary:
	var st := _new_stats()
	var t0 := Time.get_ticks_msec()
	for i in n:
		var t1 := Time.get_ticks_msec()
		var w: int = st["wins"]
		play_one(seed0 + i * 37, st)
		print("  ván %d: %s · %d trận · %dms" % [i + 1, "THẮNG" if st["wins"] > w else "thua", st["battles"], Time.get_ticks_msec() - t1])
	st["ms"] = Time.get_ticks_msec() - t0
	return st

static func _top(d: Dictionary, k: int) -> String:
	var keys: Array = d.keys()
	keys.sort_custom(func(a, b): return d[a] > d[b])
	var out: Array = []
	for i in mini(k, keys.size()):
		out.append("%s %d" % [Defs.cname(keys[i]), d[keys[i]]])
	return ", ".join(out)

static func report(st: Dictionary) -> String:
	var L: Array = []
	var runs: int = maxi(1, st["runs"])
	L.append("MÔ PHỎNG %d ván · %d trận · %.1fs" % [st["runs"], st["battles"], st["ms"] / 1000.0])
	L.append("Thắng cả ván: %d/%d (%.0f%%)" % [st["wins"], st["runs"], 100.0 * st["wins"] / runs])
	var dk: Array = st["died_at"].keys()
	dk.sort()
	for k in dk:
		L.append("  chết ở %s: %d" % [k, st["died_at"][k]])
	for a in 3:
		var d: Dictionary = st["by_act"][a]
		for node in ["battle", "elite", "boss"]:
			var n: float = d.get(node + "_n", 0.0)
			if n <= 0:
				continue
			L.append("Chặng %d %s: %d trận · %.1f lượt · mất %.1f ♥/trận · thua %d" % [a + 1, Defs.NODE_NAMES[node], n,
				d.get(node + "_turns", 0.0) / n, d.get(node + "_hplost", 0.0) / n, int(d.get(node + "_lost", 0.0))])
	L.append("Máu hiến tế/lượt: %.2f · phép tung/trận: %.2f · đột biến/ván: %.2f · tiến hoá/ván: %.2f" % [
		float(st["blood"]) / maxi(1, st["player_turns"]), float(st["spells_cast"]) / maxi(1, st["battles"]),
		float(st["mutations"]) / runs, float(st["evolutions"]) / runs])
	L.append("Thẻ được chọn nhiều: " + _top(st["picks"], 8))
	L.append("Bộ bài cuối hay có: " + _top(st["final_cards"], 8))
	for e in st["errors"]:
		L.append("LỖI: " + e)
	return "\n".join(L)
