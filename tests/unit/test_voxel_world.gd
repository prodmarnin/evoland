extends RefCounted
# Тесты VoxelWorld: загрузка колонок, правки, дельты, сериализация, ошибки.

func _make(t) -> Array:
	var registry := BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		t.fail("реестр блоков не загружен")
		return []
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	return [macro, registry, world]

func test_ensure_and_get_block(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var spawn := macro.find_spawn()
	var cell := macro.cell_of(spawn.x, spawn.z)
	var h := macro.height_at_cell(cell)
	var col := world.ensure_column(spawn.x / 16, spawn.z / 16)
	t.check(col != null, "колонка загружена")
	t.eq(world.has_column(spawn.x / 16, spawn.z / 16), true, "has_column")
	var ground := world.get_block(Vector3i(spawn.x, h, spawn.z))
	t.eq(registry.is_solid(ground), true, "поверхность в spawn твёрдая")
	var above := world.get_block(Vector3i(spawn.x, macro.height - 1, spawn.z))
	t.eq(above, registry.get_id(&"air"), "высоко над миром воздух")
	t.eq(world.get_block(Vector3i(-5, 10, 0)), registry.get_id(&"air"), "вне мира воздух")
	return true

func test_set_block_and_deltas(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var spawn := macro.find_spawn()
	var col_coord := Vector2i(spawn.x / 16, spawn.z / 16)
	world.ensure_column(col_coord.x, col_coord.y)
	var pos := Vector3i(spawn.x, macro.height - 1, spawn.z)
	t.eq(world.get_block(pos), registry.get_id(&"air"), "до правки воздух")
	var stone := registry.get_id(&"stone")
	t.eq(world.set_block(pos, stone), &"", "установка stone")
	t.eq(world.get_block(pos), stone, "блок stone установлен")
	t.eq(world.delta_count(), 1, "дельта записана")
	t.eq(world.set_block(pos, stone), &"", "повторная установка идемпотентна")
	t.eq(world.delta_count(), 1, "дельта не задублирована")
	var saved := world.serialize_deltas()
	t.eq(saved.size(), 1, "сериализована одна дельта")
	t.eq(saved[0]["pos"], [pos.x, pos.y, pos.z], "координаты дельты")
	t.eq(saved[0]["block"], "stone", "имя блока в дельте")

	# Новый мир с тем же seed применяет дельту, даже без загрузки колонки.
	var world2 := VoxelWorld.new(MacroWorld.new(2026), registry)
	t.eq(world2.apply_saved_deltas(saved), true, "дельты применены")
	t.eq(world2.get_block(pos), stone, "дельта видна до загрузки колонки")
	world2.ensure_column(col_coord.x, col_coord.y)
	t.eq(world2.get_block(pos), stone, "дельта применена к загруженной колонке")
	t.eq(world2.delta_count(), 1, "дельта сохранена")

	# Выгрузка/повторная загрузка сохраняет правку.
	world.unload_column(col_coord.x, col_coord.y)
	t.eq(world.get_block(pos), stone, "дельта доступна после выгрузки")
	world.ensure_column(col_coord.x, col_coord.y)
	t.eq(world.get_block(pos), stone, "дельта применена при повторной загрузке")
	world.clear_deltas()
	t.eq(world.delta_count(), 0, "дельты очищены")
	return true

func test_errors_bounds_bedrock_unknown(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var spawn := macro.find_spawn()
	var col := Vector2i(spawn.x / 16, spawn.z / 16)
	world.ensure_column(col.x, col.y)
	var stone := registry.get_id(&"stone")
	var air := registry.get_id(&"air")
	var bedrock := registry.get_id(&"bedrock")
	t.eq(world.set_block(Vector3i(-1, 5, 0), stone), &"out_of_bounds", "x вне мира")
	t.eq(world.set_block(Vector3i(0, 128, 0), stone), &"out_of_bounds", "y вне мира")
	t.eq(world.set_block(Vector3i(0, 5, 1024), stone), &"out_of_bounds", "z вне мира")
	t.eq(world.set_block(Vector3i(spawn.x, 5, spawn.z), 999), &"unknown_block", "неизвестный блок")
	t.eq(world.set_block(Vector3i(spawn.x, 0, spawn.z), air), &"bedrock", "нельзя сломать bedrock")
	t.eq(world.set_block(Vector3i(spawn.x, 5, spawn.z), bedrock), &"bedrock", "нельзя ставить bedrock")
	t.eq(world.get_block(Vector3i(spawn.x, 0, spawn.z)), bedrock, "bedrock на месте")
	return true

func test_apply_saved_deltas_validation_atomic(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var bad_block := [{"pos": [0, 10, 0], "block": "no_such_block"}]
	t.eq(world.apply_saved_deltas(bad_block), false, "неизвестный блок отклонён")
	var bad_pos := [{"pos": [0, 10], "block": "stone"}]
	t.eq(world.apply_saved_deltas(bad_pos), false, "неверная позиция отклонена")
	var partial := [
		{"pos": [0, 10, 0], "block": "stone"},
		{"pos": [1, 10, 0], "block": "no_such_block"},
	]
	t.eq(world.apply_saved_deltas(partial), false, "частично битый список отклонён")
	t.eq(world.delta_count(), 0, "ни одна дельта не применилась")
	var good := [
		{"pos": [4, 20, 5], "block": "planks"},
		{"pos": [5, 20, 5], "block": "stone"},
	]
	t.eq(world.apply_saved_deltas(good), true, "валидные дельты применены")
	t.eq(world.delta_count(), 2, "две дельты")
	t.eq(world.get_block(Vector3i(4, 20, 5)), registry.get_id(&"planks"), "planks в дельте")
	return true

func test_install_column(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var world: VoxelWorld = setup[2]
	var spawn := macro.find_spawn()
	var coord := Vector2i(spawn.x / 16, spawn.z / 16)
	var blocks := world.generator.generate_column(coord.x, coord.y)
	t.eq(world.install_column(coord.x, coord.y, blocks), true, "колонка установлена")
	t.eq(world.has_column(coord.x, coord.y), true, "has_column после install")
	var cell := macro.cell_of(spawn.x, spawn.z)
	var h := macro.height_at_cell(cell)
	var lx := spawn.x - coord.x * 16
	var lz := spawn.z - coord.y * 16
	t.eq(world.get_block(Vector3i(spawn.x, h, spawn.z)), blocks[ChunkColumn.index(lx, h, lz)], "блок из установленной колонки")
	t.eq(world.install_column(coord.x, coord.y, PackedByteArray()), false, "пустые данные отклонены")
	return true
