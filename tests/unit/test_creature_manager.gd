extends RefCounted
# Тесты CreatureManager: материализация локальных существ из макро-популяций.

func _populated_cell(engine: EvolutionEngine) -> Vector2i:
	for idx in range(engine.cell_count):
		var total := 0
		for sid in engine.order:
			total += engine.species[sid]["population"][idx]
		if total >= 20 and engine.macro.biome_id[idx] != MacroWorld.OCEAN:
			return Vector2i(idx % engine.grid_width, idx / engine.grid_width)
	return Vector2i(-1, -1)

func test_spawns_local_creatures(t) -> bool:
	var macro := MacroWorld.new(2026)
	var engine := EvolutionEngine.new(2026, macro)
	var cell := _populated_cell(engine)
	t.gt(cell.x, -1, "найдена населённая клетка")
	var manager := CreatureManager.new()
	manager.setup(engine, macro, null)
	manager.max_creatures = 6
	manager.set_target_position(Vector3(cell.x * 16 + 8.0, macro.height_at_cell(cell) + 2.0, cell.y * 16 + 8.0))
	manager.refresh_now()
	t.gt(manager.get_creature_count(), 0, "существа созданы")
	t.check(manager.get_creature_count() <= 6, "не больше max_creatures")
	for sid in manager.get_creature_species():
		t.check(engine.species.has(sid), "вид существа существует")
	manager.refresh_now()
	t.gt(manager.get_creature_count(), 0, "повторный refresh не ломает существ")
	manager.shutdown()
	t.eq(manager.get_creature_count(), 0, "shutdown убирает существ")
	manager.free()
	return true

func test_creature_materials_use_textures(t) -> bool:
	var macro := MacroWorld.new(2026)
	var engine := EvolutionEngine.new(2026, macro)
	var manager := CreatureManager.new()
	manager.setup(engine, macro, null)
	for role in ["grazer", "scavenger", "predator", "sapient"]:
		var mat: StandardMaterial3D = manager._materials.get(role, null)
		t.check(mat != null, "материал %s создан" % role)
		if mat != null:
			t.check(mat.albedo_texture != null, "материал %s использует текстуру" % role)
	t.eq(ResourceLoader.exists("res://assets/textures/EVOLAND_TEXTURES/CREATURES/deer_fur_01.png"), true,
		"текстура существа существует")
	manager.free()
	return true

func test_empty_engine_is_safe(t) -> bool:
	var macro := MacroWorld.new(2026)
	var engine := EvolutionEngine.new(2026, macro, [], false)
	var manager := CreatureManager.new()
	manager.setup(engine, macro, null)
	manager.set_target_position(Vector3(520.0, 60.0, 520.0))
	manager.refresh_now()
	t.eq(manager.get_creature_count(), 0, "без видов существ нет")
	manager.tick(0.1)
	t.eq(manager.get_creature_count(), 0, "tick безопасен без существ")
	manager.shutdown()
	manager.free()
	return true
