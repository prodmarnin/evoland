class_name IWorldQuery
extends RefCounted
# Контракт read-only запросов к миру (макро-слой + при необходимости воксели).

func get_block(_pos: Vector3i) -> int:
	return 0


func get_surface_height(_x: int, _z: int) -> int:
	return 0


func get_biome(_cell: Vector2i) -> StringName:
	return &""


func get_region(_cell: Vector2i) -> Dictionary:
	return {}
