extends Node
## Điều phối ứng dụng: tiêu đề, ván chơi hai trận, giữ đặc tính, phần thưởng, kết thúc, menu.
## Tham số dòng lệnh (sau --): --autoplay --shots=<thư mục> --seed=N --codex=<đường dẫn> --no-hints

const Defs = preload("res://core/defs.gd")
const RunState = preload("res://core/run_state.gd")
const Codex = preload("res://core/codex.gd")
const Hud = preload("res://view/hud.gd")
const GameView = preload("res://view/game_view.gd")
const SfxScript = preload("res://view/sfx.gd")

var hud
var game
var run
var codex
var sfx
var args := {}
var autoplay_node
var seed_value := 0
var hints_on := true
var flow := "title"           # title | battle | keep | reward | end | menu
var event_log: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	sfx = SfxScript.new()
	sfx.name = "Sfx"
	get_tree().root.add_child.call_deferred(sfx)
	var cpath: String = args.get("codex", "user://cothu.json")
	if args.has("autoplay") and not args.has("codex"):
		cpath = "user://test_cothu_autoplay.json"
	codex = Codex.new(cpath)
	if args.has("autoplay"):
		codex.reset_for_tests()
	seed_value = int(args.get("seed", 0))
	hints_on = not args.has("no-hints")

	game = GameView.new()
	game.name = "Game"
	add_child(game)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.build()
	game.setup(hud)
	game.hints_on = hints_on
	var q0 := 0 if (OS.has_feature("web") or OS.has_feature("mobile")) else 1
	if FileAccess.file_exists("user://quality.txt"):
		q0 = int(FileAccess.get_file_as_string("user://quality.txt"))
	if args.has("quality"):
		q0 = int(args["quality"])
	game.apply_quality(q0)
	game.battle_finished.connect(_on_battle_finished)
	game.menu_requested.connect(_open_menu)
	hud.end_turn_pressed.connect(func(): game.request_end_turn())
	hud.cancel_pressed.connect(func(): game._cancel_action())
	hud.codex_pressed.connect(_open_codex)
	hud.rules_pressed.connect(func(): if not hud.modal_open: await hud.show_rules())
	hud.menu_pressed.connect(_open_menu)
	hud.title_action.connect(_on_title_action)
	await get_tree().process_frame
	await _warm_up()
	if args.has("autoplay"):
		autoplay_node = load("res://view/autoplay.gd").new()
		autoplay_node.name = "Autoplay"
		add_child(autoplay_node)
		autoplay_node.attach(self)
	hud.show_title(false)
	flow = "title"
	game.interactive = false

func _on_title_action(a: String) -> void:
	match a:
		"start":
			hud.hide_title()
			_new_run()
		"codex":
			_open_codex()
		"rules":
			if not hud.modal_open:
				await hud.show_rules()
		"quit":
			get_tree().quit()

func _new_run() -> void:
	seed_value = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system()) % 100000 + 1
	run = RunState.new()
	run.start_run(seed_value, codex)
	_begin_battle()

func _begin_battle() -> void:
	flow = "battle"
	var b = run.new_battle()
	game.start_battle(b, run, codex)
	game.interactive = true
	if run.battle_index == 1 and run.lent_viper:
		await hud.show_info("Rắn được cho mượn", "Bạn chưa chọn Rắn Nọc Độc làm phần thưởng, nên Rắn Nọc Độc được [b]cho mượn trong trận này[/b] để bạn vẫn thấy được đột biến. Nó sẽ không ở lại bộ bài.", "Tiếp tục", 760.0)
	var evs: Array = b.start()
	await game.replay(evs)

func _on_battle_finished(winner: int) -> void:
	game.interactive = false
	var res: String = run.end_battle(game.battle)
	match res:
		"lost":
			flow = "end"
			await _end_flow(false, "Máu của bạn đã cạn. Nghi lễ thất bại, nhưng Cổ thư vẫn nhớ những gì bạn đã khám phá.")
		"won":
			flow = "end"
			var extra := ""
			if codex.has("evolutions", "plague_wolf"):
				extra = "\nBạn đã chứng kiến Sói tiến hoá thành Sói Dịch."
			elif codex.has("mutations", Defs.MUTATION_ID):
				extra = "\nBạn đã khám phá đột biến Huyết Độc."
			await _end_flow(true, "Giám Mục Dịch gục ngã. Hai trận nghi lễ đã hoàn tất.%s" % extra)
		"keep":
			await _keep_flow()

func _end_flow(win: bool, detail: String) -> void:
	while true:
		var r: String = await hud.end_screen(win, detail)
		if r == "codex":
			await hud.show_codex(codex)
			continue
		break
	await get_tree().process_frame
	_new_run()

func _keep_flow() -> void:
	flow = "keep"
	await get_tree().create_timer(0.3).timeout
	hud.banner("Chiến thắng trận 1", "", Color(1, 0.88, 0.55), 0.9)
	await get_tree().create_timer(1.2).timeout
	if run.survivors.is_empty():
		await hud.show_info("Giữ lại đặc tính", "Không có sinh vật nào còn sống mang đặc tính thừa hưởng, nên không có gì để giữ. Mọi đặc tính thừa hưởng đều tan đi. Tiếp tục sang phần thưởng.", "Tiếp tục", 760.0)
		run.skip_keep()
	else:
		var opts: Array = []
		for s in run.survivors:
			for t in s["traits"]:
				opts.append({"id": "%d:%s" % [s["cid"], t], "kind": "card", "card_id": s["id"], "slots": [t, ""], "label": "%s giữ %s" % [Defs.cname(s["id"]), Defs.tname(t)], "sub": Defs.TRAITS[t]["text"]})
		opts.append({"id": "skip", "kind": "text", "label": "Không giữ gì", "sub": "Mọi đặc tính thừa hưởng sẽ mất."})
		var pick: String = await hud.ask_cards("Giữ lại đặc tính", "Chọn MỘT sinh vật còn sống và MỘT đặc tính để giữ trên thẻ của nó, miễn phí, cho trận sau. Các đặc tính khác sẽ mất.", opts, 1500.0)
		if pick == "skip" or pick == "__cancel":
			run.skip_keep()
		else:
			var parts := pick.split(":")
			run.choose_keep(int(parts[0]), parts[1])
	flow = "reward"
	var ropts: Array = []
	for i in run.rewards.size():
		var r: Dictionary = run.rewards[i]
		if r["kind"] == "card":
			var d: Dictionary = Defs.CREATURES[r["id"]]
			var sub := "Tốn %d máu%s" % [d["cost"], " · có dấu hiến tế" if d["marked"] else ""]
			ropts.append({"id": str(i), "kind": "card", "card_id": r["id"], "slots": ["", ""], "label": "Thẻ %s" % d["name"], "sub": sub})
		else:
			ropts.append({"id": str(i), "kind": "coin", "label": "%d Đồng Cổ" % r["amount"], "sub": "Tiền cổ để dành."})
	var rp: String = await hud.ask_cards("Phần thưởng", "Chọn một thẻ để thêm vào bộ bài, hoặc lấy Đồng Cổ.", ropts, 1400.0)
	run.choose_reward(int(rp))
	await get_tree().process_frame
	await _begin_battle()

func _open_menu() -> void:
	if hud.modal_open or game.busy or flow != "battle":
		return
	while true:
		var r: String = await hud.show_menu(not sfx.muted, game.hints_on, game.quality)
		match r:
			"resume", "__cancel":
				return
			"restart":
				seed_value = 0
				_new_run()
				return
			"sound":
				sfx.set_muted(not sfx.muted)
			"quality":
				game.apply_quality((game.quality + 1) % 3)
				_save_quality()
			"hints":
				game.hints_on = not game.hints_on
				game._update_prompt()
			"quit":
				get_tree().quit()
				return

## Màn hình chờ: nạp luồng nền mọi mô hình/tranh rồi dựng thử từng sinh vật, thẻ và hiệu ứng một lần
## để trình biên dịch shader/pipeline chạy xong trước khi chơi (tránh giật giữa ván).
func _warm_up() -> void:
	hud.show_loading("Đang chuẩn bị nghi lễ…")
	var paths: Array = []
	# bản web không có luồng: nạp đồng bộ từng tệp (mỗi khung hình một tệp để màn hình chờ vẫn chạy)
	var threaded: bool = (not OS.has_feature("web")) or OS.has_feature("threads")
	for cid in Defs.CREATURES.keys():
		var id := Defs.asset_id(cid)
		for p in ["res://assets/models/%s.glb" % id, "res://assets/art/cards/%s.png" % id, "res://assets/art/cards/%s_huyetdoc.png" % id]:
			if ResourceLoader.exists(p):
				paths.append(p)
				if threaded:
					ResourceLoader.load_threaded_request(p)
	if not threaded:
		for p in paths:
			load(p)
			await get_tree().process_frame
		paths.clear()
	var pending := paths.duplicate()
	var guard := 0
	while not pending.is_empty() and guard < 1200:
		guard += 1
		var still: Array = []
		for p in pending:
			var st := ResourceLoader.load_threaded_get_status(p)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				still.append(p)
		pending = still
		await get_tree().process_frame
	game.warm_up()
	for i in 6:
		await get_tree().process_frame
	game.warm_up_done()
	hud.hide_loading()

func _save_quality() -> void:
	var f := FileAccess.open("user://quality.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(str(game.quality))

func _open_codex() -> void:
	if hud.modal_open:
		return
	await hud.show_codex(codex)
