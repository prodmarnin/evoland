extends RefCounted
# Сквозной тест детерминизма: одинаковый seed/тики → одинаковый hash.

class DeterministicSystem:
	extends ISimSystem
	var acc: int = 0
	var events: Array = []

	func system_id() -> StringName:
		return &"det_system"

	func phase() -> int:
		return SimulationPhases.EVOLUTION

	func tick(ctx: ISimulationContext) -> void:
		var roll: int = ctx.rng(&"evolution").next_u64()
		acc = (acc + roll + ctx.micro_tick() + ctx.game_day()) & 0x7FFFFFFF
		if events.size() < 8:
			events.append(ctx.micro_tick())

	func serialize_state() -> Dictionary:
		return {"acc": acc, "events": events}

	func deserialize_state(data: Dictionary) -> bool:
		if not data.has("acc") or not data.has("events"):
			return false
		if typeof(data["acc"]) != TYPE_INT or typeof(data["events"]) != TYPE_ARRAY:
			return false
		acc = data["acc"]
		events = data["events"].duplicate()
		return true

func _run(base_seed: int) -> SimulationRunner:
	var runner := SimulationRunner.new(base_seed)
	runner.register_system(DeterministicSystem.new())
	for i in 100:
		runner.tick_micro()
	runner.advance_days(10)
	return runner

func test_same_seed_same_history(t) -> bool:
	var a := _run(2026)
	var b := _run(2026)
	t.eq(a.state_hash(), b.state_hash(), "одинаковый seed и тики дают одинаковый hash")
	t.eq(a.clock.micro_tick(), 100 + 10 * SimulationClock.MICRO_TICKS_PER_DAY, "тики совпадают")
	return true

func test_different_seed_differs(t) -> bool:
	var a := _run(2026)
	var b := _run(2027)
	t.ne(a.state_hash(), b.state_hash(), "другой seed даёт другой hash")
	return true

func test_restore_continues_identically(t) -> bool:
	var original := _run(555)
	original.tick_micro()
	var snapshot := original.serialize_state()
	for i in 25:
		original.tick_micro()
	original.advance_days(3)
	var restored := SimulationRunner.new(555)
	restored.register_system(DeterministicSystem.new())
	t.eq(restored.deserialize_state(snapshot), true, "снимок восстановлен")
	for i in 25:
		restored.tick_micro()
	restored.advance_days(3)
	t.eq(restored.state_hash(), original.state_hash(), "продолжение после restore совпадает")
	return true
