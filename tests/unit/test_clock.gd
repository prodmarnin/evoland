extends RefCounted
# Тесты игровых часов: микро-тики, пауза, скорость времени, сериализация.

func test_constants_and_initial_state(t) -> bool:
	t.eq(SimulationClock.GAME_SECONDS_PER_MICRO_TICK, 3, "секунд на микро-тик")
	t.eq(SimulationClock.MICRO_HZ, 20, "частота микро-тиков")
	t.eq(SimulationClock.MICRO_TICKS_PER_DAY, 28800, "тиков в дне")
	var clock := SimulationClock.new()
	t.eq(clock.micro_tick(), 0, "старт с тика 0")
	t.eq(clock.day(), 0, "старт с дня 0")
	t.eq(clock.paused, false, "не на паузе")
	t.eq(clock.time_scale, 1, "скорость 1×")
	return true

func test_day_and_calendar_advance(t) -> bool:
	var clock := SimulationClock.new()
	clock.advance_micro(28800)
	t.eq(clock.micro_tick(), 28800, "28800 тиков")
	t.eq(clock.day(), 1, "прошёл 1 день")
	var parts := clock.calendar_parts()
	t.eq(parts["year"], 1, "год 1")
	t.eq(parts["month"], 1, "месяц 1")
	t.eq(parts["day"], 2, "день 2")
	clock.advance_days(359)
	var end_parts := clock.calendar_parts()
	t.eq(end_parts["year"], 2, "после 360 дней начался год 2")
	t.eq(end_parts["month"], 1, "месяц 1")
	t.eq(end_parts["day"], 1, "день 1")
	return true

func test_pause_freezes_time(t) -> bool:
	var clock := SimulationClock.new()
	clock.advance_micro(10)
	clock.paused = true
	clock.advance_micro(100)
	clock.advance_days(5)
	t.eq(clock.micro_tick(), 10, "на паузе время не идёт")
	t.eq(clock.real_seconds_to_micro_ticks(1.0), 0, "на паузе реальное время не даёт тиков")
	clock.paused = false
	clock.advance_micro(1)
	t.eq(clock.micro_tick(), 11, "после снятия паузы время идёт")
	return true

func test_time_scale(t) -> bool:
	var clock := SimulationClock.new()
	t.eq(clock.set_time_scale(10), true, "10× допустима")
	t.eq(clock.time_scale, 10, "скорость применена")
	t.eq(clock.set_time_scale(100), true, "100× допустима")
	t.eq(clock.set_time_scale(1000), true, "1000× допустима")
	t.eq(clock.set_time_scale(0), false, "0× отклонена")
	t.eq(clock.set_time_scale(7), false, "7× отклонена")
	t.eq(clock.time_scale, 1000, "невалидная скорость не меняет состояние")
	clock.set_time_scale(1)
	t.eq(clock.real_seconds_to_micro_ticks(1.0), 20, "1×: 1 секунда = 20 тиков")
	t.eq(clock.real_seconds_to_micro_ticks(0.05), 1, "1×: 0.05 секунды = 1 тик")
	t.eq(clock.real_seconds_to_micro_ticks(-1.0), 0, "отрицательное время → 0 тиков")
	clock.set_time_scale(10)
	t.eq(clock.real_seconds_to_micro_ticks(0.05), 10, "10×: 0.05 секунды = 10 тиков")
	clock.set_time_scale(1000)
	t.eq(clock.real_seconds_to_micro_ticks(0.01), 200, "1000×: 0.01 секунды = 200 тиков")
	return true

func test_serialize_deserialize(t) -> bool:
	var clock := SimulationClock.new()
	clock.set_time_scale(100)
	clock.advance_days(3)
	clock.paused = true
	var saved := clock.serialize()
	var restored := SimulationClock.new()
	t.eq(restored.deserialize(saved), true, "deserialize валидного снимка")
	t.eq(restored.micro_tick(), clock.micro_tick(), "тики восстановлены")
	t.eq(restored.time_scale, 100, "скорость восстановлена")
	t.eq(restored.paused, true, "пауза восстановлена")
	return true

func test_deserialize_invalid_is_atomic(t) -> bool:
	var clock := SimulationClock.new()
	clock.advance_micro(5)
	var before := clock.serialize()
	t.eq(clock.deserialize({"micro_ticks": -1, "paused": false, "time_scale": 1}), false, "отрицательные тики отклонены")
	t.eq(clock.deserialize({"micro_ticks": 0, "paused": "нет", "time_scale": 1}), false, "неверный тип paused отклонён")
	t.eq(clock.deserialize({"micro_ticks": 0, "paused": false, "time_scale": 7}), false, "недопустимый time_scale отклонён")
	t.eq(clock.serialize(), before, "состояние не изменилось после ошибок")
	return true
