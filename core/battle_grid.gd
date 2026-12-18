extends RefCounted
## Battle rules on a 4-lane x 5-row board. Same API as battle.gd, but every unit/event "lane"
## is a CELL INDEX 0..19 = row*4 + lane. Row 0 enemy back, 1 enemy front, 2 middle (shared), 3 your front, 4 your back.
## The queue still uses lanes 0..3.
##
## Differences from the 4-lane version:
## - Sacrifices must stand on the summoning cell or next to it (up/down/left/right). Summon only into rows 3-4.
## - In each lane only the FRONT creature of each side attacks (except Flying); the hit lands on the nearest enemy ahead.
## - Attack styles: Flying (attacks from any row), Piercing (also hits the enemy right behind the target).
## - Close in: with an empty lane ahead, only a creature in the MIDDLE ROW (or a Flying one) can hit the summoner.
## - Enemies enter in the back row and advance 1 row per turn if the cell ahead is empty, up to the middle row.
## - Movement (once per turn): to an adjacent empty cell in rows 2-4. A card summoned this turn cannot move yet.
## - Blood Mark: a sacrificed creature leaves a Blood Mark on its cell. Your creature entering that cell (summon, spawn, move)
##   absorbs the Blood Mark: +1 max HP permanently.
## - Support: a creature with an ally standing right behind it (same lane) attacks +1. Applies to both sides.

const Defs = preload("res://core/defs.gd")
const P := 0
const E := 1
const LANES := 4
const ROWS := 5
const CELLS := 20
const MID := 2
## Attack style per species (default: straight).
const STYLE := {"bat": "flying", "crow": "flying", "crow_spirit": "flying",
	"viper": "piercing", "plague_wolf": "piercing",
	"moth": "flying", "owl": "flying", "flying_head": "flying", "river_serpent": "piercing"}
const STYLE_NAME := {"flying": "Bay", "piercing": "Xuyên"}
const STYLE_TEXT := {"flying": "Bay: đánh được từ bất kỳ hàng nào, kể cả khi có quân mình đứng trước.",
	"piercing": "Xuyên: trúng thêm kẻ địch đứng ngay sau mục tiêu trong cùng làn."}
## Lanes used by the scripts (already 4 lanes).
const LANE_MAP := [0, 1, 2, 3]
## Extra HP for the enemy summoner compared to the 4-lane version (harder to hit, but enemies also arrive more slowly).
static var ENEMY_HP_BONUS := 4
## Toggle the two grid-only mechanics (old tests turn them off to keep their numbers).
static var BLOOD_MARKS := true
static var SUPPORT := true
## What a Blood Mark gives: "atk" (+1 attack) or "hp" (+1 max HP).
static var MARK_GIVES := "hp"
## The enemy side holds up to 9 units, so the number queued per turn is limited (4-lane version: 1-2).
## At most 1 unit per turn (the enemy side holds up to 8 units and fills up very quickly).
## Every DOUBLE_EVERY turns the enemy brings 2 units (0 = always 1).
static var DOUBLE_EVERY := 3
## Maximum attack range (rows). Enemies further away are out of reach (so advancing matters).
static var RANGE := 2
## Flying hitting the summoner from outside the middle row: maximum damage.
static var FLY_SUMMONER_CAP := 1
## Cards in the Acolyte deck per battle (only for draw_mode "choose"; "auto" stays unlimited).
static var ACOLYTE_DECK := 8
func _max_arrivals() -> int:
	if DOUBLE_EVERY > 0 and turn % DOUBLE_EVERY == 0:
		return 2
	return 1

var rng := RandomNumberGenerator.new()
var seed_value := 0
var battle_index := 0
var enemy_name := ""
var hp := [Defs.PLAYER_HP, Defs.ENEMY_HP]
var max_hp := [Defs.PLAYER_HP, Defs.ENEMY_HP]
var board := [[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]]  # uid per cell; at most one side per cell
var units := {}                             # uid -> Dictionary (dead units are kept too)
var summoner_poison := [null, null]
var marks := [false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false]  # Blood Marks per cell (your side only)
var tiles := {}                             # ritual tiles: cell -> {"id": "candle"|"altar"|"holy_ground"|"pillar", "lit": bool}
var turn := 0
var phase := "setup"                        # setup | player | enemy | over
var winner := -1
var hand: Array = []
var deck: Array = []
var queue: Array = []                       # {qid, id, lane}
var scripted: Array = []
var pool: Array = []
var moved := false
var codex = null
var log: Array = []
# ---- phases 2-4
var discard: Array = []                     # spell cards already used; reshuffled when the deck runs out
var draw_mode := "auto"                     # auto: draw 1 + an Acolyte every turn | choose: draw a card OR take an Acolyte
var can_draw := false                       # draw_mode choose: the draw choice is still available this turn
var acolyte_left := -1                          # Acolytes left in the Acolyte deck (-1 = unlimited)
var pending_pacts: Array = []               # uid of creatures that just evolved and are waiting for a pact choice
var boss := {}                              # Defs.BOSSES[id] + {"id"}; empty when this is not a boss battle
var boss_intent := {}                       # boss skill that will fire on this enemy turn: {kind, row?}
var flood := false                          # Rising Water terrain
var flood_row := -1
var flood_warn := -1
var roots_grow := false                     # Root Growth terrain (or the Root Warden boss)
var root_warn := -1
var army := -1                              # enemy units still to come (-1 = unlimited). No units left + empty board = win
var stats := {"mutations": 0, "evolutions": 0, "evolved_turn": -1}

var _next_uid := 1
var _next_qid := 1
var _next_token_cid := 100000
var _pending: Array = []
var _out: Array = []

# ------------------------------------------------------------------ setup

## params: seed, battle_index, hand, deck, shuffle (true), start_units, scripted, pool, codex, player_hp, enemy_hp
func setup(params: Dictionary) -> void:
	seed_value = int(params.get("seed", 1))
	rng.seed = seed_value
	battle_index = int(params.get("battle_index", 0))
	enemy_name = Defs.ENEMIES.get(battle_index, {"name": "Kẻ Lạ"})["name"]
	codex = params.get("codex", null)
	hp = [int(params.get("player_hp", Defs.PLAYER_HP)), int(params.get("enemy_hp", Defs.ENEMY_HP))]
	hp[E] += ENEMY_HP_BONUS
	if params.has("enemy_hp_exact"):
		hp[E] = int(params["enemy_hp_exact"])
	max_hp = hp.duplicate()
	if params.has("player_max_hp"):
		max_hp[P] = int(params["player_max_hp"])
	if params.has("enemy_name"):
		enemy_name = String(params["enemy_name"])
	hand = _copy_cards(params.get("hand", []))
	deck = _copy_cards(params.get("deck", []))
	if params.get("shuffle", true):
		_shuffle(deck)
	draw_mode = String(params.get("draw_mode", "auto"))
	acolyte_left = int(params.get("acolyte_deck", ACOLYTE_DECK)) if draw_mode == "choose" else -1
	army = int(params.get("army", -1))
	for i in int(params.get("opening", 0)):
		if not deck.is_empty():
			hand.append(deck.pop_front())
	if params.has("boss"):
		var bid: String = params["boss"]
		boss = (Defs.BOSSES[bid] as Dictionary).duplicate(true)
		boss["id"] = bid
		enemy_name = boss["name"]
		if not params.has("enemy_hp_exact"):
			hp[E] = int(boss["hp"])
			max_hp[E] = hp[E]
		if boss["skill"] == "push":
			roots_grow = true
	var w: Dictionary = Defs.WAVES.get(battle_index, {"scripted": [], "pool": ["bone_thrall"]})
	scripted = params.get("scripted", w["scripted"])
	pool = params.get("pool", w["pool"])
	var su: Array = params.get("start_units", [{"id": "acolyte", "lane": 1}])
	for s in su:
		_new_unit(s["id"], P, int(s.get("cell", cell_of(4, mini(int(s["lane"]), LANES - 1)))), -1, ["", ""], 0)
	# ritual tiles: "tiles" = fixed [{cell, id}] (tests), or "terrain" = tile set to roll from with the seed
	tiles = {}
	for t in params.get("tiles", []):
		tiles[int(t["cell"])] = {"id": String(t["id"]), "lit": true}
		if t.has("pair"):
			tiles[int(t["cell"])]["pair"] = int(t["pair"])
		if t.has("ttl"):
			tiles[int(t["cell"])]["ttl"] = int(t["ttl"])
	flood = bool(params.get("flood", false))
	if bool(params.get("roots", false)):
		roots_grow = true
	if params.has("terrain"):
		_gen_tiles(params["terrain"])
	# Candle Keeper boss: the board always has at least 2 Candles
	if not boss.is_empty() and boss["skill"] == "candles":
		var have := 0
		for c in tiles:
			if tiles[c]["id"] == "candle":
				have += 1
		var tries := 0
		while have < 2 and tries < 40:
			tries += 1
			var c := cell_of(rng.randi_range(1, 3), rng.randi_range(0, LANES - 1))
			if not tiles.has(c) and board[P][c] == 0:
				tiles[c] = {"id": "candle", "lit": true}
				have += 1
	phase = "setup"
	turn = 0

## Roll 2-3 ritual tiles of different kinds from the act's tile set.
func _gen_tiles(tile_pool: Array) -> void:
	var ids: Array = tile_pool.duplicate()
	_shuffle(ids)
	var n := mini(rng.randi_range(2, 3), ids.size())
	for i in n:
		var id: String = ids[i]
		# changing terrain: a battle-wide flag, not a cell
		if id == "flood":
			flood = true
			continue
		if id == "root_growth":
			roots_grow = true
			continue
		if id == "root_link":
			_gen_root_pair()
			continue
		var cands: Array = []
		for c in CELLS:
			if tiles.has(c):
				continue
			var r := row_of(c)
			match id:
				"grave", "thorns":
					if r >= 1 and r <= 3:
						cands.append(c)
				"darkness":
					if r >= 2:
						cands.append(c)
				"high_ground":
					if r >= 2 and r <= 3:
						cands.append(c)
				"candle":
					if r >= 1 and r <= 3:
						cands.append(c)
				"altar":
					if r >= 3:
						cands.append(c)
				"holy_ground":
					if r == MID:
						cands.append(c)
				"pillar":
					if (r == 1 or r == 3) and board[P][c] == 0 and board[E][c] == 0:
						cands.append(c)
		if cands.is_empty():
			continue
		tiles[cands[rng.randi_range(0, cands.size() - 1)]] = {"id": id, "lit": true}

## Root Link pair: two cells in rows 2-4, different lanes, not adjacent.
func _gen_root_pair(ttl: int = -1) -> void:
	var cands: Array = []
	for c in CELLS:
		if row_of(c) >= MID and not tiles.has(c):
			cands.append(c)
	for tries in 40:
		if cands.size() < 2:
			return
		var a: int = cands[rng.randi_range(0, cands.size() - 1)]
		var b: int = cands[rng.randi_range(0, cands.size() - 1)]
		if a != b and lane_of(a) != lane_of(b) and not (b in _grid_neighbors(a)):
			_make_pair(a, b, ttl)
			return

func _make_pair(a: int, b: int, ttl: int) -> void:
	tiles[a] = {"id": "root_link", "lit": true, "pair": b}
	tiles[b] = {"id": "root_link", "lit": true, "pair": a}
	if ttl > 0:
		tiles[a]["ttl"] = ttl
		tiles[b]["ttl"] = ttl

func tile_id(c: int) -> String:
	return tiles[c]["id"] if tiles.has(c) else ""

## Root Link is open: no enemy stands on either end.
func root_partner(c: int) -> int:
	if not tiles.has(c) or tiles[c]["id"] != "root_link" or not tiles[c].has("pair"):
		return -1
	var o: int = tiles[c]["pair"]
	if board[E][c] != 0 or board[E][o] != 0:
		return -1
	return o

func hidden(u: Dictionary) -> bool:
	return tile_id(u["lane"]) == "darkness"

func is_lit_candle(c: int) -> bool:
	return tiles.has(c) and tiles[c]["id"] == "candle" and tiles[c]["lit"]

func _copy_cards(cards: Array) -> Array:
	var out: Array = []
	for c in cards:
		var d: Dictionary = (c as Dictionary).duplicate(true)
		d["cid"] = int(c["cid"])
		d["id"] = String(c["id"])
		d["slots"] = (c.get("slots", ["", ""]) as Array).duplicate()
		d["lent"] = bool(c.get("lent", false))
		out.append(d)
	return out

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t

func start() -> Array:
	_out = []
	_ev({"t": "battle_start", "battle": battle_index, "enemy": enemy_name, "hp": hp.duplicate(),
		"units": _all_snaps(), "hand": hand.duplicate(true), "deck_count": deck.size(), "tiles": tiles.duplicate(true)})
	_begin_player_turn()
	return _finish()

func _finish() -> Array:
	var o := _out
	_out = []
	log.append_array(o)
	return o

func _ev(d: Dictionary) -> void:
	_out.append(d)

# ------------------------------------------------------------------ queries

static func cell_of(row: int, lane: int) -> int:
	return row * LANES + lane

static func row_of(c: int) -> int:
	return c / LANES

static func lane_of(c: int) -> int:
	return c % LANES

static func fwd(side: int) -> int:
	return -1 if side == P else 1

static func zone_rows(side: int) -> Array:
	return [3, 4] if side == P else [0, 1]

func is_empty_cell(c: int) -> bool:
	return c >= 0 and c < CELLS and board[P][c] == 0 and board[E][c] == 0 and tile_id(c) != "pillar"

func _grid_neighbors(c: int) -> Array:
	var out: Array = []
	var r := row_of(c)
	var l := lane_of(c)
	if r > 0: out.append(c - LANES)
	if r < ROWS - 1: out.append(c + LANES)
	if l > 0: out.append(c - 1)
	if l < LANES - 1: out.append(c + 1)
	return out

## Adjacent cells (up/down/left/right), plus the other end of an open Root Link.
func neighbors(c: int) -> Array:
	var out := _grid_neighbors(c)
	var o := root_partner(c)
	if o >= 0 and not (o in out):
		out.append(o)
	return out

func style_of(u: Dictionary) -> String:
	if tile_id(u["lane"]) == "high_ground":
		return "flying"
	return STYLE.get(u["id"], "")

## Nearest enemy ahead of cell c in the same lane (from side's point of view), or {}.
## The search stops at a soft wall (a tile nobody stands on).
func first_enemy_ahead(side: int, c: int) -> Dictionary:
	var opp := 1 - side
	var r := row_of(c) + fwd(side)
	while r >= 0 and r < ROWS:
		if is_wall(cell_of(r, lane_of(c))):
			return {}
		var uid: int = board[opp][cell_of(r, lane_of(c))]
		if uid != 0 and not hidden(units[uid]):
			return units[uid]
		r += fwd(side)
	return {}

## No soft wall stands between cell c and the opposing summoner.
func lane_open_ahead(side: int, c: int) -> bool:
	var r := row_of(c) + fwd(side)
	while r >= 0 and r < ROWS:
		if is_wall(cell_of(r, lane_of(c))):
			return false
		r += fwd(side)
	return true

## A physical tile (one with HP) on a cell where nobody stands is a soft wall: attacks travelling down the
## lane stop there and hit it. Ground effects without HP never block.
func is_wall(c: int) -> bool:
	return tiles.has(c) and Defs.tile_has_hp(tiles[c]["id"]) and board[P][c] == 0 and board[E][c] == 0

## First soft wall ahead of cell c, before any visible enemy; -1 if there is none.
func wall_ahead(side: int, c: int) -> int:
	var opp := 1 - side
	var r := row_of(c) + fwd(side)
	while r >= 0 and r < ROWS:
		var cc := cell_of(r, lane_of(c))
		if is_wall(cc):
			return cc
		var uid: int = board[opp][cc]
		if uid != 0 and not hidden(units[uid]):
			return -1
		r += fwd(side)
	return -1

## Current HP of the tile on cell c (tiles created without an "hp" field start at full HP).
func tile_hp(c: int) -> int:
	if not tiles.has(c):
		return 0
	return int(tiles[c].get("hp", Defs.tile_max_hp(tiles[c]["id"])))

## Damage a tile; at 0 HP it is destroyed (both ends of a Root Link go together).
func _damage_tile(c: int, n: int, src: int, side: int) -> void:
	if not tiles.has(c) or n <= 0 or not Defs.tile_has_hp(tiles[c]["id"]):
		return
	var left := tile_hp(c) - n
	tiles[c]["hp"] = maxi(left, 0)
	_ev({"t": "tile_damage", "lane": c, "id": tiles[c]["id"], "amount": n, "hp": maxi(left, 0), "src": src, "side": side})
	if left <= 0:
		_destroy_tile(c)

func _destroy_tile(c: int) -> void:
	var ends := [c]
	if tiles[c].has("pair"):
		var o: int = tiles[c]["pair"]
		if tiles.has(o) and int(tiles[o].get("pair", -1)) == c:
			ends.append(o)
	for e in ends:
		_ev({"t": "tile_destroyed", "lane": e, "id": tiles[e]["id"]})
		tiles.erase(e)
		if root_warn == e:
			root_warn = -1

## The side's front creature in the lane (closest to the enemy).
func front_unit(side: int, lane: int) -> Dictionary:
	var rows: Array = range(ROWS) if side == P else range(ROWS - 1, -1, -1)
	for r in rows:
		var uid: int = board[side][cell_of(r, lane)]
		if uid != 0 and not hidden(units[uid]):
			return units[uid]
	return {}

## Attack order of a side: by lane, front to back within a lane. Only the front unit, or Flying ones.
func attackers(side: int) -> Array:
	var out: Array = []
	for l in LANES:
		var front := front_unit(side, l)
		var rows: Array = range(ROWS) if side == P else range(ROWS - 1, -1, -1)
		for r in rows:
			var uid: int = board[side][cell_of(r, l)]
			if uid == 0:
				continue
			var u: Dictionary = units[uid]
			if hidden(u):
				continue
			if u == front or style_of(u) == "flying":
				out.append(u)
	return out

func unit(uid: int) -> Dictionary:
	return units[uid] if units.has(uid) else {}

func unit_at(side: int, lane: int) -> Dictionary:
	if lane < 0 or lane >= CELLS:
		return {}
	var uid: int = board[side][lane]
	return units[uid] if uid != 0 else {}

func units_on(side: int) -> Array:
	var out: Array = []
	for l in CELLS:
		if board[side][l] != 0:
			out.append(units[board[side][l]])
	return out

## A mutation carries the abilities of its source traits (the pair has been consumed).
const IMPLIED := {"stun_web": ["venom_web"], "hard_shell": ["stone_nest"], "haunt": ["hungry_ghost"], "breed": ["brood_swarm"]}

func has_trait(u: Dictionary, t: String) -> bool:
	if t in u["innate"] or t in u["slots"]:
		return true
	for m in IMPLIED.get(t, []):
		if m in u["slots"]:
			return true
	return false

func is_spell_card(card: Dictionary) -> bool:
	return Defs.is_spell(card["id"])

func traits_of(u: Dictionary) -> Array:
	var out: Array = []
	for t in u["innate"]:
		out.append(t)
	for t in u["slots"]:
		if t != "":
			out.append(t)
	return out

func find_card(cid: int) -> Dictionary:
	for c in hand:
		if c["cid"] == cid:
			return c
	return {}

func is_over() -> bool:
	return phase == "over"

func _snap(u: Dictionary) -> Dictionary:
	return u.duplicate(true)

func _all_snaps() -> Array:
	var out: Array = []
	for s in [P, E]:
		for l in CELLS:
			if board[s][l] != 0:
				out.append(_snap(units[board[s][l]]))
	return out

func is_eligible(u: Dictionary) -> bool:
	return not u.is_empty() and u["alive"] and u["side"] == P

func eligible_sacrifices() -> Array:
	var out: Array = []
	for u in units_on(P):
		if is_eligible(u):
			out.append(u["uid"])
	return out

func queue_for_lane(lane: int) -> Array:
	var out: Array = []
	for q in queue:
		if q["lane"] == lane:
			out.append(q)
	return out

# ------------------------------------------------------------------ unit creation

func _new_unit(id: String, side: int, lane: int, cid: int, slots: Array, born: int) -> Dictionary:
	var d: Dictionary = Defs.CREATURES[id]
	var u := {
		"uid": _next_uid, "id": id, "side": side, "lane": lane,
		"atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"],
		"innate": (d["innate"] as Array).duplicate(), "slots": slots.duplicate(),
		"born": born, "cid": cid, "shield": false, "stun": false, "web": false,
		"poison": null, "poison_dealt": false, "evolve_ready": false, "alive": true,
		"dug": -1, "moved_turn": -1, "roots": 0, "hp_loss": 0,
		"evo": {}, "pacts": [], "marked": false, "temp_mark": -1, "web_used": -1,
	}
	u["shield"] = has_trait(u, "hard_shell")
	_next_uid += 1
	units[u["uid"]] = u
	board[side][lane] = u["uid"]
	return u

## For tests / building scenarios.
func debug_place(side: int, lane: int, id: String, opts: Dictionary = {}) -> Dictionary:
	var u := _new_unit(id, side, lane, int(opts.get("cid", -1)), opts.get("slots", ["", ""]), int(opts.get("born", 0)))
	if opts.has("hp"):
		u["hp"] = opts["hp"]
	if opts.has("atk"):
		u["atk"] = opts["atk"]
	if opts.has("max_hp"):
		u["max_hp"] = opts["max_hp"]
	if opts.has("pacts"):
		u["pacts"] = (opts["pacts"] as Array).duplicate(true)
	if opts.has("marked"):
		u["marked"] = opts["marked"]
	return u

func debug_card(id: String, slots: Array = ["", ""], extra: Dictionary = {}) -> Dictionary:
	var c := {"cid": _next_token_cid, "id": id, "slots": slots.duplicate(), "lent": false}
	for k in extra:
		c[k] = extra[k]
	_next_token_cid += 1
	hand.append(c)
	return c

# ------------------------------------------------------------------ player turn

func _begin_player_turn() -> void:
	if phase == "over":
		return
	turn += 1
	phase = "player"
	moved = false
	_ev({"t": "turn_start", "side": P, "turn": turn})
	_tick_tiles()
	_terrain_cycle()
	# start-of-turn effects: poison, flooding
	_tick_poison(P)
	if phase == "over":
		return
	_flood_damage(P)
	if phase == "over":
		return
	_flush_spawns([])
	for u in units_on(P):
		# Take Root: stood still the whole previous turn -> +1 max HP
		if has_trait(u, "take_root") and u["born"] < turn - 1 and u["moved_turn"] != turn - 1 and u["roots"] < 3:
			u["roots"] += 1
			u["max_hp"] += 1
			u["hp"] += 1
			_ev({"t": "root", "uid": u["uid"], "lane": u["lane"], "side": P, "unit": _snap(u)})
		# Shell Regrowth
		if has_trait(u, "shell_regrowth") and not u["shield"]:
			u["shield"] = true
			_ev({"t": "shield_up", "uid": u["uid"], "lane": u["lane"], "side": P, "unit": _snap(u)})
		# Rat King
		if has_trait(u, "rat_king"):
			_pending.append({"id": "rat_pup", "side": P, "lane": u["lane"], "from": u["uid"],
				"slots": ["swarm", ""] if has_trait(u, "brood_swarm") else ["", ""]})
		# Venom Web is re-spun after 3 turns
		if has_trait(u, "venom_web") and not u["web"] and u["web_used"] >= 0 and turn - int(u["web_used"]) >= 3:
			_arm_web(u)
		if u["born"] < turn:
			_evo_tick(u, "turns")
	_flush_spawns([])
	# evolution
	for u in units_on(P):
		if u["evolve_ready"]:
			_evolve(u)
	_flush_spawns([])
	# draw
	if turn >= 2:
		if draw_mode == "choose":
			# when both decks are empty there is nothing to choose
			can_draw = acolyte_left != 0 or not deck.is_empty() or not discard.is_empty()
		else:
			_draw_from_deck()
			_give_acolyte()
	_boss_announce()
	_schedule_wave()

func _draw_from_deck() -> bool:
	if deck.is_empty() and not discard.is_empty():
		deck = discard
		discard = []
		_shuffle(deck)
		_ev({"t": "reshuffle", "deck_count": deck.size()})
	if deck.is_empty():
		return false
	var c: Dictionary = deck.pop_front()
	hand.append(c)
	_ev({"t": "draw", "cid": c["cid"], "id": c["id"], "from": "deck", "slots": c["slots"].duplicate(), "deck_count": deck.size()})
	return true

func _give_acolyte() -> bool:
	if acolyte_left == 0:
		return false
	if acolyte_left > 0:
		acolyte_left -= 1
	var acolyte := {"cid": _next_token_cid, "id": "acolyte", "slots": ["", ""], "lent": false}
	_next_token_cid += 1
	hand.append(acolyte)
	_ev({"t": "draw", "cid": acolyte["cid"], "id": "acolyte", "from": "free", "slots": ["", ""], "deck_count": deck.size(), "acolyte_count": acolyte_left})
	return true

## draw_mode "choose": each turn draw 1 card from the deck ("deck") OR take 1 Acolyte ("acolyte").
func draw_choice(kind: String) -> Dictionary:
	if phase != "player" or not can_draw:
		return {"ok": false, "reason": "Đã rút lượt này.", "events": []}
	if kind == "deck" and deck.is_empty() and discard.is_empty():
		return {"ok": false, "reason": "Bộ bài đã hết.", "events": []}
	if kind == "acolyte" and acolyte_left == 0:
		return {"ok": false, "reason": "Bộ Tín Đồ đã hết.", "events": []}
	_out = []
	can_draw = false
	if kind == "deck":
		_draw_from_deck()
	else:
		_give_acolyte()
	return {"ok": true, "reason": "", "events": _finish()}

## Temporary tiles (created by spells) expire.
func _tick_tiles() -> void:
	var gone: Array = []
	for c in tiles:
		if tiles[c].has("ttl"):
			tiles[c]["ttl"] -= 1
			if tiles[c]["ttl"] <= 0:
				gone.append(c)
	for c in gone:
		_ev({"t": "tile_gone", "lane": c, "id": tiles[c]["id"]})
		tiles.erase(c)

## Rising Water (3-turn cycle: warn -> flood -> recede) and Root Growth (2-turn cycle: warn -> grow a Pillar).
func _terrain_cycle() -> void:
	if flood:
		if turn % 3 == 2:
			flood_warn = rng.randi_range(1, ROWS - 1)
			_ev({"t": "flood_warn", "row": flood_warn})
		elif turn % 3 == 0 and flood_warn >= 0:
			flood_row = flood_warn
			flood_warn = -1
			_ev({"t": "flood", "row": flood_row})
		elif flood_row >= 0:
			flood_row = -1
			_ev({"t": "flood_end"})
	if roots_grow:
		if root_warn >= 0:
			if is_empty_cell(root_warn) and not tiles.has(root_warn):
				tiles[root_warn] = {"id": "pillar", "lit": true}
				_ev({"t": "pillar_grow", "lane": root_warn})
			root_warn = -1
		elif turn % 2 == 0:
			var n := 0
			for c in tiles:
				if tiles[c]["id"] == "pillar":
					n += 1
			var cands: Array = []
			for c in CELLS:
				var r := row_of(c)
				if r >= 1 and r <= 3 and is_empty_cell(c) and not tiles.has(c):
					cands.append(c)
			if n < 4 and not cands.is_empty():
				root_warn = cands[rng.randi_range(0, cands.size() - 1)]
				_ev({"t": "root_warn", "lane": root_warn})

func _flood_damage(side: int) -> void:
	if flood_row < 0:
		return
	for l in LANES:
		var u := unit_at(side, cell_of(flood_row, l))
		if u.is_empty() or not u["alive"]:
			continue
		_damage_unit(u, 1, "flood", 0)
		if phase == "over":
			return

## Non-attack damage (ignores Hard Shell).
func _damage_unit(u: Dictionary, n: int, kind: String, src: int) -> void:
	u["hp"] -= n
	_ev({"t": "damage", "target": "unit", "uid": u["uid"], "side": u["side"], "lane": u["lane"], "amount": n,
		"raw": n, "hp": u["hp"], "kind": kind, "src": src})
	if u["hp"] <= 0:
		_remove(u, "combat")

# ------------------------------------------------------------------ boss

## Start of your turn: telegraph the boss skill used on the enemy turn of the same round.
func _boss_announce() -> void:
	boss_intent = {}
	if boss.is_empty() or turn % int(boss["every"]) != 0:
		return
	match boss["skill"]:
		"candles":
			boss_intent = {"kind": "candles"}
		"plague_row":
			# the row with the most of your creatures
			var best := 4
			var bn := -1
			for r in range(MID, ROWS):
				var n := 0
				for l in LANES:
					if board[P][cell_of(r, l)] != 0:
						n += 1
				if n > bn:
					bn = n
					best = r
			boss_intent = {"kind": "plague_row", "row": best}
		"push":
			if hp[E] * 2 <= max_hp[E]:
				boss_intent = {"kind": "push"}
	if not boss_intent.is_empty():
		_ev({"t": "boss_intent", "intent": boss_intent.duplicate()})

func _boss_act() -> void:
	if boss_intent.is_empty():
		return
	var kind: String = boss_intent["kind"]
	_ev({"t": "boss_skill", "kind": kind, "intent": boss_intent.duplicate()})
	match kind:
		"candles":
			var hit: Array = []
			for c in tiles:
				if is_lit_candle(c):
					for nb in _grid_neighbors(c):
						var u := unit_at(P, nb)
						if not u.is_empty():
							hit.append(u)
			for u in hit:
				if u["alive"] and phase != "over":
					_damage_unit(u, 1, "boss", 0)
		"plague_row":
			var src := {"uid": 0, "side": E}
			for l in LANES:
				var u := unit_at(P, cell_of(int(boss_intent["row"]), l))
				if not u.is_empty():
					_poison_unit(u, src, false)
		"push":
			for l in LANES:
				var u := unit_at(P, cell_of(3, l))
				if u.is_empty():
					continue
				var to := cell_of(4, l)
				if is_empty_cell(to):
					board[P][u["lane"]] = 0
					var from: int = u["lane"]
					u["lane"] = to
					board[P][to] = u["uid"]
					_ev({"t": "move", "uid": u["uid"], "from": from, "to": to, "forced": true})
					_enter_cell(u)
				else:
					_damage_unit(u, 1, "boss", 0)
				if phase == "over":
					return
	boss_intent = {}

## Elite traits at the start of the enemy turn.
func _elite_start() -> void:
	for u in units_on(E):
		if has_trait(u, "kindle"):
			for nb in _grid_neighbors(u["lane"]):
				if is_empty_cell(nb) and not tiles.has(nb):
					tiles[nb] = {"id": "candle", "lit": true}
					_ev({"t": "candle_lit", "lane": nb, "uid": u["uid"], "side": E})
					break
		if has_trait(u, "brood") and turn % 2 == 0 and int(u.get("eggs", 0)) < 3:
			var behind: int = u["lane"] - LANES
			if behind >= 0 and is_empty_cell(behind):
				u["eggs"] = int(u.get("eggs", 0)) + 1
				_pending.append({"id": "maggot", "side": E, "lane": behind, "from": u["uid"]})
	_flush_spawns([])

func _schedule_wave() -> void:
	var arr: Array = []
	var idx := turn - 1
	if idx < scripted.size():
		for a in scripted[idx]:
			if arr.size() < _max_arrivals():
				arr.append({"id": a["id"], "lane": LANE_MAP[clampi(int(a["lane"]), 0, 3)]})
	elif not pool.is_empty():
		var n := mini(rng.randi_range(1, 2), _max_arrivals())
		var lanes := [0, 1, 2, 3]
		for i in n:
			var k := rng.randi_range(0, lanes.size() - 1)
			var l: int = lanes[k]
			lanes.remove_at(k)
			arr.append({"id": pool[rng.randi_range(0, pool.size() - 1)], "lane": l})
	for a in arr:
		if army == 0:
			break
		var lane := _free_queue_lane(a["lane"])
		if lane < 0:
			continue
		queue.append({"qid": _next_qid, "id": a["id"], "lane": lane})
		_next_qid += 1
		if army > 0:
			army -= 1
	_ev({"t": "queue", "queue": queue.duplicate(true), "turn": turn})

func _free_queue_lane(want: int) -> int:
	var used := {}
	for q in queue:
		used[q["lane"]] = true
	if not used.has(want):
		return want
	for d in range(1, LANES):
		for l in [want - d, want + d]:
			if l >= 0 and l < LANES and not used.has(l):
				return l
	return -1

func end_turn() -> Array:
	_out = []
	if phase != "player":
		return _finish()
	phase = "enemy"
	_ev({"t": "end_turn"})
	_player_attack_phase()
	if phase != "over":
		_enemy_phase()
	if phase != "over":
		_begin_player_turn()
	return _finish()

func _player_attack_phase() -> void:
	for u in attackers(P):
		if phase == "over":
			return
		_attack(u)
	if phase != "over":
		_flush_spawns([])
		_check_army()

## The enemy has no reserves left, the queue is empty and no units remain on the board: you win.
func _check_army() -> void:
	if phase == "over" or army != 0 or not queue.is_empty() or not units_on(E).is_empty():
		return
	_ev({"t": "army_wiped"})
	_end(P)

func _enemy_phase() -> void:
	_ev({"t": "turn_start", "side": E, "turn": turn})
	_tick_poison(E)
	if phase == "over":
		return
	_flood_damage(E)
	if phase == "over":
		return
	_flush_spawns([])
	_elite_start()
	_boss_act()
	if phase == "over":
		return
	_flush_spawns([])
	_advance_enemies()
	_enter_arrivals()
	for u in attackers(E):
		if phase == "over":
			return
		_attack(u)
	if phase == "over":
		return
	_flush_spawns([])
	_check_army()
	if phase == "over":
		return
	if turn >= Defs.MOON_ROUND:
		_ev({"t": "moon", "turn": turn})
		_hit_summoner(P, 1, "moon", 0)

## Enemies advance 1 row (up to the middle row) if the cell ahead is empty. Rows closest to the player go first.
func _advance_enemies() -> void:
	for r in range(MID - 1, -1, -1):
		for l in LANES:
			var c := cell_of(r, l)
			var uid: int = board[E][c]
			if uid == 0:
				continue
			var to := cell_of(r + 1, l)
			if not is_empty_cell(to) or tile_id(to) == "holy_ground":
				continue
			var u: Dictionary = units[uid]
			board[E][c] = 0
			board[E][to] = uid
			u["lane"] = to
			_ev({"t": "advance", "uid": uid, "side": E, "from": c, "to": to})
			_enter_cell(u)
			_web_check_arrival(u)

func _enter_arrivals() -> void:
	var keep: Array = []
	for q in queue:
		var c := cell_of(0, q["lane"])
		if is_empty_cell(c):
			var u := _new_unit(q["id"], E, c, -1, ["", ""], turn)
			_ev({"t": "arrive", "qid": q["qid"], "unit": _snap(u)})
			_enter_cell(u)
			if codex:
				codex.record("creatures", u["id"])
			_web_check_arrival(u)
		else:
			keep.append(q)
			_ev({"t": "arrival_wait", "qid": q["qid"], "id": q["id"], "lane": q["lane"]})
	queue = keep
	_ev({"t": "queue", "queue": queue.duplicate(true), "turn": turn})

## Stun Web is set: the first enemy to become the Spider's nearest opponent in the lane is stunned.
func _web_check_arrival(arr: Dictionary) -> void:
	for m in units_on(P):
		if m["web"] and has_trait(m, "stun_web") and lane_of(m["lane"]) == lane_of(arr["lane"]):
			if arr["alive"] and first_enemy_ahead(P, m["lane"]) == arr:
				_stun(arr, m)
				return

# ------------------------------------------------------------------ combat

func _attack(u: Dictionary) -> void:
	if phase == "over" or not u["alive"]:
		return
	if u["atk"] <= 0:
		return
	var side: int = u["side"]
	var opp := 1 - side
	if u["stun"]:
		u["stun"] = false
		_ev({"t": "attack_skipped", "uid": u["uid"], "lane": u["lane"], "side": side, "why": "stun"})
		return
	var t := first_enemy_ahead(side, u["lane"])
	if not t.is_empty() and absi(row_of(t["lane"]) - row_of(u["lane"])) > RANGE:
		return  # the enemy is out of range
	if t.is_empty():
		# Soft wall: a tile nobody stands on stops the attack and takes the damage (both sides)
		var w := wall_ahead(side, u["lane"])
		if w >= 0:
			if absi(row_of(w) - row_of(u["lane"])) <= RANGE:
				_ev({"t": "attack", "uid": u["uid"], "lane": u["lane"], "side": side, "target": "tile", "target_uid": 0, "target_cell": w, "support": support_bonus(u)})
				_damage_tile(w, power(u), u["uid"], side)
			elif row_of(u["lane"]) == MID or style_of(u) == "flying":
				_ev({"t": "attack_walled", "uid": u["uid"], "lane": u["lane"], "side": side})
			return
		# Close in: only from the middle row (or Flying) can you reach the summoner
		var at_mid := row_of(u["lane"]) == MID
		if not at_mid and style_of(u) != "flying":
			return
		if not lane_open_ahead(side, u["lane"]):
			_ev({"t": "attack_walled", "uid": u["uid"], "lane": u["lane"], "side": side})
			return
		_ev({"t": "attack", "uid": u["uid"], "lane": u["lane"], "side": side, "target": "summoner", "target_uid": 0, "support": support_bonus(u)})
		var dmg_s: int = power(u) if at_mid else mini(power(u), FLY_SUMMONER_CAP)
		_hit_summoner(opp, dmg_s, "strike", u["uid"])
		if phase == "over":
			return
		_evo_tick(u, "hits")
		_after_damage(u, null, opp)
		return
	var guard := _guard_for(t)
	if not guard.is_empty():
		_ev({"t": "redirect", "uid": guard["uid"], "from_uid": t["uid"], "lane": guard["lane"], "side": guard["side"]})
		t = guard
	_ev({"t": "attack", "uid": u["uid"], "lane": u["lane"], "side": side, "target": "unit", "target_uid": t["uid"], "target_cell": t["lane"], "support": support_bonus(u)})
	_strike(u, t, opp)
	if style_of(u) == "piercing" and phase != "over" and u["alive"]:
		var behind := first_enemy_ahead(side, t["lane"]) if t["alive"] else {}
		if t["alive"] == false:
			# the target died: the cell is empty, keep searching from its old position
			behind = first_enemy_ahead(side, t["lane"])
		if not behind.is_empty() and behind != t:
			_ev({"t": "pierce", "uid": u["uid"], "lane": u["lane"], "side": side, "target_uid": behind["uid"], "target_cell": behind["lane"]})
			_strike(u, behind, opp)

## Guardian: an ally with Guardian on the cell left/right of the target takes the hit instead.
func _guard_for(t: Dictionary) -> Dictionary:
	if has_trait(t, "guardian"):
		return {}
	var c: int = t["lane"]
	for d in [-1, 1]:
		var l: int = lane_of(c) + d
		if l < 0 or l >= LANES:
			continue
		var g := unit_at(t["side"], cell_of(row_of(c), l))
		if not g.is_empty() and g["alive"] and has_trait(g, "guardian"):
			return g
	return {}

func _strike(u: Dictionary, t: Dictionary, opp: int) -> void:
	var tid: int = t["uid"]
	if t["shield"]:
		t["shield"] = false
		_ev({"t": "blocked", "uid": tid, "lane": t["lane"], "side": t["side"], "src": u["uid"]})
		_evo_tick(t, "blocks")
		if has_trait(t, "stone_nest"):
			_pending.append({"id": "rat_pup", "side": t["side"], "lane": t["lane"], "from": tid,
				"slots": ["swarm", ""] if has_trait(t, "brood_swarm") else ["", ""]})
		return
	var atk: int = power(u)
	if has_trait(u, "predator") and t["hp"] < t["max_hp"]:
		atk += 1
	if has_trait(u, "ambush") and (t["stun"] or t["poison"] != null):
		atk += 2
	if tile_id(t["lane"]) == "high_ground":
		atk += 1
	var dmg: int = mini(atk, t["hp"])
	t["hp"] -= dmg
	_ev({"t": "damage", "target": "unit", "uid": tid, "side": t["side"], "lane": t["lane"], "amount": dmg,
		"raw": atk, "hp": t["hp"], "kind": "strike", "src": u["uid"]})
	_after_damage(u, t, opp)
	if dmg > 0:
		_evo_tick(u, "hits")
	if dmg > 0 and has_trait(t, "toxic_skin") and u["alive"]:
		_poison_unit(u, t, false)
	if t["hp"] <= 0:
		_remove(t, "combat")
		_evo_tick(u, "kills")

## After an attack deals damage: lifesteal, poison, contagion.
func _after_damage(u: Dictionary, target, opp: int) -> void:
	if phase == "over":
		return
	var side: int = u["side"]
	if has_trait(u, "lifesteal"):
		_heal(side, 1, u["uid"], "lifesteal")
	var vampiric := has_trait(u, "blood_venom")
	if vampiric or has_trait(u, "venom"):
		if target == null:
			_poison_summoner(opp, u, vampiric)
		elif target["hp"] > 0:
			_poison_unit(target, u, vampiric)
	if has_trait(u, "contagion"):
		# spreads to the enemies on both sides of the target (same row); a hit on the summoner spreads to the front units of the two side lanes
		var spread: Array = []
		if target != null:
			var tc: int = target["lane"]
			for d in [-1, 1]:
				var l: int = lane_of(tc) + d
				if l >= 0 and l < LANES:
					spread.append(unit_at(opp, cell_of(row_of(tc), l)))
		else:
			for d in [-1, 1]:
				var l: int = lane_of(u["lane"]) + d
				if l >= 0 and l < LANES:
					spread.append(front_unit(opp, l))
		for n in spread:
			if not n.is_empty():
				_poison_unit(n, u, vampiric)

func _poison_unit(t: Dictionary, src: Dictionary, vampiric: bool) -> void:
	if not t["alive"]:
		return
	var old = t["poison"]
	var h: bool = vampiric or (old != null and old["vampiric"])
	var s: int = src["uid"] if (vampiric or old == null or not old["vampiric"]) else old["src"]
	t["poison"] = {"turns": 2, "vampiric": h, "src": s, "src_side": src["side"]}
	_ev({"t": "poison", "target": "unit", "uid": t["uid"], "side": t["side"], "lane": t["lane"], "turns": 2, "vampiric": h})

func _poison_summoner(side: int, src: Dictionary, vampiric: bool) -> void:
	var old = summoner_poison[side]
	var h: bool = vampiric or (old != null and old["vampiric"])
	var s: int = src["uid"] if (vampiric or old == null or not old["vampiric"]) else old["src"]
	summoner_poison[side] = {"turns": 2, "vampiric": h, "src": s, "src_side": src["side"]}
	_ev({"t": "poison", "target": "summoner", "uid": 0, "side": side, "lane": -1, "turns": 2, "vampiric": h})

func _tick_poison(side: int) -> void:
	for l in CELLS:
		var u := unit_at(side, l)
		if u.is_empty() or u["poison"] == null:
			continue
		var p: Dictionary = u["poison"]
		u["hp"] -= 1
		_ev({"t": "damage", "target": "unit", "uid": u["uid"], "side": side, "lane": l, "amount": 1, "raw": 1,
			"hp": u["hp"], "kind": "poison", "src": p["src"]})
		_poison_effects(p)
		p["turns"] -= 1
		if p["turns"] <= 0:
			u["poison"] = null
			_ev({"t": "poison_end", "target": "unit", "uid": u["uid"], "side": side})
		if u["hp"] <= 0:
			_remove(u, "poison")
		if phase == "over":
			return
	var sp = summoner_poison[side]
	if sp != null:
		_hit_summoner(side, 1, "poison", sp["src"])
		if phase == "over":
			return
		_poison_effects(sp)
		sp["turns"] -= 1
		if sp["turns"] <= 0:
			summoner_poison[side] = null
			_ev({"t": "poison_end", "target": "summoner", "uid": 0, "side": side})

## Poison dealt damage: Blood Venom heals (even if the source is dead); count evolution progress.
func _poison_effects(p: Dictionary) -> void:
	if p["vampiric"]:
		_heal(p["src_side"], 1, p["src"], "blood_venom")
	var src := unit(p["src"])
	if not src.is_empty() and src["alive"] and p["vampiric"]:
		src["poison_dealt"] = true
		_evo_tick(src, "poison")

## Evolution progress: count `trig` events for creatures carrying the matching mutation.
func _evo_tick(u: Dictionary, trig: String) -> void:
	if u.is_empty() or not u["alive"] or u["side"] != P or u["evolve_ready"]:
		return
	var e := Defs.evo_for(u["id"], u["slots"])
	if e.is_empty() or e["trigger"] != trig:
		return
	u["evo"][trig] = int(u["evo"].get(trig, 0)) + 1
	if u["evo"][trig] >= int(e["count"]):
		u["evolve_ready"] = true
		_ev({"t": "evolve_progress", "uid": u["uid"]})

func _hit_summoner(side: int, amount: int, kind: String, src: int) -> void:
	hp[side] = maxi(0, hp[side] - amount)
	_ev({"t": "damage", "target": "summoner", "uid": 0, "side": side, "lane": -1, "amount": amount, "raw": amount,
		"hp": hp[side], "kind": kind, "src": src})
	_check_end()

func _heal(side: int, n: int, src: int, kind: String) -> void:
	var a := mini(n, max_hp[side] - hp[side])
	if a <= 0 or phase == "over":
		return
	hp[side] += a
	_ev({"t": "heal", "side": side, "amount": a, "hp": hp[side], "src": src, "kind": kind})

func _check_end() -> void:
	if phase == "over":
		return
	if hp[P] <= 0:
		_end(E)
	elif hp[E] <= 0:
		_end(P)

func _end(w: int) -> void:
	phase = "over"
	winner = w
	_ev({"t": "battle_end", "winner": w, "turn": turn})

## Remove a unit from the board (death or sacrifice) and queue the effects it triggers.
func _remove(u: Dictionary, cause: String) -> void:
	board[u["side"]][u["lane"]] = 0
	u["alive"] = false
	if cause == "sacrifice":
		_ev({"t": "sacrifice", "uid": u["uid"], "lane": u["lane"], "side": u["side"], "id": u["id"]})
		if BLOOD_MARKS and u["side"] == P and not marks[u["lane"]]:
			marks[u["lane"]] = true
			_ev({"t": "mark", "lane": u["lane"]})
	else:
		_ev({"t": "death", "uid": u["uid"], "lane": u["lane"], "side": u["side"], "id": u["id"], "cause": cause})
	if has_trait(u, "haunt"):
		var hs: Array = ["lifesteal", ""] if has_trait(u, "hungry_ghost") else ["", ""]
		for i in (3 if has_trait(u, "funeral") else 2):
			_pending.append({"id": "crow_spirit", "side": u["side"], "lane": u["lane"], "from": u["uid"], "slots": hs})
	if cause == "sacrifice" and has_trait(u, "breed"):
		_pending.append({"id": "rat_pup", "side": u["side"], "lane": u["lane"], "from": u["uid"],
			"slots": ["swarm", ""] if has_trait(u, "brood_swarm") else ["", ""]})
	# Grave: dying (not by sacrifice) on this cell leaves a Spirit for its side
	if cause != "sacrifice" and tile_id(u["lane"]) == "grave":
		_pending.append({"id": "crow_spirit", "side": u["side"], "lane": u["lane"], "from": u["uid"]})
	# Fire Soul: leaves a lit Candle
	if has_trait(u, "fire_soul") and tile_id(u["lane"]) != "pillar":
		tiles[u["lane"]] = {"id": "candle", "lit": true}
		_ev({"t": "candle_lit", "lane": u["lane"], "uid": u["uid"], "side": u["side"]})
	# Devour: allies next to the sacrifice get +1 attack
	if cause == "sacrifice":
		for nb in neighbors(u["lane"]):
			var w := unit_at(u["side"], nb)
			if not w.is_empty() and w["alive"] and has_trait(w, "devour"):
				w["atk"] += 1
				_ev({"t": "absorb", "uid": w["uid"], "lane": w["lane"], "side": w["side"], "unit": _snap(w)})
	# Nine Lives: the card returns to hand with -1 max HP (inherited traits are lost, mutations kept)
	if has_trait(u, "nine_lives") and u["side"] == P and u["cid"] >= 0:
		var loss: int = int(u.get("hp_loss", 0)) + 1
		var keep: Array = []
		for s in u["slots"]:
			keep.append(s if (s != "" and Defs.TRAITS.get(s, {}).get("mutation", false)) else "")
		var card := {"cid": u["cid"], "id": u["id"], "slots": keep, "lent": u.get("lent", false), "hp_loss": loss,
			"pacts": (u["pacts"] as Array).duplicate(true), "marked": u.get("marked", false), "buff": u.get("buff", [0, 0])}
		if u.has("base_cost"):
			card["base_cost"] = u["base_cost"]
		card["hp_loss"] = 0
		var full: int = int(Defs.card_stats(card)["hp"])
		card["hp_loss"] = loss
		if full - loss > 0:
			hand.append(card)
			_ev({"t": "return_hand", "uid": u["uid"], "cid": u["cid"], "id": u["id"], "side": P, "lane": u["lane"], "hp_loss": loss})
	# Card cycling (roguelike mode): cards of dead/sacrificed creatures go to the discard pile; mutations, pacts and Marks are kept
	elif draw_mode == "choose" and u["side"] == P and u["cid"] >= 0 and not u.get("lent", false):
		var keep2: Array = []
		for s in u["slots"]:
			keep2.append(s if (s != "" and Defs.TRAITS.get(s, {}).get("mutation", false)) else "")
		var dc := {"cid": u["cid"], "id": u["id"], "slots": keep2, "lent": false,
			"pacts": (u["pacts"] as Array).duplicate(true), "marked": u.get("marked", false), "buff": u.get("buff", [0, 0])}
		if u.has("base_cost"):
			dc["base_cost"] = u["base_cost"]
		discard.append(dc)
	# Corpse Burst: dying (not by sacrifice) deals 1 damage to adjacent enemies
	if cause != "sacrifice" and has_trait(u, "corpse_burst"):
		var opp := 1 - int(u["side"])
		var hits: Array = []
		for nb in neighbors(u["lane"]):
			var t := unit_at(opp, nb)
			if not t.is_empty():
				hits.append(t)
		if not hits.is_empty():
			_ev({"t": "explode", "uid": u["uid"], "lane": u["lane"], "side": u["side"]})
		for t in hits:
			if not t["alive"] or phase == "over":
				continue
			t["hp"] -= 1
			_ev({"t": "damage", "target": "unit", "uid": t["uid"], "side": t["side"], "lane": t["lane"], "amount": 1,
				"raw": 1, "hp": t["hp"], "kind": "corpse_burst", "src": u["uid"]})
			if t["hp"] <= 0:
				_remove(t, "combat")

## Cell for a spawned creature: its old cell if empty, else the nearest empty cell in the side's zone (by cell distance).
func _spawn_lane(side: int, from: int, reserved: Array) -> int:
	if is_empty_cell(from) and not (from in reserved) and not is_lit_candle(from):
		return from
	var best := -1
	var bd := 99
	for r in zone_rows(side):
		for l in LANES:
			var c := cell_of(r, l)
			if not is_empty_cell(c) or c in reserved or is_lit_candle(c):
				continue
			var d: int = absi(row_of(c) - row_of(from)) + absi(lane_of(c) - lane_of(from))
			if d < bd:
				bd = d
				best = c
	return best

func _flush_spawns(reserved: Array) -> void:
	var list := _pending
	_pending = []
	for s in list:
		var l := _spawn_lane(s["side"], s["lane"], reserved)
		if l < 0:
			_ev({"t": "spawn_vanish", "id": s["id"], "side": s["side"], "from_lane": s["lane"], "from": s["from"]})
			continue
		var u := _new_unit(s["id"], s["side"], l, -1, s.get("slots", ["", ""]), turn)
		_ev({"t": "spawn", "unit": _snap(u), "from": s["from"], "from_lane": s["lane"]})
		_enter_cell(u)
		if codex and s["side"] == P:
			codex.record("creatures", u["id"])

func _evolve(u: Dictionary) -> void:
	var evo := Defs.evo_for(u["id"], u["slots"])
	if evo.is_empty():
		u["evolve_ready"] = false
		return
	var from_id: String = u["id"]
	if not u.has("base_cost"):
		u["base_cost"] = int(Defs.CREATURES[from_id]["cost"])
	var nd: Dictionary = Defs.CREATURES[evo["to"]]
	u["id"] = evo["to"]
	var st := Defs.card_stats({"id": evo["to"], "pacts": u["pacts"], "buff": u.get("buff", [0, 0])})
	u["atk"] = st["atk"]
	u["hp"] = st["hp"]
	u["max_hp"] = st["hp"]
	u["innate"] = (nd["innate"] as Array).duplicate()
	u["shield"] = u["shield"] or has_trait(u, "shell_regrowth")
	u["evolve_ready"] = false
	u["pact_pending"] = evo["needs"]
	pending_pacts.append(u["uid"])
	stats["evolutions"] += 1
	stats["evolved_turn"] = turn
	var first := false
	if codex:
		first = codex.record("evolutions", evo["to"])
		codex.record("creatures", evo["to"])
	_ev({"t": "evolve", "uid": u["uid"], "from": from_id, "to": evo["to"], "unit": _snap(u), "first": first})

# ------------------------------------------------------------------ ritual

## Base sacrifice cost (with Blood Price pacts), before Ritual Price conditions.
func card_cost(card: Dictionary) -> int:
	return int(Defs.card_stats(card)["cost"])

## Blood Price: HP the summoner pays to summon.
func card_hp_cost(card: Dictionary) -> int:
	return int(Defs.card_stats(card)["hp_cost"])

## Whether a Ritual Price condition is met by these sacrifices and this cell.
func rite_ok(rite: String, sacs: Array, lane: int) -> bool:
	var su: Array = []
	for s in sacs:
		var x := unit(s)
		if not x.is_empty():
			su.append(x)
	match rite:
		"poisoned":
			for x in su:
				if x["poison"] != null:
					return true
		"same_row":
			if su.is_empty():
				return false
			for x in su:
				if row_of(x["lane"]) != row_of(su[0]["lane"]):
					return false
			return true
		"rat":
			for x in su:
				if x["id"] == "rat" or x["id"] == "rat_pup":
					return true
		"ghost":
			for x in su:
				if x["id"] == "crow_spirit":
					return true
		"pack":
			for x in su:
				if has_trait(x, "swarm"):
					return true
		"alone":
			if lane < 0:
				return false
			for nb in neighbors(lane):
				var w: int = board[P][nb]
				if w != 0 and not (w in sacs):
					return false
			return true
		"candle":
			if lane < 0:
				return false
			for nb in neighbors(lane):
				if is_lit_candle(nb):
					return true
	return false

## The card's Ritual conditions (one per ritual pact).
func card_rites(card: Dictionary) -> Array:
	var out: Array = []
	for p in card.get("pacts", []):
		if p["kind"] == "ritual":
			out.append(String(p.get("rite", Defs.MUTATIONS.get(p.get("for", ""), {}).get("rite", ""))))
	return out

## Real sacrifice cost for this set of sacrifices + cell (lane -1 = no cell chosen yet): +2 per unmet condition.
func ritual_cost(card: Dictionary, sacs: Array, lane: int) -> int:
	var n := card_cost(card)
	for r in card_rites(card):
		if not rite_ok(r, sacs, lane):
			n += 2
	return n

## Blood a sacrifice gives: 1, +1 standing on an Altar, +1 with Devoted.
func sac_value(uid: int) -> int:
	var u := unit(uid)
	if u.is_empty():
		return 0
	var v := 1
	if tile_id(u["lane"]) == "altar":
		v += 1
	if has_trait(u, "devoted"):
		v += 1
	return v

func blood_of(sacs: Array) -> int:
	var n := 0
	for s in sacs:
		n += sac_value(s)
	return n

## Traits that can be passed from the (chosen) sacrifices to this card.
func transfer_options(card: Dictionary, sac_uids: Array) -> Array:
	var have := _card_traits(card)
	var out: Array = []
	for uid in sac_uids:
		var d := unit(uid)
		if d.is_empty():
			continue
		var def: Dictionary = Defs.CREATURES[d["id"]]
		if not (def["marked"] or d.get("marked", false) or int(d.get("temp_mark", -1)) == turn):
			continue
		# only INNATE traits of the source unit, never inherited ones
		for t in def["innate"]:
			if t in d["innate"] and not (t in have) and not (t in out):
				out.append(t)
	return out

func _card_traits(card: Dictionary) -> Array:
	var have: Array = []
	if Defs.is_spell(card["id"]):
		return have
	for t in Defs.CREATURES[card["id"]]["innate"]:
		have.append(t)
	for t in card["slots"]:
		if t != "":
			have.append(t)
	return have

## Describes what happens if `trait_id` is passed to the card.
## plain_slot: empty slot to use (>=0), or -1 if a slot must be chosen for replacement (or cancel).
## mutation: whether a mutation happens; mut_slot: slot the mutation takes (>=0 automatic) or -1 if a slot must be chosen.
## mut_id: the mutation to check ("" = first match). mut_options: every matching mutation. A creature carries only 1 mutation.
func transfer_plan(card: Dictionary, trait_id: String, mut_id: String = "") -> Dictionary:
	var have := _card_traits(card)
	var slots: Array = card["slots"]
	var plan := {"trait": trait_id, "mutation": false, "mut_slot": -1, "plain_slot": -1, "consumed": [], "partner": "",
		"mut_id": "", "mut_options": []}
	for i in 2:
		if slots[i] == "":
			plan["plain_slot"] = i
			break
	for s in slots:
		if s != "" and Defs.TRAITS.get(s, {}).get("mutation", false):
			return plan
	for m in Defs.MUTATIONS:
		var pair: Array = Defs.MUTATIONS[m]["pair"]
		if trait_id in pair:
			var partner: String = pair[1] if trait_id == pair[0] else pair[0]
			if partner in have:
				plan["mut_options"].append(m)
	if plan["mut_options"].is_empty():
		return plan
	var pick: String = mut_id if mut_id in plan["mut_options"] else plan["mut_options"][0]
	var pr: Array = Defs.MUTATIONS[pick]["pair"]
	var partner2: String = pr[1] if trait_id == pr[0] else pr[0]
	plan["mutation"] = true
	plan["mut_id"] = pick
	plan["partner"] = partner2
	var ps := slots.find(partner2)
	if ps >= 0:
		plan["mut_slot"] = ps
		plan["consumed"] = [partner2, trait_id]
	else:
		plan["mut_slot"] = plan["plain_slot"]
		plan["consumed"] = [trait_id]
	return plan

## Valid cells for the card: an empty cell in your zone (rows 3-4) or one just freed by a sacrifice,
## and every sacrifice must stand on that cell or next to it.
func valid_lanes(sac_uids: Array) -> Array:
	var out: Array = []
	for r in zone_rows(P):
		for l in LANES:
			var c := cell_of(r, l)
			var uid: int = board[P][c]
			if not (is_empty_cell(c) or (uid != 0 and uid in sac_uids)):
				continue
			var ok := true
			for s in sac_uids:
				var su := unit(s)
				if su.is_empty() or not (su["lane"] == c or su["lane"] in neighbors(c)):
					ok = false
					break
			if ok:
				out.append(c)
	return out

## Is there any cell with enough adjacent sacrifices for a card costing cost.
func _has_ritual_spot(cost: int) -> bool:
	for r in zone_rows(P):
		for l in LANES:
			var c := cell_of(r, l)
			var own: int = board[P][c]
			if own == 0 and not is_empty_cell(c):
				continue
			var n := sac_value(own) if own != 0 else 0
			for nb in neighbors(c):
				if board[P][nb] != 0:
					n += sac_value(board[P][nb])
			if cost == 0 and own == 0:
				return true
			if cost > 0 and n >= cost:
				return true
	return false

func can_play_card(cid: int) -> Dictionary:
	if phase != "player":
		return {"ok": false, "reason": "Chưa đến lượt bạn."}
	var c := find_card(cid)
	if c.is_empty():
		return {"ok": false, "reason": "Thẻ này không ở trên tay."}
	if is_spell_card(c):
		return can_cast(c)
	var cost := card_cost(c)
	var hc := card_hp_cost(c)
	if hc > 0 and hp[P] <= hc:
		return {"ok": false, "reason": "Huyết Giá %d ♥: cần nhiều hơn %d máu Triệu Hồi Sư (đang có %d)." % [hc, hc, hp[P]]}
	var elig := blood_of(eligible_sacrifices())
	if cost > elig:
		return {"ok": false, "reason": "Cần %d máu hiến tế, sinh vật của bạn chỉ cho %d." % [cost, elig]}
	if cost == 0 and valid_lanes([]).is_empty():
		return {"ok": false, "reason": "Không còn ô trống ở hàng của bạn."}
	if cost > 0 and not _has_ritual_spot(cost):
		return {"ok": false, "reason": "Không có ô nào có đủ %d vật hiến tế đứng kề." % cost}
	return {"ok": true, "reason": ""}

func validate_play(cid: int, lane: int, sacs: Array, transfer: Dictionary) -> String:
	if phase != "player":
		return "Chưa đến lượt bạn."
	var c := find_card(cid)
	if c.is_empty():
		return "Thẻ này không ở trên tay."
	if is_spell_card(c):
		return "Đây là thẻ phép."
	var hc := card_hp_cost(c)
	if hc > 0 and hp[P] <= hc:
		return "Không đủ máu Triệu Hồi Sư cho Huyết Giá %d ♥." % hc
	var blood := blood_of(sacs)
	var need := ritual_cost(c, sacs, lane)
	if blood < need:
		if need > card_cost(c):
			return "Cần %d máu hiến tế (đang có %d; thiếu điều kiện Nghi Lễ nên +2)." % [need, blood]
		return "Cần %d máu hiến tế (đang có %d)." % [need, blood]
	for s in sacs:
		var rest: Array = sacs.duplicate()
		rest.erase(s)
		if blood - sac_value(s) >= ritual_cost(c, rest, lane):
			return "Thừa vật hiến tế: bỏ bớt một vật vẫn đủ máu." if card_cost(c) > 0 or not card_rites(c).is_empty() else "Thẻ này không cần hiến tế."
	var seen := {}
	for uid in sacs:
		if seen.has(uid):
			return "Vật hiến tế bị chọn trùng."
		seen[uid] = true
		var u := unit(uid)
		if u.is_empty() or not is_eligible(u):
			return "Vật hiến tế không hợp lệ: phải là sinh vật còn sống của bạn."
	if lane < 0 or lane >= CELLS:
		return "Ô không hợp lệ."
	if not (lane in valid_lanes(sacs)):
		if not (row_of(lane) in zone_rows(P)):
			return "Chỉ triệu hồi vào hai hàng của bạn."
		return "Vật hiến tế phải đứng ở ô này hoặc kề nó, và ô phải trống."
	if not transfer.is_empty():
		var opts := transfer_options(c, sacs)
		var t: String = transfer.get("trait", "")
		if not (t in opts):
			return "Không thể truyền đặc tính này."
		var plan := transfer_plan(c, t, String(transfer.get("mut", "")))
		var mutate: bool = transfer.get("mutate", false)
		var slot: int = int(transfer.get("slot", -1))
		if mutate and not plan["mutation"]:
			return "Không có đột biến cho cặp này."
		var pk: String = transfer.get("pact", "")
		if mutate and pk != "" and not Defs.PACTS.has(pk):
			return "Khế ước không hợp lệ."
		if mutate:
			if plan["mut_slot"] < 0 and not (slot == 0 or slot == 1):
				return "Cần chọn ô để thay thế."
		else:
			if plan["plain_slot"] < 0 and not (slot == 0 or slot == 1):
				return "Cả hai ô đã đầy: chọn ô để thay thế."
	return ""

## transfer: {} (no transfer) or {"trait": id, "mutate": bool, "slot": int}.
func play_card(cid: int, lane: int, sacs: Array, transfer: Dictionary = {}) -> Dictionary:
	var reason := validate_play(cid, lane, sacs, transfer)
	if reason != "":
		return {"ok": false, "reason": reason, "events": []}
	_out = []
	var c := find_card(cid)
	hand.erase(c)
	_ev({"t": "play", "cid": cid, "id": c["id"], "lane": lane})
	var hc := card_hp_cost(c)
	if hc > 0:
		hp[P] -= hc
		_ev({"t": "damage", "target": "summoner", "uid": 0, "side": P, "lane": -1, "amount": hc, "raw": hc,
			"hp": hp[P], "kind": "blood_price", "src": 0})
	var blood := blood_of(sacs)
	for uid in sacs:
		_remove(units[uid], "sacrifice")
	if sacs.size() > 0:
		_ev({"t": "blood", "n": blood})
	_flush_spawns([lane])
	var u := _new_unit(c["id"], P, lane, cid, c["slots"], turn)
	if c.get("lent", false):
		u["lent"] = true
	# per-card stats: Flesh Price pacts, Campfire upgrades, lives lost (Nine Lives)
	var st := Defs.card_stats(c)
	u["atk"] = st["atk"]
	u["hp"] = st["hp"]
	u["max_hp"] = st["hp"]
	u["hp_loss"] = int(c.get("hp_loss", 0))
	u["pacts"] = (c.get("pacts", []) as Array).duplicate(true)
	u["marked"] = bool(c.get("marked", false))
	u["buff"] = c.get("buff", [0, 0])
	if c.has("base_cost"):
		u["base_cost"] = c["base_cost"]
	_ev({"t": "summon", "unit": _snap(u), "sacs": sacs.size()})
	if codex:
		codex.record("creatures", u["id"])
	_enter_cell(u)
	if u["alive"]:
		if not transfer.is_empty():
			_apply_transfer(u, c, transfer)
		_on_enter(u)
	_flush_spawns([])
	return {"ok": true, "reason": "", "events": _finish()}

## Valid cells for the card with the chosen sacrifices (enough blood including Ritual conditions, none extra).
func lanes_for(cid: int, sacs: Array) -> Array:
	var out: Array = []
	for c in valid_lanes(sacs):
		if validate_play(cid, c, sacs, {}) == "":
			out.append(c)
	return out

## Largest sacrifice cost that could be needed (every Ritual condition unmet).
func max_cost(card: Dictionary) -> int:
	return card_cost(card) + 2 * card_rites(card).size()

func _add_pact(u: Dictionary, kind: String, mut: String) -> void:
	if not Defs.PACTS.has(kind):
		return
	u["pacts"].append({"kind": kind, "for": mut, "rite": Defs.MUTATIONS.get(mut, {}).get("rite", "")})
	if kind == "flesh":
		u["atk"] = maxi(0, u["atk"] - 1)
		u["max_hp"] = maxi(1, u["max_hp"] - 1)
		u["hp"] = mini(u["hp"], u["max_hp"])
	_ev({"t": "pact", "uid": u["uid"], "kind": kind, "for": mut, "lane": u["lane"], "side": u["side"], "unit": _snap(u)})

## Choose a pact for a creature that just evolved (pending_pacts).
func choose_pact(uid: int, kind: String) -> Dictionary:
	if not (uid in pending_pacts) or not Defs.PACTS.has(kind):
		return {"ok": false, "reason": "Không có khế ước nào đang chờ.", "events": []}
	_out = []
	pending_pacts.erase(uid)
	var u := unit(uid)
	if not u.is_empty():
		_add_pact(u, kind, String(u.get("pact_pending", "")))
		u.erase("pact_pending")
	return {"ok": true, "reason": "", "events": _finish()}

func _apply_transfer(u: Dictionary, card: Dictionary, tr: Dictionary) -> void:
	var t: String = tr["trait"]
	var plan := transfer_plan(card, t, String(tr.get("mut", "")))
	var slot: int = int(tr.get("slot", -1))
	if tr.get("mutate", false) and plan["mutation"]:
		var mid: String = plan["mut_id"]
		var target: int = plan["mut_slot"] if plan["mut_slot"] >= 0 else slot
		var consumed: Array = plan["consumed"].duplicate()
		var replaced: String = u["slots"][target]
		u["slots"][target] = mid
		# the pair's remaining inherited member (if in another slot) is consumed too
		for i in 2:
			if i != target and u["slots"][i] == plan["partner"] and plan["partner"] in consumed:
				u["slots"][i] = ""
		if has_trait(u, "hard_shell"):
			u["shield"] = true
		var first := false
		if codex:
			first = codex.record("mutations", mid)
		stats["mutations"] += 1
		_ev({"t": "transfer", "uid": u["uid"], "trait": t, "slot": target})
		_ev({"t": "mutation", "uid": u["uid"], "id": mid, "slot": target, "consumed": consumed,
			"replaced": replaced, "first": first, "unit": _snap(u)})
		var pk: String = tr.get("pact", "")
		if pk != "":
			_add_pact(u, pk, mid)
		return
	var target2: int = plan["plain_slot"] if plan["plain_slot"] >= 0 else slot
	var old: String = u["slots"][target2]
	u["slots"][target2] = t
	if t == "hard_shell":
		u["shield"] = true
	if codex:
		codex.record("traits", t)
	_ev({"t": "transfer", "uid": u["uid"], "trait": t, "slot": target2, "replaced": old, "unit": _snap(u)})

## Every time a creature enters a cell (summon, spawn, move, advance, arrival): Blood Mark, Candle snuffed.
func _enter_cell(u: Dictionary) -> void:
	_feed(u)
	if is_lit_candle(u["lane"]):
		tiles[u["lane"]]["lit"] = false
		_ev({"t": "candle_out", "lane": u["lane"], "uid": u["uid"], "side": u["side"]})
	if tile_id(u["lane"]) == "thorns" and u["alive"]:
		_damage_unit(u, 1, "thorns", 0)

## Your creature steps onto a Blood Mark: absorbs it, +1 max HP permanently.
func _feed(u: Dictionary) -> void:
	if u["side"] != P or not marks[u["lane"]]:
		return
	marks[u["lane"]] = false
	if MARK_GIVES == "hp":
		u["hp"] += 1
		u["max_hp"] += 1
	else:
		u["atk"] += 1
	_ev({"t": "blood_feed", "uid": u["uid"], "lane": u["lane"], "unit": _snap(u)})

## Support: +1 when an ally stands right behind in the same lane.
func support_bonus(u: Dictionary) -> int:
	if not SUPPORT or tile_id(u["lane"]) == "high_ground":
		return 0
	var r: int = row_of(u["lane"]) - fwd(u["side"])
	if r < 0 or r >= ROWS:
		return 0
	var b: int = board[u["side"]][cell_of(r, lane_of(u["lane"]))]
	if b == 0:
		return 0
	return 2 if has_trait(units[b], "root_antlers") else 1

## Candle: +1 attack per lit Candle on an adjacent cell (Moth: +2).
func candle_bonus(u: Dictionary) -> int:
	var n := 0
	for nb in neighbors(u["lane"]):
		if is_lit_candle(nb):
			n += 2 if has_trait(u, "moth") else 1
	return n

## Swarm: +1 per adjacent ally that also has Swarm.
func pack_bonus(u: Dictionary) -> int:
	if not has_trait(u, "swarm"):
		return 0
	var n := 0
	for nb in neighbors(u["lane"]):
		var w := unit_at(u["side"], nb)
		if not w.is_empty() and has_trait(w, "swarm"):
			n += 1
	return n

## Total attack bonus on top of the base stat (for display).
func bonus(u: Dictionary) -> int:
	return support_bonus(u) + candle_bonus(u) + pack_bonus(u)

func power(u: Dictionary) -> int:
	return u["atk"] + bonus(u)

func _on_enter(u: Dictionary) -> void:
	if has_trait(u, "stun_web"):
		_arm_web(u)
	if has_trait(u, "spider_nest"):
		for i in 2:
			_pending.append({"id": "spiderling", "side": u["side"], "lane": u["lane"], "from": u["uid"]})

## Stun Web: stun the opposing enemy at once, or set a web for the next one to arrive.
func _arm_web(u: Dictionary) -> void:
	var opp := first_enemy_ahead(u["side"], u["lane"])
	if not opp.is_empty():
		_stun(opp, u)
	else:
		u["web"] = true
		_ev({"t": "web_set", "uid": u["uid"], "lane": u["lane"]})

func _stun(t: Dictionary, by: Dictionary) -> void:
	t["stun"] = true
	by["web"] = false
	by["web_used"] = turn
	_ev({"t": "stun", "uid": t["uid"], "by": by["uid"], "lane": t["lane"], "side": t["side"]})
	if has_trait(by, "venom_web"):
		_poison_unit(t, by, false)
	_evo_tick(by, "stuns")

# ------------------------------------------------------------------ spell cards

func spell_def(card: Dictionary) -> Dictionary:
	return Defs.SPELLS.get(card["id"], {})

## Valid target cells for the next pick (picked = cells already chosen).
func spell_targets(card: Dictionary, picked: Array) -> Array:
	var sd := spell_def(card)
	var kind: String = sd.get("target", "none")
	var need: int = Defs.SPELL_TARGETS.get(kind, 0)
	var out: Array = []
	if picked.size() >= need:
		return out
	for c in CELLS:
		if c in picked:
			continue
		var r := row_of(c)
		match kind:
			"empty", "two_empty":
				if r >= 1 and is_empty_cell(c) and not tiles.has(c):
					if kind == "two_empty" and (r < MID or (not picked.is_empty() and lane_of(c) == lane_of(picked[0]))):
						continue
					out.append(c)
			"own_cell":
				if r in zone_rows(P) and not marks[c] and tile_id(c) != "pillar":
					out.append(c)
			"enemy":
				if board[E][c] != 0:
					out.append(c)
			"own_unit", "two_own":
				if board[P][c] != 0:
					out.append(c)
			"mid":
				if r == MID and board[E][c] == 0 and tile_id(c) != "pillar":
					out.append(c)
	return out

func can_cast(card: Dictionary) -> Dictionary:
	var sd := spell_def(card)
	var hc := card_hp_cost(card)
	if hc > 0 and hp[P] <= hc:
		return {"ok": false, "reason": "Cần nhiều hơn %d máu Triệu Hồi Sư." % hc}
	var cost := card_cost(card)
	if cost > blood_of(eligible_sacrifices()):
		return {"ok": false, "reason": "Cần %d máu hiến tế." % cost}
	var need: int = Defs.SPELL_TARGETS.get(sd.get("target", "none"), 0)
	if need > 0 and spell_targets(card, []).is_empty():
		return {"ok": false, "reason": "Không có mục tiêu hợp lệ."}
	if need == 2:
		var ok := false
		for a in spell_targets(card, []):
			if not spell_targets(card, [a]).is_empty():
				ok = true
				break
		if not ok:
			return {"ok": false, "reason": "Cần hai mục tiêu hợp lệ."}
	return {"ok": true, "reason": ""}

func validate_cast(cid: int, targets: Array, sacs: Array) -> String:
	if phase != "player":
		return "Chưa đến lượt bạn."
	var c := find_card(cid)
	if c.is_empty() or not is_spell_card(c):
		return "Không phải thẻ phép trên tay."
	var r := can_cast(c)
	if not r["ok"]:
		return r["reason"]
	var sd := spell_def(c)
	var need: int = Defs.SPELL_TARGETS.get(sd.get("target", "none"), 0)
	if targets.size() != need:
		return "Cần chọn %d mục tiêu." % need
	var picked: Array = []
	for t in targets:
		if not (t in spell_targets(c, picked)):
			return "Mục tiêu không hợp lệ."
		picked.append(t)
	var cost := card_cost(c)
	var blood := blood_of(sacs)
	if blood < cost:
		return "Cần %d máu hiến tế (đang có %d)." % [cost, blood]
	for s in sacs:
		if blood - sac_value(s) >= cost:
			return "Thừa vật hiến tế."
		var u := unit(s)
		if u.is_empty() or not is_eligible(u):
			return "Vật hiến tế không hợp lệ."
		if u["lane"] in targets:
			return "Mục tiêu không thể đồng thời là vật hiến tế."
		# tile spells: sacrifices must stand on or next to the first target cell; creature-targeted spells accept sacrifices anywhere
		if not targets.is_empty() and sd.get("target", "") in ["empty", "own_cell", "mid", "two_empty"]:
			var t0: int = targets[0]
			if not (u["lane"] == t0 or u["lane"] in neighbors(t0)):
				return "Vật hiến tế phải đứng ở ô mục tiêu hoặc kề nó."
	return ""

func cast_spell(cid: int, targets: Array, sacs: Array = []) -> Dictionary:
	var reason := validate_cast(cid, targets, sacs)
	if reason != "":
		return {"ok": false, "reason": reason, "events": []}
	_out = []
	var c := find_card(cid)
	hand.erase(c)
	discard.append(c)
	_ev({"t": "cast", "cid": cid, "id": c["id"], "targets": targets.duplicate()})
	var hc := card_hp_cost(c)
	if hc > 0:
		hp[P] -= hc
		_ev({"t": "damage", "target": "summoner", "uid": 0, "side": P, "lane": -1, "amount": hc, "raw": hc,
			"hp": hp[P], "kind": "blood_price", "src": 0})
	for uid in sacs:
		_remove(units[uid], "sacrifice")
	if not sacs.is_empty():
		_ev({"t": "blood", "n": blood_of(sacs)})
	match c["id"]:
		"light_candle":
			_place_tile(targets[0], "candle", -1)
		"blood_offering":
			marks[targets[0]] = true
			_ev({"t": "mark", "lane": targets[0]})
			var w := unit_at(P, targets[0])
			if not w.is_empty():
				_feed(w)
		"minor_curse":
			var t := unit_at(E, targets[0])
			if not t.is_empty():
				_poison_unit(t, {"uid": 0, "side": P}, false)
		"body_swap":
			var a := unit_at(P, targets[0])
			var b := unit_at(P, targets[1])
			if not a.is_empty() and not b.is_empty():
				board[P][targets[0]] = b["uid"]
				board[P][targets[1]] = a["uid"]
				a["lane"] = targets[1]
				b["lane"] = targets[0]
				_ev({"t": "swap", "a": a["uid"], "b": b["uid"], "ca": targets[1], "cb": targets[0], "ua": _snap(a), "ub": _snap(b)})
				_enter_cell(a)
				if b["alive"]:
					_enter_cell(b)
		"salt_ground":
			_place_tile(targets[0], "holy_ground", 3)
		"dig_grave":
			_place_tile(targets[0], "grave", 3)
		"raise_pillar":
			_place_tile(targets[0], "pillar", -1)
		"fleeting_mark":
			var k := unit_at(P, targets[0])
			if not k.is_empty():
				k["temp_mark"] = turn
				_ev({"t": "temp_mark", "uid": k["uid"], "lane": k["lane"], "side": P})
		"link_roots":
			_make_pair(targets[0], targets[1], 3)
			_ev({"t": "tile_new", "lane": targets[0], "id": "root_link", "tile": tiles[targets[0]].duplicate()})
			_ev({"t": "tile_new", "lane": targets[1], "id": "root_link", "tile": tiles[targets[1]].duplicate()})
		"bell_toll":
			for l in LANES:
				var e := unit_at(E, cell_of(MID, l))
				if not e.is_empty():
					e["stun"] = true
					_ev({"t": "stun", "uid": e["uid"], "by": 0, "lane": e["lane"], "side": E})
	_flush_spawns([])
	_check_end()
	return {"ok": true, "reason": "", "events": _finish()}

func _place_tile(c: int, id: String, ttl: int) -> void:
	tiles[c] = {"id": id, "lit": true}
	if ttl > 0:
		tiles[c]["ttl"] = ttl
	_ev({"t": "tile_new", "lane": c, "id": id, "tile": tiles[c].duplicate()})

# ------------------------------------------------------------------ movement

func can_move(uid: int) -> Dictionary:
	if phase != "player":
		return {"ok": false, "reason": "Chưa đến lượt bạn."}
	var u := unit(uid)
	if u.is_empty() or u["side"] != P or not u["alive"]:
		return {"ok": false, "reason": "Không thể di chuyển sinh vật này."}
	if has_trait(u, "burrow"):
		if u["dug"] == turn:
			return {"ok": false, "reason": "Đào Hang: đã đi lượt này."}
	elif moved:
		return {"ok": false, "reason": "Mỗi lượt chỉ được di chuyển một sinh vật."}
	if u["born"] == turn and u["cid"] >= 0:
		return {"ok": false, "reason": "Sinh vật vừa triệu hồi chưa di chuyển được lượt này."}
	if move_targets(uid).is_empty():
		return {"ok": false, "reason": "Không có ô kề trống (hàng giữa hoặc hàng của bạn)."}
	return {"ok": true, "reason": ""}

func move_targets(uid: int) -> Array:
	var u := unit(uid)
	var out: Array = []
	if u.is_empty():
		return out
	for c in neighbors(u["lane"]):
		if row_of(c) >= MID and is_empty_cell(c):
			out.append(c)
	if has_trait(u, "burrow"):
		for r in range(MID, ROWS):
			var c := cell_of(r, lane_of(u["lane"]))
			if c != u["lane"] and is_empty_cell(c) and not (c in out):
				out.append(c)
	return out

func move_unit(uid: int, lane: int) -> Dictionary:
	var c := can_move(uid)
	if not c["ok"]:
		return {"ok": false, "reason": c["reason"], "events": []}
	if not (lane in move_targets(uid)):
		return {"ok": false, "reason": "Chỉ được sang ô kề đang trống.", "events": []}
	_out = []
	var u: Dictionary = units[uid]
	board[P][u["lane"]] = 0
	var from: int = u["lane"]
	u["lane"] = lane
	board[P][lane] = uid
	if has_trait(u, "burrow"):
		u["dug"] = turn
	else:
		moved = true
	u["moved_turn"] = turn
	_ev({"t": "move", "uid": uid, "from": from, "to": lane})
	_enter_cell(u)
	return {"ok": true, "reason": "", "events": _finish()}

# ------------------------------------------------------------------ cloning and preview

func clone():
	var c = get_script().new()
	c.rng.seed = rng.seed
	c.rng.state = rng.state
	c.seed_value = seed_value
	c.battle_index = battle_index
	c.enemy_name = enemy_name
	c.hp = hp.duplicate()
	c.max_hp = max_hp.duplicate()
	c.board = board.duplicate(true)
	c.units = units.duplicate(true)
	c.summoner_poison = summoner_poison.duplicate(true)
	c.marks = marks.duplicate()
	c.tiles = tiles.duplicate(true)
	c.discard = discard.duplicate(true)
	c.draw_mode = draw_mode
	c.can_draw = can_draw
	c.acolyte_left = acolyte_left
	c.pending_pacts = pending_pacts.duplicate()
	c.boss = boss.duplicate(true)
	c.boss_intent = boss_intent.duplicate(true)
	c.flood = flood
	c.flood_row = flood_row
	c.flood_warn = flood_warn
	c.roots_grow = roots_grow
	c.root_warn = root_warn
	c.army = army
	c.turn = turn
	c.phase = phase
	c.winner = winner
	c.hand = hand.duplicate(true)
	c.deck = deck.duplicate(true)
	c.queue = queue.duplicate(true)
	c.scripted = scripted
	c.pool = pool
	c.moved = moved
	c.codex = null
	c._next_uid = _next_uid
	c._next_qid = _next_qid
	c._next_token_cid = _next_token_cid
	c._pending = _pending.duplicate(true)
	return c

## Exact forecast (simulated on a copy) of the coming attacks of both sides.
## Returns {lanes:[{mine:{}, theirs:{}, arrival:""}], win, lose, hp_after:[p,e]}
func preview() -> Dictionary:
	var res := {"lanes": [], "win": false, "lose": false, "hp_after": [hp[P], hp[E]]}
	for l in CELLS:
		res["lanes"].append({"mine": {}, "theirs": {}, "arrival": "", "poison_ticks": 0})
	if phase != "player":
		return res
	for q in queue:
		res["lanes"][cell_of(0, q["lane"])]["arrival"] = q["id"]
	var c = clone()
	c._out = []
	c.phase = "enemy"
	c._player_attack_phase()
	if c.phase != "over":
		c._enemy_phase()
	var cur := {}
	for e in c._out:
		match e["t"]:
			"attack":
				cur = {"target": e["target"], "dmg": 0, "kill": false, "blocked": false, "stun": false}
				res["lanes"][e["lane"]]["mine" if e["side"] == P else "theirs"] = cur
			"attack_skipped":
				cur = {"target": "none", "dmg": 0, "kill": false, "blocked": false, "stun": true}
				res["lanes"][e["lane"]]["mine" if e["side"] == P else "theirs"] = cur
			"pierce":
				if not cur.is_empty():
					cur["pierce"] = true
			"blocked":
				if not cur.is_empty():
					cur["blocked"] = true
			"damage":
				if e["kind"] == "strike" and not cur.is_empty():
					cur["dmg"] += e["amount"]
			"tile_damage":
				if not cur.is_empty():
					cur["dmg"] += e["amount"]
			"tile_destroyed":
				if not cur.is_empty():
					cur["kill"] = true
			"death":
				if e["cause"] == "combat" and not cur.is_empty():
					cur["kill"] = true
	res["win"] = c.phase == "over" and c.winner == P
	res["lose"] = c.phase == "over" and c.winner == E
	res["hp_after"] = [c.hp[P], c.hp[E]]
	return res

# ------------------------------------------------------------------ descriptions

## Evolution progress for the tooltip.
func evolution_progress(u: Dictionary) -> String:
	var opts: Array = []
	for e in Defs.EVO:
		if e["from"] == u["id"]:
			opts.append(e)
	if opts.is_empty():
		return ""
	var ev := Defs.evo_for(u["id"], u["slots"])
	if ev.is_empty():
		var names: Array = []
		for o in opts:
			names.append("%s → %s" % [Defs.tname(o["needs"]), Defs.cname(o["to"])])
		return "Tiến hoá: cần đột biến (%s)." % ", ".join(names)
	if u["evolve_ready"]:
		return "Tiến hoá thành %s ở đầu lượt tới." % Defs.cname(ev["to"])
	var done: int = int(u["evo"].get(ev["trigger"], 0))
	return "Tiến hoá thành %s: %s (%d/%d)." % [Defs.cname(ev["to"]),
		Defs.EVO_TRIGGER_TEXT[ev["trigger"]] % ev["count"], done, ev["count"]]
