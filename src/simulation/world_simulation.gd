class_name WorldSimulation
extends RefCounted
# Макро-оркестратор EVOLAND: месячный тик «эволюция → цивилизация → AI».
# Используется headless-тестами/бенчмарками и GameRoot как единый владелец
# состояния эволюции и цивилизации.

var world_seed: int = 1
var macro: MacroWorld = null
var evolution: EvolutionEngine = null
var civilization: CivilizationEngine = null
var tech: TechnologyRegistry = null


func _init(p_world_seed: int = 1, p_macro: MacroWorld = null, initialize: bool = true) -> void:
	world_seed = p_world_seed
	macro = p_macro if p_macro != null else MacroWorld.new(p_world_seed)
	tech = TechnologyRegistry.new()
	tech.load_from_file()
	if initialize:
		evolution = EvolutionEngine.new(world_seed, macro)
		civilization = CivilizationEngine.new(world_seed, macro, tech)
	else:
		evolution = null
		civilization = null


func tick_month() -> void:
	if evolution == null or civilization == null:
		return
	evolution.tick_month()
	civilization.tick_month(evolution.sapient_populations())
	_run_ai()


func _run_ai() -> void:
	for raw_sid in civilization.state_order.duplicate():
		var sid: StringName = raw_sid
		if not civilization.states.has(sid):
			continue
		if not bool(civilization.states[sid]["ai_controlled"]):
			continue
		var view: Dictionary = civilization.state_view(sid)
		var others: Array = []
		for other_id in civilization.state_order:
			if other_id != sid:
				others.append(civilization.state_view(other_id))
		var actions: Array = StateAI.decide(view, others)
		for action in actions:
			civilization.apply_action(sid, action)


func state_hash() -> String:
	if evolution == null or civilization == null:
		return ""
	return StateHash.hash_value([evolution.state_hash(), civilization.state_hash()])
