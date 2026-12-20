extends RefCounted
# Тесты SimulationRunner: порядок фаз, команды, пауза, сериализация, RNG.

class RecordingSystem:
	extends ISimSystem
	var id: StringName
	var phase_value: int
	var order_log: Array
	var counter: int = 0
	var macro_ticks: int = 0
	var last_value_seen: int = -1
	var target: Target
	var fail_deserialize: bool = false

	func _init(p_id: StringName, p_phase: int, p_log: Array = [], p_target: Target = null) -> void:
		id = p_id
		phase_value = p_phase
		order_log = p_log
		target = p_target

	func system_id() -> StringName:
		return id

	func phase() -> int:
		return phase_value

	func tick(ctx: ISimulationContext) -> void:
		counter += 1
		if ctx.is_macro_tick():
			macro_ticks += 1
		if target != null:
			last_value_seen = target.value
		if order_log != null:
			order_log.append(str(id))

	func serialize_state() -> Dictionary:
		return {
			"counter": counter,
			"macro_ticks": macro_ticks,
			"last_value_seen": last_value_seen,
		}

	func deserialize_state(data: Dictionary) -> bool:
		if fail_deserialize:
			return false
		if not data.has("counter") or not data.has("macro_ticks") or not data.has("last_value_seen"):
			return false
		if typeof(data["counter"]) != TYPE_INT or typeof(data["macro_ticks"]) != TYPE_INT or typeof(data["last_value_seen"]) != TYPE_INT:
			return false
		counter = data["counter"]
		macro_ticks = data["macro_ticks"]
		last_value_seen = data["last_value_seen"]
		return true

class Target:
	extends RefCounted
	var value: int = 0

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

class RngSystem:
	extends ISimSystem
	var last_roll: int = 0
	var calls: int = 0

	func system_id() -> StringName:
		return &"rng_system"

	func phase() -> int:
		return SimulationPhases.EVOLUTION

	func tick(ctx: ISimulationContext) -> void:
		last_roll = ctx.rng(&"evolution").next_u64()
		calls += 1

	func serialize_state() -> Dictionary:
		return {"last_roll": last_roll, "calls": calls}

	func deserialize_state(data: Dictionary) -> bool:
		if not data.has("last_roll") or not data.has("calls"):
			return false
		if typeof(data["last_roll"]) != TYPE_INT or typeof(data["calls"]) != TYPE_INT:
			return false
		last_roll = data["last_roll"]
		calls = data["calls"]
		return true

func test_phases_constants(t) -> bool:
	t.eq(SimulationPhases.COMMANDS, 0, "COMMANDS")
	t.eq(SimulationPhases.CLIMATE, 10, "CLIMATE")
	t.eq(SimulationPhases.EVOLUTION, 20, "EVOLUTION")
	t.eq(SimulationPhases.CIVILIZATION, 30, "CIVILIZATION")
	t.eq(SimulationPhases.ECONOMY, 40, "ECONOMY")
	t.eq(SimulationPhases.TECHNOLOGY, 50, "TECHNOLOGY")
	t.eq(SimulationPhases.POLITICS, 60, "POLITICS")
	t.eq(SimulationPhases.MILITARY, 70, "MILITARY")
	t.eq(SimulationPhases.CHARACTER, 80, "CHARACTER")
	return true

func test_systems_sorted_by_phase_then_id(t) -> bool:
	var runner := SimulationRunner.new(1)
	var log: Array = []
	t.eq(runner.register_system(RecordingSystem.new(&"b", SimulationPhases.EVOLUTION, log)), &"", "регистрация b")
	t.eq(runner.register_system(RecordingSystem.new(&"z", SimulationPhases.CLIMATE, log)), &"", "регистрация z")
	t.eq(runner.register_system(RecordingSystem.new(&"a", SimulationPhases.CLIMATE, log)), &"", "регистрация a")
	t.eq(runner.register_system(RecordingSystem.new(&"a", SimulationPhases.ECONOMY, log)), &"duplicate_id", "дубликат id")
	t.eq(runner.register_system(RecordingSystem.new(&"neg", -1, log)), &"invalid_phase", "отрицательная фаза")
	t.eq(runner.register_system(RecordingSystem.new(&"", 10, log)), &"invalid_id", "пустой id")
	runner.tick_micro()
	t.eq(log, ["a", "z", "b"], "порядок (phase, id)")
	return true

func test_command_applied_before_system_tick(t) -> bool:
	var runner := SimulationRunner.new(1)
	var target := Target.new()
	var log: Array = []
	var system := RecordingSystem.new(&"observer", SimulationPhases.CHARACTER, log, target)
	runner.register_system(system)
	runner.queue_command(SetValueCommand.new(target, 7))
	runner.tick_micro()
	t.eq(target.value, 7, "команда применена")
	t.eq(system.last_value_seen, 7, "система увидела новое значение в том же тике")
	t.eq(runner.command_bus.pending_count(), 0, "очередь опустошена")
	t.eq(runner.last_command_results.size(), 1, "результат команды доступен")
	t.eq(runner.last_command_results[0]["ok"], true, "команда ok")
	return true

func test_pause_preserves_commands_and_time(t) -> bool:
	var runner := SimulationRunner.new(1)
	var target := Target.new()
	var system := RecordingSystem.new(&"observer", SimulationPhases.CHARACTER, [], target)
	runner.register_system(system)
	runner.clock.paused = true
	runner.queue_command(SetValueCommand.new(target, 3))
	runner.tick_micro()
	runner.advance_micro_ticks(5)
	runner.advance_days(2)
	t.eq(system.counter, 0, "система не тикала на паузе")
	t.eq(runner.clock.micro_tick(), 0, "тики не шли")
	t.eq(runner.clock.day(), 0, "дни не шли")
	t.eq(runner.command_bus.pending_count(), 1, "команда сохранена в очереди")
	runner.clock.paused = false
	runner.tick_micro()
	t.eq(system.counter, 1, "после снятия паузы тик прошёл")
	t.eq(target.value, 3, "команда применилась после снятия паузы")
	t.eq(runner.command_bus.pending_count(), 0, "очередь опустошена")
	return true

func test_advance_days_macro(t) -> bool:
	var runner := SimulationRunner.new(1)
	var log: Array = []
	var system := RecordingSystem.new(&"biology", SimulationPhases.EVOLUTION, log)
	runner.register_system(system)
	runner.advance_days(3)
	t.eq(system.counter, 3, "3 макро-дня — 3 вызова")
	t.eq(system.macro_ticks, 3, "все вызовы макро")
	t.eq(runner.clock.day(), 3, "прошло 3 дня")
	t.eq(runner.context.is_macro_tick(), true, "флаг макро после advance_days")
	runner.tick_micro()
	t.eq(runner.context.is_macro_tick(), false, "микро-тик сбрасывает флаг макро")
	t.eq(system.counter, 4, "добавился микро-тик")
	return true

func test_serialize_roundtrip_and_hash(t) -> bool:
	var runner := SimulationRunner.new(42)
	runner.register_system(RecordingSystem.new(&"a", SimulationPhases.CLIMATE))
	runner.register_system(RecordingSystem.new(&"b", SimulationPhases.EVOLUTION))
	runner.tick_micro()
	runner.tick_micro()
	runner.advance_days(2)
	var h1 := runner.state_hash()
	var snapshot := runner.serialize_state()
	t.eq(snapshot["version"], 1, "версия снимка")
	t.eq(snapshot.has("clock"), true, "есть clock")
	t.eq(snapshot.has("systems"), true, "есть systems")
	var restored := SimulationRunner.new(42)
	restored.register_system(RecordingSystem.new(&"b", SimulationPhases.EVOLUTION))
	restored.register_system(RecordingSystem.new(&"a", SimulationPhases.CLIMATE))
	t.eq(restored.deserialize_state(snapshot), true, "deserialize успешен")
	t.eq(restored.state_hash(), h1, "hash совпал после restore")
	runner.tick_micro()
	restored.tick_micro()
	t.eq(restored.state_hash(), runner.state_hash(), "продолжение после restore совпадает")
	return true

func test_deserialize_rejects_invalid_atomically(t) -> bool:
	var runner := SimulationRunner.new(7)
	runner.register_system(RecordingSystem.new(&"a", SimulationPhases.CLIMATE))
	runner.register_system(RecordingSystem.new(&"b", SimulationPhases.EVOLUTION))
	runner.tick_micro()
	runner.advance_days(1)
	var before_hash := runner.state_hash()
	var before_snapshot := runner.serialize_state()

	var bad_version: Dictionary = before_snapshot.duplicate(true)
	bad_version["version"] = 99
	t.eq(runner.deserialize_state(bad_version), false, "неверная версия отклонена")

	var missing: Dictionary = before_snapshot.duplicate(true)
	missing["systems"].erase("b")
	t.eq(runner.deserialize_state(missing), false, "отсутствующая система отклонена")

	var unknown: Dictionary = before_snapshot.duplicate(true)
	unknown["systems"]["ghost"] = {"counter": 0}
	t.eq(runner.deserialize_state(unknown), false, "неизвестная система отклонена")

	var corrupt_system: Dictionary = before_snapshot.duplicate(true)
	corrupt_system["systems"]["b"]["counter"] = "не число"
	t.eq(runner.deserialize_state(corrupt_system), false, "битые данные системы отклонены")

	var corrupt_clock: Dictionary = before_snapshot.duplicate(true)
	corrupt_clock["clock"]["micro_ticks"] = -5
	t.eq(runner.deserialize_state(corrupt_clock), false, "битые часы отклонены")

	t.eq(runner.state_hash(), before_hash, "состояние не изменилось после серии ошибок")
	return true

func test_rng_streams_and_restore(t) -> bool:
	var r1 := SimulationRunner.new(123)
	var s1 := RngSystem.new()
	r1.register_system(s1)
	r1.tick_micro()
	r1.tick_micro()
	var r2 := SimulationRunner.new(123)
	var s2 := RngSystem.new()
	r2.register_system(s2)
	r2.tick_micro()
	r2.tick_micro()
	t.eq(s1.last_roll, s2.last_roll, "одинаковый seed — одинаковый поток")
	t.eq(r1.state_hash(), r2.state_hash(), "hash совпадает")
	var r3 := SimulationRunner.new(124)
	var s3 := RngSystem.new()
	r3.register_system(s3)
	r3.tick_micro()
	r3.tick_micro()
	t.ne(s1.last_roll, s3.last_roll, "другой seed — другой поток")
	var snap := r1.serialize_state()
	var restored := SimulationRunner.new(999)
	var s4 := RngSystem.new()
	restored.register_system(s4)
	t.eq(restored.deserialize_state(snap), true, "restore с другим стартовым seed")
	r1.tick_micro()
	restored.tick_micro()
	t.eq(restored.state_hash(), r1.state_hash(), "RNG-поток восстановлен и продолжает совпадать")
	return true
