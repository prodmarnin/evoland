class_name ISimulationContext
extends RefCounted
# Контракт контекста симуляции, доступного системам и командам.
# Конкретная реализация — SimulationContext (src/simulation/).

func micro_tick() -> int:
	return 0


func game_day() -> int:
	return 0


func calendar_parts() -> Dictionary:
	return {}


func is_macro_tick() -> bool:
	return false


func rng(_stream: StringName) -> EvolRng:
	return null


func emit_event(_topic: StringName, _payload: Dictionary) -> void:
	pass


func submit_command(_command: ICommand) -> void:
	pass
