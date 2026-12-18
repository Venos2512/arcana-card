extends RefCounted
## State of a whole run (two battles): deck, kept traits, Ancient Coins, rewards.

const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle_grid.gd")
var battle_script = Battle  # switch to battle_grid.gd for the grid board

var seed_value := 1
var rng := RandomNumberGenerator.new()
var deck: Array = []            # cards of the whole run: {cid, id, slots, lent}
var coins := 0
var battle_index := 0
var phase := "battle"           # battle | keep | reward | won | lost
var codex = null
var survivors: Array = []       # candidates for keeping a trait
var rewards: Array = []
var lent_viper := false
var kept_note := ""
var _next_cid := 1
## Enable seeded ritual tiles (terrain) for each battle. Off by default to keep the old test numbers.
var terrain := false
## Reward card pool (besides the Viper, which is always offered).
var reward_pool: Array = Defs.REWARD_POOL

func start_run(seed: int, cdx) -> void:
	seed_value = seed
	rng.seed = seed
	codex = cdx
	coins = 0
	battle_index = 0
	phase = "battle"
	survivors = []
	rewards = []
	lent_viper = false
	kept_note = ""
	_next_cid = 1
	deck = []
	for id in ["bat", "wolf", "turtle", "rat", "spider", "crow"]:
		deck.append(_make_card(id))

## Add a card to the run deck (used by the prototype).
func add_card(id: String) -> Dictionary:
	var c := _make_card(id)
	deck.append(c)
	return c

# =============================================================== roguelike run (docs/DESIGN.md)
## phase: map | battle | reward | engrave | camp | shop | event | won | lost

var rogue := false
var hp_run := Defs.RUN_HP
var max_hp_run := Defs.RUN_HP
var act := 0
var floor_i := 0
var map: Array = []              # map[act][floor] = [node kinds]
var node := ""                   # kind of the current node
var stock: Array = []            # Night Market: [{id, price, sold}]
var event_id := ""
var remove_count := 0
var reward_cards: Array = []
var last_coins := 0
var note := ""                   # description of the latest result (for the UI)
var path: Array = []             # path[act] = index of the node chosen on each floor (for drawing the map)
## edges[act][floor][i] = indices of the nodes on floor+1 that node i leads to (StS-style branching paths).
var edges: Array = []
var _pre_battle := {}

func start_rogue(sd: int, cdx) -> void:
	seed_value = sd
	rng.seed = sd
	codex = cdx
	rogue = true
	coins = 0
	_next_cid = 1
	deck = []
	for id in Defs.START_DECK:
		deck.append(_make_card(id))
	hp_run = Defs.RUN_HP
	max_hp_run = Defs.RUN_HP
	act = 0
	floor_i = 0
	remove_count = 0
	note = ""
	map = []
	path = []
	for a in Defs.ACTS.size():
		map.append(_gen_act())
		path.append([])
	# paths are rolled after every map so the maps themselves stay the same for a given seed
	edges = []
	for a in map.size():
		edges.append(_gen_edges(map[a]))
	phase = "map"

func _gen_act() -> Array:
	var floors: Array = [["battle", "battle"]]
	var kinds := ["battle", "elite", "event", "shop", "camp"]
	for f in 3:
		var ks: Array = kinds.duplicate()
		var n := rng.randi_range(2, 3)
		var row: Array = []
		for i in n:
			var k := rng.randi_range(0, ks.size() - 1)
			row.append(ks[k])
			ks.remove_at(k)
		if not ("battle" in row) and not ("elite" in row):
			row[0] = "battle"
		floors.append(row)
	floors.append(["camp", "shop"])
	floors.append(["boss"])
	return floors

## Connect each floor to the next without crossing lines: every node leads somewhere and
## every node above can be reached. Some nodes branch to a neighbouring node as well.
func _gen_edges(floors: Array) -> Array:
	var out: Array = []
	for f in floors.size():
		var n: int = floors[f].size()
		var per: Array = []
		for i in n:
			per.append([])
		if f == floors.size() - 1:
			out.append(per)
			break
		var m: int = floors[f + 1].size()
		var pairs: Array = []
		for i in n:
			var j := clampi(roundi((i + 0.5) / n * m - 0.5), 0, m - 1)
			pairs.append([i, j])
		for i in n:
			if m > 1 and rng.randf() < 0.5:
				var j2: int = int(pairs[i][1]) + (-1 if rng.randf() < 0.5 else 1)
				if j2 >= 0 and j2 < m and not _edge_crosses(pairs, i, j2) and not ([i, j2] in pairs):
					pairs.append([i, j2])
		for j in m:
			var reached := false
			for p in pairs:
				if p[1] == j:
					reached = true
			if reached:
				continue
			var cands: Array = range(n)
			cands.sort_custom(func(a, b): return absf((a + 0.5) / n - (j + 0.5) / m) < absf((b + 0.5) / n - (j + 0.5) / m))
			var pick: int = cands[0]
			for c in cands:
				if not _edge_crosses(pairs, c, j):
					pick = c
					break
			pairs.append([pick, j])
		for p in pairs:
			per[p[0]].append(p[1])
		for i in n:
			per[i].sort()
		out.append(per)
	return out

static func _edge_crosses(pairs: Array, i: int, j: int) -> bool:
	for p in pairs:
		if (i < p[0] and j > p[1]) or (i > p[0] and j < p[1]):
			return true
	return false

## Floor indices of the nodes you can pick now: any node on floor 1, afterwards only the nodes
## connected to the node chosen on the previous floor.
func available() -> Array:
	if act >= map.size() or floor_i >= map[act].size():
		return []
	if floor_i == 0 or act >= edges.size() or path[act].size() < floor_i:
		return range(map[act][floor_i].size())
	var prev: int = path[act][floor_i - 1]
	return (edges[act][floor_i - 1][prev] as Array).duplicate()

## Kinds of the nodes you can pick now (choose_node takes an index into this list).
func choices() -> Array:
	var out: Array = []
	for fi in available():
		out.append(map[act][floor_i][fi])
	return out

func floors_in_act() -> int:
	return map[act].size() if act < map.size() else 0

func choose_node(i: int) -> bool:
	var av := available()
	if phase != "map" or i < 0 or i >= av.size():
		return false
	var fi: int = av[i]
	node = map[act][floor_i][fi]
	note = ""
	if act < path.size():
		path[act].append(fi)
	match node:
		"battle", "elite", "boss":
			phase = "battle"
		"camp":
			phase = "camp"
		"shop":
			_gen_shop()
			phase = "shop"
		"event":
			var ids: Array = Defs.EVENTS.keys()
			event_id = ids[rng.randi_range(0, ids.size() - 1)]
			phase = "event"
	return true

func _new_rogue_battle():
	var b = battle_script.new()
	var ad: Dictionary = Defs.ACTS[act]
	_pre_battle = {"deck": deck.duplicate(true), "hp": hp_run, "max": max_hp_run}
	var params := {"seed": seed_value * 7919 + act * 104729 + floor_i * 613 + 13, "battle_index": act,
		"hand": [], "deck": deck, "opening": 4, "draw_mode": "choose", "codex": codex,
		"player_hp": hp_run, "player_max_hp": max_hp_run, "start_units": [{"id": "acolyte", "lane": 1}],
		"scripted": [], "pool": ad["pool"], "terrain": ad["terrain"], "enemy_name": ad["enemy"],
		"army": int(Defs.ARMY.get(node, 8))}
	match node:
		"elite":
			params["scripted"] = [[{"lane": rng.randi_range(0, 3), "id": ad["elite"]}]]
			params["enemy_hp_exact"] = Defs.ENEMY_HP_ELITE
			params["enemy_name"] = "%s (tinh anh)" % Defs.cname(ad["elite"])
		"boss":
			params["boss"] = ad["boss"]
		_:
			params["enemy_hp_exact"] = Defs.ENEMY_HP_NORMAL
	b.setup(params)
	phase = "battle"
	return b

## Replay the current battle: restore the deck and HP as they were when the battle began.
func restore_pre_battle() -> void:
	if _pre_battle.is_empty():
		return
	deck = _pre_battle["deck"].duplicate(true)
	hp_run = _pre_battle["hp"]
	max_hp_run = _pre_battle["max"]
	phase = "battle"

func _rogue_end(b) -> String:
	if b.winner != Battle.P:
		phase = "lost"
		return phase
	hp_run = clampi(int(b.hp[0]) + Defs.WIN_HEAL, 1, max_hp_run)
	_apply_battle_cards(b)
	var cr: Array = Defs.COINS.get(node, [3, 5])
	last_coins = rng.randi_range(cr[0], cr[1])
	coins += last_coins
	var r := "common"
	if node == "elite":
		r = "rare"
	elif node == "boss":
		r = "ancient"
	reward_cards = _pick_cards(r, 3)
	# normal battles from act 2 on: one of the choices is a rare card
	if node == "battle" and act >= 1 and reward_cards.size() > 2:
		var h := _pick_cards("rare", 1)
		if not h.is_empty():
			reward_cards[2] = h[0]
	phase = "reward"
	return phase

func _pick_cards(r: String, n: int) -> Array:
	var pool: Array = Defs.pool_of(r)
	var out: Array = []
	for i in n:
		if pool.is_empty():
			break
		var k := rng.randi_range(0, pool.size() - 1)
		out.append(pool[k])
		pool.remove_at(k)
	return out

## After a battle: mutations, evolutions, pacts and Marks are permanent; inherited traits stay only if the creature survived.
func _apply_battle_cards(b) -> void:
	var last := {}
	for uid in b.units:
		var u: Dictionary = b.units[uid]
		if u["side"] == 0 and int(u["cid"]) >= 0:
			if not last.has(u["cid"]) or int(u["uid"]) > int(last[u["cid"]]["uid"]):
				last[u["cid"]] = u
	var kept: Array = []
	var lost: Array = []
	for c in deck:
		if not last.has(c["cid"]):
			continue
		var u: Dictionary = last[c["cid"]]
		if u["id"] != c["id"]:
			if not c.has("base_cost"):
				c["base_cost"] = int(Defs.CREATURES[c["id"]]["cost"])
			c["id"] = u["id"]
		c["pacts"] = (u.get("pacts", []) as Array).duplicate(true)
		if u.get("marked", false):
			c["marked"] = true
		var slots: Array = []
		# hiding in Darkness when the battle ends does not count as surviving (blocks the trick of parking a valuable creature on an untargetable cell)
		var survived: bool = u["alive"] and b.tile_id(u["lane"]) != "darkness"
		for s in u["slots"]:
			var is_mut: bool = s != "" and Defs.TRAITS.get(s, {}).get("mutation", false)
			if survived or is_mut:
				slots.append(s)
			else:
				if s != "":
					lost.append("%s mất %s" % [Defs.cname(u["id"]), Defs.tname(s)])
				slots.append("")
			if survived and s != "" and not is_mut:
				kept.append("%s giữ %s" % [Defs.cname(u["id"]), Defs.tname(s)])
		c["slots"] = slots
	note = "; ".join(kept + lost)

## i = index in reward_cards, -1 = skip.
func take_reward(i: int) -> void:
	if phase != "reward":
		return
	if i >= 0 and i < reward_cards.size():
		deck.append(_make_card(reward_cards[i]))
	if node == "elite":
		phase = "engrave"
	else:
		_advance()

func find_deck_card(cid: int) -> Dictionary:
	for c in deck:
		if c["cid"] == cid:
			return c
	return {}

## Engrave a Mark on a creature (elite reward). cid -1 = skip.
func engrave(cid: int) -> void:
	if phase != "engrave":
		return
	var c := find_deck_card(cid)
	if not c.is_empty() and not Defs.is_spell(c["id"]):
		c["marked"] = true
	_advance()

func _advance() -> void:
	if node == "boss":
		act += 1
		floor_i = 0
		hp_run = max_hp_run
		if act >= Defs.ACTS.size():
			phase = "won"
			return
	else:
		floor_i += 1
	node = ""
	phase = "map"

# ---- Campfire

func camp_heal() -> void:
	if phase != "camp":
		return
	var h := ceili(max_hp_run * Defs.CAMP_HEAL)
	hp_run = mini(max_hp_run, hp_run + h)
	note = "Hồi %d máu." % h
	_advance()

## Upgrade a creature: +1 attack, +1 HP permanently.
func camp_upgrade(cid: int) -> void:
	if phase != "camp":
		return
	var c := find_deck_card(cid)
	if not c.is_empty() and not Defs.is_spell(c["id"]):
		var b: Array = c.get("buff", [0, 0])
		c["buff"] = [int(b[0]) + 1, int(b[1]) + 1]
		note = "%s +1/+1." % Defs.cname(c["id"])
	_advance()

## Removing a pact uses the Campfire visit (instead of resting or upgrading); it is no longer free.
func camp_remove_pact(cid: int, idx: int) -> bool:
	if phase != "camp":
		return false
	var c := find_deck_card(cid)
	if c.is_empty():
		return false
	var ps: Array = c.get("pacts", [])
	if idx < 0 or idx >= ps.size():
		return false
	var gone: Dictionary = ps[idx]
	ps.remove_at(idx)
	c["pacts"] = ps
	note = "Gỡ %s của %s." % [Defs.PACTS[gone["kind"]]["name"], Defs.cname(c["id"])]
	_advance()
	return true

func camp_leave() -> void:
	if phase == "camp":
		_advance()

# ---- Night Market

func _gen_shop() -> void:
	stock = []
	for r in ["common", "rare", "ancient" if rng.randf() < 0.4 else "rare"]:
		var ids := _pick_cards(r, 1)
		if not ids.is_empty():
			stock.append({"id": ids[0], "price": Defs.PRICE[r], "sold": false})

func remove_price() -> int:
	return Defs.REMOVE_PRICE + 2 * remove_count

func shop_buy(i: int) -> bool:
	if phase != "shop" or i < 0 or i >= stock.size():
		return false
	var s: Dictionary = stock[i]
	if s["sold"] or coins < int(s["price"]):
		return false
	coins -= int(s["price"])
	s["sold"] = true
	deck.append(_make_card(s["id"]))
	return true

func shop_engrave(cid: int) -> bool:
	var c := find_deck_card(cid)
	if phase != "shop" or c.is_empty() or Defs.is_spell(c["id"]) or c.get("marked", false) or coins < Defs.ENGRAVE_PRICE:
		return false
	coins -= Defs.ENGRAVE_PRICE
	c["marked"] = true
	return true

func shop_remove(cid: int) -> bool:
	var c := find_deck_card(cid)
	if phase != "shop" or c.is_empty() or coins < remove_price() or deck.size() <= 4:
		return false
	coins -= remove_price()
	remove_count += 1
	deck.erase(c)
	return true

func shop_leave() -> void:
	if phase == "shop":
		_advance()

# ---- Events

func event_choose(opt: String) -> void:
	if phase != "event":
		return
	match opt:
		"drink":
			hp_run = maxi(1, hp_run - 4)
			var ids := _pick_cards("rare", 1)
			if not ids.is_empty():
				deck.append(_make_card(ids[0]))
				note = "Mất 4 máu, nhận %s." % Defs.cname(ids[0])
		"coin":
			coins += 8
			max_hp_run = maxi(1, max_hp_run - 2)
			hp_run = mini(hp_run, max_hp_run)
			note = "+8 Đồng Cổ, máu tối đa còn %d." % max_hp_run
		"pray":
			hp_run = mini(max_hp_run, hp_run + 5)
			note = "Hồi 5 máu."
		"trade":
			if deck.size() > 4:
				var k := rng.randi_range(0, deck.size() - 1)
				var gone: Dictionary = deck[k]
				deck.remove_at(k)
				var ids2 := _pick_cards("ancient", 1)
				if not ids2.is_empty():
					deck.append(_make_card(ids2[0]))
					note = "Mất %s, nhận %s." % [Defs.cname(gone["id"]), Defs.cname(ids2[0])]
	_advance()

func _make_card(id: String) -> Dictionary:
	var c := {"cid": _next_cid, "id": id, "slots": ["", ""], "lent": false}
	_next_cid += 1
	return c

func _find(id: String) -> Dictionary:
	for c in deck:
		if c["id"] == id:
			return c
	return {}

## Since creatures can be sacrificed the turn they are summoned, the enemy summoner's HP is raised to keep the difficulty.
const ENEMY_HP_BY_BATTLE := [10, 10]

func new_battle():
	if rogue:
		return _new_rogue_battle()
	var b = battle_script.new()
	var hand_cards: Array = []
	var rest: Array = []
	if battle_index == 0:
		for id in ["bat", "wolf", "turtle"]:
			hand_cards.append(_find(id))
		for c in deck:
			if not (c in hand_cards):
				rest.append(c)
	else:
		# Wolf (the copy with a kept trait if there is one), Viper, Bat, Turtle
		var wolf := {}
		for c in deck:
			if c["id"] == "wolf" and (wolf.is_empty() or c["slots"][0] != "" or c["slots"][1] != ""):
				wolf = c
		var viper := _find("viper")
		lent_viper = false
		if viper.is_empty():
			viper = {"cid": _next_cid, "id": "viper", "slots": ["", ""], "lent": true}
			_next_cid += 1
			lent_viper = true
		hand_cards = [wolf, viper, _find("bat"), _find("turtle")]
		for c in deck:
			if not (c in hand_cards):
				rest.append(c)
	var params := {"seed": seed_value * 7919 + battle_index * 104729 + 13, "battle_index": battle_index,
		"hand": hand_cards, "deck": rest, "codex": codex, "enemy_hp": ENEMY_HP_BY_BATTLE[battle_index]}
	if terrain:
		params["terrain"] = Defs.TERRAIN_SETS.get(battle_index, Defs.TERRAIN_SETS[0])
	b.setup(params)
	phase = "battle"
	return b

## Call when a battle ends. Returns "keep" (won battle 1), "won" or "lost".
func end_battle(b) -> String:
	if rogue:
		return _rogue_end(b)
	if b.winner != Battle.P:
		phase = "lost"
		return phase
	if battle_index == 0:
		survivors = []
		for u in b.units_on(Battle.P):
			if u["cid"] < 0:
				continue
			var tr: Array = []
			for t in u["slots"]:
				if t != "":
					tr.append(t)
			if not tr.is_empty():
				survivors.append({"uid": u["uid"], "cid": u["cid"], "id": u["id"], "traits": tr})
		phase = "keep"
		# every inherited trait is lost; it is kept only when the player picks it
		for c in deck:
			c["slots"] = ["", ""]
		return phase
	phase = "won"
	return phase

func choose_keep(cid: int, trait_id: String) -> bool:
	if phase != "keep":
		return false
	var ok := false
	for s in survivors:
		if s["cid"] == cid and trait_id in s["traits"]:
			ok = true
	if not ok:
		return false
	for c in deck:
		if c["cid"] == cid:
			c["slots"] = [trait_id, ""]
			kept_note = "%s giữ lại %s." % [Defs.cname(c["id"]), Defs.tname(trait_id)]
	_to_reward()
	return true

func skip_keep() -> void:
	if phase != "keep":
		return
	kept_note = ""
	_to_reward()

func _to_reward() -> void:
	phase = "reward"
	var pool: Array = reward_pool.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	rewards = [{"kind": "card", "id": "viper"}, {"kind": "card", "id": pool[0]}, {"kind": "card", "id": pool[1]}]
	# shuffle the display order so the Viper is not always first
	var k := rng.randi_range(0, 2)
	var tmp = rewards[0]
	rewards[0] = rewards[k]
	rewards[k] = tmp
	rewards.append({"kind": "coins", "amount": 5})

func choose_reward(index: int) -> bool:
	if phase != "reward" or index < 0 or index >= rewards.size():
		return false
	var r: Dictionary = rewards[index]
	if r["kind"] == "card":
		deck.append(_make_card(r["id"]))
	else:
		coins += int(r["amount"])
	battle_index = 1
	phase = "battle"
	return true
