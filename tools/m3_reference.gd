extends SceneTree
# Эталонная проверка M3: разумный вид → поселение → государство → технологии →
# AI-действия на seed 2026 и 42, детерминизм и влияние налогов/законов/технологий.
# Запуск: godot --headless --path . --script res://tools/m3_reference.gd

const REFERENCE_SEEDS: Array[int] = [2026, 42]
const REFERENCE_MONTHS: int = 720  # 60 игровых лет


func _sample_genome() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}


func _single_species_snapshot(macro: MacroWorld) -> Array[Dictionary]:
	var cell := Vector2i(-1, -1)
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			cell = Vector2i(idx % macro.grid_width, idx / macro.grid_width)
			break
	if cell.x < 0:
		return []
	var pop := PackedInt32Array()
	pop.resize(macro.cell_count())
	pop.fill(0)
	pop[macro.cell_index(cell)] = 200
	return [{
		"id": &"species_0", "name": "Эталонный вид", "role": "grazer",
		"genome": _sample_genome(), "derived": Genome.derived_stats(_sample_genome()),
		"total_population": 200, "population": pop, "sapient": true, "extinct": false,
	}]


func _make_civ(seed: int, tech: TechnologyRegistry) -> Dictionary:
	var macro := MacroWorld.new(seed)
	var civ := CivilizationEngine.new(seed, macro, tech)
	return {"civ": civ, "macro": macro, "snapshot": _single_species_snapshot(macro)}


func _check_effects(failures: PackedStringArray) -> void:
	# Налог: высокая ставка даёт больше казны и меньше населения.
	var tech := TechnologyRegistry.new()
	if not tech.load_from_file():
		failures.append("не загружен реестр технологий")
		return
	var low := _make_civ(42, tech)
	var high := _make_civ(42, tech)
	var low_e: CivilizationEngine = low["civ"]
	var high_e: CivilizationEngine = high["civ"]
	low_e.tick_month(low["snapshot"])
	high_e.tick_month(high["snapshot"])
	var low_sid: StringName = low_e.get_state_ids()[0]
	var high_sid: StringName = high_e.get_state_ids()[0]
	low_e.set_tax_rate(low_sid, 0.05)
	high_e.set_tax_rate(high_sid, 0.35)
	for i in range(12):
		low_e.tick_month(low["snapshot"])
		high_e.tick_month(high["snapshot"])
	if float(high_e.states[high_sid]["treasury"]) <= float(low_e.states[low_sid]["treasury"]):
		failures.append("высокий налог не увеличил казну")
	if int(high_e.settlements[0]["population"]) >= int(low_e.settlements[0]["population"]):
		failures.append("высокий налог не снизил рост населения")
	# Закон grain_reserve повышает запас еды.
	var base_ctx := _make_civ(42, tech)
	var law_ctx := _make_civ(42, tech)
	var base_e: CivilizationEngine = base_ctx["civ"]
	var law_e: CivilizationEngine = law_ctx["civ"]
	base_e.tick_month(base_ctx["snapshot"])
	law_e.tick_month(law_ctx["snapshot"])
	var law_sid: StringName = law_e.get_state_ids()[0]
	law_e.toggle_law(law_sid, &"grain_reserve")
	for i in range(12):
		base_e.tick_month(base_ctx["snapshot"])
		law_e.tick_month(law_ctx["snapshot"])
	if float(law_e.settlements[0]["stockpile"]["food"]) <= float(base_e.settlements[0]["stockpile"]["food"]):
		failures.append("закон grain_reserve не изменил запас еды")
	# Технология masonry повышает производство дерева.
	var plain_ctx := _make_civ(42, tech)
	var tech_ctx := _make_civ(42, tech)
	var plain_e: CivilizationEngine = plain_ctx["civ"]
	var tech_e: CivilizationEngine = tech_ctx["civ"]
	plain_e.tick_month(plain_ctx["snapshot"])
	tech_e.tick_month(tech_ctx["snapshot"])
	var plain_sid: StringName = plain_e.get_state_ids()[0]
	var tech_sid: StringName = tech_e.get_state_ids()[0]
	plain_e.states[plain_sid]["tech_unlocked"] = []
	tech_e.states[tech_sid]["tech_unlocked"] = [&"masonry"]
	plain_e.tick_month(plain_ctx["snapshot"])
	tech_e.tick_month(tech_ctx["snapshot"])
	if float(tech_e.settlements[0]["last_production"]["wood"]) <= float(plain_e.settlements[0]["last_production"]["wood"]):
		failures.append("технология masonry не повысила производство")


func _initialize() -> void:
	var failures: PackedStringArray = PackedStringArray()
	var started_ms: int = Time.get_ticks_msec()
	var total_states: int = 0
	var total_settlements: int = 0
	var total_techs: int = 0
	var total_events: int = 0

	for world_seed in REFERENCE_SEEDS:
		var seed_started: int = Time.get_ticks_msec()
		var sim := WorldSimulation.new(world_seed)
		for i in range(REFERENCE_MONTHS):
			sim.tick_month()
		var elapsed_seed: int = Time.get_ticks_msec() - seed_started
		var event_types: Dictionary = {}
		for event in sim.civilization.events:
			event_types[str(event["type"])] = int(event_types.get(str(event["type"]), 0)) + 1
		var techs: int = 0
		var trades: int = 0
		for sid in sim.civilization.state_order:
			techs += (sim.civilization.states[sid]["tech_unlocked"] as Array).size()
			trades += (sim.civilization.states[sid]["trade_partners"] as Array).size()
		var states_count: int = sim.civilization.state_order.size()
		var settlements_count: int = sim.civilization.settlements.size()
		if sim.evolution.sapience_count <= 0:
			failures.append("seed %d: не появился разумный вид" % world_seed)
		if states_count < 1 or states_count > CivilizationEngine.MAX_STATES:
			failures.append("seed %d: государств %d вне 1..%d" % [world_seed, states_count, CivilizationEngine.MAX_STATES])
		if settlements_count < 1 or settlements_count > CivilizationEngine.MAX_SETTLEMENTS:
			failures.append("seed %d: поселений %d вне 1..%d" % [world_seed, settlements_count, CivilizationEngine.MAX_SETTLEMENTS])
		if techs <= 0 or not event_types.has("tech_unlocked"):
			failures.append("seed %d: технологии не открывались" % world_seed)
		if not event_types.has("settlement_founded") or not event_types.has("state_founded"):
			failures.append("seed %d: нет событий основания поселения/государства" % world_seed)
		if trades <= 0 and not event_types.has("trade_agreement") and not event_types.has("war_declared"):
			failures.append("seed %d: AI не заключил сделку и не воевал" % world_seed)
		if not sim.civilization.validate_invariants():
			failures.append("seed %d: нарушены инварианты цивилизации" % world_seed)
		if not EvolutionEngine.validate_state(sim.evolution.serialize_state()):
			failures.append("seed %d: состояние эволюции невалидно" % world_seed)
		total_states += states_count
		total_settlements += settlements_count
		total_techs += techs
		total_events += sim.civilization.events.size()
		print("M3 seed=%d: months=%d elapsed_ms=%d states=%d settlements=%d techs=%d trades=%d sapient_events=%d events=%d" % [
			world_seed, REFERENCE_MONTHS, elapsed_seed, states_count, settlements_count,
			techs, trades, sim.evolution.sapience_count, sim.civilization.events.size(),
		])

	# Детерминизм на коротком прогоне (два одинаковых мира дают одинаковый hash).
	var det_a := WorldSimulation.new(2026)
	var det_b := WorldSimulation.new(2026)
	for i in range(120):
		det_a.tick_month()
		det_b.tick_month()
	if det_a.state_hash() != det_b.state_hash():
		failures.append("детерминизм WorldSimulation нарушен (120 месяцев)")

	_check_effects(failures)

	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	var report := "M3 reference: seeds=%d failures=%d elapsed_ms=%d states=%d settlements=%d techs=%d events=%d" % [
		REFERENCE_SEEDS.size(), failures.size(), elapsed_ms,
		total_states, total_settlements, total_techs, total_events,
	]
	print(report)
	for failure in failures:
		print("FAIL %s" % failure)
	quit(1 if not failures.is_empty() else 0)
