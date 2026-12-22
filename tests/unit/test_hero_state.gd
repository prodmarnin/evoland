extends RefCounted
# Тесты HeroState: ресурсы, торговля, задание, урон/смерть и сериализация.

func test_resources_and_trading(t) -> bool:
	var hero := HeroState.new()
	t.eq(hero.resource_count(&"wood"), 0, "стартовый запас дерева пуст")
	t.eq(hero.add_resource(&"wood", 3), 3, "добавление дерева")
	t.eq(hero.add_resource(&"wood", -5), 3, "отрицательное добавление игнорируется")
	t.eq(hero.take_resource(&"wood", 4), false, "нельзя взять больше запаса")
	t.eq(hero.resource_count(&"wood"), 3, "запас не ушёл в минус")
	t.eq(hero.take_resource(&"wood", 2), true, "списание в пределах запаса")
	t.eq(hero.resource_count(&"wood"), 1, "остаток после списания")
	var coins_before: int = hero.coins
	var earned: int = hero.sell_all(&"wood", 4)
	t.eq(earned, 4, "продажа всего дерева")
	t.eq(hero.coins, coins_before + 4, "монеты начислены")
	t.eq(hero.resource_count(&"wood"), 0, "дерево продано полностью")
	t.eq(hero.sell_all(&"wood", 4), 0, "нечего продавать")
	return true


func test_quest_flow(t) -> bool:
	var hero := HeroState.new()
	t.eq(hero.quest_stage, HeroState.QUEST_NONE, "задание не начато")
	t.eq(hero.accept_quest(), true, "задание принято")
	t.eq(hero.accept_quest(), false, "повторно принять нельзя")
	t.eq(hero.can_complete_quest(), false, "без дерева не завершить")
	t.eq(hero.complete_quest(), false, "завершение отклонено")
	hero.add_resource(&"wood", HeroState.QUEST_TARGET)
	var reward: int = HeroState.QUEST_REWARD
	var coins_before: int = hero.coins
	var max_before: float = hero.max_health
	t.eq(hero.complete_quest(), true, "задание завершено")
	t.eq(hero.coins, coins_before + reward, "награда начислена")
	t.eq(hero.resource_count(&"wood"), 0, "дерево сдано")
	t.eq(hero.level, 2, "уровень вырос")
	t.almost_eq(hero.max_health, max_before + 10.0, 0.001, "максимум здоровья вырос")
	t.almost_eq(hero.health, hero.max_health, 0.001, "здоровье восстановлено")
	t.eq(hero.complete_quest(), false, "повторное завершение отклонено")
	return true


func test_shop_and_potions(t) -> bool:
	var hero := HeroState.new()
	hero.coins = 50
	hero.health = 40.0
	t.eq(hero.buy_potion(), true, "зелье куплено")
	t.eq(hero.potions, 1, "зелье в сумке")
	t.eq(hero.coins, 50 - HeroState.POTION_PRICE, "монеты списаны")
	t.eq(hero.use_potion(), true, "зелье использовано")
	t.almost_eq(hero.health, 40.0 + HeroState.POTION_HEAL, 0.001, "здоровье восстановлено")
	t.eq(hero.potions, 0, "сумка пуста")
	t.eq(hero.use_potion(), false, "без зелья нельзя")
	var damage_before: float = hero.attack_damage()
	t.eq(hero.buy_blade(), true, "клинок улучшен")
	t.gt(hero.attack_damage(), damage_before, "урон вырос")
	hero.coins = 0
	t.eq(hero.buy_potion(), false, "без монет зелье не купить")
	t.eq(hero.buy_blade(), false, "без монет клинок не купить")
	hero.coins = 99
	hero.buy_potion()
	var restored := HeroState.new()
	restored.deserialize(hero.serialize())
	t.eq(restored.potions, hero.potions, "зелья в снимке")
	t.eq(restored.blade_level, hero.blade_level, "клинок в снимке")
	return true


func test_damage_and_serialization(t) -> bool:
	var hero := HeroState.new()
	hero.add_resource(&"stone", 2)
	hero.accept_quest()
	var snapshot: Dictionary = hero.serialize()
	var restored := HeroState.new()
	t.eq(restored.deserialize(snapshot), true, "снимок восстановлен")
	t.eq(restored.resource_count(&"stone"), 2, "ресурсы совпали")
	t.eq(restored.quest_stage, HeroState.QUEST_ACTIVE, "этап задания совпал")
	t.almost_eq(restored.health, hero.health, 0.001, "здоровье совпало")
	t.eq(hero.take_damage(30.0), false, "урон не смертелен")
	t.almost_eq(hero.health, 70.0, 0.001, "урон списан")
	t.eq(hero.take_damage(500.0), true, "летальный урон")
	t.eq(hero.is_dead(), true, "герой мёртв")
	t.eq(hero.take_damage(5.0), false, "мёртвого не бьём повторно")
	hero.heal(40.0)
	t.almost_eq(hero.health, 40.0, 0.001, "лечение работает")
	t.eq(HeroState.new().deserialize({}), false, "пустой снимок отклонён")
	t.eq(HeroState.new().deserialize({"max_health": -1.0}), false, "невалидное здоровье отклонено")
	return true
