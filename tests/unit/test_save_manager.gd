extends RefCounted
# Тесты SaveManager: атомарная запись, .bak, fallback, версии, валидация.

const BASE := "user://evoland_save_manager_test.json"

func _cleanup() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = BASE + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _sample_data(hp: int, version: int = SaveManager.SAVE_VERSION) -> Dictionary:
	# Полный валидный снимок минимального мира.
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var inv := Inventory.new()
	inv.add_item(&"wood", hp)
	var clock := SimulationClock.new()
	clock.advance_days(2)
	var player := {"position": Vector3(10.5, 70.0, 12.5), "yaw": 0.5, "pitch": -0.2, "third_person": false}
	var data := SaveManager.build_state(world, player, inv, clock)
	data["version"] = version
	return data

func test_save_and_load_roundtrip(t) -> bool:
	_cleanup()
	var data := _sample_data(7)
	t.eq(SaveManager.save_atomic(BASE, data), OK, "первая запись")
	t.eq(FileAccess.file_exists(BASE), true, "файл создан")
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.get("version"), SaveManager.SAVE_VERSION, "версия int")
	t.eq(loaded.get("world", {}).get("seed"), 2026, "seed восстановлен")
	t.eq(loaded.get("inventory", {}).get("slots", [])[0].get("count"), 7, "inventory count восстановлен")
	t.eq(loaded.get("player", {}).get("position", [])[0], 10.5, "player position восстановлена")
	_cleanup()
	return true

func test_backup_on_overwrite_and_fallback(t) -> bool:
	_cleanup()
	t.eq(SaveManager.save_atomic(BASE, _sample_data(1)), OK, "первое сохранение")
	t.eq(SaveManager.save_atomic(BASE, _sample_data(2)), OK, "второе сохранение")
	t.eq(FileAccess.file_exists(BASE + ".bak"), true, ".bak создан при перезаписи")
	t.eq(SaveManager.load_save(BASE)["inventory"]["slots"][0]["count"], 2, "загружено второе сохранение")
	# Повреждаем основной файл (обрезанный JSON).
	var f := FileAccess.open(BASE, FileAccess.WRITE)
	f.store_string('{"version": 1, "world": {')
	f.close()
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.get("inventory", {}).get("slots", [])[0].get("count"), 1, "fallback на .bak")
	_cleanup()
	return true

func test_newer_version_refused(t) -> bool:
	_cleanup()
	var newer := {"version": SaveManager.SAVE_VERSION + 1}
	t.eq(SaveManager.save_atomic(BASE, newer), OK, "запись новой версии")
	t.eq(SaveManager.load_save(BASE), {}, "новая версия отклонена")
	_cleanup()
	return true

func test_invalid_or_corrupt_returns_empty(t) -> bool:
	_cleanup()
	t.eq(SaveManager.load_save(BASE), {}, "нет файла -> пусто")
	t.eq(SaveManager.save_atomic(BASE, {"version": 1, "world": {}}), OK, "запись неполного снимка")
	t.eq(SaveManager.load_save(BASE), {}, "неполный снимок отклонён")
	var f := FileAccess.open(BASE, FileAccess.WRITE)
	f.store_string("not json at all")
	f.close()
	var f2 := FileAccess.open(BASE + ".bak", FileAccess.WRITE)
	f2.store_string("also broken")
	f2.close()
	t.eq(SaveManager.load_save(BASE), {}, "оба файла битые -> пусто")
	_cleanup()
	return true

func test_validate_values(t) -> bool:
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var inv := Inventory.new()
	inv.add_item(&"stone", 3)
	var clock := SimulationClock.new()
	clock.advance_micro(5)
	var player := {"position": Vector3(1, 2, 3), "yaw": 0.0, "pitch": 0.0, "third_person": true}
	var data := SaveManager.build_state(world, player, inv, clock)
	t.eq(SaveManager.validate_save(data), true, "валидный снимок")
	var bad := data.duplicate(true)
	bad.erase("clock")
	t.eq(SaveManager.validate_save(bad), false, "нет clock")
	var bad2 := data.duplicate(true)
	bad2["player"]["position"] = [1.0, 2.0]
	t.eq(SaveManager.validate_save(bad2), false, "неверная позиция игрока")
	return true
