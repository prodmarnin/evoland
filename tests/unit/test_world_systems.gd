extends RefCounted
# Тесты визуальных/звуковых систем: виды фауны от генома, эпохи построек,
# аудио-шины и профили погодных эффектов.

func _genome(size_f: float, speed_f: float, armor_f: float) -> Dictionary:
	return {
		"size": size_f, "speed": speed_f, "armor": armor_f, "endurance": 5.0, "agility": 5.0,
		"senses": 5.0, "camouflage": 5.0, "sociability": 5.0, "fecundity": 5.0, "intellect": 5.0,
	}


func test_fauna_species_selection(t) -> bool:
	var valid: Dictionary = {}
	for species in FaunaView.SPECIES_CATALOG:
		valid[species] = true
	var seen_predator: Dictionary = {}
	var seen_grazer: Dictionary = {}
	for seed_i in range(20):
		var pred: StringName = FaunaView.pick_species("predator", _genome(7.0, 8.0, 6.0), seed_i)
		t.check(valid.has(pred), "хищник %s из каталога" % str(pred))
		seen_predator[pred] = true
		var graz: StringName = FaunaView.pick_species("grazer", _genome(9.0, 3.0, 5.0), seed_i)
		t.check(valid.has(graz), "травоядное %s из каталога" % str(graz))
		seen_grazer[graz] = true
	t.eq(FaunaView.pick_species("grazer", _genome(0.1, 5.0, 2.0), 1), &"rabbit", "малый размер — заяц")
	t.eq(FaunaView.pick_species("scavenger", _genome(9.0, 4.0, 5.0), 1), &"bear", "крупный падальщик — медведь")
	t.gt(seen_predator.size(), 0, "хищники подобраны")
	t.gt(seen_grazer.size(), 0, "травоядные подобраны")
	return true


func test_settlement_eras(t) -> bool:
	t.eq(SettlementView.era_for({"tech_unlocked": []}, 30), 0, "малое поселение — примитив")
	t.eq(SettlementView.era_for({"tech_unlocked": ["a", "b"]}, 80), 1, "дерево/камень при 2 технологиях")
	t.eq(SettlementView.era_for({"tech_unlocked": ["a", "b", "c", "d", "e"]}, 60), 2, "5 технологий — город")
	t.eq(SettlementView.era_for({}, 170), 2, "большое население — город")
	return true


func test_audio_buses(t) -> bool:
	AudioDirector.ensure_buses()
	for bus_name in AudioDirector.BUSES:
		t.check(AudioServer.get_bus_index(bus_name) >= 0, "шина %s создана" % bus_name)
	t.check(AudioDirector.SFX_PATHS.has(&"thunder"), "звук грома в каталоге SFX")
	t.check(AudioDirector.LOOP_PATHS.has(&"rain"), "петля дождя в каталоге")
	t.check(AudioDirector.SFX_PATHS.size() >= 20, "каталог SFX расширен")
	return true


func test_weather_fx_setup(t) -> bool:
	var fx := WeatherFX.new()
	fx.setup(0.5)
	t.check(fx.rain != null, "дождь создан")
	t.check(fx.snow != null, "снег создан")
	t.check(fx.leaves != null, "листья созданы")
	t.check(fx.fireflies != null, "светлячки созданы")
	t.gt(fx.rain.amount, 0, "частицы дождя масштабированы")
	fx.free()
	return true
