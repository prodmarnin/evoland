extends RefCounted
# Интеграционный тест WorldSimulation: эталонные seed, разумный вид → поселение →
# государство → технологии → AI-действия, детерминизм.

func test_reference_seeds_world_simulation(t) -> bool:
	var sim_a := WorldSimulation.new(2026)
	var sim_b := WorldSimulation.new(2026)
	for i in range(180):
		sim_a.tick_month()
		sim_b.tick_month()
	t.gt(sim_a.evolution.sapience_count, 0, "seed 2026: разумный вид появился")
	t.gt(sim_a.civilization.states.size(), 0, "seed 2026: государство основано")
	t.gt(sim_a.civilization.settlements.size(), 0, "seed 2026: поселение основано")
	var event_types := {}
	for event in sim_a.civilization.events:
		event_types[str(event["type"])] = true
	t.check(event_types.has("settlement_founded"), "событие основания поселения")
	t.check(event_types.has("state_founded"), "событие основания государства")
	t.check(event_types.has("tech_unlocked"), "технология открыта")
	var unlocked_total: int = 0
	for sid in sim_a.civilization.state_order:
		unlocked_total += (sim_a.civilization.states[sid]["tech_unlocked"] as Array).size()
	t.gt(unlocked_total, 0, "хотя бы одна технология открыта")
	t.check(event_types.has("trade_agreement") or event_types.has("law_changed") or event_types.has("battle"),
		"AI совершил действие (торговля/закон/война)")
	t.eq(sim_a.civilization.validate_invariants(), true, "инварианты цивилизации соблюдены")
	t.eq(sim_a.state_hash(), sim_b.state_hash(), "детерминизм WorldSimulation на 180 месяцев")
	t.eq(sim_a.civilization.serialize_state(), sim_b.civilization.serialize_state(), "снимки цивилизации совпадают")

	var sim_c := WorldSimulation.new(42)
	for i in range(180):
		sim_c.tick_month()
	t.gt(sim_c.evolution.sapience_count, 0, "seed 42: разумный вид появился")
	t.gt(sim_c.civilization.states.size(), 0, "seed 42: государство основано")
	t.gt(sim_c.civilization.settlements.size(), 0, "seed 42: поселение основано")
	return true
