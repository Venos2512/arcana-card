extends Control
## Block-based prototype for tuning gameplay. All rules live in res://core (battle.gd, defs.gd, run_state.gd);
## this file only draws the state as coloured blocks and turns mouse input into rule commands.
##
## Run: open this folder in Godot 4.7. Args: -- --seed=N  (fixed seed)   -- --selftest  (bot plays through the UI, exits 0/1)

const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle_grid.gd")
const RunState = preload("res://core/run_state.gd")
const Bots = preload("res://tests/bots_grid.gd")

const LANES := 4
const ROWS := 5
const CELLS := 20
const CELL := Vector2(206, 69)
const CARD := Vector2(112, 148)
const ROW_NAMES := ["Hậu địch", "Tiền địch", "Giữa", "Tiền bạn", "Hậu bạn"]
## Landscape 1280x720, laid out like the 4-lane version: vertical board (enemy top, you bottom) on the left, hand below, details on the right.
const C_MID := Color(0.22, 0.2, 0.27)

const C_EMPTY := Color(0.19, 0.19, 0.21)
const C_PLAYER := Color(0.20, 0.33, 0.52)
const C_ENEMY := Color(0.50, 0.22, 0.20)
const C_QUEUE := Color(0.30, 0.18, 0.18)
const C_CARD := Color(0.86, 0.81, 0.69)
const C_CARD_TOKEN := Color(0.72, 0.72, 0.66)
const C_TEXT_DARK := Color(0.08, 0.07, 0.06)
const C_SEL := Color(1.0, 0.84, 0.2)
const C_SAC := Color(1.0, 0.22, 0.16)
const C_OK := Color(0.35, 1.0, 0.45)
const C_MOVE := Color(0.3, 0.9, 1.0)
const C_DIM := Color(0.35, 0.35, 0.38)

signal modal_done

const HELP := "[b]Sân 4×5[/b]\n• Hiến tế phải đứng ở ô triệu hồi hoặc kề nó (trên/dưới/trái/phải). Chỉ triệu hồi vào 2 hàng của bạn.\n• Mỗi làn chỉ quân ĐỨNG ĐẦU đánh; nó trúng kẻ địch gần nhất phía trước, [b]tầm tối đa 2 hàng[/b]. Bay: đánh từ hàng nào cũng được. Xuyên: trúng thêm kẻ ngay sau.\n• Làn trống: quân ở HÀNG GIỮA đánh Triệu Hồi Sư đủ sát thương; Bay ở hàng khác chỉ gây 1. Địch cũng vậy.\n• Địch vào ở hậu trận, mỗi lượt tiến 1 hàng tới hàng giữa.\n• Di chuyển 1 lần/lượt sang ô kề trống (hàng giữa và 2 hàng của bạn); thẻ vừa triệu hồi chưa đi được.\n• [color=#f77]Vết Máu[/color]: ô có vật hiến tế để lại Vết Máu. Sinh vật của bạn vào ô đó (triệu hồi hoặc di chuyển) hút nó: +1 ♥ vĩnh viễn.\n• [color=#9cf]Yểm Trợ[/color]: có đồng minh đứng ngay phía sau cùng làn thì đòn đánh +1 (⚔ 2+1). Địch cũng vậy.\n• Địch vào 2 quân mỗi 3 lượt.\n• [color=#fc6]Ô nghi lễ[/color]: Nến (kề bên +1 công, cả hai phe; bước lên thì tắt) · Bàn Thờ (hiến tế trên ô cho 2 máu) · Đất Thánh (địch không vào) · Cột Đá (không ai đứng).\n• [color=#fc6]Địa hình vật thể có máu[/color] (Nến, Bàn Thờ, Cột Đá, Bụi Gai; ♥ trên ô): khi không có ai đứng là tường mềm, chặn đòn đánh trong làn (cả hai phe) và nhận sát thương. Hết máu thì vỡ. Đất Thánh, Huyệt Mộ, Bóng Tối, Mạch Rễ, Gò Cao không có máu, đòn đánh đi qua.\n• [color=#d8f]Huyết Giá[/color] (huy hiệu tím ♥N): thẻ trả bằng máu Triệu Hồi Sư thay vì hiến tế.\n• [color=#8df]Rút bài[/color]: đầu trận 4 thẻ; mỗi lượt chọn RÚT BÀI hoặc LẤY TÍN ĐỒ (bộ Tín Đồ chỉ có 8 thẻ mỗi trận) (nhấp một trong hai bộ bài cạnh tay bài).\n• [color=#f6a]Đột biến / tiến hoá[/color] giữ vĩnh viễn kèm khế ước: Giá Máu (+1 máu hiến tế), Giá Xác (-1/-1), Giá Nghi Lễ (đúng điều kiện, thiếu thì +2). Đặc tính thừa hưởng chỉ giữ nếu sinh vật sống tới cuối trận.\n• [color=#9f9]Thẻ phép[/color]: nhấp thẻ → chọn mục tiêu → (nếu có giá) chọn vật hiến tế kề mục tiêu đầu.\n\n[b]Cách chơi (prototype)[/b]\n• Nhấp thẻ → nhấp đủ N sinh vật của bạn để hiến tế → nhấp ô viền xanh.\n• Sinh vật vừa triệu hồi hiến tế được ngay.\n• Nhấp sinh vật của bạn → ô kề trống: di chuyển (1 lần/lượt).\n• Space: kết thúc lượt · Esc/chuột phải: huỷ.\n• Rê chuột lên khối để xem luật đầy đủ.\n• Dòng '→' trong khối = dự báo đòn đánh khi kết thúc lượt.\n[color=#888]Số liệu: core/defs.gd · Luật: core/battle.gd[/color]"

var run: RunState
var battle: Battle
var seed_value := 1
var state := "idle"            # idle | card | move | spell
var sel_cid := -1
var sacs: Array = []
var targets: Array = []        # spell targets chosen so far
var deck_pile: Dictionary      # main deck: {root, front, layers, count, sub, col, kind}
var acolyte_pile: Dictionary       # Acolyte deck
var move_uid := -1
var busy := false
var selftest := false
var _plan: Dictionary = {}     # action the bot is currently performing (selftest)

var enemy_l: Label
var player_l: Label
var turn_l: Label
var prompt_l: Label
var forecast_l: Label
var info_l: RichTextLabel
var log_l: RichTextLabel
var end_btn: Button
var hand_box: GridContainer
var cells := {}                # "q0" / "e0" / "p0" -> PanelContainer
var modal: ColorRect
var modal_box: VBoxContainer
var _modal_result := ""

# ------------------------------------------------------------------ startup

var _fonts_keep: Array[FontFile] = []

func _ready() -> void:
	# Web has no system font fallback: give every UI font the symbol subsets (⚔ ♥ ✦ ↯ →).
	var syms: Array[Font] = [load("res://assets/fonts/NotoSymbols-sub.ttf"), load("res://assets/fonts/NotoSymbols2-sub.ttf")]
	for fp in ["Regular", "SemiBold", "Bold"]:
		var f: FontFile = load("res://assets/fonts/BeVietnamPro-%s.ttf" % fp)
		f.fallbacks = syms
		_fonts_keep.append(f)  # hold a ref so the cached font (with fallbacks) isn't freed
	# The project sets no gui/theme/custom_font, so attach the default font right on the prototype screen.
	theme = Theme.new()
	theme.default_font = _fonts_keep[0]
	seed_value = randi() % 90000 + 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.substr(7))
		elif a == "--selftest":
			selftest = true
		elif a == "--animbot":
			selftest = true
			_animbot = true
		elif a.begins_with("--shot="):
			_shot_path = a.substr(7)
	_build_ui()
	_new_run(seed_value)
	if selftest:
		_run_selftest.call_deferred()
	if _animbot:
		_anim_shots.call_deferred()
	if _shot_path != "":
		_take_shot.call_deferred()

var _shot_path := ""
var _animbot := false  # the bot plays but keeps animations, saving periodic screenshots to shots/anim_*.png

func _anim_shots() -> void:
	for i in 40:
		await get_tree().create_timer(0.23, true, false, true).timeout
		get_viewport().get_texture().get_image().save_png("res://shots/anim_%02d.png" % i)

## Take a screenshot and quit (for checking the layout): -- --shot=path.png
func _take_shot() -> void:
	while battle == null:
		await get_tree().process_frame
	# select the first playable card so the shot shows a selection state
	for c in battle.hand:
		if battle.can_play_card(c["cid"])["ok"] and battle.card_cost(c) > 0:
			click_card(c["cid"])
			break
	for i in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_shot_path)
	get_tree().quit()

func _new_run(s: int) -> void:
	seed_value = s
	run = RunState.new()
	run.battle_script = Battle
	# Roguelike run: 3 acts, branching map, HP carried between battles (docs/DESIGN.md)
	run.start_rogue(seed_value, null)
	log_l.clear()
	_set_info("", "[color=#999]Rê chuột lên thẻ, sinh vật hoặc ô để xem chi tiết.\nBấm [b]?[/b] để xem luật.[/color]")
	_log("[color=#aaa]Ván mới · seed %d[/color]" % seed_value)
	_flow.call_deferred()

func _start_battle() -> void:
	battle = run.new_battle()
	_reset_selection()
	_view = _snapshot()
	_apply(battle.start())

func _on_new_run_pressed() -> void:
	if not busy:
		_new_run(randi() % 90000 + 1)

func _restart_battle() -> void:
	if busy or battle == null or run.phase != "battle":
		return
	run.restore_pre_battle()
	_log("[color=#aaa]— Chơi lại trận —[/color]")
	_start_battle()

# ------------------------------------------------------------------ roguelike run (map, Campfire, Night Market, Events)

func _run_line() -> String:
	return "Chặng %d/3 %s · Tầng %d/%d · ♥ %d/%d · Đồng %d · Bộ bài %d" % [mini(run.act + 1, 3), Defs.ACTS[mini(run.act, 2)]["name"],
		run.floor_i + 1, run.floors_in_act(), run.hp_run, run.max_hp_run, run.coins, run.deck.size()]

func _card_label(c: Dictionary) -> String:
	var st := Defs.card_stats(c)
	var s := Defs.cname(c["id"])
	if Defs.is_spell(c["id"]):
		return "%s (phép, giá %d)" % [s, st["cost"]]
	s += " %d/%d" % [st["atk"], st["hp"]]
	var extra: Array = []
	for t in c["slots"]:
		if t != "":
			extra.append(Defs.tname(t))
	for p in c.get("pacts", []):
		extra.append(Defs.PACTS[p["kind"]]["name"])
	if c.get("marked", false):
		extra.append("Dấu")
	if not extra.is_empty():
		s += " [" + ", ".join(extra) + "]"
	return s

## Drives the out-of-battle screens until a battle starts or the run ends.
func _flow() -> void:
	busy = true
	while true:
		match run.phase:
			"map":
				var ch: Array = run.choices()
				var opts: Array = []
				for i in ch.size():
					opts.append({"id": str(i), "label": Defs.NODE_NAMES[ch[i]]})
				var a: String = await ask("Chặng %d · %s" % [run.act + 1, Defs.ACTS[run.act]["name"]], "", opts, "map", false, _map_view())
				run.choose_node(int(a))
			"battle":
				busy = false
				_start_battle()
				return
			"reward":
				var ro: Array = []
				for i in run.reward_cards.size():
					var id: String = run.reward_cards[i]
					ro.append({"id": str(i), "card": _virtual_card(id), "label": RARITY_NAME.get(Defs.rarity(id), "")})
				ro.append({"id": "-1", "label": "Bỏ qua", "icon": "→", "col": Color(0.45, 0.45, 0.5)})
				var body2 := "[color=#fc6]+%d Đồng Cổ[/color]" % run.last_coins
				if run.note != "":
					body2 += "   [color=#aaa]" + run.note + "[/color]"
				var r: String = await ask("Thắng trận! Chọn một thẻ", body2, ro, "reward", false)
				run.take_reward(int(r))
			"engrave":
				var eo: Array = _deck_options(func(c): return not Defs.is_spell(c["id"]) and not c.get("marked", false))
				eo.append({"id": "-1", "label": "Bỏ qua", "icon": "→", "col": Color(0.45, 0.45, 0.5)})
				var e: String = await ask("Khắc Dấu ✦ lên một sinh vật", "", eo, "engrave", false)
				run.engrave(int(e))
			"camp":
				var has_pact := false
				for c in run.deck:
					if not c.get("pacts", []).is_empty():
						has_pact = true
				var co: Array = [
					{"id": "heal", "label": "Nghỉ", "desc": "+%d ♥" % ceili(run.max_hp_run * Defs.CAMP_HEAL), "icon": "♥", "col": Color(0.9, 0.45, 0.3),
						"disabled": run.hp_run >= run.max_hp_run},
					{"id": "up", "label": "Rèn thẻ", "desc": "+1⚔ +1♥ một sinh vật", "icon": "+1", "col": Color(0.85, 0.7, 0.3)},
					{"id": "pact", "label": "Gỡ khế ước", "desc": "thay cho nghỉ / rèn", "icon": "✦", "col": Color(0.8, 0.45, 0.8), "disabled": not has_pact},
					{"id": "leave", "label": "Rời đi", "icon": "→", "col": Color(0.45, 0.45, 0.5)}]
				var cp: String = await ask("Lửa Trại", "", co, "camp", false)
				if cp == "heal":
					run.camp_heal()
				elif cp == "up":
					var uo := _deck_options(func(c): return not Defs.is_spell(c["id"]))
					var u2: String = await ask("Rèn thẻ +1/+1", "", uo, "pick", true)
					if u2 != "__cancel":
						run.camp_upgrade(int(u2))
				elif cp == "pact":
					var po2: Array = []
					for c in run.deck:
						var ps: Array = c.get("pacts", [])
						for i in ps.size():
							po2.append({"id": "%d:%d" % [c["cid"], i], "card": c, "label": "Gỡ " + Defs.PACTS[ps[i]["kind"]]["name"]})
					var p2: String = await ask("Gỡ khế ước", "", po2, "pick", true)
					if p2 != "__cancel":
						var pp := p2.split(":")
						run.camp_remove_pact(int(pp[0]), int(pp[1]))
				else:
					run.camp_leave()
			"shop":
				var so: Array = []
				for i in run.stock.size():
					var s: Dictionary = run.stock[i]
					var can: bool = not s["sold"] and run.coins >= int(s["price"])
					so.append({"id": "buy:%d" % i, "card": _virtual_card(s["id"]), "disabled": not can,
						"label": "ĐÃ MUA" if s["sold"] else "%d Đồng · %s" % [s["price"], RARITY_NAME.get(Defs.rarity(s["id"]), "")]})
				so.append({"id": "engrave", "label": "Khắc Dấu", "desc": "%d Đồng" % Defs.ENGRAVE_PRICE, "icon": "✦", "col": Color(0.85, 0.5, 0.7),
					"disabled": run.coins < Defs.ENGRAVE_PRICE})
				so.append({"id": "remove", "label": "Xoá thẻ", "desc": "%d Đồng" % run.remove_price(), "icon": "×", "col": Color(0.7, 0.35, 0.3),
					"disabled": run.coins < run.remove_price() or run.deck.size() <= 4})
				so.append({"id": "leave", "label": "Rời Chợ", "icon": "→", "col": Color(0.45, 0.45, 0.5)})
				var sp: String = await ask("Chợ Đêm", "", so, "shop", false)
				if sp.begins_with("buy:"):
					run.shop_buy(int(sp.substr(4)))
				elif sp == "engrave" or sp == "remove":
					var po := _deck_options(func(c): return sp == "remove" or (not Defs.is_spell(c["id"]) and not c.get("marked", false)))
					var pk: String = await ask("Khắc Dấu ✦" if sp == "engrave" else "Xoá thẻ ×", "", po, "pick", true)
					if pk != "__cancel":
						if sp == "engrave":
							run.shop_engrave(int(pk))
						else:
							run.shop_remove(int(pk))
				else:
					run.shop_leave()
			"event":
				var ev: Dictionary = Defs.EVENTS[run.event_id]
				var eo2: Array = []
				for o in ev["options"]:
					var parts: PackedStringArray = String(o["label"]).split(":", true, 1)
					eo2.append({"id": o["id"], "label": parts[0], "desc": parts[1].strip_edges() if parts.size() > 1 else "",
						"icon": EVENT_ICON.get(o["id"], "?"), "col": Color(0.35, 0.65, 0.7) if o["id"] != "leave" else Color(0.45, 0.45, 0.5)})
				var x: String = await ask(ev["name"], "[i]%s[/i]" % ev["text"], eo2, "event", false)
				run.event_choose(x)
				if run.note != "":
					_log(run.note)
			"won", "lost":
				var won: bool = run.phase == "won"
				var z: String = await ask("THẮNG CẢ VÁN!" if won else "Ván kết thúc", "",
					[{"id": "new", "label": "Ván mới", "icon": "✦", "col": Color(0.85, 0.7, 0.3)}], "end", false)
				busy = false
				if selftest:
					_selftest_result = "won" if won else "lost"
					return
				if z == "new":
					_new_run(randi() % 90000 + 1)
				return
			_:
				busy = false
				return

const RARITY_NAME := {"common": "Thường", "rare": "Hiếm", "ancient": "Cổ"}
const EVENT_ICON := {"drink": "♥", "leave": "→", "coin": "Đ", "pray": "✦", "trade": "?"}
const NODE_ICON := {"battle": "⚔", "elite": "⚔", "camp": "♥", "shop": "Đ", "event": "?", "boss": "✦"}
const NODE_COL := {"battle": Color(0.75, 0.3, 0.28), "elite": Color(0.65, 0.35, 0.85), "camp": Color(0.95, 0.55, 0.25),
	"shop": Color(0.85, 0.72, 0.25), "event": Color(0.3, 0.7, 0.75), "boss": Color(0.85, 0.15, 0.25)}
const NODE_SHORT := {"battle": "Trận", "elite": "Tinh anh", "camp": "Lửa Trại", "shop": "Chợ Đêm", "event": "Sự Kiện", "boss": "Trùm"}

func _virtual_card(id: String) -> Dictionary:
	return {"cid": -1, "id": id, "slots": ["", ""], "lent": false}

func _deck_options(filter: Callable) -> Array:
	var out: Array = []
	for c in run.deck:
		if filter.call(c):
			out.append({"id": str(c["cid"]), "card": c, "label": _card_tags(c)})
	return out

## Act map: floors from bottom to top (boss on top). The current floor is clickable, past floors are dimmed.
func _map_view() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	for a in Defs.ACTS.size():
		var col := Color(0.85, 0.7, 0.3) if a == run.act else (Color(0.35, 0.35, 0.38) if a < run.act else Color(0.55, 0.55, 0.6))
		top.add_child(_chip("%d · %s" % [a + 1, Defs.ACTS[a]["name"]], col))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(_run_chips())
	if run.note != "":
		root.add_child(_txt(run.note, 13, Color(0.7, 0.7, 0.75)))
	var floors: Array = run.map[run.act]
	var taken: Array = run.path[run.act] if run.act < run.path.size() else []
	var avail: Array = run.available()
	var act_edges: Array = run.edges[run.act] if run.act < run.edges.size() else []
	# the map: connecting lines drawn behind the node rows (a MarginContainer stacks both)
	var stack := MarginContainer.new()
	root.add_child(stack)
	var lines := Control.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(lines)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	stack.add_child(rows)
	var icons := {}
	lines.draw.connect(func():
		var origin := lines.get_global_rect().position
		for f in act_edges.size():
			for i in (act_edges[f] as Array).size():
				for j in act_edges[f][i]:
					var a: Control = icons.get("%d:%d" % [f, i])
					var b: Control = icons.get("%d:%d" % [f + 1, j])
					if a == null or b == null:
						continue
					var on_path: bool = f + 1 < taken.size() and taken[f] == i and taken[f + 1] == j
					var next: bool = f == run.floor_i - 1 and f < taken.size() and taken[f] == i
					var col := Color(0.55, 0.55, 0.6, 0.35)
					var w := 2.0
					if on_path:
						col = Color(1, 0.82, 0.35, 0.95)
						w = 4.0
					elif next:
						col = Color(0.45, 1.0, 0.6, 0.95)
						w = 3.5
					elif f < run.floor_i:
						col = Color(0.5, 0.5, 0.55, 0.12)
					lines.draw_line(a.get_global_rect().get_center() - origin, b.get_global_rect().get_center() - origin, col, w, true))
	# containers settle over a few frames inside the dialog: redraw every frame while the map is open
	var redraw := lines.queue_redraw
	get_tree().process_frame.connect(redraw)
	lines.tree_exiting.connect(func(): get_tree().process_frame.disconnect(redraw))
	for f in range(floors.size() - 1, -1, -1):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 40)
		rows.add_child(row)
		var fl := _txt("%d" % (f + 1), 13, Color(0.5, 0.5, 0.55), true)
		fl.custom_minimum_size = Vector2(24, 0)
		row.add_child(fl)
		for i in floors[f].size():
			var k: String = floors[f][i]
			var active: bool = f == run.floor_i and i in avail
			var sz := 58.0 if active else 44.0
			var cell := VBoxContainer.new()
			cell.alignment = BoxContainer.ALIGNMENT_CENTER
			cell.custom_minimum_size = Vector2(96, 0)
			var ic := _icon(NODE_ICON[k], NODE_COL[k], sz)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			cell.add_child(ic)
			icons["%d:%d" % [f, i]] = ic
			var cap: String = NODE_SHORT[k]
			if k == "boss":
				cap = Defs.BOSSES[Defs.ACTS[run.act]["boss"]]["name"]
			cell.add_child(_txt(cap, 13 if active else 11, Color.WHITE if active else Color(0.7, 0.7, 0.75), active, HORIZONTAL_ALIGNMENT_CENTER))
			if f < run.floor_i:
				var chosen: bool = f < taken.size() and taken[f] == i
				cell.modulate = Color(1, 1, 1, 0.9) if chosen else Color(1, 1, 1, 0.22)
				if chosen:
					ic.add_theme_stylebox_override("panel", _round(NODE_COL[k].darkened(0.35), Color(1, 0.85, 0.4), sz))
			elif f > run.floor_i:
				cell.modulate = Color(1, 1, 1, 0.6)
			elif not active:
				# on the current floor but not connected to where you are
				cell.modulate = Color(1, 1, 1, 0.25)
				ic.tooltip_text = "Không có đường từ nút bạn đang đứng."
			else:
				ic.tooltip_text = _node_tip(k)
				_ignore_mouse(cell)
				ic.mouse_filter = Control.MOUSE_FILTER_STOP
				ic.gui_input.connect(_opt_input.bind(str(avail.find(i))))
				ic.mouse_entered.connect(func(): ic.modulate = Color(1.35, 1.35, 1.35))
				ic.mouse_exited.connect(func(): ic.modulate = Color.WHITE)
			row.add_child(cell)
	var hint := _txt("Nhấp một nút sáng ở tầng %d (chỉ đi theo đường nối)" % (run.floor_i + 1), 13, Color(1, 0.85, 0.5), false, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(hint)
	return root

func _round(bg: Color, border: Color, sz: float) -> StyleBoxFlat:
	var s := _flat(bg, border, 3, 0)
	s.set_corner_radius_all(int(sz / 2))
	return s

func _node_tip(k: String) -> String:
	match k:
		"boss":
			var bd: Dictionary = Defs.BOSSES[Defs.ACTS[run.act]["boss"]]
			return "%s · %d ♥\n%s" % [bd["name"], bd["hp"], bd["skill_text"]]
		"elite":
			return "%s\nThưởng: thẻ Hiếm + Khắc Dấu" % Defs.cname(Defs.ACTS[run.act]["elite"])
		"battle":
			return "Trận thường · thưởng thẻ + Đồng"
		"camp":
			return "Nghỉ, rèn thẻ hoặc gỡ khế ước"
		"shop":
			return "Mua thẻ, Khắc Dấu, xoá thẻ"
		"event":
			return "Một lựa chọn may rủi"
	return ""

func _reward_text(id: String) -> String:
	if Defs.is_spell(id):
		var sd: Dictionary = Defs.SPELLS[id]
		var pr := ("♥%d" % sd["hp_cost"]) if sd.get("hp_cost", 0) > 0 else ("giá %d" % sd["cost"])
		return "Phép %s · %s · %s" % [sd["name"], pr, sd["text"]]
	var d: Dictionary = Defs.CREATURES[id]
	var hc := Defs.hp_cost(id)
	var pr2 := ("Huyết Giá %d ♥" % hc) if hc > 0 else ("hiến tế %d" % d["cost"])
	return "%s · %s · %d/%d · %s" % [d["name"], pr2, d["atk"], d["hp"], _traits_line(d["innate"], [])]

# ------------------------------------------------------------------ UI construction

func _build_ui() -> void:
	get_window().content_scale_size = Vector2i(1280, 720)
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.11, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	root.offset_left = 10
	root.offset_top = 8
	root.offset_right = -10
	root.offset_bottom = -8
	add_child(root)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	root.add_child(left)

	# top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	left.add_child(top)
	enemy_l = _label("", 20, Color(1, 0.6, 0.55))
	top.add_child(enemy_l)
	enemy_bar = _hp_bar(Color(0.85, 0.25, 0.2))
	top.add_child(enemy_bar)
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp1)
	turn_l = _label("", 14, Color(0.8, 0.8, 0.8))
	top.add_child(turn_l)

	# board: queue, enemy back ... your back
	var grid := GridContainer.new()
	grid.columns = LANES + 1
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	grid.add_child(_label("", 12, Color.GRAY))
	for l in LANES:
		var hl := _label("Làn %d" % (l + 1), 13, Color(0.7, 0.7, 0.7))
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(hl)
	var ql := _label("Sắp tới", 13, Color(0.75, 0.6, 0.6))
	ql.custom_minimum_size = Vector2(66, 0)
	ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(ql)
	for l in LANES:
		var q := _block(Vector2(CELL.x, 28))
		q.mouse_entered.connect(_on_queue_hover.bind(l))
		grid.add_child(q)
		cells["q%d" % l] = q
	for r in ROWS:
		var rl := _label(ROW_NAMES[r], 13, Color(0.85, 0.8, 1.0) if r == 2 else Color(0.75, 0.75, 0.75))
		rl.custom_minimum_size = Vector2(66, 0)
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(rl)
		for l in LANES:
			var c := r * LANES + l
			var b := _block(CELL)
			b.gui_input.connect(_on_cell_input.bind(c))
			b.mouse_entered.connect(_on_cell_hover.bind(c))
			grid.add_child(b)
			cells["c%d" % c] = b

	# player + forecast + end turn
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	left.add_child(mid)
	player_l = _label("", 20, Color(0.6, 0.8, 1.0))
	mid.add_child(player_l)
	player_bar = _hp_bar(Color(0.3, 0.6, 0.95))
	mid.add_child(player_bar)
	forecast_l = _label("", 14, Color(0.9, 0.85, 0.6))
	forecast_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(forecast_l)
	end_btn = _button("Kết thúc lượt [Space]", _end_turn)
	end_btn.custom_minimum_size = Vector2(200, 34)
	mid.add_child(end_btn)

	# hand + the two decks (main deck, Acolytes) on the right
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 10)
	left.add_child(hand_row)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, CARD.y + 10)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_row.add_child(sc)
	deck_pile = _make_pile("Bộ bài", "deck", Color(0.34, 0.22, 0.15))
	hand_row.add_child(deck_pile["root"])
	acolyte_pile = _make_pile(Defs.cname("acolyte"), "acolyte", Color(0.24, 0.28, 0.26))
	hand_row.add_child(acolyte_pile["root"])
	hand_box = GridContainer.new()
	hand_box.columns = 64
	hand_box.add_theme_constant_override("h_separation", 6)
	sc.add_child(hand_box)

	# right column: buttons, prompt, details, log
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	right.add_theme_constant_override("separation", 6)
	root.add_child(right)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 4)
	right.add_child(btns)
	btns.add_child(_button(" ? ", _show_help))
	btns.add_child(_button("Bộ bài", _show_deck))
	btns.add_child(_button("Nhật ký", _toggle_log))
	btns.add_child(_button("Chơi lại", _restart_battle))
	btns.add_child(_button("Ván mới", _on_new_run_pressed))
	prompt_l = _label("", 14, Color(1, 1, 0.85))
	prompt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_l.custom_minimum_size = Vector2(0, 44)
	right.add_child(prompt_l)
	# info panel: art + name + stats + traits (shown on hover)
	info_box = PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", _flat(Color(0.15, 0.15, 0.17), Color(0.3, 0.3, 0.33), 1, 8))
	info_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(info_box)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info_box.add_child(iv)
	info_art = TextureRect.new()
	info_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	info_art.custom_minimum_size = Vector2(0, 130)
	info_art.visible = false
	iv.add_child(info_art)
	info_l = RichTextLabel.new()
	info_l.bbcode_enabled = true
	info_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_l.add_theme_font_size_override("normal_font_size", 13)
	info_l.add_theme_font_size_override("bold_font_size", 15)
	iv.add_child(info_l)
	log_l = RichTextLabel.new()
	log_l.visible = false
	log_l.bbcode_enabled = true
	log_l.scroll_following = true
	log_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_l.add_theme_font_size_override("normal_font_size", 12)
	log_l.add_theme_font_size_override("bold_font_size", 12)
	log_l.add_theme_stylebox_override("normal", _flat(Color(0.08, 0.08, 0.09), Color(0.3, 0.3, 0.33), 1))
	right.add_child(log_l)

	fx = Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx)

	# dialog
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.6)
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	add_child(modal)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	panel.add_theme_stylebox_override("panel", _flat(Color(0.16, 0.16, 0.18), Color(0.8, 0.7, 0.4), 2, 14))
	cc.add_child(panel)
	modal_box = VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 8)
	panel.add_child(modal_box)

var enemy_bar: ProgressBar
var player_bar: ProgressBar
var info_box: PanelContainer
var info_art: TextureRect

func _hp_bar(col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(150, 14)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := _flat(Color(0.08, 0.08, 0.09), Color(0.3, 0.3, 0.33), 1, 0)
	var fill := _flat(col, col, 0, 0)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b

func _toggle_log() -> void:
	log_l.visible = not log_l.visible
	info_box.size_flags_vertical = Control.SIZE_FILL if log_l.visible else Control.SIZE_EXPAND_FILL
	info_box.custom_minimum_size = Vector2(0, 300) if log_l.visible else Vector2.ZERO

func _show_help() -> void:
	if busy or modal.visible:
		return
	busy = true
	await ask("Luật chơi", HELP, [{"id": "ok", "label": "Đã hiểu", "icon": "OK", "col": Color(0.4, 0.6, 0.4)}], "help", false)
	busy = false

func _show_deck() -> void:
	if busy or modal.visible or run == null:
		return
	busy = true
	var opts: Array = []
	for c in run.deck:
		opts.append({"id": "x", "card": c, "disabled": true, "label": _card_tags(c)})
	await ask("Bộ bài (%d)" % run.deck.size(), "", opts, "deck", true)
	busy = false

## Short tags under a card: Mark, pacts, upgrades.
func _card_tags(c: Dictionary) -> String:
	var t: Array = []
	if c.get("marked", false):
		t.append("✦Dấu")
	for p in c.get("pacts", []):
		t.append({"blood": "+1 giá", "flesh": "-1/-1", "ritual": "Nghi Lễ"}[p["kind"]])
	var b: Array = c.get("buff", [0, 0])
	if int(b[0]) > 0:
		t.append("+%d/+%d" % [b[0], b[1]])
	return " · ".join(t)

func _draw_pick(kind: String) -> void:
	if busy or battle == null or not battle.can_draw:
		return
	_view = _snapshot()
	var r: Dictionary = battle.draw_choice(kind)
	if r["ok"]:
		_apply(r["events"])
	else:
		_view = {}
		_say(r["reason"])

func _switch_board() -> void:
	if not busy:
		get_tree().change_scene_to_file("res://proto/main.tscn")

func _label(t: String, fsize: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	return l

func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b

func _flat(bg: Color, border: Color, bw: int, pad: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(pad)
	return s

func _block(sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _style(p: PanelContainer, bg: Color, border: Color, bw: int, pad: int = 4) -> void:
	p.add_theme_stylebox_override("panel", _flat(bg, border, bw, pad))

func _clear(p: Node) -> void:
	for ch in p.get_children():
		p.remove_child(ch)
		ch.queue_free()

func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_ignore_mouse(ch)

var _tex_cache := {}
var _bold: Font

func _art(id: String, mutated: bool = false) -> Texture2D:
	id = Defs.asset_id(id)   # card art files keep the legacy Vietnamese IDs
	var key := id + ("_huyetdoc" if mutated else "")
	if not _tex_cache.has(key):
		var path := "res://assets/cards/%s.png" % key
		if not ResourceLoader.exists(path):
			path = "res://assets/cards/%s.png" % id
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]

func _bold_font() -> Font:
	if _bold == null:
		_bold = load("res://assets/fonts/BeVietnamPro-Bold.ttf")
	return _bold

func _txt(t: String, fsize: int, col: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := _label(t, fsize, col)
	l.horizontal_alignment = align
	if bold:
		l.add_theme_font_override("font", _bold_font())
	return l

func _art_rect(id: String, mutated: bool, sz: Vector2) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _flat(Color(0.1, 0.1, 0.1), Color(0.05, 0.05, 0.05), 1, 0))
	frame.custom_minimum_size = sz
	frame.clip_contents = true
	var tr := TextureRect.new()
	tr.texture = _art(id, mutated)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.custom_minimum_size = sz
	frame.add_child(tr)
	if tr.texture == null and Defs.CREATURES.has(id):
		# no art yet: show the card's Roman numeral
		var nl := _txt(String(Defs.CREATURES[id].get("numeral", "?")), 18 if sz.y > 30 else 11, Color(0.8, 0.7, 0.5), true, HORIZONTAL_ALIGNMENT_CENTER)
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(nl)
	return frame

## Cost badge: red = blood to sacrifice, green = free, purple "♥N" = Blood Price (summoner HP).
func _cost_badge(cost: int, small := false, hp_cost := 0) -> Control:
	var p := PanelContainer.new()
	if hp_cost > 0:
		var hcol := Color(0.45, 0.12, 0.5)
		var hs := _flat(hcol, hcol.darkened(0.4), 2, 2)
		hs.set_corner_radius_all(14)
		p.add_theme_stylebox_override("panel", hs)
		p.custom_minimum_size = Vector2(34 if small else 40, 22 if small else 28)
		var hl := _txt("♥%d" % hp_cost, 12 if small else 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
		hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(hl)
		return p
	var col := Color(0.72, 0.1, 0.08) if cost > 0 else Color(0.22, 0.48, 0.3)
	var s := _flat(col, col.darkened(0.4), 2, 2)
	s.set_corner_radius_all(14)
	p.add_theme_stylebox_override("panel", s)
	var sz := 22 if small else 28
	p.custom_minimum_size = Vector2(sz, sz)
	var l := _txt(str(cost) if cost > 0 else "0", 13 if small else 17, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.tooltip_text = ""
	return p

func _stat_row(atk: int, hp: int, max_hp: int, fsize: int, dark: bool, hurt := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	var ca := Color(0.15, 0.12, 0.1) if dark else Color(1, 0.9, 0.7)
	var ch := Color(0.65, 0.08, 0.06) if dark else Color(1, 0.55, 0.55)
	row.add_child(_txt("⚔ %d" % atk, fsize, ca, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var hp_t := "♥ %d" % hp if hp == max_hp else "♥ %d/%d" % [hp, max_hp]
	row.add_child(_txt(hp_t, fsize, Color(1, 0.35, 0.3) if hurt else ch, true))
	return row

## Card in hand: [cost | name] / art / traits / [⚔ attack  ♥ HP]
func _fill_card(p: PanelContainer, c: Dictionary, playable: bool, selected: bool) -> void:
	_clear(p)
	if Defs.is_spell(c["id"]):
		_fill_spell(p, c, playable, selected)
		return
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var cs := Defs.card_stats(c)
	var base := C_CARD if c["id"] != "acolyte" else C_CARD_TOKEN
	var bg := base if playable else base.darkened(0.45)
	_style(p, bg, C_SEL if selected else Color(0.35, 0.3, 0.22), 4 if selected else 2, 6)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.add_child(_cost_badge(cs["cost"], true, cs["hp_cost"]))
	var nm := _txt(d["name"], 13, C_TEXT_DARK, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.clip_text = true
	head.add_child(nm)
	v.add_child(head)
	v.add_child(_art_rect(c["id"], "blood_venom" in c["slots"], Vector2(CARD.x - 12, 46)))
	var tr := _traits_line(d["innate"], c["slots"])
	var sty := _style_tag(c["id"])
	if sty != "":
		tr = sty + (" · " if tr != "" else "") + tr
	if d["marked"] or c.get("marked", false):
		tr += ("  " if tr != "" else "") + "✦dấu"
	for pc in c.get("pacts", []):
		tr += " · " + Defs.PACTS[pc["kind"]]["name"]
	if c.get("lent", false):
		tr += " (mượn)"
	var tl := _txt(tr if tr != "" else "—", 11, Color(0.25, 0.18, 0.12), false, HORIZONTAL_ALIGNMENT_CENTER)
	tl.clip_text = true
	tl.custom_minimum_size = Vector2(CARD.x - 12, 16)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(tl)
	v.add_child(_stat_row(cs["atk"], cs["hp"], cs["hp"], 14, true))
	if not playable:
		p.modulate = Color(1, 1, 1, 0.75)
	_ignore_mouse(v)

const C_SPELL := Color(0.72, 0.84, 0.74)

func _fill_spell(p: PanelContainer, c: Dictionary, playable: bool, selected: bool) -> void:
	var sd: Dictionary = Defs.SPELLS[c["id"]]
	var bg := C_SPELL if playable else C_SPELL.darkened(0.45)
	_style(p, bg, C_SEL if selected else Color(0.2, 0.35, 0.25), 4 if selected else 2, 6)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.add_child(_cost_badge(int(sd["cost"]), true, int(sd.get("hp_cost", 0))))
	var nm := _txt(sd["name"], 13, C_TEXT_DARK, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.clip_text = true
	head.add_child(nm)
	v.add_child(head)
	var tl := _txt("PHÉP", 11, Color(0.15, 0.35, 0.2), true, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(tl)
	var body := _txt(sd["text"], 10, Color(0.1, 0.12, 0.1), false)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(CARD.x - 12, 80)
	v.add_child(body)
	if not playable:
		p.modulate = Color(1, 1, 1, 0.75)
	_ignore_mouse(v)

## Creature on the board: [art | name / ⚔ ♥ / traits / status / forecast]
## Creature on the board (short, wide cell): [art | name ... ⚔ ♥ / traits · status / forecast]
func _fill_unit(p: PanelContainer, u: Dictionary, strike: Dictionary) -> void:
	_clear(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	h.add_child(_art_rect(u["id"], "blood_venom" in u["slots"], Vector2(50, CELL.y - 10)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var nm := _txt(Defs.cname(u["id"]), 13, Color.WHITE, true)
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	var ca := Color(1, 0.9, 0.7)
	var sup := _v_bonus(u)
	head.add_child(_txt(("⚔ %d+%d" % [u["atk"], sup]) if sup > 0 else ("⚔ %d" % u["atk"]), 14, Color(0.6, 0.85, 1) if sup > 0 else ca, true))
	var hurt: bool = u["hp"] < u["max_hp"]
	head.add_child(_txt(("♥ %d/%d" % [u["hp"], u["max_hp"]]) if hurt else ("♥ %d" % u["hp"]), 14, Color(1, 0.35, 0.3) if hurt else Color(1, 0.55, 0.55), true))
	var parts: Array = []
	var sty := _style_tag(u["id"])
	if sty != "":
		parts.append(sty)
	var tr := _traits_line(u["innate"], u["slots"])
	if tr != "":
		parts.append(tr)
	var tl_id := _v_tile(int(u["lane"]))
	if tl_id != "":
		parts.push_front("[%s]" % Defs.tile_def(tl_id)["short"])
	var line := " · ".join(parts)
	var st := _status_list(u)
	if line != "":
		var tl := _txt(line, 10, Color(0.85, 0.85, 0.9))
		tl.clip_text = true
		v.add_child(tl)
	if st != "":
		var sl := _txt(st, 10, Color(1, 0.85, 0.4))
		sl.clip_text = true
		v.add_child(sl)
	if not strike.is_empty():
		var s := _strike_text(strike, u["side"])
		if s != "":
			var col := Color(1, 0.6, 0.3) if s.contains("giết") or s.contains("Bạn") else Color(0.95, 0.95, 0.6)
			v.add_child(_txt(s, 11, col, true))
	_ignore_mouse(h)

func _fill_queue(p: PanelContainer, qs: Array, strike: String) -> void:
	_clear(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	var q: Dictionary = qs[0]
	var d: Dictionary = Defs.CREATURES[q["id"]]
	h.add_child(_art_rect(q["id"], false, Vector2(26, 24)))
	var nm := _txt(d["name"] + (" +%d" % (qs.size() - 1) if qs.size() > 1 else ""), 12, Color(1, 0.85, 0.8), true)
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	h.add_child(_txt("⚔ %d  ♥ %d" % [d["atk"], d["hp"]], 12, Color(1, 0.8, 0.7), true))
	_ignore_mouse(h)

## Attack bonus (Support, Candle, Swarm). Outside animations use the real rules; during animations only Support, from the display model.
func _v_bonus(u: Dictionary) -> int:
	if u["atk"] <= 0 and not battle.has_trait(u, "moth") and not battle.has_trait(u, "swarm"):
		return 0
	if _view.is_empty():
		return battle.bonus(u)
	return _v_support(u)

## Ritual tile from the display model ("" if none; a snuffed Candle still returns "candle").
func _v_tile(c: int) -> String:
	var ts: Dictionary = battle.tiles if _view.is_empty() else _view.get("tiles", battle.tiles)
	return ts[c]["id"] if ts.has(c) else ""

func _v_lit(c: int) -> bool:
	var ts: Dictionary = battle.tiles if _view.is_empty() else _view.get("tiles", battle.tiles)
	return ts.has(c) and ts[c]["lit"]

const TILE_COL := {"candle": Color(0.42, 0.32, 0.1), "altar": Color(0.38, 0.12, 0.2), "holy_ground": Color(0.42, 0.42, 0.34), "pillar": Color(0.07, 0.07, 0.08),
	"grave": Color(0.2, 0.17, 0.25), "darkness": Color(0.04, 0.04, 0.1), "root_link": Color(0.22, 0.3, 0.12), "thorns": Color(0.3, 0.22, 0.1), "high_ground": Color(0.35, 0.3, 0.22)}
const TILE_LABEL := {"candle": "Nến  +1⚔", "altar": "Bàn Thờ  ×2", "holy_ground": "Đất Thánh", "pillar": "Cột Đá",
	"grave": "Huyệt Mộ", "darkness": "Bóng Tối", "root_link": "Mạch Rễ", "thorns": "Bụi Gai  -1♥", "high_ground": "Gò Cao"}

func _v_tile_data(c: int) -> Dictionary:
	var ts: Dictionary = battle.tiles if _view.is_empty() else _view.get("tiles", battle.tiles)
	return ts.get(c, {})

## Support from the display model: an ally standing right behind in the same lane.
func _v_support(u: Dictionary) -> int:
	if not Battle.SUPPORT or u["atk"] <= 0:
		return 0
	var r: int = int(u["lane"]) / LANES + (1 if u["side"] == Battle.P else -1)
	if r < 0 or r >= 5:
		return 0
	return 1 if not _vu(u["side"], r * LANES + int(u["lane"]) % LANES).is_empty() else 0

func _v_mark(c: int) -> bool:
	return battle.marks[c] if _view.is_empty() else _view["marks"][c]

func _style_tag(id: String) -> String:
	var st: String = Battle.STYLE.get(id, "")
	return Battle.STYLE_NAME[st] if st != "" else ""

func _status_list(u: Dictionary) -> String:
	var st: Array = []
	if u["shield"]:
		st.append("Khiên")
	if u["stun"]:
		st.append("Choáng")
	if u["web"]:
		st.append("Tơ")
	if u["poison"] != null:
		st.append("%s %d" % ["Huyết Độc" if u["poison"]["vampiric"] else "Độc", u["poison"]["turns"]])
	if u["evolve_ready"]:
		st.append("Sắp tiến hoá")
	if u.get("lent", false):
		st.append("Mượn")
	return " · ".join(st)

# ------------------------------------------------------------------ drawing the state

func _refresh() -> void:
	if battle == null:
		return
	var b := battle
	var ps: String = _status_summoner(Battle.P)
	var es: String = _status_summoner(Battle.E)
	enemy_l.text = "%s  ♥%d%s" % [b.enemy_name, _vhp(Battle.E), es]
	if b.army >= 0:
		enemy_l.text += "   quân dự bị %d" % b.army
	player_l.text = "Bạn  ♥%d%s" % [_vhp(Battle.P), ps]
	enemy_bar.max_value = b.max_hp[Battle.E]
	enemy_bar.value = _vhp(Battle.E)
	player_bar.max_value = b.max_hp[Battle.P]
	player_bar.value = _vhp(Battle.P)
	for t in _pulse_tweens:
		t.kill()
	if not _pulse_tweens.is_empty():
		for k in cells:
			cells[k].modulate = Color.WHITE
	_pulse_tweens.clear()
	turn_l.text = "%s · tầng %d   Lượt %d   Bài %d   Đồng %d" % [Defs.ACTS[mini(run.act, 2)]["name"], run.floor_i + 1, b.turn, b.deck.size() + b.discard.size(), run.coins]
	if b.turn >= Defs.MOON_ROUND:
		turn_l.text += " · TRĂNG MÁU"

	var pv: Dictionary = b.preview() if b.phase == "player" and not _anim else {}
	var warn: Array = []
	if not b.boss_intent.is_empty():
		var bi: Dictionary = b.boss_intent
		var bt: String = {"candles": "Lửa Nến", "plague_row": "Rao Dịch", "push": "Đẩy lùi"}.get(bi["kind"], bi["kind"])
		warn.append("! Trùm: %s" % bt)
	if pv.is_empty():
		forecast_l.text = "  ".join(warn)
	else:
		var hp_after: Array = pv["hp_after"]
		forecast_l.text = "→ ♥%d : ♥%d%s  %s" % [hp_after[0], hp_after[1],
			"  THẮNG" if pv["win"] else ("  THUA" if pv["lose"] else ""), "  ".join(warn)]

	var lanes_ok: Array = []
	var cost := 0
	var have := 0
	if state == "card":
		var c := b.find_card(sel_cid)
		cost = b.card_cost(c)
		have = b.blood_of(sacs)
		if have >= cost:
			lanes_ok = b.lanes_for(sel_cid, sacs)
	elif state == "spell":
		var c2 := b.find_card(sel_cid)
		cost = b.card_cost(c2)
		have = b.blood_of(sacs)
		lanes_ok = b.spell_targets(c2, targets)
	var move_ok: Array = b.move_targets(move_uid) if state == "move" else []

	for l in LANES:
		var qs := _vq(l)
		var qcell: PanelContainer = cells["q%d" % l]
		if qs.is_empty():
			_clear(qcell)
			_style(qcell, C_EMPTY.darkened(0.3), C_EMPTY, 1)
		else:
			_style(qcell, C_QUEUE, Color(0.6, 0.3, 0.3), 1)
			_fill_queue(qcell, qs, "")

	for c in CELLS:
		var lp: Dictionary = pv["lanes"][c] if not pv.is_empty() else {}
		var cell: PanelContainer = cells["c%d" % c]
		var row := c / LANES
		var eu := _vu(Battle.E, c)
		var pu := _vu(Battle.P, c)
		var empty_bg := C_MID if row == 2 else (C_EMPTY.darkened(0.12) if row < 2 else C_EMPTY)
		if row == b.flood_row:
			empty_bg = Color(0.12, 0.22, 0.38)
		elif row == b.flood_warn:
			empty_bg = empty_bg.lerp(Color(0.12, 0.22, 0.38), 0.45)
		var border := empty_bg.lightened(0.15)
		var bw := 1
		if c == b.root_warn:
			border = Color(0.75, 0.55, 0.3)
			bw = 3
		if (state == "card" or state == "spell") and not pu.is_empty() and pu["uid"] in sacs:
			border = C_SAC
			bw = 4
		elif state == "spell" and c in targets:
			border = C_SEL
			bw = 4
		elif (state == "card" or state == "spell") and c in lanes_ok:
			border = C_OK
			bw = 3
		elif state == "card" and not pu.is_empty() and have < cost:
			border = Color(1.0, 0.55, 0.5)
			bw = 2
		elif state == "move" and not pu.is_empty() and pu["uid"] == move_uid:
			border = C_MOVE
			bw = 4
		elif state == "move" and c in move_ok:
			border = C_MOVE
			bw = 2
		if not eu.is_empty():
			_style(cell, C_ENEMY, border if bw > 1 else C_ENEMY.lightened(0.3), bw)
			_fill_unit(cell, eu, lp.get("theirs", {}) if not lp.is_empty() else {})
		elif not pu.is_empty():
			if bw == 1:
				border = C_PLAYER.lightened(0.3)
			_style(cell, C_PLAYER, border, bw)
			_fill_unit(cell, pu, lp.get("mine", {}) if not lp.is_empty() else {})
		else:
			_clear(cell)
			var tid := _v_tile(c)
			var tile_text := ""
			if tid != "":
				empty_bg = TILE_COL.get(tid, Color(0.3, 0.3, 0.3))
				if tid == "candle" and not _v_lit(c):
					empty_bg = empty_bg.darkened(0.5)
					tile_text = "Nến (đã tắt)"
				else:
					tile_text = TILE_LABEL.get(tid, Defs.tile_def(tid)["name"])
				var td := _v_tile_data(c)
				if td.has("pair"):
					tile_text += " → L%d" % (int(td["pair"]) % LANES + 1)
				if td.has("ttl"):
					tile_text += "  ·%d" % int(td["ttl"])
				if Defs.tile_has_hp(tid):
					tile_text += "  ♥%d" % int(td.get("hp", Defs.tile_max_hp(tid)))
				if bw == 1:
					border = empty_bg.lightened(0.35)
			if _v_mark(c):
				_style(cell, Color(0.32, 0.08, 0.1), border if bw > 1 else Color(0.7, 0.2, 0.22), maxi(bw, 2))
				var ml := _txt("Vết Máu · vào: +1 ♥" + ("\n" + tile_text if tile_text != "" else ""), 12, Color(1, 0.55, 0.55), true, HORIZONTAL_ALIGNMENT_CENTER)
				ml.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(ml)
			else:
				_style(cell, empty_bg, border, bw)
				if tile_text != "":
					var tl := _txt(tile_text, 12, Color(1, 0.9, 0.65), true, HORIZONTAL_ALIGNMENT_CENTER)
					tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					cell.add_child(tl)
			if border == C_OK or (state == "move" and c in move_ok):
				_pulse(cell)

	# hand
	_clear(hand_box)
	_hand_panels.clear()
	for c in b.hand:
		var p := _block(CARD)
		var cid: int = c["cid"]
		var playable: bool = b.can_play_card(cid)["ok"]
		_fill_card(p, c, playable, state == "card" and sel_cid == cid)
		p.gui_input.connect(_on_card_input.bind(cid))
		p.mouse_entered.connect(_on_card_hover.bind(cid))
		p.mouse_entered.connect(_card_lift.bind(p, true))
		p.mouse_exited.connect(_card_lift.bind(p, false))
		hand_box.add_child(p)
		_hand_panels[cid] = p

	end_btn.disabled = busy or _anim or b.phase != "player"
	var can_pick: bool = b.can_draw and b.phase == "player" and not busy and not _anim
	var n_deck: int = b.deck.size()
	var n_all: int = n_deck + b.discard.size()
	_paint_pile(deck_pile, n_all, str(n_deck), ("+%d bỏ" % b.discard.size()) if b.discard.size() > 0 else ("rút" if can_pick else ""), can_pick and n_all > 0)
	var n_acolyte: int = b.acolyte_left
	_paint_pile(acolyte_pile, n_acolyte, "∞" if n_acolyte < 0 else str(n_acolyte), "rút" if can_pick and n_acolyte != 0 else "", can_pick and n_acolyte != 0)
	prompt_l.text = _prompt()

const PILE := Vector2(90, CARD.y - 6)

## One deck pile: 2 offset card-back layers + a front face (name, card count, sub line). Click to draw when drawing is allowed.
func _make_pile(title: String, kind: String, col: Color) -> Dictionary:
	var root := Control.new()
	root.custom_minimum_size = PILE + Vector2(6, 6)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var layers: Array = []
	for i in 2:
		var lp := PanelContainer.new()
		lp.position = Vector2(6 - i * 3, 6 - i * 3)
		lp.size = PILE
		lp.add_theme_stylebox_override("panel", _flat(col.darkened(0.45 - i * 0.15), Color(0.05, 0.04, 0.03), 1, 0))
		root.add_child(lp)
		layers.append(lp)
	var front := PanelContainer.new()
	front.size = PILE
	root.add_child(front)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	front.add_child(v)
	v.add_child(_txt(title, 13, Color(1, 0.9, 0.7), true, HORIZONTAL_ALIGNMENT_CENTER))
	var cnt := _txt("0", 34, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	cnt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	cnt.add_theme_constant_override("outline_size", 4)
	v.add_child(cnt)
	var sub := _txt("", 11, Color(0.85, 0.85, 0.8), false, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(sub)
	_ignore_mouse(front)
	for lp in layers:
		_ignore_mouse(lp)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
			_draw_pick(kind))
	root.mouse_entered.connect(_on_pile_hover.bind(kind))
	root.mouse_entered.connect(_card_lift.bind(root, true))
	root.mouse_exited.connect(_card_lift.bind(root, false))
	return {"root": root, "front": front, "layers": layers, "count": cnt, "sub": sub, "col": col, "kind": kind}

## n: real card count (-1 = unlimited); active: drawing from this pile is currently allowed.
func _paint_pile(p: Dictionary, n: int, count_text: String, sub_text: String, active: bool) -> void:
	var col: Color = p["col"]
	var empty := n == 0
	(p["front"] as PanelContainer).add_theme_stylebox_override("panel",
		_flat(col.darkened(0.5) if empty else col, C_OK if active else Color(0.55, 0.45, 0.3), 3 if active else 2, 4))
	(p["layers"][0] as Control).visible = n < 0 or n >= 3
	(p["layers"][1] as Control).visible = n < 0 or n >= 2
	(p["count"] as Label).text = count_text
	(p["count"] as Label).add_theme_color_override("font_color", Color(1, 0.5, 0.45) if empty else Color.WHITE)
	(p["sub"] as Label).text = sub_text
	var root: Control = p["root"]
	root.modulate = Color.WHITE
	root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if active else Control.CURSOR_ARROW
	if active:
		_pulse(root)

func _on_pile_hover(kind: String) -> void:
	if battle == null:
		return
	if kind == "deck":
		var t := "[font_size=20][b]Bộ bài[/b][/font_size]\nCòn [b]%d[/b] thẻ để rút" % battle.deck.size()
		if not battle.discard.is_empty():
			t += ", [b]%d[/b] thẻ trong chồng bỏ (trộn lại khi hết bài)" % battle.discard.size()
		t += ".\n"
		if battle.can_draw:
			t += "[color=#9f9]Nhấp để rút 1 thẻ (thay cho lấy Tín Đồ).[/color]"
		_set_info("", t)
	else:
		var left_t := "vô hạn" if battle.acolyte_left < 0 else "còn [b]%d[/b] thẻ" % battle.acolyte_left
		var t2 := "[font_size=20][b]%s[/b][/font_size]\nBộ Tín Đồ %s (mỗi trận %d): thẻ miễn phí, không đặc tính, ⚔ %d ♥ %d.\n" % [Defs.cname("acolyte"), left_t, Battle.ACOLYTE_DECK, Defs.CREATURES["acolyte"]["atk"], Defs.CREATURES["acolyte"]["hp"]]
		if battle.acolyte_left == 0:
			t2 += "[color=#f88]Đã hết Tín Đồ trong trận này.[/color]"
		elif battle.can_draw:
			t2 += "[color=#9f9]Nhấp để lấy 1 Tín Đồ (thay cho rút bài).[/color]"
		_set_info("acolyte", t2)

func _status_summoner(side: int) -> String:
	var sp = battle.summoner_poison[side]
	if sp == null:
		return ""
	return "   [%s %d]" % ["Huyết Độc" if sp["vampiric"] else "Trúng Độc", sp["turns"]]

func _traits_line(innate: Array, slots: Array) -> String:
	var parts: Array = []
	for t in innate:
		parts.append(Defs.tname(t))
	for t in slots:
		if t != "":
			parts.append("+" + Defs.tname(t))
	return ", ".join(parts)

func _unit_text(u: Dictionary, strike: Dictionary) -> String:
	var lines: Array = []
	lines.append(Defs.cname(u["id"]))
	lines.append("Công %d · Máu %d/%d" % [u["atk"], u["hp"], u["max_hp"]])
	var tr := _traits_line(u["innate"], u["slots"])
	if tr != "":
		lines.append(tr)
	var st: Array = []
	if u["shield"]:
		st.append("Khiên")
	if u["stun"]:
		st.append("Choáng")
	if u["web"]:
		st.append("Tơ")
	if u["poison"] != null:
		st.append("%s %d" % ["Huyết Độc" if u["poison"]["vampiric"] else "Độc", u["poison"]["turns"]])
	if u["evolve_ready"]:
		st.append("Sắp tiến hoá")
	if u.get("lent", false):
		st.append("Mượn")
	if not st.is_empty():
		lines.append("[" + ", ".join(st) + "]")
	if not strike.is_empty():
		lines.append(_strike_text(strike, u["side"]))
	return "\n".join(lines)

func _strike_text(s: Dictionary, side: int) -> String:
	if s.get("stun", false):
		return "↯ bỏ lượt (choáng)"
	if s.get("blocked", false):
		return "→ bị chặn"
	if s["target"] == "summoner":
		return "→ %s -%d" % ["Địch" if side == Battle.P else "Bạn", s["dmg"]]
	if s["target"] == "unit":
		return "→ -%d%s" % [s["dmg"], " (giết)" if s["kill"] else ""]
	if s["target"] == "tile":
		return "→ địa hình -%d%s" % [s["dmg"], " (vỡ)" if s["kill"] else ""]
	return ""

func _card_text(c: Dictionary) -> String:
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var cost: int = d["cost"]
	var lines: Array = []
	lines.append(d["name"])
	lines.append("HIẾN TẾ %d" % cost if cost > 0 else "Miễn phí")
	lines.append("Công %d · Máu %d" % [d["atk"], d["hp"]])
	var tr := _traits_line(d["innate"], c["slots"])
	if tr != "":
		lines.append(tr)
	if d["marked"]:
		lines.append("(có dấu: truyền được)")
	if c.get("lent", false):
		lines.append("(mượn)")
	return "\n".join(lines)

func _prompt() -> String:
	var b := battle
	if b.phase == "over":
		return "Trận đã kết thúc."
	if b.phase != "player":
		return ""
	match state:
		"card":
			var c := b.find_card(sel_cid)
			var cost := b.card_cost(c)
			var have := b.blood_of(sacs)
			var hc := b.card_hp_cost(c)
			var hs := (" Huyết Giá: mất %d ♥ Triệu Hồi Sư." % hc) if hc > 0 else ""
			var rites: Array = b.card_rites(c)
			if not rites.is_empty():
				var rt: Array = []
				for p in c.get("pacts", []):
					if p["kind"] == "ritual":
						rt.append(Defs.MUTATIONS.get(p["for"], {}).get("rite_text", "?"))
				hs += " Nghi Lễ: %s" % " ".join(rt)
			if have < cost:
				return "%s · hiến tế %d/%d" % [Defs.cname(c["id"]), have, cost]
			return "%s · chọn ô viền xanh.%s" % [Defs.cname(c["id"]), hs]
		"move":
			return "Di chuyển %s → ô viền xanh" % Defs.cname(b.unit(move_uid)["id"])
		"spell":
			var sc := b.find_card(sel_cid)
			var sd: Dictionary = Defs.SPELLS[sc["id"]]
			var need: int = Defs.SPELL_TARGETS[sd["target"]]
			if targets.size() < need:
				return "%s · mục tiêu %d/%d" % [sd["name"], targets.size(), need]
			return "%s · hiến tế %d/%d" % [sd["name"], b.blood_of(sacs), b.card_cost(sc)]
	if b.can_draw:
		return "Nhấp một bộ bài cạnh tay bài: Bộ bài hoặc Tín Đồ"
	return ""

# ------------------------------------------------------------------ hover details

func _on_cell_hover(c: int) -> void:
	if battle == null:
		return
	var u := battle.unit_at(Battle.P, c)
	if u.is_empty():
		u = battle.unit_at(Battle.E, c)
	var tid := battle.tile_id(c)
	var tile_t := ""
	if tid != "":
		var tdef := Defs.tile_def(tid)
		var hp_t := (" (♥ %d/%d)" % [battle.tile_hp(c), Defs.tile_max_hp(tid)]) if Defs.tile_has_hp(tid) else ""
		tile_t = "[color=#fc6][b]%s[/b]%s%s: %s[/color]" % [tdef["name"], " (đã tắt)" if tid == "candle" and not battle.is_lit_candle(c) else "", hp_t, tdef["text"]]
		if battle.is_wall(c):
			tile_t += "\n[color=#ca8]Tường mềm: ô trống nên chặn đòn đánh trong làn và nhận sát thương. Hết máu thì vỡ.[/color]"
	if battle.flood_row == c / LANES:
		tile_t += ("\n" if tile_t != "" else "") + "[color=#8cf]Nước ngập: sinh vật ở hàng này mất 1 máu đầu lượt phe nó.[/color]"
	if u.is_empty():
		if tile_t != "":
			_set_info("", tile_t)
		return
	var extra := battle.evolution_progress(u)
	var bn: int = battle.bonus(u)
	if bn > 0:
		extra = "Công hiện tại %d + %d (Yểm Trợ %d, Nến %d, Bầy Đàn %d)." % [u["atk"], bn, battle.support_bonus(u), battle.candle_bonus(u), battle.pack_bonus(u)] + ("\n" + extra if extra != "" else "")
	if tile_t != "":
		extra = tile_t + ("\n" + extra if extra != "" else "")
	var st: String = Battle.STYLE.get(u["id"], "")
	if st != "":
		extra = Battle.STYLE_TEXT[st] + ("\n" + extra if extra != "" else "")
	extra = _pact_text(u) + extra
	if u.get("marked", false):
		extra = "[color=#e8a]Đã khắc Dấu.[/color]\n" + extra
	_show_info(u["id"], u["innate"], u["slots"], extra)

func _pact_text(x: Dictionary) -> String:
	var t := ""
	for p in x.get("pacts", []):
		var line: String = Defs.PACTS[p["kind"]]["name"]
		if p["kind"] == "ritual":
			line += ": " + String(Defs.MUTATIONS.get(p.get("for", ""), {}).get("rite_text", ""))
		t += "[color=#f9c]Khế ước %s (%s).[/color]\n" % [line, Defs.tname(p.get("for", ""))]
	return t

func _on_queue_hover(lane: int) -> void:
	var qs := battle.queue_for_lane(lane)
	if qs.is_empty():
		return
	var d: Dictionary = Defs.CREATURES[qs[0]["id"]]
	_show_info(qs[0]["id"], d["innate"], ["", ""], "Sẽ vào hậu trận địch làn %d ở lượt địch nếu ô trống." % (lane + 1))

func _on_card_hover(cid: int) -> void:
	var c := battle.find_card(cid)
	if c.is_empty():
		return
	var r: Dictionary = battle.can_play_card(cid)
	if Defs.is_spell(c["id"]):
		var sd: Dictionary = Defs.SPELLS[c["id"]]
		var t := "[b]%s[/b] (phép) · giá %d%s\n%s" % [sd["name"], sd["cost"], (" · ♥%d" % sd["hp_cost"]) if sd.get("hp_cost", 0) > 0 else "", sd["text"]]
		if not r["ok"]:
			t += "\n[color=#f88]%s[/color]" % r["reason"]
		_set_info("", t)
		return
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var st: String = Battle.STYLE.get(c["id"], "")
	var extra: String = Battle.STYLE_TEXT[st] if st != "" else ""
	var cs := Defs.card_stats(c)
	var changed: bool = not c.get("pacts", []).is_empty() or c.has("buff") or int(c.get("hp_loss", 0)) > 0
	if changed:
		extra = "[color=#fd8]Thẻ này: ⚔%d ♥%d · hiến %d[/color]\n" % [cs["atk"], cs["hp"], cs["cost"]] + _pact_text(c) + extra
	if c.get("marked", false):
		extra = "[color=#e8a]Đã khắc Dấu.[/color]\n" + extra
	if not r["ok"]:
		extra += ("\n" if extra != "" else "") + "[color=#f88]%s[/color]" % r["reason"]
	_show_info(c["id"], d["innate"], c["slots"], extra)

func _show_info(id: String, innate: Array, slots: Array, extra: String) -> void:
	var d: Dictionary = Defs.CREATURES[id]
	var hc := Defs.hp_cost(id)
	var price := ("Huyết Giá %d ♥" % hc) if hc > 0 else ("Hiến tế %d" % d["cost"])
	var t := "[font_size=20][b]%s[/b][/font_size]\n[color=#fd8]⚔ %d[/color]   [color=#f88]♥ %d[/color]   [color=#ccc]%s[/color]\n" % [d["name"], d["atk"], d["hp"], price]
	if d["marked"]:
		t += "[color=#e8a]✦ Dấu: truyền đặc tính khi bị hiến[/color]\n"
	for tid in innate:
		t += "[color=#fc8][b]%s[/b][/color] %s\n" % [Defs.tname(tid), Defs.TRAITS[tid]["text"]]
	for tid in slots:
		if tid != "":
			t += "[color=#c9f][b]+%s[/b][/color] %s\n" % [Defs.tname(tid), Defs.TRAITS[tid]["text"]]
	for ev in Defs.EVO:
		if ev["from"] == id:
			t += "[color=#999]→ %s: %s + %s[/color]\n" % [Defs.cname(ev["to"]), Defs.tname(ev["needs"]), Defs.EVO_TRIGGER_TEXT[ev["trigger"]] % ev["count"]]
	if extra != "":
		t += extra + "\n"
	t += "[color=#777][i]%s[/i][/color]" % d.get("flavor", "")
	_set_info(id, t)

# ------------------------------------------------------------------ input

func _unhandled_input(e: InputEvent) -> void:
	if busy or modal.visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE:
			_end_turn()
		elif e.keycode == KEY_ESCAPE:
			_reset_selection()
			_refresh()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		_reset_selection()
		_refresh()

func _on_card_input(e: InputEvent, cid: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		click_card(cid)

func _on_cell_input(e: InputEvent, c: int) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			click_cell(c)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_reset_selection()
			_refresh()

func _reset_selection() -> void:
	state = "idle"
	sel_cid = -1
	sacs = []
	targets = []
	move_uid = -1

func _say(msg: String) -> void:
	prompt_l.text = msg
	_log("[color=#f99]%s[/color]" % msg)

func click_card(cid: int) -> void:
	if busy or battle.phase != "player":
		return
	if (state == "card" or state == "spell") and sel_cid == cid:
		_reset_selection()
		_refresh()
		return
	var r: Dictionary = battle.can_play_card(cid)
	if not r["ok"]:
		_reset_selection()
		_refresh()
		_say(r["reason"])
		return
	_reset_selection()
	var c := battle.find_card(cid)
	state = "spell" if battle.is_spell_card(c) else "card"
	sel_cid = cid
	_refresh()
	if state == "spell":
		await _try_cast()

## Spell card: casts automatically once it has enough targets and blood.
func _try_cast() -> void:
	var c := battle.find_card(sel_cid)
	if c.is_empty():
		return
	var need: int = Defs.SPELL_TARGETS[Defs.SPELLS[c["id"]]["target"]]
	if targets.size() < need or battle.blood_of(sacs) < battle.card_cost(c):
		return
	var reason: String = battle.validate_cast(sel_cid, targets, sacs)
	if reason != "":
		_say(reason)
		return
	var cid := sel_cid
	var ts := targets.duplicate()
	var ss := sacs.duplicate()
	_reset_selection()
	_view = _snapshot()
	var res: Dictionary = battle.cast_spell(cid, ts, ss)
	if res["ok"]:
		_apply(res["events"])
	else:
		_view = {}
		_refresh()
		_say(res["reason"])

func click_cell(lane: int) -> void:
	if busy or battle.phase != "player":
		return
	var u := battle.unit_at(Battle.P, lane)
	match state:
		"spell":
			var sc := battle.find_card(sel_cid)
			var need: int = Defs.SPELL_TARGETS[Defs.SPELLS[sc["id"]]["target"]]
			if targets.size() < need:
				if lane in battle.spell_targets(sc, targets):
					targets.append(lane)
					_refresh()
					await _try_cast()
				else:
					_say("Mục tiêu không hợp lệ cho %s." % Defs.cname(sc["id"]))
				return
			if u.is_empty():
				_say("Chọn sinh vật của bạn làm vật hiến tế.")
				return
			if u["uid"] in sacs:
				sacs.erase(u["uid"])
			else:
				sacs.append(u["uid"])
			_refresh()
			await _try_cast()
		"card":
			var c := battle.find_card(sel_cid)
			var cost := battle.card_cost(c)
			var have := battle.blood_of(sacs)
			if not u.is_empty() and u["uid"] in sacs:
				if have >= cost and lane in battle.lanes_for(sel_cid, sacs):
					await _place(lane)
				else:
					sacs.erase(u["uid"])
					_refresh()
				return
			if not u.is_empty():
				if have < battle.max_cost(c):
					sacs.append(u["uid"])
					_refresh()
				elif cost == 0:
					_say("Ô này đang có sinh vật. Thẻ không hiến tế cần ô trống.")
				else:
					_say("Đã đủ %d máu. Nhấp lại một vật để bỏ chọn." % cost)
				return
			if have < cost:
				_say("Cần đủ %d máu hiến tế trước (đang có %d)." % [cost, have])
				return
			await _place(lane)
		"move":
			if u.is_empty():
				if lane in battle.move_targets(move_uid):
					_view = _snapshot()
					var res: Dictionary = battle.move_unit(move_uid, lane)
					_reset_selection()
					if res["ok"]:
						_apply(res["events"])
					else:
						_refresh()
						_say(res["reason"])
				else:
					_say("Chỉ được sang ô kề đang trống (hàng giữa hoặc hàng của bạn).")
				return
			if u["uid"] == move_uid:
				_reset_selection()
				_refresh()
				return
			_try_select_move(u)
		_:
			if not u.is_empty():
				_try_select_move(u)

func _try_select_move(u: Dictionary) -> void:
	var r: Dictionary = battle.can_move(u["uid"])
	if not r["ok"]:
		_reset_selection()
		_refresh()
		_say(r["reason"])
		return
	_reset_selection()
	state = "move"
	move_uid = u["uid"]
	_refresh()

## Ask the chain of trait transfer / mutation / slot choices, then play the card.
func _place(lane: int) -> void:
	var card := battle.find_card(sel_cid)
	var why: String = battle.validate_play(sel_cid, lane, sacs, {})
	if why != "":
		_say("Không đặt được ở đây: " + why)
		return
	busy = true
	var tr: Dictionary = {}
	var opts: Array = battle.transfer_options(card, sacs)
	if not opts.is_empty():
		var choices: Array = []
		for t in opts:
			choices.append({"id": t, "label": Defs.tname(t), "desc": Defs.TRAITS[t]["text"], "icon": "✦", "col": Color(0.65, 0.5, 0.9)})
		choices.append({"id": "__none", "label": "Không truyền", "icon": "→", "col": Color(0.45, 0.45, 0.5)})
		var pick: String = await ask("Truyền đặc tính → %s" % Defs.cname(card["id"]), "", choices, "transfer")
		if pick == "__cancel":
			busy = false
			_refresh()
			return
		if pick != "__none":
			var plan: Dictionary = battle.transfer_plan(card, pick)
			tr = {"trait": pick, "mutate": false, "slot": -1}
			if plan["mutation"]:
				var mopts: Array = []
				for m in plan["mut_options"]:
					var mp: Dictionary = battle.transfer_plan(card, pick, m)
					mopts.append({"id": "m:" + m, "label": Defs.tname(m), "desc": "%s + %s · %s" % [Defs.tname(pick), Defs.tname(mp["partner"]), Defs.TRAITS[m]["text"]],
						"icon": "✦", "col": Color(0.95, 0.4, 0.65)})
				mopts.append({"id": "decline", "label": "Truyền thường", "icon": "→", "col": Color(0.45, 0.45, 0.5)})
				var ans: String = await ask("Đột biến!", "[color=#aaa]Cặp đặc tính hòa làm một, giữ vĩnh viễn.[/color]", mopts, "mutation")
				if ans == "__cancel":
					busy = false
					_refresh()
					return
				if ans.begins_with("m:"):
					var mid := ans.substr(2)
					plan = battle.transfer_plan(card, pick, mid)
					tr["mutate"] = true
					tr["mut"] = mid
					var pk: String = await _ask_pact(Defs.cname(card["id"]), mid)
					if pk == "__cancel":
						busy = false
						_refresh()
						return
					tr["pact"] = pk
					if plan["mut_slot"] < 0:
						var sl := await _ask_slot(card, "Chọn ô để %s thay thế" % Defs.tname(mid), false)
						if sl == -9:
							busy = false
							_refresh()
							return
						tr["slot"] = sl
			if not tr["mutate"] and plan["plain_slot"] < 0:
				var sl2 := await _ask_slot(card, "Cả hai ô đã đầy: chọn ô bị thay bằng %s" % Defs.tname(pick), true)
				if sl2 == -9:
					busy = false
					_refresh()
					return
				if sl2 == -2:
					tr = {}
				else:
					tr["slot"] = sl2
	var cid := sel_cid
	var s := sacs.duplicate()
	_reset_selection()
	_view = _snapshot()
	var res: Dictionary = battle.play_card(cid, lane, s, tr)
	busy = false
	if not res["ok"]:
		_refresh()
		_say(res["reason"])
		return
	_apply(res["events"])

## Ask for a pact for mutation / evolution `mut`.
func _ask_pact(who: String, mut: String, cancellable := true) -> String:
	var opts: Array = []
	var desc := {"blood": "+1 máu hiến tế", "flesh": "-1⚔  -1♥",
		"ritual": String(Defs.MUTATIONS.get(mut, {}).get("rite_text", "")) + " (thiếu: +2)"}
	var icon := {"blood": "+1", "flesh": "-1", "ritual": "✦"}
	var col := {"blood": Color(0.8, 0.25, 0.25), "flesh": Color(0.6, 0.6, 0.65), "ritual": Color(0.75, 0.45, 0.85)}
	for k in ["blood", "flesh", "ritual"]:
		opts.append({"id": k, "label": Defs.PACTS[k]["name"], "desc": desc[k], "icon": icon[k], "col": col[k]})
	return await ask("Khế ước · %s nhận %s" % [who, Defs.tname(mut)], "[color=#aaa]Giữ vĩnh viễn, gỡ ở Lửa Trại.[/color]", opts, "pact", cancellable)

func _ask_slot(card: Dictionary, title: String, allow_skip: bool) -> int:
	var opts: Array = []
	for i in 2:
		var cur: String = card["slots"][i]
		opts.append({"id": str(i), "label": "Ô %d: %s" % [i + 1, Defs.tname(cur) if cur != "" else "(trống)"]})
	if allow_skip:
		opts.append({"id": "skip", "label": "Không truyền"})
	var a: String = await ask(title, "", opts, "slot")
	if a == "__cancel":
		return -9
	if a == "skip":
		return -2
	return int(a)

func _end_turn() -> void:
	if busy or battle.phase != "player":
		return
	_reset_selection()
	_view = _snapshot()
	_apply(battle.end_turn())

# ------------------------------------------------------------------ dialogs

## options: [{id, label}]. Returns the id, or "__cancel" if cancellable and the player cancels.
## options: [{id, label, desc?, icon?, col?, card?, disabled?}]. Cards are drawn as cards, everything else as icon tiles.
## Returns the id, or "__cancel" if cancellable and the player cancels.
func ask(title: String, body: String, options: Array, kind: String = "", cancellable := true, header: Control = null) -> String:
	if selftest:
		return _auto_answer(kind, options)
	for ch in modal_box.get_children():
		modal_box.remove_child(ch)
		ch.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	modal_box.add_child(head)
	var tl := _txt(title, 24, Color(1, 0.85, 0.5), true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if run != null and run.rogue and kind in ["reward", "shop", "camp", "event", "engrave", "pick", "deck"]:
		head.add_child(_run_chips())
	if header != null:
		modal_box.add_child(header)
	if body != "":
		var bl := RichTextLabel.new()
		bl.bbcode_enabled = true
		bl.fit_content = true
		bl.text = body
		bl.custom_minimum_size = Vector2(900, 0)
		bl.add_theme_font_size_override("normal_font_size", 15)
		bl.add_theme_font_size_override("bold_font_size", 15)
		if body.length() > 400:
			bl.fit_content = false
			bl.custom_minimum_size = Vector2(900, 440)
		modal_box.add_child(bl)
	if kind == "map":
		modal.visible = true
		await modal_done
		return _modal_result
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	flow.custom_minimum_size = Vector2(900, 0)
	var n_cards := 0
	for o in options:
		if o.has("card"):
			n_cards += 1
	if n_cards > 14 or options.size() > 15:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(920, 470)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.add_child(flow)
		modal_box.add_child(sc)
	else:
		modal_box.add_child(flow)
	for o in options:
		flow.add_child(_option_view(o))
	if cancellable:
		var cb := _button("Đóng" if kind == "deck" else "Huỷ", _modal_pick.bind("__cancel"))
		cb.custom_minimum_size = Vector2(120, 34)
		cb.size_flags_horizontal = Control.SIZE_SHRINK_END
		modal_box.add_child(cb)
	modal.visible = true
	await modal_done
	return _modal_result

## Run stats: HP bar + Ancient Coins + card count.
func _run_chips() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(_txt("♥ %d/%d" % [run.hp_run, run.max_hp_run], 16, Color(1, 0.5, 0.5), true))
	var bar := _hp_bar(Color(0.3, 0.6, 0.95))
	bar.max_value = run.max_hp_run
	bar.value = run.hp_run
	h.add_child(bar)
	h.add_child(_chip("Đồng %d" % run.coins, Color(0.75, 0.6, 0.2)))
	h.add_child(_chip("Bài %d" % run.deck.size(), Color(0.4, 0.4, 0.5)))
	return h

func _chip(t: String, col: Color) -> Control:
	var p := PanelContainer.new()
	var s := _flat(col.darkened(0.55), col, 1, 4)
	s.set_corner_radius_all(10)
	s.content_margin_left = 10
	s.content_margin_right = 10
	p.add_theme_stylebox_override("panel", s)
	p.add_child(_txt(t, 14, col.lightened(0.4), true))
	return p

## Round icon with a glyph.
func _icon(glyph: String, col: Color, sz: float) -> Control:
	var p := PanelContainer.new()
	var s := _flat(col.darkened(0.35), col.lightened(0.3), 2, 0)
	s.set_corner_radius_all(int(sz / 2))
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(sz, sz)
	var l := _txt(glyph, int(sz * 0.42), Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

func _option_view(o: Dictionary) -> Control:
	var dis: bool = o.get("disabled", false)
	if o.has("card"):
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		var p := _block(CARD * 1.15)
		_fill_card(p, o["card"], not dis or o["id"] == "x", false)
		v.add_child(p)
		if String(o.get("label", "")) != "":
			var l := _txt(o["label"], 13, Color(1, 0.85, 0.5) if not dis else Color(0.6, 0.6, 0.6), true, HORIZONTAL_ALIGNMENT_CENTER)
			l.custom_minimum_size = Vector2(CARD.x * 1.15, 0)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		p.tooltip_text = _card_tip(o["card"])
		if not dis:
			p.gui_input.connect(_opt_input.bind(o["id"]))
			p.mouse_entered.connect(_card_lift.bind(p, true))
			p.mouse_exited.connect(_card_lift.bind(p, false))
		return v
	var col: Color = o.get("col", Color(0.45, 0.45, 0.55))
	var t := PanelContainer.new()
	t.custom_minimum_size = Vector2(210, 84)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	_style(t, col.darkened(0.6) if not dis else Color(0.13, 0.13, 0.14), col if not dis else Color(0.3, 0.3, 0.3), 2, 8)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	t.add_child(h)
	if o.has("icon"):
		var ic := _icon(o["icon"], col if not dis else Color(0.35, 0.35, 0.35), 48)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
	var v2 := VBoxContainer.new()
	v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v2)
	var lb := _txt(o.get("label", ""), 15, Color.WHITE if not dis else Color(0.55, 0.55, 0.55), true)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(130, 0)
	v2.add_child(lb)
	if String(o.get("desc", "")) != "":
		var dl := _txt(o["desc"], 12, Color(0.8, 0.8, 0.85) if not dis else Color(0.5, 0.5, 0.5))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(130, 0)
		v2.add_child(dl)
	_ignore_mouse(h)
	if not dis:
		t.gui_input.connect(_opt_input.bind(o["id"]))
		t.mouse_entered.connect(func(): t.modulate = Color(1.25, 1.25, 1.25))
		t.mouse_exited.connect(func(): t.modulate = Color.WHITE)
	return t

func _opt_input(e: InputEvent, id: String) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_modal_pick(id)
	elif e is InputEventScreenTouch and e.pressed:
		_modal_pick(id)

## Tooltip when hovering a card in a dialog.
func _card_tip(c: Dictionary) -> String:
	if Defs.is_spell(c["id"]):
		return "%s (phép)\n%s" % [Defs.cname(c["id"]), Defs.SPELLS[c["id"]]["text"]]
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var lines: Array = [d["name"]]
	for t in d["innate"]:
		lines.append("%s: %s" % [Defs.tname(t), Defs.TRAITS[t]["text"]])
	for t in c.get("slots", []):
		if t != "":
			lines.append("+%s: %s" % [Defs.tname(t), Defs.TRAITS[t]["text"]])
	var st: String = Battle.STYLE.get(c["id"], "")
	if st != "":
		lines.append(Battle.STYLE_TEXT[st])
	return "\n".join(lines)

func _set_info(art_id: String, text: String) -> void:
	var tex: Texture2D = _art(art_id) if art_id != "" else null
	info_art.texture = tex
	info_art.visible = tex != null
	info_l.text = text

func _modal_pick(id: String) -> void:
	_modal_result = id
	modal.visible = false
	modal_done.emit()

# ------------------------------------------------------------------ applying events

## Replays events with animations. The board is drawn from _view (a snapshot taken before the action),
## updated event by event, so intermediate states are always correct.
func _apply(events: Array) -> void:
	if (selftest and not _animbot) or _shot_path != "":
		for e in events:
			var t := _describe(e)
			if t != "":
				_log(t)
		_view = {}
		_refresh()
		if battle.phase == "over":
			_battle_over()
		else:
			await _resolve_pacts()
		return
	var was_busy := busy
	busy = true
	await get_tree().process_frame
	_anim = true
	_refresh()
	for e in events:
		var t := _describe(e)
		if t != "":
			_log(t)
		await _play(e)
	var old_hand: Array = _view.get("hand", [])
	_view = {}
	_anim = false
	busy = was_busy
	Engine.time_scale = 1.0
	_refresh()
	_deal_in(old_hand)
	if battle.phase == "over":
		await _wait(0.5)
		_battle_over()
	else:
		await _resolve_pacts()

## A creature just evolved: ask for a pact (choice is mandatory).
func _resolve_pacts() -> void:
	while not battle.pending_pacts.is_empty():
		var uid: int = battle.pending_pacts[0]
		var u := battle.unit(uid)
		var was := busy
		busy = true
		var k: String = await _ask_pact(Defs.cname(u.get("id", "")) + " (tiến hoá)", String(u.get("pact_pending", "")), false)
		busy = was
		var r: Dictionary = battle.choose_pact(uid, k)
		if not r["ok"]:
			battle.pending_pacts.erase(uid)
		for e in r["events"]:
			var t := _describe(e)
			if t != "":
				_log(t)
		_refresh()

# ---- display model

var fx: Control
var _view := {}
var _anim := false
var _pulse_tweens: Array[Tween] = []
var _hand_panels := {}

func _snapshot() -> Dictionary:
	var us := {}
	for side in 2:
		for l in CELLS:
			var uid: int = battle.board[side][l]
			if uid != 0:
				us[uid] = battle.units[uid].duplicate(true)
	var hand_ids: Array = []
	for c in battle.hand:
		hand_ids.append(c["cid"])
	return {"board": battle.board.duplicate(true), "units": us, "hp": battle.hp.duplicate(),
		"queue": battle.queue.duplicate(true), "hand": hand_ids, "marks": battle.marks.duplicate(),
		"tiles": battle.tiles.duplicate(true)}

func _vu(side: int, lane: int) -> Dictionary:
	if _view.is_empty():
		return battle.unit_at(side, lane)
	var uid: int = _view["board"][side][lane]
	return _view["units"].get(uid, {}) if uid != 0 else {}

func _vq(lane: int) -> Array:
	if _view.is_empty():
		return battle.queue_for_lane(lane)
	var out: Array = []
	for q in _view["queue"]:
		if q["lane"] == lane:
			out.append(q)
	return out

func _vhp(side: int) -> int:
	return battle.hp[side] if _view.is_empty() else _view["hp"][side]

func _v_put(u: Dictionary) -> void:
	_view["units"][u["uid"]] = u.duplicate(true)
	_view["board"][u["side"]][u["lane"]] = u["uid"]

func _v_remove(side: int, lane: int, uid: int) -> void:
	if lane >= 0 and _view["board"][side][lane] == uid:
		_view["board"][side][lane] = 0

func _cell(side: int, lane: int) -> PanelContainer:
	return cells["c%d" % lane]

func _lane_of(uid: int) -> int:
	for side in 2:
		for l in CELLS:
			if _view["board"][side][l] == uid:
				return l
	return -1

func _side_of(uid: int) -> int:
	return _view["units"][uid]["side"] if _view["units"].has(uid) else battle.unit(uid).get("side", 0)

# ---- individual events

func _play(e: Dictionary) -> void:
	match e["t"]:
		"battle_start":
			await _banner("%s: %s" % [Defs.NODE_NAMES.get(run.node, "Trận"), e["enemy"]], Color(1, 0.8, 0.5), 1.0)
		"turn_start":
			await _banner("Lượt của bạn" if e["side"] == Battle.P else "Lượt địch",
				Color(0.6, 0.85, 1) if e["side"] == Battle.P else Color(1, 0.6, 0.55), 0.5, "q", false)
		"moon":
			await _banner("TRĂNG MÁU", Color(1, 0.25, 0.2), 0.9)
		"queue":
			_view["queue"] = e["queue"].duplicate(true)
			_refresh()
		"summon", "spawn":
			_v_put(e["unit"])
			_refresh()
			await _pop(_cell(e["unit"]["side"], e["unit"]["lane"]))
		"arrive":
			for i in range(_view["queue"].size() - 1, -1, -1):
				if _view["queue"][i]["qid"] == e["qid"]:
					_view["queue"].remove_at(i)
			_v_put(e["unit"])
			_refresh()
			await _drop_in(_cell(Battle.E, e["unit"]["lane"]))
		"sacrifice", "death":
			var c := _cell(e["side"], e["lane"])
			_float(c, "hiến tế" if e["t"] == "sacrifice" else "✝", Color(1, 0.4, 0.35))
			await _vanish(c)
			_v_remove(e["side"], e["lane"], e["uid"])
			_refresh()
			c.modulate = Color.WHITE
			c.scale = Vector2.ONE
		"move":
			var side := _side_of(e["uid"])
			var u: Dictionary = _view["units"].get(e["uid"], battle.unit(e["uid"])).duplicate(true)
			_v_remove(side, e["from"], e["uid"])
			u["lane"] = e["to"]
			_v_put(u)
			_refresh()
			await _slide_from(_cell(side, e["to"]), (_cell(side, e["from"]).global_position - _cell(side, e["to"]).global_position))
		"attack":
			if e.get("support", 0) > 0:
				_float(_cell(e["side"], e["lane"]), "yểm trợ +1", Color(0.6, 0.85, 1), 14)
			await _lunge(_cell(e["side"], e["lane"]), e["side"], e["target"] == "summoner")
		"mark":
			_view["marks"][e["lane"]] = true
			_refresh()
			_flash(_cell(Battle.P, e["lane"]), Color(1.8, 0.5, 0.5))
			await _wait(0.15)
		"blood_feed":
			_view["marks"][e["lane"]] = false
			_v_put(e["unit"])
			_refresh()
			var c := _cell(Battle.P, e["lane"])
			_float(c, "Vết Máu +1 ♥", Color(1, 0.45, 0.45), 18)
			_flash(c, Color(1.8, 0.6, 0.6))
			await _pop(c, 0.85)
		"pierce":
			_float(_cell(1 - e["side"], e["target_cell"]), "xuyên!", Color(1, 0.7, 0.4))
			await _lunge(_cell(e["side"], e["lane"]), e["side"], false)
		"advance":
			var u: Dictionary = _view["units"].get(e["uid"], battle.unit(e["uid"])).duplicate(true)
			_v_remove(e["side"], e["from"], e["uid"])
			u["lane"] = e["to"]
			_v_put(u)
			_refresh()
			await _slide_from(_cell(e["side"], e["to"]), (_cell(e["side"], e["from"]).global_position - _cell(e["side"], e["to"]).global_position))
		"attack_skipped":
			_float(_cell(e["side"], e["lane"]), "choáng", Color(1, 0.9, 0.4))
			await _wait(0.3)
		"attack_walled":
			_float(_cell(e["side"], e["lane"]), "Cột Đá chặn", Color(0.8, 0.8, 0.85))
			await _wait(0.3)
		"candle_out":
			if _view.has("tiles") and _view["tiles"].has(e["lane"]):
				_view["tiles"][e["lane"]]["lit"] = false
			_refresh()
			_float(_cell(e["side"], e["lane"]), "nến tắt", Color(1, 0.8, 0.4))
			await _wait(0.25)
		"redirect":
			_float(_cell(e["side"], e["lane"]), "che chắn!", Color(0.6, 0.9, 1))
			await _shake(_cell(e["side"], e["lane"]), 3.0)
		"absorb", "root":
			_v_put(e["unit"])
			_refresh()
			var c := _cell(e["side"], e["lane"])
			_float(c, "hấp thụ +1 ⚔" if e["t"] == "absorb" else "bén rễ +1 ♥", Color(0.7, 1, 0.6))
			await _pop(c, 0.9)
		"explode":
			_float(_cell(e["side"], e["lane"]), "NỔ XÁC!", Color(1, 0.5, 0.2), 22)
			await _wait(0.2)
		"return_hand":
			_float(_cell(e["side"], e["lane"]), "chín mạng: về tay", Color(0.85, 0.75, 1))
			await _wait(0.2)
		"tile_new", "candle_lit":
			if not _view.has("tiles"):
				_view["tiles"] = {}
			_view["tiles"][e["lane"]] = e.get("tile", {"id": "candle", "lit": true})
			_refresh()
			var c := _cell(0, e["lane"])
			_float(c, Defs.tile_def(e.get("id", "candle"))["name"], Color(1, 0.85, 0.5))
			_flash(c, Color(1.6, 1.4, 0.8))
			await _wait(0.25)
		"tile_gone":
			if _view.has("tiles"):
				_view["tiles"].erase(e["lane"])
			_refresh()
		"tile_damage":
			if _view.has("tiles") and _view["tiles"].has(e["lane"]):
				_view["tiles"][e["lane"]]["hp"] = e["hp"]
			_refresh()
			var tc := _cell(0, e["lane"])
			_float(tc, "-%d" % e["amount"], Color(1, 0.8, 0.45), 24)
			_flash(tc, Color(1.7, 1.4, 0.9))
			await _shake(tc, 5.0)
		"tile_destroyed":
			var dc := _cell(0, e["lane"])
			_float(dc, "%s vỡ!" % Defs.tile_def(e["id"])["name"], Color(1, 0.6, 0.35), 20)
			await _vanish(dc)
			if _view.has("tiles"):
				_view["tiles"].erase(e["lane"])
			_refresh()
			dc.modulate = Color.WHITE
			dc.scale = Vector2.ONE
		"pillar_grow":
			if not _view.has("tiles"):
				_view["tiles"] = {}
			_view["tiles"][e["lane"]] = {"id": "pillar", "lit": true}
			_refresh()
			_float(_cell(0, e["lane"]), "rễ mọc!", Color(0.85, 0.65, 0.4))
			await _shake(_cell(0, e["lane"]), 4.0)
		"flood_warn", "flood", "flood_end", "root_warn", "reshuffle":
			_refresh()
		"boss_intent":
			_refresh()
			await _banner("Trùm chuẩn bị kỹ năng!", Color(1, 0.5, 0.8), 0.6, "q", false)
		"boss_skill":
			await _banner(Defs.BOSSES.get(battle.boss.get("id", ""), {}).get("skill_text", "Kỹ năng trùm").split(":")[0], Color(1, 0.4, 0.7), 0.6)
		"pact", "shield_up", "temp_mark":
			if e.has("unit"):
				_v_put(e["unit"])
			_refresh()
			var c := _cell(e["side"], e["lane"])
			_float(c, {"pact": "khế ước", "shield_up": "mai hồi", "temp_mark": "khắc dấu"}[e["t"]], Color(1, 0.7, 0.9))
			await _wait(0.2)
		"swap":
			_v_remove(Battle.P, e["cb"], e["a"])
			_v_remove(Battle.P, e["ca"], e["b"])
			_v_put(e["ua"])
			_v_put(e["ub"])
			_refresh()
			await _pop(_cell(0, e["ca"]), 0.8)
		"cast":
			await _banner(Defs.cname(e["id"]), Color(0.6, 1, 0.7), 0.4, "q", false)
		"blocked":
			_float(_cell(e["side"], e["lane"]), "CHẶN!", Color(0.5, 0.9, 1))
			await _shake(_cell(e["side"], e["lane"]), 4.0)
		"damage":
			var col := Color(0.5, 1, 0.4) if e["kind"] == "poison" else Color(1, 0.3, 0.25)
			if e["target"] == "summoner":
				_view["hp"][e["side"]] = e["hp"]
				_refresh()
				var lab := player_l if e["side"] == Battle.P else enemy_l
				_float(lab, "-%d" % e["amount"], col, 30)
				_flash(lab, Color(1.8, 0.5, 0.5))
				await _shake(lab, 7.0)
			else:
				if _view["units"].has(e["uid"]):
					_view["units"][e["uid"]]["hp"] = e["hp"]
				_refresh()
				var c := _cell(e["side"], e["lane"])
				_float(c, "-%d" % e["amount"], col, 26)
				_flash(c, Color(1.8, 0.55, 0.55))
				await _shake(c, 5.0)
		"heal":
			_view["hp"][e["side"]] = e["hp"]
			_refresh()
			var lab := player_l if e["side"] == Battle.P else enemy_l
			_float(lab, "+%d" % e["amount"], Color(0.4, 1, 0.5), 28)
			_flash(lab, Color(0.7, 1.6, 0.8))
			await _wait(0.3)
		"poison":
			if e["target"] == "summoner":
				_float(player_l if e["side"] == Battle.P else enemy_l, "trúng độc", Color(0.5, 1, 0.4))
			else:
				_float(_cell(e["side"], e["lane"]), "độc", Color(0.5, 1, 0.4))
			await _wait(0.25)
		"stun":
			_float(_cell(e["side"], e["lane"]), "choáng!", Color(1, 0.9, 0.4))
			await _wait(0.25)
		"web_set":
			_float(_cell(Battle.P, e["lane"]), "giăng tơ", Color(0.9, 0.9, 1))
			await _wait(0.25)
		"transfer", "mutation":
			var uid: int = e["uid"]
			var bu := battle.unit(uid)
			if not bu.is_empty() and _view["units"].has(uid):
				var keep_hp: int = _view["units"][uid]["hp"]
				_view["units"][uid] = bu.duplicate(true)
				_view["units"][uid]["hp"] = keep_hp
			_refresh()
			var side := _side_of(uid)
			var lane := _lane_of(uid)
			if lane >= 0:
				var c := _cell(side, lane)
				var mut: bool = e["t"] == "mutation"
				_float(c, ("ĐỘT BIẾN " if mut else "+") + Defs.tname(e.get("id", e.get("trait", ""))), Color(1, 0.45, 0.8) if mut else Color(0.75, 0.7, 1))
				_flash(c, Color(1.5, 0.8, 1.6))
				await _pop(c, 0.85)
		"evolve":
			_v_put(e["unit"])
			_refresh()
			var c := _cell(e["unit"]["side"], e["unit"]["lane"])
			_float(c, "TIẾN HOÁ!", Color(1, 0.85, 0.3), 22)
			_flash(c, Color(1.8, 1.6, 0.7))
			await _pop(c, 0.7)
		"evolve_progress":
			var lane := _lane_of(e["uid"])
			if lane >= 0:
				_float(_cell(_side_of(e["uid"]), lane), "sắp tiến hoá", Color(1, 0.85, 0.4))
		"battle_end":
			_refresh()
			await _banner("THẮNG TRẬN!" if e["winner"] == Battle.P else "THUA TRẬN", Color(1, 0.85, 0.3) if e["winner"] == Battle.P else Color(1, 0.35, 0.3), 1.1)

# ---- basic effects

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _tw() -> Tween:
	return create_tween()

func _pop(c: Control, from := 0.55) -> void:
	c.pivot_offset = c.size / 2
	c.scale = Vector2(from, from)
	var t := _tw()
	t.tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await t.finished

func _drop_in(c: Control) -> void:
	var p0 := c.position
	c.position = p0 + Vector2(0, -60)
	c.modulate.a = 0.0
	var t := _tw().set_parallel()
	t.tween_property(c, "position", p0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(c, "modulate:a", 1.0, 0.2)
	await t.finished
	c.position = p0
	await _shake(c, 3.0)

func _slide_from(c: Control, offset: Vector2) -> void:
	var p0 := c.position
	c.position = p0 + offset
	var t := _tw()
	t.tween_property(c, "position", p0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await t.finished
	c.position = p0

func _lunge(c: Control, side: int, big: bool) -> void:
	var p0 := c.position
	var d := (-1.0 if side == Battle.P else 1.0) * (46.0 if big else 30.0)
	c.z_index = 5
	var t := _tw()
	t.tween_property(c, "position", p0 + Vector2(0, d * -0.25), 0.08).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "position", p0 + Vector2(0, d), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	var back := _tw()
	back.tween_property(c, "position", p0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await back.finished
	c.position = p0
	c.z_index = 0

func _shake(c: Control, amp: float) -> void:
	var p0 := c.position
	var t := _tw()
	for i in 5:
		var k := amp * (1.0 - i / 5.0)
		t.tween_property(c, "position", p0 + Vector2(k if i % 2 == 0 else -k, 0), 0.035)
	t.tween_property(c, "position", p0, 0.035)
	await t.finished
	c.position = p0

func _flash(c: CanvasItem, col: Color) -> void:
	var t := _tw()
	c.modulate = col
	t.tween_property(c, "modulate", Color.WHITE, 0.35)

func _vanish(c: Control) -> void:
	c.pivot_offset = c.size / 2
	var t := _tw().set_parallel()
	t.tween_property(c, "modulate", Color(1.6, 0.4, 0.4, 0.0), 0.32)
	t.tween_property(c, "scale", Vector2(0.75, 0.75), 0.32).set_ease(Tween.EASE_IN)
	await t.finished

func _float(c: Control, text: String, col: Color, fsize := 18) -> void:
	var l := _txt(text, fsize, col, true, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(l)
	l.reset_size()
	var center := c.global_position + c.size * Vector2(0.5, 0.4) - fx.global_position
	l.position = center - l.size / 2
	l.pivot_offset = l.size / 2
	l.scale = Vector2(0.6, 0.6)
	var t := _tw().set_parallel()
	t.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "position:y", l.position.y - 42, 0.9).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.6)
	t.chain().tween_callback(l.queue_free)

func _banner(text: String, col: Color, hold: float, row := "e", full := true) -> void:
	var band := ColorRect.new()
	band.color = Color(0, 0, 0, 0.55)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(band)
	# text band across the middle row (or the queue row for the turn-change band)
	var c0: Control = cells["q0"] if row == "q" else cells["c%d" % (2 * LANES)]
	var c1: Control = cells["q%d" % (LANES - 1)] if row == "q" else cells["c%d" % (3 * LANES - 1)]
	var grid_rect := Rect2(c0.global_position, c1.global_position + c1.size - c0.global_position)
	band.size = Vector2(grid_rect.size.x + 40, 64)
	band.position = Vector2(grid_rect.position.x - 20, grid_rect.get_center().y - 32) - fx.global_position
	var l := _txt(text, 34, col, true, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(l)
	band.pivot_offset = band.size / 2
	band.scale = Vector2(1, 0.1)
	band.modulate.a = 0.0
	var t := _tw().set_parallel()
	t.tween_property(band, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(band, "modulate:a", 1.0, 0.15)
	t.chain().tween_interval(hold)
	t.chain().tween_property(band, "modulate:a", 0.0, 0.25)
	t.chain().tween_callback(band.queue_free)
	await _wait(0.18 + hold + (0.25 if full else -hold * 0.4))

func _pulse(c: Control) -> void:
	var t := _tw().set_loops()
	t.tween_property(c, "modulate", Color(1.25, 1.25, 1.25), 0.45).set_trans(Tween.TRANS_SINE)
	t.tween_property(c, "modulate", Color.WHITE, 0.45).set_trans(Tween.TRANS_SINE)
	_pulse_tweens.append(t)

func _card_lift(p: Control, on: bool) -> void:
	if not is_instance_valid(p):
		return
	p.pivot_offset = Vector2(p.size.x / 2, p.size.y)
	var t := _tw()
	t.tween_property(p, "scale", Vector2(1.06, 1.06) if on else Vector2.ONE, 0.12).set_ease(Tween.EASE_OUT)

## Newly drawn cards slide into the hand one after another.
func _deal_in(old_hand: Array) -> void:
	var i := 0
	for cid in _hand_panels:
		if cid in old_hand:
			continue
		var p: Control = _hand_panels[cid]
		p.modulate.a = 0.0
		p.pivot_offset = Vector2(p.size.x / 2, p.size.y)
		p.scale = Vector2(0.7, 0.7)
		var t := _tw().set_parallel()
		t.tween_property(p, "modulate:a", 1.0, 0.25).set_delay(0.09 * i)
		t.tween_property(p, "scale", Vector2.ONE, 0.3).set_delay(0.09 * i).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1

## Click / Space while an animation runs: fast-forward x3.
func _input(e: InputEvent) -> void:
	if _anim and e.is_pressed() and not e.is_echo() and (e is InputEventMouseButton or e is InputEventKey or e is InputEventScreenTouch):
		Engine.time_scale = 3.0

func _log(t: String) -> void:
	log_l.append_text(t + "\n")

func _uname(uid: int) -> String:
	var u := battle.unit(uid)
	if u.is_empty():
		return "?"
	return _sname(u["id"], u["side"])

func _sname(id: String, side: int) -> String:
	if side == Battle.P:
		return "[color=#8cf]%s[/color]" % Defs.cname(id)
	return "[color=#f98]%s[/color]" % Defs.cname(id)

func _who(side: int) -> String:
	return "[color=#8cf]Bạn[/color]" if side == Battle.P else "[color=#f98]Địch[/color]"

func _cell_name(c: int) -> String:
	return "%s làn %d" % [ROW_NAMES[c / LANES].to_lower(), c % LANES + 1]

func _describe(e: Dictionary) -> String:
	match e["t"]:
		"battle_start":
			return "[b]=== %s: %s ===[/b]" % [Defs.NODE_NAMES.get(run.node, "Trận"), e["enemy"]]
		"cast":
			return "Tung [color=#9f9]%s[/color]" % Defs.cname(e["id"])
		"tile_new":
			return "  [color=#fc6]%s xuất hiện ở %s[/color]" % [Defs.tile_def(e["id"])["name"], _cell_name(e["lane"])]
		"candle_lit":
			return "  [color=#fc6]Nến cháy ở %s[/color]" % _cell_name(e["lane"])
		"tile_gone":
			return "  %s ở %s hết hạn" % [Defs.tile_def(e["id"])["name"], _cell_name(e["lane"])]
		"flood_warn":
			return "[color=#8cf]Nước sắp ngập %s[/color]" % ROW_NAMES[e["row"]].to_lower()
		"flood":
			return "[color=#8cf]Nước ngập %s[/color]" % ROW_NAMES[e["row"]].to_lower()
		"flood_end":
			return "[color=#8cf]Nước rút[/color]"
		"root_warn":
			return "[color=#ca8]Rễ sắp mọc ở %s[/color]" % _cell_name(e["lane"])
		"pillar_grow":
			return "[color=#ca8]Cột Đá mọc ở %s[/color]" % _cell_name(e["lane"])
		"boss_intent":
			return "[color=#f8c]Trùm chuẩn bị: %s[/color]" % String(e["intent"]["kind"])
		"boss_skill":
			return "[color=#f8c]Trùm dùng kỹ năng[/color]"
		"pact":
			return "  [color=#f9c]%s nhận %s[/color]" % [_uname(e["uid"]), Defs.PACTS[e["kind"]]["name"]]
		"swap":
			return "  %s đổi chỗ với %s" % [_uname(e["a"]), _uname(e["b"])]
		"temp_mark":
			return "  %s được khắc Dấu tạm" % _uname(e["uid"])
		"shield_up":
			return "  %s hồi Mai Cứng" % _uname(e["uid"])
		"reshuffle":
			return "  Trộn lại chồng bỏ vào bộ bài"
		"turn_start":
			if e["side"] == Battle.P:
				return "[b]— Lượt %d: bạn —[/b]" % e["turn"]
			return "[b]— Lượt %d: địch —[/b]" % e["turn"]
		"draw":
			return "Rút %s" % Defs.cname(e["id"]) if e["from"] == "deck" else "Nhận %s miễn phí" % Defs.cname(e["id"])
		"play":
			return "Chơi %s vào %s" % [_sname(e["id"], Battle.P), _cell_name(e["lane"])]
		"sacrifice":
			return "  Hiến tế %s (%s)" % [_sname(e["id"], e["side"]), _cell_name(e["lane"])]
		"transfer":
			return "  %s nhận %s" % [_uname(e["uid"]), Defs.tname(e["trait"])]
		"mutation":
			return "  [color=#f6a]ĐỘT BIẾN: %s có %s[/color]" % [_uname(e["uid"]), Defs.tname(e["id"])]
		"move":
			return "%s: %s → %s" % [_uname(e["uid"]), _cell_name(e["from"]), _cell_name(e["to"])]
		"advance":
			return "%s tiến lên %s" % [_uname(e["uid"]), _cell_name(e["to"])]
		"pierce":
			return "  %s xuyên tới %s" % [_uname(e["uid"]), _uname(e["target_uid"])]
		"mark":
			return "  [color=#f77]Vết Máu ở %s[/color]" % _cell_name(e["lane"])
		"blood_feed":
			return "  [color=#f77]%s hút Vết Máu: +1 ♥[/color]" % _uname(e["uid"])
		"attack":
			if e["target"] == "summoner":
				return "%s (%s) đánh thẳng %s%s" % [_uname(e["uid"]), _cell_name(e["lane"]), _who(1 - e["side"]), " (yểm trợ +1)" if e.get("support", 0) > 0 else ""]
			return "%s (%s) đánh %s%s" % [_uname(e["uid"]), _cell_name(e["lane"]), _uname(e["target_uid"]), " (yểm trợ +1)" if e.get("support", 0) > 0 else ""]
		"attack_skipped":
			return "%s bị choáng, bỏ lượt đánh" % _uname(e["uid"])
		"attack_walled":
			return "%s bị Cột Đá chặn đòn" % _uname(e["uid"])
		"tile_damage":
			return "  [color=#fc6]%s ở %s -%d → còn %d[/color]" % [Defs.tile_def(e["id"])["name"], _cell_name(e["lane"]), e["amount"], e["hp"]]
		"tile_destroyed":
			return "  [color=#f96]%s ở %s bị phá huỷ[/color]" % [Defs.tile_def(e["id"])["name"], _cell_name(e["lane"])]
		"candle_out":
			return "  [color=#fc6]Nến ở %s tắt[/color]" % _cell_name(e["lane"])
		"redirect":
			return "  %s che chắn cho %s" % [_uname(e["uid"]), _uname(e["from_uid"])]
		"absorb":
			return "  %s Hấp Thụ: +1 công" % _uname(e["uid"])
		"root":
			return "  %s Bén Rễ: +1 máu tối đa" % _uname(e["uid"])
		"explode":
			return "  %s Nổ Xác" % _sname(battle.unit(e["uid"]).get("id", ""), e["side"])
		"return_hand":
			return "  %s về tay (Chín Mạng, máu tối đa -%d)" % [_sname(e["id"], Battle.P), e["hp_loss"]]
		"blocked":
			return "  %s chặn đòn (Mai Cứng)" % _uname(e["uid"])
		"damage":
			var why := ""
			match e["kind"]:
				"poison": why = " (độc)"
				"moon": why = " (Trăng Máu)"
				"blood_price": why = " (Huyết Giá)"
				"corpse_burst": why = " (Nổ Xác)"
				"flood": why = " (nước ngập)"
				"thorns": why = " (Bụi Gai)"
				"boss": why = " (trùm)"
			if e["target"] == "summoner":
				return "  %s -%d ♥ → còn %d%s" % [_who(e["side"]), e["amount"], e["hp"], why]
			return "  %s -%d → còn %d%s" % [_uname(e["uid"]), e["amount"], e["hp"], why]
		"heal":
			return "  %s +%d ♥ → %d (%s)" % [_who(e["side"]), e["amount"], e["hp"], Defs.tname(e["kind"])]
		"poison":
			var nm := _who(e["side"]) if e["target"] == "summoner" else _uname(e["uid"])
			return "  %s trúng %s" % [nm, "Huyết Độc" if e["vampiric"] else "độc"]
		"death":
			return "  %s chết" % _sname(e["id"], e["side"])
		"arrive":
			return "%s vào %s" % [_sname(e["unit"]["id"], Battle.E), _cell_name(e["unit"]["lane"])]
		"arrival_wait":
			return "%s chờ (hậu trận làn %d bị chiếm)" % [_sname(e["id"], Battle.E), e["lane"] + 1]
		"stun":
			return "  %s bị Tơ Choáng" % _uname(e["uid"])
		"web_set":
			return "  %s giăng tơ ở %s" % [_uname(e["uid"]), _cell_name(e["lane"])]
		"spawn":
			return "  %s xuất hiện ở %s" % [_sname(e["unit"]["id"], e["unit"]["side"]), _cell_name(e["unit"]["lane"])]
		"spawn_vanish":
			return "  %s không còn chỗ, biến mất" % _sname(e["id"], e["side"])
		"evolve_progress":
			return "  %s sẵn sàng tiến hoá" % _uname(e["uid"])
		"evolve":
			return "[color=#fd6]TIẾN HOÁ: %s → %s[/color]" % [Defs.cname(e["from"]), Defs.cname(e["to"])]
		"moon":
			return "[color=#f66]Trăng Máu[/color]"
		"army_wiped":
			return "[color=#fd6]Địch hết quân![/color]"
		"battle_end":
			return "[b]=== %s thắng trận ===[/b]" % _who(e["winner"])
	return ""

# ------------------------------------------------------------------ run flow

func _battle_over() -> void:
	busy = true
	var r := run.end_battle(battle)
	if run.rogue:
		busy = false
		if r == "lost":
			var a3: String = await ask("Thua trận", "Seed %d · %s" % [seed_value, _run_line()],
				[{"id": "retry", "label": "Chơi lại trận này"}, {"id": "new", "label": "Ván mới"}], "end", false)
			if selftest:
				_selftest_result = "lost"
				return
			if a3 == "retry":
				run.restore_pre_battle()
				_start_battle()
			else:
				_new_run(randi() % 90000 + 1)
			return
		_flow()
		return
	if r == "keep":
		if run.survivors.is_empty():
			run.skip_keep()
		else:
			var opts: Array = []
			for s in run.survivors:
				for t in s["traits"]:
					opts.append({"id": "%d:%s" % [s["cid"], t], "label": "%s giữ %s" % [Defs.cname(s["id"]), Defs.tname(t)]})
			opts.append({"id": "skip", "label": "Không giữ gì"})
			var a: String = await ask("Thắng trận 1", "Chọn MỘT đặc tính thừa hưởng để giữ sang trận 2 (các đặc tính khác mất).", opts, "keep", false)
			if a == "skip":
				run.skip_keep()
			else:
				var parts := a.split(":")
				run.choose_keep(int(parts[0]), parts[1])
				_log(run.kept_note)
		var ropts: Array = []
		for i in run.rewards.size():
			var rw: Dictionary = run.rewards[i]
			if rw["kind"] == "card":
				var d: Dictionary = Defs.CREATURES[rw["id"]]
				var hcr := Defs.hp_cost(rw["id"])
				var pr := ("Huyết Giá %d ♥" % hcr) if hcr > 0 else ("hiến tế %d" % d["cost"])
				ropts.append({"id": str(i), "label": "Thẻ %s · %s · %d/%d · %s" % [d["name"], pr, d["atk"], d["hp"], _traits_line(d["innate"], [])]})
			else:
				ropts.append({"id": str(i), "label": "+%d Đồng Cổ" % rw["amount"]})
		var pick: String = await ask("Phần thưởng", "Chọn một phần thưởng.", ropts, "reward", false)
		run.choose_reward(int(pick))
		busy = false
		_start_battle()
		return
	var won := r == "won"
	var a2: String = await ask("THẮNG CẢ VÁN!" if won else "Thua", "Seed %d · trận %d · lượt %d" % [seed_value, run.battle_index + 1, battle.turn],
		[{"id": "new", "label": "Ván mới"}, {"id": "retry", "label": "Chơi lại trận này"}], "end", false)
	busy = false
	if selftest:
		_selftest_result = "won" if won else "lost"
		return
	if a2 == "retry":
		_restart_battle()
	else:
		_new_run(randi() % 90000 + 1)

# ------------------------------------------------------------------ bot playing through the UI (testing)

var _selftest_result := ""

func _auto_answer(kind: String, options: Array) -> String:
	match kind:
		"transfer":
			var tr: Dictionary = _plan.get("transfer", {})
			return "__none" if tr.is_empty() else String(tr["trait"])
		"mutation":
			var trm: Dictionary = _plan.get("transfer", {})
			return ("m:" + String(trm.get("mut", ""))) if trm.get("mutate", false) else "decline"
		"pact":
			return String(_plan.get("transfer", {}).get("pact", "blood")) if _plan.get("transfer", {}).get("pact", "") != "" else "blood"
		"slot":
			return str(int(_plan.get("transfer", {}).get("slot", 0)))
		"end":
			return "stop"
		"reward", "engrave", "map", "event":
			return String(options[0]["id"])
		"camp":
			return "heal"
		"shop":
			return "leave"
	return String(options[0]["id"])

func _run_selftest() -> void:
	var t0 := Time.get_ticks_msec()
	var turns := 0
	while _selftest_result == "" and turns < 400:
		await get_tree().process_frame
		if battle == null or battle.phase != "player" or busy:
			continue
		if battle.can_draw:
			_draw_pick(Bots.draw_kind(battle))
			while busy:
				await get_tree().process_frame
		for step in 12:
			while busy:
				await get_tree().process_frame
			if battle.phase != "player":
				break
			var best: Dictionary = Bots.best_action(battle)
			if best.is_empty():
				break
			_plan = best
			if best["kind"] == "move":
				var from: int = battle.unit(best["uid"])["lane"]
				click_cell(from)
				click_cell(best["to"])
				if battle.unit(best["uid"])["lane"] != best["to"]:
					_fail("UI không di chuyển được: %s" % str(best))
					return
			elif best["kind"] == "cast":
				var hb := battle.hand.size()
				await click_card(best["card"]["cid"])
				for tc in best["targets"]:
					await click_cell(tc)
				for uid in best["sacs"]:
					await click_cell(battle.unit(uid)["lane"])
				if battle.hand.size() == hb:
					_fail("UI không tung được phép: %s" % str(best))
					return
			else:
				var hand_before := battle.hand.size()
				click_card(best["card"]["cid"])
				for uid in best["sacs"]:
					click_cell(battle.unit(uid)["lane"])
				await click_cell(best["lane"])
				if battle.hand.size() == hand_before:
					_fail("UI không chơi được hành động bot: %s" % str(best))
					return
			await get_tree().process_frame
		while busy:
			await get_tree().process_frame
		if battle.phase == "player":
			_end_turn()
			turns += 1
	print("SELFTEST %s turns=%d time=%dms seed=%d" % [_selftest_result, turns, Time.get_ticks_msec() - t0, seed_value])
	get_tree().quit(0 if _selftest_result != "" else 1)

func _fail(msg: String) -> void:
	print("SELFTEST FAIL: ", msg)
	get_tree().quit(1)
