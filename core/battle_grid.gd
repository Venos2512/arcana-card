extends RefCounted
## Luật trận trên sân 4 làn x 5 hàng. Cùng API với battle.gd, nhưng mọi "lane" của đơn vị/sự kiện
## là CHỈ SỐ Ô 0..19 = hàng*4 + làn. Hàng 0 hậu địch, 1 tiền địch, 2 giữa (chung), 3 tiền bạn, 4 hậu bạn.
## Hàng chờ (queue) vẫn dùng làn 0..3.
##
## Khác bản 4 làn:
## - Hiến tế phải đứng ở ô triệu hồi hoặc kề nó (trên/dưới/trái/phải). Chỉ triệu hồi vào hàng 3-4.
## - Mỗi làn chỉ sinh vật ĐỨNG ĐẦU của mỗi phe đánh (trừ kiểu Bay); đòn trúng kẻ địch gần nhất phía trước.
## - Kiểu đánh: Bay (đánh từ bất kỳ hàng nào), Xuyên (trúng thêm kẻ địch ngay sau mục tiêu).
## - Áp sát: làn trống phía trước thì chỉ sinh vật ở HÀNG GIỮA (hoặc kiểu Bay) mới đánh được Triệu Hồi Sư.
## - Địch vào ở hậu trận, mỗi lượt tiến 1 hàng nếu ô trước trống, tối đa tới hàng giữa.
## - Di chuyển (1 lần/lượt): sang ô kề trống trong hàng 2-4. Thẻ vừa triệu hồi chưa đi được lượt đó.
## - Vết Máu: ô có vật hiến tế để lại Vết Máu. Sinh vật của bạn vào ô đó (triệu hồi, sinh ra, di chuyển)
##   hút Vết Máu, +1 máu tối đa vĩnh viễn.
## - Yểm Trợ: sinh vật có đồng minh đứng ngay phía sau (cùng làn) đánh +1. Áp dụng cả hai phe.

const Defs = preload("res://core/defs.gd")
const P := 0
const E := 1
const LANES := 4
const ROWS := 5
const CELLS := 20
const MID := 2
## Kiểu đánh theo loài (mặc định: thẳng).
const STYLE := {"doi": "bay", "qua": "bay", "hon_qua": "bay",
	"ran": "xuyen", "soi_dich": "xuyen"}
const STYLE_NAME := {"bay": "Bay", "xuyen": "Xuyên"}
const STYLE_TEXT := {"bay": "Bay: đánh được từ bất kỳ hàng nào, kể cả khi có quân mình đứng trước.",
	"xuyen": "Xuyên: trúng thêm kẻ địch đứng ngay sau mục tiêu trong cùng làn."}
## Làn của kịch bản (đã là 4 làn).
const LANE_MAP := [0, 1, 2, 3]
## Triệu Hồi Sư địch thêm máu so với bản 4 làn (đánh người khó hơn nhưng địch cũng vào chậm hơn).
static var ENEMY_HP_BONUS := 4
## Bật/tắt hai cơ chế riêng của sân lưới (test cũ tắt để giữ nguyên số liệu).
static var BLOOD_MARKS := true
static var SUPPORT := true
## Vết Máu cho gì: "atk" (+1 tấn công) hoặc "hp" (+1 máu tối đa).
static var MARK_GIVES := "hp"
## Sân địch chứa tới 9 quân nên số quân vào hàng chờ mỗi lượt bị giới hạn (bản 4 làn: 1-2).
## Mỗi lượt tối đa 1 quân (sân địch chứa tới 8 quân, dồn rất nhanh).
## Mỗi DOUBLE_EVERY lượt địch được vào 2 quân (0 = luôn 1).
static var DOUBLE_EVERY := 3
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
var board := [[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]]  # uid theo ô; mỗi ô tối đa 1 phe
var units := {}                             # uid -> Dictionary (giữ cả đơn vị đã chết)
var summoner_poison := [null, null]
var marks := [false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false]  # Vết Máu theo ô (chỉ phe bạn)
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
var stats := {"mutations": 0, "evolutions": 0, "evolved_turn": -1}

var _next_uid := 1
var _next_qid := 1
var _next_tin_cid := 100000
var _pending: Array = []
var _out: Array = []

# ------------------------------------------------------------------ khởi tạo

## params: seed, battle_index, hand, deck, shuffle (true), start_units, scripted, pool, codex, player_hp, enemy_hp
func setup(params: Dictionary) -> void:
	seed_value = int(params.get("seed", 1))
	rng.seed = seed_value
	battle_index = int(params.get("battle_index", 0))
	enemy_name = Defs.ENEMIES.get(battle_index, {"name": "Kẻ Lạ"})["name"]
	codex = params.get("codex", null)
	hp = [int(params.get("player_hp", Defs.PLAYER_HP)), int(params.get("enemy_hp", Defs.ENEMY_HP))]
	hp[E] += ENEMY_HP_BONUS
	max_hp = hp.duplicate()
	hand = _copy_cards(params.get("hand", []))
	deck = _copy_cards(params.get("deck", []))
	if params.get("shuffle", true):
		_shuffle(deck)
	var w: Dictionary = Defs.WAVES.get(battle_index, {"scripted": [], "pool": ["xuong"]})
	scripted = params.get("scripted", w["scripted"])
	pool = params.get("pool", w["pool"])
	var su: Array = params.get("start_units", [{"id": "tin_do", "lane": 1}])
	for s in su:
		_new_unit(s["id"], P, int(s.get("cell", cell_of(4, mini(int(s["lane"]), LANES - 1)))), -1, ["", ""], 0)
	phase = "setup"
	turn = 0

func _copy_cards(cards: Array) -> Array:
	var out: Array = []
	for c in cards:
		out.append({"cid": int(c["cid"]), "id": String(c["id"]),
			"slots": (c.get("slots", ["", ""]) as Array).duplicate(), "lent": bool(c.get("lent", false))})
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
		"units": _all_snaps(), "hand": hand.duplicate(true), "deck_count": deck.size()})
	_begin_player_turn()
	return _finish()

func _finish() -> Array:
	var o := _out
	_out = []
	log.append_array(o)
	return o

func _ev(d: Dictionary) -> void:
	_out.append(d)

# ------------------------------------------------------------------ truy vấn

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
	return c >= 0 and c < CELLS and board[P][c] == 0 and board[E][c] == 0

func neighbors(c: int) -> Array:
	var out: Array = []
	var r := row_of(c)
	var l := lane_of(c)
	if r > 0: out.append(c - LANES)
	if r < ROWS - 1: out.append(c + LANES)
	if l > 0: out.append(c - 1)
	if l < LANES - 1: out.append(c + 1)
	return out

func style_of(u: Dictionary) -> String:
	return STYLE.get(u["id"], "")

## Kẻ địch gần nhất phía trước ô c trong cùng làn (đối với phe side), hoặc {}.
func first_enemy_ahead(side: int, c: int) -> Dictionary:
	var opp := 1 - side
	var r := row_of(c) + fwd(side)
	while r >= 0 and r < ROWS:
		var uid: int = board[opp][cell_of(r, lane_of(c))]
		if uid != 0:
			return units[uid]
		r += fwd(side)
	return {}

## Sinh vật đứng đầu (gần địch nhất) của phe trong làn.
func front_unit(side: int, lane: int) -> Dictionary:
	var rows: Array = range(ROWS) if side == P else range(ROWS - 1, -1, -1)
	for r in rows:
		var uid: int = board[side][cell_of(r, lane)]
		if uid != 0:
			return units[uid]
	return {}

## Thứ tự đánh của một phe: theo làn, trong làn từ trước ra sau. Chỉ quân đứng đầu, hoặc kiểu Bay.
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
			if u == front or style_of(u) == "bay":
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

func has_trait(u: Dictionary, t: String) -> bool:
	return t in u["innate"] or t in u["slots"]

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

# ------------------------------------------------------------------ tạo đơn vị

func _new_unit(id: String, side: int, lane: int, cid: int, slots: Array, born: int) -> Dictionary:
	var d: Dictionary = Defs.CREATURES[id]
	var u := {
		"uid": _next_uid, "id": id, "side": side, "lane": lane,
		"atk": d["atk"], "hp": d["hp"], "max_hp": d["hp"],
		"innate": (d["innate"] as Array).duplicate(), "slots": slots.duplicate(),
		"born": born, "cid": cid, "shield": false, "stun": false, "web": false,
		"poison": null, "poison_dealt": false, "evolve_ready": false, "alive": true,
	}
	u["shield"] = "mai_cung" in u["innate"] or "mai_cung" in u["slots"]
	_next_uid += 1
	units[u["uid"]] = u
	board[side][lane] = u["uid"]
	return u

## Dùng cho test / dựng tình huống.
func debug_place(side: int, lane: int, id: String, opts: Dictionary = {}) -> Dictionary:
	var u := _new_unit(id, side, lane, int(opts.get("cid", -1)), opts.get("slots", ["", ""]), int(opts.get("born", 0)))
	if opts.has("hp"):
		u["hp"] = opts["hp"]
	if opts.has("atk"):
		u["atk"] = opts["atk"]
	if opts.has("max_hp"):
		u["max_hp"] = opts["max_hp"]
	return u

func debug_card(id: String, slots: Array = ["", ""]) -> Dictionary:
	var c := {"cid": _next_tin_cid, "id": id, "slots": slots.duplicate(), "lent": false}
	_next_tin_cid += 1
	hand.append(c)
	return c

# ------------------------------------------------------------------ lượt người chơi

func _begin_player_turn() -> void:
	if phase == "over":
		return
	turn += 1
	phase = "player"
	moved = false
	_ev({"t": "turn_start", "side": P, "turn": turn})
	# hiệu ứng đầu lượt: độc
	_tick_poison(P)
	if phase == "over":
		return
	_flush_spawns([])
	# tiến hoá
	for u in units_on(P):
		if u["evolve_ready"]:
			_evolve(u)
	# rút bài
	if turn >= 2:
		if deck.size() > 0:
			var c: Dictionary = deck.pop_front()
			hand.append(c)
			_ev({"t": "draw", "cid": c["cid"], "id": c["id"], "from": "deck", "slots": c["slots"].duplicate(), "deck_count": deck.size()})
		var tin := {"cid": _next_tin_cid, "id": "tin_do", "slots": ["", ""], "lent": false}
		_next_tin_cid += 1
		hand.append(tin)
		_ev({"t": "draw", "cid": tin["cid"], "id": "tin_do", "from": "free", "slots": ["", ""], "deck_count": deck.size()})
	_schedule_wave()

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
		var lane := _free_queue_lane(a["lane"])
		if lane < 0:
			continue
		queue.append({"qid": _next_qid, "id": a["id"], "lane": lane})
		_next_qid += 1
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

func _enemy_phase() -> void:
	_ev({"t": "turn_start", "side": E, "turn": turn})
	_tick_poison(E)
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
	if turn >= Defs.MOON_ROUND:
		_ev({"t": "moon", "turn": turn})
		_hit_summoner(P, 1, "moon", 0)

## Địch tiến 1 hàng (tới tối đa hàng giữa) nếu ô phía trước trống. Xét từ hàng gần người chơi trước.
func _advance_enemies() -> void:
	for r in range(MID - 1, -1, -1):
		for l in LANES:
			var c := cell_of(r, l)
			var uid: int = board[E][c]
			if uid == 0:
				continue
			var to := cell_of(r + 1, l)
			if not is_empty_cell(to):
				continue
			var u: Dictionary = units[uid]
			board[E][c] = 0
			board[E][to] = uid
			u["lane"] = to
			_ev({"t": "advance", "uid": uid, "side": E, "from": c, "to": to})
			_web_check_arrival(u)

func _enter_arrivals() -> void:
	var keep: Array = []
	for q in queue:
		var c := cell_of(0, q["lane"])
		if is_empty_cell(c):
			var u := _new_unit(q["id"], E, c, -1, ["", ""], turn)
			_ev({"t": "arrive", "qid": q["qid"], "unit": _snap(u)})
			if codex:
				codex.record("creatures", u["id"])
			_web_check_arrival(u)
		else:
			keep.append(q)
			_ev({"t": "arrival_wait", "qid": q["qid"], "id": q["id"], "lane": q["lane"]})
	queue = keep
	_ev({"t": "queue", "queue": queue.duplicate(true), "turn": turn})

## Tơ Choáng đang giăng: kẻ địch đầu tiên trở thành đối thủ gần nhất của Nhện trong làn bị choáng.
func _web_check_arrival(arr: Dictionary) -> void:
	for m in units_on(P):
		if m["web"] and has_trait(m, "to_choang") and lane_of(m["lane"]) == lane_of(arr["lane"]):
			if first_enemy_ahead(P, m["lane"]) == arr:
				m["web"] = false
				arr["stun"] = true
				_ev({"t": "stun", "uid": arr["uid"], "by": m["uid"], "lane": arr["lane"], "side": E})
				return

# ------------------------------------------------------------------ chiến đấu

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
	if t.is_empty():
		# Áp sát: chỉ đứng ở hàng giữa (hoặc kiểu Bay) mới với tới Triệu Hồi Sư
		if row_of(u["lane"]) != MID and style_of(u) != "bay":
			return
		_ev({"t": "attack", "uid": u["uid"], "lane": u["lane"], "side": side, "target": "summoner", "target_uid": 0, "support": support_bonus(u)})
		_hit_summoner(opp, power(u), "strike", u["uid"])
		if phase == "over":
			return
		_after_damage(u, null, opp)
		return
	_ev({"t": "attack", "uid": u["uid"], "lane": u["lane"], "side": side, "target": "unit", "target_uid": t["uid"], "target_cell": t["lane"], "support": support_bonus(u)})
	_strike(u, t, opp)
	if style_of(u) == "xuyen" and phase != "over" and u["alive"]:
		var behind := first_enemy_ahead(side, t["lane"]) if t["alive"] else {}
		if t["alive"] == false:
			# mục tiêu đã chết: ô trống, tìm tiếp từ vị trí cũ của nó
			behind = first_enemy_ahead(side, t["lane"])
		if not behind.is_empty() and behind != t:
			_ev({"t": "pierce", "uid": u["uid"], "lane": u["lane"], "side": side, "target_uid": behind["uid"], "target_cell": behind["lane"]})
			_strike(u, behind, opp)

func _strike(u: Dictionary, t: Dictionary, opp: int) -> void:
	var tid: int = t["uid"]
	if t["shield"]:
		t["shield"] = false
		_ev({"t": "blocked", "uid": tid, "lane": t["lane"], "side": t["side"], "src": u["uid"]})
		return
	var atk: int = power(u)
	if has_trait(u, "san_moi") and t["hp"] < t["max_hp"]:
		atk += 1
	var dmg: int = mini(atk, t["hp"])
	t["hp"] -= dmg
	_ev({"t": "damage", "target": "unit", "uid": tid, "side": t["side"], "lane": t["lane"], "amount": dmg,
		"raw": atk, "hp": t["hp"], "kind": "strike", "src": u["uid"]})
	_after_damage(u, t, opp)
	if t["hp"] <= 0:
		_remove(t, "combat")

## Sau khi đòn đánh gây sát thương: hút máu, độc, lây dịch.
func _after_damage(u: Dictionary, target, opp: int) -> void:
	if phase == "over":
		return
	var side: int = u["side"]
	if has_trait(u, "hut_mau"):
		_heal(side, 1, u["uid"], "hut_mau")
	var huyet := has_trait(u, "huyet_doc")
	if huyet or has_trait(u, "noc_doc"):
		if target == null:
			_poison_summoner(opp, u, huyet)
		elif target["hp"] > 0:
			_poison_unit(target, u, huyet)
	if has_trait(u, "lay_dich"):
		# lây sang kẻ địch đứng hai bên mục tiêu (cùng hàng); đánh thẳng người thì lây kẻ đứng đầu hai làn bên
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
				_poison_unit(n, u, huyet)

func _poison_unit(t: Dictionary, src: Dictionary, huyet: bool) -> void:
	if not t["alive"]:
		return
	var old = t["poison"]
	var h: bool = huyet or (old != null and old["huyet"])
	var s: int = src["uid"] if (huyet or old == null or not old["huyet"]) else old["src"]
	t["poison"] = {"turns": 2, "huyet": h, "src": s, "src_side": src["side"]}
	_ev({"t": "poison", "target": "unit", "uid": t["uid"], "side": t["side"], "lane": t["lane"], "turns": 2, "huyet": h})

func _poison_summoner(side: int, src: Dictionary, huyet: bool) -> void:
	var old = summoner_poison[side]
	var h: bool = huyet or (old != null and old["huyet"])
	var s: int = src["uid"] if (huyet or old == null or not old["huyet"]) else old["src"]
	summoner_poison[side] = {"turns": 2, "huyet": h, "src": s, "src_side": src["side"]}
	_ev({"t": "poison", "target": "summoner", "uid": 0, "side": side, "lane": -1, "turns": 2, "huyet": h})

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

## Độc đã gây sát thương: Huyết Độc hồi máu (kể cả nguồn đã chết); đánh dấu tiến trình tiến hoá.
func _poison_effects(p: Dictionary) -> void:
	if p["huyet"]:
		_heal(p["src_side"], 1, p["src"], "huyet_doc")
	var src := unit(p["src"])
	if not src.is_empty() and src["alive"] and Defs.EVOLUTIONS.has(src["id"]):
		var ev: Dictionary = Defs.EVOLUTIONS[src["id"]]
		if ev["needs"] in src["slots"] and p["huyet"] and not src["poison_dealt"]:
			src["poison_dealt"] = true
			src["evolve_ready"] = true
			_ev({"t": "evolve_progress", "uid": src["uid"]})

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

## Gỡ đơn vị khỏi bàn (chết hoặc hiến tế) và xếp hàng các hiệu ứng sinh ra.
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
	if has_trait(u, "vong_hon"):
		for i in 2:
			_pending.append({"id": "hon_qua", "side": u["side"], "lane": u["lane"], "from": u["uid"]})
	if cause == "sacrifice" and has_trait(u, "sinh_soi"):
		_pending.append({"id": "chuot_con", "side": u["side"], "lane": u["lane"], "from": u["uid"]})

## Ô cho sinh vật sinh ra: ô cũ nếu trống, rồi ô trống gần nhất trong vùng của phe (khoảng cách ô).
func _spawn_lane(side: int, from: int, reserved: Array) -> int:
	if is_empty_cell(from) and not (from in reserved):
		return from
	var best := -1
	var bd := 99
	for r in zone_rows(side):
		for l in LANES:
			var c := cell_of(r, l)
			if not is_empty_cell(c) or c in reserved:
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
		var u := _new_unit(s["id"], s["side"], l, -1, ["", ""], turn)
		_ev({"t": "spawn", "unit": _snap(u), "from": s["from"], "from_lane": s["lane"]})
		_feed(u)
		if codex and s["side"] == P:
			codex.record("creatures", u["id"])

func _evolve(u: Dictionary) -> void:
	var evo: Dictionary = Defs.EVOLUTIONS[u["id"]]
	var from_id: String = u["id"]
	var nd: Dictionary = Defs.CREATURES[evo["to"]]
	u["id"] = evo["to"]
	u["atk"] = nd["atk"]
	u["hp"] = nd["hp"]
	u["max_hp"] = nd["hp"]
	u["innate"] = (nd["innate"] as Array).duplicate()
	u["evolve_ready"] = false
	stats["evolutions"] += 1
	stats["evolved_turn"] = turn
	var first := false
	if codex:
		first = codex.record("evolutions", evo["to"])
		codex.record("creatures", evo["to"])
	_ev({"t": "evolve", "uid": u["uid"], "from": from_id, "to": evo["to"], "unit": _snap(u), "first": first})

# ------------------------------------------------------------------ nghi lễ

func card_cost(card: Dictionary) -> int:
	return int(Defs.CREATURES[card["id"]]["cost"])

## Đặc tính có thể truyền từ các người hiến tế (đã chọn) sang thẻ này.
func transfer_options(card: Dictionary, sac_uids: Array) -> Array:
	var have := _card_traits(card)
	var out: Array = []
	for uid in sac_uids:
		var d := unit(uid)
		if d.is_empty():
			continue
		var def: Dictionary = Defs.CREATURES[d["id"]]
		if not def["marked"]:
			continue
		# chỉ đặc tính BẨM SINH của đơn vị gốc, không bao giờ đặc tính thừa hưởng
		for t in def["innate"]:
			if t in d["innate"] and not (t in have) and not (t in out):
				out.append(t)
	return out

func _card_traits(card: Dictionary) -> Array:
	var have: Array = []
	for t in Defs.CREATURES[card["id"]]["innate"]:
		have.append(t)
	for t in card["slots"]:
		if t != "":
			have.append(t)
	return have

## Mô tả điều gì xảy ra nếu truyền `trait_id` sang thẻ.
## plain_slot: ô trống để đặt (>=0) hoặc -1 nếu phải chọn ô để thay (hoặc huỷ).
## mutation: có đột biến không; mut_slot: ô đột biến chiếm (>=0 tự động) hoặc -1 nếu phải chọn ô thay.
func transfer_plan(card: Dictionary, trait_id: String) -> Dictionary:
	var have := _card_traits(card)
	var slots: Array = card["slots"]
	var plan := {"trait": trait_id, "mutation": false, "mut_slot": -1, "plain_slot": -1, "consumed": [], "partner": ""}
	for i in 2:
		if slots[i] == "":
			plan["plain_slot"] = i
			break
	var pair: Array = Defs.MUTATION_PAIR
	if trait_id in pair and not (Defs.MUTATION_ID in have):
		var partner: String = pair[1] if trait_id == pair[0] else pair[0]
		if partner in have:
			plan["mutation"] = true
			plan["partner"] = partner
			var ps := slots.find(partner)
			if ps >= 0:
				plan["mut_slot"] = ps
				plan["consumed"] = [partner, trait_id]
			else:
				plan["mut_slot"] = plan["plain_slot"]
				plan["consumed"] = [trait_id]
	return plan

## Ô đặt thẻ hợp lệ: ô trong vùng mình (hàng 3-4) trống hoặc vừa giải phóng bởi hiến tế,
## và mọi vật hiến tế phải đứng ở ô đó hoặc kề nó.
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

## Có ô nào đủ vật hiến tế kề bên cho thẻ giá cost không.
func _has_ritual_spot(cost: int) -> bool:
	for r in zone_rows(P):
		for l in LANES:
			var c := cell_of(r, l)
			var own: int = board[P][c]
			if own == 0 and not is_empty_cell(c):
				continue
			var n := 1 if own != 0 else 0
			for nb in neighbors(c):
				if board[P][nb] != 0:
					n += 1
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
	var cost := card_cost(c)
	var elig := eligible_sacrifices().size()
	if cost > elig:
		return {"ok": false, "reason": "Cần %d sinh vật để hiến tế, bạn có %d." % [cost, elig]}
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
	var cost := card_cost(c)
	if sacs.size() != cost:
		return "Cần đúng %d vật hiến tế." % cost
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
		var plan := transfer_plan(c, t)
		var mutate: bool = transfer.get("mutate", false)
		var slot: int = int(transfer.get("slot", -1))
		if mutate and not plan["mutation"]:
			return "Không có đột biến cho cặp này."
		if mutate:
			if plan["mut_slot"] < 0 and not (slot == 0 or slot == 1):
				return "Cần chọn ô để thay thế."
		else:
			if plan["plain_slot"] < 0 and not (slot == 0 or slot == 1):
				return "Cả hai ô đã đầy: chọn ô để thay thế."
	return ""

## transfer: {} (không truyền) hoặc {"trait": id, "mutate": bool, "slot": int}.
func play_card(cid: int, lane: int, sacs: Array, transfer: Dictionary = {}) -> Dictionary:
	var reason := validate_play(cid, lane, sacs, transfer)
	if reason != "":
		return {"ok": false, "reason": reason, "events": []}
	_out = []
	var c := find_card(cid)
	hand.erase(c)
	_ev({"t": "play", "cid": cid, "id": c["id"], "lane": lane})
	for uid in sacs:
		_remove(units[uid], "sacrifice")
	if sacs.size() > 0:
		_ev({"t": "blood", "n": sacs.size()})
	_flush_spawns([lane])
	var u := _new_unit(c["id"], P, lane, cid, c["slots"], turn)
	if c.get("lent", false):
		u["lent"] = true
	_ev({"t": "summon", "unit": _snap(u), "sacs": sacs.size()})
	if codex:
		codex.record("creatures", u["id"])
	_feed(u)
	if not transfer.is_empty():
		_apply_transfer(u, c, transfer)
	_on_enter(u)
	return {"ok": true, "reason": "", "events": _finish()}

func _apply_transfer(u: Dictionary, card: Dictionary, tr: Dictionary) -> void:
	var t: String = tr["trait"]
	var plan := transfer_plan(card, t)
	var slot: int = int(tr.get("slot", -1))
	if tr.get("mutate", false) and plan["mutation"]:
		var target: int = plan["mut_slot"] if plan["mut_slot"] >= 0 else slot
		var consumed: Array = plan["consumed"].duplicate()
		var replaced: String = u["slots"][target]
		u["slots"][target] = Defs.MUTATION_ID
		# thành viên thừa hưởng còn lại của cặp (nếu ở ô khác) cũng bị tiêu thụ
		for i in 2:
			if i != target and u["slots"][i] == plan["partner"] and plan["partner"] in consumed:
				u["slots"][i] = ""
		var first := false
		if codex:
			first = codex.record("mutations", Defs.MUTATION_ID)
		stats["mutations"] += 1
		_ev({"t": "transfer", "uid": u["uid"], "trait": t, "slot": target})
		_ev({"t": "mutation", "uid": u["uid"], "id": Defs.MUTATION_ID, "slot": target, "consumed": consumed,
			"replaced": replaced, "first": first, "unit": _snap(u)})
		return
	var target2: int = plan["plain_slot"] if plan["plain_slot"] >= 0 else slot
	var old: String = u["slots"][target2]
	u["slots"][target2] = t
	if codex:
		codex.record("traits", t)
	_ev({"t": "transfer", "uid": u["uid"], "trait": t, "slot": target2, "replaced": old, "unit": _snap(u)})

## Sinh vật của bạn bước vào ô có Vết Máu: hút nó, +1 máu tối đa vĩnh viễn.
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

## Yểm Trợ: +1 khi có đồng minh đứng ngay phía sau trong cùng làn.
func support_bonus(u: Dictionary) -> int:
	if not SUPPORT:
		return 0
	var r: int = row_of(u["lane"]) - fwd(u["side"])
	if r < 0 or r >= ROWS:
		return 0
	return 1 if board[u["side"]][cell_of(r, lane_of(u["lane"]))] != 0 else 0

func power(u: Dictionary) -> int:
	return u["atk"] + support_bonus(u)

func _on_enter(u: Dictionary) -> void:
	if has_trait(u, "to_choang"):
		var opp := first_enemy_ahead(P, u["lane"])
		if not opp.is_empty():
			opp["stun"] = true
			_ev({"t": "stun", "uid": opp["uid"], "by": u["uid"], "lane": opp["lane"], "side": E})
		else:
			u["web"] = true
			_ev({"t": "web_set", "uid": u["uid"], "lane": u["lane"]})

# ------------------------------------------------------------------ di chuyển

func can_move(uid: int) -> Dictionary:
	if phase != "player":
		return {"ok": false, "reason": "Chưa đến lượt bạn."}
	if moved:
		return {"ok": false, "reason": "Mỗi lượt chỉ được di chuyển một sinh vật."}
	var u := unit(uid)
	if u.is_empty() or u["side"] != P or not u["alive"]:
		return {"ok": false, "reason": "Không thể di chuyển sinh vật này."}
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
	moved = true
	_ev({"t": "move", "uid": uid, "from": from, "to": lane})
	_feed(u)
	return {"ok": true, "reason": "", "events": _finish()}

# ------------------------------------------------------------------ nhân bản và xem trước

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
	c._next_tin_cid = _next_tin_cid
	c._pending = _pending.duplicate(true)
	return c

## Dự báo chính xác (chạy thử trên bản sao) kết quả đòn đánh sắp tới của cả hai phe.
## Trả về {lanes:[{mine:{}, theirs:{}, arrival:""}], win, lose, hp_after:[p,e]}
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
			"death":
				if e["cause"] == "combat" and not cur.is_empty():
					cur["kill"] = true
	res["win"] = c.phase == "over" and c.winner == P
	res["lose"] = c.phase == "over" and c.winner == E
	res["hp_after"] = [c.hp[P], c.hp[E]]
	return res

# ------------------------------------------------------------------ mô tả

## Tiến độ tiến hoá cho tooltip.
func evolution_progress(u: Dictionary) -> String:
	if not Defs.EVOLUTIONS.has(u["id"]):
		return ""
	var evo: Dictionary = Defs.EVOLUTIONS[u["id"]]
	if not (evo["needs"] in u["slots"]):
		return "Tiến hoá: cần đột biến %s." % Defs.tname(evo["needs"])
	if u["evolve_ready"]:
		return "Tiến hoá: sẽ biến đổi ở đầu lượt tới."
	return "Tiến hoá: chờ nọc độc gây sát thương lần đầu (chưa)."
