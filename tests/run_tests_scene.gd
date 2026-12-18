extends Node
## Runs the tests like tests/run_tests.gd, but as a scene (for when there is no command line, e.g. Xogot on iPad).
## Open tests/run_tests_scene.tscn and run it (F6). Results are printed to Output.

const Runner = preload("res://tests/run_tests.gd")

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

func _ready() -> void:
	var total_tests := 0
	for f in Runner.FILES:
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
	var l := Label.new()
	l.text = "TESTS: %d hàm, %d đạt, %d hỏng\n%s" % [total_tests, passed, failed, "\n".join(fail_msgs)]
	l.position = Vector2(20, 20)
	add_child(l)
