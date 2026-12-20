class_name SimulationContext
extends ISimulationContext
# Конкретный контекст симуляции: часы, шины, RNG-потоки и признак макро-тика.
# Передаётся системам через контракт ISimulationContext.

var clock: SimulationClock
var event_bus: EventBus
var command_bus: CommandBus
var base_seed: int = 1

var _rng_streams: Dictionary = {}
var _macro_tick: bool = false


func _init(p_base_seed: int = 1, p_clock: SimulationClock = null, p_command_bus: CommandBus = null, p_event_bus: EventBus = null) -> void:
	base_seed = p_base_seed
	clock = p_clock if p_clock != null else SimulationClock.new()
	command_bus = p_command_bus if p_command_bus != null else CommandBus.new()
	event_bus = p_event_bus if p_event_bus != null else EventBus.new()


func micro_tick() -> int:
	return clock.micro_tick()


func game_day() -> int:
	return clock.day()


func calendar_parts() -> Dictionary:
	return clock.calendar_parts()


func is_macro_tick() -> bool:
	return _macro_tick


func set_macro_tick(flag: bool) -> void:
	_macro_tick = flag


func rng(stream: StringName) -> EvolRng:
	if not _rng_streams.has(stream):
		var stream_seed: int = EvolRng.seed_from_parts([base_seed, str(stream)])
		_rng_streams[stream] = EvolRng.new(stream_seed)
	return _rng_streams[stream]


func emit_event(topic: StringName, payload: Dictionary) -> void:
	event_bus.publish(topic, payload)


func submit_command(command: ICommand) -> void:
	command_bus.submit(command)


func serialize_state() -> Dictionary:
	var streams: Dictionary = {}
	var names: Array = _rng_streams.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b))
	for stream_name in names:
		var generator: EvolRng = _rng_streams[stream_name]
		streams[str(stream_name)] = generator.get_state()
	return {
		"base_seed": base_seed,
		"streams": streams,
		"macro_tick": _macro_tick,
	}


func deserialize_state(data: Dictionary) -> bool:
	if not data.has("base_seed") or not data.has("streams") or not data.has("macro_tick"):
		return false
	if typeof(data["base_seed"]) != TYPE_INT:
		return false
	if typeof(data["streams"]) != TYPE_DICTIONARY or typeof(data["macro_tick"]) != TYPE_BOOL:
		return false
	var raw_streams: Dictionary = data["streams"]
	var restored_streams: Dictionary = {}
	for key in raw_streams.keys():
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		var state_value: Variant = raw_streams[key]
		if typeof(state_value) != TYPE_INT:
			return false
		var generator := EvolRng.new(0)
		generator.set_state(state_value)
		restored_streams[StringName(str(key))] = generator
	base_seed = data["base_seed"]
	_rng_streams = restored_streams
	_macro_tick = data["macro_tick"]
	return true
