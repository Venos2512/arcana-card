extends RefCounted
## Scenario builders for tests.
const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle.gd")
const Codex = preload("res://core/codex.gd")
const RunState = preload("res://core/run_state.gd")

const TMP := "user://test_codex.json"

static func battle(opts: Dictionary = {}) -> Battle:
	var b := Battle.new()
	var p := {"seed": 7, "start_units": [], "hand": [], "deck": [], "shuffle": false, "scripted": [], "pool": []}
	for k in opts:
		p[k] = opts[k]
	b.setup(p)
	b.start()
	return b

static func codex() -> Codex:
	var c := Codex.new(TMP)
	c.reset_for_tests()
	return c

static func card(b: Battle, id: String, slots: Array = ["", ""]) -> Dictionary:
	return b.debug_card(id, slots)

static func lane_id(b: Battle, side: int, lane: int) -> String:
	var u := b.unit_at(side, lane)
	return "" if u.is_empty() else u["id"]

static func count_ev(evs: Array, t: String) -> int:
	var n := 0
	for e in evs:
		if e["t"] == t:
			n += 1
	return n

static func find_ev(evs: Array, t: String) -> Dictionary:
	for e in evs:
		if e["t"] == t:
			return e
	return {}

static func units_alive(b: Battle, side: int) -> int:
	return b.units_on(side).size()
