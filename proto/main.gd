extends Control
## Block-based prototype for tuning gameplay. All rules live in res://core (battle.gd, defs.gd, run_state.gd);
## this file only draws the state as coloured blocks and turns mouse input into rule commands.
##
## Run: open this folder in Godot 4.7. Args: -- --seed=N  (fixed seed)   -- --selftest  (bot plays through the UI, exits 0/1)

const Defs = preload("res://core/defs.gd")
const Battle = preload("res://core/battle.gd")
const RunState = preload("res://core/run_state.gd")
const Bots = preload("res://tests/bots.gd")

const LANES := 4
const CELL := Vector2(188, 112)
const CARD := Vector2(150, 214)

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

const HELP := "[b]Cách chơi (prototype)[/b]\n• Nhấp thẻ → nhấp đủ N sinh vật của bạn để hiến tế → nhấp làn viền xanh.\n• Sinh vật vừa triệu hồi hiến tế được ngay.\n• Nhấp sinh vật của bạn → làn kề trống: di chuyển (1 lần/lượt).\n• Space: kết thúc lượt · Esc/chuột phải: huỷ.\n• Rê chuột lên khối để xem luật đầy đủ.\n• Dòng '→' trong khối = dự báo đòn đánh khi kết thúc lượt.\n[color=#888]Số liệu: core/defs.gd · Luật: core/battle.gd[/color]"

var run: RunState
var battle: Battle
var seed_value := 1
var state := "idle"            # idle | card | move
var sel_cid := -1
var sacs: Array = []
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
var hand_box: HBoxContainer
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
	run.start_run(seed_value, null)
	log_l.clear()
	info_l.text = HELP
	_log("[color=#aaa]Ván mới · seed %d[/color]" % seed_value)
	_start_battle()

func _start_battle() -> void:
	battle = run.new_battle()
	_reset_selection()
	_view = _snapshot()
	_apply(battle.start())

func _on_new_run_pressed() -> void:
	if not busy:
		_new_run(randi() % 90000 + 1)

func _restart_battle() -> void:
	if busy:
		return
	run.phase = "battle"
	_log("[color=#aaa]— Chơi lại trận %d —[/color]" % (run.battle_index + 1))
	_start_battle()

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
	enemy_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(enemy_l)
	turn_l = _label("", 16, Color(0.8, 0.8, 0.8))
	top.add_child(turn_l)
	top.add_child(_button("Chơi lại trận", _restart_battle))
	top.add_child(_button("Ván mới", _on_new_run_pressed))
	top.add_child(_button("Sân 4×5", _switch_board))

	# board
	var grid := GridContainer.new()
	grid.columns = LANES + 1
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	grid.add_child(_label("", 14, Color.GRAY))
	for l in LANES:
		var hl := _label("Làn %d" % (l + 1), 14, Color(0.7, 0.7, 0.7))
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(hl)
	for row in [["q", "Sắp tới"], ["e", "Địch"], ["p", "Bạn"]]:
		var rl := _label(row[1], 15, Color(0.75, 0.75, 0.75))
		rl.custom_minimum_size = Vector2(64, 0)
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(rl)
		for l in LANES:
			var sz := CELL if row[0] != "q" else Vector2(CELL.x, 74)
			var b := _block(sz)
			b.gui_input.connect(_on_cell_input.bind(row[0], l))
			b.mouse_entered.connect(_on_cell_hover.bind(row[0], l))
			grid.add_child(b)
			cells["%s%d" % [row[0], l]] = b

	# player info line + forecast
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 16)
	left.add_child(mid)
	player_l = _label("", 20, Color(0.6, 0.8, 1.0))
	mid.add_child(player_l)
	forecast_l = _label("", 15, Color(0.9, 0.85, 0.6))
	forecast_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(forecast_l)
	end_btn = _button("Kết thúc lượt [Space]", _end_turn)
	end_btn.custom_minimum_size = Vector2(210, 40)
	mid.add_child(end_btn)

	prompt_l = _label("", 15, Color(1, 1, 1))
	prompt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_l.custom_minimum_size = Vector2(0, 26)
	left.add_child(prompt_l)

	# hand
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, CARD.y + 14)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	hand_box = HBoxContainer.new()
	hand_box.add_theme_constant_override("separation", 6)
	sc.add_child(hand_box)

	# right column: details + log
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	right.add_theme_constant_override("separation", 6)
	root.add_child(right)
	info_l = RichTextLabel.new()
	info_l.bbcode_enabled = true
	info_l.custom_minimum_size = Vector2(0, 230)
	info_l.add_theme_font_size_override("normal_font_size", 14)
	info_l.add_theme_font_size_override("bold_font_size", 15)
	info_l.add_theme_stylebox_override("normal", _flat(Color(0.15, 0.15, 0.17), Color(0.3, 0.3, 0.33), 1))
	right.add_child(info_l)
	log_l = RichTextLabel.new()
	log_l.bbcode_enabled = true
	log_l.scroll_following = true
	log_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_l.add_theme_font_size_override("normal_font_size", 13)
	log_l.add_theme_font_size_override("bold_font_size", 13)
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
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel", _flat(Color(0.16, 0.16, 0.18), Color(0.8, 0.7, 0.4), 2, 14))
	center.add_child(panel)
	modal_box = VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 8)
	panel.add_child(modal_box)

func _switch_board() -> void:
	if not busy:
		get_tree().change_scene_to_file("res://proto/main_grid.tscn")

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
	return frame

## Cost badge: red = number of sacrifices, green = free.
func _cost_badge(cost: int, small := false) -> Control:
	var p := PanelContainer.new()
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
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var base := C_CARD if c["id"] != "acolyte" else C_CARD_TOKEN
	var bg := base if playable else base.darkened(0.45)
	_style(p, bg, C_SEL if selected else Color(0.35, 0.3, 0.22), 4 if selected else 2, 6)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.add_child(_cost_badge(d["cost"]))
	var nm := _txt(d["name"], 15, C_TEXT_DARK, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.clip_text = true
	head.add_child(nm)
	v.add_child(head)
	v.add_child(_art_rect(c["id"], "blood_venom" in c["slots"], Vector2(CARD.x - 12, 96)))
	var tr := _traits_line(d["innate"], c["slots"])
	if d["marked"]:
		tr += ("  " if tr != "" else "") + "✦dấu"
	if c.get("lent", false):
		tr += " (mượn)"
	var tl := _txt(tr if tr != "" else "—", 12, Color(0.25, 0.18, 0.12), false, HORIZONTAL_ALIGNMENT_CENTER)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.custom_minimum_size = Vector2(CARD.x - 12, 32)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(tl)
	v.add_child(_stat_row(d["atk"], d["hp"], d["hp"], 18, true))
	if not playable:
		p.modulate = Color(1, 1, 1, 0.75)
	_ignore_mouse(v)

## Creature on the board: [art | name / ⚔ ♥ / traits / status / forecast]
func _fill_unit(p: PanelContainer, u: Dictionary, strike: Dictionary) -> void:
	_clear(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	h.add_child(_art_rect(u["id"], "blood_venom" in u["slots"], Vector2(62, CELL.y - 12)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var nm := _txt(Defs.cname(u["id"]), 13, Color.WHITE, true)
	nm.clip_text = true
	v.add_child(nm)
	v.add_child(_stat_row(u["atk"], u["hp"], u["max_hp"], 17, false, u["hp"] < u["max_hp"]))
	var tr := _traits_line(u["innate"], u["slots"])
	if tr != "":
		var tl := _txt(tr, 11, Color(0.85, 0.85, 0.9))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(tl)
	var st := _status_list(u)
	if st != "":
		var sl := _txt(st, 11, Color(1, 0.85, 0.4))
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(sl)
	if not strike.is_empty():
		var s := _strike_text(strike, u["side"])
		if s != "":
			var col := Color(1, 0.6, 0.3) if s.contains("giết") or s.contains("Bạn") else Color(0.95, 0.95, 0.6)
			v.add_child(_txt(s, 12, col, true))
	_ignore_mouse(h)

func _fill_queue(p: PanelContainer, qs: Array, strike: String) -> void:
	_clear(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	var q: Dictionary = qs[0]
	var d: Dictionary = Defs.CREATURES[q["id"]]
	h.add_child(_art_rect(q["id"], false, Vector2(44, 58)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var nm := _txt(d["name"] + (" +%d" % (qs.size() - 1) if qs.size() > 1 else ""), 12, Color(1, 0.85, 0.8), true)
	nm.clip_text = true
	v.add_child(nm)
	v.add_child(_stat_row(d["atk"], d["hp"], d["hp"], 14, false))
	if strike != "":
		v.add_child(_txt(strike, 11, Color(1, 0.6, 0.3), true))
	_ignore_mouse(h)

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
	enemy_l.text = "%s   ♥ %d/%d%s" % [b.enemy_name, _vhp(Battle.E), b.max_hp[Battle.E], es]
	player_l.text = "Bạn   ♥ %d/%d%s" % [_vhp(Battle.P), b.max_hp[Battle.P], ps]
	for t in _pulse_tweens:
		t.kill()
	if not _pulse_tweens.is_empty():
		for k in cells:
			cells[k].modulate = Color.WHITE
	_pulse_tweens.clear()
	turn_l.text = "Trận %d/2 · Lượt %d · Bộ bài %d · Đồng %d · seed %d" % [run.battle_index + 1, b.turn, b.deck.size(), run.coins, seed_value]
	if b.turn >= Defs.MOON_ROUND:
		turn_l.text += " · TRĂNG MÁU"

	var pv: Dictionary = b.preview() if b.phase == "player" and not _anim else {}
	if pv.is_empty():
		forecast_l.text = ""
	else:
		var hp_after: Array = pv["hp_after"]
		forecast_l.text = "Nếu kết thúc lượt: Bạn ♥%d · Địch ♥%d%s" % [hp_after[0], hp_after[1],
			"  → THẮNG" if pv["win"] else ("  → THUA" if pv["lose"] else "")]

	var lanes_ok: Array = []
	var cost := 0
	if state == "card":
		var c := b.find_card(sel_cid)
		cost = b.card_cost(c)
		if sacs.size() == cost:
			lanes_ok = b.valid_lanes(sacs)
	var move_ok: Array = b.move_targets(move_uid) if state == "move" else []

	for l in LANES:
		var lp: Dictionary = pv["lanes"][l] if not pv.is_empty() else {}
		# queue
		var qs := _vq(l)
		var qcell: PanelContainer = cells["q%d" % l]
		if qs.is_empty():
			_clear(qcell)
			_style(qcell, C_EMPTY.darkened(0.3), C_EMPTY, 1)
		else:
			var stq := ""
			if b.unit_at(Battle.E, l).is_empty() and not lp.is_empty() and not lp["theirs"].is_empty():
				stq = _strike_text(lp["theirs"], Battle.E)
			_style(qcell, C_QUEUE, Color(0.6, 0.3, 0.3), 1)
			_fill_queue(qcell, qs, stq)
		# enemy
		var eu := _vu(Battle.E, l)
		var ecell: PanelContainer = cells["e%d" % l]
		if eu.is_empty():
			_clear(ecell)
			_style(ecell, C_EMPTY, C_EMPTY.lightened(0.15), 1)
		else:
			var st: Dictionary = lp.get("theirs", {}) if not lp.is_empty() else {}
			_style(ecell, C_ENEMY, C_ENEMY.lightened(0.3), 1)
			_fill_unit(ecell, eu, st)
		# player
		var pu := _vu(Battle.P, l)
		var pcell: PanelContainer = cells["p%d" % l]
		var border := C_EMPTY.lightened(0.15)
		var bw := 1
		if state == "card" and not pu.is_empty() and pu["uid"] in sacs:
			border = C_SAC
			bw = 4
		elif state == "card" and l in lanes_ok:
			border = C_OK
			bw = 3
		elif state == "card" and not pu.is_empty() and sacs.size() < cost:
			border = Color(1.0, 0.55, 0.5)
			bw = 2
		elif state == "move" and not pu.is_empty() and pu["uid"] == move_uid:
			border = C_MOVE
			bw = 4
		elif state == "move" and l in move_ok:
			border = C_MOVE
			bw = 2
		if pu.is_empty():
			_clear(pcell)
			_style(pcell, C_EMPTY, border, bw)
			if border == C_OK or (state == "move" and l in move_ok):
				_pulse(pcell)
		else:
			var sm: Dictionary = lp.get("mine", {}) if not lp.is_empty() else {}
			if bw == 1:
				border = C_PLAYER.lightened(0.3)
			_style(pcell, C_PLAYER, border, bw)
			_fill_unit(pcell, pu, sm)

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
	prompt_l.text = _prompt()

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
			if sacs.size() < cost:
				return "%s: chọn vật hiến tế %d/%d (nhấp sinh vật của bạn; nhấp lại để bỏ). Esc/chuột phải: huỷ." % [Defs.cname(c["id"]), sacs.size(), cost]
			return "%s: đủ máu. Nhấp làn viền xanh để đặt (làn trống hoặc làn của vật hiến tế). Esc: huỷ." % Defs.cname(c["id"])
		"move":
			return "Di chuyển %s: nhấp làn kề trống (viền xanh dương). Esc: huỷ." % Defs.cname(b.unit(move_uid)["id"])
	var s := "Nhấp thẻ để triệu hồi, nhấp sinh vật của bạn để di chuyển (1 lần/lượt)."
	if b.moved:
		s = "Nhấp thẻ để triệu hồi. (Đã di chuyển lượt này.)"
	return s

# ------------------------------------------------------------------ hover details

func _on_cell_hover(row: String, lane: int) -> void:
	if battle == null:
		return
	if row == "q":
		var qs := battle.queue_for_lane(lane)
		if qs.is_empty():
			return
		var d: Dictionary = Defs.CREATURES[qs[0]["id"]]
		_show_info(qs[0]["id"], d["innate"], ["", ""], "Sẽ vào làn %d ở lượt địch nếu làn trống." % (lane + 1))
		return
	var u := battle.unit_at(Battle.P if row == "p" else Battle.E, lane)
	if u.is_empty():
		return
	var extra := battle.evolution_progress(u)
	_show_info(u["id"], u["innate"], u["slots"], extra)

func _on_card_hover(cid: int) -> void:
	var c := battle.find_card(cid)
	if c.is_empty():
		return
	var d: Dictionary = Defs.CREATURES[c["id"]]
	var r: Dictionary = battle.can_play_card(cid)
	_show_info(c["id"], d["innate"], c["slots"], "" if r["ok"] else "[color=#f88]%s[/color]" % r["reason"])

func _show_info(id: String, innate: Array, slots: Array, extra: String) -> void:
	var d: Dictionary = Defs.CREATURES[id]
	var t := "[b]%s[/b]  Công %d · Máu %d · Hiến tế %d\n" % [d["name"], d["atk"], d["hp"], d["cost"]]
	if d["marked"]:
		t += "[color=#e8a]Có dấu hiến tế: truyền đặc tính bẩm sinh khi bị hiến tế.[/color]\n"
	for tid in innate:
		t += "[b]%s[/b]: %s\n" % [Defs.tname(tid), Defs.TRAITS[tid]["text"]]
	for tid in slots:
		if tid != "":
			t += "[b]+%s[/b] (thừa hưởng): %s\n" % [Defs.tname(tid), Defs.TRAITS[tid]["text"]]
	if Defs.EVOLUTIONS.has(id):
		var ev: Dictionary = Defs.EVOLUTIONS[id]
		t += "[i]Tiến hoá thành %s khi có %s.[/i]\n" % [Defs.cname(ev["to"]), Defs.tname(ev["needs"])]
	if extra != "":
		t += extra + "\n"
	t += "[color=#888][i]%s[/i][/color]" % d.get("flavor", "")
	info_l.text = t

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

func _on_cell_input(e: InputEvent, row: String, lane: int) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			click_cell(row, lane)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_reset_selection()
			_refresh()

func _reset_selection() -> void:
	state = "idle"
	sel_cid = -1
	sacs = []
	move_uid = -1

func _say(msg: String) -> void:
	prompt_l.text = msg
	_log("[color=#f99]%s[/color]" % msg)

func click_card(cid: int) -> void:
	if busy or battle.phase != "player":
		return
	if state == "card" and sel_cid == cid:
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
	state = "card"
	sel_cid = cid
	_refresh()

func click_cell(row: String, lane: int) -> void:
	if busy or battle.phase != "player" or row != "p":
		return
	var u := battle.unit_at(Battle.P, lane)
	match state:
		"card":
			var c := battle.find_card(sel_cid)
			var cost := battle.card_cost(c)
			if not u.is_empty() and u["uid"] in sacs:
				if sacs.size() == cost:
					await _place(lane)
				else:
					sacs.erase(u["uid"])
					_refresh()
				return
			if not u.is_empty():
				if sacs.size() < cost:
					sacs.append(u["uid"])
					_refresh()
				elif cost == 0:
					_say("Làn này đang có sinh vật. Thẻ miễn phí cần làn trống.")
				else:
					_say("Đã đủ %d vật hiến tế. Nhấp lại một vật để bỏ chọn." % cost)
				return
			if sacs.size() < cost:
				_say("Cần chọn đủ %d vật hiến tế trước (đang có %d)." % [cost, sacs.size()])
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
					_say("Chỉ được sang làn kề đang trống.")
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
	if not (lane in battle.valid_lanes(sacs)):
		_say("Làn này đang có sinh vật mà bạn không hiến tế.")
		return
	busy = true
	var tr: Dictionary = {}
	var opts: Array = battle.transfer_options(card, sacs)
	if not opts.is_empty():
		var choices: Array = []
		for t in opts:
			choices.append({"id": t, "label": "Truyền %s — %s" % [Defs.tname(t), Defs.TRAITS[t]["text"]]})
		choices.append({"id": "__none", "label": "Không truyền đặc tính"})
		var pick: String = await ask("Truyền đặc tính", "Truyền tối đa một đặc tính bẩm sinh của vật hiến tế có dấu sang %s." % Defs.cname(card["id"]), choices, "transfer")
		if pick == "__cancel":
			busy = false
			_refresh()
			return
		if pick != "__none":
			var plan: Dictionary = battle.transfer_plan(card, pick)
			tr = {"trait": pick, "mutate": false, "slot": -1}
			if plan["mutation"]:
				var ans: String = await ask("Đột biến!", "%s + %s → %s: %s" % [Defs.tname(pick), Defs.tname(plan["partner"]), Defs.tname(Defs.MUTATION_ID), Defs.TRAITS[Defs.MUTATION_ID]["text"]],
					[{"id": "accept", "label": "Chấp nhận đột biến (cặp đặc tính bị tiêu thụ, đột biến chiếm 1 ô)"},
					 {"id": "decline", "label": "Từ chối: truyền như thường"}], "mutation")
				if ans == "__cancel":
					busy = false
					_refresh()
					return
				if ans == "accept":
					tr["mutate"] = true
					if plan["mut_slot"] < 0:
						var sl := await _ask_slot(card, "Chọn ô để Huyết Độc thay thế", false)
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
func ask(title: String, body: String, options: Array, kind: String = "", cancellable := true) -> String:
	if selftest:
		return _auto_answer(kind, options)
	for ch in modal_box.get_children():
		ch.queue_free()
	var tl := _label(title, 22, Color(1, 0.85, 0.5))
	modal_box.add_child(tl)
	if body != "":
		var bl := _label(body, 15, Color(0.9, 0.9, 0.9))
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(530, 0)
		modal_box.add_child(bl)
	for o in options:
		var b := _button(o["label"], _modal_pick.bind(o["id"]))
		b.custom_minimum_size = Vector2(530, 40)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		modal_box.add_child(b)
	if cancellable:
		modal_box.add_child(_button("Huỷ", _modal_pick.bind("__cancel")))
	modal.visible = true
	await modal_done
	return _modal_result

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

# ---- display model

var fx: Control
var _view := {}
var _anim := false
var _pulse_tweens: Array[Tween] = []
var _hand_panels := {}

func _snapshot() -> Dictionary:
	var us := {}
	for side in 2:
		for l in LANES:
			var uid: int = battle.board[side][l]
			if uid != 0:
				us[uid] = battle.units[uid].duplicate(true)
	var hand_ids: Array = []
	for c in battle.hand:
		hand_ids.append(c["cid"])
	return {"board": battle.board.duplicate(true), "units": us, "hp": battle.hp.duplicate(),
		"queue": battle.queue.duplicate(true), "hand": hand_ids}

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
	return cells["%s%d" % ["p" if side == Battle.P else "e", lane]]

func _lane_of(uid: int) -> int:
	for side in 2:
		for l in LANES:
			if _view["board"][side][l] == uid:
				return l
	return -1

func _side_of(uid: int) -> int:
	return _view["units"][uid]["side"] if _view["units"].has(uid) else battle.unit(uid).get("side", 0)

# ---- individual events

func _play(e: Dictionary) -> void:
	match e["t"]:
		"battle_start":
			await _banner("Trận %d: %s" % [e["battle"] + 1, e["enemy"]], Color(1, 0.8, 0.5), 1.0)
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
			await _lunge(_cell(e["side"], e["lane"]), e["side"], e["target"] == "summoner")
		"attack_skipped":
			_float(_cell(e["side"], e["lane"]), "choáng", Color(1, 0.9, 0.4))
			await _wait(0.3)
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
	var c0: Control = cells[row + "0"]
	var grid_rect := Rect2(c0.global_position, cells["%s%d" % [row, LANES - 1]].global_position + c0.size - c0.global_position)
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

func _describe(e: Dictionary) -> String:
	match e["t"]:
		"battle_start":
			return "[b]=== Trận %d: %s ===[/b]" % [e["battle"] + 1, e["enemy"]]
		"turn_start":
			if e["side"] == Battle.P:
				return "[b]— Lượt %d: bạn —[/b]" % e["turn"]
			return "[b]— Lượt %d: địch —[/b]" % e["turn"]
		"draw":
			return "Rút %s" % Defs.cname(e["id"]) if e["from"] == "deck" else "Nhận %s miễn phí" % Defs.cname(e["id"])
		"play":
			return "Chơi %s vào làn %d" % [_sname(e["id"], Battle.P), e["lane"] + 1]
		"sacrifice":
			return "  Hiến tế %s (làn %d)" % [_sname(e["id"], e["side"]), e["lane"] + 1]
		"transfer":
			return "  %s nhận %s" % [_uname(e["uid"]), Defs.tname(e["trait"])]
		"mutation":
			return "  [color=#f6a]ĐỘT BIẾN: %s có %s[/color]" % [_uname(e["uid"]), Defs.tname(e["id"])]
		"move":
			return "%s: làn %d → %d" % [_uname(e["uid"]), e["from"] + 1, e["to"] + 1]
		"attack":
			if e["target"] == "summoner":
				return "%s (làn %d) đánh thẳng %s" % [_uname(e["uid"]), e["lane"] + 1, _who(1 - e["side"])]
			return "%s (làn %d) đánh %s" % [_uname(e["uid"]), e["lane"] + 1, _uname(e["target_uid"])]
		"attack_skipped":
			return "%s bị choáng, bỏ lượt đánh" % _uname(e["uid"])
		"blocked":
			return "  %s chặn đòn (Mai Cứng)" % _uname(e["uid"])
		"damage":
			var why := ""
			match e["kind"]:
				"poison": why = " (độc)"
				"moon": why = " (Trăng Máu)"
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
			return "%s vào làn %d" % [_sname(e["unit"]["id"], Battle.E), e["unit"]["lane"] + 1]
		"arrival_wait":
			return "%s chờ (làn %d bị chiếm)" % [_sname(e["id"], Battle.E), e["lane"] + 1]
		"stun":
			return "  %s bị Tơ Choáng" % _uname(e["uid"])
		"web_set":
			return "  %s giăng tơ ở làn %d" % [_uname(e["uid"]), e["lane"] + 1]
		"spawn":
			return "  %s xuất hiện ở làn %d" % [_sname(e["unit"]["id"], e["unit"]["side"]), e["unit"]["lane"] + 1]
		"spawn_vanish":
			return "  %s không còn chỗ, biến mất" % _sname(e["id"], e["side"])
		"evolve_progress":
			return "  %s sẵn sàng tiến hoá" % _uname(e["uid"])
		"evolve":
			return "[color=#fd6]TIẾN HOÁ: %s → %s[/color]" % [Defs.cname(e["from"]), Defs.cname(e["to"])]
		"moon":
			return "[color=#f66]Trăng Máu[/color]"
		"battle_end":
			return "[b]=== %s thắng trận ===[/b]" % _who(e["winner"])
	return ""

# ------------------------------------------------------------------ run flow

func _battle_over() -> void:
	busy = true
	var r := run.end_battle(battle)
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
				ropts.append({"id": str(i), "label": "Thẻ %s · hiến tế %d · %d/%d · %s" % [d["name"], d["cost"], d["atk"], d["hp"], _traits_line(d["innate"], [])]})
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
			return "accept" if _plan.get("transfer", {}).get("mutate", false) else "decline"
		"slot":
			return str(int(_plan.get("transfer", {}).get("slot", 0)))
		"end":
			return "stop"
	return String(options[0]["id"])

func _run_selftest() -> void:
	var t0 := Time.get_ticks_msec()
	var turns := 0
	while _selftest_result == "" and turns < 120:
		await get_tree().process_frame
		if battle.phase != "player" or busy:
			continue
		# play cards as the greedy bot would, but through the UI's own click handlers
		for step in 10:
			while busy:
				await get_tree().process_frame
			var best: Dictionary = {}
			var best_s := 0.5
			for a in Bots.candidates(battle):
				var s := Bots.score_action(battle, a)
				if s > best_s:
					best_s = s
					best = a
			if best.is_empty():
				break
			_plan = best
			var hand_before := battle.hand.size()
			click_card(best["card"]["cid"])
			for uid in best["sacs"]:
				click_cell("p", battle.unit(uid)["lane"])
			await click_cell("p", best["lane"])
			if battle.hand.size() == hand_before:
				_fail("UI không chơi được hành động bot: %s" % str(best))
				return
			await get_tree().process_frame
			if battle.phase == "over":
				break
		while busy:
			await get_tree().process_frame
		if battle.phase == "player":
			_end_turn()
			turns += 1
	var ok := _selftest_result == "won"
	print("SELFTEST %s turns=%d time=%dms seed=%d" % [_selftest_result, turns, Time.get_ticks_msec() - t0, seed_value])
	get_tree().quit(0 if _selftest_result != "" else 1)

func _fail(msg: String) -> void:
	print("SELFTEST FAIL: ", msg)
	get_tree().quit(1)
