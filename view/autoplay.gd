extends Node
## Chế độ tự chơi để kiểm thử giao diện: dùng SỰ KIỆN CHUỘT/PHÍM THẬT (Input.parse_input_event) tại
## vị trí đã chiếu lên màn hình, chơi đúng lộ trình dự kiến qua hai trận, chụp ảnh ở các thời điểm chính.
## Thoát 0 nếu mọi kiểm tra đạt, 1 nếu hết giờ hoặc sai lệch.

const Bots = preload("res://tests/bots.gd")
const Defs = preload("res://core/defs.gd")
const Codex = preload("res://core/codex.gd")

var m
var shots_dir := ""
var t_start := 0
var shots_taken: Array = []
var evo_shot := false
var mut_shot := false
const TIMEOUT_MS := 420000

func attach(main) -> void:
	m = main
	shots_dir = String(m.args.get("shots", ""))
	if shots_dir == "":
		shots_dir = OS.get_user_data_dir() + "/shots"
	DirAccess.make_dir_recursive_absolute(shots_dir)
	t_start = Time.get_ticks_msec()
	_run()

func _fail(msg: String) -> void:
	printerr("AUTOPLAY FAIL: " + msg)
	print("AUTOPLAY FAIL: " + msg)
	await _shot("zz_fail")
	Engine.time_scale = 1.0
	get_tree().quit(1)

func _check_time(where: String) -> bool:
	if Time.get_ticks_msec() - t_start > TIMEOUT_MS:
		await _fail("hết giờ tại " + where)
		return false
	return true

func _shot(name: String) -> void:
	if m.args.has("noshots"):      # đo thời gian khung hình sạch: không đọc lại ảnh
		shots_taken.append(name)
		print("shot ", name, " (bỏ qua)")
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [shots_dir, name])
	shots_taken.append(name)
	print("shot ", name)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _sleep(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

# ------------------------------------------------------------------ nhập liệu thật

func _win_pos(canvas_pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * canvas_pos

func _move_to(canvas_pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _win_pos(canvas_pos)
	ev.global_position = ev.position
	ev.relative = Vector2(1, 1)
	Input.parse_input_event(ev)
	await _frames(2)

func click(canvas_pos: Vector2) -> void:
	await _move_to(canvas_pos)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = _win_pos(canvas_pos)
		ev.global_position = ev.position
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		Input.parse_input_event(ev)
		await _frames(2)
	await _frames(2)

func click_control(c: Control) -> void:
	await click(c.get_global_rect().get_center())

func key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(2)

func right_drag(from: Vector2, delta: Vector2) -> void:
	await _move_to(from)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = _win_pos(from)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(ev)
	await _frames(2)
	for i in 8:
		var mm := InputEventMouseMotion.new()
		mm.position = _win_pos(from + delta * float(i + 1) / 8.0)
		mm.global_position = mm.position
		mm.relative = delta / 8.0
		mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(mm)
		await _frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.pressed = false
	up.position = _win_pos(from + delta)
	up.global_position = up.position
	Input.parse_input_event(up)
	await _frames(2)

# ------------------------------------------------------------------ chờ trạng thái

func _wait_idle(where: String) -> bool:
	var g = m.game
	while true:
		if not await _check_time(where):
			return false
		if g.battle != null and g.battle.is_over():
			return true
		if g.is_idle():
			return true
		# tăng tốc hoạt ảnh bằng nhấp chuột thật nếu đang bận và không có hộp thoại
		await _sleep(0.15)
	return true

func _wait_modal(where: String, secs: float = 25.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not m.hud.modal_open or m.hud.last_options.is_empty():
		await _sleep(0.1)
		if Time.get_ticks_msec() - t0 > secs * 1000.0:
			await _fail("không thấy hộp thoại: " + where)
			return false
	await _sleep(0.35)
	return true

func _click_option(opt: String, where: String) -> bool:
	var b: Button = m.hud.option_button(opt)
	if b == null:
		await _fail("không có lựa chọn '%s' ở %s" % [opt, where])
		return false
	await click_control(b)
	await _sleep(0.3)
	return true

func _wait_battle_over_or_idle() -> void:
	await _wait_idle("chờ lượt")

# ------------------------------------------------------------------ chơi một hành động qua giao diện

## a = {card, sacs, lane, transfer}; shot_names tuỳ chọn: {"donor": ..., "trait": ..., "mut": ..., "after": ...}
func play_action(a: Dictionary, shot_names: Dictionary = {}) -> bool:
	var g = m.game
	var card: Dictionary = a["card"]
	var cid: int = card["cid"]
	var p: Vector2 = g.screen_of_hand(cid)
	if p.x < 0:
		await _fail("thẻ không có trên tay: %s" % card["id"])
		return false
	await _move_to(p)
	await _sleep(0.45)
	p = g.screen_of_hand(cid)
	await click(p)
	if g.state != "card":
		await _fail("chọn thẻ %s không vào trạng thái card (%s) toast=%s pick=%s hand=%s" % [card["id"], g.state, m.hud.toast_l.text, str(g.pick(p)), str(g.battle.can_play_card(cid))])
		return false
	for uid in a["sacs"]:
		var up: Vector2 = g.screen_of_unit(uid)
		if up.x < 0:
			await _fail("không tìm thấy vật hiến tế")
			return false
		await click(up)
	if not a["sacs"].is_empty() and shot_names.has("donor"):
		await _sleep(0.5)
		await _shot(shot_names["donor"])
	var lane: int = a["lane"]
	var target: Vector2 = g.screen_of_unit(g.battle.unit_at(0, lane)["uid"]) if not g.battle.unit_at(0, lane).is_empty() else g.screen_of_slot(0, lane)
	await click(target)
	# xử lý chuỗi hộp thoại
	var tr: Dictionary = a["transfer"]
	var guard := 0
	while true:
		guard += 1
		if guard > 200:
			await _fail("kẹt trong chuỗi hộp thoại")
			return false
		if not await _check_time("hộp thoại"):
			return false
		await _sleep(0.2)
		if m.hud.modal_open and not m.hud.last_options.is_empty():
			await _sleep(0.3)
			var has_none: bool = m.hud.option_button("__none") != null
			if has_none:
				if shot_names.has("trait"):
					await _shot(shot_names["trait"])
				if tr.is_empty():
					if not await _click_option("__none", "truyền đặc tính"):
						return false
				else:
					if not await _click_option(tr["trait"], "truyền đặc tính"):
						return false
				continue
			if m.hud.option_button("accept") != null:
				if shot_names.has("mut"):
					await _shot(shot_names["mut"])
				var want: String = "accept" if (not tr.is_empty() and tr["mutate"]) else "decline"
				if not await _click_option(want, "đột biến"):
					return false
				continue
			var sl: String = str(tr.get("slot", 0)) if not tr.is_empty() else "skip"
			if m.hud.option_button(sl) == null:
				sl = "0"
			if not await _click_option(sl, "chọn ô"):
				return false
			continue
		if g.busy:
			continue
		break
	await _wait_idle("sau hành động")
	if shot_names.has("after"):
		await _shot(shot_names["after"])
	return true

var _threat_shot := 0

func end_turn_click() -> void:
	# rê chuột lên nút Kết thúc lượt: hiện thẻ báo đòn; chụp lượt đầu của mỗi trận
	var c: Control = m.hud.end_btn
	await _move_to(c.get_global_rect().get_center())
	await _sleep(0.5)
	if m.game.battle != null and m.game.battle.turn >= 2 and _threat_shot < 2:
		_threat_shot += 1
		await _shot("15_threat_preview_%d" % _threat_shot)
	await click_control(m.hud.end_btn)

# ------------------------------------------------------------------ một lượt theo lộ trình

func _find_card(g, id: String) -> Dictionary:
	for c in g.battle.hand:
		if c["id"] == id:
			return c
	return {}

func _scripted(card_id: String, sac_id: String, mutate: bool, trait_id: String) -> Dictionary:
	var b = m.game.battle
	var card := _find_card(m.game, card_id)
	var sac := {}
	for u in b.units_on(0):
		if u["id"] == sac_id and b.is_eligible(u):
			sac = u
			break
	if card.is_empty() or sac.is_empty():
		return {}
	var best_lane := -1
	var best := -1e9
	for l in b.valid_lanes([sac["uid"]]):
		var s: float = Bots.lane_score(b, l, card_id)
		if s > best:
			best = s
			best_lane = l
	var tr := {}
	if trait_id != "" and trait_id in b.transfer_options(card, [sac["uid"]]):
		var plan: Dictionary = b.transfer_plan(card, trait_id)
		tr = {"trait": trait_id, "mutate": mutate and plan["mutation"], "slot": plan["plain_slot"] if plan["plain_slot"] >= 0 else 0}
	return {"card": card, "sacs": [sac["uid"]], "lane": best_lane, "transfer": tr}

func _free_action(id: String) -> Dictionary:
	var b = m.game.battle
	var c := _find_card(m.game, id)
	if c.is_empty():
		return {}
	var lanes: Array = b.valid_lanes([])
	if lanes.is_empty():
		return {}
	var best_lane: int = lanes[0]
	var best := -1e9
	for l in lanes:
		var s: float = Bots.lane_score(b, l, id)
		if s > best:
			best = s
			best_lane = l
	return {"card": c, "sacs": [], "lane": best_lane, "transfer": {}}

func _greedy_action(no_fresh: bool = false) -> Dictionary:
	var b = m.game.battle
	var best := {}
	var best_s := 0.5
	for a in Bots.candidates(b):
		var skip := false
		for uid in a["sacs"]:
			var uu: Dictionary = b.unit(uid)
			if uu["id"] in ["wolf", "plague_wolf"] and ("blood_venom" in uu["slots"] or "lifesteal" in uu["slots"]) and b.stats["evolutions"] == 0 and b.turn <= 5:
				skip = true
			if no_fresh and uu["born"] >= b.turn:
				skip = true       # kịch bản giữ nguyên: không hiến tế sinh vật vừa vào bàn lượt này
		if skip:
			continue
		var s: float = Bots.score_action(b, a)
		if s > best_s:
			best_s = s
			best = a
	return best

func play_turn(bi: int) -> bool:
	var b = m.game.battle
	var turn: int = b.turn
	var names := {}
	var act := {}
	if bi == 0 and turn == 1:
		act = _scripted("bat", "acolyte", false, "")
		names = {"donor": "03_donor_selection", "after": "03b_first_summon"}
	elif bi == 0 and turn == 2:
		act = _scripted("wolf", "bat", false, "lifesteal")
		names = {"donor": "03c_donor_selection_soi", "trait": "04_trait_choice", "after": "05_emerged_soi"}
	elif bi == 1 and turn == 1:
		act = _scripted("viper", "acolyte", false, "")
	elif bi == 1 and turn == 2:
		act = _scripted("wolf", "viper", true, "venom")
		names = {"donor": "08a_donor_selection_b2", "trait": "08b_trait_choice_b2", "mut": "08_mutation_offer", "after": "09_after_mutation"}
	if not act.is_empty():
		if not await play_action(act, names):
			return false
	# thẻ miễn phí
	for id in ["turtle", "rat"]:
		while true:
			var fa := _free_action(id)
			if fa.is_empty():
				break
			if not await play_action(fa):
				return false
	var scripted_turn := not act.is_empty()   # lượt kịch bản: bot tham lam không hiến tế thêm (luật mới cho hiến tế ngay)
	for step in 12:
		var ga := _greedy_action(scripted_turn)
		if ga.is_empty():
			break
		if not await play_action(ga):
			return false
		if m.game.battle.is_over():
			return true
	return true

func play_battle(bi: int) -> bool:
	var g = m.game
	var guard := 0
	while true:
		guard += 1
		if guard > 40:
			await _fail("trận %d quá dài" % (bi + 1))
			return false
		if not await _wait_idle("đầu lượt"):
			return false
		if g.battle.is_over():
			return true
		if guard == 1:
			await _sleep(0.8)
			await _shot("02_b1_start" if bi == 0 else "07_b2_start")
		if not await play_turn(bi):
			return false
		if g.battle.is_over():
			return true
		var evo_before: int = g.battle.stats["evolutions"]
		var turn_before: int = g.battle.turn
		await end_turn_click()
		# chờ hoạt ảnh lượt địch / tiến hoá, chụp lúc tiến hoá xảy ra
		var t0 := Time.get_ticks_msec()
		while true:
			if not await _check_time("lượt địch"):
				return false
			await _sleep(0.1)
			if g.evolve_stage == "build" and not evo_shot:
				evo_shot = true
				await _sleep(0.9)
				await _shot("10_evolution_build")
				var guard2 := 0
				while g.evolve_stage != "burst" and guard2 < 60:
					guard2 += 1
					await _sleep(0.05)
				await _sleep(0.2)
				await _shot("10_evolution")
				guard2 = 0
				while g.evolve_stage != "done" and guard2 < 100:
					guard2 += 1
					await _sleep(0.05)
				await _sleep(0.4)
				await _shot("10b_evolution_after")
			if g.battle.turn > turn_before and g.is_idle():
				break
			if g.battle.is_over() and not g.busy:
				break
			if Time.get_ticks_msec() - t0 > 90000:
				await _fail("lượt địch không kết thúc")
				return false
	return true

# ------------------------------------------------------------------ toàn bộ kịch bản

func _run() -> void:
	await _sleep(1.5)
	await _shot("01_title")
	var codex_path := ProjectSettings.globalize_path(String(m.codex.path)) if "path" in m.codex else ""
	# bấm Bắt đầu
	var sb: Button = m.hud.option_button("start")
	if sb == null:
		await _fail("không có nút Bắt đầu")
		return
	await click_control(sb)
	await _sleep(2.0)
	# thử nhìn quanh bằng chuột phải kéo, rồi chuột phải không kéo (huỷ)
	if not await _wait_idle("trận 1"):
		return
	await right_drag(Vector2(960, 500), Vector2(180, -60))
	await _sleep(0.4)
	await _shot("02b_look_around")
	await right_drag(Vector2(960, 500), Vector2(-180, 60))
	if not await play_battle(0):
		return
	if m.game.battle.winner != 0:
		await _fail("thua trận 1")
		return
	# giữ đặc tính
	if not await _wait_modal("giữ đặc tính", 30.0):
		return
	await _shot("05b_keep_trait")
	var kept := false
	for s in m.run.survivors:
		if s["id"] in ["wolf", "plague_wolf"] and "lifesteal" in s["traits"]:
			if not await _click_option("%d:%s" % [s["cid"], "lifesteal"], "giữ đặc tính"):
				return
			kept = true
			break
	if not kept:
		await _fail("Sói không còn sống với Hút Máu sau trận 1")
		return
	# phần thưởng
	if not await _wait_modal("phần thưởng", 20.0):
		return
	await _shot("06_reward")
	var ridx := -1
	for i in m.run.rewards.size():
		if m.run.rewards[i]["kind"] == "card" and m.run.rewards[i]["id"] == "viper":
			ridx = i
	if ridx < 0:
		await _fail("không có Rắn trong phần thưởng")
		return
	if not await _click_option(str(ridx), "phần thưởng"):
		return
	await _sleep(2.5)
	if not await _wait_idle("trận 2"):
		return
	if m.run.battle_index != 1:
		await _fail("không sang trận 2")
		return
	# thẻ Sói giữ lại phải còn Hút Máu
	var kept_ok := false
	for c in m.game.battle.hand:
		if c["id"] == "wolf" and "lifesteal" in c["slots"]:
			kept_ok = true
	if not kept_ok:
		await _fail("Sói giữ lại không có Hút Máu ở trận 2")
		return
	if not await play_battle(1):
		return
	if m.game.battle.winner != 0:
		await _fail("thua trận 2")
		return
	if not m.codex.has("mutations", "blood_venom"):
		await _fail("Cổ thư không ghi đột biến Huyết Độc")
		return
	if not m.codex.has("evolutions", "plague_wolf"):
		await _fail("Cổ thư không ghi tiến hoá Sói Dịch")
		return
	# màn hình thắng
	if not await _wait_modal("màn hình thắng", 20.0):
		return
	await _shot("11_win")
	# mở Cổ thư từ màn hình thắng
	if not await _click_option("codex", "Cổ thư"):
		return
	await _sleep(1.0)
	await _shot("13_codex")
	if not await _click_option("tab_1", "tab Đặc tính"):
		return
	await _sleep(0.5)
	await _shot("13b_codex_traits")
	if not await _click_option("tab_2", "tab Đột biến"):
		return
	await _sleep(0.5)
	await _shot("13c_codex_mutations")
	if not await _click_option("ok", "đóng Cổ thư"):
		return
	await _sleep(0.6)
	if not await _wait_modal("màn hình thắng (lại)", 10.0):
		return
	if not await _click_option("restart", "Chơi lại"):
		return
	await _sleep(3.0)
	if not await _wait_idle("ván mới"):
		return
	if m.run.battle_index != 0:
		await _fail("Chơi lại không về trận 1")
		return
	await _shot("12_fresh_run")
	# Cổ thư vẫn nhớ sau khi chơi lại (đọc lại từ tệp)
	var c2 = Codex.new(m.codex.path)
	if not (c2.has("mutations", "blood_venom") and c2.has("evolutions", "plague_wolf")):
		await _fail("Cổ thư không được lưu bền")
		return
	# mở Cổ thư bằng nút thật trong trận
	await click_control(m.hud.hud_root.get_node("Btn_Cổ thư"))
	await _sleep(1.0)
	await _shot("14_codex_in_battle")
	if not await _click_option("ok", "đóng Cổ thư"):
		return
	print("AUTOPLAY OK shots=%d time=%.1fs" % [shots_taken.size(), (Time.get_ticks_msec() - t_start) / 1000.0])
	await _sleep(0.3)
	get_tree().quit(0)
