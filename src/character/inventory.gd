class_name Inventory
extends RefCounted
# Инвентарь игрока: 9 слотов, стеки до 99, выбранный слот хотбара.
# Сериализуется в plain data (id строки + count), пригодные для JSON.

const MAX_SLOTS: int = 9
const MAX_STACK: int = 99

var max_slots: int = MAX_SLOTS
var max_stack: int = MAX_STACK
var slots: Array[Dictionary] = []
var selected_index: int = 0


func _init() -> void:
	slots.resize(max_slots)
	for i in range(max_slots):
		slots[i] = {"id": &"", "count": 0}


func count(item_id: StringName) -> int:
	var total: int = 0
	for slot in slots:
		if slot["count"] > 0 and StringName(slot["id"]) == item_id:
			total += int(slot["count"])
	return total


func add_item(item_id: StringName, amount: int) -> int:
	if amount <= 0:
		return 0
	if str(item_id).strip_edges() == "":
		return amount
	var remaining: int = amount
	for i in range(max_slots):
		var slot: Dictionary = slots[i]
		if int(slot["count"]) > 0 and StringName(slot["id"]) == item_id and int(slot["count"]) < max_stack:
			var add: int = mini(remaining, max_stack - int(slot["count"]))
			slot["count"] = int(slot["count"]) + add
			remaining -= add
			if remaining == 0:
				return 0
	for i in range(max_slots):
		var slot: Dictionary = slots[i]
		if int(slot["count"]) == 0:
			var add: int = mini(remaining, max_stack)
			slot["id"] = item_id
			slot["count"] = add
			remaining -= add
			if remaining == 0:
				return 0
	return remaining


func remove_item(item_id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	if count(item_id) < amount:
		return false
	var remaining: int = amount
	for i in range(max_slots):
		var slot: Dictionary = slots[i]
		if int(slot["count"]) <= 0 or StringName(slot["id"]) != item_id:
			continue
		var take: int = mini(remaining, int(slot["count"]))
		slot["count"] = int(slot["count"]) - take
		remaining -= take
		if int(slot["count"]) == 0:
			slot["id"] = &""
		if remaining == 0:
			break
	return true


func can_add(item_id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	if str(item_id).strip_edges() == "":
		return false
	var capacity: int = 0
	for slot in slots:
		var slot_count: int = int(slot["count"])
		if slot_count > 0 and StringName(slot["id"]) == item_id:
			capacity += max_stack - slot_count
		elif slot_count == 0:
			capacity += max_stack
	return capacity >= amount


func select(index: int) -> bool:
	if index < 0 or index >= max_slots:
		return false
	selected_index = index
	return true


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= max_slots:
		return {}
	return slots[index].duplicate()


func get_selected() -> Dictionary:
	return get_slot(selected_index)


func clear() -> void:
	for i in range(max_slots):
		slots[i] = {"id": &"", "count": 0}
	selected_index = 0


func serialize() -> Dictionary:
	var out_slots: Array = []
	for slot in slots:
		out_slots.append({"id": str(slot["id"]), "count": int(slot["count"])})
	return {"slots": out_slots, "selected": selected_index}


func deserialize(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if not data.has("slots") or not data.has("selected"):
		return false
	var raw_slots: Variant = data["slots"]
	if typeof(raw_slots) != TYPE_ARRAY or raw_slots.size() != max_slots:
		return false
	var selected_value: Variant = _parse_int(data["selected"])
	if selected_value == null:
		return false
	var selected: int = selected_value
	if selected < 0 or selected >= max_slots:
		return false
	var temp_slots: Array[Dictionary] = []
	var seen_ids := {}
	for raw_slot in raw_slots:
		if typeof(raw_slot) != TYPE_DICTIONARY:
			return false
		var slot: Dictionary = raw_slot
		if not slot.has("id") or not slot.has("count"):
			return false
		var id_value: Variant = slot["id"]
		if typeof(id_value) != TYPE_STRING and typeof(id_value) != TYPE_STRING_NAME:
			return false
		var item_id: StringName = StringName(str(id_value))
		var count_value: Variant = _parse_int(slot["count"])
		if count_value == null:
			return false
		var slot_count: int = count_value
		if slot_count < 0 or slot_count > max_stack:
			return false
		if slot_count > 0 and str(item_id).strip_edges() == "":
			return false
		if slot_count > 0:
			if seen_ids.has(str(item_id)):
				return false
			seen_ids[str(item_id)] = true
		temp_slots.append({"id": item_id if slot_count > 0 else &"", "count": slot_count})
	slots = temp_slots
	selected_index = selected
	return true


static func _parse_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		if is_finite(f) and f == floorf(f) and absf(f) <= 2147483647.0:
			return int(f)
	return null
