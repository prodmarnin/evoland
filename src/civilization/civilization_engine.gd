class_name CivilizationEngine
extends RefCounted
# Макро-движок цивилизации EVOLAND (M3):
# - поселения из разумных видов и их экономика (еда/дерево/камень/инструменты);
# - государства: казна, налог, законы, исследования и технологии;
# - основание поселений/государств детерминировано из среза разумных популяций;
# - сериализация, валидация и state_hash для сохранений v3.
# Дипломатия/война/армия и AI-действия добавляются в следующих задачах M3.

const STATE_VERSION: int = 1
const MAX_SETTLEMENTS: int = 4
const MAX_STATES: int = 2
const LAWS: Array[StringName] = [&"grain_reserve", &"public_works"]
const SETTLEMENT_NAMES: Array[String] = ["Первоград", "Лучезар", "Каменный Брод", "Тихий Дол"]
const STARTING_POP: int = 50
const EXTRA_SETTLEMENT_POP: int = 30
const STARTING_HOUSING: int = 60
const HOUSING_PER_HOUSE: int = 15
const EXTRA_SETTLEMENT_DELAY: int = 24
const MAX_EVENTS: int = 128
const TRADE_RELATION_MIN: int = 10
const TRADE_INCOME: float = 2.0
const TRADE_FOOD_BONUS: float = 0.5
const TRADE_WOOD_BONUS: float = 0.5
const ARMY_UPKEEP_PER_SOLDIER: float = 0.05
const RECRUIT_COST_PER_SOLDIER: float = 2.0
const MAX_ARMY: int = 500
const WAR_RELATION_BREAK: int = -60
const WAR_VICTORY_SCORE: int = 60
const PEACE_TRIBUTE_RATE: float = 0.2

var world_seed: int = 1
var macro: MacroWorld = null
var tech: TechnologyRegistry = null
var grid_width: int = 64
var grid_height: int = 64
var cell_count: int = 4096
var month_index: int = 0
var next_settlement_num: int = 1
var next_state_num: int = 1
var founded_settlement_count: int = 0
var founded_state_count: int = 0
var player_state_id: StringName = &""

var settlements: Array[Dictionary] = []
var states: Dictionary = {}
var state_order: Array[StringName] = []
var events: Array[Dictionary] = []


func _init(p_world_seed: int = 1, p_macro: MacroWorld = null,
		p_tech: TechnologyRegistry = null, initialize: bool = true) -> void:
	world_seed = p_world_seed
	macro = p_macro if p_macro != null else MacroWorld.new(p_world_seed)
	grid_width = macro.grid_width
	grid_height = macro.grid_height
	cell_count = grid_width * grid_height
	if p_tech != null:
		tech = p_tech
	else:
		tech = TechnologyRegistry.new()
		tech.load_from_file()
	if not initialize:
		return


static func _r2(value: float) -> float:
	return roundf(value * 100.0) / 100.0


static func _r3(value: float) -> float:
	return roundf(value * 1000.0) / 1000.0


func _add_event(event: Dictionary) -> void:
	events.append(event)
	while events.size() > MAX_EVENTS:
		events.pop_front()


func _new_settlement(id: StringName, name: String, species_id: StringName, state_id: StringName,
		cell: Vector2i, population: int, housing: int, houses: int, farms: int, workshops: int) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"species_id": species_id,
		"state_id": state_id,
		"cell": cell,
		"population": population,
		"founding_month": month_index,
		"stockpile": {"food": 40.0, "wood": 30.0, "stone": 25.0, "tools": 5.0},
		"buildings": {"houses": houses, "farms": farms, "workshops": workshops},
		"housing": housing,
		"happiness": 0.65,
		"growth_progress": 0.0,
		"materialized": false,
		"last_production": {"food": 0.0, "wood": 0.0, "stone": 0.0, "tools": 0.0},
		"last_consumption": 0.0,
	}


func _new_state(id: StringName, name: String, species_id: StringName,
		capital_id: StringName, cell: Vector2i) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"species_id": species_id,
		"capital_settlement": capital_id,
		"founding_month": month_index,
		"treasury": 20.0,
		"tax_rate": 0.15,
		"laws": {"grain_reserve": false, "public_works": false},
		"tech_unlocked": [],
		"research_points": 0.0,
		"current_research": &"",
		"relations": {},
		"trade_partners": [],
		"wars": [],
		"army": 10,
		"army_cell": cell,
		"stability": 0.65,
		"war_score": {},
		"ai_controlled": true,
		"ledger": {
			"tax_income": 0.0, "trade_income": 0.0, "army_upkeep": 0.0,
			"building": 0.0, "net": 0.0,
		},
		"last_research_gain": 0.0,
	}


func _initial_relation_value(first: StringName, second: StringName) -> int:
	var a_num: int = int(str(first).substr(6)) if str(first).begins_with("state_") else 1
	var b_num: int = int(str(second).substr(6)) if str(second).begins_with("state_") else 2
	var lo: int = mini(a_num, b_num)
	var hi: int = maxi(a_num, b_num)
	var h: int = abs(world_seed * 31 + lo * 17 + hi * 29)
	return 12 + (h % 12)


func _init_relations(new_state_id: StringName) -> void:
	var state: Dictionary = states[new_state_id]
	for other_id in state_order:
		if other_id == new_state_id:
			continue
		var value: int = _initial_relation_value(new_state_id, other_id)
		state["relations"][other_id] = value
		states[other_id]["relations"][new_state_id] = value


func _next_available_research(state: Dictionary) -> StringName:
	if tech == null:
		return &""
	var unlocked: Array = state["tech_unlocked"]
	for tid in tech.ids():
		if unlocked.has(tid):
			continue
		if tech.is_available(tid, unlocked):
			return tid
	return &""


func _pop_array(rec: Dictionary) -> PackedInt32Array:
	var raw: Variant = rec.get("population", null)
	if typeof(raw) == TYPE_PACKED_INT32_ARRAY:
		return raw
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() == cell_count:
			var out := PackedInt32Array()
			out.resize(cell_count)
			for i in range(cell_count):
				out[i] = int(arr[i])
			return out
	return PackedInt32Array()


func _find_best_cell(pop: PackedInt32Array, used_cells: Dictionary) -> Vector2i:
	var best_idx: int = -1
	var best_pop: int = 0
	for idx in range(cell_count):
		if macro.biome_id[idx] == MacroWorld.OCEAN:
			continue
		var cell := Vector2i(idx % grid_width, idx / grid_width)
		if used_cells.has(cell):
			continue
		var amount: int = pop[idx]
		if amount > best_pop:
			best_pop = amount
			best_idx = idx
	if best_idx < 0:
		return Vector2i(-1, -1)
	return Vector2i(best_idx % grid_width, best_idx / grid_width)


func sync_with_evolution(sapient_snapshot: Array) -> void:
	var entries: Array = []
	for raw in sapient_snapshot:
		if typeof(raw) == TYPE_DICTIONARY:
			entries.append(raw)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", "")))
	var used_cells := {}
	for settlement in settlements:
		used_cells[settlement["cell"]] = true
	var species_lookup: Dictionary = {}
	for rec in entries:
		species_lookup[StringName(str(rec.get("id", "")))] = rec

	for rec in entries:
		var species_id := StringName(str(rec.get("id", "")))
		if species_id == &"":
			continue
		if bool(rec.get("extinct", false)):
			continue
		if rec.has("sapient") and not bool(rec["sapient"]):
			continue
		if int(rec.get("total_population", 0)) <= 0:
			continue
		var has_species := false
		for settlement in settlements:
			if settlement["species_id"] == species_id:
				has_species = true
				break
		if has_species:
			continue
		if states.size() >= MAX_STATES or settlements.size() >= MAX_SETTLEMENTS:
			continue
		var pop: PackedInt32Array = _pop_array(rec)
		if pop.size() != cell_count:
			continue
		var cell: Vector2i = _find_best_cell(pop, used_cells)
		if cell.x < 0:
			continue
		var state_id := StringName("state_%d" % next_state_num)
		var settlement_id := StringName("settlement_%d" % next_settlement_num)
		next_state_num += 1
		next_settlement_num += 1
		var species_name: String = str(rec.get("name", str(species_id)))
		var settlement_name: String = SETTLEMENT_NAMES[(next_settlement_num - 2) % SETTLEMENT_NAMES.size()]
		var state := _new_state(state_id, "Царство %s" % species_name, species_id, settlement_id, cell)
		state["current_research"] = _next_available_research(state)
		states[state_id] = state
		state_order.append(state_id)
		_init_relations(state_id)
		founded_state_count += 1
		var settlement := _new_settlement(settlement_id, settlement_name, species_id, state_id,
			cell, STARTING_POP, STARTING_HOUSING, 4, 2, 1)
		settlements.append(settlement)
		founded_settlement_count += 1
		used_cells[cell] = true
		_add_event({"month": month_index, "type": "state_founded",
			"state": str(state_id), "species": str(species_id)})
		_add_event({"month": month_index, "type": "settlement_founded",
			"settlement": str(settlement_id), "state": str(state_id),
			"cell": [cell.x, cell.y], "extra": false})

	# Дополнительные поселения существующих государств (до 4 поселений, 1–2 государств).
	for raw_sid in state_order.duplicate():
		var state_id: StringName = raw_sid
		if not states.has(state_id) or settlements.size() >= MAX_SETTLEMENTS:
			continue
		var state: Dictionary = states[state_id]
		var count: int = 0
		for settlement in settlements:
			if settlement["state_id"] == state_id:
				count += 1
		if count != 1:
			continue
		if month_index < int(state["founding_month"]) + EXTRA_SETTLEMENT_DELAY:
			continue
		var species_id: StringName = state["species_id"]
		if not species_lookup.has(species_id):
			continue
		var rec: Dictionary = species_lookup[species_id]
		if bool(rec.get("extinct", false)):
			continue
		var pop: PackedInt32Array = _pop_array(rec)
		if pop.size() != cell_count:
			continue
		var cell: Vector2i = _find_best_cell(pop, used_cells)
		if cell.x < 0:
			continue
		var settlement_id := StringName("settlement_%d" % next_settlement_num)
		next_settlement_num += 1
		var settlement_name: String = SETTLEMENT_NAMES[(next_settlement_num - 2) % SETTLEMENT_NAMES.size()]
		var settlement := _new_settlement(settlement_id, settlement_name, species_id, state_id,
			cell, EXTRA_SETTLEMENT_POP, 30, 2, 1, 0)
		settlement["stockpile"] = {"food": 15.0, "wood": 10.0, "stone": 8.0, "tools": 1.0}
		settlements.append(settlement)
		founded_settlement_count += 1
		used_cells[cell] = true
		_add_event({"month": month_index, "type": "settlement_founded",
			"settlement": str(settlement_id), "state": str(state_id),
			"cell": [cell.x, cell.y], "extra": true})


func tick_month(sapient_snapshot: Array) -> void:
	month_index += 1
	sync_with_evolution(sapient_snapshot)
	for settlement in settlements:
		_tick_settlement(settlement)
	for sid in state_order:
		_tick_state(states[sid])
	_tick_diplomacy_and_war()


func _tick_settlement(settlement: Dictionary) -> void:
	var state_id: StringName = settlement["state_id"]
	if not states.has(state_id):
		return
	var state: Dictionary = states[state_id]
	var tech_effects: Dictionary = tech.effects_for(state["tech_unlocked"]) if tech != null else {}
	var law_effects: Dictionary = EconomyEngine.law_effects(state["laws"])
	var cell: Vector2i = settlement["cell"]
	if not macro.in_bounds_cell(cell):
		return
	var biome: int = macro.biome_id[macro.cell_index(cell)]
	var population: int = int(settlement["population"])
	var buildings: Dictionary = settlement["buildings"]
	var stockpile: Dictionary = settlement["stockpile"]
	var production: Dictionary = EconomyEngine.monthly_production(
		population, biome, buildings, tech_effects, law_effects)
	var consumption: float = EconomyEngine.monthly_consumption(population, law_effects)
	for key in ["food", "wood", "stone", "tools"]:
		stockpile[key] = _r2(float(stockpile[key]) + float(production[key]))
	var food_surplus: float = 0.0
	if float(stockpile["food"]) >= consumption:
		stockpile["food"] = _r2(float(stockpile["food"]) - consumption)
		food_surplus = maxf(0.0, float(production["food"]) - consumption)
	else:
		var shortfall: float = consumption - float(stockpile["food"])
		stockpile["food"] = 0.0
		food_surplus = -shortfall
	var at_war: bool = not (state["wars"] as Array).is_empty()
	var target_happiness: float = 0.65 - float(state["tax_rate"]) * 0.8
	target_happiness += 0.12 if food_surplus > 0.0 else -0.30
	target_happiness += float(law_effects.get("stability_bonus", 0.0))
	if at_war:
		target_happiness -= 0.08
	target_happiness = clampf(target_happiness, 0.0, 1.0)
	settlement["happiness"] = _r3(clampf(
		float(settlement["happiness"]) + (target_happiness - float(settlement["happiness"])) * 0.25, 0.0, 1.0))

	var housing: int = int(settlement["housing"])
	var rate: float = EconomyEngine.growth_rate(
		population, housing, food_surplus, float(state["tax_rate"]), float(state["stability"]))
	var growth_progress: float = float(settlement["growth_progress"]) + float(population) * rate
	var new_population: int = population
	if growth_progress >= 1.0:
		var add: int = int(floor(growth_progress))
		new_population += add
		growth_progress -= float(add)
	elif growth_progress <= -1.0:
		var loss: int = int(ceil(-growth_progress))
		new_population = maxi(1, new_population - loss)
		growth_progress = 0.0
	if housing > 0 and new_population >= housing:
		new_population = housing
		if growth_progress > 0.0:
			growth_progress = 0.0
	settlement["population"] = maxi(1, new_population)
	settlement["growth_progress"] = _r3(growth_progress)
	_maybe_construct(settlement)
	settlement["last_production"] = production.duplicate(true)
	settlement["last_consumption"] = consumption


func _maybe_construct(settlement: Dictionary) -> void:
	var stockpile: Dictionary = settlement["stockpile"]
	var buildings: Dictionary = settlement["buildings"]
	var wood: float = float(stockpile["wood"])
	var stone: float = float(stockpile["stone"])
	var population: int = int(settlement["population"])
	var housing: int = int(settlement["housing"])
	var houses: int = int(buildings["houses"])
	var farms: int = int(buildings["farms"])
	var workshops: int = int(buildings["workshops"])
	if population >= housing - 2 and houses < 40 and wood >= 8.0 and stone >= 4.0:
		buildings["houses"] = houses + 1
		settlement["housing"] = housing + HOUSING_PER_HOUSE
		stockpile["wood"] = _r2(wood - 8.0)
		stockpile["stone"] = _r2(stone - 4.0)
	elif farms < maxi(2, population / 25) and wood >= 6.0 and stone >= 2.0:
		buildings["farms"] = farms + 1
		stockpile["wood"] = _r2(wood - 6.0)
		stockpile["stone"] = _r2(stone - 2.0)
	elif workshops < maxi(1, population / 50) and wood >= 8.0 and stone >= 6.0:
		buildings["workshops"] = workshops + 1
		stockpile["wood"] = _r2(wood - 8.0)
		stockpile["stone"] = _r2(stone - 6.0)


func _tick_state(state: Dictionary) -> void:
	var state_id: StringName = state["id"]
	var tech_effects: Dictionary = tech.effects_for(state["tech_unlocked"]) if tech != null else {}
	var law_effects: Dictionary = EconomyEngine.law_effects(state["laws"])
	var happiness_sum: float = 0.0
	var count: int = 0
	for settlement in settlements:
		if settlement["state_id"] == state_id:
			happiness_sum += float(settlement["happiness"])
			count += 1
	if count > 0:
		state["stability"] = _r3(clampf(happiness_sum / float(count), 0.0, 1.0))
	var tax_total: float = 0.0
	var research_gain: float = 0.0
	for settlement in settlements:
		if settlement["state_id"] != state_id:
			continue
		tax_total += EconomyEngine.tax_income(int(settlement["population"]), float(state["tax_rate"]),
			tech_effects, law_effects, float(state["stability"]))
		research_gain += EconomyEngine.research_progress(int(settlement["population"]),
			settlement["buildings"], tech_effects, law_effects)
	state["last_research_gain"] = _r3(research_gain)
	state["research_points"] = _r3(float(state["research_points"]) + research_gain)
	if tech != null:
		var unlocked: Array = state["tech_unlocked"]
		var current := StringName(str(state["current_research"]))
		if current == &"" or unlocked.has(current) or not tech.is_available(current, unlocked):
			current = _next_available_research(state)
			state["current_research"] = current
		if current != &"":
			var definition: Dictionary = tech.get_definition(current)
			if not definition.is_empty() and float(state["research_points"]) >= float(definition["cost"]):
				state["research_points"] = _r3(float(state["research_points"]) - float(definition["cost"]))
				unlocked.append(current)
				_add_event({"month": month_index, "type": "tech_unlocked",
					"state": str(state_id), "tech": str(current)})
				state["current_research"] = _next_available_research(state)
	var income: float = _r2(tax_total)
	state["treasury"] = _r2(float(state["treasury"]) + income)
	var ledger: Dictionary = state["ledger"]
	ledger["tax_income"] = income
	ledger["trade_income"] = 0.0
	ledger["army_upkeep"] = 0.0
	ledger["building"] = 0.0
	ledger["net"] = income


func get_state_ids() -> Array[StringName]:
	return state_order.duplicate()


func get_settlement_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for settlement in settlements:
		out.append(settlement["id"])
	return out


func get_state_snapshot(state_id: StringName) -> Dictionary:
	if not states.has(state_id):
		return {}
	return states[state_id].duplicate(true)


func get_state_snapshots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid in state_order:
		out.append(states[sid].duplicate(true))
	return out


func get_settlement_snapshot(settlement_id: StringName) -> Dictionary:
	for settlement in settlements:
		if settlement["id"] == settlement_id:
			return settlement.duplicate(true)
	return {}


func set_tax_rate(state_id: StringName, rate: float) -> bool:
	if not states.has(state_id):
		return false
	if is_nan(rate) or is_inf(rate) or rate < 0.0 or rate > 0.5:
		return false
	states[state_id]["tax_rate"] = _r2(rate)
	return true


func toggle_law(state_id: StringName, law_id: StringName) -> bool:
	if not states.has(state_id):
		return false
	var key := StringName(str(law_id))
	if not LAWS.has(key):
		return false
	var state: Dictionary = states[state_id]
	var laws: Dictionary = state["laws"]
	var current: bool = bool(laws.get(str(key), false))
	return set_law(state_id, key, not current)


func set_law(state_id: StringName, law_id: StringName, enabled: bool) -> bool:
	if not states.has(state_id):
		return false
	var key := StringName(str(law_id))
	if not LAWS.has(key):
		return false
	var state: Dictionary = states[state_id]
	var laws: Dictionary = state["laws"]
	var current: bool = bool(laws.get(str(key), false))
	if current == enabled:
		return true
	laws[str(key)] = enabled
	_add_event({"month": month_index, "type": "law_changed",
		"state": str(state_id), "law": str(key), "enabled": enabled})
	return true


func set_research(state_id: StringName, tech_id: StringName) -> bool:
	if not states.has(state_id) or tech == null:
		return false
	var key := StringName(str(tech_id))
	var definition: Dictionary = tech.get_definition(key)
	if definition.is_empty():
		return false
	var state: Dictionary = states[state_id]
	var unlocked: Array = state["tech_unlocked"]
	if unlocked.has(key):
		return false
	if not tech.is_available(key, unlocked):
		return false
	state["current_research"] = key
	return true


func state_view(state_id: StringName) -> Dictionary:
	if not states.has(state_id):
		return {}
	var state: Dictionary = states[state_id]
	var population_total: int = 0
	var food_stock: float = 0.0
	for settlement in settlements:
		if settlement["state_id"] == state_id:
			population_total += int(settlement["population"])
			food_stock += float(settlement["stockpile"]["food"])
	var capital: Dictionary = _find_settlement_by_id(state["capital_settlement"])
	var available: Array[StringName] = []
	if tech != null:
		for tid in tech.ids():
			if (state["tech_unlocked"] as Array).has(tid):
				continue
			if tech.is_available(tid, state["tech_unlocked"]):
				available.append(tid)
	var tech_effects: Dictionary = tech.effects_for(state["tech_unlocked"]) if tech != null else {}
	var army_mult: float = float(tech_effects.get("army_mult", 1.0))
	var capital_cell := Vector2i(-1, -1)
	if not capital.is_empty():
		capital_cell = capital["cell"]
	return {
		"id": state["id"],
		"name": state["name"],
		"treasury": float(state["treasury"]),
		"tax_rate": float(state["tax_rate"]),
		"laws": (state["laws"] as Dictionary).duplicate(true),
		"tech_unlocked": (state["tech_unlocked"] as Array).duplicate(),
		"current_research": state["current_research"],
		"available_techs": available,
		"relations": (state["relations"] as Dictionary).duplicate(true),
		"trade_partners": (state["trade_partners"] as Array).duplicate(),
		"wars": (state["wars"] as Array).duplicate(),
		"army": int(state["army"]),
		"army_mult": army_mult,
		"army_strength": float(int(state["army"])) * army_mult,
		"army_cell": state["army_cell"],
		"stability": float(state["stability"]),
		"population_total": population_total,
		"food_stock": _r2(food_stock),
		"capital_cell": capital_cell,
		"war_score": (state["war_score"] as Dictionary).duplicate(true),
		"ai_controlled": bool(state["ai_controlled"]),
		"ledger": (state["ledger"] as Dictionary).duplicate(true),
		"research_points": float(state["research_points"]),
	}


func propose_trade(from_id: StringName, to_id: StringName) -> bool:
	if not states.has(from_id) or not states.has(to_id) or from_id == to_id:
		return false
	var from_state: Dictionary = states[from_id]
	var to_state: Dictionary = states[to_id]
	if (from_state["wars"] as Array).has(to_id) or (to_state["wars"] as Array).has(from_id):
		return false
	if (from_state["trade_partners"] as Array).has(to_id):
		return false
	var relation: int = int(to_state["relations"].get(from_id, 0))
	if relation < TRADE_RELATION_MIN:
		return false
	(from_state["trade_partners"] as Array).append(to_id)
	(to_state["trade_partners"] as Array).append(from_id)
	_change_relation(from_id, to_id, 5)
	_add_event({"month": month_index, "type": "trade_agreement",
		"state": str(from_id), "partner": str(to_id)})
	return true


func declare_war(from_id: StringName, to_id: StringName) -> bool:
	if not states.has(from_id) or not states.has(to_id) or from_id == to_id:
		return false
	var from_state: Dictionary = states[from_id]
	var to_state: Dictionary = states[to_id]
	if (from_state["wars"] as Array).has(to_id) or (to_state["wars"] as Array).has(from_id):
		return false
	(from_state["trade_partners"] as Array).erase(to_id)
	(to_state["trade_partners"] as Array).erase(from_id)
	_set_relation_pair(from_id, to_id, WAR_RELATION_BREAK)
	(from_state["wars"] as Array).append(to_id)
	(to_state["wars"] as Array).append(from_id)
	from_state["war_score"][to_id] = 0
	to_state["war_score"][from_id] = 0
	_add_event({"month": month_index, "type": "war_declared",
		"attacker": str(from_id), "defender": str(to_id)})
	return true


func propose_peace(from_id: StringName, to_id: StringName) -> bool:
	if not states.has(from_id) or not states.has(to_id) or from_id == to_id:
		return false
	var from_state: Dictionary = states[from_id]
	var to_state: Dictionary = states[to_id]
	if not (from_state["wars"] as Array).has(to_id):
		return false
	var to_score: int = int(to_state["war_score"].get(from_id, 0))
	var tribute: float = 0.0
	var winner: StringName = from_id
	if to_score >= 30:
		tribute = _r2(float(from_state["treasury"]) * PEACE_TRIBUTE_RATE)
		if tribute < 1.0:
			return false
		from_state["treasury"] = _r2(float(from_state["treasury"]) - tribute)
		to_state["treasury"] = _r2(float(to_state["treasury"]) + tribute)
		winner = to_id
	_end_war(from_id, to_id, winner, tribute)
	return true


func recruit_army(state_id: StringName, amount: int) -> bool:
	if not states.has(state_id) or amount <= 0:
		return false
	var state: Dictionary = states[state_id]
	if int(state["army"]) + amount > MAX_ARMY:
		return false
	var cost: float = _r2(float(amount) * RECRUIT_COST_PER_SOLDIER)
	if float(state["treasury"]) < cost:
		return false
	state["treasury"] = _r2(float(state["treasury"]) - cost)
	state["army"] = int(state["army"]) + amount
	return true


func move_army(state_id: StringName, target_cell: Vector2i) -> bool:
	if not states.has(state_id):
		return false
	var state: Dictionary = states[state_id]
	var current: Vector2i = state["army_cell"]
	if target_cell == current:
		return false
	if not macro.in_bounds_cell(target_cell):
		return false
	if abs(target_cell.x - current.x) + abs(target_cell.y - current.y) != 1:
		return false
	if macro.biome_id[macro.cell_index(target_cell)] == MacroWorld.OCEAN:
		return false
	state["army_cell"] = target_cell
	return true


func army_step_toward(state_id: StringName, target_cell: Vector2i) -> bool:
	if not states.has(state_id):
		return false
	if not macro.in_bounds_cell(target_cell):
		return false
	var current: Vector2i = states[state_id]["army_cell"]
	if current == target_cell:
		return false
	var dx: int = int(signf(float(target_cell.x - current.x)))
	var dz: int = int(signf(float(target_cell.y - current.y)))
	var candidates: Array[Vector2i] = []
	if abs(target_cell.x - current.x) >= abs(target_cell.y - current.y):
		if dx != 0:
			candidates.append(current + Vector2i(dx, 0))
		if dz != 0:
			candidates.append(current + Vector2i(0, dz))
	else:
		if dz != 0:
			candidates.append(current + Vector2i(0, dz))
		if dx != 0:
			candidates.append(current + Vector2i(dx, 0))
	for candidate in candidates:
		if move_army(state_id, candidate):
			return true
	return false


func apply_action(state_id: StringName, action: Dictionary) -> bool:
	if not states.has(state_id) or typeof(action) != TYPE_DICTIONARY:
		return false
	if action.has("state") and StringName(str(action["state"])) != state_id:
		return false
	match str(action.get("type", "")):
		"set_tax":
			return set_tax_rate(state_id, float(action.get("rate", -1.0)))
		"set_law":
			return set_law(state_id, StringName(str(action.get("law", ""))),
				bool(action.get("value", true)))
		"toggle_law":
			return toggle_law(state_id, StringName(str(action.get("law", ""))))
		"set_research":
			return set_research(state_id, StringName(str(action.get("tech", ""))))
		"propose_trade":
			return propose_trade(state_id, StringName(str(action.get("target", ""))))
		"declare_war":
			return declare_war(state_id, StringName(str(action.get("target", ""))))
		"propose_peace":
			return propose_peace(state_id, StringName(str(action.get("target", ""))))
		"recruit_army":
			return recruit_army(state_id, int(action.get("amount", 0)))
		"move_army":
			var raw_cell: Variant = action.get("cell", null)
			if typeof(raw_cell) == TYPE_ARRAY and (raw_cell as Array).size() == 2:
				return move_army(state_id, Vector2i(int(raw_cell[0]), int(raw_cell[1])))
			return false
		"army_step":
			var raw_toward: Variant = action.get("toward", null)
			if typeof(raw_toward) == TYPE_ARRAY and (raw_toward as Array).size() == 2:
				return army_step_toward(state_id, Vector2i(int(raw_toward[0]), int(raw_toward[1])))
			return false
		_:
			return false


func _find_settlement_by_id(settlement_id: StringName) -> Dictionary:
	for settlement in settlements:
		if settlement["id"] == settlement_id:
			return settlement
	return {}


func _set_relation_pair(first: StringName, second: StringName, value: int) -> void:
	var clamped: int = clampi(value, -100, 100)
	states[first]["relations"][second] = clamped
	states[second]["relations"][first] = clamped


func _change_relation(first: StringName, second: StringName, delta: int) -> void:
	var a: int = clampi(int(states[first]["relations"].get(second, 0)) + delta, -100, 100)
	var b: int = clampi(int(states[second]["relations"].get(first, 0)) + delta, -100, 100)
	states[first]["relations"][second] = a
	states[second]["relations"][first] = b


func _tick_diplomacy_and_war() -> void:
	for sid in state_order:
		var state: Dictionary = states[sid]
		var trade_income: float = 0.0
		for raw_partner in (state["trade_partners"] as Array).duplicate():
			var partner_id := StringName(str(raw_partner))
			if not states.has(partner_id):
				continue
			if (state["wars"] as Array).has(partner_id):
				continue
			trade_income += TRADE_INCOME
			var capital: Dictionary = _find_settlement_by_id(state["capital_settlement"])
			if not capital.is_empty():
				capital["stockpile"]["food"] = _r2(float(capital["stockpile"]["food"]) + TRADE_FOOD_BONUS)
				capital["stockpile"]["wood"] = _r2(float(capital["stockpile"]["wood"]) + TRADE_WOOD_BONUS)
			if str(sid) < str(partner_id):
				_change_relation(sid, partner_id, 1)
		var upkeep: float = _r2(float(state["army"]) * ARMY_UPKEEP_PER_SOLDIER)
		if float(state["treasury"]) >= upkeep:
			state["treasury"] = _r2(float(state["treasury"]) - upkeep)
		else:
			state["treasury"] = 0.0
			if int(state["army"]) > 0:
				state["army"] = maxi(0, int(state["army"]) - maxi(1, int(state["army"]) / 10))
		var ledger: Dictionary = state["ledger"]
		ledger["trade_income"] = _r2(trade_income)
		ledger["army_upkeep"] = upkeep
		ledger["net"] = _r2(float(ledger.get("tax_income", 0.0)) + float(ledger["trade_income"])
			- float(ledger["army_upkeep"]) - float(ledger.get("building", 0.0)))

	for sid in state_order:
		var state_a: Dictionary = states[sid]
		for raw_enemy in (state_a["wars"] as Array).duplicate():
			var enemy_id := StringName(str(raw_enemy))
			if not states.has(enemy_id) or str(sid) >= str(enemy_id):
				continue
			var state_b: Dictionary = states[enemy_id]
			if not (state_b["wars"] as Array).has(sid):
				continue
			var cell_a: Vector2i = state_a["army_cell"]
			var cell_b: Vector2i = state_b["army_cell"]
			var distance: int = abs(cell_a.x - cell_b.x) + abs(cell_a.y - cell_b.y)
			if distance <= 3:
				_resolve_battle(state_a, state_b)


func _resolve_battle(state_a: Dictionary, state_b: Dictionary) -> void:
	var army_a: int = int(state_a["army"])
	var army_b: int = int(state_b["army"])
	if army_a <= 0 and army_b <= 0:
		return
	var rng := EvolRng.new(EvolRng.seed_from_parts([
		world_seed, "battle", month_index, str(state_a["id"]), str(state_b["id"])]))
	var roll_a: float = rng.next_float()
	var roll_b: float = rng.next_float()
	var tech_a: Dictionary = tech.effects_for(state_a["tech_unlocked"]) if tech != null else {}
	var tech_b: Dictionary = tech.effects_for(state_b["tech_unlocked"]) if tech != null else {}
	var mult_a: float = float(tech_a.get("army_mult", 1.0))
	var mult_b: float = float(tech_b.get("army_mult", 1.0))
	var strength_a: float = float(army_a) * mult_a * (0.8 + 0.4 * roll_a) * (0.8 + 0.2 * float(state_a["stability"]))
	var strength_b: float = float(army_b) * mult_b * (0.8 + 0.4 * roll_b) * (0.8 + 0.2 * float(state_b["stability"]))
	var total: float = strength_a + strength_b
	if total <= 0.0:
		return
	var delta: int = int(round(clampf((strength_a - strength_b) / total * 20.0, -20.0, 20.0)))
	if delta == 0:
		delta = 1 if strength_a >= strength_b else -1
	var loss_a: int = 0
	var loss_b: int = 0
	if army_a > 0:
		loss_a = maxi(1, int(round(float(army_a) * (0.06 + 0.18 * (strength_b / total)))))
	if army_b > 0:
		loss_b = maxi(1, int(round(float(army_b) * (0.06 + 0.18 * (strength_a / total)))))
	state_a["army"] = maxi(0, army_a - loss_a)
	state_b["army"] = maxi(0, army_b - loss_b)
	var id_a: StringName = state_a["id"]
	var id_b: StringName = state_b["id"]
	var prev: int = int(state_a["war_score"].get(id_b, 0))
	var new_score: int = clampi(prev + delta, -100, 100)
	state_a["war_score"][id_b] = new_score
	state_b["war_score"][id_a] = -new_score
	_add_event({"month": month_index, "type": "battle",
		"attacker": str(id_a), "defender": str(id_b),
		"loss_attacker": loss_a, "loss_defender": loss_b, "score": new_score})
	if new_score >= WAR_VICTORY_SCORE:
		_win_war(state_a, state_b)
	elif new_score <= -WAR_VICTORY_SCORE:
		_win_war(state_b, state_a)


func _win_war(winner: Dictionary, loser: Dictionary) -> void:
	var tribute: float = _r2(float(loser["treasury"]) * PEACE_TRIBUTE_RATE)
	loser["treasury"] = _r2(float(loser["treasury"]) - tribute)
	winner["treasury"] = _r2(float(winner["treasury"]) + tribute)
	if int(loser["army"]) > 1:
		loser["army"] = maxi(1, int(loser["army"]) - int(float(loser["army"]) * 0.25))
	_end_war(winner["id"], loser["id"], winner["id"], tribute)


func _end_war(first_id: StringName, second_id: StringName, winner_id: StringName, tribute: float) -> void:
	if not states.has(first_id) or not states.has(second_id):
		return
	var first: Dictionary = states[first_id]
	var second: Dictionary = states[second_id]
	(first["wars"] as Array).erase(second_id)
	(second["wars"] as Array).erase(first_id)
	(first["war_score"] as Dictionary).erase(second_id)
	(second["war_score"] as Dictionary).erase(first_id)
	_set_relation_pair(first_id, second_id, TRADE_RELATION_MIN)
	var loser_id: StringName = second_id if winner_id == first_id else first_id
	_add_event({"month": month_index, "type": "peace_signed",
		"winner": str(winner_id), "loser": str(loser_id), "tribute": _r2(tribute)})


func set_player_state(state_id: StringName) -> bool:
	if not states.has(state_id):
		return false
	player_state_id = state_id
	for sid in state_order:
		states[sid]["ai_controlled"] = sid != state_id
	return true


func _serialize_settlement(settlement: Dictionary) -> Dictionary:
	var cell: Vector2i = settlement["cell"]
	return {
		"id": str(settlement["id"]),
		"name": str(settlement["name"]),
		"species_id": str(settlement["species_id"]),
		"state_id": str(settlement["state_id"]),
		"cell": [cell.x, cell.y],
		"population": int(settlement["population"]),
		"founding_month": int(settlement["founding_month"]),
		"stockpile": (settlement["stockpile"] as Dictionary).duplicate(true),
		"buildings": (settlement["buildings"] as Dictionary).duplicate(true),
		"housing": int(settlement["housing"]),
		"happiness": float(settlement["happiness"]),
		"growth_progress": float(settlement["growth_progress"]),
		"materialized": bool(settlement["materialized"]),
		"last_production": (settlement["last_production"] as Dictionary).duplicate(true),
		"last_consumption": float(settlement["last_consumption"]),
	}


func _serialize_state_record(state: Dictionary) -> Dictionary:
	var cell: Vector2i = state["army_cell"]
	var relations_out: Dictionary = {}
	for key in (state["relations"] as Dictionary).keys():
		relations_out[str(key)] = int(state["relations"][key])
	var war_score_out: Dictionary = {}
	for key in (state["war_score"] as Dictionary).keys():
		war_score_out[str(key)] = int(state["war_score"][key])
	var tech_out: Array = []
	for tid in state["tech_unlocked"]:
		tech_out.append(str(tid))
	var partners_out: Array = []
	for pid in state["trade_partners"]:
		partners_out.append(str(pid))
	var wars_out: Array = []
	for wid in state["wars"]:
		wars_out.append(str(wid))
	return {
		"id": str(state["id"]),
		"name": str(state["name"]),
		"species_id": str(state["species_id"]),
		"capital_settlement": str(state["capital_settlement"]),
		"founding_month": int(state["founding_month"]),
		"treasury": float(state["treasury"]),
		"tax_rate": float(state["tax_rate"]),
		"laws": (state["laws"] as Dictionary).duplicate(true),
		"tech_unlocked": tech_out,
		"research_points": float(state["research_points"]),
		"current_research": str(state["current_research"]),
		"relations": relations_out,
		"trade_partners": partners_out,
		"wars": wars_out,
		"army": int(state["army"]),
		"army_cell": [cell.x, cell.y],
		"stability": float(state["stability"]),
		"war_score": war_score_out,
		"ai_controlled": bool(state["ai_controlled"]),
		"ledger": (state["ledger"] as Dictionary).duplicate(true),
		"last_research_gain": float(state["last_research_gain"]),
	}


func serialize_state() -> Dictionary:
	var states_out: Array = []
	for sid in state_order:
		states_out.append(_serialize_state_record(states[sid]))
	var settlements_out: Array = []
	for settlement in settlements:
		settlements_out.append(_serialize_settlement(settlement))
	var order_out: Array = []
	for sid in state_order:
		order_out.append(str(sid))
	var normalized_events: Array = []
	for raw_event in events:
		normalized_events.append(_normalize_event(raw_event))
	return {
		"version": STATE_VERSION,
		"seed": world_seed,
		"grid_width": grid_width,
		"grid_height": grid_height,
		"month_index": month_index,
		"next_settlement_num": next_settlement_num,
		"next_state_num": next_state_num,
		"founded_settlement_count": founded_settlement_count,
		"founded_state_count": founded_state_count,
		"player_state_id": str(player_state_id),
		"state_order": order_out,
		"states": states_out,
		"settlements": settlements_out,
		"events": normalized_events,
	}


static func _normalize_event(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = (raw as Dictionary).duplicate(true)
	for int_key in ["month", "loss_attacker", "loss_defender", "score"]:
		if out.has(int_key) and _is_int_like(out[int_key]):
			out[int_key] = int(out[int_key])
	if out.has("cell") and typeof(out["cell"]) == TYPE_ARRAY:
		var arr: Array = out["cell"]
		if arr.size() == 2 and _is_int_like(arr[0]) and _is_int_like(arr[1]):
			out["cell"] = [int(arr[0]), int(arr[1])]
	return out


static func _is_int_like(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		return is_finite(f) and f == floorf(f)
	return false


static func _is_finite_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		return is_finite(value)
	return false


static func _valid_cell_value(raw: Variant, gw: int, gh: int) -> bool:
	if typeof(raw) != TYPE_ARRAY:
		return false
	var arr: Array = raw
	if arr.size() != 2:
		return false
	if not _is_int_like(arr[0]) or not _is_int_like(arr[1]):
		return false
	var x: int = int(arr[0])
	var y: int = int(arr[1])
	return x >= 0 and y >= 0 and x < gw and y < gh


static func _valid_stockpile(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var stock: Dictionary = value
	for key in ["food", "wood", "stone", "tools"]:
		if not stock.has(key) or not _is_finite_number(stock[key]) or float(stock[key]) < 0.0:
			return false
	return true


static func _valid_buildings(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var buildings: Dictionary = value
	for key in ["houses", "farms", "workshops"]:
		if not buildings.has(key) or not _is_int_like(buildings[key]) or int(buildings[key]) < 0:
			return false
	return true


static func validate_state(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if not data.has("version") or not _is_int_like(data["version"]) or int(data["version"]) != STATE_VERSION:
		return false
	for int_key in ["seed", "grid_width", "grid_height", "month_index", "next_settlement_num",
			"next_state_num", "founded_settlement_count", "founded_state_count"]:
		if not data.has(int_key) or not _is_int_like(data[int_key]):
			return false
	var gw: int = int(data["grid_width"])
	var gh: int = int(data["grid_height"])
	if gw <= 0 or gh <= 0 or int(data["month_index"]) < 0:
		return false
	if int(data["next_settlement_num"]) < 1 or int(data["next_state_num"]) < 1:
		return false
	for array_key in ["state_order", "states", "settlements", "events"]:
		if not data.has(array_key) or typeof(data[array_key]) != TYPE_ARRAY:
			return false
	if not data.has("player_state_id") or typeof(data["player_state_id"]) != TYPE_STRING:
		return false

	var order_ids: Array[String] = []
	var order_seen := {}
	for raw_id in data["state_order"]:
		if typeof(raw_id) != TYPE_STRING:
			return false
		var id_text: String = str(raw_id)
		if id_text == "" or order_seen.has(id_text):
			return false
		order_seen[id_text] = true
		order_ids.append(id_text)
	var state_ids := {}
	if data["states"].size() != order_ids.size():
		return false
	for raw_state in data["states"]:
		if typeof(raw_state) != TYPE_DICTIONARY:
			return false
		var state: Dictionary = raw_state
		for key in ["id", "name", "species_id", "capital_settlement", "founding_month", "treasury",
				"tax_rate", "laws", "tech_unlocked", "research_points", "current_research",
				"relations", "trade_partners", "wars", "army", "army_cell", "stability",
				"war_score", "ai_controlled", "ledger", "last_research_gain"]:
			if not state.has(key):
				return false
		if typeof(state["id"]) != TYPE_STRING or not order_seen.has(str(state["id"])) or state_ids.has(str(state["id"])):
			return false
		var sid: String = str(state["id"])
		state_ids[sid] = true
		if typeof(state["name"]) != TYPE_STRING or str(state["name"]) == "":
			return false
		if typeof(state["species_id"]) != TYPE_STRING or typeof(state["capital_settlement"]) != TYPE_STRING:
			return false
		if not _is_int_like(state["founding_month"]) or int(state["founding_month"]) < 0:
			return false
		if not _is_finite_number(state["treasury"]) or float(state["treasury"]) < 0.0:
			return false
		if not _is_finite_number(state["tax_rate"]) or float(state["tax_rate"]) < 0.0 or float(state["tax_rate"]) > 1.0:
			return false
		if typeof(state["laws"]) != TYPE_DICTIONARY:
			return false
		var laws: Dictionary = state["laws"]
		for law_key in ["grain_reserve", "public_works"]:
			if not laws.has(law_key) or typeof(laws[law_key]) != TYPE_BOOL:
				return false
		for list_key in ["tech_unlocked", "trade_partners", "wars"]:
			if typeof(state[list_key]) != TYPE_ARRAY:
				return false
			var seen_list := {}
			for item in state[list_key]:
				if typeof(item) != TYPE_STRING or str(item) == "" or seen_list.has(str(item)):
					return false
				seen_list[str(item)] = true
		if not _is_finite_number(state["research_points"]) or float(state["research_points"]) < 0.0:
			return false
		if typeof(state["current_research"]) != TYPE_STRING:
			return false
		if typeof(state["relations"]) != TYPE_DICTIONARY or typeof(state["war_score"]) != TYPE_DICTIONARY:
			return false
		for dict_key in ["relations", "war_score"]:
			var map: Dictionary = state[dict_key]
			for raw_k in map.keys():
				if typeof(raw_k) != TYPE_STRING or not _is_int_like(map[raw_k]):
					return false
		if not _is_int_like(state["army"]) or int(state["army"]) < 0:
			return false
		if not _valid_cell_value(state["army_cell"], gw, gh):
			return false
		if not _is_finite_number(state["stability"]) or float(state["stability"]) < 0.0 or float(state["stability"]) > 1.0:
			return false
		if typeof(state["ai_controlled"]) != TYPE_BOOL:
			return false
		if typeof(state["ledger"]) != TYPE_DICTIONARY:
			return false
		var ledger: Dictionary = state["ledger"]
		for ledger_key in ["tax_income", "trade_income", "army_upkeep", "building", "net"]:
			if not ledger.has(ledger_key) or not _is_finite_number(ledger[ledger_key]):
				return false
		if not _is_finite_number(state["last_research_gain"]) or float(state["last_research_gain"]) < 0.0:
			return false
	if state_ids.size() != data["states"].size():
		return false
	var used_cells := {}
	var settlement_ids := {}
	for raw_settlement in data["settlements"]:
		if typeof(raw_settlement) != TYPE_DICTIONARY:
			return false
		var settlement: Dictionary = raw_settlement
		for key in ["id", "name", "species_id", "state_id", "cell", "population", "founding_month",
				"stockpile", "buildings", "housing", "happiness", "growth_progress", "materialized",
				"last_production", "last_consumption"]:
			if not settlement.has(key):
				return false
		if typeof(settlement["id"]) != TYPE_STRING or str(settlement["id"]) == "" or settlement_ids.has(str(settlement["id"])):
			return false
		settlement_ids[str(settlement["id"])] = true
		if typeof(settlement["name"]) != TYPE_STRING or str(settlement["name"]) == "":
			return false
		if typeof(settlement["species_id"]) != TYPE_STRING or typeof(settlement["state_id"]) != TYPE_STRING:
			return false
		if not state_ids.has(str(settlement["state_id"])):
			return false
		if not _valid_cell_value(settlement["cell"], gw, gh):
			return false
		var cell_arr: Array = settlement["cell"]
		var cell_key := "%d,%d" % [int(cell_arr[0]), int(cell_arr[1])]
		if used_cells.has(cell_key):
			return false
		used_cells[cell_key] = true
		if not _is_int_like(settlement["population"]) or int(settlement["population"]) < 1:
			return false
		if not _is_int_like(settlement["housing"]) or int(settlement["housing"]) < 0:
			return false
		if not _is_int_like(settlement["founding_month"]) or int(settlement["founding_month"]) < 0:
			return false
		if not _valid_stockpile(settlement["stockpile"]) or not _valid_buildings(settlement["buildings"]):
			return false
		if not _is_finite_number(settlement["happiness"]) or float(settlement["happiness"]) < 0.0 or float(settlement["happiness"]) > 1.0:
			return false
		if not _is_finite_number(settlement["growth_progress"]):
			return false
		if typeof(settlement["materialized"]) != TYPE_BOOL:
			return false
		if typeof(settlement["last_production"]) != TYPE_DICTIONARY:
			return false
		for key in ["food", "wood", "stone", "tools"]:
			if not settlement["last_production"].has(key) or not _is_finite_number(settlement["last_production"][key]):
				return false
		if not _is_finite_number(settlement["last_consumption"]) or float(settlement["last_consumption"]) < 0.0:
			return false
	# Столицы должны существовать и принадлежать своему государству.
	for raw_state in data["states"]:
		var state: Dictionary = raw_state
		var capital: String = str(state["capital_settlement"])
		if not settlement_ids.has(capital):
			return false
		var found_capital := false
		for raw_settlement in data["settlements"]:
			if str(raw_settlement["id"]) == capital and str(raw_settlement["state_id"]) == str(state["id"]):
				found_capital = true
				break
		if not found_capital:
			return false
		# Дипломатические ссылки ведут на существующие государства и не на себя.
		for raw_partner in state["trade_partners"]:
			if str(raw_partner) == str(state["id"]) or not state_ids.has(str(raw_partner)):
				return false
		for raw_enemy in state["wars"]:
			if str(raw_enemy) == str(state["id"]) or not state_ids.has(str(raw_enemy)):
				return false
		for raw_rel in (state["relations"] as Dictionary).keys():
			if not state_ids.has(str(raw_rel)) or str(raw_rel) == str(state["id"]):
				return false
	if data["player_state_id"] != "" and not state_ids.has(str(data["player_state_id"])):
		return false
	for raw_event in data["events"]:
		if typeof(raw_event) != TYPE_DICTIONARY:
			return false
		if not raw_event.has("type") or not raw_event.has("month"):
			return false
		if not _is_int_like(raw_event["month"]) or typeof(raw_event["type"]) != TYPE_STRING:
			return false
	return true


func _int_or_zero(value: Variant) -> int:
	if _is_int_like(value):
		return int(value)
	return 0


func _float_or_zero(value: Variant) -> float:
	if _is_finite_number(value):
		return float(value)
	return 0.0


func _cell_from_array(raw: Variant) -> Vector2i:
	var arr: Array = raw
	return Vector2i(int(arr[0]), int(arr[1]))


func deserialize_state(data: Dictionary) -> bool:
	if not validate_state(data):
		return false
	if int(data["grid_width"]) != grid_width or int(data["grid_height"]) != grid_height:
		return false
	if int(data["seed"]) != world_seed:
		return false
	var temp_states: Dictionary = {}
	var temp_order: Array[StringName] = []
	for raw_state in data["states"]:
		var rec: Dictionary = raw_state
		var sid := StringName(str(rec["id"]))
		var tech_unlocked: Array = []
		for raw_tid in rec["tech_unlocked"]:
			tech_unlocked.append(StringName(str(raw_tid)))
		var partners: Array = []
		for raw_pid in rec["trade_partners"]:
			partners.append(StringName(str(raw_pid)))
		var wars: Array = []
		for raw_wid in rec["wars"]:
			wars.append(StringName(str(raw_wid)))
		var relations: Dictionary = {}
		for raw_key in (rec["relations"] as Dictionary).keys():
			relations[StringName(str(raw_key))] = int(rec["relations"][raw_key])
		var war_score: Dictionary = {}
		for raw_key in (rec["war_score"] as Dictionary).keys():
			war_score[StringName(str(raw_key))] = int(rec["war_score"][raw_key])
		var laws: Dictionary = {}
		for law_key in ["grain_reserve", "public_works"]:
			laws[law_key] = bool(rec["laws"][law_key])
		var ledger: Dictionary = {}
		for ledger_key in ["tax_income", "trade_income", "army_upkeep", "building", "net"]:
			ledger[ledger_key] = _float_or_zero(rec["ledger"][ledger_key])
		temp_states[sid] = {
			"id": sid,
			"name": str(rec["name"]),
			"species_id": StringName(str(rec["species_id"])),
			"capital_settlement": StringName(str(rec["capital_settlement"])),
			"founding_month": int(rec["founding_month"]),
			"treasury": _r2(float(rec["treasury"])),
			"tax_rate": _r2(float(rec["tax_rate"])),
			"laws": laws,
			"tech_unlocked": tech_unlocked,
			"research_points": _r3(float(rec["research_points"])),
			"current_research": StringName(str(rec["current_research"])),
			"relations": relations,
			"trade_partners": partners,
			"wars": wars,
			"army": int(rec["army"]),
			"army_cell": _cell_from_array(rec["army_cell"]),
			"stability": _r3(float(rec["stability"])),
			"war_score": war_score,
			"ai_controlled": bool(rec["ai_controlled"]),
			"ledger": ledger,
			"last_research_gain": _r3(float(rec["last_research_gain"])),
		}
	for raw_id in data["state_order"]:
		temp_order.append(StringName(str(raw_id)))
	var temp_settlements: Array[Dictionary] = []
	for raw_settlement in data["settlements"]:
		var rec: Dictionary = raw_settlement
		var stockpile: Dictionary = {}
		for key in ["food", "wood", "stone", "tools"]:
			stockpile[key] = _r2(float(rec["stockpile"][key]))
		var buildings: Dictionary = {}
		for key in ["houses", "farms", "workshops"]:
			buildings[key] = int(rec["buildings"][key])
		var last_prod: Dictionary = {}
		for key in ["food", "wood", "stone", "tools"]:
			last_prod[key] = _r2(float(rec["last_production"][key]))
		temp_settlements.append({
			"id": StringName(str(rec["id"])),
			"name": str(rec["name"]),
			"species_id": StringName(str(rec["species_id"])),
			"state_id": StringName(str(rec["state_id"])),
			"cell": _cell_from_array(rec["cell"]),
			"population": int(rec["population"]),
			"founding_month": int(rec["founding_month"]),
			"stockpile": stockpile,
			"buildings": buildings,
			"housing": int(rec["housing"]),
			"happiness": _r3(float(rec["happiness"])),
			"growth_progress": _r3(float(rec["growth_progress"])),
			"materialized": bool(rec["materialized"]),
			"last_production": last_prod,
			"last_consumption": _r2(float(rec["last_consumption"])),
		})
	var temp_events: Array[Dictionary] = []
	for raw_event in data["events"]:
		temp_events.append(_normalize_event(raw_event))
	states = temp_states
	state_order = temp_order
	settlements = temp_settlements
	events = temp_events
	month_index = int(data["month_index"])
	next_settlement_num = int(data["next_settlement_num"])
	next_state_num = int(data["next_state_num"])
	founded_settlement_count = int(data["founded_settlement_count"])
	founded_state_count = int(data["founded_state_count"])
	player_state_id = StringName(str(data["player_state_id"]))
	return true


func validate_invariants() -> bool:
	if states.size() != state_order.size():
		return false
	var seen_states := {}
	for sid in state_order:
		if not states.has(sid) or seen_states.has(sid):
			return false
		seen_states[sid] = true
	var used_cells := {}
	var settlement_ids := {}
	for settlement in settlements:
		var sid: StringName = settlement["state_id"]
		if not states.has(sid):
			return false
		var cell: Vector2i = settlement["cell"]
		if not macro.in_bounds_cell(cell) or used_cells.has(cell):
			return false
		used_cells[cell] = true
		var id: StringName = settlement["id"]
		if settlement_ids.has(id):
			return false
		settlement_ids[id] = true
		if int(settlement["population"]) < 1 or int(settlement["population"]) > int(settlement["housing"]):
			return false
		if macro.biome_id[macro.cell_index(cell)] == MacroWorld.OCEAN:
			return false
	for sid in state_order:
		var state: Dictionary = states[sid]
		var capital: StringName = state["capital_settlement"]
		if not settlement_ids.has(capital):
			return false
		var found_capital := false
		for settlement in settlements:
			if settlement["id"] == capital and settlement["state_id"] == sid:
				found_capital = true
				break
		if not found_capital:
			return false
		if state.stability < 0.0 or state.stability > 1.0:
			return false
		if state.tax_rate < 0.0 or state.tax_rate > 0.5:
			return false
		if state.treasury < 0.0:
			return false
		if tech != null:
			for raw_tid in state["tech_unlocked"]:
				if tech.get_definition(StringName(str(raw_tid))).is_empty():
					return false
			var current: StringName = state["current_research"]
			if current != &"" and tech.get_definition(current).is_empty():
				return false
	return validate_state(serialize_state())


func state_hash() -> String:
	return StateHash.hash_value(serialize_state())
