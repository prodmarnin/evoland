extends RefCounted
# Тесты дипломатии, торговли, войны, армии и StateAI.

func _sample_genome() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}

func _make_two_states(seed: int = 42) -> Dictionary:
	var macro := MacroWorld.new(seed)
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var engine := CivilizationEngine.new(seed, macro, tech)
	var cells: Array[Vector2i] = []
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			cells.append(Vector2i(idx % macro.grid_width, idx / macro.grid_width))
			if cells.size() >= 2:
				break
	var snapshot: Array[Dictionary] = []
	for i in range(2):
		var pop := PackedInt32Array()
		pop.resize(macro.cell_count())
		pop.fill(0)
		pop[macro.cell_index(cells[i])] = 200
		snapshot.append({
			"id": StringName("species_%d" % i), "name": "Вид %d" % i, "role": "grazer",
			"genome": _sample_genome(), "derived": Genome.derived_stats(_sample_genome()),
			"total_population": 200, "population": pop, "sapient": true, "extinct": false,
		})
	engine.tick_month(snapshot)
	return {"engine": engine, "macro": macro, "tech": tech, "snapshot": snapshot}

func _adjacent_land_cell(macro: MacroWorld, cell: Vector2i) -> Vector2i:
	for delta in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var next: Vector2i = cell + delta
		if macro.in_bounds_cell(next) and macro.biome_id[macro.cell_index(next)] != MacroWorld.OCEAN:
			return next
	return Vector2i(-1, -1)

func _find_action(actions: Array, type_text: String) -> Dictionary:
	for raw in actions:
		if typeof(raw) == TYPE_DICTIONARY and str(raw.get("type", "")) == type_text:
			return raw
	return {}

func test_trade_agreement_rules_and_income(t) -> bool:
	var ctx := _make_two_states(42)
	var engine: CivilizationEngine = ctx["engine"]
	var snapshot: Array = ctx["snapshot"]
	var ids: Array[StringName] = engine.get_state_ids()
	t.eq(ids.size(), 2, "два государства")
	var a: StringName = ids[0]
	var b: StringName = ids[1]
	engine.states[a]["relations"][b] = 0
	engine.states[b]["relations"][a] = 0
	t.eq(engine.propose_trade(a, b), false, "низкое отношение отклоняет торговлю")
	t.eq(engine.propose_trade(a, a), false, "торговля с собой отклонена")
	t.eq(engine.propose_trade(a, &"missing"), false, "неизвестное государство отклонено")
	engine.states[a]["relations"][b] = 25
	engine.states[b]["relations"][a] = 25
	t.eq(engine.propose_trade(a, b), true, "высокое отношение принимает торговлю")
	t.check((engine.states[a]["trade_partners"] as Array).has(b), "a торгует с b")
	t.check((engine.states[b]["trade_partners"] as Array).has(a), "b торгует с a")
	t.eq(engine.propose_trade(a, b), false, "повторное соглашение отклонено")
	var has_event := false
	for event in engine.events:
		if event["type"] == "trade_agreement":
			has_event = true
	t.check(has_event, "событие торгового соглашения")
	var rel_before: int = int(engine.states[a]["relations"][b])
	var treasury_before: float = float(engine.states[a]["treasury"])
	engine.tick_month(snapshot)
	t.almost_eq(float(engine.states[a]["ledger"]["trade_income"]), 2.0, 0.01, "торговый доход 2/мес")
	t.gt(float(engine.states[a]["treasury"]), treasury_before, "казна растёт с торговлей")
	t.gt(int(engine.states[a]["relations"][b]), rel_before, "отношения растут от торговли")
	t.almost_eq(float(engine.states[a]["ledger"]["army_upkeep"]), 0.5, 0.01, "содержание армии 10 = 0.5")
	# Война рвёт торговлю.
	t.eq(engine.declare_war(a, b), true, "война объявлена")
	t.check(not (engine.states[a]["trade_partners"] as Array).has(b), "война разорвала торговлю a")
	t.check(not (engine.states[b]["trade_partners"] as Array).has(a), "война разорвала торговлю b")
	t.eq(engine.propose_trade(a, b), false, "торговля во время войны отклонена")
	return true

func test_war_battle_and_peace(t) -> bool:
	var ctx := _make_two_states(42)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var snapshot: Array = ctx["snapshot"]
	var ids: Array[StringName] = engine.get_state_ids()
	var a: StringName = ids[0]
	var b: StringName = ids[1]
	engine.states[a]["relations"][b] = 30
	engine.states[b]["relations"][a] = 30
	engine.propose_trade(a, b)
	t.eq(engine.declare_war(a, b), true, "война объявлена")
	t.check((engine.states[a]["wars"] as Array).has(b), "a в войне с b")
	t.check((engine.states[b]["wars"] as Array).has(a), "b в войне с a")
	t.eq(int(engine.states[a]["relations"][b]), -60, "война ухудшает отношения")
	t.eq(engine.declare_war(a, b), false, "повторная война отклонена")
	t.eq(engine.declare_war(a, a), false, "война с собой отклонена")

	# Сближаем армии и проверяем бой.
	var adj: Vector2i = _adjacent_land_cell(macro, engine.states[a]["army_cell"])
	t.gt(adj.x, -1, "найдена соседняя суша")
	engine.states[b]["army_cell"] = adj
	engine.states[a]["army"] = 30
	engine.states[b]["army"] = 30
	engine.states[a]["war_score"][b] = 0
	engine.states[b]["war_score"][a] = 0
	engine.tick_month(snapshot)
	var battle_found := false
	for event in engine.events:
		if event["type"] == "battle":
			battle_found = true
	t.check(battle_found, "событие битвы записано")
	t.check(int(engine.states[a]["army"]) + int(engine.states[b]["army"]) < 60, "в бою есть потери")
	t.ne(int(engine.states[a]["war_score"].get(b, 0)), 0, "war_score изменился")
	t.eq(int(engine.states[a]["war_score"].get(b, 0)), -int(engine.states[b]["war_score"].get(a, 0)), "war_score симметричен")

	# Победа при war_score >= 60: мир с данью.
	engine.states[a]["war_score"][b] = 55
	engine.states[b]["war_score"][a] = -55
	engine.states[a]["army"] = 30
	engine.states[b]["army"] = 1
	engine.states[b]["army_cell"] = adj
	var treasury_b_before: float = float(engine.states[b]["treasury"])
	engine.tick_month(snapshot)
	t.check(not (engine.states[a]["wars"] as Array).has(b), "война завершена победой")
	var peace_found := false
	for event in engine.events:
		if event["type"] == "peace_signed" and str(event.get("winner", "")) == str(a):
			peace_found = true
	t.check(peace_found, "событие мира с победителем a")
	t.check(float(engine.states[b]["treasury"]) < treasury_b_before, "побеждённый платит дань")
	t.check(float(engine.states[a]["treasury"]) > 0.0, "победитель получил дань")
	return true

func test_army_recruit_and_move(t) -> bool:
	var ctx := _make_two_states(42)
	var engine: CivilizationEngine = ctx["engine"]
	var macro: MacroWorld = ctx["macro"]
	var ids: Array[StringName] = engine.get_state_ids()
	var a: StringName = ids[0]
	var treasury_before: float = float(engine.states[a]["treasury"])
	var army_before: int = int(engine.states[a]["army"])
	t.eq(engine.recruit_army(a, 5), true, "наём 5 солдат")
	t.eq(int(engine.states[a]["army"]), army_before + 5, "армия выросла")
	t.almost_eq(float(engine.states[a]["treasury"]), treasury_before - 10.0, 0.01, "наём списал 10 монет")
	t.eq(engine.recruit_army(a, 10000), false, "нехватка казны отклоняет наём")
	t.eq(engine.recruit_army(&"missing", 1), false, "неизвестное государство")
	t.eq(engine.recruit_army(a, 0), false, "нулевой наём отклонён")
	var current: Vector2i = engine.states[a]["army_cell"]
	var adj: Vector2i = _adjacent_land_cell(macro, current)
	t.gt(adj.x, -1, "соседняя суша для шага")
	t.eq(engine.move_army(a, adj), true, "шаг армии на соседнюю клетку")
	t.eq(engine.states[a]["army_cell"], adj, "позиция армии обновилась")
	t.eq(engine.move_army(a, adj + Vector2i(4, 0)), false, "дальний прыжок отклонён")
	t.eq(engine.move_army(a, Vector2i(-4, -4)), false, "выход за границы отклонён")
	t.eq(engine.move_army(a, adj), false, "шаг в ту же клетку отклонён")
	return true

func test_state_ai_decisions(t) -> bool:
	var ctx := _make_two_states(42)
	var engine: CivilizationEngine = ctx["engine"]
	var ids: Array[StringName] = engine.get_state_ids()
	var a: StringName = ids[0]
	var b: StringName = ids[1]
	# Торговля по интересам.
	engine.states[a]["relations"][b] = 25
	engine.states[b]["relations"][a] = 25
	var actions: Array = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var trade_action: Dictionary = _find_action(actions, "propose_trade")
	t.check(not trade_action.is_empty(), "AI предлагает торговлю при хороших отношениях")
	t.eq(engine.apply_action(a, trade_action), true, "действие торговли применено")
	t.check((engine.states[a]["trade_partners"] as Array).has(b), "AI заключил сделку")
	# Слабая держава не объявляет войну.
	engine.states[a]["relations"][b] = -50
	engine.states[b]["relations"][a] = -50
	engine.states[a]["army"] = 5
	engine.states[b]["army"] = 40
	engine.states[a]["treasury"] = 50.0
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	t.check(_find_action(actions, "declare_war").is_empty(), "слабый AI не объявляет войну")
	# Сильная держава при вражде объявляет войну.
	engine.states[a]["army"] = 60
	engine.states[b]["army"] = 10
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var war_action: Dictionary = _find_action(actions, "declare_war")
	t.check(not war_action.is_empty(), "сильный AI объявляет войну при вражде")
	t.eq(engine.apply_action(a, war_action), true, "действие войны применено")
	t.check((engine.states[a]["wars"] as Array).has(b), "AI начал войну")
	t.check(not (engine.states[a]["trade_partners"] as Array).has(b), "война AI разорвала торговлю")
	# Проигрывающий AI просит мир и платит дань.
	engine.states[a]["war_score"][b] = -50
	engine.states[b]["war_score"][a] = 50
	engine.states[a]["treasury"] = 20.0
	engine.states[b]["treasury"] = 10.0
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var peace_action: Dictionary = _find_action(actions, "propose_peace")
	t.check(not peace_action.is_empty(), "проигрывающий AI просит мир")
	t.eq(engine.apply_action(a, peace_action), true, "мир принят")
	t.check((engine.states[a]["wars"] as Array).is_empty(), "война завершена AI-миром")
	t.gt(float(engine.states[b]["treasury"]), 10.0, "победитель получил дань от AI")
	# Налог, исследование и закон.
	engine.states[a]["treasury"] = 3.0
	engine.states[a]["tax_rate"] = 0.15
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var tax_action: Dictionary = _find_action(actions, "set_tax")
	t.check(not tax_action.is_empty(), "AI поднимает налог при нехватке казны")
	engine.apply_action(a, tax_action)
	t.almost_eq(float(engine.states[a]["tax_rate"]), 0.3, 0.001, "ставка налога AI = 0.3")
	engine.states[a]["current_research"] = &""
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var research_action: Dictionary = _find_action(actions, "set_research")
	t.check(not research_action.is_empty(), "AI выбирает исследование")
	engine.apply_action(a, research_action)
	t.check(StringName(str(engine.states[a]["current_research"])) != &"", "исследование AI выбрано")
	for settlement in engine.settlements:
		if settlement["state_id"] == a:
			settlement["stockpile"]["food"] = 0.0
	actions = StateAI.decide(engine.state_view(a), [engine.state_view(b)])
	var law_action: Dictionary = _find_action(actions, "set_law")
	t.check(not law_action.is_empty(), "AI вводит закон при нехватке еды")
	engine.apply_action(a, law_action)
	t.eq(engine.states[a]["laws"]["grain_reserve"], true, "AI включил grain_reserve")
	return true
