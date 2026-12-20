class_name VoxelWorld
extends RefCounted
# Локальный воксельный слой: загруженные колонки 16×H×16 и дельты изменений.
# Дельты хранятся отдельно от генерации и переживают выгрузку/загрузку колонок.

var macro: MacroWorld
var registry: BlockRegistry
var generator: ChunkGenerator
var last_error: String = ""

var _columns: Dictionary = {}          # Vector2i -> ChunkColumn
var _deltas: Dictionary = {}           # Vector3i -> numeric block id
var _deltas_by_column: Dictionary = {} # Vector2i -> Dictionary[Vector3i, int]


func _init(p_macro: MacroWorld, p_registry: BlockRegistry) -> void:
	macro = p_macro
	registry = p_registry
	generator = ChunkGenerator.new(macro, registry)


static func floor_div(a: int, b: int) -> int:
	var q: int = a / b
	if a % b != 0 and ((a < 0) != (b < 0)):
		q -= 1
	return q


func column_coord_of(x: int, z: int) -> Vector2i:
	return Vector2i(floor_div(x, ChunkGenerator.CHUNK_SIZE), floor_div(z, ChunkGenerator.CHUNK_SIZE))


func in_bounds(pos: Vector3i) -> bool:
	return pos.x >= 0 and pos.z >= 0 and pos.x < macro.size_x and pos.z < macro.size_z \
		and pos.y >= 0 and pos.y < macro.height


func has_column(cx: int, cz: int) -> bool:
	return _columns.has(Vector2i(cx, cz))


func get_column(cx: int, cz: int) -> ChunkColumn:
	return _columns.get(Vector2i(cx, cz), null)


func get_loaded_coords() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key in _columns.keys():
		out.append(key)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y)
	return out


func ensure_column(cx: int, cz: int) -> ChunkColumn:
	var coord := Vector2i(cx, cz)
	if _columns.has(coord):
		return _columns[coord]
	if cx < 0 or cz < 0 or cx * ChunkGenerator.CHUNK_SIZE >= macro.size_x or cz * ChunkGenerator.CHUNK_SIZE >= macro.size_z:
		return null
	var blocks: PackedByteArray = generator.generate_column(cx, cz)
	var column := ChunkColumn.new(coord, macro.height, blocks)
	_apply_column_deltas(column)
	_columns[coord] = column
	return column


func install_column(cx: int, cz: int, blocks: PackedByteArray) -> bool:
	var expected: int = ChunkColumn.WIDTH * ChunkColumn.DEPTH * macro.height
	if blocks.size() != expected:
		last_error = "неверный размер данных колонки"
		return false
	if cx < 0 or cz < 0 or cx * ChunkGenerator.CHUNK_SIZE >= macro.size_x or cz * ChunkGenerator.CHUNK_SIZE >= macro.size_z:
		last_error = "координаты колонки вне мира"
		return false
	var coord := Vector2i(cx, cz)
	var column := ChunkColumn.new(coord, macro.height, blocks)
	_apply_column_deltas(column)
	_columns[coord] = column
	return true


func unload_column(cx: int, cz: int) -> void:
	_columns.erase(Vector2i(cx, cz))


func _apply_column_deltas(column: ChunkColumn) -> void:
	var column_deltas: Dictionary = _deltas_by_column.get(column.coord, {})
	for raw_pos in column_deltas.keys():
		var pos: Vector3i = raw_pos
		var lx: int = pos.x - column.coord.x * ChunkColumn.WIDTH
		var lz: int = pos.z - column.coord.y * ChunkColumn.DEPTH
		if column.in_local_bounds(lx, pos.y, lz):
			column.set_block(lx, pos.y, lz, int(column_deltas[raw_pos]))


func get_block(pos: Vector3i) -> int:
	var air_id: int = registry.get_id(&"air")
	if not in_bounds(pos):
		return air_id
	if _deltas.has(pos):
		return int(_deltas[pos])
	var col_coord := column_coord_of(pos.x, pos.z)
	if _columns.has(col_coord):
		var column: ChunkColumn = _columns[col_coord]
		return column.get_world_block(pos.x, pos.y, pos.z)
	return generator.block_at_world(pos.x, pos.y, pos.z)


func _store_delta(pos: Vector3i, block_id: int) -> void:
	_deltas[pos] = block_id
	var col_coord := column_coord_of(pos.x, pos.z)
	if not _deltas_by_column.has(col_coord):
		_deltas_by_column[col_coord] = {}
	_deltas_by_column[col_coord][pos] = block_id
	if _columns.has(col_coord):
		var column: ChunkColumn = _columns[col_coord]
		var lx: int = pos.x - col_coord.x * ChunkColumn.WIDTH
		var lz: int = pos.z - col_coord.y * ChunkColumn.DEPTH
		column.set_block(lx, pos.y, lz, block_id)


func set_block(pos: Vector3i, block_id: int, _source: StringName = &"player") -> StringName:
	if not in_bounds(pos):
		return &"out_of_bounds"
	var definition: Dictionary = registry.get_def(block_id)
	if definition.is_empty():
		return &"unknown_block"
	var current: int = get_block(pos)
	if current == block_id:
		return &""
	var bedrock_id: int = registry.get_id(&"bedrock")
	if current == bedrock_id or block_id == bedrock_id:
		return &"bedrock"
	var col_coord := column_coord_of(pos.x, pos.z)
	if not _columns.has(col_coord):
		if ensure_column(col_coord.x, col_coord.y) == null:
			return &"out_of_bounds"
	_store_delta(pos, block_id)
	return &""


func delta_count() -> int:
	return _deltas.size()


func get_deltas_for_column(cx: int, cz: int) -> Dictionary:
	return _deltas_by_column.get(Vector2i(cx, cz), {}).duplicate()


func get_all_deltas() -> Dictionary:
	return _deltas.duplicate()


func clear_deltas() -> void:
	_deltas.clear()
	_deltas_by_column.clear()


func serialize_deltas() -> Array:
	var positions: Array = _deltas.keys()
	positions.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		if a.z != b.z:
			return a.z < b.z
		return a.y < b.y)
	var out: Array = []
	for raw_pos in positions:
		var pos: Vector3i = raw_pos
		var block_id: int = int(_deltas[pos])
		var definition: Dictionary = registry.get_def(block_id)
		if definition.is_empty():
			continue
		out.append({
			"pos": [pos.x, pos.y, pos.z],
			"block": str(definition["id"]),
		})
	return out


func apply_saved_deltas(entries: Array) -> bool:
	if typeof(entries) != TYPE_ARRAY:
		return false
	var parsed: Array = []
	for raw_entry in entries:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw_entry
		var raw_pos: Variant = entry.get("pos", null)
		if typeof(raw_pos) != TYPE_ARRAY or raw_pos.size() != 3:
			return false
		for axis in range(3):
			var coord: Variant = raw_pos[axis]
			if typeof(coord) != TYPE_INT and typeof(coord) != TYPE_FLOAT:
				return false
		var pos := Vector3i(int(raw_pos[0]), int(raw_pos[1]), int(raw_pos[2]))
		if not in_bounds(pos):
			return false
		var block_name: Variant = entry.get("block", null)
		if typeof(block_name) != TYPE_STRING and typeof(block_name) != TYPE_STRING_NAME:
			return false
		var block_id: int = registry.get_id(StringName(str(block_name)))
		if block_id < 0:
			return false
		parsed.append([pos, block_id])
	for pair in parsed:
		_store_delta(pair[0], int(pair[1]))
	return true
