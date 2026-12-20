extends RefCounted
# Тесты календаря мира EVOLAND: 12 месяцев × 30 дней, 4 сезона × 90 дней.

func test_constants(t) -> bool:
	t.eq(GameCalendar.DAYS_PER_MONTH, 30, "дней в месяце")
	t.eq(GameCalendar.MONTHS_PER_YEAR, 12, "месяцев в году")
	t.eq(GameCalendar.DAYS_PER_YEAR, 360, "дней в году")
	t.eq(GameCalendar.DAYS_PER_SEASON, 90, "дней в сезоне")
	return true

func test_boundaries(t) -> bool:
	var p0 := GameCalendar.parts_from_day(0)
	t.eq(p0["year"], 1, "день 0: год")
	t.eq(p0["month"], 1, "день 0: месяц")
	t.eq(p0["day"], 1, "день 0: день")
	t.eq(p0["day_of_year"], 1, "день 0: день года")
	t.eq(p0["season"], 0, "день 0: сезон")
	t.eq(p0["season_name"], &"spring", "день 0: имя сезона")

	var p89 := GameCalendar.parts_from_day(89)
	t.eq(p89["month"], 3, "день 89: месяц")
	t.eq(p89["day"], 30, "день 89: день")
	t.eq(p89["season_name"], &"spring", "день 89: ещё весна")

	var p90 := GameCalendar.parts_from_day(90)
	t.eq(p90["month"], 4, "день 90: месяц")
	t.eq(p90["day"], 1, "день 90: день")
	t.eq(p90["season_name"], &"summer", "день 90: лето")

	var p179 := GameCalendar.parts_from_day(179)
	t.eq(p179["month"], 6, "день 179: месяц")
	t.eq(p179["day"], 30, "день 179: день")
	t.eq(p179["season_name"], &"summer", "день 179: ещё лето")

	var p180 := GameCalendar.parts_from_day(180)
	t.eq(p180["season_name"], &"autumn", "день 180: осень")

	var p270 := GameCalendar.parts_from_day(270)
	t.eq(p270["season_name"], &"winter", "день 270: зима")

	var p359 := GameCalendar.parts_from_day(359)
	t.eq(p359["month"], 12, "день 359: месяц")
	t.eq(p359["day"], 30, "день 359: день")
	t.eq(p359["season_name"], &"winter", "день 359: зима")

	var p360 := GameCalendar.parts_from_day(360)
	t.eq(p360["year"], 2, "день 360: следующий год")
	t.eq(p360["month"], 1, "день 360: месяц")
	t.eq(p360["day"], 1, "день 360: день")
	t.eq(p360["season_name"], &"spring", "день 360: весна")
	return true

func test_roundtrip(t) -> bool:
	for day in range(0, 5000):
		var p := GameCalendar.parts_from_day(day)
		var back := GameCalendar.day_from_parts(p["year"], p["month"], p["day"])
		if back != day:
			t.fail("roundtrip сломан на дне %d (получили %d)" % [day, back])
			return false
	t.eq(true, true, "roundtrip 0..4999")
	return true

func test_invalid_parts(t) -> bool:
	t.eq(GameCalendar.day_from_parts(0, 1, 1), -1, "год 0 невалиден")
	t.eq(GameCalendar.day_from_parts(1, 0, 1), -1, "месяц 0 невалиден")
	t.eq(GameCalendar.day_from_parts(1, 13, 1), -1, "месяц 13 невалиден")
	t.eq(GameCalendar.day_from_parts(1, 1, 0), -1, "день 0 невалиден")
	t.eq(GameCalendar.day_from_parts(1, 1, 31), -1, "день 31 невалиден")
	return true

func test_negative_day(t) -> bool:
	t.eq(GameCalendar.parts_from_day(-1), {}, "отрицательный день → пустой словарь")
	t.eq(GameCalendar.season_for_day(-1), &"", "сезон отрицательного дня пуст")
	t.eq(GameCalendar.season_for_day(0), &"spring", "season_for_day(0)")
	t.eq(GameCalendar.season_for_day(270), &"winter", "season_for_day(270)")
	return true
