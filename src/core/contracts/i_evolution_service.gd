class_name IEvolutionService
extends RefCounted
# Контракт эволюционного движка: виды, популяции, отбор, материализация.

func species_snapshot() -> Array:
	return []


func population_at(_cell: Vector2i, _species_id: StringName) -> int:
	return 0


func apply_monthly_selection(_cell: Vector2i, _rng: EvolRng) -> void:
	pass


func materialize_local(_cell: Vector2i, _budget: int) -> Array:
	return []
