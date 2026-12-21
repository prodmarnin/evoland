extends RefCounted
# Тесты CivilizationEngine: основание поселений/государств, экономика, налоги,
# законы, технологии, детерминизм, сериализация и валидация.

func _sample_genome() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}

func _land_cells(macro: MacroWorld, count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			out.append(Vector2i(idx % macro.grid_width, idx / macro.grid_width))
			if out.size() >= count:
				break
	return out

func _ocean_cell(macro: MacroWorld) -> Vector2i:
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] == MacroWorld.OCEAN:
			return Vector2i(idx % macro.grid_width, idx / macro.grid_width)
	return Vector2i(-1, -1)

func _make_snapshot(macro: MacroWorld, species_defs: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var cells: Array[Vector2i] = _land_cells(macro, species_defs.size())
	for i in range(species_defs.size()):
		var def: Dictionary = species_defs[i]
		var pop := PackedInt32Array()
		pop.resize(macro.cell_count())
		pop.fill(0)
		var total: int = 0
		var mode: String = str(def.get("mode", "land"))
		if mode == "land" and i < cells.size():
			var cell: Vector2i = cells[i]
			var amount: int = int(def.get("pop", 200))
			pop[macro.cell_index(cell)] = amount
			total = amount
		elif mode == "ocean":
			var oc: Vector2i = _ocean_cell(macro)
			if oc.x >= 0:
				pop[macro.cell_index(oc)] = 100
				total = 100
		result.append({
			"id": StringName(str(def.get("id", "species_%d" % i))),
			"name": str(def.get("name", "Вид %d" % (i + 1))),
			"role": "grazer",
			"genome": _sample_genome(),
			"derived": Genome.derived_stats(_sample_genome()),
			"total_population": total,
			"population": pop,
			"sapient": bool(def.get("sapient", true)),
			"extinct": bool(def.get("extinct", false)),
		})
	return result

func _make(seed: int = 42, initialize: bool = true) -> Dictionary:
	var macro := MacroWorld.new(seed)
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var civ := CivilizationEngine.new(seed, macro, tech, initialize)
	return {"engine": civ, "macro": macro, "tech": tech}

func _default_snapshot(macro: MacroWorld) -> Array[Dictionary]:
	return _make_snapshot(macro, [
		{"id": "alpha", "name": "Альфа", "pop": 200},
		{"id": "beta", "name": "Бета", "pop": 150},
	])

func test_founding_settlement_and_state(t) -> bool:
	var ctx := _make(42)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var snapshot := _default_snapshot(macro)
	t.eq(engine.settlements.size(), 0, "в начале поселений нет")
	t.eq(engine.states.size(), 0, "в начале государств нет")
	engine.tick_month(snapshot)
	t.eq(engine.settlements.size(), 2, "основано два поселения")
	t.eq(engine.states.size(), 2, "создано два государства")
	var cells: Array[Vector2i] = _land_cells(macro, 2)
	for settlement in engine.settlements:
		var sid := StringName(str(settlement["state_id"]))
		t.check(engine.states.has(sid), "государство поселения существует")
		t.check(settlement["population"] > 0, "население поселения > 0")
		t.gt(int(settlement["housing"]), 0, "жильё задано")
		t.check(int(settlement["founding_month"]) == 1, "месяц основания = 1")
		var state: Dictionary = engine.states[sid]
		t.eq(state["capital_settlement"], settlement["id"], "поселение — столица государства")
		t.eq(engine.settlements[0]["cell"], cells[0], "клетка первого вида выбрана детерминированно")
	for state in engine.get_state_snapshots():
		t.eq(state["ai_controlled"], true, "по умолчанию государство под управлением AI")
		t.check(float(state["treasury"]) > 0.0, "казна стартовая > 0")
		t.check(state["tech_unlocked"].is_empty(), "технологий пока нет")
		t.check(StringName(str(state["current_research"])) != &"", "исследование выбрано автоматически")
	var types := {}
	for event in engine.events:
		types[str(event["type"])] = true
	t.check(types.has("settlement_founded"), "событие основания поселения")
	t.check(types.has("state_founded"), "событие основания государства")

	# Океан, неразумные и вымершие виды игнорируются.
	var ctx2 := _make(42)
	var engine2: CivilizationEngine = ctx2["engine"]
	var snapshot2 := _make_snapshot(ctx2["macro"], [
		{"id": "ocean_only", "mode": "ocean"},
		{"id": "not_sapient", "sapient": false},
		{"id": "dead", "extinct": true},
	])
	engine2.tick_month(snapshot2)
	t.eq(engine2.settlements.size(), 0, "океан/неразумные/вымершие не основывают поселения")

	# Лимит государств: третий разумный вид не создаёт третье государство.
	var ctx3 := _make(42)
	var engine3: CivilizationEngine = ctx3["engine"]
	var snapshot3 := _make_snapshot(ctx3["macro"], [
		{"id": "a", "pop": 200}, {"id": "b", "pop": 180}, {"id": "c", "pop": 160},
	])
	engine3.tick_month(snapshot3)
	t.eq(engine3.states.size(), 2, "не больше двух государств")
	t.check(engine3.settlements.size() <= CivilizationEngine.MAX_SETTLEMENTS, "лимит поселений соблюдён")
	return true

func test_economy_growth_and_buildings(t) -> bool:
	var ctx := _make(42)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var snapshot := _default_snapshot(macro)
	engine.tick_month(snapshot)
	var settlement: Dictionary = engine.settlements[0]
	var state_id := StringName(str(settlement["state_id"]))
	var start_pop: int = int(settlement["population"])
	var start_housing: int = int(settlement["housing"])
	var start_houses: int = int(settlement["buildings"]["houses"])
	var start_treasury: float = float(engine.states[state_id]["treasury"])
	for i in range(23):
		engine.tick_month(snapshot)
	settlement = engine.settlements[0]
	t.gt(int(settlement["population"]), start_pop, "население растёт при еде и жилье")
	t.check(int(settlement["population"]) <= int(settlement["housing"]), "население не превышает жильё")
	t.check(int(settlement["housing"]) > start_housing, "жильё расширяется")
	t.check(int(settlement["buildings"]["houses"]) > start_houses, "строятся дома")
	t.gt(float(settlement["stockpile"]["food"]), 0.0, "запас еды положителен")
	t.gt(float(engine.states[state_id]["treasury"]), start_treasury, "казна растёт от налогов")
	t.check(settlement.has("last_production") and settlement.has("last_consumption"), "есть последние производство/потребление")
	t.gt(float(settlement["last_production"]["food"]), 0.0, "еда производится")
	t.gt(float(settlement["last_consumption"]), 0.0, "еда потребляется")

	# Голод: без еды население убывает, запас не уходит в минус.
	var ctx2 := _make(42)
	var engine2: CivilizationEngine = ctx2["engine"]
	var snapshot2 := _default_snapshot(ctx2["macro"])
	engine2.tick_month(snapshot2)
	var s2: Dictionary = engine2.settlements[0]
	var hungry_start: int = int(s2["population"])
	s2["stockpile"]["food"] = 0.0
	s2["buildings"]["farms"] = 0
	# Переносим поселение в пустыню, чтобы производство еды было ниже потребления.
	var desert_cell := Vector2i(-1, -1)
	for idx in range(ctx2["macro"].cell_count()):
		if ctx2["macro"].biome_id[idx] == MacroWorld.DESERT:
			desert_cell = Vector2i(idx % ctx2["macro"].grid_width, idx / ctx2["macro"].grid_width)
			break
	if desert_cell.x >= 0:
		s2["cell"] = desert_cell
		s2["stockpile"]["food"] = 0.0
	for i in range(12):
		engine2.tick_month(snapshot2)
	s2 = engine2.settlements[0]
	t.check(int(s2["population"]) < hungry_start, "при голоде население сокращается")
	t.check(float(s2["stockpile"]["food"]) >= 0.0, "запас еды не отрицателен")
	return true

func test_tax_and_laws_effects(t) -> bool:
	var low := _make(42)
	var high := _make(42)
	var low_snap := _default_snapshot(low["macro"])
	var high_snap := _default_snapshot(high["macro"])
	var low_engine: CivilizationEngine = low["engine"]
	var high_engine: CivilizationEngine = high["engine"]
	low_engine.tick_month(low_snap)
	high_engine.tick_month(high_snap)
	var low_state: StringName = low_engine.get_state_ids()[0]
	var high_state: StringName = high_engine.get_state_ids()[0]
	t.eq(low_engine.set_tax_rate(low_state, 0.05), true, "низкий налог установлен")
	t.eq(high_engine.set_tax_rate(high_state, 0.35), true, "высокий налог установлен")
	t.eq(high_engine.set_tax_rate(high_state, 0.9), false, "ставка > 0.5 отклонена")
	t.eq(high_engine.set_tax_rate(&"missing", 0.2), false, "неизвестное государство отклонено")
	for i in range(23):
		low_engine.tick_month(low_snap)
		high_engine.tick_month(high_snap)
	t.gt(float(high_engine.states[high_state]["treasury"]), float(low_engine.states[low_state]["treasury"]),
		"высокий налог увеличивает казну")
	t.gt(float(low_engine.settlements[0]["population"]), float(high_engine.settlements[0]["population"]),
		"высокий налог снижает рост населения")
	t.check(float(low_engine.settlements[0]["happiness"]) > float(high_engine.settlements[0]["happiness"]),
		"высокий налог снижает довольство")
	t.check(bool(high_engine.get_state_snapshot(high_state)["laws"]["grain_reserve"]) == false, "закон по умолчанию выключен")

	var base := _make(42)
	var reserve := _make(42)
	var works := _make(42)
	var base_snap := _default_snapshot(base["macro"])
	var reserve_snap := _default_snapshot(reserve["macro"])
	var works_snap := _default_snapshot(works["macro"])
	var base_e: CivilizationEngine = base["engine"]
	var reserve_e: CivilizationEngine = reserve["engine"]
	var works_e: CivilizationEngine = works["engine"]
	base_e.tick_month(base_snap)
	reserve_e.tick_month(reserve_snap)
	works_e.tick_month(works_snap)
	var base_sid: StringName = base_e.get_state_ids()[0]
	var reserve_sid: StringName = reserve_e.get_state_ids()[0]
	var works_sid: StringName = works_e.get_state_ids()[0]
	t.eq(reserve_e.toggle_law(reserve_sid, &"grain_reserve"), true, "закон grain_reserve включён")
	t.eq(works_e.toggle_law(works_sid, &"public_works"), true, "закон public_works включён")
	t.eq(reserve_e.toggle_law(reserve_sid, &"unknown_law"), false, "неизвестный закон отклонён")
	for i in range(11):
		base_e.tick_month(base_snap)
		reserve_e.tick_month(reserve_snap)
		works_e.tick_month(works_snap)
	t.gt(float(reserve_e.settlements[0]["stockpile"]["food"]), float(base_e.settlements[0]["stockpile"]["food"]),
		"grain_reserve увеличивает запас еды")
	var base_cons_per_cap: float = float(base_e.settlements[0]["last_consumption"]) / float(maxi(1, int(base_e.settlements[0]["population"])))
	var reserve_cons_per_cap: float = float(reserve_e.settlements[0]["last_consumption"]) / float(maxi(1, int(reserve_e.settlements[0]["population"])))
	t.check(reserve_cons_per_cap < base_cons_per_cap,
		"grain_reserve снижает потребление на душу")
	t.gt(float(works_e.settlements[0]["last_production"]["wood"]), float(base_e.settlements[0]["last_production"]["wood"]),
		"public_works увеличивает производство дерева")
	return true

func test_research_and_tech_effects(t) -> bool:
	var ctx := _make(42)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var tech: TechnologyRegistry = ctx["tech"]
	var snapshot := _default_snapshot(macro)
	engine.tick_month(snapshot)
	var sid: StringName = engine.get_state_ids()[0]
	t.eq(engine.set_research(sid, &"writing"), false, "writing недоступна без agriculture")
	t.eq(engine.set_research(sid, &"missing_tech"), false, "неизвестная технология отклонена")
	t.eq(engine.set_research(sid, &"masonry"), true, "masonry выбрана для исследования")
	for i in range(40):
		engine.tick_month(snapshot)
	var state: Dictionary = engine.states[sid]
	var unlocked: Array = state["tech_unlocked"]
	t.check(unlocked.has(&"masonry"), "masonry открыта за 40 месяцев")
	t.check(float(state["research_points"]) >= 0.0, "очки исследований не отрицательны")
	var has_event := false
	for event in engine.events:
		if event["type"] == "tech_unlocked":
			has_event = true
	t.check(has_event, "событие открытия технологии")
	var effects: Dictionary = tech.effects_for(unlocked)
	t.gt(float(effects["production_mult"]), 1.0, "эффект masonry применяется")

	# Технология даёт измеримый прирост производства в следующий месяц.
	var base_ctx := _make(42)
	var tech_ctx := _make(42)
	var base_snap := _default_snapshot(base_ctx["macro"])
	var tech_snap := _default_snapshot(tech_ctx["macro"])
	var base_e: CivilizationEngine = base_ctx["engine"]
	var tech_e: CivilizationEngine = tech_ctx["engine"]
	base_e.tick_month(base_snap)
	tech_e.tick_month(tech_snap)
	var tech_sid: StringName = tech_e.get_state_ids()[0]
	var base_sid: StringName = base_e.get_state_ids()[0]
	tech_e.states[tech_sid]["tech_unlocked"].append(&"masonry")
	base_e.states[base_sid]["tech_unlocked"] = []
	base_e.tick_month(base_snap)
	tech_e.tick_month(tech_snap)
	t.gt(float(tech_e.settlements[0]["last_production"]["wood"]), float(base_e.settlements[0]["last_production"]["wood"]),
		"masonry повышает производство дерева")
	return true

func test_determinism_and_caps(t) -> bool:
	var ctx_a := _make(77)
	var ctx_b := _make(77)
	var snap_a := _default_snapshot(ctx_a["macro"])
	var snap_b := _default_snapshot(ctx_b["macro"])
	var a: CivilizationEngine = ctx_a["engine"]
	var b: CivilizationEngine = ctx_b["engine"]
	for i in range(30):
		a.tick_month(snap_a)
		b.tick_month(snap_b)
	t.eq(a.state_hash(), b.state_hash(), "одинаковый seed → одинаковый hash")
	t.eq(a.serialize_state(), b.serialize_state(), "снимки состояния совпадают")
	t.check(a.states.size() >= 1 and a.states.size() <= CivilizationEngine.MAX_STATES, "государств 1..2")
	t.check(a.settlements.size() >= a.states.size(), "поселений не меньше государств")
	t.check(a.settlements.size() <= CivilizationEngine.MAX_SETTLEMENTS, "поселений не больше лимита")
	t.eq(a.validate_invariants(), true, "инварианты соблюдены")
	t.eq(b.validate_invariants(), true, "инварианты второго движка соблюдены")
	var used_cells := {}
	for settlement in a.settlements:
		t.check(not used_cells.has(settlement["cell"]), "клетки поселений уникальны")
		used_cells[settlement["cell"]] = true
	var gs := _make(42)
	var snap_gs := _make_snapshot(gs["macro"], [
		{"id": "a", "pop": 200}, {"id": "b", "pop": 180}, {"id": "c", "pop": 160},
	])
	var eng: CivilizationEngine = gs["engine"]
	for i in range(30):
		eng.tick_month(snap_gs)
	t.check(eng.states.size() <= CivilizationEngine.MAX_STATES, "лимит государств при трёх видах")
	t.check(eng.settlements.size() <= CivilizationEngine.MAX_SETTLEMENTS, "лимит поселений при трёх видах")
	return true

func test_serialization_roundtrip_and_validation(t) -> bool:
	var ctx := _make(555)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var tech: TechnologyRegistry = ctx["tech"]
	var snapshot := _default_snapshot(macro)
	var sid: StringName = &""
	for i in range(36):
		engine.tick_month(snapshot)
		if sid == &"" and not engine.get_state_ids().is_empty():
			sid = engine.get_state_ids()[0]
	if sid != &"":
		engine.set_tax_rate(sid, 0.2)
		engine.toggle_law(sid, &"grain_reserve")
	var saved := engine.serialize_state()
	t.eq(CivilizationEngine.validate_state(saved), true, "serialize_state валиден")
	t.eq(engine.validate_invariants(), true, "инварианты до сохранения")
	var hash_before: String = engine.state_hash()
	var restored := CivilizationEngine.new(555, MacroWorld.new(555), tech, false)
	t.eq(restored.deserialize_state(saved), true, "deserialize успешен")
	t.eq(restored.state_hash(), hash_before, "hash восстановлен")
	t.eq(restored.validate_invariants(), true, "инварианты после восстановления")
	for i in range(5):
		engine.tick_month(snapshot)
		restored.tick_month(snapshot)
	t.eq(restored.state_hash(), engine.state_hash(), "после restore тики совпадают")

	var keep_hash: String = restored.state_hash()
	var bad_version := saved.duplicate(true)
	bad_version["version"] = 99
	t.eq(restored.deserialize_state(bad_version), false, "неверная версия отклонена")
	var bad_cell := saved.duplicate(true)
	bad_cell["settlements"][0]["cell"] = [99999, 99999]
	t.eq(restored.deserialize_state(bad_cell), false, "клетка вне мира отклонена")
	var bad_pop := saved.duplicate(true)
	bad_pop["settlements"][0]["population"] = -5
	t.eq(restored.deserialize_state(bad_pop), false, "отрицательное население отклонено")
	var bad_ref := saved.duplicate(true)
	bad_ref["settlements"][0]["state_id"] = "missing_state"
	t.eq(restored.deserialize_state(bad_ref), false, "ссылка на неизвестное государство отклонена")
	var bad_missing := saved.duplicate(true)
	bad_missing.erase("states")
	t.eq(restored.deserialize_state(bad_missing), false, "отсутствующее поле отклонено")
	t.eq(restored.state_hash(), keep_hash, "состояние не изменилось после ошибок")
	return true
