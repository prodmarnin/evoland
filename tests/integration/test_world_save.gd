extends RefCounted
# Интеграционный тест: мир + дельты + игрок + инвентарь + часы → save → load → новый мир.

const SAVE_PATH := "user://evoland_world_save_test.json"

func _cleanup() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = SAVE_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_full_world_save_roundtrip(t) -> bool:
	_cleanup()
	var registry := BlockRegistry.new()
	t.eq(registry.load_from_dir("res://data/blocks"), true, "реестр блоков")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var spawn := macro.find_spawn()
	var col := Vector2i(spawn.x / 16, spawn.z / 16)
	world.ensure_column(col.x, col.y)
	var pos_a := Vector3i(spawn.x, macro.height - 1, spawn.z)
	var pos_b := Vector3i(spawn.x + 1, macro.height - 2, spawn.z)
	t.eq(world.set_block(pos_a, registry.get_id(&"stone_bricks")), &"", "правка A")
	t.eq(world.set_block(pos_b, registry.get_id(&"planks")), &"", "правка B")
	var batch_positions: Array[Vector3i] = []
	for i in range(100):
		var batch_pos := Vector3i(spawn.x + 20 + (i % 10), macro.height - 1, spawn.z + 20 + (i / 10))
		if world.set_block(batch_pos, registry.get_id(&"stone")) != &"":
			t.fail("пакетная правка %d не применилась" % i)
			return false
		batch_positions.append(batch_pos)
	var inv := Inventory.new()
	inv.add_item(&"wood", 12)
	inv.add_item(&"coal_ore", 3)
	t.eq(inv.select(4), true, "выбран слот")
	var clock := SimulationClock.new()
	clock.advance_days(5)
	clock.advance_micro(123)
	var player := {
		"position": Vector3(spawn.x + 0.5, spawn.y + 0.2, spawn.z + 0.5),
		"yaw": 1.25,
		"pitch": -0.15,
		"third_person": true,
	}
	var data := SaveManager.build_state(world, player, inv, clock)
	t.eq(SaveManager.validate_save(data), true, "снимок валиден")
	t.eq(SaveManager.save_atomic(SAVE_PATH, data), OK, "мир сохранён")
	var loaded := SaveManager.load_save(SAVE_PATH)
	t.eq(loaded.is_empty(), false, "мир загружен")
	t.eq(loaded["version"], SaveManager.SAVE_VERSION, "версия")
	t.eq(int(loaded["world"]["seed"]), 2026, "seed мира")
	t.eq(int(loaded["world"]["generator_version"]), MacroWorld.GENERATOR_VERSION, "версия генератора")
	t.eq(loaded["deltas"].size(), 102, "102 дельты в сохранении (2 + 100 пакетных)")

	# Восстанавливаем новый мир по метаданным сохранения.
	var wmeta: Dictionary = loaded["world"]
	var macro2 := MacroWorld.new(int(wmeta["seed"]), int(wmeta["size_x"]), int(wmeta["size_z"]),
		int(wmeta["height"]), int(wmeta["sea_level"]), int(wmeta["cell_size"]))
	var world2 := VoxelWorld.new(macro2, registry)
	t.eq(world2.apply_saved_deltas(loaded["deltas"]), true, "дельты применены к новому миру")
	world2.ensure_column(col.x, col.y)
	t.eq(world2.get_block(pos_a), registry.get_id(&"stone_bricks"), "правка A восстановлена")
	t.eq(world2.get_block(pos_b), registry.get_id(&"planks"), "правка B восстановлена")
	for batch_pos in batch_positions:
		if world2.get_block(batch_pos) != registry.get_id(&"stone"):
			t.fail("пакетная правка не восстановлена: %s" % str(batch_pos))
			return false

	var inv2 := Inventory.new()
	t.eq(inv2.deserialize(loaded["inventory"]), true, "инвентарь восстановлен")
	t.eq(inv2.count(&"wood"), 12, "wood восстановлен")
	t.eq(inv2.count(&"coal_ore"), 3, "coal_ore восстановлен")
	t.eq(inv2.selected_index, 4, "выбранный слот восстановлен")

	var clock2 := SimulationClock.new()
	t.eq(clock2.deserialize(loaded["clock"]), true, "часы восстановлены")
	t.eq(clock2.micro_tick(), clock.micro_tick(), "микро-тики совпали")
	t.eq(clock2.day(), 5, "день 5")

	var ppos: Array = loaded["player"]["position"]
	t.almost_eq(float(ppos[0]), spawn.x + 0.5, 0.0001, "player x")
	t.almost_eq(float(ppos[1]), spawn.y + 0.2, 0.0001, "player y")
	t.almost_eq(float(ppos[2]), spawn.z + 0.5, 0.0001, "player z")
	t.almost_eq(float(loaded["player"]["yaw"]), 1.25, 0.0001, "yaw")
	t.eq(bool(loaded["player"]["third_person"]), true, "third_person")
	_cleanup()
	return true
