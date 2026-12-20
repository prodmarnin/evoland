extends RefCounted
# Тесты макро-мира: рельеф, климат, биомы, реки, ресурсы, spawn, детерминизм.

func test_constants_and_dimensions(t) -> bool:
	t.eq(MacroWorld.GENERATOR_VERSION, 1, "версия генератора")
	t.eq(MacroWorld.CELL_SIZE, 16, "размер макро-клетки")
	t.eq(MacroWorld.DEFAULT_SIZE_X, 1024, "ширина мира")
	t.eq(MacroWorld.DEFAULT_SIZE_Z, 1024, "глубина мира")
	t.eq(MacroWorld.DEFAULT_HEIGHT, 128, "высота мира")
	t.eq(MacroWorld.SEA_LEVEL, 46, "уровень моря")
	var world := MacroWorld.new(12345)
	t.eq(world.grid_width, 64, "64 клетки по X")
	t.eq(world.grid_height, 64, "64 клетки по Z")
	t.eq(world.cell_count(), 4096, "всего клеток")
	return true

func test_determinism(t) -> bool:
	var a := MacroWorld.new(777)
	var b := MacroWorld.new(777)
	var c := MacroWorld.new(778)
	t.eq(a.elevation, b.elevation, "высоты совпадают")
	t.eq(a.biome_id, b.biome_id, "биомы совпадают")
	t.eq(a.river, b.river, "реки совпадают")
	t.eq(a.resource_mask, b.resource_mask, "ресурсы совпадают")
	t.eq(a.fingerprint(), b.fingerprint(), "fingerprint совпадает")
	t.ne(a.fingerprint(), c.fingerprint(), "другой seed — другой fingerprint")
	return true

func test_ranges_and_land_water(t) -> bool:
	var world := MacroWorld.new(2026)
	var ocean_count := 0
	var land_count := 0
	var river_count := 0
	var resource_count := 0
	for index in range(world.cell_count()):
		var h: int = world.elevation[index]
		if h < 4 or h > world.height - 4:
			t.fail("высота %d вне диапазона на клетке %d" % [h, index])
			return false
		var temp: float = world.temperature[index]
		var moist: float = world.moisture[index]
		if temp < 0.0 or temp > 1.0 or moist < 0.0 or moist > 1.0:
			t.fail("климат вне [0,1] на клетке %d" % index)
			return false
		var biome_name: StringName = MacroWorld.BIOMES[world.biome_id[index]]
		if not MacroWorld.BIOMES.has(biome_name):
			t.fail("неизвестный биом %s" % str(biome_name))
			return false
		if h < world.sea_level:
			ocean_count += 1
			if biome_name != &"ocean":
				t.fail("клетка ниже моря не ocean: %s" % str(biome_name))
				return false
		else:
			land_count += 1
		if world.river[index] == 1:
			river_count += 1
			if h <= world.sea_level + 1:
				t.fail("река на слишком низкой клетке")
				return false
		if world.resource_mask[index] != 0:
			resource_count += 1
	t.gt(ocean_count, 0, "есть океан")
	t.gt(land_count, 0, "есть суша")
	t.gt(land_count + ocean_count, 0, "клетки посчитаны")
	t.gt(river_count, 0, "есть реки")
	t.gt(resource_count, 0, "есть ресурсы")
	return true

func test_biome_rules(t) -> bool:
	var world := MacroWorld.new(4242)
	var found := {}
	for index in range(world.cell_count()):
		var h: int = world.elevation[index]
		var b: StringName = MacroWorld.BIOMES[world.biome_id[index]]
		found[str(b)] = true
		if h < world.sea_level and b != &"ocean":
			t.fail("ниже моря должен быть ocean")
			return false
		if b == &"ocean" and h >= world.sea_level:
			t.fail("ocean должен быть ниже уровня моря")
			return false
		if b == &"mountains" and h < 78:
			t.fail("mountains на слишком низкой высоте %d" % h)
			return false
	t.gt(found.size(), 1, "несколько биомов встречаются")
	return true

func test_cell_helpers_and_queries(t) -> bool:
	var world := MacroWorld.new(99)
	t.eq(world.cell_of(0, 0), Vector2i(0, 0), "cell(0,0)")
	t.eq(world.cell_of(15, 15), Vector2i(0, 0), "cell(15,15)")
	t.eq(world.cell_of(16, 16), Vector2i(1, 1), "cell(16,16)")
	t.eq(world.cell_of(-1, 0), Vector2i(-1, -1), "cell(-1,0) вне мира")
	t.eq(world.cell_of(world.size_x, 0), Vector2i(-1, -1), "cell(size_x) вне мира")
	var cell := Vector2i(10, 12)
	var h := world.height_at_cell(cell)
	t.eq(world.height_at_world(10 * 16 + 3, 12 * 16 + 7), h, "height_at_world совпадает с клеткой")
	t.eq(world.biome_at_cell(cell), MacroWorld.BIOMES[world.biome_id[world.cell_index(cell)]], "biome_at_cell")
	var climate := world.climate_at_cell(cell)
	t.check(climate.has("temperature") and climate.has("moisture"), "climate_at_cell содержит поля")
	var region := world.get_region(cell)
	for key in ["height", "biome", "temperature", "moisture", "river", "resource_mask", "cell"]:
		t.check(region.has(key), "get_region содержит %s" % key)
	return true

func test_spawn_is_safe_and_deterministic(t) -> bool:
	for world_seed in range(1, 13):
		var world := MacroWorld.new(world_seed)
		var spawn := world.find_spawn()
		var spawn2 := MacroWorld.new(world_seed).find_spawn()
		t.eq(spawn, spawn2, "spawn детерминирован (seed %d)" % world_seed)
		if spawn.x < 0 or spawn.x >= world.size_x or spawn.z < 0 or spawn.z >= world.size_z:
			t.fail("spawn вне мира (seed %d)" % world_seed)
			return false
		var cell := world.cell_of(spawn.x, spawn.z)
		var h := world.height_at_cell(cell)
		if spawn.y != h + 1:
			t.fail("spawn.y=%d != surface+1=%d (seed %d)" % [spawn.y, h + 1, world_seed])
			return false
		if h < world.sea_level:
			t.fail("spawn под водой (seed %d)" % world_seed)
			return false
		if world.river[world.cell_index(cell)] == 1:
			t.fail("spawn в реке (seed %d)" % world_seed)
			return false
		if MacroWorld.BIOMES[world.biome_id[world.cell_index(cell)]] == &"ocean":
			t.fail("spawn в океане (seed %d)" % world_seed)
			return false
	return true

func test_meta(t) -> bool:
	var world := MacroWorld.new(5)
	var meta := world.serialize_meta()
	t.eq(meta["seed"], 5, "seed в meta")
	t.eq(meta["size_x"], 1024, "size_x в meta")
	t.eq(meta["size_z"], 1024, "size_z в meta")
	t.eq(meta["height"], 128, "height в meta")
	t.eq(meta["sea_level"], 46, "sea_level в meta")
	t.eq(meta["generator_version"], 1, "generator_version в meta")
	return true
