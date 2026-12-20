class_name Crafting
extends RefCounted
# Крафт по рецептам из RecipeRegistry. Проверяет вместимость инвентаря до
# потребления ресурсов, чтобы не терять предметы при переполнении.

static func can_craft(inventory: Inventory, recipe: Dictionary) -> bool:
	if typeof(recipe) != TYPE_DICTIONARY or recipe.is_empty():
		return false
	var inputs: Variant = recipe.get("inputs", [])
	var outputs: Variant = recipe.get("outputs", [])
	if typeof(inputs) != TYPE_ARRAY or typeof(outputs) != TYPE_ARRAY:
		return false
	if inputs.is_empty() or outputs.is_empty():
		return false
	# Сначала проверяем наличие входов.
	for raw_entry in inputs:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw_entry
		var item_id := StringName(str(entry.get("item", "")))
		var count_value: int = int(entry.get("count", 0))
		if count_value <= 0 or inventory.count(item_id) < count_value:
			return false
	# Затем моделируем расход входов и добавление выходов на копии слотов.
	var sim: Array = []
	for i in range(inventory.max_slots):
		var slot: Dictionary = inventory.get_slot(i)
		sim.append({"id": str(slot.get("id", "")), "count": int(slot.get("count", 0))})
	for raw_entry in inputs:
		var entry: Dictionary = raw_entry
		var item_name: String = str(entry["item"])
		var remaining: int = int(entry["count"])
		for i in range(sim.size()):
			if remaining <= 0:
				break
			var slot: Dictionary = sim[i]
			if int(slot["count"]) > 0 and str(slot["id"]) == item_name:
				var take: int = mini(remaining, int(slot["count"]))
				slot["count"] = int(slot["count"]) - take
				remaining -= take
				if int(slot["count"]) == 0:
					slot["id"] = ""
	for raw_entry in outputs:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw_entry
		var item_name: String = str(entry.get("item", ""))
		var remaining: int = int(entry.get("count", 0))
		if item_name == "" or remaining <= 0:
			return false
		for i in range(sim.size()):
			if remaining <= 0:
				break
			var slot: Dictionary = sim[i]
			if int(slot["count"]) > 0 and str(slot["id"]) == item_name and int(slot["count"]) < inventory.max_stack:
				var add: int = mini(remaining, inventory.max_stack - int(slot["count"]))
				slot["count"] = int(slot["count"]) + add
				remaining -= add
		for i in range(sim.size()):
			if remaining <= 0:
				break
			var slot: Dictionary = sim[i]
			if int(slot["count"]) == 0:
				var add: int = mini(remaining, inventory.max_stack)
				slot["id"] = item_name
				slot["count"] = add
				remaining -= add
		if remaining > 0:
			return false
	return true


static func craft(inventory: Inventory, recipe: Dictionary) -> bool:
	if not can_craft(inventory, recipe):
		return false
	for raw_entry in recipe["inputs"]:
		var entry: Dictionary = raw_entry
		if not inventory.remove_item(StringName(str(entry["item"])), int(entry["count"])):
			return false
	for raw_entry in recipe["outputs"]:
		var entry: Dictionary = raw_entry
		var leftover: int = inventory.add_item(StringName(str(entry["item"])), int(entry["count"]))
		if leftover > 0:
			return false
	return true


static func craft_first_available(inventory: Inventory, recipes: Array) -> StringName:
	for raw_recipe in recipes:
		if typeof(raw_recipe) != TYPE_DICTIONARY:
			continue
		var recipe: Dictionary = raw_recipe
		if can_craft(inventory, recipe) and craft(inventory, recipe):
			return StringName(str(recipe.get("id", "")))
	return &""
