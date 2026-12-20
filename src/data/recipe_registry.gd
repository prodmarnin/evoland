class_name RecipeRegistry
extends RefCounted
# Реестр рецептов крафта из JSON-определений (kind="recipe").

var last_error: String = ""

var _recipes: Dictionary = {}
var _order: Array[String] = []


func load_from_dir(dir_path: String) -> bool:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		last_error = "не удалось открыть каталог рецептов: %s" % dir_path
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
		last_error = "в каталоге нет JSON-файлов рецептов: %s" % dir_path
		return false
	for file_name in files:
		if not load_file(dir_path.path_join(file_name)):
			return false
	return true


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		last_error = "файл рецептов не найден: %s" % path
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		last_error = "некорректный JSON рецептов: %s" % path
		return false
	if str(parsed.get("kind", "")) != "recipe":
		last_error = "ожидался kind=recipe: %s" % path
		return false
	var defs: Variant = parsed.get("definitions", [])
	if typeof(defs) != TYPE_ARRAY:
		last_error = "definitions должен быть списком: %s" % path
		return false

	var temp: Dictionary = {}
	for index in range(defs.size()):
		var item: Variant = defs[index]
		if typeof(item) != TYPE_DICTIONARY:
			last_error = "%s: рецепт #%d не объект" % [path, index]
			return false
		var recipe_id := str(item.get("id", "")).strip_edges()
		if recipe_id == "":
			last_error = "%s: пустой id рецепта" % path
			return false
		if temp.has(recipe_id) or _recipes.has(recipe_id):
			last_error = "%s: дубликат рецепта %s" % [path, recipe_id]
			return false
		for side in ["inputs", "outputs"]:
			var entries: Variant = item.get(side, null)
			if typeof(entries) != TYPE_ARRAY or entries.is_empty():
				last_error = "%s: рецепт %s: %s должен быть непустым списком" % [path, recipe_id, side]
				return false
			for list_index in range(entries.size()):
				var entry: Variant = entries[list_index]
				if typeof(entry) != TYPE_DICTIONARY:
					last_error = "%s: рецепт %s: %s[%d] не объект" % [path, recipe_id, side, list_index]
					return false
				if str(entry.get("item", "")).strip_edges() == "":
					last_error = "%s: рецепт %s: пустой item" % [path, recipe_id]
					return false
				var count: Variant = entry.get("count", null)
				if typeof(count) != TYPE_INT and typeof(count) != TYPE_FLOAT:
					last_error = "%s: рецепт %s: count не число" % [path, recipe_id]
					return false
				if int(count) <= 0:
					last_error = "%s: рецепт %s: count должен быть > 0" % [path, recipe_id]
					return false
		var normalized := {
			"id": recipe_id,
			"inputs": [],
			"outputs": [],
		}
		for side in ["inputs", "outputs"]:
			for entry in item[side]:
				normalized[side].append({"item": str(entry["item"]), "count": int(entry["count"])})
		temp[recipe_id] = normalized

	for recipe_id in temp.keys():
		_recipes[recipe_id] = temp[recipe_id]
		_order.append(recipe_id)
	return true


func size() -> int:
	return _recipes.size()


func get_recipes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for recipe_id in _order:
		if _recipes.has(recipe_id):
			out.append(_recipes[recipe_id])
	return out


func get_recipe(recipe_id: StringName) -> Dictionary:
	return _recipes.get(str(recipe_id), {})
