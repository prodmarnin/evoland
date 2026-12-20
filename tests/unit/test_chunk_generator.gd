extends RefCounted
# Тесты ChunkGenerator: колонки 16×128×16, padded 18×128×18, вода, биомы, деревья, руды, швы.

func _make(t) -> Array:
	var registry := BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		t.fail("реестр блоков не загружен")
		return []
	var macro := MacroWorld.new(2026)
	var gen := ChunkGenerator.new(macro, registry)
	return [macro, registry, gen]

func _count_block(blocks: PackedByteArray, target: int) -> int:
	var count := 0
	for value in blocks:
		if int(value) == target:
			count += 1
	return count

func test_column_dimensions_and_determinism(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var gen: ChunkGenerator = setup[2]
	var spawn := macro.find_spawn()
	var coord := Vector2i(spawn.x / 16, spawn.z / 16)
	var a := gen.generate_column(coord.x, coord.y)
	var b := gen.generate_column(coord.x, coord.y)
	t.eq(ChunkGenerator.CHUNK_SIZE, 16, "размер чанка")
	t.eq(ChunkGenerator.PADDED_SIZE, 18, "размер padded")
	t.eq(a.size(), 16 * 128 * 16, "размер колонки 16×128×16")
	t.eq(a, b, "генерация колонки детерминирована")
	var padded := gen.generate_padded(coord.x, coord.y)
	t.eq(padded.size(), 18 * 128 * 18, "размер padded 18×128×18")
	t.eq(gen.extract_center(padded), a, "extract_center(padded) == generate_column")
	# bedrock на y=0
	var bedrock := registry.get_id(&"bedrock")
	var air := registry.get_id(&"air")
	for lz in range(16):
		for lx in range(16):
			if a[ChunkColumn.index(lx, 0, lz)] != bedrock:
				t.fail("на y=0 не bedrock в (%d,%d)" % [lx, lz])
				return false
	# верхний слой — воздух
	if a[ChunkColumn.index(0, 127, 0)] != air:
		t.fail("на y=127 должен быть воздух")
		return false
	t.eq(true, true, "структура колонки корректна")
	return true

func test_water_in_ocean_and_river(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var gen: ChunkGenerator = setup[2]
	var water := registry.get_id(&"water")

	# Найти океанскую клетку и проверить воду на уровне моря.
	var ocean_cell := Vector2i(-1, -1)
	for cz in range(macro.grid_height):
		for cx in range(macro.grid_width):
			var cell := Vector2i(cx, cz)
			if macro.biome_at_cell(cell) == &"ocean":
				ocean_cell = cell
				break
		if ocean_cell.x >= 0:
			break
	t.gt(ocean_cell.x, -1, "найдена океанская клетка")
	var ox: int = ocean_cell.x * 16
	var oz: int = ocean_cell.y * 16
	var ocean_blocks := gen.generate_column(ox / 16, oz / 16)
	# Ищем столбец с водой на уровне моря.
	var found_ocean_water := false
	for lz in range(16):
		for lx in range(16):
			if ocean_blocks[ChunkColumn.index(lx, macro.sea_level, lz)] == water:
				found_ocean_water = true
				break
		if found_ocean_water:
			break
	if not found_ocean_water:
		t.fail("в океанской колонке нет воды на уровне моря")
		return false

	# Найти речную клетку.
	var river_cell := Vector2i(-1, -1)
	for cz in range(macro.grid_height):
		for cx in range(macro.grid_width):
			var cell := Vector2i(cx, cz)
			if macro.is_river_at_cell(cell):
				river_cell = cell
				break
		if river_cell.x >= 0:
			break
	t.gt(river_cell.x, -1, "найдена речная клетка")
	var rx: int = river_cell.x * 16
	var rz: int = river_cell.y * 16
	var river_blocks := gen.generate_column(rx / 16, rz / 16)
	var river_h := macro.height_at_cell(river_cell)
	var lx := 0
	var lz := 0
	if river_blocks[ChunkColumn.index(lx, river_h, lz)] != water:
		t.fail("в речной клетке нет воды на высоте h")
		return false
	t.eq(registry.is_solid(river_blocks[ChunkColumn.index(lx, river_h - 1, lz)]), true, "под рекой твёрдый блок")
	return true

func test_seams_match_neighbor_columns(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var gen: ChunkGenerator = setup[2]
	var cx := 20
	var cz := 20
	var padded := gen.generate_padded(cx, cz)
	var right := gen.generate_column(cx + 1, cz)
	var below := gen.generate_column(cx, cz + 1)
	for y in range(0, 128, 1):
		for l in range(16):
			# Правая граница padded (world x = cx*16+16) == левая граница соседа справа.
			var pad_right := padded[ChunkGenerator.padded_index(17, y, l + 1)]
			var neigh_left := right[ChunkColumn.index(0, y, l)]
			if pad_right != neigh_left:
				t.fail("шов по X не совпал: y=%d l=%d (%d != %d)" % [y, l, pad_right, neigh_left])
				return false
			# Нижняя граница padded (world z = cz*16+16) == верхняя граница соседа снизу.
			var pad_bottom := padded[ChunkGenerator.padded_index(l + 1, y, 17)]
			var neigh_top := below[ChunkColumn.index(l, y, 0)]
			if pad_bottom != neigh_top:
				t.fail("шов по Z не совпал: y=%d l=%d (%d != %d)" % [y, l, pad_bottom, neigh_top])
				return false
	t.eq(true, true, "швы X/Z совпадают на всех высотах")
	return true

func test_trees_exist_in_forest_and_ores_in_resources(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var registry: BlockRegistry = setup[1]
	var gen: ChunkGenerator = setup[2]
	var wood := registry.get_id(&"wood")
	var leaves := registry.get_id(&"leaves")
	var coal := registry.get_id(&"coal_ore")
	var iron := registry.get_id(&"iron_ore")
	var clay := registry.get_id(&"clay")

	var tree_found := false
	var searched := 0
	for cz in range(macro.grid_height):
		for cx in range(macro.grid_width):
			var cell := Vector2i(cx, cz)
			if macro.biome_at_cell(cell) != &"forest" or macro.is_river_at_cell(cell):
				continue
			searched += 1
			if searched > 40:
				break
			var col := gen.generate_column(cx, cz)
			if _count_block(col, wood) > 0 and _count_block(col, leaves) > 0:
				tree_found = true
				break
		if tree_found or searched > 40:
			break
	t.check(tree_found, "в лесных чанках есть деревья (wood+leaves)")

	var ore_found := false
	var resource_cells := 0
	for cz in range(macro.grid_height):
		for cx in range(macro.grid_width):
			var cell := Vector2i(cx, cz)
			var mask := macro.resource_mask_at_cell(cell)
			if mask == 0:
				continue
			resource_cells += 1
			if resource_cells > 40:
				break
			var col := gen.generate_column(cx, cz)
			if _count_block(col, coal) > 0 or _count_block(col, iron) > 0 or _count_block(col, clay) > 0:
				ore_found = true
				break
		if ore_found or resource_cells > 40:
			break
	t.gt(resource_cells, 0, "есть клетки с ресурсами")
	t.check(ore_found, "в чанках с ресурсами встречаются руды/глина")
	return tree_found and ore_found

func test_block_at_world_matches_column(t) -> bool:
	var setup = _make(t)
	if setup.is_empty():
		return false
	var macro: MacroWorld = setup[0]
	var gen: ChunkGenerator = setup[2]
	var spawn := macro.find_spawn()
	var coord := Vector2i(spawn.x / 16, spawn.z / 16)
	var col := gen.generate_column(coord.x, coord.y)
	var checked := 0
	for y in range(0, 128, 7):
		for l in [0, 5, 11, 15]:
			var wx: int = coord.x * 16 + l
			var wz: int = coord.y * 16 + l
			var from_col: int = col[ChunkColumn.index(l, y, l)]
			var direct: int = gen.block_at_world(wx, y, wz)
			if from_col != direct:
				t.fail("block_at_world != column в (%d,%d,%d): %d != %d" % [wx, y, wz, direct, from_col])
				return false
			checked += 1
	t.gt(checked, 0, "сверено блоков")
	return true
