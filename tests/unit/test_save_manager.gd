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

func test_evolution_state_roundtrip(t) -> bool:
	_cleanup()
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var evolution := EvolutionEngine.new(2026, macro)
	for i in range(6):
		evolution.tick_month()
	var inv := Inventory.new()
	inv.add_item(&"wood", 5)
	var clock := SimulationClock.new()
	clock.advance_days(2)
	var player := {"position": Vector3(1, 2, 3), "yaw": 0.1, "pitch": 0.0, "third_person": false}
	var data := SaveManager.build_state(world, player, inv, clock, evolution)
	t.eq(SaveManager.validate_save(data), true, "снимок с эволюцией валиден")
	t.eq(data["evolution"].has("species"), true, "evolution содержит виды")
	t.eq(SaveManager.save_atomic(BASE, data), OK, "сохранение с эволюцией")
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "загрузка с эволюцией")
	t.eq(int(loaded["version"]), 3, "версия 3")
	t.eq(EvolutionEngine.validate_state(loaded["evolution"]), true, "evolution после JSON валиден")
	var restored := EvolutionEngine.new(2026, MacroWorld.new(2026), [], false)
	t.eq(restored.deserialize_state(loaded["evolution"]), true, "evolution deserialize после JSON")
	t.eq(restored.state_hash(), evolution.state_hash(), "hash эволюции совпал после roundtrip")
	_cleanup()
	return true

func test_migration_v1_to_v3(t) -> bool:
	_cleanup()
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var inv := Inventory.new()
	inv.add_item(&"stone", 4)
	var clock := SimulationClock.new()
	var player := {"position": Vector3(5, 6, 7), "yaw": 0.0, "pitch": 0.0, "third_person": false}
	var v1 := SaveManager.build_state(world, player, inv, clock)
	v1.erase("evolution")
	v1.erase("civilization")
	v1["version"] = 1
	var f := FileAccess.open(BASE, FileAccess.WRITE)
	f.store_string(JSON.stringify(v1))
	f.close()
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "v1-сохранение загружено")
	t.eq(int(loaded["version"]), 3, "миграция подняла версию до 3")
	t.eq(loaded.has("evolution"), true, "добавлено поле evolution")
	t.eq(loaded["evolution"].get("needs_init", false), true, "маркер needs_init для evolution")
	t.eq(loaded.has("civilization"), true, "добавлено поле civilization")
	t.eq(loaded["civilization"].get("needs_init", false), true, "маркер needs_init для civilization")
	t.eq(loaded["inventory"]["slots"][0]["count"], 4, "старые поля сохранены")
	_cleanup()
	return true

func test_migration_v2_to_v3(t) -> bool:
	_cleanup()
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var inv := Inventory.new()
	inv.add_item(&"wood", 9)
	var clock := SimulationClock.new()
	var evolution := EvolutionEngine.new(2026, macro)
	for i in range(5):
		evolution.tick_month()
	var player := {"position": Vector3(5, 6, 7), "yaw": 0.0, "pitch": 0.0, "third_person": false}
	var v2 := SaveManager.build_state(world, player, inv, clock, evolution)
	v2.erase("civilization")
	v2["version"] = 2
	var f := FileAccess.open(BASE, FileAccess.WRITE)
	f.store_string(JSON.stringify(v2))
	f.close()
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "v2-сохранение загружено")
	t.eq(int(loaded["version"]), 3, "миграция v2→v3")
	t.eq(loaded.has("civilization"), true, "добавлена секция civilization")
	t.eq(loaded["civilization"].get("needs_init", false), true, "маркер needs_init для v2")
	t.eq(EvolutionEngine.validate_state(loaded["evolution"]), true, "эволюция v2 сохранена")
	var restored := EvolutionEngine.new(2026, MacroWorld.new(2026), [], false)
	t.eq(restored.deserialize_state(loaded["evolution"]), true, "эволюция из v2 восстановлена")
	t.eq(restored.state_hash(), evolution.state_hash(), "hash эволюции из v2 совпал")
	_cleanup()
	return true

func _civ_snapshot(macro: MacroWorld) -> Array[Dictionary]:
	var cells: Array[Vector2i] = []
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			cells.append(Vector2i(idx % macro.grid_width, idx / macro.grid_width))
			if cells.size() >= 2:
				break
	var genome := {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}
	var snapshot: Array[Dictionary] = []
	for i in range(cells.size()):
		var pop := PackedInt32Array()
		pop.resize(macro.cell_count())
		pop.fill(0)
		pop[macro.cell_index(cells[i])] = 200
		snapshot.append({
			"id": StringName("species_%d" % i), "name": "Вид %d" % i, "role": "grazer",
			"genome": genome, "derived": Genome.derived_stats(genome),
			"total_population": 200, "population": pop, "sapient": true, "extinct": false,
		})
	return snapshot

func test_civilization_roundtrip_with_diplomacy(t) -> bool:
	_cleanup()
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var civ := CivilizationEngine.new(2026, macro, tech)
	var snapshot := _civ_snapshot(macro)
	for i in range(30):
		civ.tick_month(snapshot)
	var ids: Array[StringName] = civ.get_state_ids()
	t.eq(ids.size(), 2, "два государства для дипломатии")
	civ.states[ids[0]]["relations"][ids[1]] = 30
	civ.states[ids[1]]["relations"][ids[0]] = 30
	t.eq(civ.propose_trade(ids[0], ids[1]), true, "торговля заключена перед сохранением")
	civ.tick_month(snapshot)
	var inv := Inventory.new()
	var clock := SimulationClock.new()
	clock.advance_days(3)
	var evolution := EvolutionEngine.new(2026, macro)
	for i in range(6):
		evolution.tick_month()
	var player := {"position": Vector3(2, 3, 4), "yaw": 0.0, "pitch": 0.0, "third_person": false}
	var data := SaveManager.build_state(world, player, inv, clock, evolution, civ)
	t.eq(SaveManager.validate_save(data), true, "снимок с двумя системами валиден")
	t.eq(data.has("civilization"), true, "civilization в снимке")
	t.eq(SaveManager.save_atomic(BASE, data), OK, "сохранение v3")
	var loaded := SaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "загрузка v3")
	t.eq(int(loaded["version"]), 3, "версия 3")
	var restored := CivilizationEngine.new(2026, MacroWorld.new(2026), tech, false)
	t.eq(restored.deserialize_state(loaded["civilization"]), true, "civilization deserialize после JSON")
	t.eq(restored.state_hash(), civ.state_hash(), "hash цивилизации совпал после roundtrip")
	t.check((restored.states[ids[0]]["trade_partners"] as Array).has(ids[1]), "торговое соглашение восстановлено")
	for i in range(3):
		civ.tick_month(snapshot)
		restored.tick_month(snapshot)
	t.eq(restored.state_hash(), civ.state_hash(), "тики после restore совпадают")

	# Война также сериализуется и восстанавливается.
	t.eq(restored.declare_war(ids[0], ids[1]), true, "война перед сохранением")
	var evo_restored := EvolutionEngine.new(2026, MacroWorld.new(2026), [], false)
	evo_restored.deserialize_state(loaded["evolution"])
	var war_data := SaveManager.build_state(world, player, inv, clock, evo_restored, restored)
	t.eq(SaveManager.validate_save(war_data), true, "снимок с войной валиден")
	t.eq(SaveManager.save_atomic(BASE, war_data), OK, "сохранение с войной")
	var loaded_war := SaveManager.load_save(BASE)
	var restored_war := CivilizationEngine.new(2026, MacroWorld.new(2026), tech, false)
	t.eq(restored_war.deserialize_state(loaded_war["civilization"]), true, "война восстановлена")
	t.eq(restored_war.state_hash(), restored.state_hash(), "hash с войной совпал")
	t.check((restored_war.states[ids[0]]["wars"] as Array).has(ids[1]), "война в восстановленном состоянии")
	_cleanup()
	return true

func test_invalid_evolution_rejected(t) -> bool:
	var registry := BlockRegistry.new()
	registry.load_from_dir("res://data/blocks")
	var macro := MacroWorld.new(2026)
	var world := VoxelWorld.new(macro, registry)
	var inv := Inventory.new()
	var clock := SimulationClock.new()
	var player := {"position": Vector3(1, 2, 3), "yaw": 0.0, "pitch": 0.0, "third_person": false}
	var data := SaveManager.build_state(world, player, inv, clock)
	var bad := data.duplicate(true)
	bad["evolution"] = {"broken": true}
	t.eq(SaveManager.validate_save(bad), false, "битый evolution отклонён")
	var bad_civ := data.duplicate(true)
	bad_civ["civilization"] = {"broken": true}
	t.eq(SaveManager.validate_save(bad_civ), false, "битый civilization отклонён")
	var bad_both := data.duplicate(true)
	bad_both["evolution"] = {"needs_init": true}
	bad_both["civilization"] = {"broken": true}
	t.eq(SaveManager.validate_save(bad_both), false, "needs_init evolution не пропускает битую civilization")
	var bad_both2 := data.duplicate(true)
	bad_both2["evolution"] = {"broken": true}
	bad_both2["civilization"] = {"needs_init": true}
	t.eq(SaveManager.validate_save(bad_both2), false, "needs_init civilization не пропускает битую evolution")
	var missing_civ := data.duplicate(true)
	missing_civ.erase("civilization")
	t.eq(SaveManager.validate_save(missing_civ), false, "отсутствующая civilization отклонена")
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
