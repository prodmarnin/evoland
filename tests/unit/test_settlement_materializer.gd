extends RefCounted
# Тесты SettlementMaterializer: детерминированная воксельная постройка поселения.

func _make_world(seed: int = 42) -> Dictionary:
	var macro := MacroWorld.new(seed)
	var registry := BlockRegistry.new()
	var ok: bool = registry.load_from_dir("res://data/blocks")
	var world := VoxelWorld.new(macro, registry)
	return {"macro": macro, "registry": registry, "world": world, "ok": ok}

func _land_cell(macro: MacroWorld) -> Vector2i:
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			return Vector2i(idx % macro.grid_width, idx / macro.grid_width)
	return Vector2i(-1, -1)

func _ocean_cell(macro: MacroWorld) -> Vector2i:
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] == MacroWorld.OCEAN:
			return Vector2i(idx % macro.grid_width, idx / macro.grid_width)
	return Vector2i(-1, -1)

func _settlement(cell: Vector2i) -> Dictionary:
	return {
		"id": &"settlement_1",
		"cell": cell,
		"materialized": false,
	}

func test_materialize_deterministic_and_idempotent(t) -> bool:
	var ctx_a := _make_world(42)
	var ctx_b := _make_world(42)
	t.eq(ctx_a["ok"], true, "реестр блоков загружен")
	var macro_a: MacroWorld = ctx_a["macro"]
	var macro_b: MacroWorld = ctx_b["macro"]
	var registry_a: BlockRegistry = ctx_a["registry"]
	var registry_b: BlockRegistry = ctx_b["registry"]
	var world_a: VoxelWorld = ctx_a["world"]
	var world_b: VoxelWorld = ctx_b["world"]
	var cell: Vector2i = _land_cell(macro_a)
	t.gt(cell.x, -1, "найдена суша")
	var settlement_a := _settlement(cell)
	var settlement_b := _settlement(cell)
	var edits_a: int = SettlementMaterializer.materialize(world_a, registry_a, settlement_a, macro_a)
	var edits_b: int = SettlementMaterializer.materialize(world_b, registry_b, settlement_b, macro_b)
	t.gt(edits_a, 30, "построено больше 30 блоков")
	t.eq(edits_a, edits_b, "одинаковое число блоков в двух мирах")
	t.eq(settlement_a["materialized"], true, "флаг materialized установлен")
	t.eq(world_a.delta_count(), edits_a, "все блоки записаны в дельты")
	t.eq(world_a.serialize_deltas(), world_b.serialize_deltas(), "дельты двух миров совпадают")
	var planks_id: int = registry_a.get_id(&"planks")
	var bricks_id: int = registry_a.get_id(&"stone_bricks")
	var found_planks := false
	var found_bricks := false
	var min_x: int = cell.x * 16
	var max_x: int = cell.x * 16 + 15
	var min_z: int = cell.y * 16
	var max_z: int = cell.y * 16 + 15
	for raw_pos in world_a.get_all_deltas().keys():
		var pos: Vector3i = raw_pos
		var block_id: int = int(world_a.get_all_deltas()[raw_pos])
		if block_id == planks_id:
			found_planks = true
		if block_id == bricks_id:
			found_bricks = true
		t.check(pos.x >= min_x and pos.x <= max_x and pos.z >= min_z and pos.z <= max_z,
			"блок в пределах клетки поселения")
		t.check(pos.y > macro_a.height_at_world(pos.x, pos.z) and pos.y < macro_a.height,
			"блок выше поверхности и в пределах высоты мира")
	t.check(found_planks, "используются доски")
	t.check(found_bricks, "используется каменный кирпич")
	var deltas_before: Array = world_a.serialize_deltas()
	var second: int = SettlementMaterializer.materialize(world_a, registry_a, settlement_a, macro_a)
	t.eq(second, 0, "повторная материализация ничего не добавляет")
	t.eq(world_a.serialize_deltas(), deltas_before, "дельты не изменились при повторе")
	return true

func test_ocean_and_invalid_cells_are_safe(t) -> bool:
	var ctx := _make_world(42)
	var macro: MacroWorld = ctx["macro"]
	var registry: BlockRegistry = ctx["registry"]
	var world: VoxelWorld = ctx["world"]
	var ocean: Vector2i = _ocean_cell(macro)
	t.gt(ocean.x, -1, "найден океан")
	var ocean_settlement := _settlement(ocean)
	t.eq(SettlementMaterializer.materialize(world, registry, ocean_settlement, macro), 0,
		"в океане поселение не строится")
	t.eq(ocean_settlement["materialized"], false, "флаг океанского поселения не установлен")
	t.eq(world.delta_count(), 0, "дельты не тронуты")
	var out_settlement := _settlement(Vector2i(-5, -5))
	t.eq(SettlementMaterializer.materialize(world, registry, out_settlement, macro), 0,
		"вне мира поселение не строится")
	t.eq(SettlementMaterializer.materialize(null, registry, _settlement(_land_cell(macro)), macro), 0,
		"без мира безопасно")
	return true
