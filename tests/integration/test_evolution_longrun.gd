extends RefCounted
# Интеграционный прогон эволюции: события видообразования/вымирания и 200-летний бюджет.

func test_long_run_events_and_budget(t) -> bool:
	var macro := MacroWorld.new(2026)
	var engine := EvolutionEngine.new(2026, macro)
	var initial_grazer: Dictionary = engine.species[&"grazer"]["genome"].duplicate()
	var started_ms: int = Time.get_ticks_msec()
	for i in range(2400):  # 200 лет = 2400 месяцев
		engine.tick_month()
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	t.check(elapsed_ms <= 30000, "200 игровых лет headless ≤ 30 с (факт: %d мс)" % elapsed_ms)
	t.gt(engine.speciation_count, 0, "за 200 лет было видообразование")
	t.gt(engine.events.size(), 0, "история событий не пуста")
	var has_speciation_event := false
	for event in engine.events:
		if event["type"] == "speciation":
			has_speciation_event = true
	t.check(has_speciation_event, "есть событие speciation")
	t.gt(Genome.distance(initial_grazer, engine.species[&"grazer"]["genome"]), 0.01, "геном изменился за 200 лет")
	t.gt(engine.total_population(), 0, "жизнь сохранилась")
	t.eq(EvolutionEngine.validate_state(engine.serialize_state()), true, "состояние после 200 лет валидно")
	return true
