extends RefCounted
## Greedy bot for the grid board: tries each action on a copy and scores it with the end-of-turn forecast.
## Actions: {"kind": "play", card, sacs, lane (cell), transfer} | {"kind": "move", uid, to}.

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
	var tr := {"trait": t, "mutate": plan["mutation"], "slot": -1, "mut": plan.get("mut_id", ""), "pact": "flesh" if plan["mutation"] else ""}
	if plan["mutation"] and plan["mut_slot"] < 0:
		tr["slot"] = 0
	elif not plan["mutation"] and plan["plain_slot"] < 0:
		tr["slot"] = 0
	return tr

## Limits that keep the bot fast enough for simulations (every candidate costs one preview).
const MAX_SAC_POOL := 5
const MAX_PER_CARD := 10

## Candidate sacrifices: cheap units first (Acolytes, tokens, weak ones), at most MAX_SAC_POOL.
static func _sac_pool(b) -> Array:
	var el: Array = b.eligible_sacrifices()
	el.sort_custom(func(x, y):
		var ux: Dictionary = b.unit(x)
		var uy: Dictionary = b.unit(y)
		return (ux["atk"] * 2 + ux["hp"] - b.sac_value(x) * 2) < (uy["atk"] * 2 + uy["hp"] - b.sac_value(y) * 2))
	return el.slice(0, MAX_SAC_POOL)

static func candidates(b) -> Array:
	var out: Array = []
	var pool := _sac_pool(b)
	for c in b.hand:
		if not b.can_play_card(c["cid"])["ok"]:
			continue
		var cost: int = b.card_cost(c)
		if b.is_spell_card(c):
			out.append_array(_spell_candidates(b, c))
			continue
		var top: int = b.max_cost(c) if b.has_method("max_cost") else cost
		var sets: Array = [[]]
		# Altar / Devoted give 2 blood and Ritual may need more: try every size from 1 to top, validate_play filters
		for k in range(1, mini(top, 4) + 1):
			sets.append_array(_combos(pool, k))
		var n := 0
		for sacs in sets:
			if n >= MAX_PER_CARD:
				break
			if cost > 0 and b.blood_of(sacs) < cost:
				continue
			for cell in b.valid_lanes(sacs):
				var tr := _transfer_for(b, c, sacs)
				if b.validate_play(c["cid"], cell, sacs, tr) == "":
					out.append({"kind": "play", "card": c, "sacs": sacs, "lane": cell, "transfer": tr})
					n += 1
					if n >= MAX_PER_CARD:
						break
	if not b.moved:
		for u in b.units_on(0):
			for to in b.move_targets(u["uid"]):
				out.append({"kind": "move", "uid": u["uid"], "to": to})
	return out

static func _spell_candidates(b, c: Dictionary) -> Array:
	var out: Array = []
	var need: int = Defs.SPELL_TARGETS.get(Defs.SPELLS[c["id"]]["target"], 0)
	var tsets: Array = [[]]
	if need >= 1:
		tsets = []
		for a in b.spell_targets(c, []):
			if need == 1:
				tsets.append([a])
			else:
				for a2 in b.spell_targets(c, [a]):
					if a2 > a:
						tsets.append([a, a2])
	var cost: int = b.card_cost(c)
	var ssets: Array = [[]]
	if cost > 0:
		ssets = []
		for k in range(1, cost + 1):
			ssets.append_array(_combos(_sac_pool(b), k))
	for ts in tsets:
		for ss in ssets:
			if b.validate_cast(c["cid"], ts, ss) == "":
				out.append({"kind": "cast", "card": c, "targets": ts, "sacs": ss})
				if out.size() >= MAX_PER_CARD:
					return out
				break
	return out

const Defs = preload("res://core/defs.gd")

static func apply(b, a: Dictionary) -> Dictionary:
	if a["kind"] == "move":
		return b.move_unit(a["uid"], a["to"])
	if a["kind"] == "cast":
		return b.cast_spell(a["card"]["cid"], a["targets"], a["sacs"])
	return b.play_card(a["card"]["cid"], a["lane"], a["sacs"], a["transfer"])

## Start-of-turn draw choice (draw_mode choose): prefer the deck; take an Acolyte only when there are no sacrifices
## and the hand has nothing that can be played right away (cost 0).
static func draw_kind(b) -> String:
	if b.deck.is_empty() and b.discard.is_empty():
		return "acolyte"
	if int(b.get("acolyte_left") if b.get("acolyte_left") != null else -1) == 0:
		return "deck"
	if b.units_on(0).size() >= 2:
		return "deck"
	var free := false
	var needs_blood := false
	for c in b.hand:
		if b.card_cost(c) == 0:
			free = true
		else:
			needs_blood = true
	if b.units_on(0).is_empty() and needs_blood and not free:
		return "acolyte"
	return "deck"

static func settle(b) -> void:
	if b.get("can_draw") and b.can_draw and b.phase == "player":
		b.draw_choice(draw_kind(b))
	if b.get("pending_pacts") != null:
		for uid in b.pending_pacts.duplicate():
			b.choose_pact(uid, "blood")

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
	s -= 0.05 * b.hand.size()  # encourage playing cards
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
	settle(b)
	for i in 12:
		if b.is_over() or b.phase != "player":
			return
		var a := best_action(b)
		if a.is_empty():
			return
		apply(b, a)

## Play a whole roguelike run: Campfire when HP is low, otherwise the first node. Returns {ok, won, act, floor, err}.
static func play_rogue(run, max_battles: int = 40) -> Dictionary:
	var battles := 0
	var guard := 0
	while guard < 400:
		guard += 1
		match run.phase:
			"map":
				var ch: Array = run.choices()
				var pick := 0
				for i in ch.size():
					if ch[i] == "camp" and run.hp_run * 2 < run.max_hp_run:
						pick = i
				run.choose_node(pick)
			"battle":
				if battles >= max_battles:
					return {"ok": true, "won": false, "act": run.act, "floor": run.floor_i, "err": "dừng"}
				battles += 1
				var b = run.new_battle()
				b.start()
				var g := 0
				while not b.is_over() and g < 40:
					play_turn(b)
					if b.is_over():
						break
					b.end_turn()
					settle(b)
					g += 1
				if not b.is_over():
					return {"ok": false, "won": false, "err": "quá 40 lượt", "act": run.act, "floor": run.floor_i}
				run.end_battle(b)
			"reward":
				run.take_reward(0)
			"engrave":
				var cid := -1
				for c in run.deck:
					if not Defs.is_spell(c["id"]) and not c.get("marked", false):
						cid = c["cid"]
						break
				run.engrave(cid)
			"camp":
				if run.hp_run < run.max_hp_run:
					run.camp_heal()
				else:
					run.camp_upgrade(run.deck[0]["cid"])
			"shop":
				for i in run.stock.size():
					run.shop_buy(i)
				run.shop_leave()
			"event":
				var opts: Array = Defs.EVENTS[run.event_id]["options"]
				run.event_choose(opts[opts.size() - 1]["id"])
			"won":
				return {"ok": true, "won": true, "act": run.act, "floor": run.floor_i}
			"lost":
				return {"ok": true, "won": false, "act": run.act, "floor": run.floor_i}
			_:
				return {"ok": false, "won": false, "err": "phase lạ " + run.phase}
	return {"ok": false, "won": false, "err": "vòng lặp"}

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
			if run.rewards[i].get("id", "") == "viper":
				pick = i
		run.choose_reward(pick)
	return {"ok": true, "won": run.phase == "won"}
