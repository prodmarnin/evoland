extends RefCounted
# Тесты EvolutionEngine: виды, популяции, отбор, мутации, сериализация, sapience, materialize.

func _make(seed: int = 2026, templates: Array = []) -> EvolutionEngine:
	var macro := MacroWorld.new(seed)
	return EvolutionEngine.new(seed, macro, templates)

func test_initial_species_and_populations(t) -> bool:
	var engine := _make(2026)
	t.eq(engine.month_index, 0, "старт с месяца 0")
	var snapshot := engine.species_snapshot()
	t.eq(snapshot.size(), 3, "три стартовых вида")
	var roles := {}
	for rec in snapshot:
		roles[str(rec["role"])] = true
		t.gt(int(rec["total_population"]), 0, "популяция %s > 0" % str(rec["id"]))
		t.eq(rec["extinct"], false, "вид не вымер")
		t.eq(Genome.validate(rec["genome"]), true, "геном валиден")
	t.check(roles.has("grazer") and roles.has("scavenger") and roles.has("predator"), "все роли присутствуют")
	t.gt(engine.total_population(), 0, "общая популяция > 0")
	# Популяций в океане быть не должно.
	for sid in engine.order:
		var pop: PackedInt32Array = engine.species[sid]["population"]
		for idx in range(engine.cell_count):
			if pop[idx] < 0:
				t.fail("отрицательная популяция")
				return false
			if pop[idx] > 0 and engine.macro.biome_id[idx] == MacroWorld.OCEAN:
				t.fail("популяция в океане у %s" % str(sid))
				return false
	return true

func test_determinism_and_tick(t) -> bool:
	var a := _make(777)
	var b := _make(777)
	for i in range(12):
		a.tick_month()
		b.tick_month()
	t.eq(a.month_index, 12, "месяц 12")
	t.eq(a.state_hash(), b.state_hash(), "одинаковый seed → одинаковый hash после 12 месяцев")
	t.eq(a.species_snapshot(), b.species_snapshot(), "снимки видов совпадают")
	for rec in a.species_snapshot():
		t.gt(int(rec["total_population"]), 0, "популяция %s жива" % str(rec["id"]))
		t.eq(Genome.validate(rec["genome"]), true, "геном валиден после тика")
	return true

func test_adaptation_moves_genome(t) -> bool:
	var engine := _make(2026)
	var initial: Dictionary = engine.species[&"grazer"]["genome"].duplicate()
	for i in range(120):
		engine.tick_month()
	var after: Dictionary = engine.species[&"grazer"]["genome"]
	t.gt(Genome.distance(initial, after), 0.02, "геном травоядного измеримо изменился за 10 лет")
	t.eq(Genome.validate(after), true, "геном после адаптации валиден")
	t.gt(engine.species[&"grazer"]["total_population"], 0, "травоядные выжили")
	return true

func test_extinction_logic(t) -> bool:
	var engine := _make(2026)
	var sid: StringName = &"scavenger"
	var pop: PackedInt32Array = engine.species[sid]["population"]
	pop.fill(0)
	engine.species[sid]["total_population"] = 0
	engine.species[sid]["population"] = pop
	engine.tick_month()
	t.eq(engine.species[sid]["extinct"], true, "нулевая популяция → extinct")
	t.eq(engine.species[sid]["extinct_month"], engine.month_index, "месяц вымирания записан")
	t.gt(engine.extinction_count, 0, "счётчик вымираний увеличен")
	engine.tick_month()
	t.eq(engine.species[sid]["extinct"], true, "вымерший вид остаётся вымершим")
	return true

func test_sapience_threshold_with_custom_template(t) -> bool:
	var sage_genome := {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 8.0,
		"senses": 9.5, "camouflage": 4.0, "sociability": 9.5, "fecundity": 8.0, "intellect": 9.5,
	}
	var templates := [{"id": &"sage", "name": "Мудрец", "role": "grazer", "genome": sage_genome}]
	var engine := _make(99, templates)
	t.eq(engine.species.has(&"sage"), true, "кастомный вид создан")
	t.eq(engine.species[&"sage"]["sapient"], false, "изначально не разумен")
	for i in range(30):
		engine.tick_month()
	t.eq(engine.species[&"sage"]["sapient"], true, "высокий потенциал → sapient")
	t.check(engine.sapient_species().has(&"sage"), "sapient_species содержит sage")
	var found_event := false
	for event in engine.events:
		if event["type"] == "sapience" and StringName(str(event["species"])) == &"sage":
			found_event = true
	t.check(found_event, "событие sapience записано")
	return true

func test_materialize_local(t) -> bool:
	var engine := _make(2026)
	# Ищем клетку, где есть жизнь.
	var cell := Vector2i(-1, -1)
	for idx in range(engine.cell_count):
		var total := 0
		for sid in engine.order:
			total += engine.species[sid]["population"][idx]
		if total >= 20 and engine.macro.biome_id[idx] != MacroWorld.OCEAN:
			cell = Vector2i(idx % engine.grid_width, idx / engine.grid_width)
			break
	t.gt(cell.x, -1, "найдена населённая клетка")
	var a := engine.materialize_local(cell, 8)
	var b := engine.materialize_local(cell, 8)
	t.eq(a, b, "materialize_local детерминирован")
	t.check(a.size() > 0 and a.size() <= 8, "количество существ в пределах budget")
	for creature in a:
		var sid := StringName(str(creature["species_id"]))
		t.check(engine.species.has(sid), "вид существа существует")
		t.gt(engine.get_population(sid, cell), 0, "вид присутствует в клетке")
		t.eq(Genome.validate(creature["genome"]), true, "геном существа валиден")
		t.check(creature["derived"].has("health"), "derived stats есть")
	t.eq(engine.materialize_local(cell, 0), [], "budget=0 → пусто")
	return true

func test_natural_sapience_and_populations(t) -> bool:
	var engine := _make(2026)
	t.eq(engine.sapient_populations(), [], "в начале разумных видов нет")
	var found_sapient := false
	for i in range(120):
		engine.tick_month()
		if not engine.sapient_species().is_empty():
			found_sapient = true
			break
	t.check(found_sapient, "за 120 месяцев на seed 2026 появляется разумный вид")
	t.gt(engine.sapience_count, 0, "счётчик разумности увеличен")
	var pops := engine.sapient_populations()
	t.gt(pops.size(), 0, "sapient_populations не пуст")
	var has_event := false
	for event in engine.events:
		if event["type"] == "sapience":
			has_event = true
	t.check(has_event, "событие sapience записано")
	for rec in pops:
		var sid := StringName(str(rec["id"]))
		t.check(engine.species.has(sid), "вид %s существует" % str(sid))
		t.eq(engine.species[sid]["sapient"], true, "вид %s разумен" % str(sid))
		t.eq(engine.species[sid]["extinct"], false, "вид %s не вымер" % str(sid))
		var pop: PackedInt32Array = rec["population"]
		t.eq(pop.size(), engine.cell_count, "плотная популяция по клеткам")
		var total := 0
		for value in pop:
			total += value
		t.eq(total, int(rec["total_population"]), "сумма популяции совпадает")
		t.eq(Genome.validate(rec["genome"]), true, "геном в срезе валиден")
		t.check(rec["derived"].has("sapience_potential"), "derived в срезе есть")
	var a := _make(42)
	var b := _make(42)
	for i in range(80):
		a.tick_month()
		b.tick_month()
	t.eq(a.sapient_populations(), b.sapient_populations(), "срез разумных популяций детерминирован")
	return true

func test_json_roundtrip_with_events(t) -> bool:
	var engine := _make(2026)
	for i in range(70):
		engine.tick_month()
	t.gt(engine.events.size(), 0, "к 70 месяцам есть события")
	var parsed: Variant = JSON.parse_string(JSON.stringify(engine.serialize_state()))
	t.eq(typeof(parsed), TYPE_DICTIONARY, "JSON сериализован")
	var restored := EvolutionEngine.new(2026, MacroWorld.new(2026), [], false)
	t.eq(restored.deserialize_state(parsed), true, "deserialize после JSON")
	t.eq(restored.state_hash(), engine.state_hash(), "hash после JSON совпадает с событиями")
	return true

func test_serialization_roundtrip_and_validation(t) -> bool:
	var a := _make(555)
	for i in range(15):
		a.tick_month()
	var saved := a.serialize_state()
	t.eq(EvolutionEngine.validate_state(saved), true, "serialize_state валиден")
	var h1 := a.state_hash()
	var b := EvolutionEngine.new(555, MacroWorld.new(555), [], false)
	t.eq(b.deserialize_state(saved), true, "deserialize успешен")
	t.eq(b.state_hash(), h1, "hash восстановлен")
	for i in range(5):
		a.tick_month()
		b.tick_month()
	t.eq(b.state_hash(), a.state_hash(), "после restore тики совпадают")
	var before_hash := b.state_hash()
	var bad := saved.duplicate(true)
	bad["version"] = 99
	t.eq(b.deserialize_state(bad), false, "неверная версия отклонена")
	var bad2 := saved.duplicate(true)
	bad2["species"][0]["genome"].erase("size")
	t.eq(b.deserialize_state(bad2), false, "битый геном отклонён")
	var bad3 := saved.duplicate(true)
	bad3["species"][0]["population"] = [[999999, 5]]
	t.eq(b.deserialize_state(bad3), false, "индекс популяции вне клеток отклонён")
	t.eq(b.state_hash(), before_hash, "состояние не изменилось после ошибок")
	var bad4 := saved.duplicate(true)
	bad4["species"].pop_back()
	t.eq(b.deserialize_state(bad4), false, "несовпадение order/species отклонено")
	return true
