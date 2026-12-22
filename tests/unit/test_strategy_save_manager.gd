extends RefCounted
# Тесты StrategySaveManager: атомарное сохранение, валидация и roundtrip состояния.

const BASE := "user://evoland_strategy_save_test.json"

func _cleanup() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var p: String = BASE + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _sample_genome() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}

func _make_civ(macro: MacroWorld) -> CivilizationEngine:
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var civ := CivilizationEngine.new(macro.seed, macro, tech)
	var cells: Array[Vector2i] = []
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			cells.append(Vector2i(idx % macro.grid_width, idx / macro.grid_width))
			if cells.size() >= 2:
				break
	var snapshot: Array[Dictionary] = []
	for i in range(cells.size()):
		var pop := PackedInt32Array()
		pop.resize(macro.cell_count())
		pop.fill(0)
		pop[macro.cell_index(cells[i])] = 200
		snapshot.append({
			"id": StringName("species_%d" % i), "name": "Вид %d" % i, "role": "grazer",
			"genome": _sample_genome(), "derived": Genome.derived_stats(_sample_genome()),
			"total_population": 200, "population": pop, "sapient": true, "extinct": false,
		})
	for i in range(4):
		civ.tick_month(snapshot)
	return civ

func test_save_load_roundtrip(t) -> bool:
	_cleanup()
	var macro := MacroWorld.new(2026)
	var evolution := EvolutionEngine.new(2026, macro)
	for i in range(5):
		evolution.tick_month()
	var civ := _make_civ(macro)
	var clock := SimulationClock.new()
	clock.advance_days(130)
	clock.advance_micro(9600)
	var camera := {"focus_x": 120.0, "focus_z": 210.0, "distance": 180.0, "yaw_deg": 42.0, "pitch_deg": 55.0}
	var data := StrategySaveManager.build_state(macro, clock, evolution, civ, camera, Vector2i(10, 12))
	t.eq(StrategySaveManager.validate_state(data), true, "снимок валиден")
	t.eq(StrategySaveManager.save_atomic(BASE, data), OK, "сохранение записано")
	t.eq(FileAccess.file_exists(BASE), true, "файл существует")
	var loaded := StrategySaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "сохранение загружено")
	t.eq(int(loaded["version"]), StrategySaveManager.SAVE_VERSION, "версия совпадает")
	t.eq(int(loaded["world"]["seed"]), 2026, "seed мира сохранён")
	var restored_evo := EvolutionEngine.new(2026, MacroWorld.new(2026), [], false)
	t.eq(restored_evo.deserialize_state(loaded["evolution"]), true, "эволюция восстановлена")
	t.eq(restored_evo.state_hash(), evolution.state_hash(), "hash эволюции совпал")
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var restored_civ := CivilizationEngine.new(2026, MacroWorld.new(2026), tech, false)
	t.eq(restored_civ.deserialize_state(loaded["civilization"]), true, "цивилизация восстановлена")
	t.eq(restored_civ.state_hash(), civ.state_hash(), "hash цивилизации совпал")
	t.eq(restored_civ.state_order.size(), 2, "оба государства восстановлены")
	var loaded_camera: Dictionary = loaded["camera"]
	t.almost_eq(float(loaded_camera["focus_x"]), 120.0, 0.001, "камера X")
	t.almost_eq(float(loaded_camera["pitch_deg"]), 55.0, 0.001, "камера pitch")
	t.eq(int(loaded["selected_cell"][0]), 10, "выбранная клетка X")
	t.eq(int(loaded["selected_cell"][1]), 12, "выбранная клетка Z")
	var restored_clock := SimulationClock.new()
	t.eq(restored_clock.deserialize(loaded["clock"]), true, "часы восстановлены")
	t.eq(restored_clock.micro_tick(), clock.micro_tick(), "микро-тики совпали")
	_cleanup()
	return true

func test_optional_hero_section(t) -> bool:
	var macro := MacroWorld.new(2026)
	var evolution := EvolutionEngine.new(2026, macro)
	var civ := _make_civ(macro)
	var clock := SimulationClock.new()
	var camera := {"focus_x": 10.0, "focus_z": 20.0, "distance": 100.0, "yaw_deg": 0.0, "pitch_deg": 40.0}
	var hero := {"state": {"coins": 5}, "position": {"x": 1.0}, "mode": true}
	var data := StrategySaveManager.build_state(macro, clock, evolution, civ, camera, Vector2i(0, 0), hero)
	t.eq(StrategySaveManager.validate_state(data), true, "снимок с героем валиден")
	t.eq(data.has("hero"), true, "секция героя записана")
	t.eq(data["hero"]["mode"], true, "режим героя сохранён")
	var old_data := StrategySaveManager.build_state(macro, clock, evolution, civ, camera, Vector2i(0, 0))
	t.eq(old_data.has("hero"), false, "без героя секции нет (совместимость со старыми сейвами)")
	return true

func test_rejects_invalid_and_backup_fallback(t) -> bool:
	_cleanup()
	var macro := MacroWorld.new(2026)
	var evolution := EvolutionEngine.new(2026, macro)
	var civ := _make_civ(macro)
	var clock := SimulationClock.new()
	var camera := {"focus_x": 100.0, "focus_z": 100.0, "distance": 150.0, "yaw_deg": 20.0, "pitch_deg": 50.0}
	var data := StrategySaveManager.build_state(macro, clock, evolution, civ, camera, Vector2i(5, 5))
	t.eq(StrategySaveManager.load_save(BASE), {}, "нет файла -> пусто")
	t.eq(StrategySaveManager.validate_state(data), true, "базовый снимок валиден")
	var bad_version := data.duplicate(true)
	bad_version["version"] = 99
	t.eq(StrategySaveManager.validate_state(bad_version), false, "неверная версия отклонена")
	var bad_cell := data.duplicate(true)
	bad_cell["selected_cell"] = [9999, 9999]
	t.eq(StrategySaveManager.validate_state(bad_cell), false, "клетка вне карты отклонена")
	var bad_cam := data.duplicate(true)
	bad_cam["camera"]["distance"] = -5.0
	t.eq(StrategySaveManager.validate_state(bad_cam), false, "отрицательный зум отклонён")
	var bad_evo := data.duplicate(true)
	bad_evo["evolution"] = {"broken": true}
	t.eq(StrategySaveManager.validate_state(bad_evo), false, "битая эволюция отклонена")
	var bad_civ := data.duplicate(true)
	bad_civ["civilization"] = {"broken": true}
	t.eq(StrategySaveManager.validate_state(bad_civ), false, "битая цивилизация отклонена")
	t.eq(StrategySaveManager.save_atomic(BASE, data), OK, "первое сохранение")
	t.eq(StrategySaveManager.save_atomic(BASE, data), OK, "второе сохранение создаёт .bak")
	t.eq(FileAccess.file_exists(BASE + ".bak"), true, ".bak создан")
	var f := FileAccess.open(BASE, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	var loaded := StrategySaveManager.load_save(BASE)
	t.eq(loaded.is_empty(), false, "fallback на .bak работает")
	t.eq(loaded["version"], StrategySaveManager.SAVE_VERSION, "из .bak загружена валидная версия")
	_cleanup()
	return true
