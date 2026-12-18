extends RefCounted
## Bot for simulations and the intended-route tests. Only calls the public API of Battle / RunState,
## the same functions the view uses.

const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle.gd")
const RunState = preload("res://core/run_state.gd")

const TURN_CAP := 60

# ------------------------------------------------------------ helpers

static func value_of(id: String) -> float:
	var d: Dictionary = Defs.CREATURES[id]
	return d["atk"] * 1.5 + d["hp"]

static func unit_value(u: Dictionary) -> float:
	var v := value_of(u["id"])
	for s in u["slots"]:
		if s != "":
			v += 1.5
	return v

static func combos(items: Array, k: int) -> Array:
	var out: Array = []
	if k == 0:
		out.append([])
	elif k == 1:
		for a in items:
			out.append([a])
	elif k == 2:
		for i in items.size():
			for j in range(i + 1, items.size()):
				out.append([items[i], items[j]])
	return out

## Threat in a lane (the enemy standing there, or the one about to arrive if the lane is empty).
static func lane_threat(b: Battle, lane: int) -> float:
	var en = b.unit_at(1, lane)
	if not en.is_empty():
		return en["atk"]
	for q in b.queue:
		if q["lane"] == lane:
			return Defs.CREATURES[q["id"]]["atk"]
	return 0.0

static func lane_score(b: Battle, lane: int, id: String) -> float:
	var d: Dictionary = Defs.CREATURES[id]
	var en = b.unit_at(1, lane)
	var threat := lane_threat(b, lane)
	var s := 0.0
	if id == "turtle":
		return threat * 2.0 + (0.5 if not en.is_empty() else 0.0)
	if threat >= d["hp"] and not ("hard_shell" in d["innate"]):
		s -= 6.0
	else:
		s -= threat * 1.0
	if not en.is_empty():
		s += minf(d["atk"], en["hp"]) + (2.0 if d["atk"] >= en["hp"] else 0.0)
	else:
		s += d["atk"] * 0.8
	return s

## List every valid card play (including trait transfer choices).
static func candidates(b: Battle) -> Array:
	var out: Array = []
	var elig = b.eligible_sacrifices()
	for c in b.hand:
		var cost = b.card_cost(c)
		if cost > elig.size():
			continue
		for sacs in combos(elig, cost):
			var opts = b.transfer_options(c, sacs)
			var transfers: Array = [{}]
			for tr in opts:
				var plan = b.transfer_plan(c, tr)
				var t1 := {"trait": tr, "mutate": false, "slot": 0}
				if plan["plain_slot"] >= 0:
					t1["slot"] = plan["plain_slot"]
				transfers.append(t1)
				if plan["mutation"]:
					var t2 := {"trait": tr, "mutate": true, "slot": 0}
					transfers.append(t2)
			for tr in transfers:
				for lane in b.valid_lanes(sacs):
					if b.validate_play(c["cid"], lane, sacs, tr) == "":
						out.append({"card": c, "sacs": sacs, "lane": lane, "transfer": tr})
	return out

static func score_action(b: Battle, a: Dictionary) -> float:
	var c: Dictionary = a["card"]
	var id: String = c["id"]
	var d: Dictionary = Defs.CREATURES[id]
	var s: float = value_of(id)
	for uid in a["sacs"]:
		s -= unit_value(b.unit(uid))
	# Crow / Rat spawn extras
	for uid in a["sacs"]:
		var uu = b.unit(uid)
		if "haunt" in uu["innate"]:
			s += 1.5
		if "breed" in uu["innate"]:
			s += 0.5
	var tr: Dictionary = a["transfer"]
	if not tr.is_empty():
		if tr["mutate"]:
			s += 6.0
		else:
			s += 1.5
	if d["cost"] == 0 and id == "acolyte":
		# a 1-HP shield in front of the strongest enemy, kept as a future sacrifice
		return 1.0 + lane_threat(b, a["lane"]) * 0.9 + (0.4 if not b.unit_at(1, a["lane"]).is_empty() else 0.0)
	s += lane_score(b, a["lane"], id) * 0.6
	# turns 1 and 2 do not waste useful lanes
	return s

static func do_play(b: Battle, a: Dictionary) -> Dictionary:
	return b.play_card(a["card"]["cid"], a["lane"], a["sacs"], a["transfer"])

# ------------------------------------------------------------ policy for one turn

static func greedy_turn(b: Battle, rng: RandomNumberGenerator, noise: float = 0.0) -> void:
	for step in 20:
		var cands := candidates(b)
		var best: Dictionary = {}
		var best_s := 0.5
		for a in cands:
			var s := score_action(b, a) + rng.randf() * noise
			if s > best_s:
				best_s = s
				best = a
		if best.is_empty():
			return
		if not do_play(b, best)["ok"]:
			return

static func random_turn(b: Battle, rng: RandomNumberGenerator) -> void:
	for step in 12:
		if rng.randf() < 0.3:
			return
		var r := rng.randf()
		if r < 0.15:
			var us = b.units_on(0)
			if not us.is_empty():
				var u: Dictionary = us[rng.randi_range(0, us.size() - 1)]
				var tg = b.move_targets(u["uid"])
				if not tg.is_empty():
					b.move_unit(u["uid"], tg[rng.randi_range(0, tg.size() - 1)])
			continue
		if b.hand.is_empty():
			return
		var c: Dictionary = b.hand[rng.randi_range(0, b.hand.size() - 1)]
		var cost = b.card_cost(c)
		var elig = b.eligible_sacrifices()
		if cost > elig.size():
			continue
		var pick := elig.duplicate()
		var sacs: Array = []
		for i in cost:
			var k := rng.randi_range(0, pick.size() - 1)
			sacs.append(pick[k])
			pick.remove_at(k)
		var lanes = b.valid_lanes(sacs)
		if lanes.is_empty():
			continue
		var lane: int = lanes[rng.randi_range(0, lanes.size() - 1)]
		var tr := {}
		var opts = b.transfer_options(c, sacs)
		if not opts.is_empty() and rng.randf() < 0.6:
			var t: String = opts[rng.randi_range(0, opts.size() - 1)]
			var plan = b.transfer_plan(c, t)
			tr = {"trait": t, "mutate": plan["mutation"] and rng.randf() < 0.5, "slot": rng.randi_range(0, 1)}
		if b.validate_play(c["cid"], lane, sacs, tr) != "":
			tr = {}
		b.play_card(c["cid"], lane, sacs, tr)

## Intended route: scripted early turns, greedy afterwards.
static func intended_turn(b: Battle, run: RunState, rng: RandomNumberGenerator) -> void:
	var bi := run.battle_index
	if bi == 0 and b.turn == 1:
		_scripted_play(b, "bat", "acolyte", false, "")
	elif bi == 0 and b.turn == 2:
		_scripted_play(b, "wolf", "bat", false, "lifesteal")
	elif bi == 1 and b.turn == 1:
		_scripted_play(b, "viper", "acolyte", false, "")
	elif bi == 1 and b.turn == 2:
		_scripted_play(b, "wolf", "viper", true, "venom")
	_free_cards_only(b)
	greedy_turn_protect(b, rng)

static func _scripted_play(b: Battle, card_id: String, sac_id: String, mutate: bool, trait_id: String) -> void:
	var card := {}
	for c in b.hand:
		if c["id"] == card_id:
			card = c
			break
	var sac := {}
	for u in b.units_on(0):
		if u["id"] == sac_id and b.is_eligible(u):
			sac = u
			break
	if card.is_empty() or sac.is_empty():
		return
	var best_lane := -1
	var best := -1e9
	for l in b.valid_lanes([sac["uid"]]):
		var s := lane_score(b, l, card_id)
		if s > best:
			best = s
			best_lane = l
	var tr := {}
	if trait_id != "" and trait_id in b.transfer_options(card, [sac["uid"]]):
		var plan = b.transfer_plan(card, trait_id)
		tr = {"trait": trait_id, "mutate": mutate and plan["mutation"], "slot": plan["plain_slot"] if plan["plain_slot"] >= 0 else 0}
	b.play_card(card["cid"], best_lane, [sac["uid"]], tr)

static func _free_cards_only(b: Battle) -> void:
	# Turtle and Rat go free into the best lane
	for id in ["turtle", "rat"]:
		for c in b.hand.duplicate():
			if c["id"] == id:
				var lanes = b.valid_lanes([])
				if lanes.is_empty():
					return
				var best_lane: int = lanes[0]
				var best := -1e9
				for l in lanes:
					var s := lane_score(b, l, id)
					if s > best:
						best = s
						best_lane = l
				b.play_card(c["cid"], best_lane, [], {})

## Greedy, but never sacrifices a creature carrying a valuable inherited trait.
static func greedy_turn_protect(b: Battle, rng: RandomNumberGenerator) -> void:
	for step in 20:
		var cands := candidates(b)
		var best: Dictionary = {}
		var best_s := 0.5
		for a in cands:
			var skip := false
			for uid in a["sacs"]:
				var uu = b.unit(uid)
				if uu["id"] in ["wolf", "plague_wolf"] and ("blood_venom" in uu["slots"] or "lifesteal" in uu["slots"]):
					skip = true
			if skip:
				continue
			# keep the Viper/Bat on turns 1-2 for the route
			var s := score_action(b, a) + rng.randf() * 0.01
			if s > best_s:
				best_s = s
				best = a
		if best.is_empty():
			return
		if not do_play(b, best)["ok"]:
			return

# ------------------------------------------------------------ playing a whole battle / run

## policy: "random" | "greedy" | "intended". Returns a result Dictionary.
static func play_battle(b: Battle, run: RunState, policy: String, rng: RandomNumberGenerator) -> Dictionary:
	b.start()
	var guard := 0
	while not b.is_over() and guard < TURN_CAP * 2:
		guard += 1
		match policy:
			"random":
				random_turn(b, rng)
			"greedy":
				greedy_turn(b, rng, 0.2)
			"intended":
				intended_turn(b, run, rng)
		if b.is_over():
			break
		b.end_turn()
	return {"over": b.is_over(), "winner": b.winner, "turns": b.turn, "evolved": b.stats["evolutions"],
		"mutations": b.stats["mutations"], "hp": b.hp.duplicate()}

static func run_game(seed: int, policy: String, codex) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 31 + 5
	var run := RunState.new()
	run.start_run(seed, codex)
	var res := {"b1_win": false, "b2_win": false, "b1_turns": 0, "b2_turns": 0, "evolved_b2": false,
		"mutated_b2": false, "stuck": false, "kept": "", "lent": false, "evolved_b1": false}
	var b = run.new_battle()
	var r1 := play_battle(b, run, policy, rng)
	res["b1_turns"] = r1["turns"]
	res["evolved_b1"] = r1["evolved"] > 0
	if not r1["over"]:
		res["stuck"] = true
		return res
	var st := run.end_battle(b)
	if st != "keep":
		return res
	res["b1_win"] = true
	# keep a trait
	match policy:
		"intended":
			var done := false
			for s in run.survivors:
				if s["id"] in ["wolf", "plague_wolf"] and "lifesteal" in s["traits"]:
					run.choose_keep(s["cid"], "lifesteal")
					res["kept"] = "lifesteal"
					done = true
					break
			if not done:
				run.skip_keep()
		"greedy":
			if run.survivors.is_empty():
				run.skip_keep()
			else:
				var s: Dictionary = run.survivors[0]
				run.choose_keep(s["cid"], s["traits"][0])
				res["kept"] = s["traits"][0]
		_:
			if run.survivors.is_empty() or rng.randf() < 0.3:
				run.skip_keep()
			else:
				var s2: Dictionary = run.survivors[rng.randi_range(0, run.survivors.size() - 1)]
				run.choose_keep(s2["cid"], s2["traits"][0])
				res["kept"] = s2["traits"][0]
	# reward
	var pick := 0
	match policy:
		"intended":
			for i in run.rewards.size():
				if run.rewards[i]["kind"] == "card" and run.rewards[i]["id"] == "viper":
					pick = i
		"greedy":
			var bestv := -1.0
			for i in run.rewards.size():
				if run.rewards[i]["kind"] == "card":
					var v := value_of(run.rewards[i]["id"])
					if v > bestv:
						bestv = v
						pick = i
		_:
			pick = rng.randi_range(0, run.rewards.size() - 1)
	run.choose_reward(pick)
	var b2 = run.new_battle()
	res["lent"] = run.lent_viper
	var r2 := play_battle(b2, run, policy, rng)
	res["b2_turns"] = r2["turns"]
	res["evolved_b2"] = r2["evolved"] > 0
	res["mutated_b2"] = r2["mutations"] > 0
	if not r2["over"]:
		res["stuck"] = true
		return res
	run.end_battle(b2)
	res["b2_win"] = r2["winner"] == 0
	return res
