extends RefCounted
# Тесты реестров блоков и рецептов (JSON-данные).

const BAD_FILE := "user://evoland_bad_registry.json"

func test_block_registry_loads_core(t) -> bool:
	var reg := BlockRegistry.new()
	t.eq(reg.load_from_dir("res://data/blocks"), true, "реестр блоков загружен")
	t.eq(reg.size(), 15, "15 блоков")
	t.eq(reg.get_id(&"air"), 0, "air = 0")
	var stone := reg.get_id(&"stone")
	t.gt(stone, 0, "stone id > 0")
	t.eq(reg.is_solid(stone), true, "stone твёрдый")
	t.eq(reg.is_liquid(stone), false, "stone не жидкость")
	t.eq(reg.get_drop(stone), &"stone", "дроп stone")
	t.eq(reg.get_display_name(stone), "Камень", "имя stone")
	t.eq(reg.get_color(stone).a, 1.0, "цвет stone непрозрачный")
	var water := reg.get_id(&"water")
	t.eq(reg.is_solid(water), false, "water не solid")
	t.eq(reg.is_liquid(water), true, "water liquid")
	t.eq(reg.get_id(&"planks") > 0, true, "planks есть")
	t.eq(reg.get_id(&"stone_bricks") > 0, true, "stone_bricks есть")
	t.eq(reg.get_id(&"bedrock") > 0, true, "bedrock есть")
	t.eq(reg.is_breakable(reg.get_id(&"bedrock")), false, "bedrock неразрушим")
	t.eq(reg.is_breakable(reg.get_id(&"grass")), true, "grass разрушим")
	t.eq(reg.get_drop(reg.get_id(&"grass")), &"dirt", "grass дропает dirt")
	t.eq(reg.get_id(&"unknown_block"), -1, "неизвестный блок = -1")
	t.eq(reg.is_solid(9999), false, "неизвестный numeric id не solid")
	t.eq(reg.get_def(9999).is_empty(), true, "get_def неизвестного пуст")
	t.eq(reg.max_numeric_id(), 14, "max numeric id = 14")
	return true

func test_block_registry_rejects_broken(t) -> bool:
	var reg := BlockRegistry.new()
	t.eq(reg.load_file("res://data/blocks/does_not_exist.json"), false, "отсутствующий файл")
	var bad := BlockRegistry.new()
	var f := FileAccess.open(BAD_FILE, FileAccess.WRITE)
	f.store_string('{"kind":"block","version":1,"definitions":[{"id":"dup","numeric_id":0},{"id":"dup2","numeric_id":0}]}')
	f.close()
	t.eq(bad.load_file(BAD_FILE), false, "дубликат numeric_id отклонён")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BAD_FILE))
	return true

func test_recipe_registry(t) -> bool:
	var reg := RecipeRegistry.new()
	t.eq(reg.load_from_dir("res://data/crafting"), true, "реестр рецептов загружен")
	t.eq(reg.size(), 2, "два рецепта")
	var planks := reg.get_recipe(&"planks")
	t.eq(planks.is_empty(), false, "рецепт planks найден")
	t.eq(planks.get("inputs", []).size(), 1, "один вход")
	t.eq(planks["inputs"][0]["item"], "wood", "wood на входе")
	t.eq(planks["inputs"][0]["count"], 1, "1 wood")
	t.eq(planks["outputs"][0]["item"], "planks", "planks на выходе")
	t.eq(planks["outputs"][0]["count"], 2, "2 planks")
	t.eq(reg.get_recipe(&"nope").is_empty(), true, "неизвестный рецепт пуст")
	t.eq(reg.load_file("res://missing.json"), false, "отсутствующий файл рецептов")
	return true
