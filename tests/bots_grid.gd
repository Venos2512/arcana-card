extends RefCounted
## Bot tham lam cho sân 3x5: thử từng hành động trên bản sao, chấm bằng dự báo cuối lượt.
## Hành động: {"kind": "play", card, sacs, lane (ô), transfer} | {"kind": "move", uid, to}.

static func _combos(arr: Array, k: int) -> Array:
	if k == 0:
		return [[]]
	var out: Array = []
	for i in arr.size():
		for rest in _combos(arr.slice(i + 1), k - 1):
			out.append([arr[i]] + rest)
	return out

static func _transfer_for(b, card: Dictionary, sacs: Array) -> Dictionary:
	var opts: Array = b.transfer_options(card, sacs)
	if opts.is_empty():
		return {}
	var t: String = opts[0]
	var plan: Dictionary = b.transfer_plan(card, t)
	var tr := {"trait": t, "mutate": plan["mutation"], "slot": -1}
	if plan["mutation"] and plan["mut_slot"] < 0:
		tr["slot"] = 0
	elif not plan["mutation"] and plan["plain_slot"] < 0:
		tr["slot"] = 0
	return tr

static func candidates(b) -> Array:
	var out: Array = []
	for c in b.hand:
		if not b.can_play_card(c["cid"])["ok"]:
			continue
		var cost: int = b.card_cost(c)
		for sacs in _combos(b.eligible_sacrifices(), cost):
			for cell in b.valid_lanes(sacs):
				var tr := _transfer_for(b, c, sacs)
				if b.validate_play(c["cid"], cell, sacs, tr) == "":
					out.append({"kind": "play", "card": c, "sacs": sacs, "lane": cell, "transfer": tr})
	if not b.moved:
		for u in b.units_on(0):
			for to in b.move_targets(u["uid"]):
				out.append({"kind": "move", "uid": u["uid"], "to": to})
	return out

static func apply(b, a: Dictionary) -> Dictionary:
	if a["kind"] == "move":
		return b.move_unit(a["uid"], a["to"])
	return b.play_card(a["card"]["cid"], a["lane"], a["sacs"], a["transfer"])

static func evaluate(b) -> float:
	var pv: Dictionary = b.preview()
	if pv["win"]:
		return 1000.0
	if pv["lose"]:
		return -1000.0
	var s := 0.0
	s += (b.max_hp[1] - pv["hp_after"][1]) * 1.0
	s -= (b.max_hp[0] - pv["hp_after"][0]) * 1.3
	for u in b.units_on(0):
		s += 0.15 * (u["atk"] + u["hp"]) + (0.3 if (u["slots"][0] != "" or u["slots"][1] != "") else 0.0)
	for u in b.units_on(1):
		s -= 0.12 * (u["atk"] + u["hp"])
	s -= 0.05 * b.hand.size()  # khuyến khích dùng bài
	return s

static func best_action(b) -> Dictionary:
	var base := evaluate(b) + 0.05
	var best: Dictionary = {}
	for a in candidates(b):
		var c = b.clone()
		var r := apply(c, a)
		if not r["ok"]:
			continue
		var s := evaluate(c)
		if s > base:
			base = s
			best = a
	return best

static func play_turn(b) -> void:
	for i in 12:
		if b.is_over() or b.phase != "player":
			return
		var a := best_action(b)
		if a.is_empty():
			return
		apply(b, a)

static func play_run(run) -> Dictionary:
	for battle_i in 2:
		var b = run.new_battle()
		b.start()
		var guard := 0
		while not b.is_over() and guard < 40:
			play_turn(b)
			if b.is_over():
				break
			b.end_turn()
			guard += 1
		if not b.is_over():
			return {"ok": false, "won": false, "err": "quá 40 lượt"}
		var r: String = run.end_battle(b)
		if r == "lost":
			return {"ok": true, "won": false}
		if r == "won":
			return {"ok": true, "won": true}
		if run.survivors.is_empty():
			run.skip_keep()
		else:
			run.choose_keep(run.survivors[0]["cid"], run.survivors[0]["traits"][0])
		var pick := 0
		for i in run.rewards.size():
			if run.rewards[i].get("id", "") == "ran":
				pick = i
		run.choose_reward(pick)
	return {"ok": true, "won": run.phase == "won"}
