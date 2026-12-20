extends RefCounted
# Проверяет наличие ключевых контрактов M0 и их базовых методов.

func _has_all_methods(t, obj: Object, names: Array, label: String) -> bool:
	var ok := true
	for method_name in names:
		if not obj.has_method(method_name):
			t.fail("%s: отсутствует метод %s" % [label, str(method_name)])
			ok = false
	if ok:
		t.check(true, "%s: методы на месте" % label)
	return ok

func test_contracts_are_refcounted(t) -> bool:
	var classes: Array = [ICommand, ISimulationContext, ISimSystem, IWorldQuery, IVoxelMutator, IEvolutionService, ISaveable]
	for cls in classes:
		var obj: Variant = cls.new()
		t.check(obj is RefCounted, "контракт наследует RefCounted")
	return true

func test_i_command_methods(t) -> bool:
	var obj := ICommand.new()
	return _has_all_methods(t, obj, ["command_type", "source", "validate", "apply"], "ICommand")

func test_i_simulation_context_methods(t) -> bool:
	var obj := ISimulationContext.new()
	return _has_all_methods(t, obj, ["micro_tick", "game_day", "calendar_parts", "is_macro_tick", "rng", "emit_event", "submit_command"], "ISimulationContext")

func test_i_sim_system_methods(t) -> bool:
	var obj := ISimSystem.new()
	return _has_all_methods(t, obj, ["system_id", "phase", "tick", "serialize_state", "deserialize_state"], "ISimSystem")

func test_domain_contracts_methods(t) -> bool:
	var ok := true
	ok = _has_all_methods(t, IWorldQuery.new(), ["get_block", "get_surface_height", "get_biome", "get_region"], "IWorldQuery") and ok
	ok = _has_all_methods(t, IVoxelMutator.new(), ["submit_edit", "is_loaded"], "IVoxelMutator") and ok
	ok = _has_all_methods(t, IEvolutionService.new(), ["species_snapshot", "population_at", "apply_monthly_selection", "materialize_local"], "IEvolutionService") and ok
	ok = _has_all_methods(t, ISaveable.new(), ["save_key", "save_version", "serialize_state", "deserialize_state"], "ISaveable") and ok
	return ok
