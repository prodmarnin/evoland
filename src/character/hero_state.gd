class_name HeroState
extends RefCounted
# Состояние играбельного героя: здоровье, монеты, ресурсы и простое задание
# старейшины. Чистая логика без узлов — тестируется headless.

const QUEST_NONE: int = 0
const QUEST_ACTIVE: int = 1
const QUEST_DONE: int = 2
const QUEST_TARGET: int = 5
const QUEST_REWARD: int = 25
const POTION_PRICE: int = 8
const BLADE_PRICE: int = 30
const POTION_HEAL: float = 40.0

var max_health: float = 100.0
var health: float = 100.0
var coins: int = 10
var level: int = 1
var blade_level: int = 1
var potions: int = 0
var resources: Dictionary = {&"wood": 0, &"stone": 0}
var quest_stage: int = QUEST_NONE


func resource_count(id: StringName) -> int:
	return int(resources.get(id, 0))


func add_resource(id: StringName, amount: int) -> int:
	if amount > 0:
		resources[id] = resource_count(id) + amount
	return resource_count(id)


func take_resource(id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	if resource_count(id) < amount:
		return false
	resources[id] = resource_count(id) - amount
	return true


func sell_all(id: StringName, unit_price: int) -> int:
	var count: int = resource_count(id)
	if count <= 0 or unit_price <= 0:
		return 0
	resources[id] = 0
	var earned: int = count * unit_price
	coins += earned
	return earned


func accept_quest() -> bool:
	if quest_stage != QUEST_NONE:
		return false
	quest_stage = QUEST_ACTIVE
	return true


func can_complete_quest() -> bool:
	return quest_stage == QUEST_ACTIVE and resource_count(&"wood") >= QUEST_TARGET


func complete_quest() -> bool:
	if not can_complete_quest():
		return false
	take_resource(&"wood", QUEST_TARGET)
	quest_stage = QUEST_DONE
	coins += QUEST_REWARD
	level += 1
	max_health += 10.0
	health = max_health
	return true


func take_damage(amount: float) -> bool:
	if amount <= 0.0 or health <= 0.0:
		return false
	health = maxf(0.0, health - amount)
	return health <= 0.0


func buy_potion() -> bool:
	if coins < POTION_PRICE:
		return false
	coins -= POTION_PRICE
	potions += 1
	return true


func use_potion() -> bool:
	if potions <= 0 or health >= max_health:
		return false
	potions -= 1
	heal(POTION_HEAL)
	return true


func buy_blade() -> bool:
	if coins < BLADE_PRICE or blade_level >= 3:
		return false
	coins -= BLADE_PRICE
	blade_level += 1
	return true


func attack_damage() -> float:
	return 12.0 + float(level) * 3.0 + float(blade_level - 1) * 6.0


func heal(amount: float) -> void:
	health = clampf(health + maxf(amount, 0.0), 0.0, max_health)


func is_dead() -> bool:
	return health <= 0.0


func quest_text() -> String:
	match quest_stage:
		QUEST_NONE:
			return "Старейшина ждёт в поселении"
		QUEST_ACTIVE:
			return "Задание: дерево %d/%d" % [resource_count(&"wood"), QUEST_TARGET]
		QUEST_DONE:
			return "Задание выполнено · уровень %d" % level
	return ""


func serialize() -> Dictionary:
	var res: Dictionary = {}
	var keys: Array = resources.keys()
	keys.sort()
	for key in keys:
		res[str(key)] = int(resources[key])
	return {
		"max_health": max_health, "health": health, "coins": coins,
		"level": level, "blade_level": blade_level, "potions": potions,
		"resources": res, "quest_stage": quest_stage,
	}


func deserialize(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var mh: float = float(data.get("max_health", 100.0))
	var hp: float = float(data.get("health", mh))
	if not is_finite(mh) or mh <= 0.0 or not is_finite(hp):
		return false
	max_health = mh
	health = clampf(hp, 0.0, mh)
	coins = maxi(0, int(data.get("coins", 0)))
	level = maxi(1, int(data.get("level", 1)))
	blade_level = clampi(int(data.get("blade_level", 1)), 1, 3)
	potions = maxi(0, int(data.get("potions", 0)))
	quest_stage = clampi(int(data.get("quest_stage", QUEST_NONE)), QUEST_NONE, QUEST_DONE)
	resources.clear()
	var raw: Variant = data.get("resources", {})
	if typeof(raw) == TYPE_DICTIONARY:
		var raw_dict: Dictionary = raw
		for key in raw_dict.keys():
			resources[StringName(str(key))] = maxi(0, int(raw_dict[key]))
	return true
