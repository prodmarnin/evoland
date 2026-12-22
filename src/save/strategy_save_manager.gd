class_name StrategySaveManager
extends RefCounted
# Сохранение/загрузка стратегического живого мира EVOLAND (v1):
# seed/метаданные мира, часы, эволюция, цивилизация, камера и выбранная клетка.
# Необязательная секция "hero" хранит играбельного героя и не ломает старые сейвы.

const SAVE_VERSION: int = 1
const KEY_CAMERA: Array[String] = ["focus_x", "focus_z", "distance", "yaw_deg", "pitch_deg"]


static func build_state(macro: MacroWorld, clock: SimulationClock, evolution: EvolutionEngine,
		civilization: CivilizationEngine, camera_state: Dictionary, selected_cell: Vector2i,
		hero_state: Dictionary = {}) -> Dictionary:
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"world": macro.serialize_meta(),
		"clock": clock.serialize(),
		"evolution": evolution.serialize_state(),
		"civilization": civilization.serialize_state(),
		"camera": {
			"focus_x": float(camera_state.get("focus_x", 0.0)),
			"focus_z": float(camera_state.get("focus_z", 0.0)),
			"distance": float(camera_state.get("distance", 190.0)),
			"yaw_deg": float(camera_state.get("yaw_deg", 35.0)),
			"pitch_deg": float(camera_state.get("pitch_deg", 52.0)),
		},
		"selected_cell": [selected_cell.x, selected_cell.y],
	}
	if not hero_state.is_empty():
		data["hero"] = hero_state
	return data


static func _is_int_like(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		return is_finite(f) and f == floorf(f)
	return false


static func _is_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		return is_finite(value)
	return false


static func validate_state(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	for key in ["version", "world", "clock", "evolution", "civilization", "camera", "selected_cell"]:
		if not data.has(key):
			return false
	if not _is_int_like(data["version"]) or int(data["version"]) != SAVE_VERSION:
		return false
	if typeof(data["world"]) != TYPE_DICTIONARY:
		return false
	var world: Dictionary = data["world"]
	for int_key in ["seed", "size_x", "size_z", "height", "sea_level", "cell_size", "generator_version"]:
		if not world.has(int_key) or not _is_int_like(world[int_key]):
			return false
	if int(world["size_x"]) <= 0 or int(world["size_z"]) <= 0 or int(world["height"]) <= 0 or int(world["cell_size"]) <= 0:
		return false
	if typeof(data["clock"]) != TYPE_DICTIONARY:
		return false
	var clock := SimulationClock.new()
	if not clock.deserialize(data["clock"]):
		return false
	if typeof(data["evolution"]) != TYPE_DICTIONARY or not EvolutionEngine.validate_state(data["evolution"]):
		return false
	if typeof(data["civilization"]) != TYPE_DICTIONARY or not CivilizationEngine.validate_state(data["civilization"]):
		return false
	if typeof(data["camera"]) != TYPE_DICTIONARY:
		return false
	var camera: Dictionary = data["camera"]
	for key in KEY_CAMERA:
		if not camera.has(key) or not _is_number(camera[key]):
			return false
	if float(camera["distance"]) <= 0.0:
		return false
	if typeof(data["selected_cell"]) != TYPE_ARRAY or (data["selected_cell"] as Array).size() != 2:
		return false
	var cell_raw: Array = data["selected_cell"]
	if not _is_int_like(cell_raw[0]) or not _is_int_like(cell_raw[1]):
		return false
	var gw: int = int(data["evolution"].get("grid_width", -1))
	var gh: int = int(data["evolution"].get("grid_height", -1))
	if gw <= 0 or gh <= 0:
		return false
	var cx: int = int(cell_raw[0])
	var cz: int = int(cell_raw[1])
	if cx < 0 or cz < 0 or cx >= gw or cz >= gh:
		return false
	return true


static func save_atomic(path: String, data: Dictionary) -> Error:
	return SaveManager.save_atomic(path, data)


static func load_save(path: String) -> Dictionary:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var text: String = FileAccess.get_file_as_string(candidate)
		if text.strip_edges() == "":
			continue
		var json := JSON.new()
		if json.parse(text) != OK:
			continue
		if typeof(json.data) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = json.data
		if not data.has("version") or not _is_int_like(data["version"]):
			continue
		if int(data["version"]) > SAVE_VERSION:
			return {}
		if int(data["version"]) != SAVE_VERSION:
			continue
		if validate_state(data):
			return data
	return {}
