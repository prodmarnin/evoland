extends RefCounted
# Тесты TechnologyRegistry: JSON DAG технологий, доступность, эффекты, валидация.

func test_load_real_technologies(t) -> bool:
	var reg := TechnologyRegistry.new()
	t.eq(reg.load_from_file("res://data/politics/technologies.json"), true, "технологии загружены")
	t.eq(reg.size(), 7, "семь технологий")
	t.eq(reg.validate(), true, "DAG валиден")
	for tech_id in [&"agriculture", &"masonry", &"writing", &"irrigation", &"bronze_working", &"statecraft", &"engineering"]:
		t.check(reg.get_definition(tech_id).is_empty() == false, "есть технология %s" % str(tech_id))
		t.gt(float(reg.get_definition(tech_id).get("cost", 0.0)), 0.0, "стоимость %s > 0" % str(tech_id))
		t.check(str(reg.get_definition(tech_id).get("name", "")) != "", "имя %s задано" % str(tech_id))
	t.eq(reg.is_available(&"agriculture", []), true, "agriculture доступна сразу")
	t.eq(reg.is_available(&"masonry", []), true, "masonry доступна сразу")
	t.eq(reg.is_available(&"writing", []), false, "writing требует agriculture")
	t.eq(reg.is_available(&"writing", [&"agriculture"]), true, "writing открывается после agriculture")
	t.eq(reg.is_available(&"engineering", [&"masonry"]), false, "engineering требует irrigation")
	t.eq(reg.is_available(&"engineering", [&"masonry", &"irrigation"]), true, "engineering доступна")
	t.eq(reg.is_available(&"unknown", []), false, "неизвестная технология недоступна")
	t.eq(reg.prerequisites(&"writing"), [&"agriculture"], "prereq writing")
	t.eq(reg.prerequisites(&"unknown"), [], "prereq неизвестной пуст")
	t.eq(reg.ids().size(), 7, "ids возвращает 7")
	return true

func test_effects_aggregation(t) -> bool:
	var reg := TechnologyRegistry.new()
	reg.load_from_file("res://data/politics/technologies.json")
	var base := reg.effects_for([])
	for key in ["food_mult", "production_mult", "research_mult", "tax_mult", "army_mult"]:
		t.almost_eq(float(base.get(key, 0.0)), 1.0, 0.0001, "базовый %s = 1" % key)
	var agri := reg.effects_for([&"agriculture"])
	t.gt(float(agri["food_mult"]), 1.0, "agriculture повышает food_mult")
	var both := reg.effects_for([&"agriculture", &"irrigation"])
	t.gt(float(both["food_mult"]), float(agri["food_mult"]), "irrigation усиливает food_mult")
	t.gt(float(reg.effects_for([&"masonry"])["production_mult"]), 1.0, "masonry даёт production_mult")
	t.gt(float(reg.effects_for([&"writing"])["research_mult"]), 1.0, "writing даёт research_mult")
	t.gt(float(reg.effects_for([&"statecraft"])["tax_mult"]), 1.0, "statecraft даёт tax_mult")
	t.gt(float(reg.effects_for([&"bronze_working"])["army_mult"]), 1.0, "bronze_working даёт army_mult")
	t.almost_eq(float(reg.effects_for([&"agriculture", &"agriculture"])["food_mult"]), float(agri["food_mult"]), 0.0001, "дубликат не удваивает эффект")
	return true

func test_rejects_broken_data(t) -> bool:
	var reg := TechnologyRegistry.new()
	var cycle := {
		"kind": "technology", "version": 1,
		"definitions": [
			{"id": "a", "name": "A", "cost": 10, "prerequisites": ["b"]},
			{"id": "b", "name": "B", "cost": 10, "prerequisites": ["a"]},
		],
	}
	t.eq(reg.load_from_data(cycle), false, "цикл отклонён")
	t.check(reg.last_error != "", "сообщение об ошибке цикла")
	var missing := {
		"kind": "technology", "version": 1,
		"definitions": [{"id": "a", "name": "A", "cost": 10, "prerequisites": ["missing"]}],
	}
	t.eq(reg.load_from_data(missing), false, "отсутствующий prereq отклонён")
	var bad_cost := {
		"kind": "technology", "version": 1,
		"definitions": [{"id": "a", "name": "A", "cost": 0, "prerequisites": []}],
	}
	t.eq(reg.load_from_data(bad_cost), false, "cost <= 0 отклонён")
	var bad_kind := {"kind": "block", "version": 1, "definitions": []}
	t.eq(reg.load_from_data(bad_kind), false, "неверный kind отклонён")
	var dup := {
		"kind": "technology", "version": 1,
		"definitions": [
			{"id": "a", "name": "A", "cost": 10, "prerequisites": []},
			{"id": "a", "name": "A2", "cost": 10, "prerequisites": []},
		],
	}
	t.eq(reg.load_from_data(dup), false, "дубликат id отклонён")
	var good := {
		"kind": "technology", "version": 1,
		"definitions": [
			{"id": "a", "name": "A", "cost": 10, "prerequisites": [], "effects": {"food_mult": 1.2}},
			{"id": "b", "name": "B", "cost": 20, "prerequisites": ["a"], "effects": {"research_mult": 1.5}},
		],
	}
	t.eq(reg.load_from_data(good), true, "минимальный корректный набор принят")
	t.eq(reg.size(), 2, "после загрузки 2 технологии")
	t.eq(reg.load_from_file("res://missing_tech.json"), false, "отсутствующий файл отклонён")
	return true
