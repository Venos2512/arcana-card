extends RefCounted
## Codex: a persistent record across runs. The path is injected so tests never touch the real save.

const Defs = preload("res://core/defs.gd")
const DEFAULT_PATH := "user://cothu.json"

var path: String = DEFAULT_PATH
var data := {"mutations": [], "evolutions": [], "creatures": [], "traits": []}

func _init(p: String = DEFAULT_PATH) -> void:
	path = p
	load_file()

func load_file() -> void:
	data = {"mutations": [], "evolutions": [], "creatures": [], "traits": []}
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		for k in data.keys():
			if parsed.has(k) and typeof(parsed[k]) == TYPE_ARRAY:
				# old saves store the Vietnamese IDs: migrate them to the English ones
				var ids: Array = []
				for id in parsed[k]:
					var en := Defs.from_legacy(String(id))
					if not (en in ids):
						ids.append(en)
				data[k] = ids

func save_file() -> bool:
	var dir := path.get_base_dir()
	if dir != "" and not dir.begins_with("user://") and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true

func has(kind: String, id: String) -> bool:
	return data.has(kind) and id in data[kind]

## Returns true if the entry is new (and has been saved to disk).
func record(kind: String, id: String) -> bool:
	if not data.has(kind):
		data[kind] = []
	if id in data[kind]:
		return false
	data[kind].append(id)
	save_file()
	return true

func reset_for_tests() -> void:
	data = {"mutations": [], "evolutions": [], "creatures": [], "traits": []}
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
