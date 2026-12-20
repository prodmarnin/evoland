extends RefCounted
# Тесты CommandBus и EventBus.

class Target:
	extends RefCounted
	var value: int = 0
	var applied: Array[int] = []

class SetValueCommand:
	extends ICommand
	var target: Target
	var new_value: int

	func _init(p_target: Target, p_value: int) -> void:
		target = p_target
		new_value = p_value

	func command_type() -> StringName:
		return &"set_value"

	func source() -> StringName:
		return &"test"

	func validate(_ctx: ISimulationContext) -> StringName:
		if new_value < 0:
			return &"negative_value"
		return &""

	func apply(_ctx: ISimulationContext) -> void:
		target.value = new_value
		target.applied.append(new_value)

class Listener:
	extends RefCounted
	var events: Array = []

	func on_event(payload: Dictionary) -> void:
		events.append(payload.get("value", -1))

func test_command_bus_applies_in_order(t) -> bool:
	var bus := CommandBus.new()
	var target := Target.new()
	bus.submit(SetValueCommand.new(target, 10))
	bus.submit(SetValueCommand.new(target, 20))
	t.eq(bus.pending_count(), 2, "две команды в очереди")
	var results := bus.apply_pending(null)
	t.eq(results.size(), 2, "получены два результата")
	t.eq(results[0]["ok"], true, "первая команда ok")
	t.eq(results[1]["ok"], true, "вторая команда ok")
	t.eq(results[0]["type"], &"set_value", "тип команды в результате")
	t.eq(results[0]["source"], &"test", "источник команды в результате")
	t.eq(target.value, 20, "применена последняя команда")
	t.eq(target.applied, [10, 20], "порядок применения сохранён")
	t.eq(bus.pending_count(), 0, "очередь очищена")
	return true

func test_command_bus_rejects_invalid(t) -> bool:
	var bus := CommandBus.new()
	var target := Target.new()
	bus.submit(SetValueCommand.new(target, -5))
	bus.submit(SetValueCommand.new(target, 7))
	var results := bus.apply_pending(null)
	t.eq(results.size(), 2, "два результата")
	t.eq(results[0]["ok"], false, "невалидная команда отклонена")
	t.eq(results[0]["error"], &"negative_value", "код ошибки")
	t.eq(results[1]["ok"], true, "валидная применена")
	t.eq(target.value, 7, "невалидная не изменила цель")
	t.eq(target.applied, [7], "применена только валидная")
	return true

func test_command_bus_ignores_null_and_serializes(t) -> bool:
	var bus := CommandBus.new()
	bus.submit(null)
	t.eq(bus.pending_count(), 0, "null-команда игнорируется")
	bus.submit(SetValueCommand.new(Target.new(), 3))
	var saved := bus.serialize()
	t.eq(saved.size(), 1, "сериализована одна команда")
	t.eq(saved[0]["type"], &"set_value", "тип в сериализации")
	t.eq(bus.deserialize([]), true, "deserialize пустого списка")
	return true

func test_event_bus_delivers_and_unsubscribes(t) -> bool:
	var bus := EventBus.new()
	var a := Listener.new()
	var b := Listener.new()
	bus.subscribe(&"tick", Callable(a, "on_event"))
	bus.subscribe(&"tick", Callable(b, "on_event"))
	bus.publish(&"tick", {"value": 5})
	t.eq(a.events, [5], "первый подписчик получил событие")
	t.eq(b.events, [5], "второй подписчик получил событие")
	bus.unsubscribe(&"tick", Callable(a, "on_event"))
	bus.publish(&"tick", {"value": 6})
	t.eq(a.events, [5], "отписанный не получает события")
	t.eq(b.events, [5, 6], "оставшийся подписчик получил второе событие")
	bus.publish(&"other", {"value": 9})
	t.eq(b.events, [5, 6], "чужой topic не доставляется")
	return true

func test_event_bus_log_and_clear(t) -> bool:
	var bus := EventBus.new()
	var listener := Listener.new()
	bus.subscribe(&"a", Callable(listener, "on_event"))
	bus.publish(&"a", {"value": 1})
	bus.publish(&"b", {"value": 2})
	var entries := bus.log_entries()
	t.eq(entries.size(), 2, "в логе два события")
	t.eq(entries[0]["topic"], &"a", "topic первого")
	t.eq(entries[1]["topic"], &"b", "topic второго")
	t.eq(entries[0]["payload"]["value"], 1, "payload первого")
	bus.clear_log()
	t.eq(bus.log_entries().size(), 0, "лог очищен")
	return true
