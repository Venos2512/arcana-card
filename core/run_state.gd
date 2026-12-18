extends RefCounted
## Trạng thái cả ván chơi (hai trận): bộ bài, đặc tính giữ lại, Đồng Cổ, phần thưởng.

const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle.gd")
var battle_script = Battle  # đổi sang battle_grid.gd cho sân 3x5

var seed_value := 1
var rng := RandomNumberGenerator.new()
var deck: Array = []            # thẻ của cả ván: {cid, id, slots, lent}
var coins := 0
var battle_index := 0
var phase := "battle"           # battle | keep | reward | won | lost
var codex = null
var survivors: Array = []       # ứng viên giữ đặc tính
var rewards: Array = []
var lent_ran := false
var kept_note := ""
var _next_cid := 1

func start_run(seed: int, cdx) -> void:
	seed_value = seed
	rng.seed = seed
	codex = cdx
	coins = 0
	battle_index = 0
	phase = "battle"
	survivors = []
	rewards = []
	lent_ran = false
	kept_note = ""
	_next_cid = 1
	deck = []
	for id in ["doi", "soi", "rua", "chuot", "nhen", "qua"]:
		deck.append(_make_card(id))

func _make_card(id: String) -> Dictionary:
	var c := {"cid": _next_cid, "id": id, "slots": ["", ""], "lent": false}
	_next_cid += 1
	return c

func _find(id: String) -> Dictionary:
	for c in deck:
		if c["id"] == id:
			return c
	return {}

## Sau khi cho phép hiến tế ngay sinh vật vừa triệu hồi, máu Triệu Hồi Sư địch tăng để giữ độ khó.
const ENEMY_HP_BY_BATTLE := [10, 10]

func new_battle():
	var b = battle_script.new()
	var hand_cards: Array = []
	var rest: Array = []
	if battle_index == 0:
		for id in ["doi", "soi", "rua"]:
			hand_cards.append(_find(id))
		for c in deck:
			if not (c in hand_cards):
				rest.append(c)
	else:
		# Sói (bản có đặc tính giữ lại nếu có), Rắn, Dơi, Rùa
		var soi := {}
		for c in deck:
			if c["id"] == "soi" and (soi.is_empty() or c["slots"][0] != "" or c["slots"][1] != ""):
				soi = c
		var ran := _find("ran")
		lent_ran = false
		if ran.is_empty():
			ran = {"cid": _next_cid, "id": "ran", "slots": ["", ""], "lent": true}
			_next_cid += 1
			lent_ran = true
		hand_cards = [soi, ran, _find("doi"), _find("rua")]
		for c in deck:
			if not (c in hand_cards):
				rest.append(c)
	b.setup({"seed": seed_value * 7919 + battle_index * 104729 + 13, "battle_index": battle_index,
		"hand": hand_cards, "deck": rest, "codex": codex, "enemy_hp": ENEMY_HP_BY_BATTLE[battle_index]})
	phase = "battle"
	return b

## Gọi khi trận kết thúc. Trả về "keep" (thắng trận 1), "won", hoặc "lost".
func end_battle(b) -> String:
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
		# mọi đặc tính thừa hưởng bị mất; chỉ giữ khi người chơi chọn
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
	var pool: Array = Defs.REWARD_POOL.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	rewards = [{"kind": "card", "id": "ran"}, {"kind": "card", "id": pool[0]}, {"kind": "card", "id": pool[1]}]
	# xáo thứ tự hiển thị để Rắn không luôn ở vị trí đầu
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
