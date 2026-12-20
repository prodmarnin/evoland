class_name BlockRegistry
extends RefCounted
# Реестр блоков из JSON-определений (kind="block").
# Числовые ID стабильны внутри мира; air обязан иметь numeric_id=0.

var last_error: String = ""

var _by_numeric: Dictionary = {}
var _by_name: Dictionary = {}


func load_from_dir(dir_path: String) -> bool:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		last_error = "не удалось открыть каталог блоков: %s" % dir_path
		return false
	var files: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with(".") and not dir.current_is_dir() and entry.ends_with(".json"):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	if files.is_empty():
		last_error = "в каталоге нет JSON-файлов блоков: %s" % dir_path
		return false
	for file_name in files:
		if not load_file(dir_path.path_join(file_name)):
			return false
	return true


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		last_error = "файл блоков не найден: %s" % path
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		last_error = "некорректный JSON блоков: %s" % path
		return false
	if str(parsed.get("kind", "")) != "block":
		last_error = "ожидался kind=block: %s" % path
		return false
	var defs: Variant = parsed.get("definitions", [])
	if typeof(defs) != TYPE_ARRAY:
		last_error = "definitions должен быть списком: %s" % path
		return false

	var temp_numeric: Dictionary = {}
	var temp_name: Dictionary = {}
	for index in range(defs.size()):
		var item: Variant = defs[index]
		if typeof(item) != TYPE_DICTIONARY:
			last_error = "%s: определение #%d не объект" % [path, index]
			return false
		var raw_id := str(item.get("id", ""))
		if raw_id.strip_edges() == "":
			last_error = "%s: пустой id блока" % path
			return false
		var numeric_value: Variant = item.get("numeric_id", null)
		if typeof(numeric_value) != TYPE_INT and typeof(numeric_value) != TYPE_FLOAT:
			last_error = "%s: блок %s без numeric_id" % [path, raw_id]
			return false
		var numeric_id := int(numeric_value)
		if numeric_id < 0:
			last_error = "%s: блок %s имеет отрицательный numeric_id" % [path, raw_id]
			return false
		if temp_numeric.has(numeric_id) or _by_numeric.has(numeric_id):
			last_error = "%s: дубликат numeric_id=%d" % [path, numeric_id]
			return false
		if temp_name.has(raw_id) or _by_name.has(StringName(raw_id)):
			last_error = "%s: дубликат id блока %s" % [path, raw_id]
			return false
		var color_text := str(item.get("color", "#ff00ff"))
		var color := Color.from_string(color_text, Color.MAGENTA)
		var definition := {
			"id": StringName(raw_id),
			"numeric_id": numeric_id,
			"display_name": str(item.get("display_name", raw_id)),
			"color": color,
			"solid": bool(item.get("solid", true)),
			"liquid": bool(item.get("liquid", false)),
			"breakable": bool(item.get("breakable", true)),
			"drop": StringName(str(item.get("drop", ""))),
			"hardness": float(item.get("hardness", 1.0)),
		}
		temp_numeric[numeric_id] = definition
		temp_name[StringName(raw_id)] = definition

	for numeric_id in temp_numeric:
		_by_numeric[numeric_id] = temp_numeric[numeric_id]
	for block_name in temp_name:
		_by_name[block_name] = temp_name[block_name]
	if _by_name.has(&"air") and int(_by_name[&"air"]["numeric_id"]) != 0:
		last_error = "air должен иметь numeric_id=0"
		return false
	return true


func size() -> int:
	return _by_numeric.size()


func max_numeric_id() -> int:
	var max_id := -1
	for numeric_id in _by_numeric.keys():
		max_id = maxi(max_id, int(numeric_id))
	return max_id


func get_id(block_name: StringName) -> int:
	var key := StringName(str(block_name))
	if not _by_name.has(key):
		return -1
	return int(_by_name[key]["numeric_id"])


func get_def(numeric_id: int) -> Dictionary:
	return _by_numeric.get(numeric_id, {})


func is_solid(numeric_id: int) -> bool:
	var definition: Dictionary = get_def(numeric_id)
	return bool(definition.get("solid", false))


func is_liquid(numeric_id: int) -> bool:
	var definition: Dictionary = get_def(numeric_id)
	return bool(definition.get("liquid", false))


func is_breakable(numeric_id: int) -> bool:
	var definition: Dictionary = get_def(numeric_id)
	return bool(definition.get("breakable", false))


func get_color(numeric_id: int) -> Color:
	var definition: Dictionary = get_def(numeric_id)
	return definition.get("color", Color.MAGENTA)


func get_display_name(numeric_id: int) -> String:
	var definition: Dictionary = get_def(numeric_id)
	return str(definition.get("display_name", "?"))


func get_drop(numeric_id: int) -> StringName:
	var definition: Dictionary = get_def(numeric_id)
	return definition.get("drop", &"")


func all_numeric_ids() -> Array[int]:
	var ids: Array[int] = []
	for numeric_id in _by_numeric.keys():
		ids.append(int(numeric_id))
	ids.sort()
	return ids
