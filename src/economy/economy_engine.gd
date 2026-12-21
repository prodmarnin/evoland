class_name EconomyEngine
extends RefCounted
# Чистые экономические формулы поселений: биомные доходы, производство,
# потребление, налоги, исследования и рост населения.

# Доход на душу населения в месяц по биомам (индексы совпадают с MacroWorld.BIOMES):
# 0 ocean, 1 beach, 2 plains, 3 forest, 4 desert, 5 tundra, 6 mountains.
const BIOME_YIELDS: Array[Dictionary] = [
	{"food": 0.0, "wood": 0.0, "stone": 0.0, "tools": 0.0},
	{"food": 0.07, "wood": 0.04, "stone": 0.03, "tools": 0.010},
	{"food": 0.11, "wood": 0.03, "stone": 0.03, "tools": 0.010},
	{"food": 0.08, "wood": 0.10, "stone": 0.02, "tools": 0.012},
	{"food": 0.03, "wood": 0.01, "stone": 0.04, "tools": 0.006},
	{"food": 0.04, "wood": 0.03, "stone": 0.025, "tools": 0.006},
	{"food": 0.045, "wood": 0.03, "stone": 0.10, "tools": 0.020},
]
const LAW_NAMES: Array[StringName] = [&"grain_reserve", &"public_works"]


static func _snap(value: float) -> float:
	return roundf(value * 100.0) / 100.0


static func _mult(effects: Dictionary, key: String) -> float:
	if effects.has(key):
		return float(effects[key])
	return 1.0


static func biome_yields(biome: int) -> Dictionary:
	if biome < 0 or biome >= BIOME_YIELDS.size():
		return {"food": 0.0, "wood": 0.0, "stone": 0.0, "tools": 0.0}
	return BIOME_YIELDS[biome].duplicate()


static func law_effects(laws: Dictionary) -> Dictionary:
	var result := {
		"food_mult": 1.0,
		"production_mult": 1.0,
		"food_consumption_mult": 1.0,
		"research_mult": 1.0,
		"stability_bonus": 0.0,
	}
	var grain_on: bool = bool(laws.get(&"grain_reserve", laws.get("grain_reserve", false)))
	if grain_on:
		result["production_mult"] = float(result["production_mult"]) * 0.95
		result["food_consumption_mult"] = float(result["food_consumption_mult"]) * 0.85
		result["stability_bonus"] = float(result["stability_bonus"]) + 0.05
	var works_on: bool = bool(laws.get(&"public_works", laws.get("public_works", false)))
	if works_on:
		result["production_mult"] = float(result["production_mult"]) * 1.15
		result["research_mult"] = float(result["research_mult"]) * 1.10
		result["food_mult"] = float(result["food_mult"]) * 0.95
		result["stability_bonus"] = float(result["stability_bonus"]) - 0.02
	return result


static func monthly_production(population: int, biome: int, buildings: Dictionary,
		tech_effects: Dictionary, law_effects: Dictionary) -> Dictionary:
	var pop: float = float(maxi(population, 0))
	var yields: Dictionary = biome_yields(biome)
	var farms: int = maxi(int(buildings.get("farms", 0)), 0)
	var workshops: int = maxi(int(buildings.get("workshops", 0)), 0)
	var food_mult: float = _mult(tech_effects, "food_mult") * _mult(law_effects, "food_mult")
	var prod_mult: float = _mult(tech_effects, "production_mult") * _mult(law_effects, "production_mult")
	var farm_mult: float = 1.0 + 0.25 * float(farms)
	var workshop_mult: float = 1.0 + 0.20 * float(workshops)
	var food: float = pop * float(yields["food"]) * food_mult * farm_mult
	var wood: float = pop * float(yields["wood"]) * prod_mult
	var stone: float = pop * float(yields["stone"]) * prod_mult
	var tools: float = pop * float(yields["tools"]) * prod_mult * workshop_mult
	return {
		"food": _snap(food),
		"wood": _snap(wood),
		"stone": _snap(stone),
		"tools": _snap(tools),
	}


static func monthly_consumption(population: int, law_effects: Dictionary) -> float:
	var pop: float = float(maxi(population, 0))
	var consumption: float = pop * 0.06 * _mult(law_effects, "food_consumption_mult")
	return _snap(consumption)


static func tax_income(population: int, tax_rate: float, tech_effects: Dictionary,
		law_effects: Dictionary, stability: float) -> float:
	var pop: float = float(maxi(population, 0))
	var rate: float = clampf(tax_rate, 0.0, 1.0)
	var stab: float = clampf(stability, 0.0, 1.0)
	var tax_mult: float = _mult(tech_effects, "tax_mult")
	var stability_mult: float = 0.75 + 0.25 * stab
	return _snap(pop * rate * 0.12 * tax_mult * stability_mult)


static func research_progress(population: int, buildings: Dictionary,
		tech_effects: Dictionary, law_effects: Dictionary) -> float:
	var pop: float = float(maxi(population, 0))
	var workshops: int = maxi(int(buildings.get("workshops", 0)), 0)
	var base: float = 0.8 + pop * 0.02
	var progress: float = base
	progress *= _mult(tech_effects, "research_mult")
	progress *= _mult(law_effects, "research_mult")
	progress *= 1.0 + 0.05 * float(workshops)
	return _snap(progress)


static func growth_rate(population: int, housing: int, food_surplus: float,
		tax_rate: float, stability: float) -> float:
	var pop: float = float(maxi(population, 0))
	var rate: float = 0.02
	if food_surplus > 0.0:
		rate += 0.015
	elif food_surplus < -0.001:
		var shortage: float = clampf(food_surplus / maxf(pop * 0.1, 1.0), -0.05, 0.0)
		rate = -0.02 + shortage
	rate -= clampf(tax_rate, 0.0, 1.0) * 0.06
	rate += (clampf(stability, 0.0, 1.0) - 0.5) * 0.02
	if housing <= population:
		return clampf(minf(rate, 0.0), -0.08, 0.0)
	if population > int(float(housing) * 0.9):
		rate *= 0.5
	return clampf(rate, -0.08, 0.06)
