class_name SaveManager
extends RefCounted
# Сохранение/загрузка мира EVOLAND (JSON + атомарная запись + .bak + версии).
# Снимок — plain data: метаданные мира, дельты блоков, игрок, инвентарь, часы,
# эволюция и цивилизация.

const SAVE_VERSION: int = 3


static func build_state(world: VoxelWorld, player: Dictionary, inventory: Inventory,
		clock: SimulationClock, evolution: EvolutionEngine = null,
		civilization: CivilizationEngine = null) -> Dictionary:
	var pos_value: Variant = player.get("position", Vector3.ZERO)
	var position: Vector3 = pos_value if pos_value is Vector3 else Vector3.ZERO
	return {
		"version": SAVE_VERSION,
		"world": world.macro.serialize_meta(),
		"clock": clock.serialize(),
		"player": {
			"position": [position.x, position.y, position.z],
			"yaw": float(player.get("yaw", 0.0)),
			"pitch": float(player.get("pitch", 0.0)),
			"third_person": bool(player.get("third_person", false)),
		},
		"inventory": inventory.serialize(),
		"deltas": world.serialize_deltas(),
		"evolution": evolution.serialize_state() if evolution != null else {"needs_init": true},
		"civilization": civilization.serialize_state() if civilization != null else {"needs_init": true},
	}


static func validate_save(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	for key in ["version", "world", "clock", "player", "inventory", "deltas", "evolution", "civilization"]:
		if not data.has(key):
			return false
	var version_value: Variant = _parse_int(data["version"])
	if version_value == null or int(version_value) != SAVE_VERSION:
		return false

	var world_value: Variant = data["world"]
	if typeof(world_value) != TYPE_DICTIONARY:
		return false
	var world: Dictionary = world_value
	for int_key in ["seed", "size_x", "size_z", "height", "sea_level", "cell_size", "generator_version"]:
		var parsed: Variant = _parse_int(world.get(int_key, null))
		if parsed == null:
			return false
	if int(_parse_int(world["size_x"])) <= 0 or int(_parse_int(world["size_z"])) <= 0:
		return false
	if int(_parse_int(world["height"])) <= 0 or int(_parse_int(world["cell_size"])) <= 0:
		return false

	var clock_value: Variant = data["clock"]
	if typeof(clock_value) != TYPE_DICTIONARY:
		return false
	var clock_check := SimulationClock.new()
	if not clock_check.deserialize(clock_value):
		return false

	var inventory_value: Variant = data["inventory"]
	if typeof(inventory_value) != TYPE_DICTIONARY:
		return false
	var inventory_check := Inventory.new()
	if not inventory_check.deserialize(inventory_value):
		return false

	var player_value: Variant = data["player"]
	if typeof(player_value) != TYPE_DICTIONARY:
		return false
	var player: Dictionary = player_value
	var pos_value: Variant = player.get("position", null)
	if typeof(pos_value) != TYPE_ARRAY or pos_value.size() != 3:
		return false
	for coord in pos_value:
		if typeof(coord) != TYPE_INT and typeof(coord) != TYPE_FLOAT:
			return false
	if typeof(player.get("yaw", null)) != TYPE_INT and typeof(player.get("yaw", null)) != TYPE_FLOAT:
		return false
	if typeof(player.get("pitch", null)) != TYPE_INT and typeof(player.get("pitch", null)) != TYPE_FLOAT:
		return false
	if typeof(player.get("third_person", null)) != TYPE_BOOL:
		return false

	var deltas_value: Variant = data["deltas"]
	if typeof(deltas_value) != TYPE_ARRAY:
		return false
	for raw_entry in deltas_value:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw_entry
		var entry_pos: Variant = entry.get("pos", null)
		if typeof(entry_pos) != TYPE_ARRAY or entry_pos.size() != 3:
			return false
		for coord in entry_pos:
			if typeof(coord) != TYPE_INT and typeof(coord) != TYPE_FLOAT:
				return false
		var block_name: Variant = entry.get("block", null)
		if typeof(block_name) != TYPE_STRING and typeof(block_name) != TYPE_STRING_NAME:
			return false
		if str(block_name).strip_edges() == "":
			return false

	var evolution_value: Variant = data["evolution"]
	if typeof(evolution_value) != TYPE_DICTIONARY:
		return false
	var evolution: Dictionary = evolution_value
	if evolution.has("needs_init"):
		if typeof(evolution["needs_init"]) != TYPE_BOOL or not evolution["needs_init"]:
			return false
	elif not EvolutionEngine.validate_state(evolution):
		return false

	var civilization_value: Variant = data["civilization"]
	if typeof(civilization_value) != TYPE_DICTIONARY:
		return false
	var civilization: Dictionary = civilization_value
	if civilization.has("needs_init"):
		if typeof(civilization["needs_init"]) != TYPE_BOOL or not civilization["needs_init"]:
			return false
	elif not CivilizationEngine.validate_state(civilization):
		return false
	return true


static func save_atomic(path: String, data: Dictionary) -> Error:
	var base_dir: String = path.get_base_dir()
	if base_dir != "":
		var global_dir: String = ProjectSettings.globalize_path(base_dir)
		if not DirAccess.dir_exists_absolute(global_dir):
			var mkdir_error: Error = DirAccess.make_dir_recursive_absolute(global_dir)
			if mkdir_error != OK:
				return mkdir_error
	var tmp_path: String = path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var text: String = JSON.stringify(data)
	var write_ok: bool = file.store_string(text)
	file.close()
	if not write_ok:
		return ERR_FILE_CANT_WRITE
	var global_path: String = ProjectSettings.globalize_path(path)
	var global_bak: String = ProjectSettings.globalize_path(path + ".bak")
	var global_tmp: String = ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(path + ".bak"):
		DirAccess.remove_absolute(global_bak)
	if FileAccess.file_exists(path):
		var backup_error: Error = DirAccess.rename_absolute(global_path, global_bak)
		if backup_error != OK:
			return backup_error
	var rename_error: Error = DirAccess.rename_absolute(global_tmp, global_path)
	if rename_error != OK:
		if FileAccess.file_exists(path + ".bak") and not FileAccess.file_exists(path):
			DirAccess.rename_absolute(global_bak, global_path)
		return rename_error
	return OK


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
		var version_value: Variant = _parse_int(data.get("version", null))
		if version_value == null:
			continue
		var version: int = version_value
		if version < 1:
			continue
		if version > SAVE_VERSION:
			return {}
		if version < SAVE_VERSION:
			var migrated: Variant = _migrate(data, version)
			if migrated == null:
				continue
			data = migrated
			version = int(data.get("version", SAVE_VERSION))
		data["version"] = version
		if validate_save(data):
			return data
	return {}


static func _migrate(data: Dictionary, from_version: int) -> Variant:
	var version: int = from_version
	if version == 1:
		data["evolution"] = {"needs_init": true}
		version = 2
	if version == 2:
		data["civilization"] = {"needs_init": true}
		version = 3
	if version == SAVE_VERSION:
		data["version"] = SAVE_VERSION
		return data
	return null


static func _parse_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		if is_finite(f) and f == floorf(f) and absf(f) <= 2147483647.0:
			return int(f)
	return null
