extends RefCounted
# Тесты времени суток: полночь/восход/полдень/закат, daylight, ночь, формат.

func test_day_fraction(t) -> bool:
	t.almost_eq(TimeOfDay.fraction_of_day(0), 0.0, 0.0001, "тик 0 = полночь")
	t.almost_eq(TimeOfDay.fraction_of_day(SimulationClock.MICRO_TICKS_PER_DAY / 2), 0.5, 0.0001, "полдня")
	t.almost_eq(TimeOfDay.fraction_of_day(SimulationClock.MICRO_TICKS_PER_DAY + SimulationClock.MICRO_TICKS_PER_DAY / 4), 0.25, 0.0001, "следующий день 06:00")
	t.almost_eq(TimeOfDay.fraction_of_day(-1), 1.0 - 1.0 / 28800.0, 0.0001, "отрицательный тик заворачивается")
	return true

func test_sun_elevation(t) -> bool:
	t.almost_eq(TimeOfDay.sun_elevation_deg(0.0), -70.0, 0.001, "полночь: солнце под горизонтом")
	t.almost_eq(TimeOfDay.sun_elevation_deg(0.25), 0.0, 0.001, "восход 06:00")
	t.almost_eq(TimeOfDay.sun_elevation_deg(0.5), 70.0, 0.001, "полдень")
	t.almost_eq(TimeOfDay.sun_elevation_deg(0.75), 0.0, 0.001, "закат 18:00")
	t.check(TimeOfDay.sun_elevation_deg(0.1) < 0.0, "ночью отрицательна")
	t.check(TimeOfDay.sun_elevation_deg(0.4) > 0.0, "днём положительна")
	return true

func test_daylight_and_night(t) -> bool:
	t.almost_eq(TimeOfDay.daylight_factor(0.0), 0.0, 0.0001, "полночь: 0")
	t.almost_eq(TimeOfDay.daylight_factor(0.25), 0.0, 0.0001, "восход: 0")
	t.almost_eq(TimeOfDay.daylight_factor(0.5), 1.0, 0.0001, "полдень: 1")
	t.almost_eq(TimeOfDay.daylight_factor(0.75), 0.0, 0.0001, "закат: 0")
	t.eq(TimeOfDay.is_night(0.0), true, "полночь — ночь")
	t.eq(TimeOfDay.is_night(0.5), false, "полдень — не ночь")
	t.eq(TimeOfDay.is_night(0.1), true, "01:00 — ночь")
	t.eq(TimeOfDay.is_night(0.4), false, "09:36 — день")
	return true

func test_clock_text(t) -> bool:
	t.eq(TimeOfDay.clock_text(0.0), "00:00", "00:00")
	t.eq(TimeOfDay.clock_text(0.25), "06:00", "06:00")
	t.eq(TimeOfDay.clock_text(0.5), "12:00", "12:00")
	t.eq(TimeOfDay.clock_text(0.75), "18:00", "18:00")
	t.eq(TimeOfDay.clock_text(23.0 / 24.0 + 59.0 / 1440.0), "23:59", "23:59")
	return true
