class_name ICommand
extends RefCounted
# Команда — единственный способ инициировать изменение состояния мира.
# Валидируется и применяется в фиксированном порядке фаз через CommandBus.

func command_type() -> StringName:
	return &""


func source() -> StringName:
	return &""


func validate(_ctx: ISimulationContext) -> StringName:
	return &""


func apply(_ctx: ISimulationContext) -> void:
	pass
