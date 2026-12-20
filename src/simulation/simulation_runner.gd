class_name SimulationRunner
extends RefCounted
# Детерминированный запуск симуляции:
# - регистрирует ISimSystem и сортирует их по (phase, system_id);
# - применяет команды перед тиком;
# - различает микро-тики и макро-дни;
# - поддерживает pause, serialize/deserialize и state hash.

const STATE_VERSION: int = 1

var clock: SimulationClock
var context: SimulationContext
var command_bus: CommandBus
var event_bus: EventBus
var last_command_results: Array[Dictionary] = []

var _systems: Array[ISimSystem] = []


func _init(base_seed: int = 1) -> void:
	clock = SimulationClock.new()
	command_bus = CommandBus.new()
	event_bus = EventBus.new()
	context = SimulationContext.new(base_seed, clock, command_bus, event_bus)


func register_system(system: ISimSystem) -> StringName:
	if system == null:
		return &"invalid_system"
	var sid: StringName = system.system_id()
	if str(sid).strip_edges() == "":
		return &"invalid_id"
	if system.phase() < 0:
		return &"invalid_phase"
	for existing in _systems:
		if existing.system_id() == sid:
			return &"duplicate_id"
	_systems.append(system)
	_systems.sort_custom(func(a: ISimSystem, b: ISimSystem) -> bool:
		if a.phase() != b.phase():
			return a.phase() < b.phase()
		return str(a.system_id()) < str(b.system_id()))
	return &""


func systems() -> Array[ISimSystem]:
	return _systems.duplicate()


func queue_command(command: ICommand) -> void:
	command_bus.submit(command)


func emit_event(topic: StringName, payload: Dictionary) -> void:
	event_bus.publish(topic, payload)


func tick_micro() -> void:
	if clock.paused:
		return
	context.set_macro_tick(false)
	last_command_results = command_bus.apply_pending(context)
	clock.advance_micro(1)
	_call_systems()


func advance_micro_ticks(count: int) -> void:
	if count <= 0:
		return
	for _i in range(count):
		if clock.paused:
			break
		tick_micro()


func advance_days(days: int) -> void:
	if clock.paused or days <= 0:
		return
	for _i in range(days):
		if clock.paused:
			break
		context.set_macro_tick(true)
		last_command_results = command_bus.apply_pending(context)
		clock.advance_days(1)
		_call_systems()


func _call_systems() -> void:
	for system in _systems.duplicate():
		system.tick(context)


func serialize_state() -> Dictionary:
	var system_states: Dictionary = {}
	for system in _systems:
		system_states[str(system.system_id())] = system.serialize_state()
	return {
		"version": STATE_VERSION,
		"clock": clock.serialize(),
		"context": context.serialize_state(),
		"systems": system_states,
	}


func deserialize_state(data: Dictionary) -> bool:
	if not data.has("version") or typeof(data["version"]) != TYPE_INT or data["version"] != STATE_VERSION:
		return false
	if not data.has("clock") or not data.has("context") or not data.has("systems"):
		return false
	if typeof(data["clock"]) != TYPE_DICTIONARY or typeof(data["context"]) != TYPE_DICTIONARY or typeof(data["systems"]) != TYPE_DICTIONARY:
		return false
	var snapshots: Dictionary = data["systems"]

	# Набор систем в снимке должен точно совпадать с зарегистрированным.
	for system in _systems:
		var sid := str(system.system_id())
		if not snapshots.has(sid) or typeof(snapshots[sid]) != TYPE_DICTIONARY:
			return false
	for key in snapshots.keys():
		var known := false
		for system in _systems:
			if str(system.system_id()) == str(key):
				known = true
				break
		if not known:
			return false

	# Резервная копия для атомарного отката.
	var old_clock := clock.serialize()
	var old_context := context.serialize_state()
	var old_systems: Dictionary = {}
	for system in _systems:
		old_systems[str(system.system_id())] = system.serialize_state()

	if not clock.deserialize(data["clock"]):
		return false
	if not context.deserialize_state(data["context"]):
		clock.deserialize(old_clock)
		context.deserialize_state(old_context)
		return false
	for system in _systems:
		var sid := str(system.system_id())
		if not system.deserialize_state(snapshots[sid]):
			clock.deserialize(old_clock)
			context.deserialize_state(old_context)
			for other in _systems:
				other.deserialize_state(old_systems[str(other.system_id())])
			return false
	return true


func state_hash() -> String:
	return StateHash.hash_value(serialize_state())
