class_name TechnologyRegistry
extends RefCounted
# Реестр дерева технологий из JSON (kind="technology"): DAG, стоимости,
# пререквизиты и агрегация эффектов-множителей.

const DEFAULT_PATH: String = "res://data/politics/technologies.json"
const EFFECT_KEYS: Array[String] = [
	"food_mult", "production_mult", "research_mult", "tax_mult", "army_mult",
]

var last_error: String = ""

var _defs: Dictionary = {}            # StringName -> нормализованное определение
var _order: Array[StringName] = []
var _prereqs: Dictionary = {}         # StringName -> Array[StringName]


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func load_from_file(path: String = DEFAULT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		last_error = "файл технологий не найден: %s" % path
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		last_error = "некорректный JSON технологий: %s" % path
		return false
	return load_from_data(parsed)


func load_from_data(data: Dictionary) -> bool:
	if str(data.get("kind", "")) != "technology":
		last_error = "ожидался kind=technology"
		return false
	var raw_defs: Variant = data.get("definitions", null)
	if typeof(raw_defs) != TYPE_ARRAY:
		last_error = "definitions должен быть списком"
		return false
	var temp_defs: Dictionary = {}
	var temp_order: Array[StringName] = []
	var temp_prereqs: Dictionary = {}
	for index in range(raw_defs.size()):
		var raw: Variant = raw_defs[index]
		if typeof(raw) != TYPE_DICTIONARY:
			last_error = "технология #%d не объект" % index
			return false
		var item: Dictionary = raw
		var id_text: String = str(item.get("id", "")).strip_edges()
		if id_text == "" or id_text != str(item.get("id", "")) or id_text.contains(" "):
			last_error = "технология #%d: пустой или некорректный id" % index
			return false
		var tech_id := StringName(id_text)
		if temp_defs.has(tech_id):
			last_error = "дубликат технологии: %s" % id_text
			return false
		var name_text: String = str(item.get("name", "")).strip_edges()
		if name_text == "":
			last_error = "технология %s: пустое имя" % id_text
			return false
		var cost_value: Variant = item.get("cost", null)
		if not _is_number(cost_value):
			last_error = "технология %s: cost должен быть числом" % id_text
			return false
		var cost: float = float(cost_value)
		if is_nan(cost) or is_inf(cost) or cost <= 0.0:
			last_error = "технология %s: cost должен быть > 0" % id_text
			return false
		var raw_prereqs: Variant = item.get("prerequisites", [])
		if typeof(raw_prereqs) != TYPE_ARRAY:
			last_error = "технология %s: prerequisites должен быть списком" % id_text
			return false
		var prereq_ids: Array[StringName] = []
		for raw_pre in raw_prereqs:
			if typeof(raw_pre) != TYPE_STRING and typeof(raw_pre) != TYPE_STRING_NAME:
				last_error = "технология %s: prereq не строка" % id_text
				return false
			var pre_id := StringName(str(raw_pre))
			if prereq_ids.has(pre_id):
				last_error = "технология %s: повтор prereq %s" % [id_text, str(pre_id)]
				return false
			prereq_ids.append(pre_id)
		var effects_out: Dictionary = {}
		var raw_effects: Variant = item.get("effects", {})
		if typeof(raw_effects) != TYPE_DICTIONARY:
			last_error = "технология %s: effects должен быть объектом" % id_text
			return false
		for raw_key in raw_effects.keys():
			var key_text: String = str(raw_key)
			var effect_value: Variant = raw_effects[raw_key]
			if not _is_number(effect_value):
				last_error = "технология %s: эффект %s не число" % [id_text, key_text]
				return false
			var effect_float: float = float(effect_value)
			if is_nan(effect_float) or is_inf(effect_float) or effect_float <= 0.0:
				last_error = "технология %s: эффект %s должен быть > 0" % [id_text, key_text]
				return false
			effects_out[key_text] = effect_float
		temp_defs[tech_id] = {
			"id": tech_id,
			"name": name_text,
			"cost": cost,
			"prerequisites": prereq_ids,
			"effects": effects_out,
		}
		temp_order.append(tech_id)
		temp_prereqs[tech_id] = prereq_ids

	# Ссылочная целостность.
	for tech_id in temp_order:
		for pre_id in temp_prereqs[tech_id]:
			if not temp_defs.has(pre_id):
				last_error = "технология %s: отсутствует prereq %s" % [str(tech_id), str(pre_id)]
				return false

	# Проверка ацикличности (алгоритм Кана, детерминированный порядок).
	var indegree: Dictionary = {}
	for tech_id in temp_order:
		indegree[tech_id] = 0
	for tech_id in temp_order:
		for pre_id in temp_prereqs[tech_id]:
			indegree[tech_id] = int(indegree[tech_id]) + 1
	var queue: Array[StringName] = []
	for tech_id in temp_order:
		if int(indegree[tech_id]) == 0:
			queue.append(tech_id)
	var visited: int = 0
	while not queue.is_empty():
		queue.sort_custom(func(a: StringName, b: StringName) -> bool: return str(a) < str(b))
		var current: StringName = queue.pop_front()
		visited += 1
		for other in temp_order:
			if temp_prereqs[other].has(current):
				indegree[other] = int(indegree[other]) - 1
				if int(indegree[other]) == 0:
					queue.append(other)
	if visited != temp_order.size():
		last_error = "цикл в дереве технологий"
		return false

	_defs = temp_defs
	_order = temp_order
	_prereqs = temp_prereqs
	last_error = ""
	return true


func size() -> int:
	return _defs.size()


func validate() -> bool:
	if _defs.is_empty():
		return false
	for tech_id in _order:
		if not _defs.has(tech_id):
			return false
		for pre_id in _prereqs.get(tech_id, []):
			if not _defs.has(pre_id):
				return false
	return true


func ids() -> Array[StringName]:
	return _order.duplicate()


func get_definition(tech_id: StringName) -> Dictionary:
	return _defs.get(tech_id, {})


func prerequisites(tech_id: StringName) -> Array[StringName]:
	if not _prereqs.has(tech_id):
		return []
	var out: Array[StringName] = []
	for pre_id in _prereqs[tech_id]:
		out.append(pre_id)
	return out


func is_available(tech_id: StringName, unlocked: Array) -> bool:
	if not _defs.has(tech_id):
		return false
	for raw_id in unlocked:
		if StringName(str(raw_id)) == tech_id:
			return false
	for pre_id in _prereqs.get(tech_id, []):
		var found: bool = false
		for raw_id in unlocked:
			if StringName(str(raw_id)) == pre_id:
				found = true
				break
		if not found:
			return false
	return true


func effects_for(unlocked: Array) -> Dictionary:
	var result: Dictionary = {}
	for key in EFFECT_KEYS:
		result[key] = 1.0
	var applied: Dictionary = {}
	for tech_id in _order:
		var wanted: bool = false
		for raw_id in unlocked:
			if StringName(str(raw_id)) == tech_id:
				wanted = true
				break
		if not wanted or applied.has(tech_id):
			continue
		applied[tech_id] = true
		var effects: Dictionary = _defs[tech_id].get("effects", {})
		for raw_key in effects.keys():
			var key: String = str(raw_key)
			var value: float = float(effects[raw_key])
			if not result.has(key):
				result[key] = 1.0
			result[key] = float(result[key]) * value
	return result
