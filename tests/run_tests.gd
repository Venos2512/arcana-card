extends SceneTree
## godot --headless --path . -s tests/run_tests.gd   (thoát mã khác 0 nếu có test hỏng)

const FILES := [
	"res://tests/test_rules.gd",
	"res://tests/test_ritual.gd",
	"res://tests/test_traits.gd",
	"res://tests/test_run.gd",
	"res://tests/test_grid.gd",
	"res://tests/test_phase1.gd",
	"res://tests/test_phase2.gd",
]

var passed := 0
var failed := 0
var cur_name := ""
var fail_msgs: Array = []

func check(cond: bool, msg: String = "") -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		fail_msgs.append("%s :: %s" % [cur_name, msg])
		print("  FAIL ", cur_name, " :: ", msg)

func eq(a, b, msg: String = "") -> void:
	check(a == b, "%s (nhận %s, mong %s)" % [msg, str(a), str(b)])

func _init() -> void:
	var total_tests := 0
	for f in FILES:
		var scr = load(f)
		if scr == null:
			failed += 1
			print("KHÔNG TẢI ĐƯỢC ", f)
			continue
		var inst = scr.new()
		for m in inst.get_method_list():
			var n: String = m["name"]
			if n.begins_with("test_"):
				cur_name = f.get_file().get_basename() + "." + n
				total_tests += 1
				inst.call(n, self)
	print("")
	print("TESTS: %d hàm, %d kiểm tra đạt, %d hỏng" % [total_tests, passed, failed])
	quit(1 if failed > 0 else 0)
