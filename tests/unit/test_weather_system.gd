extends RefCounted
# Тесты сезонов и детерминированной погоды.

func test_seasons(t) -> bool:
	t.eq(WeatherSystem.season_index_for_day(0), 0, "день 0 — весна")
	t.eq(WeatherSystem.season_index_for_day(89), 0, "день 89 — весна")
	t.eq(WeatherSystem.season_index_for_day(90), 1, "день 90 — лето")
	t.eq(WeatherSystem.season_index_for_day(179), 1, "день 179 — лето")
	t.eq(WeatherSystem.season_index_for_day(180), 2, "день 180 — осень")
	t.eq(WeatherSystem.season_index_for_day(270), 3, "день 270 — зима")
	t.eq(WeatherSystem.season_index_for_day(359), 3, "день 359 — зима")
	t.eq(WeatherSystem.season_index_for_day(360), 0, "день 360 — снова весна")
	t.eq(WeatherSystem.season_index_for_day(-1), 3, "день -1 заворачивается в зиму")
	t.eq(WeatherSystem.season_name_for_day(90), &"summer", "имя сезона")
	t.eq(WeatherSystem.season_name_for_day(180), &"autumn", "имя осени")
	return true

func test_temperature_offsets(t) -> bool:
	var spring := WeatherSystem.season_temperature_offset(0)
	var summer := WeatherSystem.season_temperature_offset(1)
	var autumn := WeatherSystem.season_temperature_offset(2)
	var winter := WeatherSystem.season_temperature_offset(3)
	t.gt(summer, spring, "лето теплее весны")
	t.gt(spring, winter, "весна теплее зимы")
	t.gt(autumn, winter, "осень теплее зимы")
	t.gt(summer, autumn, "лето теплее осени")
	return true

func test_weather_determinism_and_fields(t) -> bool:
	var macro := MacroWorld.new(2026)
	var cell := Vector2i(32, 32)
	var a := WeatherSystem.weather_at(77, 123, cell, macro)
	var b := WeatherSystem.weather_at(77, 123, cell, macro)
	t.eq(a, b, "погода детерминирована")
	for key in ["kind", "temperature", "precipitation", "wind"]:
		t.check(a.has(key), "weather содержит %s" % key)
	t.check(a["kind"] in [&"clear", &"rain", &"storm", &"snow"], "допустимый вид погоды")
	t.check(float(a["temperature"]) >= 0.0 and float(a["temperature"]) <= 1.0, "температура в [0,1]")
	t.check(float(a["precipitation"]) >= 0.0 and float(a["precipitation"]) <= 1.0, "осадки в [0,1]")
	t.check(float(a["wind"]) >= 0.0 and float(a["wind"]) <= 1.0, "ветер в [0,1]")
	var c := WeatherSystem.weather_at(78, 123, cell, macro)
	t.ne(a["kind"] + str(a["temperature"]), c["kind"] + str(c["temperature"]), "другой seed меняет погоду")
	return true

func test_weather_variability_and_snow_rule(t) -> bool:
	var macro := MacroWorld.new(2026)
	var cell := Vector2i(32, 32)
	var kinds := {}
	for day in range(0, 60):
		var w := WeatherSystem.weather_at(2026, day, cell, macro)
		kinds[str(w["kind"])] = true
		if w["kind"] == &"snow":
			t.check(float(w["temperature"]) < 0.28, "снег только при холоде")
	t.gt(kinds.size(), 1, "за 60 дней бывает разная погода")
	# Ищем холодную клетку и проверяем, что снег достижим.
	var coldest := Vector2i(32, 0)
	var min_temp := 2.0
	for idx in range(macro.cell_count()):
		var temp := macro.temperature[idx]
		if temp < min_temp:
			min_temp = temp
			coldest = Vector2i(idx % macro.grid_width, idx / macro.grid_width)
	var snow_seen := false
	for day in range(0, 120):
		var w := WeatherSystem.weather_at(2026, day, coldest, macro)
		if w["kind"] == &"snow":
			snow_seen = true
			t.check(float(w["temperature"]) < 0.28, "снег в холодной клетке логичен")
			break
	t.check(snow_seen, "в холодной клетке достижим снег")
	return true

func test_weather_name(t) -> bool:
	t.eq(WeatherSystem.weather_name(&"clear"), "ясно", "ясно")
	t.eq(WeatherSystem.weather_name(&"rain"), "дождь", "дождь")
	t.eq(WeatherSystem.weather_name(&"storm"), "гроза", "гроза")
	t.eq(WeatherSystem.weather_name(&"snow"), "снег", "снег")
	return true
