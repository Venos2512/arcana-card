extends Node2D
## Runs the roguelike simulation in the editor (F6). Raise RUNS for more runs.

const Sim = preload("res://tests/sim_rogue.gd")
@export var runs := 12
@export var seed0 := 1000
## >0: only print the first battle of this seed
@export var trace_seed := 0

func _ready() -> void:
	var l := Label.new()
	l.position = Vector2(20, 20)
	if trace_seed > 0:
		var tr: String = Sim.trace_first(trace_seed)
		print(tr)
		l.text = tr
		add_child(l)
		return
	l.text = "Đang mô phỏng %d ván..." % runs
	add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	var st: Dictionary = Sim.run(runs, seed0)
	var rep: String = Sim.report(st)
	print(rep)
	l.text = rep
