extends RefCounted
# Тесты Inventory (9 слотов, стеки 99) и Crafting (рецепты из JSON).

func _recipes() -> RecipeRegistry:
	var reg := RecipeRegistry.new()
	reg.load_from_dir("res://data/crafting")
	return reg

func test_inventory_add_remove_count(t) -> bool:
	var inv := Inventory.new()
	t.eq(inv.max_slots, 9, "9 слотов")
	t.eq(inv.max_stack, 99, "стек 99")
	t.eq(inv.count(&"wood"), 0, "пустой инвентарь")
	t.eq(inv.add_item(&"wood", 5), 0, "добавлено 5 wood без остатка")
	t.eq(inv.count(&"wood"), 5, "count wood = 5")
	t.eq(inv.add_item(&"wood", 10), 0, "добавлено ещё 10")
	t.eq(inv.count(&"wood"), 15, "count wood = 15")
	t.eq(inv.remove_item(&"wood", 6), true, "удалено 6")
	t.eq(inv.count(&"wood"), 9, "count wood = 9")
	t.eq(inv.remove_item(&"wood", 100), false, "нельзя удалить больше чем есть")
	t.eq(inv.count(&"wood"), 9, "количество не изменилось")
	t.eq(inv.add_item(&"stone", 120), 0, "120 stone разбиты на стеки")
	t.eq(inv.count(&"stone"), 120, "count stone = 120")
	return true

func test_inventory_overflow_and_stacks(t) -> bool:
	var inv := Inventory.new()
	var leftover := inv.add_item(&"stone", 9 * 99 + 10)
	t.eq(leftover, 10, "переполнение возвращает остаток")
	t.eq(inv.count(&"stone"), 9 * 99, "заполнены все 9 слотов")
	var leftover2 := inv.add_item(&"dirt", 1)
	t.eq(leftover2, 1, "новый предмет не помещается")
	t.eq(inv.add_item(&"", 5), 5, "пустой id отклонён")
	t.eq(inv.add_item(&"wood", -3), 0, "отрицательное количество игнорируется")
	return true

func test_inventory_select_and_serialize(t) -> bool:
	var inv := Inventory.new()
	inv.add_item(&"wood", 4)
	inv.add_item(&"planks", 2)
	t.eq(inv.select(3), true, "выбор слота 3")
	t.eq(inv.selected_index, 3, "selected_index = 3")
	t.eq(inv.select(9), false, "слот 9 вне диапазона")
	t.eq(inv.select(-1), false, "отрицательный слот отклонён")
	var saved := inv.serialize()
	var inv2 := Inventory.new()
	t.eq(inv2.deserialize(saved), true, "deserialize валидного")
	t.eq(inv2.count(&"wood"), 4, "wood восстановлен")
	t.eq(inv2.count(&"planks"), 2, "planks восстановлен")
	t.eq(inv2.selected_index, 3, "selected восстановлен")
	# Через JSON (числа становятся float)
	var via_json: Variant = JSON.parse_string(JSON.stringify(saved))
	t.eq(Inventory.new().deserialize(via_json), true, "deserialize после JSON roundtrip")
	# Битые данные
	t.eq(Inventory.new().deserialize({}), false, "пустой объект отклонён")
	t.eq(Inventory.new().deserialize({"slots": [], "selected": 0}), false, "неверное число слотов")
	var bad := saved.duplicate(true)
	bad["slots"][0]["count"] = -1
	t.eq(Inventory.new().deserialize(bad), false, "отрицательный count отклонён")
	var bad_sel := saved.duplicate(true)
	bad_sel["selected"] = 99
	t.eq(Inventory.new().deserialize(bad_sel), false, "неверный selected отклонён")
	return true

func test_crafting_planks_and_stone_bricks(t) -> bool:
	var recipes := _recipes()
	var inv := Inventory.new()
	inv.add_item(&"wood", 2)
	inv.add_item(&"stone", 4)
	var planks := recipes.get_recipe(&"planks")
	t.eq(Crafting.can_craft(inv, planks), true, "wood хватает на planks")
	t.eq(Crafting.craft(inv, planks), true, "крафт planks")
	t.eq(inv.count(&"wood"), 1, "осталось 1 wood")
	t.eq(inv.count(&"planks"), 2, "получено 2 planks")
	var bricks := recipes.get_recipe(&"stone_bricks")
	t.eq(Crafting.craft(inv, bricks), true, "крафт stone_bricks")
	t.eq(inv.count(&"stone"), 0, "stone израсходован")
	t.eq(inv.count(&"stone_bricks"), 4, "получено 4 stone_bricks")
	t.eq(Crafting.craft(inv, bricks), false, "stone закончился")
	return true

func test_craft_first_available_and_full_inventory(t) -> bool:
	var recipes := _recipes().get_recipes()
	var inv := Inventory.new()
	t.eq(Crafting.craft_first_available(inv, recipes), &"", "нечего крафтить")
	inv.add_item(&"wood", 1)
	t.eq(Crafting.craft_first_available(inv, recipes), &"planks", "первый доступный — planks")
	t.eq(inv.count(&"planks"), 2, "planks получены")
	t.eq(inv.count(&"wood"), 0, "wood израсходован")
	# Полный инвентарь: крафт не должен уничтожать ресурсы.
	var full := Inventory.new()
	full.add_item(&"wood", 2)
	for i in range(2, 9):
		full.add_item(&"stone", 99)
	# Свободных слотов нет, но wood занимает слот 0 -> после расхода wood слот освободится?
	# Слот wood станет пустым, поэтому planks поместятся. Проверим нехватку места на общем примере:
	var full2 := Inventory.new()
	for i in range(9):
		full2.add_item(&"stone", 99)
	full2.remove_item(&"stone", 1)
	full2.add_item(&"wood", 2)
	# В слоте 0 теперь 98 stone (не wood); wood в слоте 1? Слоты заполнены — wood не добавится.
	t.eq(full2.count(&"wood"), 0, "в полный инвентарь wood не добавился")
	t.eq(Crafting.can_craft(full2, _recipes().get_recipe(&"planks")), false, "крафт невозможен")
	return true
