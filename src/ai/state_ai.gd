class_name StateAI
extends RefCounted
# Детерминированный AI прото-государств: налог, законы, исследование,
# торговля, война, мир, наём и движение армии по интересам.

const LOW_TREASURY: float = 8.0
const LOW_TAX: float = 0.3
const LOW_TAX_RATE: float = 0.2
const TRADE_RELATION_MIN: int = 10
const WAR_RELATION_MAX: int = -20
const WAR_STRENGTH_RATIO: float = 1.3
const PUBLIC_WORKS_TREASURY: float = 30.0


static func decide(state: Dictionary, others: Array) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	var sid := StringName(str(state.get("id", "")))
	if sid == &"":
		return actions
	var treasury: float = float(state.get("treasury", 0.0))
	var tax_rate: float = float(state.get("tax_rate", 0.15))
	if treasury < LOW_TREASURY and tax_rate < LOW_TAX:
		actions.append({"type": "set_tax", "state": sid, "rate": LOW_TAX})
	elif treasury > 80.0 and tax_rate > 0.25:
		actions.append({"type": "set_tax", "state": sid, "rate": LOW_TAX_RATE})
	var laws: Dictionary = state.get("laws", {})
	var population: int = int(state.get("population_total", 0))
	var food_stock: float = float(state.get("food_stock", 0.0))
	if not bool(laws.get("grain_reserve", false)) and food_stock < float(population) * 1.0:
		actions.append({"type": "set_law", "state": sid, "law": &"grain_reserve", "value": true})
	if not bool(laws.get("public_works", false)) and treasury > PUBLIC_WORKS_TREASURY \
			and food_stock > float(population) * 1.5:
		actions.append({"type": "set_law", "state": sid, "law": &"public_works", "value": true})
	var current := StringName(str(state.get("current_research", "")))
	var available: Array = state.get("available_techs", [])
	if current == &"" and not available.is_empty():
		actions.append({"type": "set_research", "state": sid, "tech": StringName(str(available[0]))})

	var wars: Array = state.get("wars", [])
	var trade_partners: Array = state.get("trade_partners", [])
	var relations: Dictionary = state.get("relations", {})
	var war_score: Dictionary = state.get("war_score", {})
	var army: int = int(state.get("army", 0))
	var strength: float = float(state.get("army_strength", float(army)))
	var army_cell: Vector2i = state.get("army_cell", Vector2i.ZERO)
	for raw_other in others:
		if typeof(raw_other) != TYPE_DICTIONARY:
			continue
		var other: Dictionary = raw_other
		var oid := StringName(str(other.get("id", "")))
		if oid == &"" or oid == sid:
			continue
		var relation: int = int(relations.get(oid, 0))
		if wars.has(oid):
			var score: int = int(war_score.get(oid, 0))
			if score <= -20 or army <= 0:
				actions.append({"type": "propose_peace", "state": sid, "target": oid})
			else:
				if treasury >= 15.0 and army < 60:
					actions.append({"type": "recruit_army", "state": sid, "amount": 5})
				var capital: Vector2i = other.get("capital_cell", Vector2i(-1, -1))
				if capital.x >= 0:
					var distance: int = abs(capital.x - army_cell.x) + abs(capital.y - army_cell.y)
					if distance > 3:
						actions.append({"type": "army_step", "state": sid, "toward": [capital.x, capital.y]})
			continue
		var is_partner: bool = trade_partners.has(oid)
		if not is_partner and relation >= TRADE_RELATION_MIN:
			actions.append({"type": "propose_trade", "state": sid, "target": oid})
		var other_strength: float = float(other.get("army_strength", 0.0))
		if relation <= WAR_RELATION_MAX and strength > maxf(other_strength * WAR_STRENGTH_RATIO, 1.0) \
				and treasury >= 10.0 and army >= 5:
			actions.append({"type": "declare_war", "state": sid, "target": oid})
	return actions
