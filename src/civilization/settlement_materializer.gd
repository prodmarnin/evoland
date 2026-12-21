class_name SettlementMaterializer
extends RefCounted
# Детерминированная воксельная материализация поселения на макро-клетке:
# главный дом 5×5 и две хижины 3×3 (доски, древесина, каменный кирпич).
# Пишет в дельты VoxelWorld (или через ChunkStreamer.apply_edit для перестройки меша).

static func _place(voxel_world: VoxelWorld, streamer: ChunkStreamer, pos: Vector3i, block_id: int) -> int:
	if block_id < 0:
		return 0
	var error: StringName
	if streamer != null:
		error = streamer.apply_edit(pos, block_id, &"settlement")
	else:
		error = voxel_world.set_block(pos, block_id, &"settlement")
	if error == &"":
		return 1
	return 0


static func _surface_base(macro: MacroWorld, origin_x: int, origin_z: int, size: int) -> int:
	var max_h: int = 0
	for dz in range(size):
		for dx in range(size):
			var h: int = macro.height_at_world(origin_x + dx, origin_z + dz)
			if h > max_h:
				max_h = h
	return max_h + 1


static func _build_structure(voxel_world: VoxelWorld, streamer: ChunkStreamer, macro: MacroWorld,
		origin_x: int, origin_z: int, size: int,
		planks_id: int, wood_id: int, bricks_id: int) -> int:
	var base_y: int = _surface_base(macro, origin_x, origin_z, size)
	if base_y + 3 >= macro.height:
		return 0
	var placed: int = 0
	var door_x: int = size / 2
	for dz in range(size):
		for dx in range(size):
			var x: int = origin_x + dx
			var z: int = origin_z + dz
			if x < 0 or z < 0 or x >= macro.size_x or z >= macro.size_z:
				continue
			placed += _place(voxel_world, streamer, Vector3i(x, base_y, z), planks_id)
			var perimeter: bool = dx == 0 or dx == size - 1 or dz == 0 or dz == size - 1
			if not perimeter:
				continue
			if dz == 0 and dx == door_x:
				continue
			placed += _place(voxel_world, streamer, Vector3i(x, base_y + 1, z), wood_id)
			placed += _place(voxel_world, streamer, Vector3i(x, base_y + 2, z), bricks_id)
			placed += _place(voxel_world, streamer, Vector3i(x, base_y + 3, z), planks_id)
	return placed


static func materialize(voxel_world: VoxelWorld, registry: BlockRegistry, settlement: Dictionary,
		macro: MacroWorld, streamer: ChunkStreamer = null) -> int:
	if voxel_world == null or registry == null or macro == null or typeof(settlement) != TYPE_DICTIONARY:
		return 0
	if bool(settlement.get("materialized", false)):
		return 0
	var raw_cell: Variant = settlement.get("cell", null)
	if not (raw_cell is Vector2i):
		return 0
	var cell: Vector2i = raw_cell
	if not macro.in_bounds_cell(cell):
		return 0
	if macro.biome_id[macro.cell_index(cell)] == MacroWorld.OCEAN:
		return 0
	var planks_id: int = registry.get_id(&"planks")
	var wood_id: int = registry.get_id(&"wood")
	var bricks_id: int = registry.get_id(&"stone_bricks")
	if planks_id < 0 or wood_id < 0 or bricks_id < 0:
		return 0
	var cell_origin_x: int = cell.x * MacroWorld.CELL_SIZE
	var cell_origin_z: int = cell.y * MacroWorld.CELL_SIZE
	var placed: int = 0
	# Главный дом 5×5 в центре клетки и две хижины 3×3 по углам.
	placed += _build_structure(voxel_world, streamer, macro,
		cell_origin_x + 6, cell_origin_z + 6, 5, planks_id, wood_id, bricks_id)
	placed += _build_structure(voxel_world, streamer, macro,
		cell_origin_x + 11, cell_origin_z + 3, 3, planks_id, wood_id, bricks_id)
	placed += _build_structure(voxel_world, streamer, macro,
		cell_origin_x + 11, cell_origin_z + 11, 3, planks_id, wood_id, bricks_id)
	if placed > 0:
		settlement["materialized"] = true
	return placed
