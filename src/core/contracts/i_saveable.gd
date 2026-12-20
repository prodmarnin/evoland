class_name ISaveable
extends RefCounted
# Контракт сериализуемого состояния. Сохранение/восстановление — через SaveManager.

func save_key() -> StringName:
	return &""


func save_version() -> int:
	return 1


func serialize_state() -> Dictionary:
	return {}


func deserialize_state(_data: Dictionary, _version: int) -> bool:
	return false
