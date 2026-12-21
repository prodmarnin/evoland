extends RefCounted
# Тесты EconomyEngine: биомные доходы, множители, налог, потребление, рост, исследования.

func test_biome_yields(t) -> bool:
	var plains := EconomyEngine.biome_yields(MacroWorld.PLAINS)
	var forest := EconomyEngine.biome_yields(MacroWorld.FOREST)
	var mountains := EconomyEngine.biome_yields(MacroWorld.MOUNTAINS)
	var desert := EconomyEngine.biome_yields(MacroWorld.DESERT)
	var ocean := EconomyEngine.biome_yields(MacroWorld.OCEAN)
	t.gt(float(plains["food"]), float(desert["food"]), "равнины кормят лучше пустыни")
	t.gt(float(forest["wood"]), float(plains["wood"]), "лес даёт больше дерева")
	t.gt(float(mountains["stone"]), float(plains["stone"]), "горы дают больше камня")
	t.gt(float(mountains["tools"]), float(plains["tools"]), "горы дают больше инструментов")
	t.almost_eq(float(ocean["food"]), 0.0, 0.0001, "океан не производит еду")
	for key in ["food", "wood", "stone", "tools"]:
		t.check(plains.has(key), "биомный доход содержит %s" % key)
	return true

func test_production_multipliers(t) -> bool:
	var base := EconomyEngine.monthly_production(50, MacroWorld.PLAINS, {}, {}, {})
	var big := EconomyEngine.monthly_production(100, MacroWorld.PLAINS, {}, {}, {})
	t.gt(float(base["food"]), 0.0, "еда производится")
	t.gt(float(big["food"]), float(base["food"]), "больше населения — больше еды")
	t.gt(float(base["wood"]), 0.0, "дерево производится")
	t.gt(float(base["stone"]), 0.0, "камень производится")
	var with_farm := EconomyEngine.monthly_production(50, MacroWorld.PLAINS, {"farms": 2}, {}, {})
	t.gt(float(with_farm["food"]), float(base["food"]), "фермы повышают еду")
	var with_workshop := EconomyEngine.monthly_production(50, MacroWorld.PLAINS, {"workshops": 2}, {}, {})
	t.gt(float(with_workshop["tools"]), float(base["tools"]), "мастерские повышают инструменты")
	var tech := EconomyEngine.monthly_production(50, MacroWorld.PLAINS, {}, {"food_mult": 1.5, "production_mult": 1.2}, {})
	t.gt(float(tech["food"]), float(base["food"]), "tech food_mult повышает еду")
	t.gt(float(tech["wood"]), float(base["wood"]), "tech production_mult повышает дерево")
	var laws := EconomyEngine.monthly_production(50, MacroWorld.PLAINS, {}, {},
		EconomyEngine.law_effects({&"public_works": true}))
	t.gt(float(laws["wood"]), float(base["wood"]), "public_works повышает производство")
	return true

func test_laws_and_consumption(t) -> bool:
	var none := EconomyEngine.law_effects({})
	t.almost_eq(float(none["food_consumption_mult"]), 1.0, 0.0001, "без законов потребление обычное")
	var reserve := EconomyEngine.law_effects({&"grain_reserve": true})
	t.check(float(reserve["food_consumption_mult"]) < 1.0, "grain_reserve снижает потребление")
	t.gt(float(reserve["stability_bonus"]), 0.0, "grain_reserve повышает стабильность")
	var works := EconomyEngine.law_effects({&"public_works": true})
	t.gt(float(works["production_mult"]), 1.0, "public_works повышает производство")
	t.gt(float(works["research_mult"]), 1.0, "public_works повышает исследования")
	var normal_cons: float = EconomyEngine.monthly_consumption(50, none)
	var reserve_cons: float = EconomyEngine.monthly_consumption(50, reserve)
	t.gt(normal_cons, 0.0, "потребление еды > 0")
	t.check(reserve_cons < normal_cons, "grain_reserve уменьшает потребление еды")
	t.gt(EconomyEngine.monthly_consumption(100, none), normal_cons, "больше населения — больше потребление")
	return true

func test_tax_income(t) -> bool:
	var low: float = EconomyEngine.tax_income(60, 0.1, {}, {}, 0.7)
	var high: float = EconomyEngine.tax_income(60, 0.3, {}, {}, 0.7)
	t.gt(low, 0.0, "налог даёт доход")
	t.gt(high, low, "выше ставка — выше доход")
	var tech: float = EconomyEngine.tax_income(60, 0.2, {"tax_mult": 1.5}, {}, 0.7)
	var base: float = EconomyEngine.tax_income(60, 0.2, {}, {}, 0.7)
	t.gt(tech, base, "tax_mult повышает доход")
	var stable: float = EconomyEngine.tax_income(60, 0.2, {}, {}, 1.0)
	var unstable: float = EconomyEngine.tax_income(60, 0.2, {}, {}, 0.2)
	t.gt(stable, unstable, "стабильность повышает сбор налогов")
	t.almost_eq(EconomyEngine.tax_income(60, 0.0, {}, {}, 0.7), 0.0, 0.0001, "нулевой налог = 0 дохода")
	return true

func test_research_and_growth(t) -> bool:
	var r1: float = EconomyEngine.research_progress(50, {}, {}, {})
	var r2: float = EconomyEngine.research_progress(100, {}, {}, {})
	t.gt(r1, 0.0, "исследования идут")
	t.gt(r2, r1, "больше населения — больше исследований")
	var boosted: float = EconomyEngine.research_progress(50, {}, {"research_mult": 2.0}, {})
	t.almost_eq(boosted, r1 * 2.0, 0.01, "research_mult удваивает исследования")
	var growing: float = EconomyEngine.growth_rate(50, 100, 5.0, 0.1, 0.7)
	t.gt(growing, 0.0, "при еде и жилье население растёт")
	var high_tax: float = EconomyEngine.growth_rate(50, 100, 5.0, 0.4, 0.7)
	t.check(high_tax < growing, "высокий налог снижает рост")
	var starving: float = EconomyEngine.growth_rate(50, 100, -5.0, 0.1, 0.7)
	t.check(starving < 0.0, "голод даёт убыль населения")
	var crowded: float = EconomyEngine.growth_rate(50, 50, 5.0, 0.1, 0.7)
	t.check(crowded <= 0.0, "без свободного жилья роста нет")
	return true
