class_name IVoxelMutator
extends RefCounted
# Контракт изменения блоков/чанков. Мутации идут через очередь команд воксельного слоя.

func submit_edit(_edit: Dictionary) -> StringName:
	return &"not_implemented"


func is_loaded(_chunk_coord: Vector3i) -> bool:
	return false
