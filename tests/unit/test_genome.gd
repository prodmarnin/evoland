extends RefCounted
# Тесты Genome: 10 признаков, границы, derived stats, мутации, расстояние, шаблоны видов.

func _sample() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 5.0, "agility": 5.0,
		"senses": 5.0, "camouflage": 3.0, "sociability": 4.0, "fecundity": 5.0, "intellect": 4.0,
	}

func test_traits_and_bounds(t) -> bool:
	t.eq(Genome.TRAIT_IDS.size(), 10, "10 признаков")
	for trait_id in [&"size", &"speed", &"armor", &"endurance", &"agility", &"senses", &"camouflage", &"sociability", &"fecundity", &"intellect"]:
		t.check(Genome.TRAIT_IDS.has(trait_id), "признак %s присутствует" % str(trait_id))
		var b := Genome.bounds(trait_id)
		t.check(b.x < b.y, "границы %s корректны" % str(trait_id))
	t.almost_eq(Genome.normalized(&"intellect", 0.0), 0.0, 0.0001, "normalized min")
	t.almost_eq(Genome.normalized(&"intellect", 10.0), 1.0, 0.0001, "normalized max")
	t.almost_eq(Genome.normalized(&"intellect", 15.0), 1.0, 0.0001, "normalized clamp сверху")
	return true

func test_clamp_and_validate(t) -> bool:
	var g := _sample()
	g["size"] = 99.0
	g["intellect"] = -5.0
	var clamped := Genome.clamp_genome(g)
	t.almost_eq(clamped["size"], 10.0, 0.0001, "size зажат в максимум")
	t.almost_eq(clamped["intellect"], 0.0, 0.0001, "intellect зажат в минимум")
	t.eq(Genome.validate(_sample()), true, "валидный геном")
	t.eq(Genome.validate(clamped), true, "clamped геном валиден")
	var bad := _sample()
	bad.erase("speed")
	t.eq(Genome.validate(bad), false, "отсутствует признак")
	var bad2 := _sample()
	bad2["size"] = 100.0
	t.eq(Genome.validate(bad2), false, "вне границ")
	return true

func test_derived_stats(t) -> bool:
	var base := Genome.derived_stats(_sample())
	for key in ["health", "damage", "mobility", "perception", "stealth", "upkeep", "sapience_potential"]:
		t.check(base.has(key), "derived содержит %s" % key)
	var armored := _sample()
	armored["armor"] = 9.0
	t.gt(Genome.derived_stats(armored)["health"], base["health"], "броня повышает здоровье")
	var big := _sample()
	big["size"] = 9.0
	t.gt(Genome.derived_stats(big)["health"], base["health"], "размер повышает здоровье")
	t.gt(Genome.derived_stats(big)["damage"], base["damage"], "размер повышает урон")
	var smart := _sample()
	smart["intellect"] = 10.0
	smart["senses"] = 10.0
	smart["sociability"] = 10.0
	t.gt(Genome.derived_stats(smart)["sapience_potential"], base["sapience_potential"], "интеллект/чувства/социум повышают sapience")
	var pot: float = float(Genome.derived_stats(smart)["sapience_potential"])
	t.check(pot >= 0.0 and pot <= 1.0, "sapience_potential в [0,1]")
	return true

func test_mutation_and_distance(t) -> bool:
	var base := _sample()
	var a := Genome.mutate(base, EvolRng.new(42), 1.0, 0.05)
	var b := Genome.mutate(base, EvolRng.new(42), 1.0, 0.05)
	t.eq(a, b, "мутация детерминирована")
	t.eq(Genome.mutate(base, EvolRng.new(1), 0.0, 0.05), base, "rate=0 не меняет геном")
	t.eq(Genome.validate(a), true, "мутированный геном в границах")
	t.ne(a, base, "rate=1 меняет геном")
	t.almost_eq(Genome.distance(base, base), 0.0, 0.0001, "distance до себя = 0")
	var other := _sample()
	other["size"] = 10.0
	t.gt(Genome.distance(base, other), 0.0, "distance различает геномы")
	t.almost_eq(Genome.distance(base, other), Genome.distance(other, base), 0.0001, "distance симметрична")
	return true

func test_load_species_templates(t) -> bool:
	var templates := Genome.load_species_templates("res://data/evolution/species.json")
	t.eq(templates.size(), 3, "три стартовых вида")
	var roles := {}
	var ids := {}
	for template in templates:
		ids[str(template["id"])] = true
		roles[str(template["role"])] = true
		t.eq(Genome.validate(template["genome"]), true, "геном шаблона %s валиден" % str(template["id"]))
		t.check(str(template["name"]).strip_edges() != "", "имя шаблона задано")
	t.eq(ids.size(), 3, "id уникальны")
	t.check(roles.has("grazer") and roles.has("scavenger") and roles.has("predator"), "роли grazer/scavenger/predator")
	t.eq(Genome.load_species_templates("res://missing_species.json").is_empty(), true, "отсутствующий файл -> пусто")
	return true
