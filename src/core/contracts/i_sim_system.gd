class_name ISimSystem
extends RefCounted
# Система симуляции. Вызывается SimulationRunner в порядке (phase, system_id).

func system_id() -> StringName:
	return &""


func phase() -> int:
	return 0


func tick(_ctx: ISimulationContext) -> void:
	pass


func serialize_state() -> Dictionary:
	return {}


func deserialize_state(_data: Dictionary) -> bool:
	return false
